const abi = @import("abi.zig");
const c = abi.c;
extern "c" fn sinf(x: f32) f32;
extern "c" fn cosf(x: f32) f32;
extern "c" fn tanf(x: f32) f32;
extern "c" fn asinf(x: f32) f32;
extern "c" fn acosf(x: f32) f32;
extern "c" fn atanf(x: f32) f32;
extern "c" fn atan2f(y: f32, x: f32) f32;
extern "c" fn powf(x: f32, y: f32) f32;
extern "c" fn expf(x: f32) f32;
extern "c" fn logf(x: f32) f32;
extern "c" fn floorf(x: f32) f32;
extern "c" fn ceilf(x: f32) f32;
extern "c" fn fmodf(x: f32, y: f32) f32;
extern "c" fn sinhf(x: f32) f32;
extern "c" fn coshf(x: f32) f32;
extern "c" fn tanhf(x: f32) f32;
extern "c" fn truncf(x: f32) f32;
extern "c" fn roundf(x: f32) f32;
extern "c" fn rintf(x: f32) f32;
extern "c" fn asinhf(x: f32) f32;
extern "c" fn acoshf(x: f32) f32;
extern "c" fn atanhf(x: f32) f32;
const Value = struct {
    n: u8 = 1,
    mat_n: u8 = 0,
    sampler: bool = false,
    sampler_kind: u8 = 0,
    v: [16]f32 = .{ 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 },
    u: [16]u32 = @splat(0),
    has_u: bool = false,
    u_signed: bool = false,
};
fn valueBits(a: Value, i: usize) u32 {
    if (a.has_u) return a.u[i];
    return @bitCast(@as(i32, @intFromFloat(clampf(a.v[i], -2147483648.0, 2147483647.0))));
}
fn bitsValue(bits: u32) Value {
    var r = scalar(@floatFromInt(@as(i32, @bitCast(bits))));
    r.u[0] = bits;
    r.has_u = true;
    return r;
}
fn scalar(x: f32) Value {
    var r = Value{};
    r.v[0] = x;
    return r;
}
fn clampf(v: f32, lo: f32, hi: f32) f32 {
    if (v != v) return lo;
    if (v < lo) return lo;
    if (v > hi) return hi;
    return v;
}

fn safeI64(v: f32) i64 {
    if (!(v == v)) return 0;
    if (v >= 9223372036854775808.0) return 9223372036854775807;
    if (v <= -9223372036854775808.0) return -9223372036854775808;
    return @intFromFloat(v);
}
fn safeCInt(v: f32) c_int {
    return @intCast(@max(@as(i64, -2147483648), @min(@as(i64, 2147483647), safeI64(v))));
}
fn safeUnit(v: f32) usize {
    if (!(v > 0)) return 0;
    if (v >= 1048576.0) return 1048576;
    return @intFromFloat(v);
}fn absf(v: f32) f32 {
    return if (v < 0) -v else v;
}
fn ensure(comptime T: type, items: *?[*]T, len: usize, cap: *usize) bool {
    return ensureCap(T, items, len, cap, 1048576);
}
fn ensureCap(comptime T: type, items: *?[*]T, len: usize, cap: *usize, max_len: usize) bool {
    if (len < cap.*) return true;
    if (len >= max_len) return false;
    var nc: usize = if (cap.* == 0) 8 else cap.* * 2;
    while (nc <= len) nc *= 2;
    if (nc > max_len) nc = max_len;
    const raw = c.realloc(@ptrCast(items.*), nc * @sizeOf(T)) orelse return false;
    items.* = @ptrCast(@alignCast(raw));
    cap.* = nc;
    return true;
}
const IdFreeList = struct {
    items: ?[*]c_uint = null,
    len: usize = 0,
    cap: usize = 0,
};
fn idFreePush(list: *IdFreeList, id: c_uint) void {
    if (id == 0) return;
    if (!ensureCap(c_uint, &list.items, list.len, &list.cap, 65536)) return;
    const items = list.items orelse return;
    items[list.len] = id;
    list.len += 1;
}
fn idFreePop(list: *IdFreeList) ?c_uint {
    if (list.len == 0) return null;
    const items = list.items orelse return null;
    list.len -= 1;
    return items[list.len];
}
fn idFreeDestroy(list: *IdFreeList) void {
    c.free(@ptrCast(list.items));
    list.items = null;
    list.len = 0;
    list.cap = 0;
}
fn nameEq(a: []const u8, b: []const u8) bool {
    if (a.len != b.len) return false;
    for (0..a.len) |i| {
        if (a[i] != b[i]) return false;
    }
    return true;
}
fn copyName(dst: *[48]u8, src: []const u8) void {
    _ = c.memset(dst, 0, 48);
    const n = if (src.len > 47) 47 else src.len;
    _ = c.memcpy(dst, src.ptr, n);
}
fn nameSlice(name: *const [48]u8) []const u8 {
    var n: usize = 0;
    while (n < 48 and name[n] != 0) n += 1;
    return name[0..n];
}
const Decl = struct {
    name: [48]u8 = @splat(0),
    location: i32 = -1,
    storage: c_int = 0,
    n: u8 = 1,
    mat_n: u8 = 0,
    sampler: bool = false,
    sampler_kind: u8 = 0,
    array_len: usize = 0,
    flat: bool = false,
};
const Node = struct {
    kind: c_int = 0,
    aux: c_int = 0,
    a: i32 = -1,
    b: i32 = -1,
    cc: i32 = -1,
    d: i32 = -1,
    next: i32 = -1,
    num: f32 = 0,
    name: [48]u8 = @splat(0),
};
const Param = struct {
    name: [48]u8 = @splat(0),
    n: u8 = 1,
    mat_n: u8 = 0,
};
const Func = struct {
    name: [48]u8 = @splat(0),
    ret_n: u8 = 1,
    ret_mat: u8 = 0,
    params: [8]Param = @splat(.{}),
    param_len: usize = 0,
    body: i32 = -1,
};
const BlockMember = struct {
    name: [48]u8 = @splat(0),
    n: u8 = 1,
    mat_n: u8 = 0,
    offset: usize = 0,
    array_len: usize = 0,
};
const UniformBlock = struct {
    name: [48]u8 = @splat(0),
    inst: [48]u8 = @splat(0),
    members: [16]BlockMember = @splat(.{}),
    member_count: usize = 0,
    binding: c_uint = 0,
};
const Shader = struct {
    blocks: [4]UniformBlock = @splat(.{}),
    block_count: usize = 0,
    alive: bool = false,
    type: c_int = 0,
    source: ?[*:0]u8 = null,
    source_len: usize = 0,
    compiled: bool = false,
    log: [256]u8 = @splat(0),
    decls: ?[*]Decl = null,
    decl_len: usize = 0,
    decl_cap: usize = 0,
    nodes: ?[*]Node = null,
    node_len: usize = 0,
    node_cap: usize = 0,
    funcs: ?[*]Func = null,
    func_len: usize = 0,
    func_cap: usize = 0,
};
const Uniform = struct {
    name: [48]u8 = @splat(0),
    value: Value = .{},
    arr: ?[*]Value = null,
    arr_len: usize = 0,
};
const Program = struct {
    alive: bool = false,
    vs: c_uint = 0,
    fs: c_uint = 0,
    linked: bool = false,
    log: [256]u8 = @splat(0),
    attribs: ?[*]Decl = null,
    attrib_len: usize = 0,
    attrib_cap: usize = 0,
    uniforms: ?[*]Uniform = null,
    uniform_len: usize = 0,
    uniform_cap: usize = 0,
    varyings: ?[*]Decl = null,
    varying_len: usize = 0,
    varying_cap: usize = 0,
    bind_names: [16][48]u8 = @splat(@splat(0)),
    bind_locs: [16]i32 = @splat(-1),
    bind_len: usize = 0,
    blocks: [4]UniformBlock = @splat(.{}),
    block_count: usize = 0,
    tf_names: [8][48]u8 = @splat(@splat(0)),
    tf_count: usize = 0,
    tf_mode: c_int = 0x8C8C,
};
const Buffer = struct {
    alive: bool = false,
    data: ?[*]u8 = null,
    len: usize = 0,
};
const TexLevel = struct {
    pixels: ?[*]u32 = null,
    fpixels: ?[*]f32 = null,
    ipixels: ?[*]u32 = null,
    format: c_int = 0,
    w: c_int = 0,
    h: c_int = 0,
    depth: c_int = 1,
};
const Texture = struct {
    alive: bool = false,
    levels: [15]TexLevel = @splat(.{}),
    level_count: usize = 0,
    wrap_s: c_int = 0x812F,
    wrap_t: c_int = 0x812F,
    wrap_r: c_int = 0x812F,
    mag: c_int = 0x2601,
    min: c_int = 0x2703,
    is_cube: bool = false,
    cube: [6][15]TexLevel = @splat(@splat(.{})),
    cube_level_count: usize = 0,
    base_level: c_int = 0,
    max_level: c_int = 1000,
    format: c_int = 0,
    is_array: bool = false,
    is_3d: bool = false,
    lod_min: f32 = -1000,
    lod_max: f32 = 1000,
    compare_mode: c_int = 0,
    compare_func: c_int = 0x0201,
    max_anisotropy: f32 = 1,
};
const Renderbuffer = struct {
    alive: bool = false,
    format: c_int = 0,
    w: c_int = 0,
    h: c_int = 0,
    depth: ?[*]f32 = null,
    stencil: ?[*]u8 = null,
    pixels: ?[*]u32 = null,
    fpixels: ?[*]f32 = null,
    ipixels: ?[*]u32 = null,
};
const Framebuffer = struct {
    alive: bool = false,
    texture: c_uint = 0,
    cube_face: c_int = -1,
    depth: ?[*]f32 = null,
    stencil: ?[*]u8 = null,
    dw: c_int = 0,
    dh: c_int = 0,
    depth_rb: c_uint = 0,
    stencil_rb: c_uint = 0,
    color_rb: c_uint = 0,
    color_textures: [4]c_uint = @splat(0),
    color_levels: [4]c_int = @splat(0),
};
const Attrib = struct {
    enabled: bool = false,
    divisor: c_uint = 0,
    is_integer: bool = false,
    size: c_int = 4,
    type: c_int = 0x1406,
    normalized: bool = false,
    stride: c_int = 0,
    offset: usize = 0,
    buffer: c_uint = 0,
    constant: [4]f32 = .{ 0, 0, 0, 1 },
};
var gl_pixel_version: u64 = 1;
export fn if_gl_pixel_version() callconv(.c) u64 { return gl_pixel_version; }
const Gl = struct {
    w: c_int = 0,
    h: c_int = 0,
    es_version: c_int = 1,
    pixels: ?[*]u32 = null,
    depth: ?[*]f32 = null,
    stencil: ?[*]u8 = null,
    vp_x: c_int = 0,
    vp_y: c_int = 0,
    vp_w: c_int = 0,
    vp_h: c_int = 0,
    sc_x: c_int = 0,
    sc_y: c_int = 0,
    sc_w: c_int = 0,
    sc_h: c_int = 0,
    clear_color: [4]f32 = .{ 0, 0, 0, 0 },
    clear_depth: f32 = 1,
    clear_stencil: c_int = 0,
    stencil_test: bool = false,
    stencil_func: [2]c_int = .{ 0x0207, 0x0207 },
    stencil_ref: [2]c_int = .{ 0, 0 },
    stencil_value_mask: [2]c_uint = .{ 0xFF, 0xFF },
    stencil_write_mask: [2]c_uint = .{ 0xFF, 0xFF },
    stencil_sfail: [2]c_int = .{ 0x1E00, 0x1E00 },
    stencil_dpfail: [2]c_int = .{ 0x1E00, 0x1E00 },
    stencil_dppass: [2]c_int = .{ 0x1E00, 0x1E00 },
    blend_eq_rgb: c_int = 0x8006,
    blend_eq_a: c_int = 0x8006,
    depth_near: f32 = 0,
    depth_far: f32 = 1,
    polygon_offset: bool = false,
    polygon_factor: f32 = 0,
    polygon_units: f32 = 0,
    sample_alpha_to_coverage: bool = false,
    sample_coverage: bool = false,
    sample_coverage_value: f32 = 1,
    sample_coverage_invert: bool = false,
    dither: bool = true,
    unpack_flip_y: bool = false,
    unpack_premultiply: bool = false,
    pack_alignment: c_int = 4,
    unpack_alignment: c_int = 4,
    depth_test: bool = false,
    blend: bool = false,
    cull: bool = false,
    scissor: bool = false,
    depth_func: c_int = 0x0201,
    depth_write: bool = true,
    blend_src: c_int = 1,
    blend_dst: c_int = 0,
    blend_src_a: c_int = 1,
    blend_dst_a: c_int = 0,
    color_mask: [4]bool = .{ true, true, true, true },
    cull_face: c_int = 0x0405,
    front_face: c_int = 0x0901,
    line_width: f32 = 1,
    err_code: c_int = 0,
    buffers: ?[*]Buffer = null,
    buffer_len: usize = 0,
    buffer_cap: usize = 0,
    textures: ?[*]Texture = null,
    texture_len: usize = 0,
    texture_cap: usize = 0,
    shaders: ?[*]Shader = null,
    shader_len: usize = 0,
    shader_cap: usize = 0,
    programs: ?[*]Program = null,
    program_len: usize = 0,
    program_cap: usize = 0,
    framebuffers: ?[*]Framebuffer = null,
    fb_len: usize = 0,
    fb_cap: usize = 0,
    renderbuffers: ?[*]Renderbuffer = null,
    rb_len: usize = 0,
    rb_cap: usize = 0,
    bound_rb: c_uint = 0,
    bound_array: c_uint = 0,
    bound_element: c_uint = 0,
    bound_texture: [8]c_uint = .{ 0, 0, 0, 0, 0, 0, 0, 0 },
    bound_cube: [8]c_uint = .{ 0, 0, 0, 0, 0, 0, 0, 0 },
    bound_array_tex: [8]c_uint = @splat(0),
    bound_3d_tex: [8]c_uint = @splat(0),
    rasterizer_discard: bool = false,
    active_unit: usize = 0,
    bound_fb: c_uint = 0,
    current_program: c_uint = 0,
    attribs: [16]Attrib = @splat(.{}),
    blend_color: [4]f32 = .{ 0, 0, 0, 0 },
    vaos: ?[*]Vao = null,
    vao_len: usize = 0,
    vao_cap: usize = 0,
    bound_vao: c_uint = 0,
    def_attribs: [16]Attrib = @splat(.{}),
    def_element: c_uint = 0,
    draw_buffers: [4]c_int = .{ 0x8CE0, 0, 0, 0 },
    read_buffer: c_int = 0x8CE0,
    frag_outs: [4]Value = @splat(.{ .n = 4 }),
    tf_active: bool = false,
    tf_buffer: c_uint = 0,
    tf_offset: usize = 0,
    tf_offsets: [8]usize = @splat(0),
    bound_uniform: c_uint = 0,
    bound_tf: c_uint = 0,
    ubo_bindings: [8]c_uint = @splat(0),
    tf_bindings: [8]c_uint = @splat(0),
    samplers: ?[*]GlSampler = null,
    sampler_len: usize = 0,
    sampler_cap: usize = 0,
    bound_sampler: [8]c_uint = @splat(0),
    queries: ?[*]GlQuery = null,
    query_len: usize = 0,
    query_cap: usize = 0,
    active_query_samples: c_uint = 0,
    active_query_prims: c_uint = 0,
    active_query_tf: c_uint = 0,
    active_query_timer: c_uint = 0,
    res_bytes: u64 = 0,
    res_valid: bool = false,
    res_calls: usize = 0,
    buffer_free: IdFreeList = .{},
    texture_free: IdFreeList = .{},
    shader_free: IdFreeList = .{},
    program_free: IdFreeList = .{},
    fb_free: IdFreeList = .{},
    rb_free: IdFreeList = .{},
    vao_free: IdFreeList = .{},
    sampler_free: IdFreeList = .{},
    query_free: IdFreeList = .{},
    alive: bool = false,
};
var gl_quarantine: [32]?*Gl = @splat(null);
var gl_quarantine_next: usize = 0;
const GlSampler = struct {
    alive: bool = false,
    wrap_s: c_int = 0x812F,
    wrap_t: c_int = 0x812F,
    wrap_r: c_int = 0x812F,
    mag: c_int = 0x2601,
    min: c_int = 0x2703,
    lod_min: f32 = -1000,
    lod_max: f32 = 1000,
    compare_mode: c_int = 0,
    compare_func: c_int = 0x0201,
    max_anisotropy: f32 = 1,
};
const GlQuery = struct {
    alive: bool = false,
    target: c_int = 0,
    result: u64 = 0,
    available: bool = false,
    active: bool = false,
    start_ns: u64 = 0,
};
const Vao = struct {
    alive: bool = false,
    attribs: [16]Attrib = @splat(.{}),
    bound_element: c_uint = 0,
};
fn getVao(gl: *Gl, id: c_uint) ?*Vao {
    if (id == 0 or id > gl.vao_len) return null;
    const v = &(gl.vaos orelse return null)[id - 1];
    if (!v.alive) return null;
    return v;
}
fn setError(gl: *Gl, e: c_int) void {
    if (gl.err_code == 0) gl.err_code = e;
}
fn getBuffer(gl: *Gl, id: c_uint) ?*Buffer {
    if (id == 0 or id > gl.buffer_len) return null;
    const b = &(gl.buffers orelse return null)[id - 1];
    if (!b.alive) return null;
    return b;
}
fn getTexture(gl: *Gl, id: c_uint) ?*Texture {
    if (id == 0 or id > gl.texture_len) return null;
    const t = &(gl.textures orelse return null)[id - 1];
    if (!t.alive) return null;
    return t;
}
fn getShader(gl: *Gl, id: c_uint) ?*Shader {
    if (id == 0 or id > gl.shader_len) return null;
    const s = &(gl.shaders orelse return null)[id - 1];
    if (!s.alive) return null;
    return s;
}
fn getProgram(gl: *Gl, id: c_uint) ?*Program {
    if (id == 0 or id > gl.program_len) return null;
    const p = &(gl.programs orelse return null)[id - 1];
    if (!p.alive) return null;
    return p;
}
fn getRb(gl: *Gl, id: c_uint) ?*Renderbuffer {
    if (id == 0 or id > gl.rb_len) return null;
    const r = &(gl.renderbuffers orelse return null)[id - 1];
    if (!r.alive) return null;
    return r;
}
fn getGlSampler(gl: *Gl, id: c_uint) ?*GlSampler {
    if (id == 0 or id > gl.sampler_len) return null;
    const smp = &(gl.samplers orelse return null)[id - 1];
    if (!smp.alive) return null;
    return smp;
}
fn getGlQuery(gl: *Gl, id: c_uint) ?*GlQuery {
    if (id == 0 or id > gl.query_len) return null;
    const q = &(gl.queries orelse return null)[id - 1];
    if (!q.alive) return null;
    return q;
}
const SavedTexParams = struct { wrap_s: c_int, wrap_t: c_int, wrap_r: c_int, mag: c_int, min: c_int, lod_min: f32, lod_max: f32, compare_mode: c_int, compare_func: c_int, max_anisotropy: f32, applied: bool };
fn applySampler(gl: *Gl, unit: usize, tex: *Texture) SavedTexParams {
    const saved = SavedTexParams{ .wrap_s = tex.wrap_s, .wrap_t = tex.wrap_t, .wrap_r = tex.wrap_r, .mag = tex.mag, .min = tex.min, .lod_min = tex.lod_min, .lod_max = tex.lod_max, .compare_mode = tex.compare_mode, .compare_func = tex.compare_func, .max_anisotropy = tex.max_anisotropy, .applied = false };
    if (unit >= 8) return saved;
    const smp = getGlSampler(gl, gl.bound_sampler[unit]) orelse return saved;
    tex.wrap_s = smp.wrap_s;
    tex.wrap_t = smp.wrap_t;
    tex.wrap_r = smp.wrap_r;
    tex.mag = smp.mag;
    tex.min = smp.min;
    tex.lod_min = smp.lod_min;
    tex.lod_max = smp.lod_max;
    tex.compare_mode = smp.compare_mode;
    tex.compare_func = smp.compare_func;
    tex.max_anisotropy = smp.max_anisotropy;
    var out = saved;
    out.applied = true;
    return out;
}
fn restoreSampler(tex: *Texture, saved: SavedTexParams) void {
    if (!saved.applied) return;
    tex.wrap_s = saved.wrap_s;
    tex.wrap_t = saved.wrap_t;
    tex.wrap_r = saved.wrap_r;
    tex.mag = saved.mag;
    tex.min = saved.min;
    tex.lod_min = saved.lod_min;
    tex.lod_max = saved.lod_max;
    tex.compare_mode = saved.compare_mode;
    tex.compare_func = saved.compare_func;
    tex.max_anisotropy = saved.max_anisotropy;
}
fn glCompareDepth(func: c_int, ref: f32, depth: f32) f32 {
    const ok = switch (func) {
        0x0200 => false,
        0x0201 => ref < depth,
        0x0202 => ref == depth,
        0x0203 => ref <= depth,
        0x0204 => ref > depth,
        0x0205 => ref != depth,
        0x0206 => ref >= depth,
        0x0207 => true,
        else => ref <= depth,
    };
    return if (ok) 1 else 0;
}
fn glEffectiveLod(tex: *const Texture, lod_val: f32) f32 {
    var l = lod_val;
    if (!(l == l)) l = 0;
    if (l > 64) l = 64;
    if (l < -64) l = -64;
    if (tex.max_anisotropy > 1 and l > 0) {
        l -= logf(@min(tex.max_anisotropy, 16.0)) / logf(2.0);
        if (l < 0) l = 0;
    }
    if (l < tex.lod_min) l = tex.lod_min;
    if (l > tex.lod_max) l = tex.lod_max;
    return l;
}
fn glExplicitLodVal(tex: *const Texture, lod: f32) f32 {
    var l = lod;
    if (!(l == l)) l = 0;
    if (l > 64) l = 64;
    if (l < -64) l = -64;
    if (tex.lod_min == tex.lod_min and l < tex.lod_min) l = tex.lod_min;
    if (tex.lod_max == tex.lod_max and l > tex.lod_max) l = tex.lod_max;
    return l;
}
fn getFb(gl: *Gl, id: c_uint) ?*Framebuffer {
    if (id == 0 or id > gl.fb_len) return null;
    const f = &(gl.framebuffers orelse return null)[id - 1];
    if (!f.alive) return null;
    return f;
}
const Target = struct {
    pixels: ?[*]u32 = null,
    fpixels: ?[*]f32 = null,
    ipixels: ?[*]u32 = null,
    depth: ?[*]f32 = null,
    stencil: ?[*]u8 = null,
    w: c_int = 0,
    h: c_int = 0,
    format: c_int = 0,
    extra: [3]?[*]u32 = @splat(null),
    extra_f: [3]?[*]f32 = @splat(null),
    extra_i: [3]?[*]u32 = @splat(null),
    extra_format: [3]c_int = @splat(0),
};
fn currentTarget(gl: *Gl) Target {
    if (gl.bound_fb != 0) {
        if (getFb(gl, gl.bound_fb)) |fb| {
            var lv = TexLevel{};
            var have = false;
            var target_format: c_int = 0;
            var primary_tex_id: c_uint = 0;
            const db0_raw = gl.draw_buffers[0];
            const primary_none = db0_raw == 0 or db0_raw < 0x8CE0 or db0_raw > 0x8CE3;
            if (!primary_none and db0_raw == 0x8CE0 and fb.color_rb != 0) {
                if (getRb(gl, fb.color_rb)) |rb| {
                    lv = .{ .pixels = rb.pixels, .fpixels = rb.fpixels, .ipixels = rb.ipixels, .w = rb.w, .h = rb.h, .format = rb.format };
                    have = rb.pixels != null or rb.fpixels != null or rb.ipixels != null;
                    target_format = rb.format;
                }
            } else if (!primary_none) {
                var primary_tex: c_uint = 0;
                const db0 = gl.draw_buffers[0];
                if (db0 >= 0x8CE0 and db0 <= 0x8CE3) {
                    primary_tex = fb.color_textures[@intCast(db0 - 0x8CE0)];
                    if (primary_tex == 0 and db0 == 0x8CE0) primary_tex = fb.texture;
                }
                primary_tex_id = primary_tex;
                if (getTexture(gl, primary_tex)) |tex| {
                    const plvl: usize = @intCast(@min(@max(fb.color_levels[@intCast(db0 - 0x8CE0)], 0), 14));
                    if (fb.cube_face >= 0 and fb.cube_face < 6 and primary_tex == fb.texture) {
                        if (plvl < tex.cube_level_count) {
                            lv = tex.cube[@intCast(fb.cube_face)][plvl];
                            have = lv.pixels != null or lv.fpixels != null or lv.ipixels != null;
                        }
                    } else if (plvl < tex.level_count) {
                        lv = tex.levels[plvl];
                        have = lv.pixels != null or lv.fpixels != null or lv.ipixels != null;
                    }
                    target_format = if (lv.format != 0) lv.format else tex.format;
                }
            }
            var extra: [3]?[*]u32 = @splat(null);
            var extra_f: [3]?[*]f32 = @splat(null);
            var extra_i: [3]?[*]u32 = @splat(null);
            var extra_format: [3]c_int = @splat(0);
            var extra_ids: [3]c_uint = @splat(0);
            var tw: c_int = if (have) lv.w else 0;
            var th: c_int = if (have) lv.h else 0;
            for (1..4) |di| {
                const db = gl.draw_buffers[di];
                if (db < 0x8CE0 or db > 0x8CE3) continue;
                const tid = fb.color_textures[@intCast(db - 0x8CE0)];
                if (tid == 0 or tid == primary_tex_id) continue;
                var dup = false;
                for (0..3) |ei| {
                    if (extra_ids[ei] == tid) dup = true;
                }
                if (dup) continue;
                if (getTexture(gl, tid)) |tex| {
                    const elvl: usize = @intCast(@min(@max(fb.color_levels[@intCast(db - 0x8CE0)], 0), 14));
                    const elv = if (fb.cube_face >= 0 and fb.cube_face < 6 and tid == fb.texture) (if (elvl < tex.cube_level_count) tex.cube[@intCast(fb.cube_face)][elvl] else continue) else if (elvl < tex.level_count) tex.levels[elvl] else continue;
                    if (elv.pixels == null and elv.fpixels == null and elv.ipixels == null) continue;
                    if (tw == 0) {
                        tw = elv.w;
                        th = elv.h;
                    }
                    if (elv.w != tw or elv.h != th) continue;
                    extra[di - 1] = elv.pixels;
                    extra_f[di - 1] = elv.fpixels;
                    extra_i[di - 1] = elv.ipixels;
                    extra_format[di - 1] = if (elv.format != 0) elv.format else tex.format;
                    extra_ids[di - 1] = tid;
                }
            }
            const have_extra = extra[0] != null or extra[1] != null or extra[2] != null or extra_f[0] != null or extra_f[1] != null or extra_f[2] != null or extra_i[0] != null or extra_i[1] != null or extra_i[2] != null;
            if (have or have_extra) {
                var depth: ?[*]f32 = null;
                var stencil: ?[*]u8 = null;
                if (fb.depth_rb != 0) {
                    if (getRb(gl, fb.depth_rb)) |rb| {
                        if (rb.w == tw and rb.h == th) depth = rb.depth;
                    }
                }
                if (fb.stencil_rb != 0) {
                    if (getRb(gl, fb.stencil_rb)) |rb| {
                        if (rb.w == tw and rb.h == th) stencil = rb.stencil;
                    }
                }
                if (depth == null or stencil == null) {
                    if (fb.depth == null or fb.stencil == null or fb.dw != tw or fb.dh != th) {
                        const n = @as(usize, @intCast(if (tw > 0) tw else 0)) * @as(usize, @intCast(if (th > 0) th else 0));
                        var old_auto: usize = 0;
                        if (fb.dw > 0 and fb.dh > 0) {
                            const on = @as(usize, @intCast(fb.dw)) * @as(usize, @intCast(fb.dh));
                            if (fb.depth != null) old_auto += on * 4;
                            if (fb.stencil != null) old_auto += on;
                        }
                        if (n > 0 and glBudgetAllows(gl, n * 5, old_auto)) {
                            const raw = c.malloc(n * @sizeOf(f32));
                            const sraw = c.calloc(n, 1);
                            if (raw != null and sraw != null) {
                                c.free(@ptrCast(fb.depth));
                                c.free(@ptrCast(fb.stencil));
                                fb.depth = @ptrCast(@alignCast(raw.?));
                                fb.stencil = @ptrCast(sraw.?);
                                fb.dw = tw;
                                fb.dh = th;
                                for (0..n) |i| (fb.depth orelse unreachable)[i] = 1;
                            } else {
                                c.free(raw);
                                c.free(sraw);
                            }
                        }
                    }
                    if (depth == null and fb.dw == tw and fb.dh == th) depth = fb.depth;
                    if (stencil == null and fb.dw == tw and fb.dh == th) stencil = fb.stencil;
                }
                return .{ .pixels = if (have) lv.pixels else null, .fpixels = if (have) lv.fpixels else null, .ipixels = if (have) lv.ipixels else null, .depth = depth, .stencil = stencil, .w = tw, .h = th, .format = target_format, .extra = extra, .extra_f = extra_f, .extra_i = extra_i, .extra_format = extra_format };
            }
            var dw2: c_int = 0;
            var dh2: c_int = 0;
            var dptr: ?[*]f32 = null;
            var sptr: ?[*]u8 = null;
            if (fb.depth_rb != 0) {
                if (getRb(gl, fb.depth_rb)) |rb| {
                    if (rb.depth != null or rb.stencil != null) {
                        dw2 = rb.w;
                        dh2 = rb.h;
                        dptr = rb.depth;
                        sptr = rb.stencil;
                    }
                }
            }
            if (fb.stencil_rb != 0) {
                if (getRb(gl, fb.stencil_rb)) |rb| {
                    if (rb.stencil != null and (dw2 == 0 or (rb.w == dw2 and rb.h == dh2))) {
                        dw2 = rb.w;
                        dh2 = rb.h;
                        sptr = rb.stencil;
                    }
                }
            }
            if (dw2 > 0 and dh2 > 0 and (dptr != null or sptr != null)) return .{ .depth = dptr, .stencil = sptr, .w = dw2, .h = dh2 };
            return .{};
        }
    }
    if (gl.draw_buffers[0] != 0x0405) return .{ .w = gl.w, .h = gl.h };
    return .{ .pixels = gl.pixels, .depth = gl.depth, .stencil = gl.stencil, .w = gl.w, .h = gl.h };
}
fn currentReadTarget(gl: *Gl) Target {
    if (gl.bound_fb == 0) {
        if (gl.read_buffer == 0) return .{ .w = gl.w, .h = gl.h };
        const saved = gl.draw_buffers;
        gl.draw_buffers = .{ 0x0405, 0, 0, 0 };
        const target = currentTarget(gl);
        gl.draw_buffers = saved;
        return target;
    }
    const saved = gl.draw_buffers;
    gl.draw_buffers = .{ gl.read_buffer, 0, 0, 0 };
    const target = currentTarget(gl);
    gl.draw_buffers = saved;
    return target;
}
const NK = struct {
    const block: c_int = 1;
    const decl: c_int = 2;
    const expr_stmt: c_int = 3;
    const assign: c_int = 4;
    const if_stmt: c_int = 5;
    const for_stmt: c_int = 6;
    const while_stmt: c_int = 7;
    const return_stmt: c_int = 8;
    const break_stmt: c_int = 9;
    const continue_stmt: c_int = 10;
    const discard_stmt: c_int = 11;
    const decl_list: c_int = 12;
    const literal: c_int = 20;
    const ident: c_int = 21;
    const binary: c_int = 22;
    const unary: c_int = 23;
    const ternary: c_int = 24;
    const call: c_int = 25;
    const index: c_int = 26;
    const swizzle: c_int = 27;
    const pre_inc: c_int = 28;
    const post_inc: c_int = 29;
};
const OP = struct {
    const add: c_int = 1;
    const sub: c_int = 2;
    const mul: c_int = 3;
    const div: c_int = 4;
    const mod: c_int = 5;
    const lt: c_int = 6;
    const le: c_int = 7;
    const gt: c_int = 8;
    const ge: c_int = 9;
    const eq: c_int = 10;
    const ne: c_int = 11;
    const and_op: c_int = 12;
    const or_op: c_int = 13;
    const neg: c_int = 14;
    const not_op: c_int = 15;
    const bit_and: c_int = 16;
    const bit_or: c_int = 17;
    const bit_xor: c_int = 18;
    const shl: c_int = 19;
    const shr: c_int = 20;
};
const Tok = struct {
    kind: c_int = 0,
    start: usize = 0,
    len: usize = 0,
    num: f32 = 0,
};
const Parser = struct {
    src: [*]const u8,
    len: usize,
    pos: usize = 0,
    shader: *Shader,
    failed: bool = false,
    peeked: bool = false,
    peek_tok: Tok = .{},
};
fn isAlpha(ch: u8) bool {
    return (ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z') or ch == '_';
}
fn isDigit(ch: u8) bool {
    return ch >= '0' and ch <= '9';
}
fn lexNext(p: *Parser) Tok {
    while (p.pos < p.len) {
        const ch = p.src[p.pos];
        if (ch == ' ' or ch == '\t' or ch == '\n' or ch == '\r') {
            p.pos += 1;
            continue;
        }
        if (ch == '#' ) {
            while (p.pos < p.len and p.src[p.pos] != '\n') p.pos += 1;
            continue;
        }
        if (ch == '/' and p.pos + 1 < p.len and p.src[p.pos + 1] == '/') {
            while (p.pos < p.len and p.src[p.pos] != '\n') p.pos += 1;
            continue;
        }
        if (ch == '/' and p.pos + 1 < p.len and p.src[p.pos + 1] == '*') {
            p.pos += 2;
            while (p.pos + 1 < p.len and !(p.src[p.pos] == '*' and p.src[p.pos + 1] == '/')) p.pos += 1;
            if (p.pos + 1 < p.len) p.pos += 2;
            continue;
        }
        break;
    }
    if (p.pos >= p.len) return .{ .kind = 0, .start = p.pos, .len = 0 };
    const start = p.pos;
    const ch = p.src[p.pos];
    if (isAlpha(ch)) {
        while (p.pos < p.len and (isAlpha(p.src[p.pos]) or isDigit(p.src[p.pos]))) p.pos += 1;
        return .{ .kind = 1, .start = start, .len = p.pos - start };
    }
    if (isDigit(ch) or (ch == '.' and p.pos + 1 < p.len and isDigit(p.src[p.pos + 1]))) {
        var seen_dot = false;
        var seen_exp = false;
        while (p.pos < p.len) {
            const d = p.src[p.pos];
            if (isDigit(d)) {
                p.pos += 1;
            } else if (d == '.' and !seen_dot and !seen_exp) {
                seen_dot = true;
                p.pos += 1;
            } else if ((d == 'e' or d == 'E') and !seen_exp) {
                seen_exp = true;
                p.pos += 1;
                if (p.pos < p.len and (p.src[p.pos] == '+' or p.src[p.pos] == '-')) p.pos += 1;
            } else break;
        }
        var buf: [64]u8 = @splat(0);
        const n = if (p.pos - start > 63) 63 else p.pos - start;
        _ = c.memcpy(&buf, p.src + start, n);
        return .{ .kind = 2, .start = start, .len = p.pos - start, .num = @floatCast(c.strtod(@ptrCast(&buf), null)) };
    }
    const two = if (p.pos + 1 < p.len) p.src[p.pos + 1] else 0;
    const pairs = [_][2]u8{ .{ '<', '=' }, .{ '>', '=' }, .{ '=', '=' }, .{ '!', '=' }, .{ '&', '&' }, .{ '|', '|' }, .{ '+', '+' }, .{ '-', '-' }, .{ '+', '=' }, .{ '-', '=' }, .{ '*', '=' }, .{ '/', '=' }, .{ '%', '=' }, .{ '<', '<' }, .{ '>', '>' } };
    for (pairs) |pr| {
        if (ch == pr[0] and two == pr[1]) {
            p.pos += 2;
            return .{ .kind = 3, .start = start, .len = 2 };
        }
    }
    p.pos += 1;
    return .{ .kind = 3, .start = start, .len = 1 };
}
fn tokText(p: *Parser, t: Tok) []const u8 {
    return p.src[t.start .. t.start + t.len];
}
fn peek(p: *Parser) Tok {
    if (!p.peeked) {
        p.peek_tok = lexNext(p);
        p.peeked = true;
    }
    return p.peek_tok;
}
fn nextTok(p: *Parser) Tok {
    const t = peek(p);
    p.peeked = false;
    return t;
}
fn peekIs(p: *Parser, s: []const u8) bool {
    return nameEq(tokText(p, peek(p)), s);
}
fn eat(p: *Parser, s: []const u8) bool {
    if (peekIs(p, s)) {
        _ = nextTok(p);
        return true;
    }
    return false;
}
fn expect(p: *Parser, s: []const u8) bool {
    if (eat(p, s)) return true;
    p.failed = true;
    return false;
}
fn newNode(p: *Parser, kind: c_int) i32 {
    const sh = p.shader;
    if (!ensureCap(Node, &sh.nodes, sh.node_len, &sh.node_cap, 262144)) {
        p.failed = true;
        return -1;
    }
    const nodes = sh.nodes orelse return -1;
    nodes[sh.node_len] = .{ .kind = kind };
    sh.node_len += 1;
    return @intCast(sh.node_len - 1);
}
fn nodePtr(p: *Parser, idx: i32) *Node {
    const nodes = p.shader.nodes orelse unreachable;
    return &nodes[@intCast(idx)];
}
const TypeInfo = struct { n: u8 = 1, mat_n: u8 = 0, sampler: bool = false, sampler_kind: u8 = 0, is_void: bool = false, ok: bool = false };
fn typeInfo(name: []const u8) TypeInfo {
    if (nameEq(name, "float") or nameEq(name, "int") or nameEq(name, "bool") or nameEq(name, "uint")) return .{ .n = 1, .ok = true };
    if (nameEq(name, "vec2") or nameEq(name, "ivec2") or nameEq(name, "bvec2")) return .{ .n = 2, .ok = true };
    if (nameEq(name, "vec3") or nameEq(name, "ivec3") or nameEq(name, "bvec3")) return .{ .n = 3, .ok = true };
    if (nameEq(name, "vec4") or nameEq(name, "ivec4") or nameEq(name, "bvec4")) return .{ .n = 4, .ok = true };
    if (nameEq(name, "mat2")) return .{ .n = 2, .mat_n = 2, .ok = true };
    if (nameEq(name, "mat3")) return .{ .n = 3, .mat_n = 3, .ok = true };
    if (nameEq(name, "mat4")) return .{ .n = 4, .mat_n = 4, .ok = true };
    if (nameEq(name, "sampler2DArrayShadow")) return .{ .n = 1, .sampler = true, .sampler_kind = 6, .ok = true };
    if (nameEq(name, "sampler2DArray") or nameEq(name, "isampler2DArray") or nameEq(name, "usampler2DArray")) return .{ .n = 1, .sampler = true, .sampler_kind = 2, .ok = true };
    if (nameEq(name, "sampler3D") or nameEq(name, "isampler3D") or nameEq(name, "usampler3D")) return .{ .n = 1, .sampler = true, .sampler_kind = 3, .ok = true };
    if (nameEq(name, "samplerCubeShadow")) return .{ .n = 1, .sampler = true, .sampler_kind = 5, .ok = true };
    if (nameEq(name, "samplerCube") or nameEq(name, "isamplerCube") or nameEq(name, "usamplerCube")) return .{ .n = 1, .sampler = true, .sampler_kind = 1, .ok = true };
    if (nameEq(name, "sampler2DShadow")) return .{ .n = 1, .sampler = true, .sampler_kind = 4, .ok = true };
    if (nameEq(name, "sampler2D") or nameEq(name, "isampler2D") or nameEq(name, "usampler2D")) return .{ .n = 1, .sampler = true, .ok = true };
    if (nameEq(name, "uvec2")) return .{ .n = 2, .ok = true };
    if (nameEq(name, "uvec3")) return .{ .n = 3, .ok = true };
    if (nameEq(name, "uvec4")) return .{ .n = 4, .ok = true };
    if (nameEq(name, "mat2x2") or nameEq(name, "mat2x3") or nameEq(name, "mat2x4")) return .{ .n = 2, .mat_n = 2, .ok = true };
    if (nameEq(name, "mat3x2") or nameEq(name, "mat3x3") or nameEq(name, "mat3x4")) return .{ .n = 3, .mat_n = 3, .ok = true };
    if (nameEq(name, "mat4x2") or nameEq(name, "mat4x3") or nameEq(name, "mat4x4")) return .{ .n = 4, .mat_n = 4, .ok = true };
    if (nameEq(name, "void")) return .{ .n = 0, .is_void = true, .ok = true };
    return .{};
}
fn isQualifier(s: []const u8) bool {
    return nameEq(s, "const") or nameEq(s, "attribute") or nameEq(s, "varying") or nameEq(s, "uniform") or nameEq(s, "in") or nameEq(s, "out") or nameEq(s, "inout") or nameEq(s, "highp") or nameEq(s, "mediump") or nameEq(s, "lowp") or nameEq(s, "flat") or nameEq(s, "smooth") or nameEq(s, "invariant");
}
fn storageOf(s: []const u8) c_int {
    if (nameEq(s, "attribute") or nameEq(s, "in")) return 1;
    if (nameEq(s, "varying")) return 2;
    if (nameEq(s, "uniform")) return 3;
    if (nameEq(s, "const")) return 4;
    if (nameEq(s, "out")) return 2;
    return 0;
}
fn parseExpr(p: *Parser) i32 {
    return parseAssign(p);
}
fn parseAssign(p: *Parser) i32 {
    const lhs = parseTernary(p);
    if (lhs < 0) return -1;
    const ops = [_]struct { s: []const u8, op: c_int }{
        .{ .s = "=", .op = 0 },
        .{ .s = "+=", .op = OP.add },
        .{ .s = "-=", .op = OP.sub },
        .{ .s = "*=", .op = OP.mul },
        .{ .s = "/=", .op = OP.div },
        .{ .s = "%=", .op = OP.mod },
    };
    for (ops) |o| {
        if (peekIs(p, o.s)) {
            _ = nextTok(p);
            const rhs = parseAssign(p);
            const nd = newNode(p, NK.assign);
            if (nd < 0) return -1;
            nodePtr(p, nd).aux = o.op;
            nodePtr(p, nd).a = lhs;
            nodePtr(p, nd).b = rhs;
            return nd;
        }
    }
    return lhs;
}
fn parseTernary(p: *Parser) i32 {
    const cond = parseBinary(p, 0);
    if (cond < 0) return -1;
    if (eat(p, "?")) {
        const a = parseExpr(p);
        _ = expect(p, ":");
        const b = parseTernary(p);
        const nd = newNode(p, NK.ternary);
        if (nd < 0) return -1;
        nodePtr(p, nd).a = cond;
        nodePtr(p, nd).b = a;
        nodePtr(p, nd).cc = b;
        return nd;
    }
    return cond;
}
fn binaryOp(s: []const u8, level: c_int) c_int {
    if (level == 0) {
        if (nameEq(s, "||")) return OP.or_op;
    } else if (level == 1) {
        if (nameEq(s, "&&")) return OP.and_op;
    } else if (level == 2) {
        if (nameEq(s, "|")) return OP.bit_or;
        if (nameEq(s, "^")) return OP.bit_xor;
        if (nameEq(s, "&")) return OP.bit_and;
    } else if (level == 3) {
        if (nameEq(s, "==")) return OP.eq;
        if (nameEq(s, "!=")) return OP.ne;
    } else if (level == 4) {
        if (nameEq(s, "<")) return OP.lt;
        if (nameEq(s, "<=")) return OP.le;
        if (nameEq(s, ">")) return OP.gt;
        if (nameEq(s, ">=")) return OP.ge;
    } else if (level == 5) {
        if (nameEq(s, "<<")) return OP.shl;
        if (nameEq(s, ">>")) return OP.shr;
    } else if (level == 6) {
        if (nameEq(s, "+")) return OP.add;
        if (nameEq(s, "-")) return OP.sub;
    } else if (level == 7) {
        if (nameEq(s, "*")) return OP.mul;
        if (nameEq(s, "/")) return OP.div;
        if (nameEq(s, "%")) return OP.mod;
    }
    return 0;
}
fn parseBinary(p: *Parser, level: c_int) i32 {
    if (level > 7) return parseUnary(p);
    var lhs = parseBinary(p, level + 1);
    if (lhs < 0) return -1;
    while (true) {
        const op = binaryOp(tokText(p, peek(p)), level);
        if (op == 0) break;
        _ = nextTok(p);
        const rhs = parseBinary(p, level + 1);
        if (rhs < 0) return -1;
        const nd = newNode(p, NK.binary);
        if (nd < 0) return -1;
        nodePtr(p, nd).aux = op;
        nodePtr(p, nd).a = lhs;
        nodePtr(p, nd).b = rhs;
        lhs = nd;
    }
    return lhs;
}
fn parseUnary(p: *Parser) i32 {
    if (eat(p, "-")) {
        const e = parseUnary(p);
        const nd = newNode(p, NK.unary);
        if (nd < 0) return -1;
        nodePtr(p, nd).aux = OP.neg;
        nodePtr(p, nd).a = e;
        return nd;
    }
    if (eat(p, "+")) return parseUnary(p);
    if (eat(p, "!")) {
        const e = parseUnary(p);
        const nd = newNode(p, NK.unary);
        if (nd < 0) return -1;
        nodePtr(p, nd).aux = OP.not_op;
        nodePtr(p, nd).a = e;
        return nd;
    }
    if (peekIs(p, "++") or peekIs(p, "--")) {
        const t = nextTok(p);
        const nd = newNode(p, NK.pre_inc);
        if (nd < 0) return -1;
        nodePtr(p, nd).num = if (nameEq(tokText(p, t), "++")) 1 else -1;
        nodePtr(p, nd).a = parseUnary(p);
        return nd;
    }
    return parsePostfix(p);
}
fn parsePostfix(p: *Parser) i32 {
    var e = parsePrimary(p);
    if (e < 0) return -1;
    while (true) {
        if (eat(p, ".")) {
            const t = nextTok(p);
            if (t.kind != 1) {
                p.failed = true;
                return -1;
            }
            const nd = newNode(p, NK.swizzle);
            if (nd < 0) return -1;
            copyName(&nodePtr(p, nd).name, tokText(p, t));
            nodePtr(p, nd).a = e;
            e = nd;
        } else if (eat(p, "[")) {
            const idx = parseExpr(p);
            _ = expect(p, "]");
            const nd = newNode(p, NK.index);
            if (nd < 0) return -1;
            nodePtr(p, nd).a = e;
            nodePtr(p, nd).b = idx;
            e = nd;
        } else if (peekIs(p, "++") or peekIs(p, "--")) {
            const t = nextTok(p);
            const nd = newNode(p, NK.post_inc);
            if (nd < 0) return -1;
            nodePtr(p, nd).num = if (nameEq(tokText(p, t), "++")) 1 else -1;
            nodePtr(p, nd).a = e;
            e = nd;
        } else break;
    }
    return e;
}
fn parsePrimary(p: *Parser) i32 {
    const t = nextTok(p);
    if (t.kind == 2) {
        const nd = newNode(p, NK.literal);
        if (nd < 0) return -1;
        nodePtr(p, nd).num = t.num;
        return nd;
    }
    if (nameEq(tokText(p, t), "(")) {
        const e = parseExpr(p);
        _ = expect(p, ")");
        return e;
    }
    if (t.kind == 1) {
        const name = tokText(p, t);
        if (nameEq(name, "true") or nameEq(name, "false")) {
            const nd = newNode(p, NK.literal);
            if (nd < 0) return -1;
            nodePtr(p, nd).num = if (nameEq(name, "true")) 1 else 0;
            return nd;
        }
        if (eat(p, "(")) {
            var first: i32 = -1;
            var last: i32 = -1;
            if (!peekIs(p, ")")) {
                while (true) {
                    const arg = parseAssign(p);
                    if (arg < 0) return -1;
                    if (first < 0) first = arg;
                    if (last >= 0) nodePtr(p, last).next = arg;
                    last = arg;
                    if (!eat(p, ",")) break;
                }
            }
            _ = expect(p, ")");
            const nd = newNode(p, NK.call);
            if (nd < 0) return -1;
            copyName(&nodePtr(p, nd).name, name);
            nodePtr(p, nd).a = first;
            return nd;
        }
        const nd = newNode(p, NK.ident);
        if (nd < 0) return -1;
        copyName(&nodePtr(p, nd).name, name);
        return nd;
    }
    p.failed = true;
    return -1;
}
fn parseBlock(p: *Parser) i32 {
    _ = expect(p, "{");
    var first: i32 = -1;
    var last: i32 = -1;
    while (!peekIs(p, "}") and peek(p).kind != 0) {
        const s = parseStatement(p);
        if (s < 0) {
            p.failed = true;
            break;
        }
        if (first < 0) first = s;
        if (last >= 0) nodePtr(p, last).next = s;
        last = s;
    }
    _ = expect(p, "}");
    const nd = newNode(p, NK.block);
    if (nd < 0) return -1;
    nodePtr(p, nd).a = first;
    return nd;
}
fn parseLayoutQualifier(p: *Parser) i32 {
    if (!eat(p, "layout")) return -1;
    var location: i32 = -1;
    if (!eat(p, "(")) return location;
    var depth: usize = 1;
    while (peek(p).kind != 0 and depth > 0) {
        const tok = nextTok(p);
        const text = tokText(p, tok);
        if (nameEq(text, "(")) {
            depth += 1;
        } else if (nameEq(text, ")")) {
            depth -= 1;
        } else if (nameEq(text, "location")) {
            if (eat(p, "=")) {
                const val = nextTok(p);
                if (val.kind == 2) location = safeCInt(val.num);
            }
        }
    }
    return location;
}
fn tryParseDecl(p: *Parser, need_semi: bool) i32 {
    const saved_pos = p.pos;
    const saved_peeked = p.peeked;
    const saved_tok = p.peek_tok;
    var storage: c_int = 0;
    while (isQualifier(tokText(p, peek(p))) or peekIs(p, "layout")) {
        if (peekIs(p, "layout")) {
            _ = parseLayoutQualifier(p);
            continue;
        }
        const q = tokText(p, nextTok(p));
        const st = storageOf(q);
        if (st != 0) storage = st;
    }
    const ti = typeInfo(tokText(p, peek(p)));
    if (!ti.ok or ti.is_void) {
        p.pos = saved_pos;
        p.peeked = saved_peeked;
        p.peek_tok = saved_tok;
        return -2;
    }
    _ = nextTok(p);
    if (peek(p).kind != 1) {
        p.pos = saved_pos;
        p.peeked = saved_peeked;
        p.peek_tok = saved_tok;
        return -2;
    }
    var first: i32 = -1;
    var last: i32 = -1;
    while (true) {
        const name_tok = nextTok(p);
        if (name_tok.kind != 1) {
            p.failed = true;
            return -1;
        }
        var array_len: usize = 0;
        if (eat(p, "[")) {
            const sz = nextTok(p);
            if (sz.kind == 2) array_len = safeUnit(sz.num);
            _ = expect(p, "]");
        }
        var init: i32 = -1;
        if (eat(p, "=")) init = parseAssign(p);
        const nd = newNode(p, NK.decl);
        if (nd < 0) return -1;
        copyName(&nodePtr(p, nd).name, tokText(p, name_tok));
        nodePtr(p, nd).aux = @as(c_int, ti.n) | (@as(c_int, ti.mat_n) << 8) | (storage << 16) | (if (ti.sampler) @as(c_int, 1) << 24 else 0);
        nodePtr(p, nd).num = @floatFromInt(array_len);
        nodePtr(p, nd).a = init;
        if (first < 0) first = nd;
        if (last >= 0) nodePtr(p, last).next = nd;
        last = nd;
        if (!eat(p, ",")) break;
    }
    if (need_semi) _ = expect(p, ";");
    if (first >= 0 and nodePtr(p, first).next >= 0) {
        const nd = newNode(p, NK.decl_list);
        if (nd < 0) return -1;
        nodePtr(p, nd).a = first;
        return nd;
    }
    return first;
}
fn parseStatement(p: *Parser) i32 {
    if (peekIs(p, "{")) return parseBlock(p);
    if (eat(p, ";")) {
        const nd = newNode(p, NK.block);
        return nd;
    }
    if (eat(p, "if")) {
        _ = expect(p, "(");
        const cond = parseExpr(p);
        _ = expect(p, ")");
        const then_s = parseStatement(p);
        var else_s: i32 = -1;
        if (eat(p, "else")) else_s = parseStatement(p);
        const nd = newNode(p, NK.if_stmt);
        if (nd < 0) return -1;
        nodePtr(p, nd).a = cond;
        nodePtr(p, nd).b = then_s;
        nodePtr(p, nd).cc = else_s;
        return nd;
    }
    if (eat(p, "for")) {
        _ = expect(p, "(");
        var init: i32 = -1;
        if (!peekIs(p, ";")) {
            init = tryParseDecl(p, false);
            if (init == -2) init = parseExpr(p);
        }
        _ = expect(p, ";");
        var cond: i32 = -1;
        if (!peekIs(p, ";")) cond = parseExpr(p);
        _ = expect(p, ";");
        var incr: i32 = -1;
        if (!peekIs(p, ")")) incr = parseExpr(p);
        _ = expect(p, ")");
        const body = parseStatement(p);
        const nd = newNode(p, NK.for_stmt);
        if (nd < 0) return -1;
        nodePtr(p, nd).a = init;
        nodePtr(p, nd).b = cond;
        nodePtr(p, nd).cc = incr;
        nodePtr(p, nd).d = body;
        return nd;
    }
    if (eat(p, "while")) {
        _ = expect(p, "(");
        const cond = parseExpr(p);
        _ = expect(p, ")");
        const body = parseStatement(p);
        const nd = newNode(p, NK.while_stmt);
        if (nd < 0) return -1;
        nodePtr(p, nd).a = cond;
        nodePtr(p, nd).b = body;
        return nd;
    }
    if (eat(p, "do")) {
        const body = parseStatement(p);
        _ = expect(p, "while");
        _ = expect(p, "(");
        const cond = parseExpr(p);
        _ = expect(p, ")");
        _ = expect(p, ";");
        const nd = newNode(p, NK.while_stmt);
        if (nd < 0) return -1;
        nodePtr(p, nd).aux = 1;
        nodePtr(p, nd).a = cond;
        nodePtr(p, nd).b = body;
        return nd;
    }
    if (eat(p, "return")) {
        var e: i32 = -1;
        if (!peekIs(p, ";")) e = parseExpr(p);
        _ = expect(p, ";");
        const nd = newNode(p, NK.return_stmt);
        if (nd < 0) return -1;
        nodePtr(p, nd).a = e;
        return nd;
    }
    if (eat(p, "break")) {
        _ = expect(p, ";");
        return newNode(p, NK.break_stmt);
    }
    if (eat(p, "continue")) {
        _ = expect(p, ";");
        return newNode(p, NK.continue_stmt);
    }
    if (eat(p, "discard")) {
        _ = expect(p, ";");
        return newNode(p, NK.discard_stmt);
    }
    const decl = tryParseDecl(p, true);
    if (decl != -2) return decl;
    const e = parseExpr(p);
    if (e < 0) return -1;
    _ = expect(p, ";");
    const nd = newNode(p, NK.expr_stmt);
    if (nd < 0) return -1;
    nodePtr(p, nd).a = e;
    return nd;
}
fn addDecl(sh: *Shader, name: []const u8, storage: c_int, ti: TypeInfo, array_len: usize, location: i32, flat: bool) bool {
    if (!ensureCap(Decl, &sh.decls, sh.decl_len, &sh.decl_cap, 65536)) return false;
    const decls = sh.decls orelse return false;
    decls[sh.decl_len] = .{};
    copyName(&decls[sh.decl_len].name, name);
    decls[sh.decl_len].storage = storage;
    decls[sh.decl_len].n = ti.n;
    decls[sh.decl_len].mat_n = ti.mat_n;
    decls[sh.decl_len].sampler = ti.sampler;
    decls[sh.decl_len].sampler_kind = ti.sampler_kind;
    decls[sh.decl_len].array_len = array_len;
    decls[sh.decl_len].location = location;
    decls[sh.decl_len].flat = flat;
    sh.decl_len += 1;
    return true;
}
fn parseShaderSource(sh: *Shader) bool {
    sh.decl_len = 0;
    sh.node_len = 0;
    sh.func_len = 0;
    const src = sh.source orelse return false;
    var p = Parser{ .src = src, .len = c.strlen(src), .shader = sh };
    while (peek(&p).kind != 0 and !p.failed) {
        if (eat(&p, "precision")) {
            while (peek(&p).kind != 0 and !eat(&p, ";")) _ = nextTok(&p);
            continue;
        }
        if (eat(&p, ";")) continue;
        var storage: c_int = 0;
        var layout_location: i32 = -1;
        var flat = false;
        while (isQualifier(tokText(&p, peek(&p))) or peekIs(&p, "layout")) {
            if (peekIs(&p, "layout")) {
                layout_location = parseLayoutQualifier(&p);
                continue;
            }
            const q = tokText(&p, nextTok(&p));
            if (nameEq(q, "flat")) flat = true;
            var st = storageOf(q);
            if (sh.type == 0x8B30 and nameEq(q, "in")) st = 2;
            if (sh.type == 0x8B30 and nameEq(q, "out")) st = 5;
            if (st != 0) storage = st;
        }
        const type_tok = nextTok(&p);
        const ti = typeInfo(tokText(&p, type_tok));
        if (!ti.ok) {
            p.failed = true;
            break;
        }
        const name_tok = nextTok(&p);
        if (name_tok.kind != 1) {
            p.failed = true;
            break;
        }
        if (eat(&p, "(")) {
            var func = Func{};
            copyName(&func.name, tokText(&p, name_tok));
            func.ret_n = ti.n;
            func.ret_mat = ti.mat_n;
            if (!peekIs(&p, ")") and !peekIs(&p, "void")) {
                while (true) {
                    while (isQualifier(tokText(&p, peek(&p)))) _ = nextTok(&p);
                    const pt = nextTok(&p);
                    const pti = typeInfo(tokText(&p, pt));
                    if (!pti.ok) {
                        p.failed = true;
                        break;
                    }
                    const pn = nextTok(&p);
                    if (func.param_len < 8) {
                        copyName(&func.params[func.param_len].name, tokText(&p, pn));
                        func.params[func.param_len].n = pti.n;
                        func.params[func.param_len].mat_n = pti.mat_n;
                        func.param_len += 1;
                    }
                    if (eat(&p, "[")) {
                        while (peek(&p).kind != 0 and !eat(&p, "]")) _ = nextTok(&p);
                    }
                    if (!eat(&p, ",")) break;
                }
            } else if (peekIs(&p, "void")) {
                _ = nextTok(&p);
            }
            _ = expect(&p, ")");
            if (eat(&p, ";")) continue;
            func.body = parseBlock(&p);
            if (func.body < 0) {
                p.failed = true;
                break;
            }
            if (!ensureCap(Func, &sh.funcs, sh.func_len, &sh.func_cap, 8192)) return false;
            (sh.funcs orelse return false)[sh.func_len] = func;
            sh.func_len += 1;
            continue;
        }
        var cur_name = name_tok;
        while (true) {
            var array_len: usize = 0;
            if (eat(&p, "[")) {
                const sz = nextTok(&p);
                if (sz.kind == 2) array_len = safeUnit(sz.num);
                _ = expect(&p, "]");
            }
            if (eat(&p, "=")) {
                _ = parseAssign(&p);
            }
            if (!addDecl(sh, tokText(&p, cur_name), storage, ti, array_len, layout_location, flat)) return false;
            if (!eat(&p, ",")) break;
            cur_name = nextTok(&p);
            if (cur_name.kind != 1) {
                p.failed = true;
                break;
            }
        }
        _ = expect(&p, ";");
    }
    if (p.failed) return false;
    for (0..sh.func_len) |i| {
        if (nameEq(nameSlice(&(sh.funcs orelse return false)[i].name), "main")) return true;
    }
    return false;
}
const EnvVar = struct {
    name: [48]u8 = @splat(0),
    value: Value = .{},
    arr: ?[*]Value = null,
    arr_len: usize = 0,
    arr_owned: bool = false,
};
const Exec = struct {
    gl: *Gl,
    shader: *Shader,
    vars: [192]EnvVar = @splat(.{}),
    var_len: usize = 0,
    flow: c_int = 0,
    ret: Value = .{},
    discarded: bool = false,
    budget: i64 = 200000,
    depth: c_int = 0,
    lod: f32 = 0,
    deriv_args: [32]Value = @splat(.{}),
    deriv_dx: [32]Value = @splat(.{}),
    deriv_dy: [32]Value = @splat(.{}),
    deriv_count: usize = 0,
    has_deriv: bool = false,
    frag_depth: f32 = -1,
};
fn envFind(ex: *Exec, name: []const u8) ?*EnvVar {
    var i = ex.var_len;
    while (i > 0) {
        i -= 1;
        if (nameEq(nameSlice(&ex.vars[i].name), name)) return &ex.vars[i];
    }
    return null;
}
fn envSet(ex: *Exec, name: []const u8, value: Value) void {
    if (envFind(ex, name)) |v| {
        v.value = value;
        return;
    }
    envDeclare(ex, name, value);
}
fn envDeclare(ex: *Exec, name: []const u8, value: Value) void {
    if (ex.var_len >= 192) return;
    ex.vars[ex.var_len] = .{};
    copyName(&ex.vars[ex.var_len].name, name);
    ex.vars[ex.var_len].value = value;
    ex.var_len += 1;
}
fn swizzleIndex(ch: u8) i32 {
    return switch (ch) {
        'x', 'r', 's' => 0,
        'y', 'g', 't' => 1,
        'z', 'b', 'p' => 2,
        'w', 'a', 'q' => 3,
        else => -1,
    };
}
fn applyBinary(op: c_int, a: Value, b: Value) Value {
    if (a.has_u and b.has_u and a.mat_n == 0 and b.mat_n == 0 and op != OP.and_op and op != OP.or_op) {
        const n: usize = if (a.n > b.n) a.n else b.n;
        const is_cmp = op == OP.lt or op == OP.le or op == OP.gt or op == OP.ge or op == OP.eq or op == OP.ne;
        var r = Value{ .n = @intCast(n), .has_u = !is_cmp, .u_signed = a.u_signed };
        for (0..n) |i| {
            const av = valueBits(a, if (a.n == 1) 0 else i);
            const bv = valueBits(b, if (b.n == 1) 0 else i);
            const ai: i32 = @bitCast(av);
            const bi: i32 = @bitCast(bv);
            const res: u32 = switch (op) {
                OP.add => av +% bv,
                OP.sub => av -% bv,
                OP.mul => av *% bv,
                OP.div => if (bv == 0) 0 else if (a.u_signed) @bitCast(@divTrunc(ai, bi)) else av / bv,
                OP.mod => if (bv == 0) 0 else if (a.u_signed) @bitCast(@rem(ai, bi)) else av % bv,
                OP.bit_and => av & bv,
                OP.bit_or => av | bv,
                OP.bit_xor => av ^ bv,
                OP.shl => av << @intCast(bv & 31),
                OP.shr => if (a.u_signed) @bitCast(ai >> @intCast(bv & 31)) else av >> @intCast(bv & 31),
                OP.lt => if (if (a.u_signed) ai < bi else av < bv) 1 else 0,
                OP.le => if (if (a.u_signed) ai <= bi else av <= bv) 1 else 0,
                OP.gt => if (if (a.u_signed) ai > bi else av > bv) 1 else 0,
                OP.ge => if (if (a.u_signed) ai >= bi else av >= bv) 1 else 0,
                OP.eq => if (av == bv) 1 else 0,
                OP.ne => if (av != bv) 1 else 0,
                else => 0,
            };
            r.u[i] = res;
            r.v[i] = if (is_cmp) @floatFromInt(res) else if (a.u_signed) @floatFromInt(@as(i32, @bitCast(res))) else @floatFromInt(res);
        }
        return r;
    }
    if (op == OP.mul) {
        if (a.mat_n > 0 and b.mat_n > 0 and a.mat_n == b.mat_n) {
            const n: usize = a.mat_n;
            var r = Value{ .n = a.n, .mat_n = a.mat_n };
            for (0..n) |col| {
                for (0..n) |row| {
                    var sum: f32 = 0;
                    for (0..n) |k| sum += a.v[k * n + row] * b.v[col * n + k];
                    r.v[col * n + row] = sum;
                }
            }
            return r;
        }
        if (a.mat_n > 0 and b.mat_n == 0) {
            const n: usize = a.mat_n;
            var r = Value{ .n = @intCast(n) };
            for (0..n) |row| {
                var sum: f32 = 0;
                for (0..n) |k| sum += a.v[k * n + row] * b.v[k];
                r.v[row] = sum;
            }
            return r;
        }
        if (b.mat_n > 0 and a.mat_n == 0) {
            const n: usize = b.mat_n;
            var r = Value{ .n = @intCast(n) };
            for (0..n) |col| {
                var sum: f32 = 0;
                for (0..n) |k| sum += a.v[k] * b.v[col * n + k];
                r.v[col] = sum;
            }
            return r;
        }
    }
    if (a.mat_n > 0 or b.mat_n > 0) {
        const n: usize = if (a.mat_n > 0) @as(usize, a.mat_n) * a.mat_n else @as(usize, b.mat_n) * b.mat_n;
        var r = Value{ .n = if (a.mat_n > 0) a.n else b.n, .mat_n = if (a.mat_n > 0) a.mat_n else b.mat_n };
        for (0..n) |i| {
            const av = if (a.mat_n > 0) a.v[i] else a.v[0];
            const bv = if (b.mat_n > 0) b.v[i] else b.v[0];
            r.v[i] = scalarOp(op, av, bv);
        }
        return r;
    }
    const n: usize = if (a.n > b.n) a.n else b.n;
    var r = Value{ .n = @intCast(n) };
    for (0..n) |i| {
        const av = if (a.n == 1) a.v[0] else a.v[i];
        const bv = if (b.n == 1) b.v[0] else b.v[i];
        r.v[i] = scalarOp(op, av, bv);
    }
    return r;
}
fn scalarOp(op: c_int, a: f32, b: f32) f32 {
    return switch (op) {
        OP.add => a + b,
        OP.sub => a - b,
        OP.mul => a * b,
        OP.div => if (b == 0) 0 else a / b,
        OP.mod => if (b == 0) 0 else a - b * floorf(a / b),
        OP.lt => if (a < b) 1 else 0,
        OP.le => if (a <= b) 1 else 0,
        OP.gt => if (a > b) 1 else 0,
        OP.ge => if (a >= b) 1 else 0,
        OP.eq => if (a == b) 1 else 0,
        OP.ne => if (a != b) 1 else 0,
        OP.and_op => if (a != 0 and b != 0) 1 else 0,
        OP.or_op => if (a != 0 or b != 0) 1 else 0,
        OP.bit_and => @floatFromInt(safeI64(a) & safeI64(b)),
        OP.bit_or => @floatFromInt(safeI64(a) | safeI64(b)),
        OP.bit_xor => @floatFromInt(safeI64(a) ^ safeI64(b)),
        OP.shl => @floatFromInt(safeI64(a) << @intCast(@as(u6, @intCast(safeI64(b) & 63)))),
        OP.shr => @floatFromInt(safeI64(a) >> @intCast(@as(u6, @intCast(safeI64(b) & 63)))),
        else => 0,
    };
}
fn constructValue(name: []const u8, args: [*]const Value, argc: usize) Value {
    const ti = typeInfo(name);
    if (ti.mat_n > 0) {
        const n: usize = ti.mat_n;
        var r = Value{ .n = ti.n, .mat_n = ti.mat_n };
        if (argc == 1 and args[0].mat_n == 0 and args[0].n == 1) {
            for (0..n) |i| r.v[i * n + i] = args[0].v[0];
            return r;
        }
        if (argc == 1 and args[0].mat_n > 0) {
            const m: usize = args[0].mat_n;
            for (0..n) |col| {
                for (0..n) |row| {
                    if (col < m and row < m) {
                        r.v[col * n + row] = args[0].v[col * m + row];
                    } else if (col == row) {
                        r.v[col * n + row] = 1;
                    }
                }
            }
            return r;
        }
        var idx: usize = 0;
        for (0..argc) |ai| {
            const a = args[ai];
            const cnt: usize = if (a.mat_n > 0) @as(usize, a.mat_n) * a.mat_n else a.n;
            for (0..cnt) |k| {
                if (idx < n * n) r.v[idx] = a.v[k];
                idx += 1;
            }
        }
        return r;
    }
    var r = Value{ .n = if (ti.n == 0) 1 else ti.n, .sampler = ti.sampler, .sampler_kind = ti.sampler_kind, .u_signed = argc > 0 and args[0].u_signed };
    var idx: usize = 0;
    for (0..argc) |ai| {
        const a = args[ai];
        const cnt: usize = if (a.mat_n > 0) @as(usize, a.mat_n) * a.mat_n else a.n;
            for (0..cnt) |k| {
                if (idx < r.n) {
                    r.v[idx] = a.v[k];
                    r.u[idx] = valueBits(a, k);
                    if (a.has_u) r.has_u = true;
                }
                idx += 1;
            }
    }
    if (argc == 1 and args[0].n == 1 and r.n > 1) {
        for (0..r.n) |i| {
            r.v[i] = args[0].v[0];
            r.u[i] = valueBits(args[0], 0);
        }
        r.has_u = args[0].has_u;
        r.u_signed = args[0].u_signed;
    }
    return r;
}
fn isPot(n: c_int) bool {
    return n > 0 and (n & (n - 1)) == 0;
}
fn requiredMipLevels(w: c_int, h: c_int) usize {
    var m = if (w > h) w else h;
    var levels: usize = 1;
    while (m > 1) : (m = @divTrunc(m, 2)) levels += 1;
    return levels;
}
fn texBaseLevel(tex: *const Texture) usize {
    if (tex.base_level <= 0) return 0;
    if (tex.base_level > 14) return 14;
    return @intCast(tex.base_level);
}
fn texLevelDim(base: c_int, steps: usize) c_int {
    var d = base;
    for (0..steps) |_| {
        d = @divTrunc(d, 2);
        if (d < 1) d = 1;
    }
    return d;
}
fn texLastLevel(tex: *const Texture, level_count: usize) usize {
    if (level_count == 0) return 0;
    var last = level_count - 1;
    if (tex.max_level >= 0 and tex.max_level < 15 and last > @as(usize, @intCast(tex.max_level))) last = @intCast(tex.max_level);
    const base_idx = texBaseLevel(tex);
    if (last < base_idx) last = @min(base_idx, level_count - 1);
    return last;
}
fn texComplete(gl: *Gl, tex: *Texture, cube: bool) bool {
    const mip = tex.min >= 0x2700 and tex.min <= 0x2703;
    if (glTexIsInteger(tex.format, 0) and (tex.mag == 0x2601 or tex.min == 0x2601 or tex.min == 0x2701 or tex.min == 0x2702 or tex.min == 0x2703)) return false;
    if ((tex.format == 0x8814 or tex.format == 0x8815 or tex.format == 0x822E or tex.format == 0x8230 or tex.format == 0x8CAC or tex.format == 0x8CAD) and (tex.mag == 0x2601 or tex.min == 0x2601 or tex.min == 0x2701 or tex.min == 0x2702 or tex.min == 0x2703)) return false;
    const base_idx = texBaseLevel(tex);
    if (tex.max_level < @as(c_int, @intCast(base_idx))) return false;
    if (cube) {
        if (tex.cube_level_count <= base_idx) return false;
        const base = tex.cube[0][base_idx];
        if ((base.pixels == null and base.fpixels == null and base.ipixels == null) or base.w <= 0 or base.w != base.h) return false;
        var last = base_idx;
        if (mip) {
            last = base_idx + requiredMipLevels(base.w, base.h) - 1;
            if (tex.max_level >= 0 and tex.max_level < 15 and last > @as(usize, @intCast(tex.max_level))) last = @intCast(tex.max_level);
            if (last >= tex.cube_level_count) return false;
        }
        for (0..6) |f| {
            var lv_idx = base_idx;
            while (lv_idx <= last) : (lv_idx += 1) {
                const lv = tex.cube[f][lv_idx];
                if ((lv.pixels == null and lv.fpixels == null and lv.ipixels == null) or lv.w != texLevelDim(base.w, lv_idx - base_idx) or lv.h != texLevelDim(base.h, lv_idx - base_idx)) return false;
                if (lv.format != 0 and base.format != 0 and lv.format != base.format) return false;
            }
        }
        if (gl.es_version < 2 and !isPot(base.w) and (mip or tex.wrap_s == 0x2901 or tex.wrap_t == 0x2901 or tex.wrap_s == 0x8370 or tex.wrap_t == 0x8370)) return false;
        return true;
    }
    if (tex.level_count <= base_idx) return false;
    const base = tex.levels[base_idx];
    if ((base.pixels == null and base.fpixels == null and base.ipixels == null) or base.w <= 0 or base.h <= 0) return false;
    if ((tex.is_array or tex.is_3d) and base.depth <= 0) return false;
    if (mip) {
        var last = base_idx + requiredMipLevels(base.w, base.h) - 1;
        if (tex.is_3d and base.depth > 0) {
            const last_d = base_idx + requiredMipLevels(base.depth, 1) - 1;
            if (last_d > last) last = last_d;
        }
        if (tex.max_level >= 0 and tex.max_level < 15 and last > @as(usize, @intCast(tex.max_level))) last = @intCast(tex.max_level);
        if (last >= tex.level_count) return false;
        var lv_idx = base_idx;
        while (lv_idx <= last) : (lv_idx += 1) {
            const lv = tex.levels[lv_idx];
            const want_depth: c_int = if (tex.is_3d) texLevelDim(base.depth, lv_idx - base_idx) else if (tex.is_array) base.depth else lv.depth;
            if ((lv.pixels == null and lv.fpixels == null and lv.ipixels == null) or lv.w != texLevelDim(base.w, lv_idx - base_idx) or lv.h != texLevelDim(base.h, lv_idx - base_idx) or lv.depth != want_depth) return false;
            if (lv.format != 0 and base.format != 0 and lv.format != base.format) return false;
        }
    }
    if (gl.es_version < 2 and (!isPot(base.w) or !isPot(base.h)) and (mip or tex.wrap_s == 0x2901 or tex.wrap_t == 0x2901 or tex.wrap_s == 0x8370 or tex.wrap_t == 0x8370)) return false;
    return true;
}
fn glIsSrgbFormat(format: c_int) bool {
    return switch (format) {
        0x8C40, 0x8C41, 0x8C42, 0x8C43, 0x8C4C, 0x8C4D, 0x8C4E, 0x8C4F, 0x9275, 0x9277, 0x9279, 0x6F01 => true,
        else => false,
    };
}
fn glSrgbDecodeChan(chan: f32) f32 {
    const x = clampf(chan, 0, 1);
    if (x <= 0.04045) return x / 12.92;
    return powf((x + 0.055) / 1.055, 2.4);
}
fn glSrgbDecodeValue(v: Value) Value {
    var r = v;
    for (0..3) |k| r.v[k] = glSrgbDecodeChan(v.v[k]);
    return r;
}
fn glSrgbEncodeChan(chan: f32) f32 {
    const x = clampf(chan, 0, 1);
    if (x <= 0.0031308) return 12.92 * x;
    return 1.055 * powf(x, 1.0 / 2.4) - 0.055;
}
fn glPackTargetPixel(v: Value, stored: u32, mask: [4]bool, srgb: bool) u32 {
    var out: u32 = 0;
    for (0..4) |i| {
        const shift: u5 = @intCast((3 - i) * 8);
        var byte: u32 = (stored >> shift) & 0xFF;
        if (mask[i]) {
            var chan = clampf(v.v[i], 0, 1);
            if (srgb and i < 3) chan = glSrgbEncodeChan(chan);
            byte = @intFromFloat(@round(clampf(chan, 0, 1) * 255.0));
        }
        out |= byte << shift;
    }
    return out;
}
fn glTexLevelBytes(lv: TexLevel) usize {
    if (lv.w <= 0 or lv.h <= 0 or lv.depth <= 0) return 0;
    const n = @as(u64, @intCast(lv.w)) * @as(u64, @intCast(lv.h)) * @as(u64, @intCast(lv.depth));
    var total: u64 = 0;
    if (lv.pixels != null) total += n * 4;
    if (lv.fpixels != null) total += n * 16;
    if (lv.ipixels != null) total += n * 16;
    if (total > 1073741824) return 1073741824;
    return @intCast(total);
}
fn glResInvalidate(g: *Gl) void {
    g.res_valid = false;
    g.res_calls = 0;
}
fn glResourceBytesCapped(g: *Gl, cap: u64) u64 {
    if (g.res_valid) {
        g.res_calls += 1;
        if (g.res_calls <= 1024) return g.res_bytes;
        g.res_valid = false;
        g.res_calls = 0;
    }
    var total: u64 = 0;
    if (g.w > 0 and g.h > 0) {
        const n = @as(u64, @intCast(g.w)) * @as(u64, @intCast(g.h));
        if (g.pixels != null) total = @min(total +| (n * 4), 2147483648);
        if (g.depth != null) total = @min(total +| (n * 4), 2147483648);
        if (g.stencil != null) total = @min(total +| (n), 2147483648);
    }
    if (g.buffers) |bs| {
        for (0..g.buffer_len) |i| {
            if (bs[i].alive) total = @min(total +| (@min(@as(u64, @intCast(bs[i].len)), 1073741824)), 2147483648);
            }
    }
    if (total > cap) return total;
    if (g.textures) |ts| {
        for (0..g.texture_len) |i| {
            if (!ts[i].alive) continue;
            for (0..@min(ts[i].level_count, 15)) |lv| total = @min(total +| (glTexLevelBytes(ts[i].levels[lv])), 2147483648);
                for (0..6) |f| {
                for (0..@min(ts[i].cube_level_count, 15)) |lv| total = @min(total +| (glTexLevelBytes(ts[i].cube[f][lv])), 2147483648);
            }
            }
    }
    if (total > cap) return total;
    if (g.renderbuffers) |rbs| {
        for (0..g.rb_len) |i| {
            if (!rbs[i].alive or rbs[i].w <= 0 or rbs[i].h <= 0) continue;
            const n = @as(u64, @intCast(rbs[i].w)) * @as(u64, @intCast(rbs[i].h));
            if (rbs[i].depth != null) total = @min(total +| (n * 4), 2147483648);
            if (rbs[i].stencil != null) total = @min(total +| (n), 2147483648);
            if (rbs[i].pixels != null) total = @min(total +| (n * 4), 2147483648);
            if (rbs[i].fpixels != null) total = @min(total +| (n * 16), 2147483648);
            if (rbs[i].ipixels != null) total = @min(total +| (n * 16), 2147483648);
            }
    }
    if (g.shaders) |ss| {
        for (0..g.shader_len) |i| {
            if (!ss[i].alive) continue;
            if (ss[i].source != null) {
                total = @min(total +| @as(u64, @intCast(@min(ss[i].source_len, 16777216))), 2147483648);
            }
            total = @min(total +| (@as(u64, @intCast(ss[i].decl_cap)) * @sizeOf(Decl) + @as(u64, @intCast(ss[i].node_cap)) * @sizeOf(Node) + @as(u64, @intCast(ss[i].func_cap)) * @sizeOf(Func)), 2147483648);
        }
    }
    if (total > cap) return total;
    if (g.programs) |ps| {
        for (0..g.program_len) |i| {
            if (!ps[i].alive) continue;
            total = @min(total +| (@as(u64, @intCast(ps[i].attrib_cap)) * @sizeOf(Decl) + @as(u64, @intCast(ps[i].varying_cap)) * @sizeOf(Decl) + @as(u64, @intCast(ps[i].uniform_cap)) * @sizeOf(Uniform)), 2147483648);
            if (ps[i].uniforms) |us| {
                for (0..ps[i].uniform_len) |ui| {
                    if (us[ui].arr != null) total = @min(total +| (@as(u64, @intCast(us[ui].arr_len)) * @sizeOf(Value)), 2147483648);
                }
            }
            if (total > cap) return total;
        }
    }
    total = @min(total +| ((@as(u64, @intCast(g.buffer_free.cap + g.texture_free.cap + g.shader_free.cap + g.program_free.cap + g.fb_free.cap + g.rb_free.cap + g.vao_free.cap + g.sampler_free.cap + g.query_free.cap)) * @sizeOf(c_uint)) + @as(u64, @intCast(g.shader_cap)) * @sizeOf(Shader) + @as(u64, @intCast(g.program_cap)) * @sizeOf(Program) + @as(u64, @intCast(g.texture_cap)) * @sizeOf(Texture) + @as(u64, @intCast(g.buffer_cap)) * @sizeOf(Buffer) + @as(u64, @intCast(g.sampler_cap)) * @sizeOf(GlSampler) + @as(u64, @intCast(g.query_cap)) * @sizeOf(GlQuery) + @as(u64, @intCast(g.vao_cap)) * @sizeOf(Vao) + @as(u64, @intCast(g.fb_cap)) * @sizeOf(Framebuffer) + @as(u64, @intCast(g.rb_cap)) * @sizeOf(Renderbuffer)), 2147483648);
    if (g.framebuffers) |fbs| {
        for (0..g.fb_len) |i| {
            if (!fbs[i].alive or fbs[i].dw <= 0 or fbs[i].dh <= 0) continue;
            const n = @as(u64, @intCast(fbs[i].dw)) * @as(u64, @intCast(fbs[i].dh));
            if (fbs[i].depth != null) total = @min(total +| (n * 4), 2147483648);
            if (fbs[i].stencil != null) total = @min(total +| (n), 2147483648);
            }
    }
    if (total <= cap) {
        g.res_bytes = total;
        g.res_valid = true;
        g.res_calls = 0;
    }
    return total;
}
fn glResourceBytes(g: *Gl) usize {
    return @intCast(@min(glResourceBytesCapped(g, 1073741824), 1073741824));
}
fn glBudgetAllows(g: *Gl, add: usize, replacing: usize) bool {
    if (add > 536870912) return false;
    const cap = 536870912 - @as(u64, @intCast(add)) + @as(u64, @intCast(replacing));
    const cur = glResourceBytesCapped(g, cap);
    if (cur > cap) return false;
    g.res_valid = false;
    g.res_calls = 0;
    return true;
}
fn sampleTexture(gl: *Gl, unit: usize, u: f32, v: f32, lod: f32, explicit: bool) Value {
    if (unit < 8) {
        if (getTexture(gl, gl.bound_texture[unit])) |tex| {
            const saved = applySampler(gl, unit, tex);
            const min_filter = tex.min;
            const level_count = tex.level_count;
            const base_idx = texBaseLevel(tex);
            const last_idx = texLastLevel(tex, level_count);
            const base_lv = if (base_idx < level_count) tex.levels[base_idx] else TexLevel{};
            restoreSampler(tex, saved);
            if ((min_filter == 0x2702 or min_filter == 0x2703) and last_idx > base_idx and base_lv.w > 0 and base_lv.h > 0) {
                const tex_size = @as(f32, @floatFromInt(if (base_lv.w > base_lv.h) base_lv.w else base_lv.h));
                const lod_val = if (explicit) glExplicitLodVal(tex, lod) else if (lod > 0) glEffectiveLod(tex, logf(lod * tex_size) / logf(2.0)) else -1;
                if (lod_val > 0) {
                    const l0 = floorf(lod_val);
                    const frac = lod_val - l0;
                    if (frac > 0.001 and base_idx + safeUnit(l0) < last_idx) {
                        const c0 = sampleTextureLevel(gl, unit, u, v, lod, @intCast(base_idx + safeUnit(l0)), explicit);
                        const c1 = sampleTextureLevel(gl, unit, u, v, lod, @intCast(base_idx + safeUnit(l0) + 1), explicit);
                        var r = Value{ .n = 4 };
                        for (0..4) |k| r.v[k] = c0.v[k] * (1.0 - frac) + c1.v[k] * frac;
                        return r;
                    }
                }
            }
        }
    }
    return sampleTextureLevel(gl, unit, u, v, lod, -1, explicit);
}
fn sampleTextureLevel(gl: *Gl, unit: usize, u: f32, v: f32, lod: f32, force_level: i32, explicit: bool) Value {
    var r = Value{ .n = 4 };
    if (unit >= 8) return r;
    const tex = getTexture(gl, gl.bound_texture[unit]) orelse return .{ .n = 4, .v = .{ 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 } };
    const saved_params = applySampler(gl, unit, tex);
    defer restoreSampler(tex, saved_params);
    if (!texComplete(gl, tex, false)) {
        r.v[3] = 1;
        return r;
    }
    const base_idx = texBaseLevel(tex);
    const last_idx = texLastLevel(tex, tex.level_count);
    var level: usize = @min(base_idx, last_idx);
    const mip = tex.min >= 0x2700 and tex.min <= 0x2703;
    const base_lv = tex.levels[level];
    const tex_size = @as(f32, @floatFromInt(if (base_lv.w > base_lv.h) base_lv.w else base_lv.h));
    const lod_val = if (explicit) glExplicitLodVal(tex, lod) else glEffectiveLod(tex, if (lod > 0 and tex_size > 0) logf(lod * tex_size) / logf(2.0) else -1);
    if (force_level >= 0) {
        level = @min(@max(@as(usize, @intCast(force_level)), level), last_idx);
    } else if (mip and lod_val > 0) {
        level = @min(base_idx + safeUnit(floorf(lod_val + 0.5)), last_idx);
    }
    const lv = tex.levels[level];
    if (lv.w <= 0 or lv.h <= 0) return r;
    if (lv.ipixels != null) {
        const uu_i = wrapCoord(u, tex.wrap_s);
        const vv_i = wrapCoord(v, tex.wrap_t);
        var ix_i: i64 = safeI64(floorf(uu_i * @as(f32, @floatFromInt(lv.w))));
        var iy_i: i64 = safeI64(floorf(vv_i * @as(f32, @floatFromInt(lv.h))));
        if (ix_i < 0) ix_i = 0;
        if (iy_i < 0) iy_i = 0;
        if (ix_i >= lv.w) ix_i = lv.w - 1;
        if (iy_i >= lv.h) iy_i = lv.h - 1;
        return glLevelTexelValue((if (lv.format != 0) lv.format else tex.format), lv, @as(usize, @intCast(iy_i)) * @as(usize, @intCast(lv.w)) + @as(usize, @intCast(ix_i)));
    }
    if (lv.fpixels) |fpixels| {
        const linear_f = (if (lod_val <= 0) tex.mag == 0x2601 else (tex.min == 0x2601 or tex.min == 0x2701 or tex.min == 0x2703)) and !glTexIsInteger((if (lv.format != 0) lv.format else tex.format), 0);
        const uu_f = wrapCoord(u, tex.wrap_s);
        const vv_f = wrapCoord(v, tex.wrap_t);
        if (!linear_f) {
            var ix: i64 = safeI64(floorf(uu_f * @as(f32, @floatFromInt(lv.w))));
            var iy: i64 = safeI64(floorf(vv_f * @as(f32, @floatFromInt(lv.h))));
            if (ix < 0) ix = 0;
            if (iy < 0) iy = 0;
            if (ix >= lv.w) ix = lv.w - 1;
            if (iy >= lv.h) iy = lv.h - 1;
            const fidx = (@as(usize, @intCast(iy)) * @as(usize, @intCast(lv.w)) + @as(usize, @intCast(ix))) * 4;
            for (0..4) |k| r.v[k] = fpixels[fidx + k];
            if (glIsSrgbFormat((if (lv.format != 0) lv.format else tex.format))) return glSrgbDecodeValue(r);
            return glIntTexelValue(r, (if (lv.format != 0) lv.format else tex.format));
        }
        const fx_f = uu_f * @as(f32, @floatFromInt(lv.w)) - 0.5;
        const fy_f = vv_f * @as(f32, @floatFromInt(lv.h)) - 0.5;
        const x0_f = floorf(fx_f);
        const y0_f = floorf(fy_f);
        const tx_f = fx_f - x0_f;
        const ty_f = fy_f - y0_f;
        for (0..2) |j| {
            for (0..2) |i| {
                var ix: i64 = @as(i64, @intFromFloat(x0_f)) + @as(i64, @intCast(i));
                var iy: i64 = @as(i64, @intFromFloat(y0_f)) + @as(i64, @intCast(j));
                ix = wrapIndex(ix, lv.w, tex.wrap_s);
                iy = wrapIndex(iy, lv.h, tex.wrap_t);
                const wgt = (if (i == 0) 1.0 - tx_f else tx_f) * (if (j == 0) 1.0 - ty_f else ty_f);
                const fidx = (@as(usize, @intCast(iy)) * @as(usize, @intCast(lv.w)) + @as(usize, @intCast(ix))) * 4;
                for (0..4) |k| r.v[k] += (if (k < 3 and glIsSrgbFormat((if (lv.format != 0) lv.format else tex.format))) glSrgbDecodeChan(fpixels[fidx + k]) else fpixels[fidx + k]) * wgt;
            }
        }
        return r;
    }
    const pixels = lv.pixels orelse return r;
    const linear = (if (lod_val <= 0) tex.mag == 0x2601 else (tex.min == 0x2601 or tex.min == 0x2701 or tex.min == 0x2703)) and !glTexIsInteger((if (lv.format != 0) lv.format else tex.format), 0);
    const uu = wrapCoord(u, tex.wrap_s);
    const vv = wrapCoord(v, tex.wrap_t);
    if (!linear) {
        var ix: i64 = safeI64(floorf(uu * @as(f32, @floatFromInt(lv.w))));
        var iy: i64 = safeI64(floorf(vv * @as(f32, @floatFromInt(lv.h))));
        if (ix < 0) ix = 0;
        if (iy < 0) iy = 0;
        if (ix >= lv.w) ix = lv.w - 1;
        if (iy >= lv.h) iy = lv.h - 1;
        const nearest_col = glByteTexelValue(pixels[@as(usize, @intCast(iy)) * @as(usize, @intCast(lv.w)) + @as(usize, @intCast(ix))], (if (lv.format != 0) lv.format else tex.format));
        if (glIsSrgbFormat((if (lv.format != 0) lv.format else tex.format))) return glSrgbDecodeValue(nearest_col);
        return nearest_col;
    }
    const fx = uu * @as(f32, @floatFromInt(lv.w)) - 0.5;
    const fy = vv * @as(f32, @floatFromInt(lv.h)) - 0.5;
    const x0 = floorf(fx);
    const y0 = floorf(fy);
    const tx = fx - x0;
    const ty = fy - y0;
    for (0..2) |j| {
        for (0..2) |i| {
            var ix: i64 = @as(i64, @intFromFloat(x0)) + @as(i64, @intCast(i));
            var iy: i64 = @as(i64, @intFromFloat(y0)) + @as(i64, @intCast(j));
            ix = wrapIndex(ix, lv.w, tex.wrap_s);
            iy = wrapIndex(iy, lv.h, tex.wrap_t);
            const wgt = (if (i == 0) 1.0 - tx else tx) * (if (j == 0) 1.0 - ty else ty);
            var col = unpack32(pixels[@as(usize, @intCast(iy)) * @as(usize, @intCast(lv.w)) + @as(usize, @intCast(ix))]);
            if (glIsSrgbFormat((if (lv.format != 0) lv.format else tex.format))) col = glSrgbDecodeValue(col);
            for (0..4) |k| r.v[k] += col.v[k] * wgt;
        }
    }
    return r;
}

fn sampleTexelLayer(tex: *Texture, lv: TexLevel, layer: usize, u: f32, v: f32, linear_in: bool) Value {
    var r = Value{ .n = 4 };
    r.v[3] = 1;
    if (lv.w <= 0 or lv.h <= 0) return r;
    const uu = wrapCoord(u, tex.wrap_s);
    const vv = wrapCoord(v, tex.wrap_t);
    const linear = linear_in and !glTexIsInteger((if (lv.format != 0) lv.format else tex.format), 0);
    const slice = layer * @as(usize, @intCast(lv.w)) * @as(usize, @intCast(lv.h));
    if (lv.ipixels != null) {
        var ix_i: i64 = safeI64(floorf(uu * @as(f32, @floatFromInt(lv.w))));
        var iy_i: i64 = safeI64(floorf(vv * @as(f32, @floatFromInt(lv.h))));
        ix_i = wrapIndex(ix_i, lv.w, tex.wrap_s);
        iy_i = wrapIndex(iy_i, lv.h, tex.wrap_t);
        return glLevelTexelValue((if (lv.format != 0) lv.format else tex.format), lv, slice + @as(usize, @intCast(iy_i)) * @as(usize, @intCast(lv.w)) + @as(usize, @intCast(ix_i)));
    }
    if (lv.fpixels) |fpixels| {
        if (!linear) {
            var ix: i64 = safeI64(floorf(uu * @as(f32, @floatFromInt(lv.w))));
            var iy: i64 = safeI64(floorf(vv * @as(f32, @floatFromInt(lv.h))));
            ix = wrapIndex(ix, lv.w, tex.wrap_s);
            iy = wrapIndex(iy, lv.h, tex.wrap_t);
            const fidx = (slice + @as(usize, @intCast(iy)) * @as(usize, @intCast(lv.w)) + @as(usize, @intCast(ix))) * 4;
            for (0..4) |k| r.v[k] = fpixels[fidx + k];
            if (glIsSrgbFormat((if (lv.format != 0) lv.format else tex.format))) return glSrgbDecodeValue(r);
            return glIntTexelValue(r, (if (lv.format != 0) lv.format else tex.format));
        }
        const fx = uu * @as(f32, @floatFromInt(lv.w)) - 0.5;
        const fy = vv * @as(f32, @floatFromInt(lv.h)) - 0.5;
        const x0 = floorf(fx);
        const y0 = floorf(fy);
        const tx = fx - x0;
        const ty = fy - y0;
        r.v = @splat(0);
        for (0..2) |j| {
            for (0..2) |i| {
                var ix: i64 = @as(i64, @intFromFloat(x0)) + @as(i64, @intCast(i));
                var iy: i64 = @as(i64, @intFromFloat(y0)) + @as(i64, @intCast(j));
                ix = wrapIndex(ix, lv.w, tex.wrap_s);
                iy = wrapIndex(iy, lv.h, tex.wrap_t);
                const wgt = (if (i == 0) 1.0 - tx else tx) * (if (j == 0) 1.0 - ty else ty);
                const fidx = (slice + @as(usize, @intCast(iy)) * @as(usize, @intCast(lv.w)) + @as(usize, @intCast(ix))) * 4;
                for (0..4) |k| r.v[k] += (if (k < 3 and glIsSrgbFormat((if (lv.format != 0) lv.format else tex.format))) glSrgbDecodeChan(fpixels[fidx + k]) else fpixels[fidx + k]) * wgt;
            }
        }
        return r;
    }
    const pixels = lv.pixels orelse return r;
    if (!linear) {
        var ix: i64 = safeI64(floorf(uu * @as(f32, @floatFromInt(lv.w))));
        var iy: i64 = safeI64(floorf(vv * @as(f32, @floatFromInt(lv.h))));
        ix = wrapIndex(ix, lv.w, tex.wrap_s);
        iy = wrapIndex(iy, lv.h, tex.wrap_t);
        const nearest_col = glByteTexelValue(pixels[slice + @as(usize, @intCast(iy)) * @as(usize, @intCast(lv.w)) + @as(usize, @intCast(ix))], (if (lv.format != 0) lv.format else tex.format));
        if (glIsSrgbFormat((if (lv.format != 0) lv.format else tex.format))) return glSrgbDecodeValue(nearest_col);
        return nearest_col;
    }
    const fx = uu * @as(f32, @floatFromInt(lv.w)) - 0.5;
    const fy = vv * @as(f32, @floatFromInt(lv.h)) - 0.5;
    const x0 = floorf(fx);
    const y0 = floorf(fy);
    const tx = fx - x0;
    const ty = fy - y0;
    r.v = @splat(0);
    for (0..2) |j| {
        for (0..2) |i| {
            var ix: i64 = @as(i64, @intFromFloat(x0)) + @as(i64, @intCast(i));
            var iy: i64 = @as(i64, @intFromFloat(y0)) + @as(i64, @intCast(j));
            ix = wrapIndex(ix, lv.w, tex.wrap_s);
            iy = wrapIndex(iy, lv.h, tex.wrap_t);
            const wgt = (if (i == 0) 1.0 - tx else tx) * (if (j == 0) 1.0 - ty else ty);
            var col = unpack32(pixels[slice + @as(usize, @intCast(iy)) * @as(usize, @intCast(lv.w)) + @as(usize, @intCast(ix))]);
            if (glIsSrgbFormat((if (lv.format != 0) lv.format else tex.format))) col = glSrgbDecodeValue(col);
            for (0..4) |k| r.v[k] += col.v[k] * wgt;
        }
    }
    return r;
}
fn texMipLinear(tex: *const Texture, lod_val: f32) bool {
    if (lod_val <= 0) return tex.mag == 0x2601;
    return tex.min == 0x2601 or tex.min == 0x2701 or tex.min == 0x2703;
}
fn texMipLodVal(tex: *const Texture, lv: TexLevel, lod: f32, use_depth: bool) f32 {
    var size = if (lv.w > lv.h) lv.w else lv.h;
    if (use_depth and lv.depth > size) size = lv.depth;
    if (lod <= 0 or size <= 0) return -1;
    return glEffectiveLod(tex, logf(lod * @as(f32, @floatFromInt(size))) / logf(2.0));
}
fn sampleArrayLevel(tex: *Texture, level: usize, u: f32, v: f32, layer_f: f32, linear: bool) Value {
    var r = Value{ .n = 4 };
    r.v[3] = 1;
    if (level >= tex.level_count) return r;
    const lv = tex.levels[level];
    if (lv.depth <= 0) return r;
    var layer: i64 = safeI64(floorf(layer_f + 0.5));
    if (layer < 0) layer = 0;
    if (layer >= lv.depth) layer = lv.depth - 1;
    return sampleTexelLayer(tex, lv, @intCast(layer), u, v, linear);
}
fn sampleArrayTexture(gl: *Gl, unit: usize, u: f32, v: f32, layer_f: f32, lod: f32, explicit: bool) Value {
    var r = Value{ .n = 4 };
    r.v[3] = 1;
    if (unit >= 8) return r;
    const tex = getTexture(gl, gl.bound_array_tex[unit]) orelse return r;
    const saved_params = applySampler(gl, unit, tex);
    defer restoreSampler(tex, saved_params);
    if (tex.level_count == 0 or !texComplete(gl, tex, false)) return r;
    const base_idx = texBaseLevel(tex);
    const last_idx = texLastLevel(tex, tex.level_count);
    const base_lv = tex.levels[@min(base_idx, last_idx)];
    const lod_val = if (explicit) glExplicitLodVal(tex, lod) else texMipLodVal(tex, base_lv, lod, false);
    const linear = texMipLinear(tex, lod_val);
    const mip = tex.min >= 0x2700 and tex.min <= 0x2703;
    if (!mip or lod_val <= 0 or last_idx <= base_idx) return sampleArrayLevel(tex, @min(base_idx, last_idx), u, v, layer_f, linear);
    if (tex.min == 0x2702 or tex.min == 0x2703) {
        const l0 = floorf(lod_val);
        const frac = lod_val - l0;
        const idx0 = base_idx + safeUnit(l0);
        if (frac > 0.001 and idx0 < last_idx) {
            const c0 = sampleArrayLevel(tex, idx0, u, v, layer_f, linear);
            const c1 = sampleArrayLevel(tex, idx0 + 1, u, v, layer_f, linear);
            for (0..4) |k| r.v[k] = c0.v[k] * (1.0 - frac) + c1.v[k] * frac;
            return r;
        }
    }
    return sampleArrayLevel(tex, @min(base_idx + safeUnit(floorf(lod_val + 0.5)), last_idx), u, v, layer_f, linear);
}
fn sample3dLevel(tex: *Texture, level: usize, u: f32, v: f32, wcoord: f32, linear: bool) Value {
    var r = Value{ .n = 4 };
    r.v[3] = 1;
    if (level >= tex.level_count) return r;
    const lv = tex.levels[level];
    if (lv.depth <= 0) return r;
    const ww = wrapCoord(wcoord, tex.wrap_r);
    if (!linear or lv.depth == 1) {
        var layer: i64 = safeI64(floorf(ww * @as(f32, @floatFromInt(lv.depth))));
        if (layer < 0) layer = 0;
        if (layer >= lv.depth) layer = lv.depth - 1;
        return sampleTexelLayer(tex, lv, @intCast(layer), u, v, linear);
    }
    const fz = ww * @as(f32, @floatFromInt(lv.depth)) - 0.5;
    const z0 = floorf(fz);
    const tz = fz - z0;
    const layer0 = wrapIndex(safeI64(z0), lv.depth, tex.wrap_r);
    const layer1 = wrapIndex(safeI64(z0) + 1, lv.depth, tex.wrap_r);
    const c0 = sampleTexelLayer(tex, lv, @intCast(layer0), u, v, linear);
    const c1 = sampleTexelLayer(tex, lv, @intCast(layer1), u, v, linear);
    for (0..4) |k| r.v[k] = c0.v[k] * (1 - tz) + c1.v[k] * tz;
    return r;
}
fn sample3dTexture(gl: *Gl, unit: usize, u: f32, v: f32, wcoord: f32, lod: f32, explicit: bool) Value {
    var r = Value{ .n = 4 };
    r.v[3] = 1;
    if (unit >= 8) return r;
    const tex = getTexture(gl, gl.bound_3d_tex[unit]) orelse return r;
    const saved_params = applySampler(gl, unit, tex);
    defer restoreSampler(tex, saved_params);
    if (tex.level_count == 0 or !texComplete(gl, tex, false)) return r;
    const base_idx = texBaseLevel(tex);
    const last_idx = texLastLevel(tex, tex.level_count);
    const base_lv = tex.levels[@min(base_idx, last_idx)];
    const lod_val = if (explicit) glExplicitLodVal(tex, lod) else texMipLodVal(tex, base_lv, lod, true);
    const linear = texMipLinear(tex, lod_val);
    const mip = tex.min >= 0x2700 and tex.min <= 0x2703;
    if (!mip or lod_val <= 0 or last_idx <= base_idx) return sample3dLevel(tex, @min(base_idx, last_idx), u, v, wcoord, linear);
    if (tex.min == 0x2702 or tex.min == 0x2703) {
        const l0 = floorf(lod_val);
        const frac = lod_val - l0;
        const idx0 = base_idx + safeUnit(l0);
        if (frac > 0.001 and idx0 < last_idx) {
            const c0 = sample3dLevel(tex, idx0, u, v, wcoord, linear);
            const c1 = sample3dLevel(tex, idx0 + 1, u, v, wcoord, linear);
            for (0..4) |k| r.v[k] = c0.v[k] * (1.0 - frac) + c1.v[k] * frac;
            return r;
        }
    }
    return sample3dLevel(tex, @min(base_idx + safeUnit(floorf(lod_val + 0.5)), last_idx), u, v, wcoord, linear);
}
fn sampleCube(gl: *Gl, unit: usize, dir: Value, lod: f32, explicit: bool) Value {
    if (unit < 8) {
        if (getTexture(gl, gl.bound_cube[unit])) |tex| {
            const saved = applySampler(gl, unit, tex);
            const min_filter = tex.min;
            const level_count = tex.cube_level_count;
            const base_idx = texBaseLevel(tex);
            const last_idx = texLastLevel(tex, level_count);
            const base_lv = if (base_idx < level_count) tex.cube[0][base_idx] else TexLevel{};
            restoreSampler(tex, saved);
            if ((min_filter == 0x2702 or min_filter == 0x2703) and last_idx > base_idx and base_lv.w > 0) {
                const lod_val = if (explicit) glExplicitLodVal(tex, lod) else if (lod > 0) glEffectiveLod(tex, logf(lod * @as(f32, @floatFromInt(base_lv.w))) / logf(2.0)) else -1;
                if (lod_val > 0) {
                    const l0 = floorf(lod_val);
                    const frac = lod_val - l0;
                    if (frac > 0.001 and base_idx + safeUnit(l0) < last_idx) {
                        const c0 = sampleCubeLevel(gl, unit, dir, lod, @intCast(base_idx + safeUnit(l0)), explicit);
                        const c1 = sampleCubeLevel(gl, unit, dir, lod, @intCast(base_idx + safeUnit(l0) + 1), explicit);
                        var r = Value{ .n = 4 };
                        for (0..4) |k| r.v[k] = c0.v[k] * (1.0 - frac) + c1.v[k] * frac;
                        return r;
                    }
                }
            }
        }
    }
    return sampleCubeLevel(gl, unit, dir, lod, -1, explicit);
}
fn sampleCubeLevel(gl: *Gl, unit: usize, dir: Value, lod: f32, force_level: i32, explicit: bool) Value {
    var r = Value{ .n = 4 };
    r.v[3] = 1;
    if (unit >= 8) return r;
    const tex = getTexture(gl, gl.bound_cube[unit]) orelse return r;
    const saved_params = applySampler(gl, unit, tex);
    defer restoreSampler(tex, saved_params);
    if (!texComplete(gl, tex, true)) return r;
    const x = dir.v[0];
    const y = dir.v[1];
    const z = dir.v[2];
    const ax = absf(x);
    const ay = absf(y);
    const az = absf(z);
    var face: usize = 0;
    var sc: f32 = 0;
    var tc: f32 = 0;
    var ma: f32 = 1;
    if (ax >= ay and ax >= az) {
        ma = ax;
        if (x >= 0) { face = 0; sc = -z; tc = -y; } else { face = 1; sc = z; tc = -y; }
    } else if (ay >= ax and ay >= az) {
        ma = ay;
        if (y >= 0) { face = 2; sc = x; tc = z; } else { face = 3; sc = x; tc = -z; }
    } else {
        ma = az;
        if (z >= 0) { face = 4; sc = x; tc = -y; } else { face = 5; sc = -x; tc = -y; }
    }
    if (!(ma > 0) or ma > 1.0e30) return r;
    const u = 0.5 * (sc / ma + 1.0);
    const v = 0.5 * (tc / ma + 1.0);
    const base_idx = texBaseLevel(tex);
    const last_idx = texLastLevel(tex, tex.cube_level_count);
    var level: usize = @min(base_idx, last_idx);
    const mip = tex.min >= 0x2700 and tex.min <= 0x2703;
    var cube_lod_val: f32 = -1;
    if (explicit) {
        cube_lod_val = glExplicitLodVal(tex, lod);
    } else if (lod > 0) {
        const base = tex.cube[face][level];
        const sz = @as(f32, @floatFromInt(if (base.w > base.h) base.w else base.h));
        if (sz > 0) cube_lod_val = glEffectiveLod(tex, logf(lod * sz) / logf(2.0));
    }
    if (force_level >= 0) {
        level = @min(@max(@as(usize, @intCast(force_level)), level), last_idx);
    } else if (mip and cube_lod_val > 0) {
        level = @min(base_idx + safeUnit(floorf(cube_lod_val + 0.5)), last_idx);
    }
    const lv = tex.cube[face][level];
    if (lv.w <= 0 or lv.h <= 0) return r;
    if (lv.ipixels != null) {
        var ix_i: i64 = safeI64(floorf(clampf(u, 0, 0.999999) * @as(f32, @floatFromInt(lv.w))));
        var iy_i: i64 = safeI64(floorf(clampf(v, 0, 0.999999) * @as(f32, @floatFromInt(lv.h))));
        if (ix_i < 0) ix_i = 0;
        if (iy_i < 0) iy_i = 0;
        if (ix_i >= lv.w) ix_i = lv.w - 1;
        if (iy_i >= lv.h) iy_i = lv.h - 1;
        return glLevelTexelValue((if (lv.format != 0) lv.format else tex.format), lv, @as(usize, @intCast(iy_i)) * @as(usize, @intCast(lv.w)) + @as(usize, @intCast(ix_i)));
    }
    if (lv.fpixels) |fpixels| {
        const linear_f = (if (cube_lod_val <= 0) tex.mag == 0x2601 else (tex.min == 0x2601 or tex.min == 0x2701 or tex.min == 0x2703)) and !glTexIsInteger((if (lv.format != 0) lv.format else tex.format), 0);
        if (!linear_f) {
            var ix: i64 = safeI64(floorf(clampf(u, 0, 0.999999) * @as(f32, @floatFromInt(lv.w))));
            var iy: i64 = safeI64(floorf(clampf(v, 0, 0.999999) * @as(f32, @floatFromInt(lv.h))));
            if (ix < 0) ix = 0;
            if (iy < 0) iy = 0;
            if (ix >= lv.w) ix = lv.w - 1;
            if (iy >= lv.h) iy = lv.h - 1;
            const fidx = (@as(usize, @intCast(iy)) * @as(usize, @intCast(lv.w)) + @as(usize, @intCast(ix))) * 4;
            for (0..4) |k| r.v[k] = fpixels[fidx + k];
            if (glIsSrgbFormat((if (lv.format != 0) lv.format else tex.format))) return glSrgbDecodeValue(r);
            return glIntTexelValue(r, (if (lv.format != 0) lv.format else tex.format));
        }
        const fx_f = clampf(u, 0, 1) * @as(f32, @floatFromInt(lv.w)) - 0.5;
        const fy_f = clampf(v, 0, 1) * @as(f32, @floatFromInt(lv.h)) - 0.5;
        const x0_f = floorf(fx_f);
        const y0_f = floorf(fy_f);
        const tx_f = fx_f - x0_f;
        const ty_f = fy_f - y0_f;
        var out_f = Value{ .n = 4 };
        for (0..2) |j| {
            for (0..2) |i| {
                var ix: i64 = @as(i64, @intFromFloat(x0_f)) + @as(i64, @intCast(i));
                var iy: i64 = @as(i64, @intFromFloat(y0_f)) + @as(i64, @intCast(j));
                if (ix < 0) ix = 0;
                if (iy < 0) iy = 0;
                if (ix >= lv.w) ix = lv.w - 1;
                if (iy >= lv.h) iy = lv.h - 1;
                const wgt = (if (i == 0) 1.0 - tx_f else tx_f) * (if (j == 0) 1.0 - ty_f else ty_f);
                const fidx = (@as(usize, @intCast(iy)) * @as(usize, @intCast(lv.w)) + @as(usize, @intCast(ix))) * 4;
                for (0..4) |k| out_f.v[k] += (if (k < 3 and glIsSrgbFormat((if (lv.format != 0) lv.format else tex.format))) glSrgbDecodeChan(fpixels[fidx + k]) else fpixels[fidx + k]) * wgt;
            }
        }
        return out_f;
    }
    const pixels = lv.pixels orelse return r;
    const linear = (if (cube_lod_val <= 0) tex.mag == 0x2601 else (tex.min == 0x2601 or tex.min == 0x2701 or tex.min == 0x2703)) and !glTexIsInteger((if (lv.format != 0) lv.format else tex.format), 0);
    if (!linear) {
        var ix: i64 = safeI64(floorf(clampf(u, 0, 0.999999) * @as(f32, @floatFromInt(lv.w))));
        var iy: i64 = safeI64(floorf(clampf(v, 0, 0.999999) * @as(f32, @floatFromInt(lv.h))));
        if (ix < 0) ix = 0;
        if (iy < 0) iy = 0;
        if (ix >= lv.w) ix = lv.w - 1;
        if (iy >= lv.h) iy = lv.h - 1;
        const nearest_col = glByteTexelValue(pixels[@as(usize, @intCast(iy)) * @as(usize, @intCast(lv.w)) + @as(usize, @intCast(ix))], (if (lv.format != 0) lv.format else tex.format));
        if (glIsSrgbFormat((if (lv.format != 0) lv.format else tex.format))) return glSrgbDecodeValue(nearest_col);
        return nearest_col;
    }
    const fx = clampf(u, 0, 1) * @as(f32, @floatFromInt(lv.w)) - 0.5;
    const fy = clampf(v, 0, 1) * @as(f32, @floatFromInt(lv.h)) - 0.5;
    const x0 = floorf(fx);
    const y0 = floorf(fy);
    const tx = fx - x0;
    const ty = fy - y0;
    var out = Value{ .n = 4 };
    for (0..2) |j| {
        for (0..2) |i| {
            var ix: i64 = @as(i64, @intFromFloat(x0)) + @as(i64, @intCast(i));
            var iy: i64 = @as(i64, @intFromFloat(y0)) + @as(i64, @intCast(j));
            if (ix < 0) ix = 0;
            if (iy < 0) iy = 0;
            if (ix >= lv.w) ix = lv.w - 1;
            if (iy >= lv.h) iy = lv.h - 1;
            const wgt = (if (i == 0) 1.0 - tx else tx) * (if (j == 0) 1.0 - ty else ty);
            var col = unpack32(pixels[@as(usize, @intCast(iy)) * @as(usize, @intCast(lv.w)) + @as(usize, @intCast(ix))]);
            if (glIsSrgbFormat((if (lv.format != 0) lv.format else tex.format))) col = glSrgbDecodeValue(col);
            for (0..4) |k| out.v[k] += col.v[k] * wgt;
        }
    }
    return out;
}
fn wrapCoord(u: f32, mode: c_int) f32 {
    if (!(u == u) or u > 1.0e18 or u < -1.0e18) return 0;
    if (mode == 0x2901) return u - floorf(u);
    if (mode == 0x8370) {
        const m = u - 2.0 * floorf(u * 0.5);
        return if (m > 1) 2.0 - m else m;
    }
    return clampf(u, 0, 1);
}
fn wrapIndex(i: i64, n: c_int, mode: c_int) i64 {
    if (mode == 0x2901) return @mod(i, @as(i64, n));
    if (mode == 0x8370) {
        const period = 2 * @as(i64, n);
        var m = @mod(i, period);
        if (m >= n) m = period - 1 - m;
        return m;
    }
    if (i < 0) return 0;
    if (i >= n) return n - 1;
    return i;
}
fn unpack32(col: u32) Value {
    var r = Value{ .n = 4 };
    r.v[0] = @as(f32, @floatFromInt((col >> 24) & 0xFF)) / 255.0;
    r.v[1] = @as(f32, @floatFromInt((col >> 16) & 0xFF)) / 255.0;
    r.v[2] = @as(f32, @floatFromInt((col >> 8) & 0xFF)) / 255.0;
    r.v[3] = @as(f32, @floatFromInt(col & 0xFF)) / 255.0;
    return r;
}
fn pack32(v: Value) u32 {
    const r: u32 = @intFromFloat(@round(clampf(v.v[0], 0, 1) * 255.0));
    const g: u32 = @intFromFloat(@round(clampf(v.v[1], 0, 1) * 255.0));
    const b: u32 = @intFromFloat(@round(clampf(v.v[2], 0, 1) * 255.0));
    const a: u32 = @intFromFloat(@round(clampf(v.v[3], 0, 1) * 255.0));
    return (r << 24) | (g << 16) | (b << 8) | a;
}
fn evalNode(ex: *Exec, idx: i32) Value {
    if (idx < 0) return scalar(0);
    if (ex.budget <= 0) return scalar(0);
    ex.budget -= 1;
    const nodes = ex.shader.nodes orelse return scalar(0);
    const nd = nodes[@intCast(idx)];
    switch (nd.kind) {
        NK.literal => return scalar(nd.num),
        NK.ident => {
            if (envFind(ex, nameSlice(&nd.name))) |v| return v.value;
            return scalar(0);
        },
        NK.binary => {
            const a = evalNode(ex, nd.a);
            const b = evalNode(ex, nd.b);
            return applyBinary(nd.aux, a, b);
        },
        NK.unary => {
            const a = evalNode(ex, nd.a);
            var r = a;
            const cnt: usize = if (a.mat_n > 0) @as(usize, a.mat_n) * a.mat_n else a.n;
            for (0..cnt) |i| {
                r.v[i] = if (nd.aux == OP.neg) -a.v[i] else (if (a.v[i] == 0) 1 else 0);
                if (a.has_u and nd.aux == OP.neg) r.u[i] = 0 -% a.u[i];
            }
            return r;
        },
        NK.ternary => {
            const cond = evalNode(ex, nd.a);
            return evalNode(ex, if (cond.v[0] != 0) nd.b else nd.cc);
        },
        NK.swizzle => {
            const a = evalNode(ex, nd.a);
            const sw = nameSlice(&nd.name);
            if (a.mat_n > 0) return a;
            var r = Value{ .n = @intCast(if (sw.len > 4) 4 else sw.len), .has_u = a.has_u, .u_signed = a.u_signed };
            for (0..r.n) |i| {
                const si = swizzleIndex(sw[i]);
                r.v[i] = if (si >= 0 and si < a.n) a.v[@intCast(si)] else 0;
                r.u[i] = if (si >= 0 and si < a.n) a.u[@intCast(si)] else 0;
            }
            return r;
        },
        NK.index => {
            const base_node = nodes[@intCast(nd.a)];
            const idxv = evalNode(ex, nd.b);
            var ii: i64 = safeI64(idxv.v[0]);
            if (base_node.kind == NK.ident) {
                if (envFind(ex, nameSlice(&base_node.name))) |v| {
                    if (v.arr) |arr| {
                        if (ii < 0) ii = 0;
                        if (ii >= @as(i64, @intCast(v.arr_len))) ii = @as(i64, @intCast(v.arr_len)) - 1;
                        if (v.arr_len > 0) return arr[@intCast(ii)];
                    }
                }
            }
            const a = evalNode(ex, nd.a);
            if (a.mat_n > 0) {
                const n: usize = a.mat_n;
                if (ii < 0) ii = 0;
                if (ii >= n) ii = @intCast(n - 1);
                var r = Value{ .n = @intCast(n) };
                for (0..n) |row| r.v[row] = a.v[@as(usize, @intCast(ii)) * n + row];
                return r;
            }
            if (ii < 0) ii = 0;
            if (ii >= a.n) ii = a.n - 1;
            return scalar(a.v[@intCast(ii)]);
        },
        NK.assign => {
            var rhs = evalNode(ex, nd.b);
            if (nd.aux != 0) {
                const cur = evalNode(ex, nd.a);
                rhs = applyBinary(nd.aux, cur, rhs);
            }
            assignTo(ex, nd.a, rhs);
            return rhs;
        },
        NK.pre_inc => {
            const cur = evalNode(ex, nd.a);
            var nv = cur;
            nv.v[0] += nd.num;
            assignTo(ex, nd.a, nv);
            return nv;
        },
        NK.post_inc => {
            const cur = evalNode(ex, nd.a);
            var nv = cur;
            nv.v[0] += nd.num;
            assignTo(ex, nd.a, nv);
            return cur;
        },
        NK.call => return evalCall(ex, nd),
        else => return scalar(0),
    }
}
fn assignTo(ex: *Exec, idx: i32, value: Value) void {
    if (idx < 0) return;
    const nodes = ex.shader.nodes orelse return;
    const nd = nodes[@intCast(idx)];
    if (nd.kind == NK.ident) {
        const name = nameSlice(&nd.name);
        if (envFind(ex, name)) |v| {
            var nv = value;
            if (v.value.mat_n > 0) {
                nv.n = v.value.n;
                nv.mat_n = v.value.mat_n;
            } else if (value.mat_n == 0) {
                nv.n = v.value.n;
            }
            v.value = nv;
        } else {
            envDeclare(ex, name, value);
        }
        return;
    }
    if (nd.kind == NK.swizzle) {
        const base = nodes[@intCast(nd.a)];
        if (base.kind == NK.ident) {
            const name = nameSlice(&base.name);
            if (envFind(ex, name)) |v| {
                const sw = nameSlice(&nd.name);
                for (0..sw.len) |i| {
                    const si = swizzleIndex(sw[i]);
                    if (si >= 0 and si < 4) v.value.v[@intCast(si)] = if (value.n == 1) value.v[0] else value.v[i];
                }
            }
        }
        return;
    }
    if (nd.kind == NK.index) {
        const base = nodes[@intCast(nd.a)];
        const idxv = evalNode(ex, nd.b);
        var ii: i64 = safeI64(idxv.v[0]);
        if (base.kind == NK.ident) {
            if (envFind(ex, nameSlice(&base.name))) |v| {
                if (v.arr) |arr| {
                    if (ii >= 0 and ii < @as(i64, @intCast(v.arr_len))) arr[@intCast(ii)] = value;
                    return;
                }
                if (v.value.mat_n > 0) {
                    const n: usize = v.value.mat_n;
                    if (ii < 0) ii = 0;
                    if (ii >= n) ii = @intCast(n - 1);
                    for (0..n) |row| v.value.v[@as(usize, @intCast(ii)) * n + row] = value.v[row];
                    return;
                }
                if (ii >= 0 and ii < v.value.n) v.value.v[@intCast(ii)] = value.v[0];
            }
        }
    }
}
fn vecMap1(a: Value, comptime f: *const fn (f32) callconv(.c) f32) Value {
    var r = a;
    const cnt: usize = if (a.mat_n > 0) @as(usize, a.mat_n) * a.mat_n else a.n;
    for (0..cnt) |i| r.v[i] = f(a.v[i]);
    return r;
}
fn lengthOf(a: Value) f32 {
    var sum: f32 = 0;
    for (0..a.n) |i| sum += a.v[i] * a.v[i];
    return @sqrt(sum);
}

fn texFetchLevelIdx(tex: *const Texture, level_count: usize, lod_arg: f32) usize {
    if (level_count == 0) return 0;
    const base_idx = texBaseLevel(tex);
    const last_idx = texLastLevel(tex, level_count);
    var want: i64 = safeI64(floorf(lod_arg));
    if (want < 0) want = 0;
    want += @as(i64, @intCast(base_idx));
    if (want > @as(i64, @intCast(last_idx))) want = @intCast(last_idx);
    return @intCast(want);
}
fn fetchTexelLevel(tex: *Texture, level: usize, ix: i64, iy: i64, layer: i64) Value {
    var r = Value{ .n = 4 };
    r.v[3] = 1;
    if (level >= tex.level_count) return r;
    const lv = tex.levels[level];
    if (lv.w <= 0 or lv.h <= 0 or lv.depth <= 0) return r;
    if (ix < 0 or iy < 0 or layer < 0 or ix >= lv.w or iy >= lv.h or layer >= lv.depth) return r;
    const slice = @as(usize, @intCast(layer)) * @as(usize, @intCast(lv.w)) * @as(usize, @intCast(lv.h));
    const idx = slice + @as(usize, @intCast(iy)) * @as(usize, @intCast(lv.w)) + @as(usize, @intCast(ix));
    if (lv.ipixels != null) return glLevelTexelValue(if (lv.format != 0) lv.format else tex.format, lv, idx);
    if (lv.fpixels) |fp| {
        for (0..4) |k| r.v[k] = fp[idx * 4 + k];
        if (glIsSrgbFormat((if (lv.format != 0) lv.format else tex.format))) return glSrgbDecodeValue(r);
        return glIntTexelValue(r, (if (lv.format != 0) lv.format else tex.format));
    }
    const pixels = lv.pixels orelse return r;
    r = glByteTexelValue(pixels[idx], (if (lv.format != 0) lv.format else tex.format));
    if (glIsSrgbFormat((if (lv.format != 0) lv.format else tex.format))) r = glSrgbDecodeValue(r);
    return r;
}
fn glCoordI64(coord: Value, idx: usize) i64 {
    if (coord.has_u) {
        if (coord.u_signed) return @as(i32, @bitCast(coord.u[idx]));
        if (coord.u[idx] > 2147483647) return 2147483648;
        return coord.u[idx];
    }
    return safeI64(floorf(coord.v[idx]));
}
fn texelFetchBound(gl: *Gl, unit: usize, bound_id: c_uint, coord: Value, lod_arg: f32, layered: bool) Value {
    var r = Value{ .n = 4 };
    r.v[3] = 1;
    if (unit >= 8) return r;
    const tex = getTexture(gl, bound_id) orelse return r;
    const saved_params = applySampler(gl, unit, tex);
    defer restoreSampler(tex, saved_params);
    if (tex.level_count == 0 or !texComplete(gl, tex, false)) return r;
    const level = texFetchLevelIdx(tex, tex.level_count, lod_arg);
    const layer: i64 = if (layered) glCoordI64(coord, 2) else 0;
    return fetchTexelLevel(tex, level, glCoordI64(coord, 0), glCoordI64(coord, 1), layer);
}
fn texelFetchCube(gl: *Gl, unit: usize, coord: Value, lod_arg: f32) Value {
    var r = Value{ .n = 4 };
    r.v[3] = 1;
    if (unit >= 8) return r;
    const tex = getTexture(gl, gl.bound_cube[unit]) orelse return r;
    const saved_params = applySampler(gl, unit, tex);
    defer restoreSampler(tex, saved_params);
    if (tex.cube_level_count == 0 or !texComplete(gl, tex, true)) return r;
    const level = texFetchLevelIdx(tex, tex.cube_level_count, lod_arg);
    const face: i64 = if (coord.n >= 3) glCoordI64(coord, 2) else 0;
    if (face < 0 or face > 5) return r;
    const lv = tex.cube[@intCast(face)][level];
    if (lv.w <= 0 or lv.h <= 0) return r;
    const ix = glCoordI64(coord, 0);
    const iy = glCoordI64(coord, 1);
    if (ix < 0 or iy < 0 or ix >= lv.w or iy >= lv.h) return r;
    const idx = @as(usize, @intCast(iy)) * @as(usize, @intCast(lv.w)) + @as(usize, @intCast(ix));
    if (lv.ipixels != null) return glLevelTexelValue(if (lv.format != 0) lv.format else tex.format, lv, idx);
    if (lv.fpixels) |fp| {
        for (0..4) |k| r.v[k] = fp[idx * 4 + k];
        if (glIsSrgbFormat((if (lv.format != 0) lv.format else tex.format))) return glSrgbDecodeValue(r);
        return glIntTexelValue(r, (if (lv.format != 0) lv.format else tex.format));
    }
    const pixels = lv.pixels orelse return r;
    r = glByteTexelValue(pixels[idx], (if (lv.format != 0) lv.format else tex.format));
    if (glIsSrgbFormat((if (lv.format != 0) lv.format else tex.format))) r = glSrgbDecodeValue(r);
    return r;
}
fn evalCall(ex: *Exec, nd: Node) Value {
    const name = nameSlice(&nd.name);
    var args: [8]Value = @splat(.{});
    var argc: usize = 0;
    var cur = nd.a;
    const nodes = ex.shader.nodes orelse return scalar(0);
    while (cur >= 0 and argc < 8) {
        args[argc] = evalNode(ex, cur);
        argc += 1;
        cur = nodes[@intCast(cur)].next;
    }
    const ti = typeInfo(name);
    if (ti.ok and !ti.is_void) return constructValue(name, &args, argc);
    if (nameEq(name, "dFdx") or nameEq(name, "dFdy") or nameEq(name, "fwidth") or nameEq(name, "dFdxCoarse") or nameEq(name, "dFdyCoarse") or nameEq(name, "fwidthCoarse") or nameEq(name, "dFdxFine") or nameEq(name, "dFdyFine") or nameEq(name, "fwidthFine")) {
        const a = if (argc > 0) args[0] else scalar(0);
        const idx = ex.deriv_count;
        if (idx < 32) {
            ex.deriv_args[idx] = a;
            ex.deriv_count += 1;
        }
        var r = a;
        for (0..16) |i| r.v[i] = 0;
        if (ex.has_deriv and idx < 32) {
            const dxv = ex.deriv_dx[idx];
            const dyv = ex.deriv_dy[idx];
            for (0..a.n) |i| {
                r.v[i] = if (name[1] == 'F' and name[2] == 'd' and name[3] == 'x') dxv.v[i] else if (name[1] == 'F' and name[2] == 'd' and name[3] == 'y') dyv.v[i] else absf(dxv.v[i]) + absf(dyv.v[i]);
            }
        }
        return r;
    }
    if ((nameEq(name, "textureSize") or nameEq(name, "textureDimensions")) and argc >= 1) {
        const unit: usize = safeUnit(args[0].v[0]);
        var r = Value{ .n = 2 };
        if (unit < 8) {
            const size_lod: f32 = if (argc >= 2) args[1].v[0] else 0;
            const kind = args[0].sampler_kind;
            if (kind == 1 or kind == 5) {
                if (getTexture(ex.gl, ex.gl.bound_cube[unit])) |tex| {
                    if (tex.cube_level_count > 0) {
                        const lv = tex.cube[0][texFetchLevelIdx(tex, tex.cube_level_count, size_lod)];
                        r.v[0] = @floatFromInt(lv.w);
                        r.v[1] = @floatFromInt(lv.h);
                        return r;
                    }
                }
                return r;
            }
            if (kind == 2 or kind == 6 or kind == 3) {
                const bound_id = if (kind == 3) ex.gl.bound_3d_tex[unit] else ex.gl.bound_array_tex[unit];
                if (getTexture(ex.gl, bound_id)) |tex| {
                    if (tex.level_count > 0) {
                        const lv = tex.levels[texFetchLevelIdx(tex, tex.level_count, size_lod)];
                        r.n = 3;
                        r.v[0] = @floatFromInt(lv.w);
                        r.v[1] = @floatFromInt(lv.h);
                        r.v[2] = @floatFromInt(lv.depth);
                        return r;
                    }
                }
                r.n = 3;
                return r;
            }
            if (getTexture(ex.gl, ex.gl.bound_texture[unit])) |tex| {
                if (tex.level_count > 0) {
                    const lv = tex.levels[texFetchLevelIdx(tex, tex.level_count, size_lod)];
                    r.v[0] = @floatFromInt(lv.w);
                    r.v[1] = @floatFromInt(lv.h);
                    return r;
                }
            }
            if (getTexture(ex.gl, ex.gl.bound_cube[unit])) |tex| {
                if (tex.cube_level_count > 0) {
                    const lv = tex.cube[0][texFetchLevelIdx(tex, tex.cube_level_count, size_lod)];
                    r.v[0] = @floatFromInt(lv.w);
                    r.v[1] = @floatFromInt(lv.h);
                    return r;
                }
            }
            if (getTexture(ex.gl, ex.gl.bound_array_tex[unit]) orelse getTexture(ex.gl, ex.gl.bound_3d_tex[unit])) |tex| {
                if (tex.level_count > 0) {
                    const lv = tex.levels[texFetchLevelIdx(tex, tex.level_count, size_lod)];
                    r.n = 3;
                    r.v[0] = @floatFromInt(lv.w);
                    r.v[1] = @floatFromInt(lv.h);
                    r.v[2] = @floatFromInt(lv.depth);
                    return r;
                }
            }
        }
        return r;
    }
    if ((nameEq(name, "textureNumLevels") or nameEq(name, "textureNumLayers") or nameEq(name, "textureNumSamples")) and argc >= 1) {
        if (nameEq(name, "textureNumSamples")) return scalar(1);
        const unit: usize = safeUnit(args[0].v[0]);
        if (unit < 8) {
            const kind = args[0].sampler_kind;
            const bound_id = if (kind == 1 or kind == 5) ex.gl.bound_cube[unit] else if (kind == 2 or kind == 6) ex.gl.bound_array_tex[unit] else if (kind == 3) ex.gl.bound_3d_tex[unit] else ex.gl.bound_texture[unit];
            const tex = if (kind != 0) getTexture(ex.gl, bound_id) else getTexture(ex.gl, bound_id) orelse getTexture(ex.gl, ex.gl.bound_array_tex[unit]) orelse getTexture(ex.gl, ex.gl.bound_3d_tex[unit]) orelse getTexture(ex.gl, ex.gl.bound_cube[unit]);
            if (tex) |t| {
                const is_cube = kind == 1 or kind == 5 or (kind == 0 and t.is_cube and t.level_count == 0);
                const level_count = if (is_cube) t.cube_level_count else t.level_count;
                if (nameEq(name, "textureNumLevels")) {
                    if (level_count == 0) return scalar(1);
                    const base_idx = texBaseLevel(t);
                    const last_idx = texLastLevel(t, level_count);
                    return scalar(@floatFromInt(if (last_idx >= base_idx) last_idx - base_idx + 1 else 1));
                }
                if (is_cube) return scalar(6);
                if (t.level_count > 0) {
                    const lv = t.levels[@min(texBaseLevel(t), t.level_count - 1)];
                    if (lv.depth > 0) return scalar(@floatFromInt(lv.depth));
                }
            }
        }
        return scalar(1);
    }
    if ((nameEq(name, "texture") or nameEq(name, "texture2D")) and argc >= 2 and args[1].n >= 3 and args[0].sampler_kind == 4) {
        const unit: usize = safeUnit(args[0].v[0]);
        const sampled = sampleTexture(ex.gl, unit, args[1].v[0], args[1].v[1], if (argc >= 3) ex.lod * powf(2.0, if (args[2].v[0] == args[2].v[0]) clampf(args[2].v[0], -16, 16) else 0) else ex.lod, false);
        var func: c_int = 0x0203;
        if (unit < 8) {
            if (getGlSampler(ex.gl, ex.gl.bound_sampler[unit])) |smp| {
                func = smp.compare_func;
            } else if (getTexture(ex.gl, ex.gl.bound_texture[unit])) |tex| {
                func = tex.compare_func;
            }
        }
        return scalar(glCompareDepth(func, args[1].v[2], sampled.v[0]));
    }
    if (nameEq(name, "texture") and argc >= 2 and args[1].n >= 4 and args[0].sampler_kind == 6) {
        const unit: usize = safeUnit(args[0].v[0]);
        const sampled = sampleArrayTexture(ex.gl, unit, args[1].v[0], args[1].v[1], args[1].v[2], if (argc >= 3) ex.lod * powf(2.0, if (args[2].v[0] == args[2].v[0]) clampf(args[2].v[0], -16, 16) else 0) else ex.lod, false);
        var func: c_int = 0x0203;
        if (unit < 8) {
            if (getGlSampler(ex.gl, ex.gl.bound_sampler[unit])) |smp| {
                func = smp.compare_func;
            } else if (getTexture(ex.gl, ex.gl.bound_array_tex[unit])) |tex| {
                func = tex.compare_func;
            }
        }
        return scalar(glCompareDepth(func, args[1].v[3], sampled.v[0]));
    }
    if ((nameEq(name, "texture") or nameEq(name, "texelFetch") or nameEq(name, "textureLod")) and argc >= 2 and args[1].n >= 3) {
        const unit: usize = safeUnit(args[0].v[0]);
        if (unit < 8 and ex.gl.bound_array_tex[unit] != 0 and (args[0].sampler_kind == 0 or args[0].sampler_kind == 2 or args[0].sampler_kind == 6)) {
            if (nameEq(name, "texelFetch")) {
                return texelFetchBound(ex.gl, unit, ex.gl.bound_array_tex[unit], args[1], if (argc >= 3) args[2].v[0] else 0, true);
            }
            if (nameEq(name, "textureLod")) {
                return sampleArrayTexture(ex.gl, unit, args[1].v[0], args[1].v[1], args[1].v[2], if (argc >= 3) args[2].v[0] else 0, true);
            }
            return sampleArrayTexture(ex.gl, unit, args[1].v[0], args[1].v[1], args[1].v[2], if (argc >= 3) ex.lod * powf(2.0, if (args[2].v[0] == args[2].v[0]) clampf(args[2].v[0], -16, 16) else 0) else ex.lod, false);
        }
        if (unit < 8 and ex.gl.bound_3d_tex[unit] != 0 and (args[0].sampler_kind == 0 or args[0].sampler_kind == 3)) {
            if (nameEq(name, "texelFetch")) {
                return texelFetchBound(ex.gl, unit, ex.gl.bound_3d_tex[unit], args[1], if (argc >= 3) args[2].v[0] else 0, true);
            }
            if (nameEq(name, "textureLod")) {
                return sample3dTexture(ex.gl, unit, args[1].v[0], args[1].v[1], args[1].v[2], if (argc >= 3) args[2].v[0] else 0, true);
            }
            return sample3dTexture(ex.gl, unit, args[1].v[0], args[1].v[1], args[1].v[2], if (argc >= 3) ex.lod * powf(2.0, if (args[2].v[0] == args[2].v[0]) clampf(args[2].v[0], -16, 16) else 0) else ex.lod, false);
        }
    }
    if ((nameEq(name, "texture") or nameEq(name, "textureCube")) and argc >= 2 and args[1].n >= 4 and args[0].sampler_kind == 5) {
        const unit: usize = safeUnit(args[0].v[0]);
        const sampled = sampleCube(ex.gl, unit, args[1], if (argc >= 3) ex.lod * powf(2.0, if (args[2].v[0] == args[2].v[0]) clampf(args[2].v[0], -16, 16) else 0) else ex.lod, false);
        var func: c_int = 0x0203;
        if (unit < 8) {
            if (getGlSampler(ex.gl, ex.gl.bound_sampler[unit])) |smp| {
                func = smp.compare_func;
            } else if (getTexture(ex.gl, ex.gl.bound_cube[unit])) |tex| {
                func = tex.compare_func;
            }
        }
        return scalar(glCompareDepth(func, args[1].v[3], sampled.v[0]));
    }
    if (nameEq(name, "textureCube") or (nameEq(name, "texture") or nameEq(name, "textureLod") or nameEq(name, "texelFetch") or nameEq(name, "textureLoad")) and argc >= 2 and args[1].n >= 2 and (args[0].sampler_kind == 1 or args[0].sampler_kind == 5 or nameEq(name, "textureCube"))) {
        if (argc >= 2) {
            const unit: usize = safeUnit(args[0].v[0]);
            if (nameEq(name, "texelFetch") or nameEq(name, "textureLoad")) {
                return texelFetchCube(ex.gl, unit, args[1], if (argc >= 3) args[2].v[0] else 0);
            }
            if (nameEq(name, "textureLod")) return sampleCube(ex.gl, unit, args[1], if (argc >= 3) args[2].v[0] else 0, true);
            return sampleCube(ex.gl, unit, args[1], if (argc >= 3) ex.lod * powf(2.0, if (args[2].v[0] == args[2].v[0]) clampf(args[2].v[0], -16, 16) else 0) else ex.lod, false);
        }
        if (nameEq(name, "textureCube")) return Value{ .n = 4 };
    }
    if ((nameEq(name, "texture") or nameEq(name, "textureLod")) and argc >= 2 and args[1].n >= 3 and args[0].sampler_kind == 0) {
        const unit: usize = safeUnit(args[0].v[0]);
        if (unit < 8 and ex.gl.bound_texture[unit] == 0 and ex.gl.bound_cube[unit] != 0 and getTexture(ex.gl, ex.gl.bound_cube[unit]) != null and (getTexture(ex.gl, ex.gl.bound_cube[unit]) orelse unreachable).is_cube) {
            if (nameEq(name, "textureLod")) return sampleCube(ex.gl, unit, args[1], if (argc >= 3) args[2].v[0] else 0, true);
            return sampleCube(ex.gl, unit, args[1], ex.lod, false);
        }
    }
    if (nameEq(name, "texture2D") or nameEq(name, "texture") or nameEq(name, "texture2DProj") or nameEq(name, "texelFetch") or nameEq(name, "textureLoad") or nameEq(name, "textureLod") or nameEq(name, "textureGrad") or nameEq(name, "textureSample") or nameEq(name, "textureSampleLevel") or nameEq(name, "textureSampleBias") or nameEq(name, "textureSampleGrad")) {
        if (argc >= 2) {
            const unit: usize = safeUnit(args[0].v[0]);
            var u = args[1].v[0];
            var v = args[1].v[1];
            if (nameEq(name, "texelFetch") or nameEq(name, "textureLoad")) {
                if (unit < 8) return texelFetchBound(ex.gl, unit, ex.gl.bound_texture[unit], args[1], if (argc >= 3) args[2].v[0] else 0, false);
                var oob = Value{ .n = 4 };
                oob.v[3] = 1;
                return oob;
            }
            if (nameEq(name, "texture2DProj") and args[1].n >= 3 and args[1].v[2] != 0) {
                u /= args[1].v[2];
                v /= args[1].v[2];
            }
            if (nameEq(name, "textureLod") or nameEq(name, "textureSampleLevel")) {
                return sampleTexture(ex.gl, unit, u, v, if (argc >= 3) args[2].v[0] else 0, true);
            }
            var rho = ex.lod;
            if ((nameEq(name, "texture") or nameEq(name, "texture2D") or nameEq(name, "textureSampleBias")) and argc >= 3) {
                const bias_in = args[2].v[0];
                const bias = if (bias_in == bias_in) clampf(bias_in, -16, 16) else 0;
                rho = ex.lod * powf(2.0, bias);
            }
            if ((nameEq(name, "textureGrad") or nameEq(name, "textureSampleGrad")) and argc >= 4) {
                var gx: f32 = 0;
                var gy: f32 = 0;
                for (0..2) |k| {
                    if (args[2].v[k] == args[2].v[k]) gx += args[2].v[k] * args[2].v[k];
                    if (args[3].v[k] == args[3].v[k]) gy += args[3].v[k] * args[3].v[k];
                }
                rho = @sqrt(@max(gx, gy));
            }
            return sampleTexture(ex.gl, unit, u, v, rho, false);
        }
        return Value{ .n = 4 };
    }
    const funcs = ex.shader.funcs;
    if (funcs) |fs| {
        for (0..ex.shader.func_len) |i| {
            if (nameEq(nameSlice(&fs[i].name), name)) {
                if (ex.depth > 32) return scalar(0);
                const saved_len = ex.var_len;
                const saved_flow = ex.flow;
                for (0..fs[i].param_len) |pi| {
                    var pv = if (pi < argc) args[pi] else Value{};
                    pv.n = fs[i].params[pi].n;
                    pv.mat_n = fs[i].params[pi].mat_n;
                    envDeclare(ex, nameSlice(&fs[i].params[pi].name), pv);
                }
                ex.depth += 1;
                ex.flow = 0;
                execNode(ex, fs[i].body);
                ex.depth -= 1;
                const result = ex.ret;
                ex.flow = saved_flow;
                ex.var_len = saved_len;
                var r = result;
                if (fs[i].ret_n > 0) r.n = fs[i].ret_n;
                r.mat_n = fs[i].ret_mat;
                return r;
            }
        }
    }
    return builtinCall(name, &args, argc);
}
fn f32ToF16Bits(x: f32) u32 {
    const bits: u32 = @bitCast(x);
    const sign: u32 = (bits >> 16) & 0x8000;
    const exp: i32 = @as(i32, @intCast((bits >> 23) & 0xFF)) - 112;
    const frac: u32 = bits & 0x7FFFFF;
    if (exp >= 31) return sign | 0x7C00 | (if (frac != 0) @as(u32, 0x200) else 0);
    if (exp <= 0) {
        if (exp < -10) return sign;
        var m: u32 = frac | 0x800000;
        const shift: u5 = @intCast(14 - exp);
        const lsb: u32 = @as(u32, 1) << (shift - 1);
        const rounding_bias: u32 = lsb - 1 + ((m >> shift) & 1);
        m += rounding_bias;
        return sign | (m >> shift);
    }
    var half: u32 = sign | (@as(u32, @intCast(exp)) << 10) | (frac >> 13);
    if ((frac & 0x1FFF) > 0x1000 or ((frac & 0x1FFF) == 0x1000 and (half & 1) != 0)) half += 1;
    return half;
}
fn f16BitsToF32(half: u32) f32 {
    const sign: u32 = (half & 0x8000) << 16;
    const exp: u32 = (half >> 10) & 0x1F;
    var frac: u32 = half & 0x3FF;
    if (exp == 0) {
        if (frac == 0) return @bitCast(sign);
        var e: i32 = -14;
        while ((frac & 0x400) == 0) {
            frac <<= 1;
            e -= 1;
        }
        frac &= 0x3FF;
        return @bitCast(sign | (@as(u32, @intCast(e + 127)) << 23) | (frac << 13));
    }
    if (exp == 31) return @bitCast(sign | 0x7F800000 | (frac << 13));
    return @bitCast(sign | ((exp + 112) << 23) | (frac << 13));
}
fn builtinCall(name: []const u8, args: [*]const Value, argc: usize) Value {
    const a = if (argc > 0) args[0] else scalar(0);
    const b = if (argc > 1) args[1] else scalar(0);
    const cc = if (argc > 2) args[2] else scalar(0);
    if (nameEq(name, "sin")) return vecMap1(a, sinf);
    if (nameEq(name, "cos")) return vecMap1(a, cosf);
    if (nameEq(name, "tan")) return vecMap1(a, tanf);
    if (nameEq(name, "asin")) return vecMap1(a, asinf);
    if (nameEq(name, "acos")) return vecMap1(a, acosf);
    if (nameEq(name, "atan")) {
        if (argc >= 2) {
            var r = a;
            for (0..a.n) |i| r.v[i] = atan2f(a.v[i], if (b.n == 1) b.v[0] else b.v[i]);
            return r;
        }
        return vecMap1(a, atanf);
    }
    if (nameEq(name, "pow")) {
        var r = a;
        for (0..a.n) |i| r.v[i] = powf(a.v[i], if (b.n == 1) b.v[0] else b.v[i]);
        return r;
    }
    if (nameEq(name, "exp")) return vecMap1(a, expf);
    if (nameEq(name, "log")) return vecMap1(a, logf);
    if (nameEq(name, "exp2")) {
        var r = a;
        for (0..a.n) |i| r.v[i] = powf(2, a.v[i]);
        return r;
    }
    if (nameEq(name, "log2")) {
        var r = a;
        for (0..a.n) |i| r.v[i] = logf(a.v[i]) / logf(2);
        return r;
    }
    if (nameEq(name, "sqrt")) {
        var r = a;
        for (0..a.n) |i| r.v[i] = if (a.v[i] > 0) @sqrt(a.v[i]) else 0;
        return r;
    }
    if (nameEq(name, "inversesqrt") or nameEq(name, "inverseSqrt")) {
        var r = a;
        for (0..a.n) |i| r.v[i] = if (a.v[i] > 0) 1.0 / @sqrt(a.v[i]) else 0;
        return r;
    }
    if (nameEq(name, "abs")) {
        var r = a;
        for (0..a.n) |i| r.v[i] = absf(a.v[i]);
        return r;
    }
    if (nameEq(name, "sign")) {
        var r = a;
        for (0..a.n) |i| r.v[i] = if (a.v[i] > 0) 1 else if (a.v[i] < 0) -1 else 0;
        return r;
    }
    if (nameEq(name, "floor")) return vecMap1(a, floorf);
    if (nameEq(name, "ceil")) return vecMap1(a, ceilf);
    if (nameEq(name, "fract")) {
        var r = a;
        for (0..a.n) |i| r.v[i] = a.v[i] - floorf(a.v[i]);
        return r;
    }
    if (nameEq(name, "mod")) return applyBinary(OP.mod, a, b);
    if (nameEq(name, "min")) {
        var r = a;
        for (0..a.n) |i| {
            const bv = if (b.n == 1) b.v[0] else b.v[i];
            r.v[i] = if (a.v[i] < bv) a.v[i] else bv;
        }
        return r;
    }
    if (nameEq(name, "max")) {
        var r = a;
        for (0..a.n) |i| {
            const bv = if (b.n == 1) b.v[0] else b.v[i];
            r.v[i] = if (a.v[i] > bv) a.v[i] else bv;
        }
        return r;
    }
    if (nameEq(name, "clamp")) {
        var r = a;
        for (0..a.n) |i| {
            const lo = if (b.n == 1) b.v[0] else b.v[i];
            const hi = if (cc.n == 1) cc.v[0] else cc.v[i];
            r.v[i] = clampf(a.v[i], lo, hi);
        }
        return r;
    }
    if (nameEq(name, "mix")) {
        var r = a;
        for (0..a.n) |i| {
            const bv = if (b.n == 1) b.v[0] else b.v[i];
            const t = if (cc.n == 1) cc.v[0] else cc.v[i];
            r.v[i] = a.v[i] + (bv - a.v[i]) * t;
        }
        return r;
    }
    if (nameEq(name, "step")) {
        var r = b;
        for (0..b.n) |i| {
            const edge = if (a.n == 1) a.v[0] else a.v[i];
            r.v[i] = if (b.v[i] < edge) 0 else 1;
        }
        return r;
    }
    if (nameEq(name, "smoothstep")) {
        var r = cc;
        for (0..cc.n) |i| {
            const e0 = if (a.n == 1) a.v[0] else a.v[i];
            const e1 = if (b.n == 1) b.v[0] else b.v[i];
            var t: f32 = 0;
            if (e1 != e0) t = clampf((cc.v[i] - e0) / (e1 - e0), 0, 1);
            r.v[i] = t * t * (3.0 - 2.0 * t);
        }
        return r;
    }
    if (nameEq(name, "length")) return scalar(lengthOf(a));
    if (nameEq(name, "distance")) {
        const d = applyBinary(OP.sub, a, b);
        return scalar(lengthOf(d));
    }
    if (nameEq(name, "dot")) {
        var sum: f32 = 0;
        for (0..a.n) |i| sum += a.v[i] * b.v[i];
        return scalar(sum);
    }
    if (nameEq(name, "cross")) {
        var r = Value{ .n = 3 };
        r.v[0] = a.v[1] * b.v[2] - a.v[2] * b.v[1];
        r.v[1] = a.v[2] * b.v[0] - a.v[0] * b.v[2];
        r.v[2] = a.v[0] * b.v[1] - a.v[1] * b.v[0];
        return r;
    }
    if (nameEq(name, "normalize")) {
        const l = lengthOf(a);
        var r = a;
        if (l > 0) {
            for (0..a.n) |i| r.v[i] = a.v[i] / l;
        }
        return r;
    }
    if (nameEq(name, "reflect")) {
        var d: f32 = 0;
        for (0..a.n) |i| d += b.v[i] * a.v[i];
        var r = a;
        for (0..a.n) |i| r.v[i] = a.v[i] - 2.0 * d * b.v[i];
        return r;
    }
    if (nameEq(name, "refract")) {
        const eta = cc.v[0];
        var d: f32 = 0;
        for (0..a.n) |i| d += b.v[i] * a.v[i];
        const k = 1.0 - eta * eta * (1.0 - d * d);
        var r = Value{ .n = a.n };
        if (k < 0) return r;
        for (0..a.n) |i| r.v[i] = eta * a.v[i] - (eta * d + @sqrt(k)) * b.v[i];
        return r;
    }
    if (nameEq(name, "radians")) {
        var r = a;
        for (0..a.n) |i| r.v[i] = a.v[i] * 3.141592653589793 / 180.0;
        return r;
    }
    if (nameEq(name, "degrees")) {
        var r = a;
        for (0..a.n) |i| r.v[i] = a.v[i] * 180.0 / 3.141592653589793;
        return r;
    }
    if (nameEq(name, "lessThan")) return applyBinary(OP.lt, a, b);
    if (nameEq(name, "lessThanEqual")) return applyBinary(OP.le, a, b);
    if (nameEq(name, "greaterThan")) return applyBinary(OP.gt, a, b);
    if (nameEq(name, "greaterThanEqual")) return applyBinary(OP.ge, a, b);
    if (nameEq(name, "equal")) return applyBinary(OP.eq, a, b);
    if (nameEq(name, "notEqual")) return applyBinary(OP.ne, a, b);
    if (nameEq(name, "any")) {
        for (0..a.n) |i| {
            if (a.v[i] != 0) return scalar(1);
        }
        return scalar(0);
    }
    if (nameEq(name, "all")) {
        for (0..a.n) |i| {
            if (a.v[i] == 0) return scalar(0);
        }
        return scalar(1);
    }
    if (nameEq(name, "not")) {
        var r = a;
        for (0..a.n) |i| r.v[i] = if (a.v[i] == 0) 1 else 0;
        return r;
    }
    if (nameEq(name, "sinh")) return vecMap1(a, sinhf);
    if (nameEq(name, "asinh")) return vecMap1(a, asinhf);
    if (nameEq(name, "acosh")) return vecMap1(a, acoshf);
    if (nameEq(name, "atanh")) return vecMap1(a, atanhf);
    if (nameEq(name, "cosh")) return vecMap1(a, coshf);
    if (nameEq(name, "tanh")) return vecMap1(a, tanhf);
    if (nameEq(name, "trunc")) return vecMap1(a, truncf);
    if (nameEq(name, "round")) return vecMap1(a, roundf);
    if (nameEq(name, "roundEven")) return vecMap1(a, rintf);
    if (nameEq(name, "isnan")) { var r = a; for (0..a.n) |i| r.v[i] = if (a.v[i] != a.v[i]) 1 else 0; return r; }
    if (nameEq(name, "isinf")) { var r = a; for (0..a.n) |i| r.v[i] = if (a.v[i] > 3.0e38 or a.v[i] < -3.0e38) 1 else 0; return r; }
    if (nameEq(name, "floatBitsToInt") or nameEq(name, "floatBitsToUint")) { var r = a; for (0..a.n) |i| { const bits: u32 = @bitCast(a.v[i]); r.v[i] = @floatFromInt(@as(i32, @bitCast(bits))); } return r; }
    if (nameEq(name, "intBitsToFloat") or nameEq(name, "uintBitsToFloat")) { var r = a; for (0..a.n) |i| { const bits: u32 = @bitCast(safeCInt(a.v[i])); r.v[i] = @bitCast(bits); } return r; }
    if (nameEq(name, "faceforward") or nameEq(name, "faceForward")) {
        var d: f32 = 0;
        for (0..a.n) |i| d += cc.v[i] * b.v[i];
        var r = a;
        if (d >= 0) { for (0..a.n) |i| r.v[i] = -a.v[i]; }
        return r;
    }
    if (nameEq(name, "matrixCompMult")) { var r = a; const cnt: usize = if (a.mat_n > 0) @as(usize, a.mat_n) * a.mat_n else a.n; for (0..cnt) |i| r.v[i] = a.v[i] * b.v[i]; return r; }
    if (nameEq(name, "outerProduct")) {
        const n: usize = if (a.n > b.n) a.n else b.n;
        var r = Value{ .n = @intCast(n), .mat_n = @intCast(n) };
        for (0..n) |col| { for (0..n) |row| { r.v[col * n + row] = a.v[row] * b.v[col]; } }
        return r;
    }
    if (nameEq(name, "transpose")) {
        const n: usize = if (a.mat_n > 0) a.mat_n else 1;
        var r = a;
        for (0..n) |col| { for (0..n) |row| { r.v[col * n + row] = a.v[row * n + col]; } }
        return r;
    }
    if (nameEq(name, "determinant")) {
        if (a.mat_n == 2) return scalar(a.v[0] * a.v[3] - a.v[2] * a.v[1]);
        if (a.mat_n == 3) return scalar(a.v[0] * (a.v[4] * a.v[8] - a.v[7] * a.v[5]) - a.v[3] * (a.v[1] * a.v[8] - a.v[7] * a.v[2]) + a.v[6] * (a.v[1] * a.v[5] - a.v[4] * a.v[2]));
        if (a.mat_n == 4) {
            const m = a.v;
            const s0 = m[0] * m[5] - m[4] * m[1];
            const s1 = m[0] * m[9] - m[8] * m[1];
            const s2 = m[0] * m[13] - m[12] * m[1];
            const s3 = m[4] * m[9] - m[8] * m[5];
            const s4 = m[4] * m[13] - m[12] * m[5];
            const s5 = m[8] * m[13] - m[12] * m[9];
            const c5 = m[10] * m[15] - m[14] * m[11];
            const c4 = m[6] * m[15] - m[14] * m[7];
            const c3 = m[6] * m[11] - m[10] * m[7];
            const c2 = m[2] * m[15] - m[14] * m[3];
            const c1 = m[2] * m[11] - m[10] * m[3];
            const c0 = m[2] * m[7] - m[6] * m[3];
            return scalar(s0 * c5 - s1 * c4 + s2 * c3 + s3 * c2 - s4 * c1 + s5 * c0);
        }
        return scalar(a.v[0]);
    }
    if (nameEq(name, "inverse")) {
        const n: usize = if (a.mat_n > 0) a.mat_n else 1;
        var aug: [4][8]f32 = @splat(@splat(0));
        for (0..n) |row| { for (0..n) |col| { aug[row][col] = a.v[col * n + row]; } aug[row][n + row] = 1; }
        for (0..n) |col| {
            var piv = col;
            var best = absf(aug[col][col]);
            for (col + 1..n) |row| { if (absf(aug[row][col]) > best) { best = absf(aug[row][col]); piv = row; } }
            if (best < 1.0e-12) return a;
            if (piv != col) { const tmp = aug[col]; aug[col] = aug[piv]; aug[piv] = tmp; }
            const d = aug[col][col];
            for (0..2 * n) |k| aug[col][k] /= d;
            for (0..n) |row| {
                if (row == col) continue;
                const f = aug[row][col];
                if (f != 0) { for (0..2 * n) |k| aug[row][k] -= f * aug[col][k]; }
            }
        }
        var r = a;
        for (0..n) |row| { for (0..n) |col| { r.v[col * n + row] = aug[row][n + col]; } }
        return r;
    }
    if (nameEq(name, "packSnorm4x8") or nameEq(name, "packUnorm4x8") or nameEq(name, "pack4x8snorm") or nameEq(name, "pack4x8unorm")) {
        var bits: u32 = 0;
        for (0..4) |i| {
            const q: u32 = if (nameEq(name, "packSnorm4x8") or nameEq(name, "pack4x8snorm")) @bitCast(@as(i32, @intFromFloat(@round(clampf(a.v[i], -1, 1) * 127.0))) & 0xFF) else @intFromFloat(@round(clampf(a.v[i], 0, 1) * 255.0));
            bits |= (q & 0xFF) << @intCast(i * 8);
        }
        return bitsValue(bits);
    }
    if (nameEq(name, "unpackSnorm4x8") or nameEq(name, "unpackUnorm4x8") or nameEq(name, "unpack4x8snorm") or nameEq(name, "unpack4x8unorm")) {
        const bits: u32 = valueBits(a, 0);
        var r = Value{ .n = 4 };
        for (0..4) |i| {
            const byte = (bits >> @intCast(i * 8)) & 0xFF;
            r.v[i] = if (nameEq(name, "unpackSnorm4x8") or nameEq(name, "unpack4x8snorm")) clampf(@as(f32, @floatFromInt(@as(i8, @bitCast(@as(u8, @intCast(byte)))))) / 127.0, -1, 1) else @as(f32, @floatFromInt(byte)) / 255.0;
        }
        return r;
    }
    if (nameEq(name, "bitCount")) { var r = a; r.has_u = false; for (0..a.n) |i| { var bits: u32 = valueBits(a, i); var cnt: f32 = 0; while (bits != 0) { cnt += @floatFromInt(bits & 1); bits >>= 1; } r.v[i] = cnt; } return r; }
    if (nameEq(name, "bitfieldReverse") or nameEq(name, "reverseBits")) { var r = a; r.has_u = true; for (0..a.n) |i| { const bits: u32 = valueBits(a, i); var rev: u32 = 0; for (0..32) |k| { rev = (rev << 1) | ((bits >> @intCast(k)) & 1); } r.u[i] = rev; r.v[i] = @floatFromInt(@as(i32, @bitCast(rev))); } return r; }
    if (nameEq(name, "findLSB")) { var r = a; for (0..a.n) |i| { const bits: u32 = @bitCast(safeCInt(a.v[i])); r.v[i] = -1; for (0..32) |k| { if ((bits >> @intCast(k)) & 1 != 0) { r.v[i] = @floatFromInt(k); break; } } } return r; }
    if (nameEq(name, "findMSB")) { var r = a; for (0..a.n) |i| { const bits: u32 = @bitCast(safeCInt(a.v[i])); r.v[i] = -1; var k: usize = 32; while (k > 0) { k -= 1; if ((bits >> @intCast(k)) & 1 != 0) { r.v[i] = @floatFromInt(k); break; } } } return r; }
    if (nameEq(name, "saturate")) { var r = a; for (0..a.n) |i| r.v[i] = clampf(a.v[i], 0, 1); return r; }
    if (nameEq(name, "fma")) { var r = a; for (0..a.n) |i| { const bv = if (b.n == 1) b.v[0] else b.v[i]; const cv = if (cc.n == 1) cc.v[0] else cc.v[i]; r.v[i] = a.v[i] * bv + cv; } return r; }
    if (nameEq(name, "ldexp")) { var r = a; for (0..a.n) |i| { const e = if (b.n == 1) b.v[0] else b.v[i]; r.v[i] = a.v[i] * powf(2, e); } return r; }
    if (nameEq(name, "atan2")) { var r = a; for (0..a.n) |i| r.v[i] = atan2f(a.v[i], if (b.n == 1) b.v[0] else b.v[i]); return r; }
    if (nameEq(name, "countOneBits") or nameEq(name, "countLeadingZeros") or nameEq(name, "countTrailingZeros") or nameEq(name, "firstLeadingBit") or nameEq(name, "firstTrailingBit")) {
        var r = a;
        r.has_u = false;
        for (0..a.n) |i| {
            const bits: u32 = valueBits(a, i);
            if (nameEq(name, "countOneBits")) {
                r.v[i] = @floatFromInt(@popCount(bits));
            } else if (nameEq(name, "countLeadingZeros")) {
                r.v[i] = @floatFromInt(@clz(bits));
            } else if (nameEq(name, "countTrailingZeros")) {
                r.v[i] = @floatFromInt(@ctz(bits));
            } else if (nameEq(name, "firstLeadingBit")) {
                r.v[i] = if (bits == 0) -1 else @floatFromInt(31 - @clz(bits));
            } else {
                r.v[i] = if (bits == 0) -1 else @floatFromInt(@ctz(bits));
            }
        }
        return r;
    }
    if (nameEq(name, "extractBits")) {
        var r = a;
        r.has_u = true;
        const offset: u32 = @intCast(safeUnit(b.v[0]));
        const count: u32 = @intCast(safeUnit(cc.v[0]));
        for (0..a.n) |i| {
            const bits: u32 = valueBits(a, i);
            if (count == 0 or offset >= 32) {
                r.u[i] = 0;
                r.v[i] = 0;
            } else {
                const n = @min(count, 32 - offset);
                const mask: u32 = if (n >= 32) 0xffffffff else (@as(u32, 1) << @intCast(n)) - 1;
                const extracted: u32 = (bits >> @intCast(offset)) & mask;
                r.u[i] = extracted;
                r.v[i] = @floatFromInt(@as(i32, @bitCast(extracted)));
            }
        }
        return r;
    }
    if (nameEq(name, "insertBits")) {
        var r = a;
        r.has_u = true;
        const offset: u32 = @intCast(safeUnit(cc.v[0]));
        const count: u32 = if (argc > 3) @intCast(safeUnit(args[3].v[0])) else 0;
        for (0..a.n) |i| {
            const base: u32 = valueBits(a, i);
            const ins: u32 = valueBits(b, if (b.n == 1) 0 else i);
            if (count == 0 or offset >= 32) {
                r.u[i] = base;
                r.v[i] = a.v[i];
            } else {
                const n = @min(count, 32 - offset);
                const mask: u32 = (if (n >= 32) @as(u32, 0xffffffff) else (@as(u32, 1) << @intCast(n)) - 1) << @intCast(offset);
                const inserted: u32 = (base & ~mask) | ((ins << @intCast(offset)) & mask);
                r.u[i] = inserted;
                r.v[i] = @floatFromInt(@as(i32, @bitCast(inserted)));
            }
        }
        return r;
    }
    if (nameEq(name, "pack2x16float") or nameEq(name, "pack2x16snorm") or nameEq(name, "pack2x16unorm")) {
        var bits: u32 = 0;
        for (0..2) |i| {
            const q: u32 = if (nameEq(name, "pack2x16float")) f32ToF16Bits(a.v[i]) else if (nameEq(name, "pack2x16snorm")) @as(u32, @bitCast(@as(i32, @intFromFloat(@round(clampf(a.v[i], -1, 1) * 32767.0))) & 0xFFFF)) else @intFromFloat(@round(clampf(a.v[i], 0, 1) * 65535.0));
            bits |= (q & 0xFFFF) << @intCast(i * 16);
        }
        return bitsValue(bits);
    }
    if (nameEq(name, "unpack2x16float") or nameEq(name, "unpack2x16snorm") or nameEq(name, "unpack2x16unorm")) {
        const bits: u32 = valueBits(a, 0);
        var r = Value{ .n = 2 };
        for (0..2) |i| {
            const half = (bits >> @intCast(i * 16)) & 0xFFFF;
            r.v[i] = if (nameEq(name, "unpack2x16float")) f16BitsToF32(half) else if (nameEq(name, "unpack2x16snorm")) clampf(@as(f32, @floatFromInt(@as(i16, @bitCast(@as(u16, @intCast(half)))))) / 32767.0, -1, 1) else @as(f32, @floatFromInt(half)) / 65535.0;
        }
        return r;
    }
    if (nameEq(name, "dot4I8Packed") or nameEq(name, "dot4U8Packed")) {
        const ab: u32 = valueBits(a, 0);
        const bb: u32 = valueBits(b, 0);
        var sum: i64 = 0;
        for (0..4) |i| {
            const av: i64 = if (nameEq(name, "dot4I8Packed")) @as(i8, @bitCast(@as(u8, @intCast((ab >> @intCast(i * 8)) & 0xFF)))) else @intCast((ab >> @intCast(i * 8)) & 0xFF);
            const bv: i64 = if (nameEq(name, "dot4I8Packed")) @as(i8, @bitCast(@as(u8, @intCast((bb >> @intCast(i * 8)) & 0xFF)))) else @intCast((bb >> @intCast(i * 8)) & 0xFF);
            sum += av * bv;
        }
        return scalar(@floatFromInt(sum));
    }
    if (nameEq(name, "pack4xI8") or nameEq(name, "pack4xU8")) {
        var bits: u32 = 0;
        for (0..4) |i| {
            const raw: i64 = if (a.has_u) (if (a.u_signed) @as(i32, @bitCast(a.u[i])) else @as(i64, a.u[i])) else safeI64(a.v[i]);
            const q: u32 = if (nameEq(name, "pack4xI8")) @bitCast(@as(i32, @intCast(@max(-128, @min(127, raw)))) & 0xFF) else @intCast(@max(0, @min(255, raw)));
            bits |= (q & 0xFF) << @intCast(i * 8);
        }
        return bitsValue(bits);
    }
    if (nameEq(name, "unpack4xI8") or nameEq(name, "unpack4xU8")) {
        const bits: u32 = valueBits(a, 0);
        var r = Value{ .n = 4 };
        r.has_u = true;
        r.u_signed = nameEq(name, "unpack4xI8");
        for (0..4) |i| {
            const byte = (bits >> @intCast(i * 8)) & 0xFF;
            if (nameEq(name, "unpack4xI8")) {
                const sv: i32 = @as(i8, @bitCast(@as(u8, @intCast(byte))));
                r.v[i] = @floatFromInt(sv);
                r.u[i] = @bitCast(sv);
            } else {
                r.v[i] = @floatFromInt(byte);
                r.u[i] = byte;
            }
        }
        return r;
    }
    if (nameEq(name, "subgroupElect")) return scalar(1);
    if (nameEq(name, "subgroupBallot")) { var r = Value{ .n = 4 }; r.has_u = true; const on: u32 = if (a.v[0] != 0) 1 else 0; r.u[0] = on; r.v[0] = @floatFromInt(on); return r; }
    if (nameEq(name, "subgroupAll") or nameEq(name, "subgroupAny")) return scalar(if (a.v[0] != 0) 1 else 0);
    if (nameEq(name, "subgroupExclusiveAdd")) return scalar(0);
    if (nameEq(name, "subgroupExclusiveMul")) return scalar(1);
    if (nameEq(name, "subgroupAdd") or nameEq(name, "subgroupMul") or nameEq(name, "subgroupMin") or nameEq(name, "subgroupMax") or nameEq(name, "subgroupAnd") or nameEq(name, "subgroupOr") or nameEq(name, "subgroupXor") or nameEq(name, "subgroupInclusiveAdd") or nameEq(name, "subgroupInclusiveMul") or nameEq(name, "subgroupShuffle") or nameEq(name, "subgroupShuffleXor") or nameEq(name, "subgroupShuffleUp") or nameEq(name, "subgroupShuffleDown")) return a;
    if (nameEq(name, "quantizeToF16")) { var r = a; for (0..a.n) |i| r.v[i] = f16BitsToF32(f32ToF16Bits(a.v[i])); return r; }
    if (nameEq(name, "dFdx") or nameEq(name, "dFdy") or nameEq(name, "fwidth")) {
        var r = a;
        for (0..a.n) |i| r.v[i] = 0;
        return r;
    }
    return scalar(0);
}
fn execNode(ex: *Exec, idx: i32) void {
    if (idx < 0 or ex.flow != 0) return;
    if (ex.budget <= 0) return;
    ex.budget -= 1;
    const nodes = ex.shader.nodes orelse return;
    const nd = nodes[@intCast(idx)];
    switch (nd.kind) {
        NK.block => {
            const saved = ex.var_len;
            var cur = nd.a;
            while (cur >= 0 and ex.flow == 0) {
                execNode(ex, cur);
                cur = nodes[@intCast(cur)].next;
            }
            if (ex.depth == 0 or true) {
                var keep = saved;
                while (keep < ex.var_len) : (keep += 1) {
                    const nm = nameSlice(&ex.vars[keep].name);
                    if (nm.len > 3 and nm[0] == 'g' and nm[1] == 'l' and nm[2] == '_') {
                        if (envFind(ex, nm)) |v| {
                            _ = v;
                        }
                    }
                }
            }
            ex.var_len = saved;
        },
        NK.decl_list => {
            var cur = nd.a;
            while (cur >= 0) {
                execNode(ex, cur);
                cur = nodes[@intCast(cur)].next;
            }
        },
        NK.decl => {
            const d = nd;
            var val = Value{};
            val.n = @intCast(d.aux & 0xFF);
            val.mat_n = @intCast((d.aux >> 8) & 0xFF);
            val.sampler = ((d.aux >> 24) & 1) != 0;
            if (val.mat_n > 0) {
                for (0..@as(usize, val.mat_n)) |i| val.v[i * @as(usize, val.mat_n) + i] = 1;
            }
            if (d.a >= 0) {
                const init = evalNode(ex, d.a);
                val.v = init.v;
                if (init.mat_n > 0) val.mat_n = init.mat_n;
            }
            envDeclare(ex, nameSlice(&d.name), val);
            if (d.num > 0 and ex.var_len > 0) {
                const arr_len: usize = safeUnit(d.num);
                const raw = c.calloc(arr_len, @sizeOf(Value));
                if (raw) |r| {
                    ex.vars[ex.var_len - 1].arr = @ptrCast(@alignCast(r));
                    ex.vars[ex.var_len - 1].arr_len = arr_len;
                    ex.vars[ex.var_len - 1].arr_owned = true;
                    for (0..arr_len) |i| (ex.vars[ex.var_len - 1].arr orelse unreachable)[i] = val;
                }
            }
        },
        NK.expr_stmt => {
            _ = evalNode(ex, nd.a);
        },
        NK.if_stmt => {
            const cond = evalNode(ex, nd.a);
            if (cond.v[0] != 0) {
                execNode(ex, nd.b);
            } else if (nd.cc >= 0) {
                execNode(ex, nd.cc);
            }
        },
        NK.for_stmt => {
            const saved = ex.var_len;
            if (nd.a >= 0) {
                if (nodes[@intCast(nd.a)].kind == NK.decl or nodes[@intCast(nd.a)].kind == NK.decl_list) {
                    execNode(ex, nd.a);
                } else {
                    _ = evalNode(ex, nd.a);
                }
            }
            var iter: usize = 0;
            while (iter < 100000 and ex.budget > 0) : (iter += 1) {
                if (nd.b >= 0) {
                    const cond = evalNode(ex, nd.b);
                    if (cond.v[0] == 0) break;
                }
                ex.flow = 0;
                execNode(ex, nd.d);
                if (ex.flow == 3 or ex.flow == 4) break;
                ex.flow = 0;
                if (nd.cc >= 0) _ = evalNode(ex, nd.cc);
            }
            if (ex.flow != 3 and ex.flow != 4) ex.flow = 0;
            ex.var_len = saved;
        },
        NK.while_stmt => {
            var iter: usize = 0;
            while (iter < 100000 and ex.budget > 0) : (iter += 1) {
                if (nd.aux == 0) {
                    const cond = evalNode(ex, nd.a);
                    if (cond.v[0] == 0) break;
                }
                ex.flow = 0;
                execNode(ex, nd.b);
                if (ex.flow == 3 or ex.flow == 4) break;
                ex.flow = 0;
                if (nd.aux == 1) {
                    const cond = evalNode(ex, nd.a);
                    if (cond.v[0] == 0) break;
                }
            }
            if (ex.flow != 3 and ex.flow != 4) ex.flow = 0;
        },
        NK.return_stmt => {
            if (nd.a >= 0) ex.ret = evalNode(ex, nd.a);
            ex.flow = 3;
        },
        NK.break_stmt => ex.flow = 1,
        NK.continue_stmt => ex.flow = 2,
        NK.discard_stmt => {
            ex.discarded = true;
            ex.flow = 4;
        },
        else => {
            _ = evalNode(ex, idx);
        },
    }
}

fn execCleanup(ex: *Exec) void {
    for (0..ex.var_len) |i| {
        if (ex.vars[i].arr_owned) c.free(@ptrCast(ex.vars[i].arr));
        ex.vars[i].arr = null;
        ex.vars[i].arr_owned = false;
    }
    ex.var_len = 0;
}
const VertexOut = struct {
    pos: Value = .{ .n = 4, .v = .{ 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 } },
    varyings: [16]Value = @splat(.{}),
    point_size: f32 = 1,
};
fn fetchAttrib(gl: *Gl, loc: usize, vertex_index: usize, instance_index: usize) Value {
    var r = Value{ .n = 4, .v = .{ 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 } };
    if (loc >= 16) return r;
    const at = gl.attribs[loc];
    if (!at.enabled) {
        for (0..4) |i| r.v[i] = at.constant[i];
        return r;
    }
    const buf = getBuffer(gl, at.buffer) orelse return r;
    const data = buf.data orelse return r;
    const fetch_index = if (at.divisor > 0) instance_index / @as(usize, at.divisor) else vertex_index;
    const comp_size: usize = switch (at.type) {
        0x1400, 0x1401 => 1,
        0x1402, 0x1403 => 2,
        else => 4,
    };
    const stride: usize = if (at.stride > 0) @intCast(at.stride) else comp_size * @as(usize, @intCast(if (at.size > 0) at.size else 1));
    const base = at.offset + fetch_index * stride;
    const count: usize = @intCast(if (at.size < 1) 1 else if (at.size > 4) 4 else at.size);
    for (0..count) |i| {
        const off = base + i * comp_size;
        if (off + comp_size > buf.len) {
            r.v[i] = 0;
            continue;
        }
        const ptr = data + off;
        r.v[i] = switch (at.type) {
            0x1406 => @as(*align(1) const f32, @ptrCast(ptr)).*,
            0x1401 => if (at.normalized) @as(f32, @floatFromInt(ptr[0])) / 255.0 else @floatFromInt(ptr[0]),
            0x1400 => if (at.normalized) @as(f32, @floatFromInt(@as(i8, @bitCast(ptr[0])))) / 127.0 else @floatFromInt(@as(i8, @bitCast(ptr[0]))),
            0x1403 => blk: {
                const v = @as(*align(1) const u16, @ptrCast(ptr)).*;
                break :blk if (at.normalized) @as(f32, @floatFromInt(v)) / 65535.0 else @floatFromInt(v);
            },
            0x1402 => blk: {
                const v = @as(*align(1) const i16, @ptrCast(ptr)).*;
                break :blk if (at.normalized) @as(f32, @floatFromInt(v)) / 32767.0 else @floatFromInt(v);
            },
            0x1405 => @floatFromInt(@as(*align(1) const u32, @ptrCast(ptr)).*),
            0x1404 => @floatFromInt(@as(*align(1) const i32, @ptrCast(ptr)).*),
            else => 0,
        };
    }
    return r;
}
fn declareUniforms(ex: *Exec, prog: *Program) void {
    if (prog.uniforms) |us| {
        for (0..prog.uniform_len) |i| {
            envDeclare(ex, nameSlice(&us[i].name), us[i].value);
            if (us[i].arr) |arr| {
                ex.vars[ex.var_len - 1].arr = arr;
                ex.vars[ex.var_len - 1].arr_len = us[i].arr_len;
            }
        }
    }
}
fn runVertex(gl: *Gl, prog: *Program, vs: *Shader, vertex_index: usize, instance_index: usize, out: *VertexOut) void {
    var ex = Exec{ .gl = gl, .shader = vs };
    declareUniforms(&ex, prog);
    if (prog.attribs) |ats| {
        for (0..prog.attrib_len) |i| {
            const loc: usize = if (ats[i].location >= 0) @intCast(ats[i].location) else i;
            var v = fetchAttrib(gl, loc, vertex_index, instance_index);
            v.n = ats[i].n;
            v.mat_n = ats[i].mat_n;
            if (ats[i].mat_n > 1) {
                const mn: usize = ats[i].mat_n;
                for (0..mn) |col| {
                    const cv = fetchAttrib(gl, loc + col, vertex_index, instance_index);
                    for (0..mn) |row| v.v[col * mn + row] = cv.v[row];
                }
            }
            envDeclare(&ex, nameSlice(&ats[i].name), v);
        }
    }
    envDeclare(&ex, "gl_InstanceID", scalar(@floatFromInt(instance_index)));
    envDeclare(&ex, "gl_VertexID", scalar(@floatFromInt(vertex_index)));
    if (prog.varyings) |vs_list| {
        for (0..prog.varying_len) |i| {
            var v = Value{};
            v.n = vs_list[i].n;
            v.mat_n = vs_list[i].mat_n;
            envDeclare(&ex, nameSlice(&vs_list[i].name), v);
        }
    }
    var pos = Value{ .n = 4 };
    pos.v[3] = 1;
    envDeclare(&ex, "gl_Position", pos);
    envDeclare(&ex, "gl_PointSize", scalar(1));
    for (0..vs.func_len) |i| {
        const fs = vs.funcs orelse break;
        if (nameEq(nameSlice(&fs[i].name), "main")) {
            execNode(&ex, fs[i].body);
            break;
        }
    }
    if (envFind(&ex, "gl_Position")) |v| out.pos = v.value;
    out.pos.n = 4;
    if (envFind(&ex, "gl_PointSize")) |v| out.point_size = v.value.v[0];
    if (prog.varyings) |vs_list| {
        for (0..prog.varying_len) |i| {
            if (i >= 16) break;
            if (envFind(&ex, nameSlice(&vs_list[i].name))) |v| out.varyings[i] = v.value;
        }
    }
    execCleanup(&ex);
}
fn shaderUsesDerivatives(fs: *Shader) bool {
    const src = fs.source orelse return false;
    const len = c.strlen(src);
    const needles = [_][]const u8{ "dFdx", "dFdy", "fwidth" };
    for (needles) |nd| {
        if (len < nd.len) continue;
        for (0..len - nd.len + 1) |i| {
            if (nameEq(src[i .. i + nd.len], nd)) return true;
        }
    }
    return false;
}
fn runFragmentOnce(gl: *Gl, prog: *Program, fs: *Shader, varyings: [*]const Value, frag_coord: Value, front: bool, point_coord: Value, lod: f32, out_color: *Value, deriv_dx: ?*const [32]Value, deriv_dy: ?*const [32]Value, args_out: ?*[32]Value, count_out: ?*usize, frag_depth_out: *f32) bool {
    var ex = Exec{ .gl = gl, .shader = fs, .lod = lod };
    if (deriv_dx) |dx| {
        ex.deriv_dx = dx.*;
        ex.has_deriv = true;
    }
    if (deriv_dy) |dy| ex.deriv_dy = dy.*;
    declareUniforms(&ex, prog);
    if (prog.varyings) |vs_list| {
        for (0..prog.varying_len) |i| {
            var v = if (i < 16) varyings[i] else Value{};
            v.n = vs_list[i].n;
            v.mat_n = vs_list[i].mat_n;
            envDeclare(&ex, nameSlice(&vs_list[i].name), v);
        }
    }
    envDeclare(&ex, "gl_FragColor", Value{ .n = 4 });
    if (fs.decls) |decls| {
        for (0..fs.decl_len) |i| {
            if (decls[i].storage == 5) envDeclare(&ex, nameSlice(&decls[i].name), Value{ .n = decls[i].n });
        }
    }
    var fd_init = Value{ .n = 1 };
    fd_init.v[0] = frag_coord.v[2];
    envDeclare(&ex, "gl_FragDepth", fd_init);
    envDeclare(&ex, "gl_FragDepthEXT", fd_init);
    envDeclare(&ex, "gl_FragCoord", frag_coord);
    envDeclare(&ex, "gl_FrontFacing", scalar(if (front) 1 else 0));
    envDeclare(&ex, "gl_PointCoord", point_coord);
    for (0..fs.func_len) |i| {
        const funcs = fs.funcs orelse break;
        if (nameEq(nameSlice(&funcs[i].name), "main")) {
            execNode(&ex, funcs[i].body);
            break;
        }
    }
    for (0..4) |oi| gl.frag_outs[oi] = Value{ .n = 4 };
    if (envFind(&ex, "gl_FragColor")) |v| {
        out_color.* = v.value;
        gl.frag_outs[0] = v.value;
    }
    if (fs.decls) |decls| {
        for (0..fs.decl_len) |i| {
            if (decls[i].storage == 5) {
                const loc: usize = if (decls[i].location > 0) @intCast(decls[i].location) else 0;
                if (loc < 4) {
                    if (envFind(&ex, nameSlice(&decls[i].name))) |v| {
                        gl.frag_outs[loc] = v.value;
                        gl.frag_outs[loc].n = 4;
                        if (loc == 0) out_color.* = v.value;
                    }
                }
            }
        }
    }
    out_color.n = 4;
    if (envFind(&ex, "gl_FragDepth")) |v| {
        if (v.value.v[0] != frag_coord.v[2]) ex.frag_depth = v.value.v[0];
    }
    if (envFind(&ex, "gl_FragDepthEXT")) |v| {
        if (v.value.v[0] != frag_coord.v[2]) ex.frag_depth = v.value.v[0];
    }
    if (ex.frag_depth >= 0) out_color.v[3] = out_color.v[3];
    frag_depth_out.* = ex.frag_depth;
    if (args_out) |ao| ao.* = ex.deriv_args;
    if (count_out) |co| co.* = ex.deriv_count;
    const discarded = ex.discarded;
    execCleanup(&ex);
    return !discarded;
}
fn runFragmentDeriv(gl: *Gl, prog: *Program, fs: *Shader, varyings: [*]const Value, varyings_dx: [*]const Value, varyings_dy: [*]const Value, frag_coord: Value, front: bool, point_coord: Value, lod: f32, out_color: *Value, frag_depth_out: *f32) bool {
    var deriv_depth_sink: f32 = -1;
    defer frag_depth_out.* = deriv_depth_sink;
    if (!shaderUsesDerivatives(fs)) {
        return runFragmentOnce(gl, prog, fs, varyings, frag_coord, front, point_coord, lod, out_color, null, null, null, null, &deriv_depth_sink);
    }
    var center_args: [32]Value = @splat(.{});
    var center_count: usize = 0;
    var tmp_color = Value{ .n = 4 };
    _ = runFragmentOnce(gl, prog, fs, varyings, frag_coord, front, point_coord, lod, &tmp_color, null, null, &center_args, &center_count, &deriv_depth_sink);
    var dx_args: [32]Value = @splat(.{});
    var dy_args: [32]Value = @splat(.{});
    var dummy_count: usize = 0;
    var fc_x = frag_coord;
    fc_x.v[0] += 1;
    _ = runFragmentOnce(gl, prog, fs, varyings_dx, fc_x, front, point_coord, lod, &tmp_color, null, null, &dx_args, &dummy_count, &deriv_depth_sink);
    var fc_y = frag_coord;
    fc_y.v[1] += 1;
    _ = runFragmentOnce(gl, prog, fs, varyings_dy, fc_y, front, point_coord, lod, &tmp_color, null, null, &dy_args, &dummy_count, &deriv_depth_sink);
    var deriv_dx: [32]Value = @splat(.{});
    var deriv_dy: [32]Value = @splat(.{});
    for (0..32) |i| {
        deriv_dx[i].n = center_args[i].n;
        deriv_dy[i].n = center_args[i].n;
        for (0..16) |k| {
            deriv_dx[i].v[k] = dx_args[i].v[k] - center_args[i].v[k];
            deriv_dy[i].v[k] = dy_args[i].v[k] - center_args[i].v[k];
        }
    }
    return runFragmentOnce(gl, prog, fs, varyings, frag_coord, front, point_coord, lod, out_color, &deriv_dx, &deriv_dy, null, null, &deriv_depth_sink);
}
fn runFragment(gl: *Gl, prog: *Program, fs: *Shader, varyings: [*]const Value, frag_coord: Value, front: bool, point_coord: Value, lod: f32, out_color: *Value, frag_depth_out: *f32) bool {
    return runFragmentDeriv(gl, prog, fs, varyings, varyings, varyings, frag_coord, front, point_coord, lod, out_color, frag_depth_out);
}
fn depthPass(gl: *Gl, incoming: f32, stored: f32) bool {
    return switch (gl.depth_func) {
        0x0200 => false,
        0x0201 => incoming < stored,
        0x0202 => incoming == stored,
        0x0203 => incoming <= stored,
        0x0204 => incoming > stored,
        0x0205 => incoming != stored,
        0x0206 => incoming >= stored,
        0x0207 => true,
        else => incoming < stored,
    };
}
fn blendFactor(factor: c_int, src: Value, dst: Value, is_alpha: bool) f32 {
    _ = is_alpha;
    return switch (factor) {
        0 => 0,
        1 => 1,
        0x0300 => src.v[0],
        0x0301 => 1.0 - src.v[0],
        0x0302 => src.v[3],
        0x0303 => 1.0 - src.v[3],
        0x0304 => dst.v[3],
        0x0305 => 1.0 - dst.v[3],
        0x0306 => dst.v[0],
        0x0307 => 1.0 - dst.v[0],
        0x0308 => if (src.v[3] < 1.0 - dst.v[3]) src.v[3] else 1.0 - dst.v[3],
        else => 1,
    };
}
fn blendFactorChan(factor: c_int, src: Value, dst: Value, chan: usize) f32 {
    return blendFactorChanC(factor, src, dst, chan, .{ 0, 0, 0, 0 });
}
fn blendFactorChanC(factor: c_int, src: Value, dst: Value, chan: usize, constant: [4]f32) f32 {
    return switch (factor) {
        0x0300 => src.v[chan],
        0x0301 => 1.0 - src.v[chan],
        0x0306 => dst.v[chan],
        0x0307 => 1.0 - dst.v[chan],
        0x8001 => constant[chan],
        0x8002 => 1.0 - constant[chan],
        0x8003 => constant[3],
        0x8004 => 1.0 - constant[3],
        else => blendFactor(factor, src, dst, chan == 3),
    };
}
fn stencilCompare(func: c_int, ref: c_uint, stored: c_uint) bool {
    return switch (func) {
        0x0200 => false,
        0x0201 => ref < stored,
        0x0202 => ref == stored,
        0x0203 => ref <= stored,
        0x0204 => ref > stored,
        0x0205 => ref != stored,
        0x0206 => ref >= stored,
        0x0207 => true,
        else => true,
    };
}
fn stencilApply(op: c_int, stored: u8, ref: c_int) u8 {
    return switch (op) {
        0x1E00 => stored,
        0 => 0,
        0x1E01 => @intCast(ref & 0xFF),
        0x1E02 => if (stored == 255) 255 else stored + 1,
        0x1E03 => if (stored == 0) 0 else stored - 1,
        0x150A => ~stored,
        0x8507 => stored +% 1,
        0x8508 => stored -% 1,
        else => stored,
    };
}
fn glBlendValue(gl: *const Gl, color: Value, dst: Value, format: c_int) Value {
    var out = color;
    if (!gl.blend or glTexIsInteger(format, 0)) return out;
    for (0..4) |i| {
        const sf = blendFactorChanC(if (i == 3) gl.blend_src_a else gl.blend_src, color, dst, i, gl.blend_color);
        const df = blendFactorChanC(if (i == 3) gl.blend_dst_a else gl.blend_dst, color, dst, i, gl.blend_color);
        const eq = if (i == 3) gl.blend_eq_a else gl.blend_eq_rgb;
        out.v[i] = switch (eq) {
            0x800A => color.v[i] * sf - dst.v[i] * df,
            0x800B => dst.v[i] * df - color.v[i] * sf,
            0x8007 => if (color.v[i] < dst.v[i]) color.v[i] else dst.v[i],
            0x8008 => if (color.v[i] > dst.v[i]) color.v[i] else dst.v[i],
            else => color.v[i] * sf + dst.v[i] * df,
        };
    }
    return out;
}
fn writeFragment(gl: *Gl, target: Target, x: c_int, y: c_int, depth_in: f32, color_in: Value, front: bool) void {
    if (x < 0 or y < 0 or x >= target.w or y >= target.h) return;
    if (gl.scissor) {
        const gl_y = target.h - 1 - y;
        if (x < gl.sc_x or x >= gl.sc_x + gl.sc_w or gl_y < gl.sc_y or gl_y >= gl.sc_y + gl.sc_h) return;
    }
    const has_primary = target.pixels != null or target.fpixels != null or target.ipixels != null;
    const has_extra = target.extra[0] != null or target.extra[1] != null or target.extra[2] != null or target.extra_f[0] != null or target.extra_f[1] != null or target.extra_f[2] != null or target.extra_i[0] != null or target.extra_i[1] != null or target.extra_i[2] != null;
    if (!has_primary and !has_extra and target.depth == null and target.stencil == null) return;
    const idx = @as(usize, @intCast(y)) * @as(usize, @intCast(target.w)) + @as(usize, @intCast(x));
    const side: usize = if (front) 0 else 1;
    var depth = depth_in;
    if (gl.polygon_offset) depth = clampf(depth + gl.polygon_factor * 0.0001 + gl.polygon_units * 0.000001, 0, 1);
    if (gl.sample_coverage) {
        var cov = clampf(gl.sample_coverage_value, 0, 1);
        if (gl.sample_coverage_invert) cov = 1.0 - cov;
        const hash = (@as(u32, @intCast(x)) *% 2654435761) ^ (@as(u32, @intCast(y)) *% 40503);
        if (@as(f32, @floatFromInt(hash & 0xFFFF)) / 65535.0 > cov) return;
    }
    if (gl.sample_alpha_to_coverage and color_in.v[3] < 1) {
        const hash = (@as(u32, @intCast(x)) *% 2246822519) ^ (@as(u32, @intCast(y)) *% 3266489917);
        if (@as(f32, @floatFromInt(hash & 0xFFFF)) / 65535.0 > clampf(color_in.v[3], 0, 1)) return;
    }
    var stencil_stored: u8 = 0;
    if (target.stencil) |st| stencil_stored = st[idx];
    if (gl.stencil_test and target.stencil != null) {
        const ref: c_uint = @intCast(gl.stencil_ref[side] & 0xFF);
        const mask = gl.stencil_value_mask[side];
        if (!stencilCompare(gl.stencil_func[side], ref & mask, @as(c_uint, stencil_stored) & mask)) {
            const nv = stencilApply(gl.stencil_sfail[side], stencil_stored, gl.stencil_ref[side]);
            const wm: u8 = @intCast(gl.stencil_write_mask[side] & 0xFF);
            (target.stencil orelse unreachable)[idx] = (stencil_stored & ~wm) | (nv & wm);
            return;
        }
    }
    var depth_pass = true;
    if (gl.depth_test) {
        if (target.depth) |dep| depth_pass = depthPass(gl, depth, dep[idx]);
    }
    if (!depth_pass) {
        if (gl.stencil_test and target.stencil != null) {
            const nv = stencilApply(gl.stencil_dpfail[side], stencil_stored, gl.stencil_ref[side]);
            const wm: u8 = @intCast(gl.stencil_write_mask[side] & 0xFF);
            (target.stencil orelse unreachable)[idx] = (stencil_stored & ~wm) | (nv & wm);
        }
        return;
    }
    if (target.depth) |dep| {
        if (gl.depth_write) dep[idx] = depth;
    }
    if (gl.stencil_test and target.stencil != null) {
        const nv = stencilApply(gl.stencil_dppass[side], stencil_stored, gl.stencil_ref[side]);
        const wm: u8 = @intCast(gl.stencil_write_mask[side] & 0xFF);
        (target.stencil orelse unreachable)[idx] = (stencil_stored & ~wm) | (nv & wm);
    }
    if (gl.active_query_samples != 0) {
        if (getGlQuery(gl, gl.active_query_samples)) |q| q.result += 1;
    }
    var color = color_in;
    const is_float_target = target.fpixels != null;
    if (!is_float_target) {
        for (0..4) |i| color.v[i] = clampf(color.v[i], 0, 1);
    }
    var dst = Value{ .n = 4 };
    const target_srgb = target.pixels != null and glIsSrgbFormat(target.format);
    if (target.fpixels) |fp| {
        for (0..4) |i| dst.v[i] = fp[idx * 4 + i];
    } else if (target.pixels) |pixels| {
        dst = unpack32(pixels[idx]);
        if (target_srgb) dst = glSrgbDecodeValue(dst);
    }
    var out = glBlendValue(gl, color, dst, target.format);
    for (0..4) |i| {
        if (!gl.color_mask[i]) out.v[i] = dst.v[i];
    }
    if (target.ipixels) |ip| {
        const iv = glIntTexelValue(color_in, target.format);
        for (0..4) |i| {
            if (gl.color_mask[i]) ip[idx * 4 + i] = iv.u[i];
        }
    } else if (target.fpixels) |fp| {
        for (0..4) |i| fp[idx * 4 + i] = out.v[i];
    }
    gl_pixel_version +%= 1;
    if (target.pixels) |pixels| pixels[idx] = glPackTargetPixel(out, pixels[idx], gl.color_mask, target_srgb);
    for (0..3) |ei| {
        if (target.extra_i[ei]) |eip| {
            const iv = glIntTexelValue(gl.frag_outs[ei + 1], target.extra_format[ei]);
            for (0..4) |ci| {
                if (gl.color_mask[ci]) eip[idx * 4 + ci] = iv.u[ci];
            }
        }
        if (target.extra_f[ei]) |efp| {
            var edst = Value{ .n = 4 };
            for (0..4) |ci| edst.v[ci] = efp[idx * 4 + ci];
            const ev = glBlendValue(gl, gl.frag_outs[ei + 1], edst, target.extra_format[ei]);
            for (0..4) |ci| {
                if (gl.color_mask[ci]) efp[idx * 4 + ci] = ev.v[ci];
            }
        }
        if (target.extra[ei]) |ep| {
            var ev = gl.frag_outs[ei + 1];
            for (0..4) |ci| ev.v[ci] = clampf(ev.v[ci], 0, 1);
            const extra_srgb = glIsSrgbFormat(target.extra_format[ei]);
            var edst = unpack32(ep[idx]);
            if (extra_srgb) edst = glSrgbDecodeValue(edst);
            ev = glBlendValue(gl, ev, edst, target.extra_format[ei]);
            ep[idx] = glPackTargetPixel(ev, ep[idx], gl.color_mask, extra_srgb);
        }
    }
}
fn posFinite(pos: Value) bool {
    for (0..4) |k| {
        if (!(pos.v[k] == pos.v[k]) or pos.v[k] > 1.0e30 or pos.v[k] < -1.0e30) return false;
    }
    return true;
}
fn screenPos(gl: *Gl, target: Target, v: VertexOut) [3]f32 {
    const w = if (v.pos.v[3] == 0) 1 else v.pos.v[3];
    const ndc_x = v.pos.v[0] / w;
    const ndc_y = v.pos.v[1] / w;
    const ndc_z = v.pos.v[2] / w;
    const sx = @as(f32, @floatFromInt(gl.vp_x)) + (ndc_x + 1.0) * 0.5 * @as(f32, @floatFromInt(gl.vp_w));
    const gl_y = @as(f32, @floatFromInt(gl.vp_y)) + (ndc_y + 1.0) * 0.5 * @as(f32, @floatFromInt(gl.vp_h));
    const sy = @as(f32, @floatFromInt(target.h)) - gl_y;
    return .{ sx, sy, gl.depth_near + (ndc_z + 1.0) * 0.5 * (gl.depth_far - gl.depth_near) };
}
fn interpVaryings(prog: *Program, verts: [3]VertexOut, w0: f32, w1: f32, w2: f32, out: *[16]Value) void {
    const iw0 = w0 / verts[0].pos.v[3];
    const iw1 = w1 / verts[1].pos.v[3];
    const iw2 = w2 / verts[2].pos.v[3];
    const iw_sum = iw0 + iw1 + iw2;
    for (0..16) |vi| out[vi] = .{};
    if (iw_sum == 0) return;
    for (0..prog.varying_len) |vi| {
        if (vi >= 16) break;
        var v = Value{};
        v.n = verts[0].varyings[vi].n;
        v.mat_n = verts[0].varyings[vi].mat_n;
        v.has_u = verts[2].varyings[vi].has_u;
        v.u_signed = verts[2].varyings[vi].u_signed;
        const is_flat = if (prog.varyings) |vs_list| vs_list[vi].flat else false;
        const cnt: usize = if (v.mat_n > 0) @as(usize, v.mat_n) * v.mat_n else v.n;
        for (0..cnt) |k| {
            v.v[k] = if (is_flat) verts[2].varyings[vi].v[k] else (verts[0].varyings[vi].v[k] * iw0 + verts[1].varyings[vi].v[k] * iw1 + verts[2].varyings[vi].v[k] * iw2) / iw_sum;
            v.u[k] = verts[2].varyings[vi].u[k];
        }
        out[vi] = v;
    }
}
fn lerpVertex(a: VertexOut, b: VertexOut, t: f32) VertexOut {
    var r = a;
    for (0..4) |k| r.pos.v[k] = a.pos.v[k] + (b.pos.v[k] - a.pos.v[k]) * t;
    for (0..16) |vi| {
        r.varyings[vi] = a.varyings[vi];
        for (0..16) |k| r.varyings[vi].v[k] = a.varyings[vi].v[k] + (b.varyings[vi].v[k] - a.varyings[vi].v[k]) * t;
    }
    r.point_size = a.point_size + (b.point_size - a.point_size) * t;
    return r;
}
fn clipDist(pos: Value, plane: usize) f32 {
    return switch (plane) {
        0 => pos.v[3] + pos.v[0],
        1 => pos.v[3] - pos.v[0],
        2 => pos.v[3] + pos.v[1],
        3 => pos.v[3] - pos.v[1],
        4 => pos.v[3] + pos.v[2],
        else => pos.v[3] - pos.v[2],
    };
}
fn rasterTriangle(gl: *Gl, prog: *Program, fs: *Shader, target: Target, verts: [3]VertexOut) void {
    for (verts) |v| {
        if (!posFinite(v.pos)) return;
    }
    var poly: [16]VertexOut = @splat(.{});
    var poly_len: usize = 3;
    for (0..3) |i| poly[i] = verts[i];
    for (0..6) |plane| {
        if (poly_len == 0) return;
        var out_poly: [16]VertexOut = @splat(.{});
        var out_len: usize = 0;
        for (0..poly_len) |i| {
            const cur = poly[i];
            const prev = poly[(i + poly_len - 1) % poly_len];
            const dc = clipDist(cur.pos, plane);
            const dp = clipDist(prev.pos, plane);
            const cur_in = dc >= 0;
            const prev_in = dp >= 0;
            if (cur_in != prev_in) {
                const t = dp / (dp - dc);
                if (out_len < 16) {
                    out_poly[out_len] = lerpVertex(prev, cur, t);
                    out_len += 1;
                }
            }
            if (cur_in and out_len < 16) {
                out_poly[out_len] = cur;
                out_len += 1;
            }
        }
        poly = out_poly;
        poly_len = out_len;
    }
    if (poly_len < 3) return;
    for (1..poly_len - 1) |i| {
        rasterTriangleClipped(gl, prog, fs, target, .{ poly[0], poly[i], poly[i + 1] });
    }
}
fn rasterTriangleClipped(gl: *Gl, prog: *Program, fs: *Shader, target: Target, verts: [3]VertexOut) void {
    for (verts) |v| {
        if (v.pos.v[3] <= 0) return;
    }
    const p0 = screenPos(gl, target, verts[0]);
    const p1 = screenPos(gl, target, verts[1]);
    const p2 = screenPos(gl, target, verts[2]);
    const area = (p1[0] - p0[0]) * (p2[1] - p0[1]) - (p1[1] - p0[1]) * (p2[0] - p0[0]);
    if (absf(area) < 1.0e-9) return;
    const front = if (gl.front_face == 0x0901) area < 0 else area > 0;
    if (gl.cull) {
        if (gl.cull_face == 0x0405 and !front) return;
        if (gl.cull_face == 0x0404 and front) return;
        if (gl.cull_face == 0x0408) return;
    }
    var minx = p0[0];
    var maxx = p0[0];
    var miny = p0[1];
    var maxy = p0[1];
    for ([2][3]f32{ p1, p2 }) |p| {
        if (p[0] < minx) minx = p[0];
        if (p[0] > maxx) maxx = p[0];
        if (p[1] < miny) miny = p[1];
        if (p[1] > maxy) maxy = p[1];
    }
    var x0: c_int = safeCInt(floorf(clampf(minx, -1048576, 1048576)));
    var y0: c_int = safeCInt(floorf(clampf(miny, -1048576, 1048576)));
    var x1: c_int = safeCInt(floorf(clampf(maxx, -1048576, 1048575))) + 1;
    var y1: c_int = safeCInt(floorf(clampf(maxy, -1048576, 1048575))) + 1;
    if (x0 < 0) x0 = 0;
    if (y0 < 0) y0 = 0;
    if (x1 > target.w) x1 = target.w;
    if (y1 > target.h) y1 = target.h;
    var lod: f32 = 0;
    {
        var max_grad: f32 = 0;
        for (0..prog.varying_len) |vi| {
            if (vi >= 16) break;
            const nv: usize = verts[0].varyings[vi].n;
            for (0..nv) |k| {
                const dv1 = absf(verts[1].varyings[vi].v[k] - verts[0].varyings[vi].v[k]);
                const dv2 = absf(verts[2].varyings[vi].v[k] - verts[0].varyings[vi].v[k]);
                const grad = (dv1 + dv2) / @sqrt(absf(area));
                if (grad > max_grad) max_grad = grad;
            }
        }
        lod = max_grad;
    }
    var y = y0;
    while (y < y1) : (y += 1) {
        var x = x0;
        while (x < x1) : (x += 1) {
            const px = @as(f32, @floatFromInt(x)) + 0.5;
            const py = @as(f32, @floatFromInt(y)) + 0.5;
            const w0 = ((p1[0] - px) * (p2[1] - py) - (p1[1] - py) * (p2[0] - px)) / area;
            const w1 = ((p2[0] - px) * (p0[1] - py) - (p2[1] - py) * (p0[0] - px)) / area;
            const w2 = 1.0 - w0 - w1;
            if (w0 < 0 or w1 < 0 or w2 < 0) continue;
            const ws = [3]f32{ w0, w1, w2 };
            const ps = [3][3]f32{ p0, p1, p2 };
            var on_bad_edge = false;
            for (0..3) |ei| {
                if (ws[ei] == 0) {
                    const ea = ps[(ei + 1) % 3];
                    const eb = ps[(ei + 2) % 3];
                    const edx = eb[0] - ea[0];
                    const edy = eb[1] - ea[1];
                    const top_left = edy < 0 or (edy == 0 and edx > 0);
                    if (!top_left) on_bad_edge = true;
                }
            }
            if (on_bad_edge) continue;
            const iw0 = w0 / verts[0].pos.v[3];
            const iw1 = w1 / verts[1].pos.v[3];
            const iw2 = w2 / verts[2].pos.v[3];
            const iw_sum = iw0 + iw1 + iw2;
            if (iw_sum == 0) continue;
            var varyings: [16]Value = @splat(.{});
            interpVaryings(prog, verts, w0, w1, w2, &varyings);
            var varyings_dx: [16]Value = @splat(.{});
            var varyings_dy: [16]Value = @splat(.{});
            {
                const qx = px + 1;
                const dw0 = ((p1[0] - qx) * (p2[1] - py) - (p1[1] - py) * (p2[0] - qx)) / area;
                const dw1 = ((p2[0] - qx) * (p0[1] - py) - (p2[1] - py) * (p0[0] - qx)) / area;
                interpVaryings(prog, verts, dw0, dw1, 1.0 - dw0 - dw1, &varyings_dx);
                const qy = py - 1;
                const ew0 = ((p1[0] - px) * (p2[1] - qy) - (p1[1] - qy) * (p2[0] - px)) / area;
                const ew1 = ((p2[0] - px) * (p0[1] - qy) - (p2[1] - qy) * (p0[0] - px)) / area;
                interpVaryings(prog, verts, ew0, ew1, 1.0 - ew0 - ew1, &varyings_dy);
            }
            const depth = p0[2] * w0 + p1[2] * w1 + p2[2] * w2;
            var frag = Value{ .n = 4 };
            frag.v[0] = px;
            frag.v[1] = @as(f32, @floatFromInt(target.h)) - py;
            frag.v[2] = depth;
            frag.v[3] = iw_sum;
            var color = Value{ .n = 4 };
            const pc = Value{ .n = 2 };
            var frag_depth: f32 = -1;
            if (runFragmentDeriv(gl, prog, fs, &varyings, &varyings_dx, &varyings_dy, frag, front, pc, lod, &color, &frag_depth)) {
                writeFragment(gl, target, x, y, if (frag_depth >= 0) clampf(frag_depth, 0, 1) else depth, color, front);
            }
        }
    }
}
fn rasterLine(gl: *Gl, prog: *Program, fs: *Shader, target: Target, a_in: VertexOut, b_in: VertexOut) void {
    if (!posFinite(a_in.pos) or !posFinite(b_in.pos)) return;
    var t0: f32 = 0;
    var t1: f32 = 1;
    for (0..6) |plane| {
        const da = clipDist(a_in.pos, plane);
        const db = clipDist(b_in.pos, plane);
        if (da < 0 and db < 0) return;
        if (da < 0 or db < 0) {
            const t = da / (da - db);
            if (da < 0) {
                if (t > t0) t0 = t;
            } else {
                if (t < t1) t1 = t;
            }
        }
    }
    if (t0 > t1) return;
    const a = lerpVertex(a_in, b_in, t0);
    const b = lerpVertex(a_in, b_in, t1);
    if (a.pos.v[3] <= 0 or b.pos.v[3] <= 0) return;
    const p0 = screenPos(gl, target, a);
    const p1 = screenPos(gl, target, b);
    const dx = p1[0] - p0[0];
    const dy = p1[1] - p0[1];
    const steps_f = if (absf(dx) > absf(dy)) absf(dx) else absf(dy);
    var steps: usize = safeUnit(steps_f + 1);
    if (steps < 1) steps = 1;
    if (steps > 100000) steps = 100000;
    for (0..steps + 1) |i| {
        const t = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(steps));
        const px = p0[0] + dx * t;
        const py = p0[1] + dy * t;
        const iw0 = (1.0 - t) / a.pos.v[3];
        const iw1 = t / b.pos.v[3];
        var varyings: [16]Value = @splat(.{});
        for (0..prog.varying_len) |vi| {
            if (vi >= 16) break;
            var v = Value{};
            v.n = a.varyings[vi].n;
            v.mat_n = a.varyings[vi].mat_n;
            const is_flat = if (prog.varyings) |vs_list| vs_list[vi].flat else false;
            const cnt: usize = if (v.mat_n > 0) @as(usize, v.mat_n) * v.mat_n else v.n;
            for (0..cnt) |k| v.v[k] = if (is_flat) b.varyings[vi].v[k] else (a.varyings[vi].v[k] * iw0 + b.varyings[vi].v[k] * iw1) / (iw0 + iw1);
            varyings[vi] = v;
        }
        const depth = p0[2] * (1.0 - t) + p1[2] * t;
        var frag = Value{ .n = 4 };
        frag.v[0] = px;
        frag.v[1] = @as(f32, @floatFromInt(target.h)) - py;
        frag.v[2] = depth;
        frag.v[3] = iw0 + iw1;
        var color = Value{ .n = 4 };
        var frag_depth: f32 = -1;
        if (runFragment(gl, prog, fs, &varyings, frag, true, Value{ .n = 2 }, 0, &color, &frag_depth)) {
            writeFragment(gl, target, safeCInt(floorf(clampf(px, -1048576, 1048576))), safeCInt(floorf(clampf(py, -1048576, 1048576))), if (frag_depth >= 0) clampf(frag_depth, 0, 1) else depth, color, true);
        }
    }
}
fn rasterPoint(gl: *Gl, prog: *Program, fs: *Shader, target: Target, v: VertexOut) void {
    if (!posFinite(v.pos) or v.pos.v[3] <= 0) return;
    for (0..6) |plane| {
        if (clipDist(v.pos, plane) < 0) return;
    }
    const p = screenPos(gl, target, v);
    var size = v.point_size;
    if (!(size >= 1)) size = 1;
    if (size > 256) size = 256;
    const half = size * 0.5;
    var y: c_int = safeCInt(floorf(clampf(p[1] - half, -1048576, 1048576)));
    const y_end: c_int = safeCInt(floorf(clampf(p[1] + half, -1048576, 1048575))) + 1;
    while (y < y_end) : (y += 1) {
        var x: c_int = safeCInt(floorf(clampf(p[0] - half, -1048576, 1048576)));
        const x_end: c_int = safeCInt(floorf(clampf(p[0] + half, -1048576, 1048575))) + 1;
        while (x < x_end) : (x += 1) {
            var pc = Value{ .n = 2 };
            pc.v[0] = (@as(f32, @floatFromInt(x)) + 0.5 - (p[0] - half)) / size;
            pc.v[1] = 1.0 - (@as(f32, @floatFromInt(y)) + 0.5 - (p[1] - half)) / size;
            var frag = Value{ .n = 4 };
            frag.v[0] = @as(f32, @floatFromInt(x)) + 0.5;
            frag.v[1] = @as(f32, @floatFromInt(target.h)) - @as(f32, @floatFromInt(y)) - 0.5;
            frag.v[2] = p[2];
            frag.v[3] = 1.0 / v.pos.v[3];
            var color = Value{ .n = 4 };
            var frag_depth: f32 = -1;
            if (runFragment(gl, prog, fs, &v.varyings, frag, true, pc, 0, &color, &frag_depth)) {
                writeFragment(gl, target, x, y, if (frag_depth >= 0) clampf(frag_depth, 0, 1) else p[2], color, true);
            }
        }
    }
}
export fn if_gl_new(width: c_int, height: c_int) callconv(.c) ?*Gl {
    if (width <= 0 or height <= 0 or width > 16384 or height > 16384) return null;
    if (@as(i64, width) * @as(i64, height) > 33554432) return null;
    const gl = abi.create(Gl) orelse return null;
    gl.* = .{};
    gl.w = width;
    gl.h = height;
    gl.vp_w = width;
    gl.vp_h = height;
    gl.sc_w = width;
    gl.sc_h = height;
    const n = @as(usize, @intCast(width)) * @as(usize, @intCast(height));
    const raw = c.calloc(n, @sizeOf(u32)) orelse {
        abi.destroy(gl);
        return null;
    };
    gl.pixels = @ptrCast(@alignCast(raw));
    const draw = c.malloc(n * @sizeOf(f32)) orelse {
        c.free(raw);
        abi.destroy(gl);
        return null;
    };
    gl.depth = @ptrCast(@alignCast(draw));
    for (0..n) |i| (gl.depth orelse unreachable)[i] = 1;
    const sraw = c.calloc(n, 1) orelse {
        c.free(raw);
        c.free(draw);
        abi.destroy(gl);
        return null;
    };
    gl.stencil = @ptrCast(sraw);
    gl.alive = true;
    return gl;
}
fn freeShaderContents(sh: *Shader) void {
    c.free(@ptrCast(sh.source));
    sh.source = null;
    sh.source_len = 0;
    c.free(@ptrCast(sh.decls));
    c.free(@ptrCast(sh.nodes));
    c.free(@ptrCast(sh.funcs));
    sh.decls = null;
    sh.nodes = null;
    sh.funcs = null;
    sh.decl_len = 0;
    sh.decl_cap = 0;
    sh.node_len = 0;
    sh.node_cap = 0;
    sh.func_len = 0;
    sh.func_cap = 0;
    sh.block_count = 0;
}
fn freeProgramContents(p: *Program) void {
    c.free(@ptrCast(p.attribs));
    c.free(@ptrCast(p.varyings));
    if (p.uniforms) |us| {
        for (0..p.uniform_len) |i| c.free(@ptrCast(us[i].arr));
        c.free(@ptrCast(us));
    }
    p.attribs = null;
    p.varyings = null;
    p.uniforms = null;
    p.attrib_len = 0;
    p.attrib_cap = 0;
    p.varying_len = 0;
    p.varying_cap = 0;
    p.uniform_len = 0;
    p.uniform_cap = 0;
    p.block_count = 0;
}
export fn if_gl_destroy(gl: ?*Gl) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    g.alive = false;
    for (0..gl_nodes.len) |i| {
        if (gl_nodes[i].gl == g) gl_nodes[i] = .{};
    }
    if (g.buffers) |bs| {
        for (0..g.buffer_len) |i| c.free(@ptrCast(bs[i].data));
        c.free(@ptrCast(bs));
    }
    if (g.textures) |ts| {
        for (0..g.texture_len) |i| {
            for (0..15) |l| { c.free(@ptrCast(ts[i].levels[l].pixels)); c.free(@ptrCast(ts[i].levels[l].fpixels)); c.free(@ptrCast(ts[i].levels[l].ipixels)); }
            for (0..6) |f| {
                for (0..15) |l| { c.free(@ptrCast(ts[i].cube[f][l].pixels)); c.free(@ptrCast(ts[i].cube[f][l].fpixels)); c.free(@ptrCast(ts[i].cube[f][l].ipixels)); }
            }
        }
        c.free(@ptrCast(ts));
    }
    if (g.shaders) |ss| {
        for (0..g.shader_len) |i| freeShaderContents(&ss[i]);
        c.free(@ptrCast(ss));
    }
    if (g.programs) |ps| {
        for (0..g.program_len) |i| freeProgramContents(&ps[i]);
        c.free(@ptrCast(ps));
    }
    if (g.framebuffers) |fs| {
        for (0..g.fb_len) |i| {
            c.free(@ptrCast(fs[i].depth));
            c.free(@ptrCast(fs[i].stencil));
        }
        c.free(@ptrCast(fs));
    }
    if (g.renderbuffers) |rs| {
        for (0..g.rb_len) |i| {
            c.free(@ptrCast(rs[i].depth));
            c.free(@ptrCast(rs[i].stencil));
            c.free(@ptrCast(rs[i].pixels));
            c.free(@ptrCast(rs[i].fpixels));
            c.free(@ptrCast(rs[i].ipixels));
        }
        c.free(@ptrCast(rs));
    }
    c.free(@ptrCast(g.samplers));
    c.free(@ptrCast(g.queries));
    c.free(@ptrCast(g.vaos));
    idFreeDestroy(&g.buffer_free);
    idFreeDestroy(&g.texture_free);
    idFreeDestroy(&g.shader_free);
    idFreeDestroy(&g.program_free);
    idFreeDestroy(&g.fb_free);
    idFreeDestroy(&g.rb_free);
    idFreeDestroy(&g.vao_free);
    idFreeDestroy(&g.sampler_free);
    idFreeDestroy(&g.query_free);
    c.free(@ptrCast(g.pixels));
    c.free(@ptrCast(g.depth));
    c.free(@ptrCast(g.stencil));
    g.pixels = null;
    g.depth = null;
    g.stencil = null;
    g.w = 0;
    g.h = 0;
    g.buffers = null;
    g.buffer_len = 0;
    g.buffer_cap = 0;
    g.textures = null;
    g.texture_len = 0;
    g.texture_cap = 0;
    g.shaders = null;
    g.shader_len = 0;
    g.shader_cap = 0;
    g.programs = null;
    g.program_len = 0;
    g.program_cap = 0;
    g.framebuffers = null;
    g.fb_len = 0;
    g.fb_cap = 0;
    g.renderbuffers = null;
    g.rb_len = 0;
    g.rb_cap = 0;
    g.samplers = null;
    g.sampler_len = 0;
    g.sampler_cap = 0;
    g.queries = null;
    g.query_len = 0;
    g.query_cap = 0;
    g.vaos = null;
    g.vao_len = 0;
    g.vao_cap = 0;
    g.current_program = 0;
    g.bound_fb = 0;
    g.res_valid = false;
    if (gl_quarantine[gl_quarantine_next]) |old| abi.destroy(old);
    gl_quarantine[gl_quarantine_next] = g;
    gl_quarantine_next = (gl_quarantine_next + 1) % gl_quarantine.len;
}
export fn if_gl_width(gl: ?*const Gl) callconv(.c) c_int {
    const g = gl orelse return 0;
    if (!g.alive) return 0;
    return g.w;
}
export fn if_gl_height(gl: ?*const Gl) callconv(.c) c_int {
    const g = gl orelse return 0;
    if (!g.alive) return 0;
    return g.h;
}
export fn if_gl_pixels(gl: ?*const Gl) callconv(.c) ?[*]const u32 {
    const g = gl orelse return null;
    if (!g.alive) return null;
    return g.pixels;
}
fn glReadPixelTopLeft(gl: ?*const Gl, x: c_int, y: c_int) u32 {
    const g = @constCast(gl orelse return 0);
    const target = currentReadTarget(g);
    if (x < 0 or y < 0 or x >= target.w or y >= target.h) return 0;
    const idx = @as(usize, @intCast(y)) * @as(usize, @intCast(target.w)) + @as(usize, @intCast(x));
    if (target.ipixels) |ip| {
        return ((ip[idx * 4] & 0xFF) << 24) | ((ip[idx * 4 + 1] & 0xFF) << 16) | ((ip[idx * 4 + 2] & 0xFF) << 8) | (ip[idx * 4 + 3] & 0xFF);
    }
    if (target.fpixels) |fp| {
        var v = Value{ .n = 4 };
        for (0..4) |ci| v.v[ci] = fp[idx * 4 + ci];
        return pack32(v);
    }
    const pixels = target.pixels orelse return 0;
    return pixels[idx];
}
export fn if_gl_read_pixel(gl: ?*const Gl, x: c_int, y: c_int) callconv(.c) u32 {
    const g = gl orelse return 0;
    if (!g.alive) return 0;
    const target = currentReadTarget(@constCast(g));
    if (x < 0 or y < 0 or x >= target.w or y >= target.h) return 0;
    return glReadPixelTopLeft(gl, x, target.h - 1 - y);
}
export fn if_gl_resize(gl: ?*Gl, width: c_int, height: c_int) callconv(.c) c_int {
    const g = gl orelse return abi.ERR_INVALID;
    if (!g.alive) return abi.ERR_INVALID;
    glResInvalidate(g);
    if (width <= 0 or height <= 0 or width > 16384 or height > 16384) return abi.ERR_INVALID;
    if (@as(i64, width) * @as(i64, height) > 33554432) return abi.ERR_INVALID;
    const n = @as(usize, @intCast(width)) * @as(usize, @intCast(height));
    const raw = c.calloc(n, @sizeOf(u32)) orelse return abi.ERR_OOM;
    const draw = c.malloc(n * @sizeOf(f32)) orelse {
        c.free(raw);
        return abi.ERR_OOM;
    };
    const sraw2 = c.calloc(n, 1) orelse {
        c.free(raw);
        c.free(draw);
        return abi.ERR_OOM;
    };
    c.free(@ptrCast(g.pixels));
    c.free(@ptrCast(g.depth));
    c.free(@ptrCast(g.stencil));
    g.stencil = @ptrCast(sraw2);
    g.pixels = @ptrCast(@alignCast(raw));
    g.depth = @ptrCast(@alignCast(draw));
    for (0..n) |i| (g.depth orelse unreachable)[i] = 1;
    g.w = width;
    g.h = height;
    g.vp_x = 0;
    g.vp_y = 0;
    g.vp_w = width;
    g.vp_h = height;
    return abi.OK;
}
export fn if_gl_get_error(gl: ?*Gl) callconv(.c) c_int {
    const g = gl orelse return 0x0502;
    if (!g.alive) return 0x0502;
    const e = g.err_code;
    g.err_code = 0;
    return e;
}
export fn if_gl_viewport(gl: ?*Gl, x: c_int, y: c_int, w: c_int, h: c_int) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    g.vp_x = x;
    g.vp_y = y;
    g.vp_w = w;
    g.vp_h = h;
}
export fn if_gl_scissor(gl: ?*Gl, x: c_int, y: c_int, w: c_int, h: c_int) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    g.sc_x = x;
    g.sc_y = y;
    g.sc_w = w;
    g.sc_h = h;
}
export fn if_gl_clear_color(gl: ?*Gl, r: f32, gg: f32, b: f32, a: f32) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    g.clear_color = .{ if (r == r and r < 1.0e30 and r > -1.0e30) r else clampf(r, 0, 1), if (gg == gg and gg < 1.0e30 and gg > -1.0e30) gg else clampf(gg, 0, 1), if (b == b and b < 1.0e30 and b > -1.0e30) b else clampf(b, 0, 1), if (a == a and a < 1.0e30 and a > -1.0e30) a else clampf(a, 0, 1) };
}
export fn if_gl_clear_depth(gl: ?*Gl, depth: f32) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    g.clear_depth = clampf(depth, 0, 1);
}
export fn if_gl_clear(gl: ?*Gl, mask: c_uint) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    const target = currentTarget(g);
    if (target.w <= 0 or target.h <= 0) return;
    if (mask & 0x4500 != 0) gl_pixel_version +%= 1;
    var y: c_int = 0;
    while (y < target.h) : (y += 1) {
        const gl_y = target.h - 1 - y;
        if (g.scissor and (gl_y < g.sc_y or gl_y >= g.sc_y + g.sc_h)) continue;
        var x: c_int = 0;
        while (x < target.w) : (x += 1) {
            if (g.scissor and (x < g.sc_x or x >= g.sc_x + g.sc_w)) continue;
            const idx = @as(usize, @intCast(y)) * @as(usize, @intCast(target.w)) + @as(usize, @intCast(x));
            if (mask & 0x4000 != 0) {
                if (target.ipixels) |ip| {
                    var cv = Value{ .n = 4 };
                    for (0..4) |i| cv.v[i] = g.clear_color[i];
                    const iv = glIntTexelValue(cv, target.format);
                    for (0..4) |i| {
                        if (g.color_mask[i]) ip[idx * 4 + i] = iv.u[i];
                    }
                }
                for (0..3) |ei| {
                    if (target.extra_i[ei]) |eip| {
                        var cv = Value{ .n = 4 };
                        for (0..4) |i| cv.v[i] = g.clear_color[i];
                        const iv = glIntTexelValue(cv, target.extra_format[ei]);
                        for (0..4) |i| {
                            if (g.color_mask[i]) eip[idx * 4 + i] = iv.u[i];
                        }
                    }
                }
                if (target.fpixels) |fp| {
                    for (0..4) |i| {
                        if (g.color_mask[i]) fp[idx * 4 + i] = g.clear_color[i];
                    }
                }
                for (0..3) |ei| {
                    if (target.extra_f[ei]) |efp| {
                        for (0..4) |i| {
                            if (g.color_mask[i]) efp[idx * 4 + i] = g.clear_color[i];
                        }
                    }
                }
                if (target.pixels) |pixels| {
                    var v = Value{ .n = 4 };
                    for (0..4) |i| v.v[i] = g.clear_color[i];
                    pixels[idx] = glPackTargetPixel(v, pixels[idx], g.color_mask, glIsSrgbFormat(target.format));
                }
                for (0..3) |ei| {
                    if (target.extra[ei]) |ep| {
                        var v = Value{ .n = 4 };
                        for (0..4) |i| v.v[i] = g.clear_color[i];
                        ep[idx] = glPackTargetPixel(v, ep[idx], g.color_mask, glIsSrgbFormat(target.extra_format[ei]));
                    }
                }
            }
            if (mask & 0x0100 != 0 and g.depth_write) {
                if (target.depth) |dep| dep[idx] = g.clear_depth;
            }
            if (mask & 0x0400 != 0) {
                if (target.stencil) |st| {
                    const wm: u8 = @intCast(g.stencil_write_mask[0] & 0xFF);
                    const val: u8 = @intCast(g.clear_stencil & 0xFF);
                    st[idx] = (st[idx] & ~wm) | (val & wm);
                }
            }
        }
    }
}
export fn if_gl_enable(gl: ?*Gl, cap: c_int) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    switch (cap) {
        0x0B71 => g.depth_test = true,
        0x0BE2 => g.blend = true,
        0x0B44 => g.cull = true,
        0x0C11 => g.scissor = true,
        0x0B90 => g.stencil_test = true,
        0x8037 => g.polygon_offset = true,
        0x809E => g.sample_alpha_to_coverage = true,
        0x80A0 => g.sample_coverage = true,
        0x0BD0 => g.dither = true,
        0x8C89 => g.rasterizer_discard = true,
        else => setError(g, 0x0500),
    }
}
export fn if_gl_disable(gl: ?*Gl, cap: c_int) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    switch (cap) {
        0x0B71 => g.depth_test = false,
        0x0BE2 => g.blend = false,
        0x0B44 => g.cull = false,
        0x0C11 => g.scissor = false,
        0x0B90 => g.stencil_test = false,
        0x8037 => g.polygon_offset = false,
        0x809E => g.sample_alpha_to_coverage = false,
        0x80A0 => g.sample_coverage = false,
        0x0BD0 => g.dither = false,
        0x8C89 => g.rasterizer_discard = false,
        else => setError(g, 0x0500),
    }
}
export fn if_gl_is_enabled(gl: ?*const Gl, cap: c_int) callconv(.c) bool {
    const g = gl orelse return false;
    if (!g.alive) return false;
    return switch (cap) {
        0x0B71 => g.depth_test,
        0x0BE2 => g.blend,
        0x0B44 => g.cull,
        0x0C11 => g.scissor,
        0x0B90 => g.stencil_test,
        0x8037 => g.polygon_offset,
        0x809E => g.sample_alpha_to_coverage,
        0x80A0 => g.sample_coverage,
        0x0BD0 => g.dither,
        0x8C89 => g.rasterizer_discard,
        else => false,
    };
}
export fn if_gl_depth_func(gl: ?*Gl, func: c_int) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    g.depth_func = func;
}
export fn if_gl_depth_mask(gl: ?*Gl, write: bool) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    g.depth_write = write;
}
export fn if_gl_blend_func(gl: ?*Gl, src: c_int, dst: c_int) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    g.blend_src = src;
    g.blend_dst = dst;
    g.blend_src_a = src;
    g.blend_dst_a = dst;
}
export fn if_gl_blend_func_separate(gl: ?*Gl, src_rgb: c_int, dst_rgb: c_int, src_a: c_int, dst_a: c_int) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    g.blend_src = src_rgb;
    g.blend_dst = dst_rgb;
    g.blend_src_a = src_a;
    g.blend_dst_a = dst_a;
}
export fn if_gl_color_mask(gl: ?*Gl, r: bool, gg: bool, b: bool, a: bool) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    g.color_mask = .{ r, gg, b, a };
}
export fn if_gl_cull_face(gl: ?*Gl, face: c_int) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    g.cull_face = face;
}
export fn if_gl_front_face(gl: ?*Gl, mode: c_int) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    g.front_face = mode;
}
export fn if_gl_line_width(gl: ?*Gl, width: f32) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    g.line_width = width;
}
export fn if_gl_gen_buffer(gl: ?*Gl) callconv(.c) c_uint {
    const g = gl orelse return 0;
    if (!g.alive) return 0;
    glResInvalidate(g);
    if (idFreePop(&g.buffer_free)) |reuse_id| {
        const bs = g.buffers orelse return 0;
        bs[reuse_id - 1] = .{ .alive = true };
        return reuse_id;
    }
    if (!ensureCap(Buffer, &g.buffers, g.buffer_len, &g.buffer_cap, 65536)) return 0;
    const bs = g.buffers orelse return 0;
    bs[g.buffer_len] = .{ .alive = true };
    g.buffer_len += 1;
    return @intCast(g.buffer_len);
}
export fn if_gl_bind_buffer(gl: ?*Gl, target: c_int, buffer: c_uint) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    if (target == 0x8892) {
        g.bound_array = buffer;
    } else if (target == 0x8893) {
        g.bound_element = buffer;
    } else if (target == 0x8A11) {
        g.bound_uniform = buffer;
    } else if (target == 0x8C8E) {
        g.bound_tf = buffer;
    } else setError(g, 0x0500);
}
fn boundBuffer(gl: *Gl, target: c_int) ?*Buffer {
    if (target == 0x8892) return getBuffer(gl, gl.bound_array);
    if (target == 0x8893) return getBuffer(gl, gl.bound_element);
    if (target == 0x8A11) return getBuffer(gl, gl.bound_uniform);
    if (target == 0x8C8E) return getBuffer(gl, gl.bound_tf);
    setError(gl, 0x0500);
    return null;
}
export fn if_gl_buffer_data(gl: ?*Gl, target: c_int, data: ?*const anyopaque, size: usize) callconv(.c) c_int {
    const g = gl orelse return abi.ERR_INVALID;
    if (!g.alive) return abi.ERR_INVALID;
    const buf = boundBuffer(g, target) orelse {
        setError(g, 0x0502);
        return abi.ERR_INVALID;
    };
    if (size > 268435456) return abi.ERR_INVALID;
    if (!glBudgetAllows(g, size, buf.len)) return abi.ERR_OOM;
    const raw = c.malloc(if (size == 0) 1 else size) orelse return abi.ERR_OOM;
    if (data) |d| {
        _ = c.memcpy(raw, d, size);
    } else {
        _ = c.memset(raw, 0, size);
    }
    c.free(@ptrCast(buf.data));
    buf.data = @ptrCast(raw);
    buf.len = size;
    return abi.OK;
}
export fn if_gl_buffer_sub_data(gl: ?*Gl, target: c_int, offset: usize, data: ?*const anyopaque, size: usize) callconv(.c) c_int {
    const g = gl orelse return abi.ERR_INVALID;
    if (!g.alive) return abi.ERR_INVALID;
    const buf = boundBuffer(g, target) orelse return abi.ERR_INVALID;
    const d = data orelse return abi.ERR_INVALID;
    if (offset > buf.len or size > buf.len - offset) return abi.ERR_INVALID;
    _ = c.memcpy((buf.data orelse return abi.ERR_INVALID) + offset, d, size);
    return abi.OK;
}
export fn if_gl_delete_buffer(gl: ?*Gl, buffer: c_uint) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    glResInvalidate(g);
    if (getBuffer(g, buffer)) |buf| {
        c.free(@ptrCast(buf.data));
        buf.data = null;
        buf.len = 0;
        buf.alive = false;
        idFreePush(&g.buffer_free, buffer);
    }
    if (g.bound_array == buffer) g.bound_array = 0;
    if (g.bound_element == buffer) g.bound_element = 0;
}
export fn if_gl_vertex_attrib_pointer(gl: ?*Gl, index: c_uint, size: c_int, atype: c_int, normalized: bool, stride: c_int, offset: usize) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    if (index >= 16) {
        setError(g, 0x0501);
        return;
    }
    g.attribs[index].size = size;
    g.attribs[index].type = atype;
    g.attribs[index].normalized = normalized;
    g.attribs[index].stride = stride;
    g.attribs[index].offset = offset;
    g.attribs[index].buffer = g.bound_array;
    g.attribs[index].is_integer = false;
}
export fn if_gl_enable_vertex_attrib_array(gl: ?*Gl, index: c_uint) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    if (index < 16) g.attribs[index].enabled = true;
}
export fn if_gl_disable_vertex_attrib_array(gl: ?*Gl, index: c_uint) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    if (index < 16) g.attribs[index].enabled = false;
}
export fn if_gl_vertex_attrib_4f(gl: ?*Gl, index: c_uint, x: f32, y: f32, z: f32, w: f32) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    if (index < 16) g.attribs[index].constant = .{ x, y, z, w };
}
export fn if_gl_create_shader(gl: ?*Gl, stype: c_int) callconv(.c) c_uint {
    const g = gl orelse return 0;
    if (!g.alive) return 0;
    glResInvalidate(g);
    if (idFreePop(&g.shader_free)) |reuse_id| {
        const ss = g.shaders orelse return 0;
        ss[reuse_id - 1] = .{ .alive = true, .type = stype };
        return reuse_id;
    }
    if (!ensureCap(Shader, &g.shaders, g.shader_len, &g.shader_cap, 16384)) return 0;
    const ss = g.shaders orelse return 0;
    ss[g.shader_len] = .{ .alive = true, .type = stype };
    g.shader_len += 1;
    return @intCast(g.shader_len);
}

fn findSub(hay: []const u8, needle: []const u8, start: usize) ?usize {
    if (needle.len == 0 or hay.len < needle.len) return null;
    var i = start;
    while (i + needle.len <= hay.len) : (i += 1) {
        if (nameEq(hay[i .. i + needle.len], needle)) return i;
    }
    return null;
}
fn isIdentChar(ch: u8) bool {
    return (ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z') or (ch >= '0' and ch <= '9') or ch == '_';
}
fn skipWs(src: []const u8, pos: *usize) void {
    while (pos.* < src.len and (src[pos.*] == ' ' or src[pos.*] == '\t' or src[pos.*] == '\n' or src[pos.*] == '\r')) pos.* += 1;
}
fn readIdent(src: []const u8, pos: *usize) []const u8 {
    skipWs(src, pos);
    const start = pos.*;
    while (pos.* < src.len and isIdentChar(src[pos.*])) pos.* += 1;
    return src[start..pos.*];
}
fn blockTypeInfo(tname: []const u8) struct { n: u8, mat_n: u8 } {
    if (nameEq(tname, "vec2") or nameEq(tname, "ivec2") or nameEq(tname, "uvec2") or nameEq(tname, "bvec2")) return .{ .n = 2, .mat_n = 0 };
    if (nameEq(tname, "vec3") or nameEq(tname, "ivec3") or nameEq(tname, "uvec3") or nameEq(tname, "bvec3")) return .{ .n = 3, .mat_n = 0 };
    if (nameEq(tname, "vec4") or nameEq(tname, "ivec4") or nameEq(tname, "uvec4") or nameEq(tname, "bvec4")) return .{ .n = 4, .mat_n = 0 };
    if (nameEq(tname, "mat2")) return .{ .n = 4, .mat_n = 2 };
    if (nameEq(tname, "mat3")) return .{ .n = 3, .mat_n = 3 };
    if (nameEq(tname, "mat4")) return .{ .n = 4, .mat_n = 4 };
    return .{ .n = 1, .mat_n = 0 };
}
const StrBuf = struct {
    data: ?[*]u8 = null,
    len: usize = 0,
    cap: usize = 0,
    fn append(self: *StrBuf, text: []const u8) bool {
        if (self.len + text.len + 1 > self.cap) {
            var ncap: usize = if (self.cap == 0) 1024 else self.cap * 2;
            while (ncap < self.len + text.len + 1) ncap *= 2;
            const raw = c.realloc(@ptrCast(self.data), ncap) orelse return false;
            self.data = @ptrCast(raw);
            self.cap = ncap;
        }
        const d = self.data orelse return false;
        _ = c.memcpy(d + self.len, text.ptr, text.len);
        self.len += text.len;
        d[self.len] = 0;
        return true;
    }
};
fn appendRenamed(buf: *StrBuf, text: []const u8, inst: []const u8) bool {
    if (inst.len == 0) return buf.append(text);
    var i: usize = 0;
    while (i < text.len) {
        if (i + inst.len < text.len and nameEq(text[i .. i + inst.len], inst) and text[i + inst.len] == '.' and (i == 0 or !isIdentChar(text[i - 1]))) {
            if (!buf.append(inst)) return false;
            if (!buf.append("_")) return false;
            i += inst.len + 1;
        } else {
            if (!buf.append(text[i .. i + 1])) return false;
            i += 1;
        }
    }
    return true;
}
fn preprocessUniformBlocks(sh: *Shader, src: []const u8) ?[*:0]u8 {
    sh.block_count = 0;
    var buf = StrBuf{};
    var pos: usize = 0;
    var insts: [4][48]u8 = @splat(@splat(0));
    var inst_count: usize = 0;
    while (pos < src.len) {
        const uidx = findSub(src, "uniform", pos) orelse break;
        var probe = uidx + 7;
        if (uidx > 0 and isIdentChar(src[uidx - 1])) {
            pos = uidx + 7;
            continue;
        }
        if (probe < src.len and isIdentChar(src[probe])) {
            pos = uidx + 7;
            continue;
        }
        const block_name = readIdent(src, &probe);
        skipWs(src, &probe);
        if (block_name.len == 0 or probe >= src.len or src[probe] != '{') {
            pos = uidx + 7;
            continue;
        }
        const close = findSub(src, "}", probe) orelse break;
        var after = close + 1;
        const inst = readIdent(src, &after);
        skipWs(src, &after);
        if (after >= src.len or src[after] != ';') {
            pos = uidx + 7;
            continue;
        }
        after += 1;
        if (sh.block_count >= 4) break;
        var block = UniformBlock{};
        copyName(&block.name, block_name);
        copyName(&block.inst, inst);
        var decls = StrBuf{};
        var mpos = probe + 1;
        var offset: usize = 0;
        var ok = true;
        while (mpos < close) {
            var mprobe = mpos;
            var tname = readIdent(src, &mprobe);
            if (nameEq(tname, "layout")) {
                skipWs(src, &mprobe);
                if (mprobe < close and src[mprobe] == '(') {
                    var depth: i32 = 0;
                    while (mprobe < close) : (mprobe += 1) {
                        if (src[mprobe] == '(') depth += 1;
                        if (src[mprobe] == ')') {
                            depth -= 1;
                            if (depth == 0) {
                                mprobe += 1;
                                break;
                            }
                        }
                    }
                }
                tname = readIdent(src, &mprobe);
            }
            if (tname.len == 0) break;
            const mname = readIdent(src, &mprobe);
            if (mname.len == 0) {
                ok = false;
                break;
            }
            skipWs(src, &mprobe);
            var array_len: usize = 0;
            if (mprobe < close and src[mprobe] == '[') {
                mprobe += 1;
                skipWs(src, &mprobe);
                var num: usize = 0;
                var any = false;
                while (mprobe < close and src[mprobe] >= '0' and src[mprobe] <= '9') : (mprobe += 1) {
                    num = num * 10 + (src[mprobe] - '0');
                    any = true;
                }
                array_len = if (any) num else 1;
                while (mprobe < close and src[mprobe] != ']') mprobe += 1;
                if (mprobe < close) mprobe += 1;
            }
            const semi = findSub(src, ";", mprobe) orelse break;
            if (semi > close) break;
            mpos = semi + 1;
            if (block.member_count >= 16) continue;
            const ti = blockTypeInfo(tname);
            const base_align: usize = if (ti.mat_n > 0 or ti.n >= 3 or array_len > 0) 16 else if (ti.n == 2) 8 else 4;
            offset = (offset + base_align - 1) / base_align * base_align;
            var member = BlockMember{};
            copyName(&member.name, mname);
            member.n = ti.n;
            member.mat_n = ti.mat_n;
            member.offset = offset;
            member.array_len = array_len;
            block.members[block.member_count] = member;
            block.member_count += 1;
            const elem_size: usize = if (ti.mat_n > 0) @as(usize, ti.mat_n) * 16 else @as(usize, ti.n) * 4;
            offset += if (array_len > 0) array_len * 16 else elem_size;
            _ = decls.append("uniform ");
            _ = decls.append(tname);
            _ = decls.append(" ");
            if (inst.len > 0) {
                _ = decls.append(inst);
                _ = decls.append("_");
            }
            _ = decls.append(mname);
            if (array_len > 0) {
                var numbuf: [16]u8 = undefined;
                const nn = c.snprintf(&numbuf, 16, "[%zu]", array_len);
                if (nn > 0) _ = decls.append(numbuf[0..@intCast(nn)]);
            }
            _ = decls.append(";\n");
        }
        if (!ok) {
            c.free(@ptrCast(decls.data));
            pos = uidx + 7;
            continue;
        }
        var seg_start = uidx;
        if (uidx >= 7) {
            var back = uidx;
            while (back > 0 and (src[back - 1] == ' ' or src[back - 1] == '\t')) back -= 1;
            if (back > 0 and src[back - 1] == ')') {
                var depth: i32 = 0;
                var scan = back;
                while (scan > 0) {
                    scan -= 1;
                    if (src[scan] == ')') depth += 1;
                    if (src[scan] == '(') {
                        depth -= 1;
                        if (depth == 0) break;
                    }
                }
                if (scan >= 6 and nameEq(src[scan - 6 .. scan], "layout")) seg_start = scan - 6;
            }
        }
        if (!buf.append(src[pos..seg_start])) return null;
        if (decls.data) |dd| {
            if (!buf.append(dd[0..decls.len])) return null;
        }
        c.free(@ptrCast(decls.data));
        sh.blocks[sh.block_count] = block;
        sh.block_count += 1;
        if (inst.len > 0 and inst_count < 4) {
            copyName(&insts[inst_count], inst);
            inst_count += 1;
        }
        pos = after;
    }
    if (sh.block_count == 0) {
        c.free(@ptrCast(buf.data));
        return abi.dupeZ(@ptrCast(src.ptr));
    }
    if (!buf.append(src[pos..])) return null;
    var cur: []const u8 = if (buf.data) |dd| dd[0..buf.len] else "";
    for (0..inst_count) |ii| {
        var next = StrBuf{};
        if (!appendRenamed(&next, cur, nameSlice(&insts[ii]))) return null;
        c.free(@ptrCast(buf.data));
        buf = next;
        cur = if (buf.data) |dd| dd[0..buf.len] else "";
    }
    const out: [*:0]u8 = @ptrCast(buf.data orelse return null);
    out[buf.len] = 0;
    return out;
}
fn applyUniformBlocks(gl: *Gl, prog: *Program) void {
    for (0..prog.block_count) |bi| {
        const block = &prog.blocks[bi];
        if (block.binding >= 8) continue;
        const buf = getBuffer(gl, gl.ubo_bindings[block.binding]) orelse continue;
        const data = buf.data orelse continue;
        for (0..block.member_count) |mi| {
            const member = &block.members[mi];
            var uname: [96]u8 = @splat(0);
            var ulen: usize = 0;
            const inst = nameSlice(&block.inst);
            if (inst.len > 0) {
                _ = c.memcpy(&uname, inst.ptr, inst.len);
                ulen += inst.len;
                uname[ulen] = '_';
                ulen += 1;
            }
            const mn = nameSlice(&member.name);
            _ = c.memcpy(uname[ulen..].ptr, mn.ptr, mn.len);
            ulen += mn.len;
            const us = prog.uniforms orelse continue;
            for (0..prog.uniform_len) |ui| {
                if (!nameEq(nameSlice(&us[ui].name), uname[0..ulen])) continue;
                const count: usize = if (member.mat_n > 0) @as(usize, member.mat_n) * @as(usize, member.mat_n) else member.n;
                if (member.array_len > 0) {
                    if (us[ui].arr) |arr| {
                        for (0..@min(member.array_len, us[ui].arr_len)) |ai| {
                            for (0..count) |ci| {
                                const off = member.offset + ai * 16 + ci * 4;
                                if (off + 4 <= buf.len) arr[ai].v[ci] = @as(*align(1) const f32, @ptrCast(data + off)).*;
                            }
                        }
                    }
                } else {
                    for (0..count) |ci| {
                        const off = member.offset + ci * 4;
                        if (off + 4 <= buf.len) us[ui].value.v[ci] = @as(*align(1) const f32, @ptrCast(data + off)).*;
                    }
                }
            }
        }
    }
}

export fn if_gl_shader_source(gl: ?*Gl, shader: c_uint, source: ?[*:0]const u8) callconv(.c) c_int {
    const g = gl orelse return abi.ERR_INVALID;
    if (!g.alive) return abi.ERR_INVALID;
    const sh = getShader(g, shader) orelse return abi.ERR_INVALID;
    const src = source orelse return abi.ERR_INVALID;
    if (c.strlen(src) > 4194304) return abi.ERR_INVALID;
    if (!glBudgetAllows(g, c.strlen(src) + 4096, sh.source_len)) return abi.ERR_OOM;
    const next_source = preprocessUniformBlocks(sh, abi.sliceZ(src)) orelse {
        glResInvalidate(g);
        return abi.ERR_OOM;
    };
    c.free(@ptrCast(sh.source));
    sh.source = next_source;
    sh.source_len = c.strlen(sh.source.?);
    sh.compiled = false;
    glResInvalidate(g);
    return abi.OK;
}
export fn if_gl_compile_shader(gl: ?*Gl, shader: c_uint) callconv(.c) c_int {
    const g = gl orelse return abi.ERR_INVALID;
    if (!g.alive) return abi.ERR_INVALID;
    glResInvalidate(g);
    const sh = getShader(g, shader) orelse return abi.ERR_INVALID;
    _ = c.memset(&sh.log, 0, 256);
    sh.compiled = parseShaderSource(sh);
    if (!sh.compiled) {
        abi.setErr(&sh.log, 256, "shader parse failed or main missing");
        return abi.ERR_PARSE;
    }
    return abi.OK;
}
export fn if_gl_get_shader_compile_status(gl: ?*const Gl, shader: c_uint) callconv(.c) bool {
    const g = @constCast(gl orelse return false);
    const sh = getShader(g, shader) orelse return false;
    return sh.compiled;
}
export fn if_gl_get_shader_info_log(gl: ?*const Gl, shader: c_uint) callconv(.c) ?[*:0]const u8 {
    const g = @constCast(gl orelse return null);
    const sh = getShader(g, shader) orelse return null;
    return @ptrCast(&sh.log);
}
export fn if_gl_delete_shader(gl: ?*Gl, shader: c_uint) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    glResInvalidate(g);
    if (getShader(g, shader)) |sh| {
        freeShaderContents(sh);
        sh.alive = false;
        sh.compiled = false;
        idFreePush(&g.shader_free, shader);
    }
}
export fn if_gl_create_program(gl: ?*Gl) callconv(.c) c_uint {
    const g = gl orelse return 0;
    if (!g.alive) return 0;
    glResInvalidate(g);
    if (idFreePop(&g.program_free)) |reuse_id| {
        const ps = g.programs orelse return 0;
        ps[reuse_id - 1] = .{ .alive = true };
        return reuse_id;
    }
    if (!ensureCap(Program, &g.programs, g.program_len, &g.program_cap, 16384)) return 0;
    const ps = g.programs orelse return 0;
    ps[g.program_len] = .{ .alive = true };
    g.program_len += 1;
    return @intCast(g.program_len);
}
export fn if_gl_attach_shader(gl: ?*Gl, program: c_uint, shader: c_uint) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    const prog = getProgram(g, program) orelse return;
    const sh = getShader(g, shader) orelse return;
    if (sh.type == 0x8B31) {
        prog.vs = shader;
    } else if (sh.type == 0x8B30) {
        prog.fs = shader;
    } else setError(g, 0x0500);
}
fn addProgramDecl(list: *?[*]Decl, len: *usize, cap: *usize, d: Decl) bool {
    if (list.*) |items| {
        for (0..len.*) |i| {
            if (nameEq(nameSlice(&items[i].name), nameSlice(&d.name))) return true;
        }
    }
    if (!ensureCap(Decl, list, len.*, cap, 65536)) return false;
    (list.* orelse return false)[len.*] = d;
    len.* += 1;
    return true;
}
fn addProgramUniform(prog: *Program, d: Decl) bool {
    if (prog.uniforms) |us| {
        for (0..prog.uniform_len) |i| {
            if (nameEq(nameSlice(&us[i].name), nameSlice(&d.name))) return true;
        }
    }
    if (d.array_len > 8192) return false;
    if (!ensureCap(Uniform, &prog.uniforms, prog.uniform_len, &prog.uniform_cap, 65536)) return false;
    const us = prog.uniforms orelse return false;
    us[prog.uniform_len] = .{};
    us[prog.uniform_len].name = d.name;
    us[prog.uniform_len].value.n = d.n;
    us[prog.uniform_len].value.mat_n = d.mat_n;
    us[prog.uniform_len].value.sampler = d.sampler;
    us[prog.uniform_len].value.sampler_kind = d.sampler_kind;
    if (d.mat_n > 0) {
        for (0..@as(usize, d.mat_n)) |i| us[prog.uniform_len].value.v[i * @as(usize, d.mat_n) + i] = 1;
    }
    if (d.array_len > 0) {
        const raw = c.calloc(d.array_len, @sizeOf(Value)) orelse return false;
        us[prog.uniform_len].arr = @ptrCast(@alignCast(raw));
        us[prog.uniform_len].arr_len = d.array_len;
        for (0..d.array_len) |i| (us[prog.uniform_len].arr orelse unreachable)[i] = us[prog.uniform_len].value;
    }
    prog.uniform_len += 1;
    return true;
}
export fn if_gl_link_program(gl: ?*Gl, program: c_uint) callconv(.c) c_int {
    const g = gl orelse return abi.ERR_INVALID;
    if (!g.alive) return abi.ERR_INVALID;
    glResInvalidate(g);
    const prog = getProgram(g, program) orelse return abi.ERR_INVALID;
    _ = c.memset(&prog.log, 0, 256);
    prog.linked = false;
    const vs = getShader(g, prog.vs) orelse {
        abi.setErr(&prog.log, 256, "missing vertex shader");
        return abi.ERR_INVALID;
    };
    const fs = getShader(g, prog.fs) orelse {
        abi.setErr(&prog.log, 256, "missing fragment shader");
        return abi.ERR_INVALID;
    };
    if (!vs.compiled or !fs.compiled) {
        abi.setErr(&prog.log, 256, "shader not compiled");
        return abi.ERR_INVALID;
    }
    if (prog.uniforms) |old_us| {
        for (0..prog.uniform_len) |ui| {
            c.free(@ptrCast(old_us[ui].arr));
            old_us[ui].arr = null;
            old_us[ui].arr_len = 0;
        }
    }
    prog.attrib_len = 0;
    prog.uniform_len = 0;
    prog.varying_len = 0;
    prog.block_count = 0;
    for (0..vs.block_count) |i| {
        if (prog.block_count < 4) {
            prog.blocks[prog.block_count] = vs.blocks[i];
            prog.block_count += 1;
        }
    }
    for (0..fs.block_count) |i| {
        var exists = false;
        for (0..prog.block_count) |j| {
            if (nameEq(nameSlice(&prog.blocks[j].name), nameSlice(&fs.blocks[i].name))) exists = true;
        }
        if (!exists and prog.block_count < 4) {
            prog.blocks[prog.block_count] = fs.blocks[i];
            prog.block_count += 1;
        }
    }
    if (vs.decls) |decls| {
        for (0..vs.decl_len) |i| {
            const d = decls[i];
            if (d.storage == 1) {
                if (!addProgramDecl(&prog.attribs, &prog.attrib_len, &prog.attrib_cap, d)) return abi.ERR_OOM;
            } else if (d.storage == 2) {
                if (!addProgramDecl(&prog.varyings, &prog.varying_len, &prog.varying_cap, d)) return abi.ERR_OOM;
            } else if (d.storage == 3) {
                if (!addProgramUniform(prog, d)) return abi.ERR_OOM;
            }
        }
    }
    if (fs.decls) |decls| {
        for (0..fs.decl_len) |i| {
            const d = decls[i];
            if (d.storage == 2) {
                var found = false;
                if (prog.varyings) |vs_list| {
                    for (0..prog.varying_len) |j| {
                        if (nameEq(nameSlice(&vs_list[j].name), nameSlice(&d.name))) found = true;
                    }
                }
                if (!found) {
                    abi.setErr(&prog.log, 256, "varying not declared in vertex shader");
                    return abi.ERR_INVALID;
                }
            } else if (d.storage == 3) {
                if (!addProgramUniform(prog, d)) return abi.ERR_OOM;
            }
        }
    }
    if (prog.attribs) |ats| {
        var used = [16]bool{ false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false };
        for (0..prog.attrib_len) |i| {
            ats[i].location = -1;
            for (0..prog.bind_len) |bi| {
                if (nameEq(nameSlice(&ats[i].name), nameSlice(&prog.bind_names[bi]))) {
                    ats[i].location = prog.bind_locs[bi];
                }
            }
            if (ats[i].location >= 0) {
                const span: usize = if (ats[i].mat_n > 1) ats[i].mat_n else 1;
                for (0..span) |k| {
                    const l = @as(usize, @intCast(ats[i].location)) + k;
                    if (l < 16) used[l] = true;
                }
            }
        }
        for (0..prog.attrib_len) |i| {
            if (ats[i].location >= 0) continue;
            const span: usize = if (ats[i].mat_n > 1) ats[i].mat_n else 1;
            var loc: usize = 0;
            while (loc + span <= 16) : (loc += 1) {
                var free = true;
                for (0..span) |k| {
                    if (used[loc + k]) free = false;
                }
                if (free) break;
            }
            if (loc + span > 16) {
                abi.setErr(&prog.log, 256, "too many attributes");
                return abi.ERR_INVALID;
            }
            ats[i].location = @intCast(loc);
            for (0..span) |k| used[loc + k] = true;
        }
    }
    prog.linked = true;
    return abi.OK;
}
export fn if_gl_get_program_link_status(gl: ?*const Gl, program: c_uint) callconv(.c) bool {
    const g = @constCast(gl orelse return false);
    const prog = getProgram(g, program) orelse return false;
    return prog.linked;
}
export fn if_gl_get_program_info_log(gl: ?*const Gl, program: c_uint) callconv(.c) ?[*:0]const u8 {
    const g = @constCast(gl orelse return null);
    const prog = getProgram(g, program) orelse return null;
    return @ptrCast(&prog.log);
}
export fn if_gl_use_program(gl: ?*Gl, program: c_uint) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    g.current_program = program;
}
export fn if_gl_delete_program(gl: ?*Gl, program: c_uint) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    glResInvalidate(g);
    if (getProgram(g, program)) |prog| {
        freeProgramContents(prog);
        prog.alive = false;
        prog.linked = false;
        idFreePush(&g.program_free, program);
    }
    if (g.current_program == program) g.current_program = 0;
}
export fn if_gl_get_attrib_location(gl: ?*const Gl, program: c_uint, name: ?[*:0]const u8) callconv(.c) c_int {
    const g = @constCast(gl orelse return -1);
    const prog = getProgram(g, program) orelse return -1;
    const nm = name orelse return -1;
    if (prog.attribs) |ats| {
        for (0..prog.attrib_len) |i| {
            if (nameEq(nameSlice(&ats[i].name), abi.sliceZ(nm))) {
                return if (ats[i].location >= 0) ats[i].location else @intCast(i);
            }
        }
    }
    return -1;
}
export fn if_gl_get_uniform_location(gl: ?*const Gl, program: c_uint, name: ?[*:0]const u8) callconv(.c) c_int {
    const g = @constCast(gl orelse return -1);
    const prog = getProgram(g, program) orelse return -1;
    const nm = abi.sliceZ(name orelse return -1);
    var base = nm;
    var index: usize = 0;
    var has_index = false;
    for (0..nm.len) |i| {
        if (nm[i] == '[') {
            base = nm[0..i];
            var j = i + 1;
            var val: usize = 0;
            while (j < nm.len and nm[j] >= '0' and nm[j] <= '9') : (j += 1) {
                val = val * 10 + (nm[j] - '0');
            }
            index = val;
            has_index = true;
            break;
        }
    }
    if (prog.uniforms) |us| {
        for (0..prog.uniform_len) |i| {
            if (nameEq(nameSlice(&us[i].name), base)) {
                if (has_index) return @intCast(i * 1024 + 512 + index);
                return @intCast(i);
            }
        }
    }
    return -1;
}
fn uniformAt(gl: *Gl, location: c_int) ?*Uniform {
    if (location < 0) return null;
    const prog = getProgram(gl, gl.current_program) orelse return null;
    const idx: usize = if (location >= 512) @intCast(@divTrunc(location, 1024)) else @intCast(location);
    if (idx >= prog.uniform_len) return null;
    return &(prog.uniforms orelse return null)[idx];
}
fn uniformTarget(gl: *Gl, location: c_int) ?*Value {
    const u = uniformAt(gl, location) orelse return null;
    if (location >= 512) {
        const index: usize = @intCast(@mod(location, 1024) - 512);
        if (u.arr) |arr| {
            if (index < u.arr_len) return &arr[index];
        }
        return null;
    }
    return &u.value;
}
fn setUniform(gl: ?*Gl, location: c_int, vals: [4]f32, n: u8) void {
    const g = gl orelse return;
    if (!g.alive) return;
    const v = uniformTarget(g, location) orelse return;
    v.n = n;
    v.mat_n = 0;
    for (0..4) |i| v.v[i] = vals[i];
}
export fn if_gl_uniform_1f(gl: ?*Gl, location: c_int, v: f32) callconv(.c) void {
    setUniform(gl, location, .{ v, 0, 0, 0 }, 1);
}
export fn if_gl_uniform_2f(gl: ?*Gl, location: c_int, x: f32, y: f32) callconv(.c) void {
    setUniform(gl, location, .{ x, y, 0, 0 }, 2);
}
export fn if_gl_uniform_3f(gl: ?*Gl, location: c_int, x: f32, y: f32, z: f32) callconv(.c) void {
    setUniform(gl, location, .{ x, y, z, 0 }, 3);
}
export fn if_gl_uniform_4f(gl: ?*Gl, location: c_int, x: f32, y: f32, z: f32, w: f32) callconv(.c) void {
    setUniform(gl, location, .{ x, y, z, w }, 4);
}
export fn if_gl_uniform_1i(gl: ?*Gl, location: c_int, v: c_int) callconv(.c) void {
    setUniform(gl, location, .{ @floatFromInt(v), 0, 0, 0 }, 1);
}
export fn if_gl_uniform_2i(gl: ?*Gl, location: c_int, x: c_int, y: c_int) callconv(.c) void {
    setUniform(gl, location, .{ @floatFromInt(x), @floatFromInt(y), 0, 0 }, 2);
}
export fn if_gl_uniform_3i(gl: ?*Gl, location: c_int, x: c_int, y: c_int, z: c_int) callconv(.c) void {
    setUniform(gl, location, .{ @floatFromInt(x), @floatFromInt(y), @floatFromInt(z), 0 }, 3);
}
export fn if_gl_uniform_4i(gl: ?*Gl, location: c_int, x: c_int, y: c_int, z: c_int, w: c_int) callconv(.c) void {
    setUniform(gl, location, .{ @floatFromInt(x), @floatFromInt(y), @floatFromInt(z), @floatFromInt(w) }, 4);
}
export fn if_gl_uniform_1fv(gl: ?*Gl, location: c_int, v: ?[*]const f32, count: usize) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    const vals = v orelse return;
    const u = uniformAt(g, location) orelse return;
    if (u.arr) |arr| {
        const n = if (count > u.arr_len) u.arr_len else count;
        for (0..n) |i| {
            arr[i].n = 1;
            arr[i].v[0] = vals[i];
        }
        return;
    }
    if (count > 0) setUniform(gl, location, .{ vals[0], 0, 0, 0 }, 1);
}
export fn if_gl_uniform_4fv(gl: ?*Gl, location: c_int, v: ?[*]const f32, count: usize) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    const vals = v orelse return;
    const u = uniformAt(g, location) orelse return;
    if (u.arr) |arr| {
        const n = if (count > u.arr_len) u.arr_len else count;
        for (0..n) |i| {
            arr[i].n = 4;
            for (0..4) |k| arr[i].v[k] = vals[i * 4 + k];
        }
        return;
    }
    if (count > 0) setUniform(gl, location, .{ vals[0], vals[1], vals[2], vals[3] }, 4);
}
fn setMatrix(gl: ?*Gl, location: c_int, transpose: bool, v: ?[*]const f32, n: usize) void {
    const g = gl orelse return;
    if (!g.alive) return;
    const vals = v orelse return;
    const target = uniformTarget(g, location) orelse return;
    target.n = @intCast(n);
    target.mat_n = @intCast(n);
    for (0..n) |col| {
        for (0..n) |row| {
            target.v[col * n + row] = if (transpose) vals[row * n + col] else vals[col * n + row];
        }
    }
}
export fn if_gl_uniform_matrix_2fv(gl: ?*Gl, location: c_int, transpose: bool, v: ?[*]const f32) callconv(.c) void {
    setMatrix(gl, location, transpose, v, 2);
}
export fn if_gl_uniform_matrix_3fv(gl: ?*Gl, location: c_int, transpose: bool, v: ?[*]const f32) callconv(.c) void {
    setMatrix(gl, location, transpose, v, 3);
}
export fn if_gl_uniform_matrix_4fv(gl: ?*Gl, location: c_int, transpose: bool, v: ?[*]const f32) callconv(.c) void {
    setMatrix(gl, location, transpose, v, 4);
}
export fn if_gl_active_texture(gl: ?*Gl, unit: c_uint) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    if (unit < 8) g.active_unit = unit;
}
export fn if_gl_gen_texture(gl: ?*Gl) callconv(.c) c_uint {
    const g = gl orelse return 0;
    if (!g.alive) return 0;
    glResInvalidate(g);
    if (idFreePop(&g.texture_free)) |reuse_id| {
        const ts = g.textures orelse return 0;
        ts[reuse_id - 1] = .{ .alive = true };
        return reuse_id;
    }
    if (!ensureCap(Texture, &g.textures, g.texture_len, &g.texture_cap, 16384)) return 0;
    const ts = g.textures orelse return 0;
    ts[g.texture_len] = .{ .alive = true };
    g.texture_len += 1;
    return @intCast(g.texture_len);
}
export fn if_gl_bind_texture(gl: ?*Gl, target: c_int, texture: c_uint) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    if (target == 0x8C1A) {
        g.bound_array_tex[g.active_unit] = texture;
        if (getTexture(g, texture)) |tex| tex.is_array = true;
        return;
    }
    if (target == 0x806F) {
        g.bound_3d_tex[g.active_unit] = texture;
        if (getTexture(g, texture)) |tex| tex.is_3d = true;
        return;
    }
    if (target == 0x8513) {
        g.bound_cube[g.active_unit] = texture;
        if (getTexture(g, texture)) |tex| tex.is_cube = true;
        return;
    }
    if (target != 0x0DE1) {
        setError(g, 0x0500);
        return;
    }
    g.bound_texture[g.active_unit] = texture;
}
fn glAlignedStride(row_bytes: usize, alignment: c_int) usize {
    const a: usize = if (alignment == 1 or alignment == 2 or alignment == 4 or alignment == 8) @intCast(alignment) else 4;
    return (row_bytes + a - 1) / a * a;
}
fn glAlignedRequiredBytes(width: c_int, height: c_int, depth: c_int, row_bytes: usize, alignment: c_int) ?usize {
    if (width <= 0 or height <= 0 or depth <= 0) return null;
    const rows = @as(usize, @intCast(height)) * @as(usize, @intCast(depth));
    const stride = glAlignedStride(row_bytes, alignment);
    if (rows > 1 and stride > (268435456 - row_bytes) / (rows - 1)) return null;
    return stride * (rows - 1) + row_bytes;
}
fn glUploadChannels(format: c_int) usize {
    if (format == 0x190A) return 2;
    return glTexChannels(format, format);
}
fn glTexElemBytes(tex_type: c_int) usize {
    return switch (tex_type) {
        0x1406, 0x1405, 0x1404, 0x84FA => 4,
        0x8DAD => 8,
        0x140B, 0x1403, 0x1402 => 2,
        else => 1,
    };
}
fn glPackedTexelBytes(tex_type: c_int) usize {
    return switch (tex_type) {
        0x8363, 0x8033, 0x8034 => 2,
        0x8368, 0x8C3B, 0x8C3E => 4,
        else => 0,
    };
}
fn glTexelUploadBytes(channels: usize, tex_type: c_int) usize {
    const packed_bytes = glPackedTexelBytes(tex_type);
    if (packed_bytes != 0) return packed_bytes;
    return channels * glTexElemBytes(tex_type);
}
fn glPackedComponents(data: [*]const u8, tex_type: c_int) [4]u32 {
    if (glPackedTexelBytes(tex_type) == 2) {
        const bits: u32 = @as(u32, data[0]) | (@as(u32, data[1]) << 8);
        return switch (tex_type) {
            0x8363 => .{ (bits >> 11) & 0x1F, (bits >> 5) & 0x3F, bits & 0x1F, 1 },
            0x8033 => .{ (bits >> 12) & 0xF, (bits >> 8) & 0xF, (bits >> 4) & 0xF, bits & 0xF },
            else => .{ (bits >> 11) & 0x1F, (bits >> 6) & 0x1F, (bits >> 1) & 0x1F, bits & 1 },
        };
    }
    const bits: u32 = @as(u32, data[0]) | (@as(u32, data[1]) << 8) | (@as(u32, data[2]) << 16) | (@as(u32, data[3]) << 24);
    return switch (tex_type) {
        0x8C3B => .{ bits & 0x7FF, (bits >> 11) & 0x7FF, (bits >> 22) & 0x3FF, 1 },
        0x8C3E => .{ bits & 0x1FF, (bits >> 9) & 0x1FF, (bits >> 18) & 0x1FF, (bits >> 27) & 0x1F },
        else => .{ bits & 0x3FF, (bits >> 10) & 0x3FF, (bits >> 20) & 0x3FF, (bits >> 30) & 0x3 },
    };
}
fn glUploadByteOffset(g: *Gl, i: usize, width: c_int, height: c_int, depth: c_int, channels: usize, tex_type: c_int) usize {
    const w: usize = @intCast(width);
    const h: usize = @intCast(height);
    const dz = i / (w * h);
    const rem = i % (w * h);
    const dy = rem / w;
    const dx = rem % w;
    const src_dy = if (g.unpack_flip_y and depth == 1) h - 1 - dy else dy;
    const texel_bytes = glTexelUploadBytes(channels, tex_type);
    const stride = glAlignedStride(w * texel_bytes, g.unpack_alignment);
    return (dz * h + src_dy) * stride + dx * texel_bytes;
}
export fn if_gl_tex_image_2d(gl: ?*Gl, target: c_int, level: c_int, format: c_int, width: c_int, height: c_int, data: ?[*]const u8) callconv(.c) c_int {
    const g = gl orelse return abi.ERR_INVALID;
    if (!g.alive) return abi.ERR_INVALID;
    const is_face = target >= 0x8515 and target <= 0x851A;
    if ((!is_face and target != 0x0DE1) or level < 0 or level >= 15 or width <= 0 or height <= 0 or width > 16384 or height > 16384) return abi.ERR_INVALID;
    if (@as(i64, width) * @as(i64, height) > 33554432) return abi.ERR_INVALID;
    const fmt_known = switch (format) {
        0x1908, 0x8D99, 0x8058, 0x80E1, 0x1907, 0x8D98, 0x8051, 0x1906, 0x1909, 0x8D94, 0x8229, 0x190A, 0x8228, 0x822B, 0x1902, 0x8C40, 0x8C41, 0x8C42, 0x8C43 => true,
        else => false,
    };
    if (data != null and !fmt_known) return abi.ERR_INVALID;
    const tex = getTexture(g, if (is_face) g.bound_cube[g.active_unit] else g.bound_texture[g.active_unit]) orelse return abi.ERR_INVALID;
    const is_integer = glTexIsInteger(format, format);
    const is_depth = format == 0x1902;
    const float_storage = is_depth;
    const n = @as(usize, @intCast(width)) * @as(usize, @intCast(height));
    {
        const old_lv = if (is_face) tex.cube[@intCast(target - 0x8515)][@intCast(level)] else tex.levels[@intCast(level)];
        if (!glBudgetAllows(g, n * (if (float_storage or is_integer) @as(usize, 16) else @as(usize, 4)), glTexLevelBytes(old_lv))) return abi.ERR_OOM;
    }
    const lv: usize = @intCast(level);
    if (is_integer) {
        const raw = c.calloc(n * 4, @sizeOf(u32)) orelse return abi.ERR_OOM;
        const ipixels: [*]u32 = @ptrCast(@alignCast(raw));
        const channels = glUploadChannels(format);
        const src_stride = glAlignedStride(@as(usize, @intCast(width)) * channels, g.unpack_alignment);
        const signed = glTexIsSignedInteger(format);
        for (0..n) |i| {
            ipixels[i * 4 + 3] = 1;
            if (data) |src| {
                for (0..channels) |ch| {
                    const byte = src[(i / @as(usize, @intCast(width))) * src_stride + (i % @as(usize, @intCast(width))) * channels + ch];
                    ipixels[i * 4 + ch] = if (signed and byte >= 128) @bitCast(@as(i32, @intCast(byte)) - 256) else byte;
                }
            }
        }
        if (g.unpack_flip_y and height > 1) {
            var yy: c_int = 0;
            while (yy < @divTrunc(height, 2)) : (yy += 1) {
                var xx: c_int = 0;
                while (xx < width) : (xx += 1) {
                    const a_idx = (@as(usize, @intCast(yy)) * @as(usize, @intCast(width)) + @as(usize, @intCast(xx))) * 4;
                    const b_idx = (@as(usize, @intCast(height - 1 - yy)) * @as(usize, @intCast(width)) + @as(usize, @intCast(xx))) * 4;
                    for (0..4) |ch| {
                        const tmp = ipixels[a_idx + ch];
                        ipixels[a_idx + ch] = ipixels[b_idx + ch];
                        ipixels[b_idx + ch] = tmp;
                    }
                }
            }
        }
        tex.format = format;
        if (is_face) {
            const face: usize = @intCast(target - 0x8515);
            tex.is_cube = true;
            c.free(@ptrCast(tex.cube[face][lv].pixels));
            c.free(@ptrCast(tex.cube[face][lv].fpixels));
            c.free(@ptrCast(tex.cube[face][lv].ipixels));
            tex.cube[face][lv] = .{ .ipixels = ipixels, .w = width, .h = height, .format = format };
            if (lv + 1 > tex.cube_level_count) tex.cube_level_count = lv + 1;
            return abi.OK;
        }
        c.free(@ptrCast(tex.levels[lv].pixels));
        c.free(@ptrCast(tex.levels[lv].fpixels));
        c.free(@ptrCast(tex.levels[lv].ipixels));
        tex.levels[lv] = .{ .ipixels = ipixels, .w = width, .h = height, .format = format };
        if (lv + 1 > tex.level_count) tex.level_count = lv + 1;
        return abi.OK;
    }
    if (float_storage) {
        const raw = c.calloc(n * 4, @sizeOf(f32)) orelse return abi.ERR_OOM;
        const fpixels: [*]f32 = @ptrCast(@alignCast(raw));
        const channels = glUploadChannels(format);
        const src_stride = glAlignedStride(@as(usize, @intCast(width)) * channels, g.unpack_alignment);
        for (0..n) |i| {
            fpixels[i * 4 + 3] = 1;
            if (data) |src| {
                for (0..channels) |ch| {
                    const byte = src[(i / @as(usize, @intCast(width))) * src_stride + (i % @as(usize, @intCast(width))) * channels + ch];
                    fpixels[i * 4 + ch] = if (is_integer) @floatFromInt(byte) else @as(f32, @floatFromInt(byte)) / 255.0;
                }
            }
        }
        if (g.unpack_flip_y and height > 1) {
            var yy: c_int = 0;
            while (yy < @divTrunc(height, 2)) : (yy += 1) {
                var xx: c_int = 0;
                while (xx < width) : (xx += 1) {
                    const a_idx = (@as(usize, @intCast(yy)) * @as(usize, @intCast(width)) + @as(usize, @intCast(xx))) * 4;
                    const b_idx = (@as(usize, @intCast(height - 1 - yy)) * @as(usize, @intCast(width)) + @as(usize, @intCast(xx))) * 4;
                    for (0..4) |ch| {
                        const tmp = fpixels[a_idx + ch];
                        fpixels[a_idx + ch] = fpixels[b_idx + ch];
                        fpixels[b_idx + ch] = tmp;
                    }
                }
            }
        }
        tex.format = format;
        if (is_face) {
            const face: usize = @intCast(target - 0x8515);
            tex.is_cube = true;
            c.free(@ptrCast(tex.cube[face][lv].pixels));
            c.free(@ptrCast(tex.cube[face][lv].fpixels));
            c.free(@ptrCast(tex.cube[face][lv].ipixels));
            tex.cube[face][lv] = .{ .fpixels = fpixels, .w = width, .h = height, .format = format };
            if (lv + 1 > tex.cube_level_count) tex.cube_level_count = lv + 1;
            return abi.OK;
        }
        c.free(@ptrCast(tex.levels[lv].pixels));
        c.free(@ptrCast(tex.levels[lv].fpixels));
        c.free(@ptrCast(tex.levels[lv].ipixels));
        tex.levels[lv] = .{ .fpixels = fpixels, .w = width, .h = height, .format = format };
        if (lv + 1 > tex.level_count) tex.level_count = lv + 1;
        return abi.OK;
    }
    const raw = c.calloc(n, @sizeOf(u32)) orelse return abi.ERR_OOM;
    const pixels: [*]u32 = @ptrCast(@alignCast(raw));
    if (data) |src| {
        const up_channels = glUploadChannels(format);
        const src_stride = glAlignedStride(@as(usize, @intCast(width)) * up_channels, g.unpack_alignment);
        for (0..n) |i| {
            const sb = (i / @as(usize, @intCast(width))) * src_stride + (i % @as(usize, @intCast(width))) * up_channels;
            pixels[i] = switch (format) {
                0x1908, 0x8058, 0x8C42, 0x8C43 => (@as(u32, src[sb]) << 24) | (@as(u32, src[sb + 1]) << 16) | (@as(u32, src[sb + 2]) << 8) | @as(u32, src[sb + 3]),
                0x80E1 => (@as(u32, src[sb + 2]) << 24) | (@as(u32, src[sb + 1]) << 16) | (@as(u32, src[sb]) << 8) | @as(u32, src[sb + 3]),
                0x1907, 0x8051, 0x8C40, 0x8C41 => (@as(u32, src[sb]) << 24) | (@as(u32, src[sb + 1]) << 16) | (@as(u32, src[sb + 2]) << 8) | 0xFF,
                0x1906 => 0xFFFFFF00 | @as(u32, src[sb]),
                0x1909, 0x8229 => (@as(u32, src[sb]) << 24) | (@as(u32, src[sb]) << 16) | (@as(u32, src[sb]) << 8) | 0xFF,
                0x190A => (@as(u32, src[sb]) << 24) | (@as(u32, src[sb]) << 16) | (@as(u32, src[sb]) << 8) | @as(u32, src[sb + 1]),
                0x822B => (@as(u32, src[sb]) << 24) | (@as(u32, src[sb + 1]) << 16) | 0x000000FF,
                else => 0x00000000,
            };
        }
    }
    if (g.unpack_flip_y and height > 1) {
        var yy: c_int = 0;
        while (yy < @divTrunc(height, 2)) : (yy += 1) {
            var xx: c_int = 0;
            while (xx < width) : (xx += 1) {
                const a_idx = @as(usize, @intCast(yy)) * @as(usize, @intCast(width)) + @as(usize, @intCast(xx));
                const b_idx = @as(usize, @intCast(height - 1 - yy)) * @as(usize, @intCast(width)) + @as(usize, @intCast(xx));
                const tmp = pixels[a_idx];
                pixels[a_idx] = pixels[b_idx];
                pixels[b_idx] = tmp;
            }
        }
    }
    if (g.unpack_premultiply) {
        for (0..n) |i| {
            const col = pixels[i];
            const a: u32 = col & 0xFF;
            const r: u32 = ((col >> 24) & 0xFF) * a / 255;
            const gg2: u32 = ((col >> 16) & 0xFF) * a / 255;
            const b: u32 = ((col >> 8) & 0xFF) * a / 255;
            pixels[i] = (r << 24) | (gg2 << 16) | (b << 8) | a;
        }
    }
    tex.format = format;
    if (is_face) {
        const face: usize = @intCast(target - 0x8515);
        tex.is_cube = true;
        c.free(@ptrCast(tex.cube[face][lv].pixels));
        c.free(@ptrCast(tex.cube[face][lv].fpixels));
        c.free(@ptrCast(tex.cube[face][lv].ipixels));
        tex.cube[face][lv] = .{ .pixels = pixels, .w = width, .h = height, .format = format };
        if (lv + 1 > tex.cube_level_count) tex.cube_level_count = lv + 1;
        return abi.OK;
    }
    c.free(@ptrCast(tex.levels[lv].pixels));
    c.free(@ptrCast(tex.levels[lv].fpixels));
    c.free(@ptrCast(tex.levels[lv].ipixels));
    tex.levels[lv] = .{ .pixels = pixels, .w = width, .h = height, .format = format };
    if (lv + 1 > tex.level_count) tex.level_count = lv + 1;
    return abi.OK;
}
fn glHalfToFloat(h: u16) f32 {
    const sign: u32 = @as(u32, h & 0x8000) << 16;
    var exp: i32 = (h >> 10) & 0x1F;
    var frac: u32 = h & 0x3FF;
    if (exp == 0) {
        if (frac == 0) return @bitCast(sign);
        while (frac & 0x400 == 0) {
            frac <<= 1;
            exp -= 1;
        }
        exp += 1;
        frac &= 0x3FF;
    } else if (exp == 31) {
        return @bitCast(sign | 0x7F800000 | (frac << 13));
    }
    const bits: u32 = sign | (@as(u32, @intCast(exp + 112)) << 23) | (frac << 13);
    return @bitCast(bits);
}
fn glTexChannels(format: c_int, internal: c_int) usize {
    const f = if (format != 0) format else internal;
    return switch (f) {
        0x1908, 0x8D99, 0x8814, 0x881A, 0x8058, 0x8D7C, 0x8D76, 0x8C42, 0x8C43, 0x8D8E, 0x8D88, 0x8D82, 0x8D70, 0x80E1, 0x6F01 => 4,
        0x1907, 0x8D98, 0x8815, 0x881B, 0x8051, 0x8D7D, 0x8C40, 0x8C41, 0x8D8F, 0x8D89, 0x8D83, 0x8D71, 0x8D77, 0x8D86, 0x8D8C => 3,
        0x8227, 0x8228, 0x8230, 0x822F, 0x822B, 0x8238, 0x8237, 0x8239, 0x823A, 0x823B, 0x823C, 0x8D7E, 0x8D84, 0x8D8A => 2,
        else => 1,
    };
}
fn glTexIsFloat(internal: c_int, tex_type: c_int) bool {
    if (tex_type == 0x1406 or tex_type == 0x140B) return true;
    return switch (internal) {
        0x8814, 0x8815, 0x881A, 0x881B, 0x822E, 0x8230, 0x822D, 0x822F => true,
        else => false,
    };
}
fn glTexIsInteger(internal: c_int, format: c_int) bool {
    return switch (internal) {
        0x8D7C, 0x8D76, 0x8232, 0x8238, 0x8D7D, 0x8231, 0x8233, 0x8234, 0x8235, 0x8236, 0x8237, 0x8239, 0x823A, 0x823B, 0x823C, 0x8D8F, 0x8D89, 0x8D77, 0x8D83, 0x8D71, 0x8D8E, 0x8D88, 0x8D82, 0x8D70, 0x8D99, 0x8D98, 0x8228, 0x8D94, 0x906F => true,
        else => switch (format) {
            0x8D99, 0x8D98, 0x8228, 0x8D94 => true,
            else => false,
        },
    };
}
fn glTexIsSignedInteger(internal: c_int) bool {
    return switch (internal) {
        0x8231, 0x8233, 0x8235, 0x8237, 0x8239, 0x823B, 0x8D82, 0x8D83, 0x8D88, 0x8D89, 0x8D8E, 0x8D8F => true,
        else => false,
    };
}
fn glTexChannelBits(format: c_int) u32 {
    return switch (format) {
        0x8232, 0x8231, 0x8238, 0x8237, 0x8D7C, 0x8D8E, 0x8D7D, 0x8D8F => 8,
        0x8234, 0x8233, 0x823A, 0x8239, 0x8D76, 0x8D88, 0x8D77, 0x8D89 => 16,
        else => 32,
    };
}
fn glClampIntBits(bits: u32, format: c_int) u32 {
    const width = glTexChannelBits(format);
    if (width >= 32) return bits;
    if (glTexIsSignedInteger(format)) {
        const iv: i32 = @bitCast(bits);
        const lo: i32 = -(@as(i32, 1) << @intCast(width - 1));
        const hi: i32 = (@as(i32, 1) << @intCast(width - 1)) - 1;
        return @bitCast(if (iv < lo) lo else if (iv > hi) hi else iv);
    }
    const hi: u32 = (@as(u32, 1) << @intCast(width)) - 1;
    return if (bits > hi) hi else bits;
}
fn glIntTexelValue(v_in: Value, format: c_int) Value {
    if (!glTexIsInteger(format, 0)) return v_in;
    var r = v_in;
    r.has_u = true;
    r.u_signed = glTexIsSignedInteger(format);
    for (0..4) |k| {
        if (v_in.has_u) {
            r.u[k] = glClampIntBits(v_in.u[k], format);
        } else {
            const raw = if (r.v[k] == r.v[k]) @round(r.v[k]) else 0;
            if (r.u_signed) {
                const iv: i32 = @intFromFloat(clampf(raw, -2147483648.0, 2147483647.0));
                r.u[k] = glClampIntBits(@bitCast(iv), format);
            } else {
                const uv: u32 = @intFromFloat(clampf(raw, 0, 4294967295.0));
                r.u[k] = glClampIntBits(uv, format);
            }
        }
        r.v[k] = if (r.u_signed) @floatFromInt(@as(i32, @bitCast(r.u[k]))) else @floatFromInt(r.u[k]);
    }
    return r;
}
fn glLevelTexelValue(format: c_int, lv: TexLevel, idx: usize) Value {
    var r = Value{ .n = 4 };
    r.v[3] = 1;
    if (lv.ipixels) |ip| {
        r.has_u = true;
        r.u_signed = glTexIsSignedInteger(format);
        for (0..4) |k| {
            r.u[k] = glClampIntBits(ip[idx * 4 + k], format);
            r.v[k] = if (r.u_signed) @floatFromInt(@as(i32, @bitCast(r.u[k]))) else @floatFromInt(r.u[k]);
        }
        return r;
    }
    if (lv.fpixels) |fp| {
        for (0..4) |k| r.v[k] = fp[idx * 4 + k];
        if (glIsSrgbFormat(format)) return glSrgbDecodeValue(r);
        return glIntTexelValue(r, format);
    }
    if (lv.pixels) |px| {
        r = glByteTexelValue(px[idx], format);
        if (glIsSrgbFormat(format)) r = glSrgbDecodeValue(r);
        return r;
    }
    return r;
}
fn glReadTexelBits(data: [*]const u8, index: usize, channels: usize, tex_type: c_int) [4]u32 {
    if (glPackedTexelBytes(tex_type) != 0) return glPackedComponents(data + index * glPackedTexelBytes(tex_type), tex_type);
    var out = [4]u32{ 0, 0, 0, 1 };
    for (0..channels) |ch| {
        const elem = index * channels + ch;
        out[ch] = switch (tex_type) {
            0x1405, 0x1404 => @as(u32, data[elem * 4]) | (@as(u32, data[elem * 4 + 1]) << 8) | (@as(u32, data[elem * 4 + 2]) << 16) | (@as(u32, data[elem * 4 + 3]) << 24),
            0x1403 => @as(u32, data[elem * 2]) | (@as(u32, data[elem * 2 + 1]) << 8),
            0x1402 => @bitCast(@as(i32, @as(i16, @bitCast(@as(u16, data[elem * 2]) | (@as(u16, data[elem * 2 + 1]) << 8))))),
            0x1400 => @bitCast(@as(i32, @as(i8, @bitCast(data[elem])))),
            0x1406 => blk: {
                const bits: u32 = @as(u32, data[elem * 4]) | (@as(u32, data[elem * 4 + 1]) << 8) | (@as(u32, data[elem * 4 + 2]) << 16) | (@as(u32, data[elem * 4 + 3]) << 24);
                const fv: f32 = @bitCast(bits);
                break :blk @bitCast(@as(i32, @intFromFloat(clampf(if (fv == fv) @round(fv) else 0, -2147483648.0, 2147483647.0))));
            },
            0x140B => blk: {
                const hv = glHalfToFloat(@as(u16, data[elem * 2]) | (@as(u16, data[elem * 2 + 1]) << 8));
                break :blk @bitCast(@as(i32, @intFromFloat(clampf(if (hv == hv) @round(hv) else 0, -2147483648.0, 2147483647.0))));
            },
            else => data[elem],
        };
    }
    return out;
}
fn glByteTexelValue(col: u32, format: c_int) Value {
    if (!glTexIsInteger(format, 0)) return unpack32(col);
    var r = Value{ .n = 4 };
    for (0..4) |k| {
        const byte: u32 = (col >> @intCast((3 - k) * 8)) & 0xFF;
        r.v[k] = if (glTexIsSignedInteger(format) and byte >= 128) @as(f32, @floatFromInt(byte)) - 256.0 else @floatFromInt(byte);
    }
    return glIntTexelValue(r, format);
}
fn glTexIsDepth(internal: c_int, format: c_int) bool {
    return switch (internal) {
        0x1902, 0x81A5, 0x81A6, 0x8CAC, 0x88F0, 0x8CAD, 0x84F9 => true,
        else => format == 0x1902 or format == 0x84F9,
    };
}
fn glReadTexel(data: [*]const u8, index: usize, channels: usize, tex_type: c_int, is_integer: bool) [4]f32 {
    var out = [4]f32{ 0, 0, 0, 1 };
    if (glPackedTexelBytes(tex_type) != 0) {
        const comp = glPackedComponents(data + index * glPackedTexelBytes(tex_type), tex_type);
        if (tex_type == 0x8C3B) {
            out[0] = gpuUfloatDecode(comp[0], 6);
            out[1] = gpuUfloatDecode(comp[1], 6);
            out[2] = gpuUfloatDecode(comp[2], 5);
            return out;
        }
        if (tex_type == 0x8C3E) {
            const scale = powf(2.0, @as(f32, @floatFromInt(@as(i32, @intCast(comp[3])) - 24)));
            out[0] = @as(f32, @floatFromInt(comp[0])) * scale;
            out[1] = @as(f32, @floatFromInt(comp[1])) * scale;
            out[2] = @as(f32, @floatFromInt(comp[2])) * scale;
            return out;
        }
        const maxes: [4]f32 = switch (tex_type) {
            0x8363 => .{ 31, 63, 31, 1 },
            0x8033 => .{ 15, 15, 15, 15 },
            0x8034 => .{ 31, 31, 31, 1 },
            else => .{ 1023, 1023, 1023, 3 },
        };
        for (0..4) |ch| {
            out[ch] = if (is_integer) @floatFromInt(comp[ch]) else @as(f32, @floatFromInt(comp[ch])) / maxes[ch];
        }
        return out;
    }
    if (tex_type == 0x84FA) {
        const bytes = data + index * 4;
        const iv: u32 = @as(u32, bytes[0]) | (@as(u32, bytes[1]) << 8) | (@as(u32, bytes[2]) << 16) | (@as(u32, bytes[3]) << 24);
        out[0] = @as(f32, @floatFromInt(iv >> 8)) / 16777215.0;
        return out;
    }
    if (tex_type == 0x8DAD) {
        const bytes = data + index * 8;
        const bits: u32 = @as(u32, bytes[0]) | (@as(u32, bytes[1]) << 8) | (@as(u32, bytes[2]) << 16) | (@as(u32, bytes[3]) << 24);
        out[0] = clampf(@bitCast(bits), 0, 1);
        return out;
    }
    for (0..channels) |ch| {
        const elem = index * channels + ch;
        var v: f32 = 0;
        switch (tex_type) {
            0x1406 => {
                const bytes = data + elem * 4;
                const bits: u32 = @as(u32, bytes[0]) | (@as(u32, bytes[1]) << 8) | (@as(u32, bytes[2]) << 16) | (@as(u32, bytes[3]) << 24);
                v = @bitCast(bits);
            },
            0x140B => {
                const bits: u16 = @as(u16, data[elem * 2]) | (@as(u16, data[elem * 2 + 1]) << 8);
                v = glHalfToFloat(bits);
            },
            0x1405 => {
                const bytes = data + elem * 4;
                const iv: u32 = @as(u32, bytes[0]) | (@as(u32, bytes[1]) << 8) | (@as(u32, bytes[2]) << 16) | (@as(u32, bytes[3]) << 24);
                v = if (is_integer) @floatFromInt(iv) else @as(f32, @floatFromInt(iv)) / 4294967295.0;
            },
            0x1404 => {
                const bytes = data + elem * 4;
                const iv: i32 = @bitCast(@as(u32, bytes[0]) | (@as(u32, bytes[1]) << 8) | (@as(u32, bytes[2]) << 16) | (@as(u32, bytes[3]) << 24));
                v = if (is_integer) @floatFromInt(iv) else clampf(@as(f32, @floatFromInt(iv)) / 2147483647.0, -1, 1);
            },
            0x1403 => {
                const iv: u16 = @as(u16, data[elem * 2]) | (@as(u16, data[elem * 2 + 1]) << 8);
                v = if (is_integer) @floatFromInt(iv) else @as(f32, @floatFromInt(iv)) / 65535.0;
            },
            0x1402 => {
                const iv: i16 = @bitCast(@as(u16, data[elem * 2]) | (@as(u16, data[elem * 2 + 1]) << 8));
                v = if (is_integer) @floatFromInt(iv) else clampf(@as(f32, @floatFromInt(iv)) / 32767.0, -1, 1);
            },
            0x1400 => {
                const iv: i8 = @bitCast(data[elem]);
                v = if (is_integer) @floatFromInt(iv) else clampf(@as(f32, @floatFromInt(iv)) / 127.0, -1, 1);
            },
            else => {
                v = if (is_integer) @floatFromInt(data[elem]) else @as(f32, @floatFromInt(data[elem])) / 255.0;
            },
        }
        out[ch] = v;
    }
    return out;
}
fn glPackTexel(v: [4]f32, is_integer: bool) u32 {
    var packed_val: u32 = 0;
    for (0..4) |ch| {
        var byte: u32 = 0;
        if (is_integer) {
            const raw = if (v[ch] == v[ch]) @round(v[ch]) else 0;
            byte = @as(u32, @bitCast(@as(i32, @intFromFloat(clampf(raw, -2147483648.0, 2147483647.0))))) & 0xFF;
        } else {
            byte = @intFromFloat(@round(clampf(v[ch], 0, 1) * 255.0));
        }
        packed_val |= byte << @intCast((3 - ch) * 8);
    }
    return packed_val;
}
fn glBoundTextureForTarget(g: *Gl, target: c_int) ?*Texture {
    const id = if (target == 0x8C1A) g.bound_array_tex[g.active_unit] else if (target == 0x806F) g.bound_3d_tex[g.active_unit] else if (target == 0x8513 or (target >= 0x8515 and target <= 0x851A)) g.bound_cube[g.active_unit] else g.bound_texture[g.active_unit];
    return getTexture(g, id);
}
fn glUploadSrcIndex(i: usize, width: c_int, height: c_int, depth: c_int, flip: bool) usize {
    if (!flip or depth != 1 or width <= 0 or height <= 0) return i;
    const w: usize = @intCast(width);
    const row = i / w;
    const col = i % w;
    if (row >= @as(usize, @intCast(height))) return i;
    return (@as(usize, @intCast(height)) - 1 - row) * w + col;
}
fn glAdjustUploadValue(v_in: [4]f32, format: c_int, premultiply: bool) [4]f32 {
    var v = v_in;
    if (format == 0x80E1) {
        const t = v[0];
        v[0] = v[2];
        v[2] = t;
    }
    if (premultiply) {
        const a = clampf(v[3], 0, 1);
        v[0] *= a;
        v[1] *= a;
        v[2] *= a;
    }
    return v;
}
fn glAdjustUploadBits(b_in: [4]u32, format: c_int) [4]u32 {
    var b = b_in;
    if (format == 0x80E1) {
        const t = b[0];
        b[0] = b[2];
        b[2] = t;
    }
    return b;
}
fn glTexImageTyped(g: *Gl, target: c_int, level: c_int, internal: c_int, width: c_int, height: c_int, depth: c_int, format: c_int, tex_type: c_int, data: ?[*]const u8) c_int {
    if (level < 0 or level >= 15 or width <= 0 or height <= 0 or depth <= 0) return abi.ERR_INVALID;
    if (width > 16384 or height > 16384 or depth > 2048) return abi.ERR_INVALID;
    if (@as(i64, width) * @as(i64, height) * @as(i64, depth) > 33554432) return abi.ERR_INVALID;
    const tex = glBoundTextureForTarget(g, target) orelse return abi.ERR_INVALID;
    const is_face = target >= 0x8515 and target <= 0x851A;
    const n = @as(usize, @intCast(width)) * @as(usize, @intCast(height)) * @as(usize, @intCast(depth));
    const channels = glTexChannels(format, internal);
    const is_integer = glTexIsInteger(internal, format);
    const is_float = glTexIsFloat(internal, tex_type) or glTexIsDepth(internal, format);
    const lv: usize = @intCast(level);
    const slot: *TexLevel = if (is_face) &tex.cube[@intCast(target - 0x8515)][lv] else &tex.levels[lv];
    if (!glBudgetAllows(g, n * (if (is_float or is_integer) @as(usize, 16) else @as(usize, 4)), glTexLevelBytes(slot.*))) return abi.ERR_OOM;
    if (is_integer) {
        const raw = c.calloc(n * 4, @sizeOf(u32)) orelse return abi.ERR_OOM;
        const ipixels: [*]u32 = @ptrCast(@alignCast(raw));
        for (0..n) |i| {
            ipixels[i * 4 + 3] = 1;
            if (data) |src| {
                const bits = glAdjustUploadBits(glReadTexelBits(src + glUploadByteOffset(g, i, width, height, depth, channels, tex_type), 0, channels, tex_type), format);
                for (0..4) |ch| ipixels[i * 4 + ch] = glClampIntBits(bits[ch], internal);
            }
        }
        c.free(@ptrCast(slot.fpixels));
        c.free(@ptrCast(slot.pixels));
        c.free(@ptrCast(slot.ipixels));
        slot.* = .{ .pixels = null, .fpixels = null, .ipixels = ipixels, .w = width, .h = height, .depth = depth, .format = internal };
    } else if (is_float) {
        const raw = c.calloc(n * 4, @sizeOf(f32)) orelse return abi.ERR_OOM;
        const fpixels: [*]f32 = @ptrCast(@alignCast(raw));
        for (0..n) |i| {
            fpixels[i * 4 + 3] = 1;
            if (data) |src| {
                const v = glAdjustUploadValue(glReadTexel(src + glUploadByteOffset(g, i, width, height, depth, channels, tex_type), 0, channels, tex_type, is_integer), format, g.unpack_premultiply and !glTexIsDepth(internal, format));
                for (0..4) |ch| fpixels[i * 4 + ch] = v[ch];
            }
        }
        c.free(@ptrCast(slot.fpixels));
        c.free(@ptrCast(slot.pixels));
        c.free(@ptrCast(slot.ipixels));
        slot.* = .{ .pixels = null, .fpixels = fpixels, .w = width, .h = height, .depth = depth, .format = internal };
    } else {
        const raw = c.calloc(n, @sizeOf(u32)) orelse return abi.ERR_OOM;
        const pixels: [*]u32 = @ptrCast(@alignCast(raw));
        for (0..n) |i| {
            pixels[i] = if (channels >= 4 or format == 0x1906 or internal == 0x1906) 0x00000000 else 0x000000FF;
            if (data) |src| {
                pixels[i] = glPackTexel(glAdjustUploadValue(glReadTexel(src + glUploadByteOffset(g, i, width, height, depth, channels, tex_type), 0, channels, tex_type, is_integer), format, g.unpack_premultiply), is_integer);
            }
        }
        c.free(@ptrCast(slot.fpixels));
        c.free(@ptrCast(slot.pixels));
        c.free(@ptrCast(slot.ipixels));
        slot.* = .{ .pixels = pixels, .fpixels = null, .w = width, .h = height, .depth = depth, .format = internal };
    }
    tex.format = internal;
    if (target == 0x8C1A) tex.is_array = true;
    if (target == 0x806F) tex.is_3d = true;
    if (is_face) {
        tex.is_cube = true;
        if (lv + 1 > tex.cube_level_count) tex.cube_level_count = lv + 1;
    } else if (lv + 1 > tex.level_count) tex.level_count = lv + 1;
    return abi.OK;
}
export fn if_gl_tex_image_2d_typed(gl: ?*Gl, target: c_int, level: c_int, internal: c_int, width: c_int, height: c_int, format: c_int, tex_type: c_int, data: ?[*]const u8) callconv(.c) c_int {
    const g = gl orelse return abi.ERR_INVALID;
    if (!g.alive) return abi.ERR_INVALID;
    return glTexImageTyped(g, target, level, internal, width, height, 1, format, tex_type, data);
}
export fn if_gl_tex_image_3d(gl: ?*Gl, target: c_int, level: c_int, internal: c_int, width: c_int, height: c_int, depth: c_int, format: c_int, tex_type: c_int, data: ?[*]const u8) callconv(.c) c_int {
    const g = gl orelse return abi.ERR_INVALID;
    if (!g.alive) return abi.ERR_INVALID;
    if (target != 0x8C1A and target != 0x806F) return abi.ERR_INVALID;
    return glTexImageTyped(g, target, level, internal, width, height, depth, format, tex_type, data);
}
export fn if_gl_tex_storage_2d(gl: ?*Gl, target: c_int, levels: c_int, internal: c_int, width: c_int, height: c_int) callconv(.c) c_int {
    const g = gl orelse return abi.ERR_INVALID;
    if (!g.alive) return abi.ERR_INVALID;
    if (levels < 1 or levels > 15) return abi.ERR_INVALID;
    var w = width;
    var h = height;
    for (0..@intCast(levels)) |lv| {
        if (target == 0x8513) {
            for (0..6) |face| {
                const rc = glTexImageTyped(g, 0x8515 + @as(c_int, @intCast(face)), @intCast(lv), internal, w, h, 1, 0, 0x1401, null);
                if (rc != abi.OK) return rc;
            }
        } else {
            const rc = glTexImageTyped(g, target, @intCast(lv), internal, w, h, 1, 0, 0x1401, null);
            if (rc != abi.OK) return rc;
        }
        w = @max(1, @divTrunc(w, 2));
        h = @max(1, @divTrunc(h, 2));
    }
    return abi.OK;
}
fn glTexSubImageTyped(g: *Gl, target: c_int, level: c_int, xoff: c_int, yoff: c_int, zoff: c_int, width: c_int, height: c_int, depth: c_int, format: c_int, tex_type: c_int, data: ?[*]const u8) c_int {
    if (level < 0 or level >= 15 or width <= 0 or height <= 0 or depth <= 0 or width > 16384 or height > 16384 or depth > 16384) return abi.ERR_INVALID;
    const src = data orelse return abi.ERR_INVALID;
    const tex = glBoundTextureForTarget(g, target) orelse return abi.ERR_INVALID;
    const is_face = target >= 0x8515 and target <= 0x851A;
    const lv = if (is_face) tex.cube[@intCast(target - 0x8515)][@intCast(level)] else tex.levels[@intCast(level)];
    if (xoff < 0 or yoff < 0 or zoff < 0 or @as(i64, xoff) + width > lv.w or @as(i64, yoff) + height > lv.h or @as(i64, zoff) + depth > lv.depth) return abi.ERR_INVALID;
    const channels = glTexChannels(format, tex.format);
    const is_integer = glTexIsInteger(tex.format, format);
    const texel_bytes = glTexelUploadBytes(channels, tex_type);
    const src_stride = glAlignedStride(@as(usize, @intCast(width)) * texel_bytes, g.unpack_alignment);
    for (0..@intCast(depth)) |dz| {
        for (0..@intCast(height)) |dy| {
            for (0..@intCast(width)) |dx| {
                const src_dy = if (g.unpack_flip_y and depth == 1) @as(usize, @intCast(height)) - 1 - dy else dy;
                const src_off = (dz * @as(usize, @intCast(height)) + src_dy) * src_stride + dx * texel_bytes;
                const dst_index = ((@as(usize, @intCast(zoff)) + dz) * @as(usize, @intCast(lv.h)) + @as(usize, @intCast(yoff)) + dy) * @as(usize, @intCast(lv.w)) + @as(usize, @intCast(xoff)) + dx;
                const v = glAdjustUploadValue(glReadTexel(src + src_off, 0, channels, tex_type, is_integer), format, g.unpack_premultiply and !is_integer);
                if (lv.ipixels) |ipixels| {
                    const bits = glAdjustUploadBits(glReadTexelBits(src + src_off, 0, channels, tex_type), format);
                    for (0..4) |ch| ipixels[dst_index * 4 + ch] = glClampIntBits(bits[ch], if (lv.format != 0) lv.format else tex.format);
                } else if (lv.fpixels) |fpixels| {
                    for (0..4) |ch| fpixels[dst_index * 4 + ch] = v[ch];
                } else if (lv.pixels) |pixels| {
                    pixels[dst_index] = glPackTexel(v, is_integer);
                } else return abi.ERR_INVALID;
            }
        }
    }
    return abi.OK;
}
export fn if_gl_tex_sub_image_2d_typed(gl: ?*Gl, target: c_int, level: c_int, xoff: c_int, yoff: c_int, width: c_int, height: c_int, format: c_int, tex_type: c_int, data: ?[*]const u8) callconv(.c) c_int {
    const g = gl orelse return abi.ERR_INVALID;
    if (!g.alive) return abi.ERR_INVALID;
    return glTexSubImageTyped(g, target, level, xoff, yoff, 0, width, height, 1, format, tex_type, data);
}
export fn if_gl_tex_sub_image_3d(gl: ?*Gl, target: c_int, level: c_int, xoff: c_int, yoff: c_int, zoff: c_int, width: c_int, height: c_int, depth: c_int, format: c_int, tex_type: c_int, data: ?[*]const u8) callconv(.c) c_int {
    const g = gl orelse return abi.ERR_INVALID;
    if (!g.alive) return abi.ERR_INVALID;
    return glTexSubImageTyped(g, target, level, xoff, yoff, zoff, width, height, depth, format, tex_type, data);
}
export fn if_gl_tex_parameteri(gl: ?*Gl, target: c_int, pname: c_int, param: c_int) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    if (target != 0x0DE1 and target != 0x8513 and target != 0x8C1A and target != 0x806F) return;
    const bound_id = if (target == 0x8513) g.bound_cube[g.active_unit] else if (target == 0x8C1A) g.bound_array_tex[g.active_unit] else if (target == 0x806F) g.bound_3d_tex[g.active_unit] else g.bound_texture[g.active_unit];
    const tex = getTexture(g, bound_id) orelse return;
    switch (pname) {
        0x2802, 0x2803, 0x8072 => {
            if (param != 0x812F and param != 0x2901 and param != 0x8370) {
                setError(g, 0x0500);
                return;
            }
            if (pname == 0x2802) tex.wrap_s = param else if (pname == 0x2803) tex.wrap_t = param else tex.wrap_r = param;
        },
        0x2800 => {
            if (param != 0x2600 and param != 0x2601) {
                setError(g, 0x0500);
                return;
            }
            tex.mag = param;
        },
        0x2801 => {
            if (param != 0x2600 and param != 0x2601 and (param < 0x2700 or param > 0x2703)) {
                setError(g, 0x0500);
                return;
            }
            tex.min = param;
        },
        0x813C => {
            if (param < 0) {
                setError(g, 0x0501);
                return;
            }
            tex.base_level = param;
        },
        0x813D => {
            if (param < 0) {
                setError(g, 0x0501);
                return;
            }
            tex.max_level = param;
        },
        0x884C => tex.compare_mode = param,
        0x884D => tex.compare_func = param,
        else => setError(g, 0x0500),
    }
}
export fn if_gl_tex_parameterf(gl: ?*Gl, target: c_int, pname: c_int, param: f32) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    if (target != 0x0DE1 and target != 0x8513 and target != 0x8C1A and target != 0x806F) return;
    const bound_id = if (target == 0x8513) g.bound_cube[g.active_unit] else if (target == 0x8C1A) g.bound_array_tex[g.active_unit] else if (target == 0x806F) g.bound_3d_tex[g.active_unit] else g.bound_texture[g.active_unit];
    const tex = getTexture(g, bound_id) orelse return;
    switch (pname) {
        0x813A => {
            if (param == param) tex.lod_min = clampf(param, -1000, 1000);
        },
        0x813B => {
            if (param == param) tex.lod_max = clampf(param, -1000, 1000);
        },
        0x84FE => tex.max_anisotropy = if (param > 1) @min(param, 16) else 1,
        0x2802, 0x2803, 0x8072, 0x2800, 0x2801, 0x813C, 0x813D, 0x884C, 0x884D => if_gl_tex_parameteri(gl, target, pname, @intFromFloat(clampf(param, -2147483648.0, 2147483647.0))),
        else => setError(g, 0x0500),
    }
}
fn glMipDownsample(src: [*]const u32, dst: [*]u32, prev_w: c_int, prev_h: c_int, nw: c_int, nh: c_int, srgb: bool) void {
    var y: c_int = 0;
    while (y < nh) : (y += 1) {
        var x: c_int = 0;
        while (x < nw) : (x += 1) {
            var sum = [4]f32{ 0, 0, 0, 0 };
            for (0..2) |j| {
                for (0..2) |i| {
                    var sx = x * 2 + @as(c_int, @intCast(i));
                    var sy = y * 2 + @as(c_int, @intCast(j));
                    if (sx >= prev_w) sx = prev_w - 1;
                    if (sy >= prev_h) sy = prev_h - 1;
                    var col = unpack32(src[@as(usize, @intCast(sy)) * @as(usize, @intCast(prev_w)) + @as(usize, @intCast(sx))]);
                    if (srgb) col = glSrgbDecodeValue(col);
                    for (0..4) |k| sum[k] += col.v[k];
                }
            }
            var avg = Value{ .n = 4 };
            for (0..4) |k| avg.v[k] = sum[k] / 4.0;
            dst[@as(usize, @intCast(y)) * @as(usize, @intCast(nw)) + @as(usize, @intCast(x))] = glPackTargetPixel(avg, 0, .{ true, true, true, true }, srgb);
        }
    }
}
fn glMipBudget(g: *Gl, tex: *Texture, cube: bool, base_idx: usize, base_w: c_int, base_h: c_int) bool {
    var add: u64 = 0;
    var replacing: u64 = 0;
    var w = base_w;
    var h = base_h;
    var level = base_idx + 1;
    while (level < 15 and (w > 1 or h > 1)) : (level += 1) {
        w = if (w > 1) @divTrunc(w, 2) else 1;
        h = if (h > 1) @divTrunc(h, 2) else 1;
        const base_depth: c_int = if (cube) 1 else tex.levels[base_idx].depth;
        const lvl_depth: u64 = if (!cube and tex.is_3d) @intCast(@max(texLevelDim(base_depth, level - base_idx), 1)) else if (!cube and tex.is_array) @intCast(@max(base_depth, 1)) else 1;
        add += @as(u64, @intCast(w)) * @as(u64, @intCast(h)) * lvl_depth * 4;
        if (cube) {
            for (0..6) |f| replacing += glTexLevelBytes(tex.cube[f][level]);
        } else {
            replacing += glTexLevelBytes(tex.levels[level]);
        }
        if (w == 1 and h == 1) break;
    }
    if (cube) add *= 6;
    if (add > 536870912) return false;
    return glBudgetAllows(g, @intCast(add), @intCast(@min(replacing, 1073741824)));
}
export fn if_gl_generate_mipmap(gl: ?*Gl, target: c_int) callconv(.c) c_int {
    const g = gl orelse return abi.ERR_INVALID;
    if (!g.alive) return abi.ERR_INVALID;
    glResInvalidate(g);
    const base_idx = blk: {
        const t = getTexture(g, if (target == 0x8513) g.bound_cube[g.active_unit] else g.bound_texture[g.active_unit]) orelse return abi.ERR_INVALID;
        break :blk texBaseLevel(t);
    };
    if (target == 0x8513) {
        const tex = getTexture(g, g.bound_cube[g.active_unit]) orelse return abi.ERR_INVALID;
        if (tex.cube_level_count <= base_idx) return abi.ERR_INVALID;
        const base = tex.cube[0][base_idx];
        if (base.fpixels != null or base.ipixels != null or glTexIsInteger(tex.format, 0)) return abi.ERR_INVALID;
        if (base.pixels == null or base.w <= 0 or base.h <= 0) return abi.ERR_INVALID;
        if (g.es_version < 2 and (!isPot(base.w) or !isPot(base.h))) return abi.ERR_INVALID;
        if (!glMipBudget(g, tex, true, base_idx, base.w, base.h)) return abi.ERR_OOM;
        const srgb = glIsSrgbFormat(tex.format);
        var max_level: usize = base_idx + 1;
        for (0..6) |face| {
            var level: usize = base_idx + 1;
            while (level < 15) : (level += 1) {
                const prev = tex.cube[face][level - 1];
                if (prev.pixels == null or (prev.w <= 1 and prev.h <= 1)) break;
                const src = prev.pixels orelse break;
                const nw = if (prev.w > 1) @divTrunc(prev.w, 2) else 1;
                const nh = if (prev.h > 1) @divTrunc(prev.h, 2) else 1;
                const nn = @as(usize, @intCast(nw)) * @as(usize, @intCast(nh));
                const raw = c.malloc(nn * @sizeOf(u32)) orelse return abi.ERR_OOM;
                const pixels: [*]u32 = @ptrCast(@alignCast(raw));
                glMipDownsample(src, pixels, prev.w, prev.h, nw, nh, srgb);
                c.free(@ptrCast(tex.cube[face][level].pixels));
                c.free(@ptrCast(tex.cube[face][level].fpixels));
                c.free(@ptrCast(tex.cube[face][level].ipixels));
                tex.cube[face][level] = .{ .pixels = pixels, .w = nw, .h = nh, .format = tex.format };
                if (level + 1 > max_level) max_level = level + 1;
                if (nw == 1 and nh == 1) break;
            }
        }
        if (max_level == base_idx + 1 and base.w <= 1 and base.h <= 1) max_level = base_idx + 1;
        for (0..6) |face| {
            var lv2 = max_level;
            while (lv2 < 15) : (lv2 += 1) {
                c.free(@ptrCast(tex.cube[face][lv2].pixels));
                c.free(@ptrCast(tex.cube[face][lv2].fpixels));
                c.free(@ptrCast(tex.cube[face][lv2].ipixels));
                tex.cube[face][lv2] = .{};
            }
        }
        tex.cube_level_count = max_level;
        return abi.OK;
    }
    if (target != 0x0DE1) return abi.ERR_INVALID;
    const tex = getTexture(g, g.bound_texture[g.active_unit]) orelse return abi.ERR_INVALID;
    if (tex.level_count <= base_idx) return abi.ERR_INVALID;
    const base = tex.levels[base_idx];
    if (base.fpixels != null or base.ipixels != null or glTexIsInteger(tex.format, 0)) return abi.ERR_INVALID;
    if (base.pixels == null or base.w <= 0 or base.h <= 0) return abi.ERR_INVALID;
    if (g.es_version < 2 and (!isPot(base.w) or !isPot(base.h))) return abi.ERR_INVALID;
    if (!glMipBudget(g, tex, false, base_idx, base.w, base.h)) return abi.ERR_OOM;
    const srgb = glIsSrgbFormat(tex.format);
    var level: usize = base_idx + 1;
    while (level < 15) : (level += 1) {
        const prev = tex.levels[level - 1];
        if (prev.w <= 1 and prev.h <= 1 and !(tex.is_3d and prev.depth > 1)) break;
        const src = prev.pixels orelse break;
        const nw = if (prev.w > 1) @divTrunc(prev.w, 2) else 1;
        const nh = if (prev.h > 1) @divTrunc(prev.h, 2) else 1;
        const nd: c_int = if (tex.is_3d) @max(texLevelDim(base.depth, level - base_idx), 1) else if (tex.is_array) @max(base.depth, 1) else 1;
        const n = @as(usize, @intCast(nw)) * @as(usize, @intCast(nh)) * @as(usize, @intCast(nd));
        const raw = c.malloc(n * @sizeOf(u32)) orelse return abi.ERR_OOM;
        const pixels: [*]u32 = @ptrCast(@alignCast(raw));
        const prev_depth: usize = @intCast(@max(prev.depth, 1));
        for (0..@as(usize, @intCast(nd))) |zi| {
            const src_z = if (tex.is_3d) @min(zi * 2, prev_depth - 1) else @min(zi, prev_depth - 1);
            glMipDownsample(src + src_z * @as(usize, @intCast(prev.w)) * @as(usize, @intCast(prev.h)), pixels + zi * @as(usize, @intCast(nw)) * @as(usize, @intCast(nh)), prev.w, prev.h, nw, nh, srgb);
            if (tex.is_3d and src_z + 1 < prev_depth) {
                const dst_slice = pixels + zi * @as(usize, @intCast(nw)) * @as(usize, @intCast(nh));
                const src2 = src + (src_z + 1) * @as(usize, @intCast(prev.w)) * @as(usize, @intCast(prev.h));
                var py: c_int = 0;
                while (py < nh) : (py += 1) {
                    var px: c_int = 0;
                    while (px < nw) : (px += 1) {
                        var sum = [4]f32{ 0, 0, 0, 0 };
                        for (0..2) |j| {
                            for (0..2) |i| {
                                var sx = px * 2 + @as(c_int, @intCast(i));
                                var sy = py * 2 + @as(c_int, @intCast(j));
                                if (sx >= prev.w) sx = prev.w - 1;
                                if (sy >= prev.h) sy = prev.h - 1;
                                var col = unpack32(src2[@as(usize, @intCast(sy)) * @as(usize, @intCast(prev.w)) + @as(usize, @intCast(sx))]);
                                if (srgb) col = glSrgbDecodeValue(col);
                                for (0..4) |k| sum[k] += col.v[k];
                            }
                        }
                        const didx = @as(usize, @intCast(py)) * @as(usize, @intCast(nw)) + @as(usize, @intCast(px));
                        var cur = unpack32(dst_slice[didx]);
                        if (srgb) cur = glSrgbDecodeValue(cur);
                        var avg = Value{ .n = 4 };
                        for (0..4) |k| avg.v[k] = (cur.v[k] + sum[k] / 4.0) / 2.0;
                        dst_slice[didx] = glPackTargetPixel(avg, 0, .{ true, true, true, true }, srgb);
                    }
                }
            }
        }
        c.free(@ptrCast(tex.levels[level].pixels));
        c.free(@ptrCast(tex.levels[level].fpixels));
        c.free(@ptrCast(tex.levels[level].ipixels));
        tex.levels[level] = .{ .pixels = pixels, .w = nw, .h = nh, .depth = nd, .format = tex.format };
        tex.level_count = level + 1;
        if (nw == 1 and nh == 1 and !(tex.is_3d and nd > 1)) break;
    }
    if (base.w <= 1 and base.h <= 1) tex.level_count = base_idx + 1;
    {
        var lv2 = tex.level_count;
        while (lv2 < 15) : (lv2 += 1) {
            c.free(@ptrCast(tex.levels[lv2].pixels));
            c.free(@ptrCast(tex.levels[lv2].fpixels));
            c.free(@ptrCast(tex.levels[lv2].ipixels));
            tex.levels[lv2] = .{};
        }
    }
    return abi.OK;
}
export fn if_gl_delete_texture(gl: ?*Gl, texture: c_uint) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    glResInvalidate(g);
    if (getTexture(g, texture)) |tex| {
        for (0..15) |l| {
            c.free(@ptrCast(tex.levels[l].pixels));
            tex.levels[l].pixels = null;
            c.free(@ptrCast(tex.levels[l].fpixels));
            tex.levels[l].fpixels = null;
            c.free(@ptrCast(tex.levels[l].ipixels));
            tex.levels[l].ipixels = null;
        }
        for (0..6) |f| {
            for (0..15) |l| {
                c.free(@ptrCast(tex.cube[f][l].pixels));
                tex.cube[f][l].pixels = null;
                c.free(@ptrCast(tex.cube[f][l].fpixels));
                tex.cube[f][l].fpixels = null;
                c.free(@ptrCast(tex.cube[f][l].ipixels));
                tex.cube[f][l].ipixels = null;
            }
        }
        for (0..15) |l| {
            tex.levels[l].w = 0;
            tex.levels[l].h = 0;
            tex.levels[l].depth = 1;
            for (0..6) |f| {
                tex.cube[f][l].w = 0;
                tex.cube[f][l].h = 0;
                tex.cube[f][l].depth = 1;
            }
        }
        tex.level_count = 0;
        tex.cube_level_count = 0;
        tex.alive = false;
        idFreePush(&g.texture_free, texture);
    }
    for (0..8) |i| {
        if (g.bound_texture[i] == texture) g.bound_texture[i] = 0;
        if (g.bound_cube[i] == texture) g.bound_cube[i] = 0;
        if (g.bound_array_tex[i] == texture) g.bound_array_tex[i] = 0;
        if (g.bound_3d_tex[i] == texture) g.bound_3d_tex[i] = 0;
    }
}
export fn if_gl_gen_framebuffer(gl: ?*Gl) callconv(.c) c_uint {
    const g = gl orelse return 0;
    if (!g.alive) return 0;
    glResInvalidate(g);
    if (idFreePop(&g.fb_free)) |reuse_id| {
        const fs = g.framebuffers orelse return 0;
        fs[reuse_id - 1] = .{ .alive = true };
        return reuse_id;
    }
    if (!ensureCap(Framebuffer, &g.framebuffers, g.fb_len, &g.fb_cap, 16384)) return 0;
    const fs = g.framebuffers orelse return 0;
    fs[g.fb_len] = .{ .alive = true };
    g.fb_len += 1;
    return @intCast(g.fb_len);
}
export fn if_gl_bind_framebuffer(gl: ?*Gl, framebuffer: c_uint) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    g.bound_fb = framebuffer;
}
export fn if_gl_framebuffer_texture_2d(gl: ?*Gl, texture: c_uint) callconv(.c) c_int {
    const g = gl orelse return abi.ERR_INVALID;
    if (!g.alive) return abi.ERR_INVALID;
    const fb = getFb(g, g.bound_fb) orelse return abi.ERR_INVALID;
    fb.texture = texture;
    fb.color_textures[0] = texture;
    fb.color_levels[0] = 0;
    fb.color_rb = 0;
    fb.cube_face = -1;
    return abi.OK;
}
export fn if_gl_framebuffer_texture_2d_attachment(gl: ?*Gl, attachment: c_int, texture: c_uint) callconv(.c) c_int {
    const g = gl orelse return abi.ERR_INVALID;
    if (!g.alive) return abi.ERR_INVALID;
    const fb = getFb(g, g.bound_fb) orelse return abi.ERR_INVALID;
    if (attachment < 0x8CE0 or attachment > 0x8CE3) return abi.ERR_INVALID;
    const idx: usize = @intCast(attachment - 0x8CE0);
    fb.color_textures[idx] = texture;
    fb.color_levels[idx] = 0;
    if (idx == 0) {
        fb.texture = texture;
        fb.color_rb = 0;
        fb.cube_face = -1;
    }
    return abi.OK;
}
export fn if_gl_bind_buffer_base(gl: ?*Gl, target: c_int, index: c_uint, buffer: c_uint) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    if (index >= 8) return;
    if (target == 0x8A11) {
        g.ubo_bindings[index] = buffer;
        g.bound_uniform = buffer;
    } else if (target == 0x8C8E) {
        g.tf_bindings[index] = buffer;
        g.bound_tf = buffer;
        g.tf_buffer = buffer;
    } else setError(g, 0x0500);
}
export fn if_gl_transform_feedback_varyings_mode(gl: ?*Gl, program: c_uint, names: ?[*]const ?[*:0]const u8, count: c_int, mode: c_int) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    const prog = getProgram(g, program) orelse return;
    const ns = names orelse return;
    if (count < 0) return;
    prog.tf_mode = mode;
    prog.tf_count = 0;
    for (0..@intCast(count)) |i| {
        if (prog.tf_count >= 8) break;
        const nm = ns[i] orelse continue;
        prog.tf_names[prog.tf_count] = @splat(0);
        copyName(&prog.tf_names[prog.tf_count], abi.sliceZ(nm));
        prog.tf_count += 1;
    }
}
export fn if_gl_delete_framebuffer(gl: ?*Gl, framebuffer: c_uint) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    glResInvalidate(g);
    if (getFb(g, framebuffer)) |fb| {
        c.free(@ptrCast(fb.depth));
        c.free(@ptrCast(fb.stencil));
        fb.depth = null;
        fb.stencil = null;
        fb.dw = 0;
        fb.dh = 0;
        fb.texture = 0;
        fb.color_textures = @splat(0);
        fb.color_rb = 0;
        fb.depth_rb = 0;
        fb.stencil_rb = 0;
        fb.alive = false;
        idFreePush(&g.fb_free, framebuffer);
    }
    if (g.bound_fb == framebuffer) g.bound_fb = 0;
}
fn drawCommon(gl: *Gl, mode: c_int, indices: [*]const usize, count: usize, instance_count: usize) c_int {
    const prog = getProgram(gl, gl.current_program) orelse {
        setError(gl, 0x0502);
        return abi.ERR_INVALID;
    };
    if (!prog.linked) {
        setError(gl, 0x0502);
        return abi.ERR_INVALID;
    }
    const vs = getShader(gl, prog.vs) orelse return abi.ERR_INVALID;
    const fs = getShader(gl, prog.fs) orelse return abi.ERR_INVALID;
    applyUniformBlocks(gl, prog);
    const target = currentTarget(gl);
    const has_color = target.pixels != null or target.fpixels != null or target.ipixels != null or target.extra[0] != null or target.extra[1] != null or target.extra[2] != null or target.extra_f[0] != null or target.extra_f[1] != null or target.extra_f[2] != null or target.extra_i[0] != null or target.extra_i[1] != null or target.extra_i[2] != null;
    if (!gl.rasterizer_discard and !has_color and target.depth == null and target.stencil == null) return abi.ERR_INVALID;
    if (!gl.rasterizer_discard and (target.w <= 0 or target.h <= 0)) return abi.ERR_INVALID;
    if (count > 268435456 / @sizeOf(VertexOut)) return abi.ERR_OOM;
    if (instance_count > 1048576) return abi.ERR_OOM;
    {
        const prims: u64 = switch (mode) {
            0 => @intCast(count),
            1 => @intCast(count / 2),
            2 => @intCast(count),
            3 => if (count > 0) @intCast(count - 1) else 0,
            4 => @intCast(count / 3),
            5, 6 => if (count >= 3) @intCast(count - 2) else 0,
            else => 0,
        };
        const total_prims = prims * @as(u64, @intCast(instance_count));
        if (gl.active_query_prims != 0) {
            if (getGlQuery(gl, gl.active_query_prims)) |q| q.result += total_prims;
        }
        if (gl.tf_active and gl.active_query_tf != 0) {
            if (getGlQuery(gl, gl.active_query_tf)) |q| q.result += total_prims;
        }
    }
    const raw = c.malloc(if (count == 0) 1 else count * @sizeOf(VertexOut)) orelse return abi.ERR_OOM;
    const verts: [*]VertexOut = @ptrCast(@alignCast(raw));
    defer c.free(raw);
    var instance: usize = 0;
    while (instance < instance_count) : (instance += 1) {
    for (0..count) |i| {
        verts[i] = .{};
        runVertex(gl, prog, vs, indices[i], instance, &verts[i]);
    }
    if (gl.tf_active and prog.tf_count > 0) {
        for (0..count) |i| {
            for (0..prog.tf_count) |ti| {
                const separate = prog.tf_mode == 0x8C8D;
                const buf_id = if (separate) gl.tf_bindings[ti] else gl.tf_buffer;
                const tfbuf = getBuffer(gl, buf_id) orelse continue;
                const tfdata = tfbuf.data orelse continue;
                const tname = nameSlice(&prog.tf_names[ti]);
                if (prog.varyings) |vlist| {
                    for (0..prog.varying_len) |vi| {
                        if (vi >= 16) break;
                        if (!nameEq(nameSlice(&vlist[vi].name), tname)) continue;
                        const val = verts[i].varyings[vi];
                        const ncomp: usize = if (val.n == 0) 1 else val.n;
                        for (0..ncomp) |ci| {
                            const off = if (separate) gl.tf_offsets[ti] else gl.tf_offset;
                            if (off + 4 <= tfbuf.len) {
                                @as(*align(1) f32, @ptrCast(tfdata + off)).* = val.v[ci];
                            }
                            if (separate) {
                                gl.tf_offsets[ti] += 4;
                            } else {
                                gl.tf_offset += 4;
                            }
                        }
                    }
                }
            }
        }
    }
    if (gl.rasterizer_discard) {
        // vertex stage and transform feedback already ran
    } else if (mode == 0) {
        for (0..count) |i| rasterPoint(gl, prog, fs, target, verts[i]);
    } else if (mode == 1) {
        var i: usize = 0;
        while (i + 1 < count) : (i += 2) rasterLine(gl, prog, fs, target, verts[i], verts[i + 1]);
    } else if (mode == 2 or mode == 3) {
        if (count >= 2) {
            for (0..count - 1) |i| rasterLine(gl, prog, fs, target, verts[i], verts[i + 1]);
            if (mode == 2 and count > 2) rasterLine(gl, prog, fs, target, verts[count - 1], verts[0]);
        }
    } else if (mode == 4) {
        var i: usize = 0;
        while (i + 2 < count) : (i += 3) {
            rasterTriangle(gl, prog, fs, target, .{ verts[i], verts[i + 1], verts[i + 2] });
        }
    } else if (mode == 5) {
        if (count >= 3) {
            for (0..count - 2) |i| {
                if (@mod(i, 2) == 0) {
                    rasterTriangle(gl, prog, fs, target, .{ verts[i], verts[i + 1], verts[i + 2] });
                } else {
                    rasterTriangle(gl, prog, fs, target, .{ verts[i + 1], verts[i], verts[i + 2] });
                }
            }
        }
    } else if (mode == 6) {
        if (count >= 3) {
            for (1..count - 1) |i| {
                rasterTriangle(gl, prog, fs, target, .{ verts[0], verts[i], verts[i + 1] });
            }
        }
    } else {
        setError(gl, 0x0500);
        return abi.ERR_INVALID;
    }
    }
    return abi.OK;
}
export fn if_gl_draw_arrays(gl: ?*Gl, mode: c_int, first: c_int, count: c_int) callconv(.c) c_int {
    const g = gl orelse return abi.ERR_INVALID;
    if (!g.alive) return abi.ERR_INVALID;
    if (first < 0 or count < 0 or count > 4194304) return abi.ERR_INVALID;
    const n: usize = @intCast(count);
    const raw = c.malloc(if (n == 0) 1 else n * @sizeOf(usize)) orelse return abi.ERR_OOM;
    const indices: [*]usize = @ptrCast(@alignCast(raw));
    defer c.free(raw);
    for (0..n) |i| indices[i] = @as(usize, @intCast(first)) + i;
    return drawCommon(g, mode, indices, n, 1);
}
export fn if_gl_draw_elements(gl: ?*Gl, mode: c_int, count: c_int, itype: c_int, offset: usize) callconv(.c) c_int {
    const g = gl orelse return abi.ERR_INVALID;
    if (!g.alive) return abi.ERR_INVALID;
    if (count < 0 or count > 4194304) return abi.ERR_INVALID;
    const buf = getBuffer(g, g.bound_element) orelse return abi.ERR_INVALID;
    const data = buf.data orelse return abi.ERR_INVALID;
    if (offset > buf.len) return abi.ERR_INVALID;
    const n: usize = @intCast(count);
    const raw = c.malloc(if (n == 0) 1 else n * @sizeOf(usize)) orelse return abi.ERR_OOM;
    const indices: [*]usize = @ptrCast(@alignCast(raw));
    defer c.free(raw);
    const comp_size: usize = switch (itype) {
        0x1401 => 1,
        0x1403 => 2,
        0x1405 => 4,
        else => return abi.ERR_INVALID,
    };
    for (0..n) |i| {
        const off = offset + i * comp_size;
        if (off > buf.len or comp_size > buf.len - off) return abi.ERR_INVALID;
        indices[i] = switch (itype) {
            0x1401 => data[off],
            0x1403 => @as(*align(1) const u16, @ptrCast(data + off)).*,
            else => @as(*align(1) const u32, @ptrCast(data + off)).*,
        };
    }
    return drawCommon(g, mode, indices, n, 1);
}
export fn if_gl_clear_stencil(gl: ?*Gl, s: c_int) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    g.clear_stencil = s & 0xFF;
}
export fn if_gl_stencil_func(gl: ?*Gl, func: c_int, ref: c_int, mask: c_uint) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    g.stencil_func = .{ func, func };
    g.stencil_ref = .{ ref, ref };
    g.stencil_value_mask = .{ mask, mask };
}
export fn if_gl_stencil_func_separate(gl: ?*Gl, face: c_int, func: c_int, ref: c_int, mask: c_uint) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    if (face == 0x0404 or face == 0x0408) {
        g.stencil_func[0] = func;
        g.stencil_ref[0] = ref;
        g.stencil_value_mask[0] = mask;
    }
    if (face == 0x0405 or face == 0x0408) {
        g.stencil_func[1] = func;
        g.stencil_ref[1] = ref;
        g.stencil_value_mask[1] = mask;
    }
}
export fn if_gl_stencil_op(gl: ?*Gl, sfail: c_int, dpfail: c_int, dppass: c_int) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    g.stencil_sfail = .{ sfail, sfail };
    g.stencil_dpfail = .{ dpfail, dpfail };
    g.stencil_dppass = .{ dppass, dppass };
}
export fn if_gl_stencil_op_separate(gl: ?*Gl, face: c_int, sfail: c_int, dpfail: c_int, dppass: c_int) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    if (face == 0x0404 or face == 0x0408) {
        g.stencil_sfail[0] = sfail;
        g.stencil_dpfail[0] = dpfail;
        g.stencil_dppass[0] = dppass;
    }
    if (face == 0x0405 or face == 0x0408) {
        g.stencil_sfail[1] = sfail;
        g.stencil_dpfail[1] = dpfail;
        g.stencil_dppass[1] = dppass;
    }
}
export fn if_gl_stencil_mask(gl: ?*Gl, mask: c_uint) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    g.stencil_write_mask = .{ mask, mask };
}
export fn if_gl_stencil_mask_separate(gl: ?*Gl, face: c_int, mask: c_uint) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    if (face == 0x0404 or face == 0x0408) g.stencil_write_mask[0] = mask;
    if (face == 0x0405 or face == 0x0408) g.stencil_write_mask[1] = mask;
}
export fn if_gl_read_stencil(gl: ?*Gl, x: c_int, y: c_int) callconv(.c) c_int {
    const g = gl orelse return -1;
    if (!g.alive) return -1;
    const target = currentTarget(g);
    if (x < 0 or y < 0 or x >= target.w or y >= target.h) return -1;
    const st = target.stencil orelse return -1;
    const row = target.h - 1 - y;
    return st[@as(usize, @intCast(row)) * @as(usize, @intCast(target.w)) + @as(usize, @intCast(x))];
}
export fn if_gl_blend_equation(gl: ?*Gl, mode: c_int) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    g.blend_eq_rgb = mode;
    g.blend_eq_a = mode;
}
export fn if_gl_blend_equation_separate(gl: ?*Gl, rgb: c_int, a: c_int) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    g.blend_eq_rgb = rgb;
    g.blend_eq_a = a;
}
export fn if_gl_depth_range(gl: ?*Gl, near: f32, far: f32) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    g.depth_near = clampf(near, 0, 1);
    g.depth_far = clampf(far, 0, 1);
}
export fn if_gl_polygon_offset(gl: ?*Gl, factor: f32, units: f32) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    g.polygon_factor = factor;
    g.polygon_units = units;
}
export fn if_gl_sample_coverage(gl: ?*Gl, value: f32, invert: bool) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    g.sample_coverage_value = clampf(value, 0, 1);
    g.sample_coverage_invert = invert;
}
export fn if_gl_pixel_storei(gl: ?*Gl, pname: c_int, param: c_int) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    switch (pname) {
        0x0CF5, 0x0CF6 => {
            if (param != 1 and param != 2 and param != 4 and param != 8) {
                setError(g, 0x0501);
                return;
            }
            if (pname == 0x0CF5) g.pack_alignment = param else g.unpack_alignment = param;
        },
        0x9240 => g.unpack_flip_y = param != 0,
        0x9241 => g.unpack_premultiply = param != 0,
        else => setError(g, 0x0500),
    }
}
export fn if_gl_get_parameter(gl: ?*Gl, pname: c_int) callconv(.c) c_int {
    const g = gl orelse return 0;
    if (!g.alive) return 0;
    return switch (pname) {
        0x0B90 => if (g.stencil_test) 1 else 0,
        0x0B71 => if (g.depth_test) 1 else 0,
        0x0BE2 => if (g.blend) 1 else 0,
        0x0B44 => if (g.cull) 1 else 0,
        0x0C11 => if (g.scissor) 1 else 0,
        0x0B92 => g.stencil_func[0],
        0x0B97 => g.stencil_ref[0],
        0x0B93 => @intCast(g.stencil_value_mask[0] & 0x7FFFFFFF),
        0x0B98 => @intCast(g.stencil_write_mask[0] & 0x7FFFFFFF),
        0x0B94 => g.stencil_sfail[0],
        0x0B95 => g.stencil_dpfail[0],
        0x0B96 => g.stencil_dppass[0],
        0x0D33 => 8192,
        0x84E8 => 8,
        0x8B4D => 16,
        0x8DFB => 16,
        0x8DFC => 16,
        0x8DFD => 16,
        0x0D3A => g.vp_w,
        0x0D3B => g.vp_h,
        0x0CF5 => g.pack_alignment,
        0x0CF6 => g.unpack_alignment,
        0x9240 => if (g.unpack_flip_y) 1 else 0,
        0x9241 => if (g.unpack_premultiply) 1 else 0,
        else => 0,
    };
}
export fn if_gl_gen_renderbuffer(gl: ?*Gl) callconv(.c) c_uint {
    const g = gl orelse return 0;
    if (!g.alive) return 0;
    glResInvalidate(g);
    if (idFreePop(&g.rb_free)) |reuse_id| {
        const rs = g.renderbuffers orelse return 0;
        rs[reuse_id - 1] = .{ .alive = true };
        return reuse_id;
    }
    if (!ensureCap(Renderbuffer, &g.renderbuffers, g.rb_len, &g.rb_cap, 16384)) return 0;
    const rs = g.renderbuffers orelse return 0;
    rs[g.rb_len] = .{ .alive = true };
    g.rb_len += 1;
    return @intCast(g.rb_len);
}
export fn if_gl_bind_renderbuffer(gl: ?*Gl, rb: c_uint) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    g.bound_rb = rb;
}
export fn if_gl_renderbuffer_storage(gl: ?*Gl, format: c_int, width: c_int, height: c_int) callconv(.c) c_int {
    const g = gl orelse return abi.ERR_INVALID;
    if (!g.alive) return abi.ERR_INVALID;
    if (width <= 0 or height <= 0 or width > 16384 or height > 16384) return abi.ERR_INVALID;
    const rb = getRb(g, g.bound_rb) orelse return abi.ERR_INVALID;
    if (@as(i64, width) * @as(i64, height) > 33554432) return abi.ERR_INVALID;
    {
        const nn = @as(usize, @intCast(width)) * @as(usize, @intCast(height));
        var old_bytes: usize = 0;
        if (rb.w > 0 and rb.h > 0) {
            const on = @as(usize, @intCast(rb.w)) * @as(usize, @intCast(rb.h));
            if (rb.depth != null) old_bytes += on * 4;
            if (rb.stencil != null) old_bytes += on;
            if (rb.pixels != null) old_bytes += on * 4;
            if (rb.fpixels != null) old_bytes += on * 16;
            if (rb.ipixels != null) old_bytes += on * 16;
        }
        const is_depth_rb = format == 0x81A5 or format == 0x81A6 or format == 0x88F0 or format == 0x8CAD or format == 0x8CAE;
        const is_stencil_rb = format == 0x8D48 or format == 0x88F0 or format == 0x8CAD or format == 0x8CAE;
        var new_bytes: usize = 0;
        if (is_depth_rb) new_bytes += nn * 4;
        if (is_stencil_rb) new_bytes += nn;
        if (!is_depth_rb and !is_stencil_rb) new_bytes += nn * (if (glTexIsInteger(format, 0) or glTexIsFloat(format, 0)) @as(usize, 16) else @as(usize, 4));
        if (!glBudgetAllows(g, new_bytes, old_bytes)) return abi.ERR_OOM;
    }
    c.free(@ptrCast(rb.depth));
    c.free(@ptrCast(rb.stencil));
    c.free(@ptrCast(rb.pixels));
    c.free(@ptrCast(rb.fpixels));
    c.free(@ptrCast(rb.ipixels));
    rb.depth = null;
    rb.stencil = null;
    rb.pixels = null;
    rb.fpixels = null;
    rb.ipixels = null;
    rb.format = format;
    rb.w = width;
    rb.h = height;
    const n = @as(usize, @intCast(width)) * @as(usize, @intCast(height));
    if (format == 0x81A5 or format == 0x81A6 or format == 0x88F0 or format == 0x8CAD or format == 0x8CAE) {
        const raw = c.malloc(n * @sizeOf(f32)) orelse return abi.ERR_OOM;
        rb.depth = @ptrCast(@alignCast(raw));
        for (0..n) |i| (rb.depth orelse unreachable)[i] = 1;
    }
    if (format == 0x8D48 or format == 0x88F0 or format == 0x8CAD or format == 0x8CAE) {
        const raw = c.calloc(n, 1) orelse return abi.ERR_OOM;
        rb.stencil = @ptrCast(raw);
    }
    if (rb.depth == null and rb.stencil == null) {
        if (glTexIsInteger(format, 0)) {
            const raw = c.calloc(n * 4, @sizeOf(u32)) orelse return abi.ERR_OOM;
            rb.ipixels = @ptrCast(@alignCast(raw));
            for (0..n) |i| (rb.ipixels orelse unreachable)[i * 4 + 3] = 1;
        } else if (glTexIsFloat(format, 0)) {
            const raw = c.calloc(n * 4, @sizeOf(f32)) orelse return abi.ERR_OOM;
            rb.fpixels = @ptrCast(@alignCast(raw));
            for (0..n) |i| (rb.fpixels orelse unreachable)[i * 4 + 3] = 1;
        } else {
            const raw = c.calloc(n, @sizeOf(u32)) orelse return abi.ERR_OOM;
            rb.pixels = @ptrCast(@alignCast(raw));
        }
    }
    return abi.OK;
}
export fn if_gl_framebuffer_renderbuffer(gl: ?*Gl, attachment: c_int, rb_id: c_uint) callconv(.c) c_int {
    const g = gl orelse return abi.ERR_INVALID;
    if (!g.alive) return abi.ERR_INVALID;
    const fb = getFb(g, g.bound_fb) orelse return abi.ERR_INVALID;
    switch (attachment) {
        0x8CE0 => {
            fb.color_rb = rb_id;
            fb.color_textures[0] = 0;
            fb.texture = 0;
            fb.cube_face = -1;
        },
        0x8D00 => fb.depth_rb = rb_id,
        0x8D20 => fb.stencil_rb = rb_id,
        0x821A => {
            fb.depth_rb = rb_id;
            fb.stencil_rb = rb_id;
        },
        else => return abi.ERR_INVALID,
    }
    return abi.OK;
}
export fn if_gl_delete_renderbuffer(gl: ?*Gl, rb_id: c_uint) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    glResInvalidate(g);
    if (getRb(g, rb_id)) |rb| {
        c.free(@ptrCast(rb.depth));
        c.free(@ptrCast(rb.stencil));
        c.free(@ptrCast(rb.pixels));
        c.free(@ptrCast(rb.fpixels));
        c.free(@ptrCast(rb.ipixels));
        rb.depth = null;
        rb.stencil = null;
        rb.pixels = null;
        rb.fpixels = null;
        rb.ipixels = null;
        rb.w = 0;
        rb.h = 0;
        rb.alive = false;
        idFreePush(&g.rb_free, rb_id);
    }
    if (g.bound_rb == rb_id) g.bound_rb = 0;
}
export fn if_gl_framebuffer_texture_cube(gl: ?*Gl, face: c_int, texture: c_uint) callconv(.c) c_int {
    const g = gl orelse return abi.ERR_INVALID;
    if (!g.alive) return abi.ERR_INVALID;
    const fb = getFb(g, g.bound_fb) orelse return abi.ERR_INVALID;
    if (face < 0x8515 or face > 0x851A) return abi.ERR_INVALID;
    fb.texture = texture;
    fb.cube_face = face - 0x8515;
    fb.color_rb = 0;
    fb.color_textures[0] = texture;
    fb.color_levels[0] = 0;
    return abi.OK;
}
export fn if_gl_check_framebuffer_status(gl: ?*Gl) callconv(.c) c_int {
    const g = gl orelse return 0x8CD6;
    if (!g.alive) return 0x8CD6;
    if (g.bound_fb == 0) return 0x8CD5;
    const fb = getFb(g, g.bound_fb) orelse return 0x8CD6;
    var tw: c_int = 0;
    var th: c_int = 0;
    var any = false;
    if (fb.color_rb != 0) {
        const rb = getRb(g, fb.color_rb) orelse return 0x8CD6;
        if ((rb.pixels == null and rb.fpixels == null and rb.ipixels == null) or rb.w <= 0 or rb.h <= 0) return 0x8CD6;
        tw = rb.w;
        th = rb.h;
        any = true;
    }
    for (0..4) |i| {
        var tid = fb.color_textures[i];
        if (tid == 0 and i == 0) tid = fb.texture;
        if (tid == 0) continue;
        const tex = getTexture(g, tid) orelse return 0x8CD6;
        var lv = TexLevel{};
        const clvl: usize = @intCast(@min(@max(fb.color_levels[i], 0), 14));
        if (fb.cube_face >= 0 and fb.cube_face < 6 and tid == fb.texture) {
            if (clvl < tex.cube_level_count) lv = tex.cube[@intCast(fb.cube_face)][clvl];
        } else if (clvl < tex.level_count) {
            lv = tex.levels[clvl];
        }
        if ((lv.pixels == null and lv.fpixels == null and lv.ipixels == null) or lv.w <= 0 or lv.h <= 0) return 0x8CD6;
        if (any and (lv.w != tw or lv.h != th)) return 0x8CD6;
        tw = lv.w;
        th = lv.h;
        any = true;
    }
    if (fb.depth_rb != 0) {
        const rb = getRb(g, fb.depth_rb) orelse return 0x8CD6;
        if ((rb.depth == null and rb.stencil == null) or rb.w <= 0 or rb.h <= 0) return 0x8CD6;
        if (any and (rb.w != tw or rb.h != th)) return 0x8CD6;
        tw = rb.w;
        th = rb.h;
        any = true;
    }
    if (fb.stencil_rb != 0) {
        const rb = getRb(g, fb.stencil_rb) orelse return 0x8CD6;
        if (rb.stencil == null or rb.w <= 0 or rb.h <= 0) return 0x8CD6;
        if (any and (rb.w != tw or rb.h != th)) return 0x8CD6;
        tw = rb.w;
        th = rb.h;
        any = true;
    }
    if (!any or tw <= 0 or th <= 0) return 0x8CD6;
    return 0x8CD5;
}
fn glReadPixelsFlip(gl: ?*Gl, x: c_int, y: c_int, w: c_int, h: c_int, out: ?[*]u8, flip_y: bool) c_int {
    const g = gl orelse return abi.ERR_INVALID;
    if (!g.alive) return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (w <= 0 or h <= 0 or w > 16384 or h > 16384) return abi.ERR_INVALID;
    if (@as(i64, w) * @as(i64, h) > 33554432) return abi.ERR_INVALID;
    const target = currentReadTarget(g);
    if (target.pixels == null and target.fpixels == null and target.ipixels == null) return abi.ERR_INVALID;
    var row: c_int = 0;
    while (row < h) : (row += 1) {
        const gl_y: i64 = if (flip_y) @as(i64, y) + (@as(i64, h) - 1 - row) else @as(i64, y) + row;
        const src_y: i64 = @as(i64, target.h) - 1 - gl_y;
        var col: c_int = 0;
        while (col < w) : (col += 1) {
            const sx: i64 = @as(i64, x) + col;
            var rgba: u32 = 0;
            if (sx >= 0 and sx < target.w and src_y >= 0 and src_y < target.h) {
                const sidx = @as(usize, @intCast(src_y)) * @as(usize, @intCast(target.w)) + @as(usize, @intCast(sx));
                if (target.ipixels) |ip| {
                    rgba = ((ip[sidx * 4] & 0xFF) << 24) | ((ip[sidx * 4 + 1] & 0xFF) << 16) | ((ip[sidx * 4 + 2] & 0xFF) << 8) | (ip[sidx * 4 + 3] & 0xFF);
                } else if (target.fpixels) |fp| {
                    var v = Value{ .n = 4 };
                    for (0..4) |ci| v.v[ci] = fp[sidx * 4 + ci];
                    rgba = pack32(v);
                } else if (target.pixels) |pixels| {
                    rgba = pixels[sidx];
                }
            }
            const idx = @as(usize, @intCast(row)) * glAlignedStride(@as(usize, @intCast(w)) * 4, g.pack_alignment) + @as(usize, @intCast(col)) * 4;
            o[idx] = @intCast((rgba >> 24) & 0xFF);
            o[idx + 1] = @intCast((rgba >> 16) & 0xFF);
            o[idx + 2] = @intCast((rgba >> 8) & 0xFF);
            o[idx + 3] = @intCast(rgba & 0xFF);
        }
    }
    return abi.OK;
}
export fn if_gl_read_pixels(gl: ?*Gl, x: c_int, y: c_int, w: c_int, h: c_int, out: ?[*]u8) callconv(.c) c_int {
    return glReadPixelsFlip(gl, x, y, w, h, out, false);
}
export fn if_gl_tex_sub_image_2d(gl: ?*Gl, target: c_int, level: c_int, xoff: c_int, yoff: c_int, width: c_int, height: c_int, format: c_int, data: ?[*]const u8) callconv(.c) c_int {
    const g = gl orelse return abi.ERR_INVALID;
    if (!g.alive) return abi.ERR_INVALID;
    const src = data orelse return abi.ERR_INVALID;
    if (level < 0 or level >= 15 or width <= 0 or height <= 0 or width > 16384 or height > 16384) return abi.ERR_INVALID;
    const is_face = target >= 0x8515 and target <= 0x851A;
    const tex = getTexture(g, if (is_face) g.bound_cube[g.active_unit] else g.bound_texture[g.active_unit]) orelse return abi.ERR_INVALID;
    const lv = if (is_face) tex.cube[@intCast(target - 0x8515)][@intCast(level)] else tex.levels[@intCast(level)];
    if (lv.pixels == null and lv.fpixels == null and lv.ipixels == null) return abi.ERR_INVALID;
    const fmt_known = switch (format) {
        0x1908, 0x8D99, 0x8058, 0x80E1, 0x1907, 0x8D98, 0x8051, 0x1906, 0x1909, 0x8D94, 0x8229, 0x190A, 0x8228, 0x822B, 0x1902, 0x8C40, 0x8C41, 0x8C42, 0x8C43 => true,
        else => false,
    };
    if (!fmt_known) return abi.ERR_INVALID;
    const is_integer = glTexIsInteger(format, format);
    const is_depth = format == 0x1902;
    const sx0: i64 = @max(0, -@as(i64, xoff));
    const sy0: i64 = @max(0, -@as(i64, yoff));
    const sx1: i64 = @min(@as(i64, width), @as(i64, lv.w) - @as(i64, xoff));
    const sy1: i64 = @min(@as(i64, height), @as(i64, lv.h) - @as(i64, yoff));
    var yy = sy0;
    while (yy < sy1) : (yy += 1) {
        const dy: usize = @intCast(@as(i64, yoff) + yy);
        const src_y: usize = if (g.unpack_flip_y) @intCast(@as(i64, height) - 1 - yy) else @intCast(yy);
        var xx = sx0;
        while (xx < sx1) : (xx += 1) {
            const dx: usize = @intCast(@as(i64, xoff) + xx);
            const up_channels = glUploadChannels(format);
            const src_stride = glAlignedStride(@as(usize, @intCast(width)) * up_channels, g.unpack_alignment);
            const i = src_y * src_stride + @as(usize, @intCast(xx)) * up_channels;
            if (lv.ipixels) |ipixels| {
                const channels = glUploadChannels(format);
                const dst = (dy * @as(usize, @intCast(lv.w)) + dx) * 4;
                for (0..4) |ch| ipixels[dst + ch] = if (ch == 3) 1 else 0;
                const signed = glTexIsSignedInteger(tex.format);
                for (0..channels) |ch| {
                    const byte = src[i + ch];
                    ipixels[dst + ch] = if (signed and byte >= 128) @bitCast(@as(i32, @intCast(byte)) - 256) else byte;
                }
                continue;
            }
            if (lv.fpixels) |fpixels| {
                const channels = glUploadChannels(format);
                const dst = (dy * @as(usize, @intCast(lv.w)) + dx) * 4;
                for (0..4) |ch| fpixels[dst + ch] = if (ch == 3) 1 else 0;
                if (format == 0x1906) {
                    fpixels[dst] = 1;
                    fpixels[dst + 1] = 1;
                    fpixels[dst + 2] = 1;
                    fpixels[dst + 3] = @as(f32, @floatFromInt(src[i])) / 255.0;
                } else if (format == 0x190A) {
                    const lum = @as(f32, @floatFromInt(src[i])) / 255.0;
                    fpixels[dst] = lum;
                    fpixels[dst + 1] = lum;
                    fpixels[dst + 2] = lum;
                    fpixels[dst + 3] = @as(f32, @floatFromInt(src[i + 1])) / 255.0;
                } else {
                    for (0..channels) |ch| {
                        const byte = src[i + ch];
                        fpixels[dst + ch] = if (is_integer) @floatFromInt(byte) else @as(f32, @floatFromInt(byte)) / 255.0;
                    }
                }
                continue;
            }
            const pixels = lv.pixels orelse return abi.ERR_INVALID;
            var packed_val = switch (format) {
                0x1908, 0x8D99, 0x8058, 0x8C42, 0x8C43 => (@as(u32, src[i]) << 24) | (@as(u32, src[i + 1]) << 16) | (@as(u32, src[i + 2]) << 8) | @as(u32, src[i + 3]),
                0x80E1 => (@as(u32, src[i + 2]) << 24) | (@as(u32, src[i + 1]) << 16) | (@as(u32, src[i]) << 8) | @as(u32, src[i + 3]),
                0x1907, 0x8D98, 0x8051, 0x8C40, 0x8C41 => (@as(u32, src[i]) << 24) | (@as(u32, src[i + 1]) << 16) | (@as(u32, src[i + 2]) << 8) | 0xFF,
                0x1906 => 0xFFFFFF00 | @as(u32, src[i]),
                0x1909, 0x8D94, 0x8229, 0x1902 => (@as(u32, src[i]) << 24) | (@as(u32, src[i]) << 16) | (@as(u32, src[i]) << 8) | 0xFF,
                0x190A => (@as(u32, src[i]) << 24) | (@as(u32, src[i]) << 16) | (@as(u32, src[i]) << 8) | @as(u32, src[i + 1]),
                0x8228, 0x822B => (@as(u32, src[i]) << 24) | (@as(u32, src[i + 1]) << 16) | 0x000000FF,
                else => 0x00000000,
            };
            if (g.unpack_premultiply and !is_integer and !is_depth) {
                const a: u32 = packed_val & 0xFF;
                const r: u32 = ((packed_val >> 24) & 0xFF) * a / 255;
                const gg2: u32 = ((packed_val >> 16) & 0xFF) * a / 255;
                const b: u32 = ((packed_val >> 8) & 0xFF) * a / 255;
                packed_val = (r << 24) | (gg2 << 16) | (b << 8) | a;
            }
            pixels[dy * @as(usize, @intCast(lv.w)) + dx] = packed_val;
        }
    }
    return abi.OK;
}
export fn if_gl_copy_tex_image_2d(gl: ?*Gl, target: c_int, level: c_int, x: c_int, y: c_int, width: c_int, height: c_int) callconv(.c) c_int {
    const g = gl orelse return abi.ERR_INVALID;
    if (!g.alive) return abi.ERR_INVALID;
    if (width <= 0 or height <= 0 or width > 16384 or height > 16384) return abi.ERR_INVALID;
    if (@as(i64, width) * @as(i64, height) > 33554432) return abi.ERR_INVALID;
    const src_target = currentReadTarget(g);
    if (src_target.pixels == null and src_target.fpixels == null and src_target.ipixels == null) return abi.ERR_INVALID;
    const n = @as(usize, @intCast(width)) * @as(usize, @intCast(height));
    if (!glBudgetAllows(g, n * 8, 0)) return abi.ERR_OOM;
    const raw = c.malloc(n * 4) orelse return abi.ERR_OOM;
    const buf: [*]u8 = @ptrCast(raw);
    defer c.free(raw);
    var yy: c_int = 0;
    while (yy < height) : (yy += 1) {
        const src_y: i64 = @as(i64, src_target.h) - 1 - (@as(i64, y) + yy);
        var xx: c_int = 0;
        while (xx < width) : (xx += 1) {
            const sx: i64 = @as(i64, x) + xx;
            var rgba: u32 = 0;
            if (sx >= 0 and sx < src_target.w and src_y >= 0 and src_y < src_target.h) {
                const sidx = @as(usize, @intCast(src_y)) * @as(usize, @intCast(src_target.w)) + @as(usize, @intCast(sx));
                if (src_target.ipixels) |ip| {
                    rgba = ((ip[sidx * 4] & 0xFF) << 24) | ((ip[sidx * 4 + 1] & 0xFF) << 16) | ((ip[sidx * 4 + 2] & 0xFF) << 8) | (ip[sidx * 4 + 3] & 0xFF);
                } else if (src_target.fpixels) |fp| {
                    var v = Value{ .n = 4 };
                    for (0..4) |ci| v.v[ci] = fp[sidx * 4 + ci];
                    rgba = pack32(v);
                } else if (src_target.pixels) |src| {
                    rgba = src[sidx];
                }
            }
            const idx = (@as(usize, @intCast(yy)) * @as(usize, @intCast(width)) + @as(usize, @intCast(xx))) * 4;
            buf[idx] = @intCast((rgba >> 24) & 0xFF);
            buf[idx + 1] = @intCast((rgba >> 16) & 0xFF);
            buf[idx + 2] = @intCast((rgba >> 8) & 0xFF);
            buf[idx + 3] = @intCast(rgba & 0xFF);
        }
    }
    const saved_flip = g.unpack_flip_y;
    const saved_premul = g.unpack_premultiply;
    const saved_unpack = g.unpack_alignment;
    g.unpack_flip_y = false;
    g.unpack_premultiply = false;
    g.unpack_alignment = 1;
    const rc = if_gl_tex_image_2d(gl, target, level, 0x1908, width, height, buf);
    g.unpack_flip_y = saved_flip;
    g.unpack_premultiply = saved_premul;
    g.unpack_alignment = saved_unpack;
    return rc;
}
export fn if_gl_uniform_2fv(gl: ?*Gl, location: c_int, v: ?[*]const f32, count: usize) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    const src = v orelse return;
    const u = uniformAt(g, location) orelse return;
    if (u.arr) |arr| {
        const nn = if (count > u.arr_len) u.arr_len else count;
        for (0..nn) |i| {
            arr[i].n = 2;
            for (0..2) |k| arr[i].v[k] = src[i * 2 + k];
        }
        return;
    }
    if (count > 0) setUniform(gl, location, .{ src[0], src[1], 0, 0 }, 2);
}
export fn if_gl_uniform_3fv(gl: ?*Gl, location: c_int, v: ?[*]const f32, count: usize) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    const src = v orelse return;
    const u = uniformAt(g, location) orelse return;
    if (u.arr) |arr| {
        const nn = if (count > u.arr_len) u.arr_len else count;
        for (0..nn) |i| {
            arr[i].n = 3;
            for (0..3) |k| arr[i].v[k] = src[i * 3 + k];
        }
        return;
    }
    if (count > 0) setUniform(gl, location, .{ src[0], src[1], src[2], 0 }, 3);
}
export fn if_gl_uniform_1iv(gl: ?*Gl, location: c_int, v: ?[*]const c_int, count: usize) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    const src = v orelse return;
    const u = uniformAt(g, location) orelse return;
    if (u.arr) |arr| {
        const nn = if (count > u.arr_len) u.arr_len else count;
        for (0..nn) |i| {
            arr[i].n = 1;
            arr[i].v[0] = @floatFromInt(src[i]);
        }
        return;
    }
    if (count > 0) if_gl_uniform_1i(g, location, src[0]);
}
export fn if_gl_vertex_attrib_1f(gl: ?*Gl, index: c_uint, x: f32) callconv(.c) void {
    if_gl_vertex_attrib_4f(gl, index, x, 0, 0, 1);
}
export fn if_gl_vertex_attrib_2f(gl: ?*Gl, index: c_uint, x: f32, y: f32) callconv(.c) void {
    if_gl_vertex_attrib_4f(gl, index, x, y, 0, 1);
}
export fn if_gl_vertex_attrib_3f(gl: ?*Gl, index: c_uint, x: f32, y: f32, z: f32) callconv(.c) void {
    if_gl_vertex_attrib_4f(gl, index, x, y, z, 1);
}
export fn if_gl_bind_attrib_location(gl: ?*Gl, program: c_uint, index: c_uint, name: ?[*:0]const u8) callconv(.c) c_int {
    const g = gl orelse return abi.ERR_INVALID;
    if (!g.alive) return abi.ERR_INVALID;
    const prog = getProgram(g, program) orelse return abi.ERR_INVALID;
    const nm = name orelse return abi.ERR_INVALID;
    if (index >= 16) return abi.ERR_INVALID;
    const slice = nm[0..c.strlen(nm)];
    for (0..prog.bind_len) |i| {
        if (nameEq(nameSlice(&prog.bind_names[i]), slice)) {
            prog.bind_locs[i] = @intCast(index);
            return abi.OK;
        }
    }
    if (prog.bind_len >= 16) return abi.ERR_INVALID;
    copyName(&prog.bind_names[prog.bind_len], slice);
    prog.bind_locs[prog.bind_len] = @intCast(index);
    prog.bind_len += 1;
    return abi.OK;
}
export fn if_gl_get_active_attrib(gl: ?*const Gl, program: c_uint, index: c_uint, name_out: ?[*]u8, cap: usize, size_out: ?*c_int, type_out: ?*c_int) callconv(.c) c_int {
    const g = gl orelse return abi.ERR_INVALID;
    if (!g.alive) return abi.ERR_INVALID;
    if (program == 0 or program > g.program_len) return abi.ERR_INVALID;
    const prog = &(g.programs orelse return abi.ERR_INVALID)[program - 1];
    if (!prog.alive or index >= prog.attrib_len) return abi.ERR_NOT_FOUND;
    const ats = prog.attribs orelse return abi.ERR_NOT_FOUND;
    const at = ats[index];
    if (name_out) |o| {
        if (cap > 0) _ = c.snprintf(o, cap, "%s", @as([*:0]const u8, @ptrCast(&at.name)));
    }
    if (size_out) |p| p.* = 1;
    if (type_out) |p| p.* = if (at.mat_n > 0) 0x8B5C else switch (at.n) {
        1 => 0x1406,
        2 => 0x8B50,
        3 => 0x8B51,
        else => 0x8B52,
    };
    return abi.OK;
}
export fn if_gl_get_active_uniform(gl: ?*const Gl, program: c_uint, index: c_uint, name_out: ?[*]u8, cap: usize, size_out: ?*c_int, type_out: ?*c_int) callconv(.c) c_int {
    const g = gl orelse return abi.ERR_INVALID;
    if (!g.alive) return abi.ERR_INVALID;
    if (program == 0 or program > g.program_len) return abi.ERR_INVALID;
    const prog = &(g.programs orelse return abi.ERR_INVALID)[program - 1];
    if (!prog.alive or index >= prog.uniform_len) return abi.ERR_NOT_FOUND;
    const us = prog.uniforms orelse return abi.ERR_NOT_FOUND;
    const un = us[index];
    if (name_out) |o| {
        if (cap > 0) _ = c.snprintf(o, cap, "%s", @as([*:0]const u8, @ptrCast(&un.name)));
    }
    if (size_out) |p| p.* = if (un.arr_len > 0) @intCast(un.arr_len) else 1;
    if (type_out) |p| p.* = if (un.value.sampler) 0x8B5E else if (un.value.mat_n > 0) 0x8B5C else switch (un.value.n) {
        1 => 0x1406,
        2 => 0x8B50,
        3 => 0x8B51,
        else => 0x8B52,
    };
    return abi.OK;
}
const GpuBuffer = struct { alive: bool = false, data: ?[*]u8 = null, len: usize = 0, usage: c_int = 0 };
const GpuTexture = struct {
    alive: bool = false,
    w: c_int = 0,
    h: c_int = 0,
    format: c_int = 0,
    pixels: ?[*]u32 = null,
    fpixels: ?[*]f32 = null,
    ipixels: ?[*]u32 = null,
    depth: ?[*]f32 = null,
    stencil: ?[*]u8 = null,
    usage: c_int = 0,
    mip_levels: c_int = 1,
    layers: c_int = 1,
    layer_pixels: ?[*]u32 = null,
    layer_fpixels: ?[*]f32 = null,
    layer_ipixels: ?[*]u32 = null,
    layer_alloc: c_int = 1,
    mip_pixels: [16]?[*]u32 = @splat(null),
    mip_fpixels: [16]?[*]f32 = @splat(null),
    mip_ipixels: [16]?[*]u32 = @splat(null),
    mip_dirty: bool = false,
    mip_manual: bool = false,
    sample_count: c_int = 1,
    msaa_pixels: ?[*]u32 = null,
    msaa_fpixels: ?[*]f32 = null,
    msaa_ipixels: ?[*]u32 = null,
    msaa_depth: ?[*]f32 = null,
    msaa_stencil: ?[*]u8 = null,
    msaa_ready: bool = false,
};
const GpuSampler = struct { alive: bool = false, mag: c_int = 1, min: c_int = 1, wrap_u: c_int = 0, wrap_v: c_int = 0, mipmap: c_int = 1, lod_min: f32 = 0, lod_max: f32 = 32, max_anisotropy: c_int = 1 };
const GpuShader = struct { alive: bool = false, source: ?[*:0]u8 = null, source_len: usize = 0 };
const GpuAttr = struct { location: c_int = 0, offset: usize = 0, format: c_int = 0, slot: c_int = 0 };
const GpuPipeline = struct {
    alive: bool = false,
    shader: c_uint = 0,
    compute: bool = false,
    stride: usize = 0,
    attrs: [8]GpuAttr = @splat(.{}),
    attr_len: usize = 0,
    topology: c_int = 4,
    blend: bool = false,
    blend_src: c_int = 1,
    blend_dst: c_int = 0,
    depth_test: bool = false,
    depth_write: bool = true,
    depth_func: c_int = 0x0201,
    stencil_test: bool = false,
    stencil_func: c_int = 0x0207,
    stencil_ref: c_int = 0,
    stencil_pass: c_int = 0x1E00,
    stencil_fail: c_int = 0x1E00,
    cull: c_int = 0,
    front_ccw: bool = true,
    color_mask: c_int = 15,
    slot_strides: [8]usize = @splat(0),
    slot_instance: [8]bool = @splat(false),
    blend_src_a: c_int = 1,
    blend_dst_a: c_int = 0,
    blend_op: c_int = 0x8006,
    blend_op_a: c_int = 0x8006,
    depth_bias: f32 = 0,
    alpha_to_coverage: bool = false,
    sample_count: c_int = 1,
};
const GpuBindEntry = struct { binding: c_int = 0, buffer: c_uint = 0, texture: c_uint = 0, sampler: c_uint = 0, offset: usize = 0, size: usize = 0 };
const GpuBindGroup = struct { alive: bool = false, entries: [16]GpuBindEntry = @splat(.{}), len: usize = 0 };
const GpuBundleCmd = struct { kind: c_int = 0, a: c_int = 0, b: c_int = 0, cc: c_int = 0, d: c_int = 0, e: usize = 0, f: c_uint = 0 };
const GpuBundle = struct { alive: bool = false, finished: bool = false, cmds: ?[*]GpuBundleCmd = null, len: usize = 0, cap: usize = 0 };
const GpuDevice = struct {
    w: c_int = 0,
    h: c_int = 0,
    pixels: ?[*]u32 = null,
    depth: ?[*]f32 = null,
    stencil: ?[*]u8 = null,
    buffers: ?[*]GpuBuffer = null,
    buffer_len: usize = 0,
    buffer_cap: usize = 0,
    textures: ?[*]GpuTexture = null,
    texture_len: usize = 0,
    texture_cap: usize = 0,
    samplers: ?[*]GpuSampler = null,
    sampler_len: usize = 0,
    sampler_cap: usize = 0,
    shaders: ?[*]GpuShader = null,
    shader_len: usize = 0,
    shader_cap: usize = 0,
    pipelines: ?[*]GpuPipeline = null,
    pipeline_len: usize = 0,
    pipeline_cap: usize = 0,
    bind_groups: ?[*]GpuBindGroup = null,
    bind_len: usize = 0,
    bind_cap: usize = 0,
    bundles: ?[*]GpuBundle = null,
    bundle_len: usize = 0,
    bundle_cap: usize = 0,
    pass_active: bool = false,
    pass_texture: c_uint = 0,
    pass_depth_texture: c_uint = 0,
    pass_resolve_texture: c_uint = 0,
    msaa_pixels: ?[*]u32 = null,
    msaa_depth: ?[*]f32 = null,
    msaa_stencil: ?[*]u8 = null,
    msaa_w: c_int = 0,
    msaa_h: c_int = 0,
    msaa_count: c_int = 0,
    msaa_ready: bool = false,
    cur_coverage_mask: u32 = 0xF,
    cur_uv_dx: [2]f32 = .{ 0, 0 },
    cur_uv_dy: [2]f32 = .{ 0, 0 },
    cur_pipeline: c_uint = 0,
    cur_bind: c_uint = 0,
    vertex_buffers: [8]c_uint = @splat(0),
    vertex_offsets: [8]usize = @splat(0),
    index_buffer: c_uint = 0,
    index_offset: usize = 0,
    index_format: c_int = 0,
    vp_x: f32 = 0,
    vp_y: f32 = 0,
    vp_w: f32 = 0,
    vp_h: f32 = 0,
    vp_min_depth: f32 = 0,
    vp_max_depth: f32 = 1,
    sc_x: c_int = 0,
    sc_y: c_int = 0,
    sc_w: c_int = 0,
    sc_h: c_int = 0,
    has_scissor: bool = false,
    stencil_ref: c_int = 0,
    blend_constant: [4]f32 = .{ 0, 0, 0, 0 },
    err_code: c_int = 0,
    draw_error: c_int = 0,
    res_bytes: u64 = 0,
    res_valid: bool = false,
    res_calls: usize = 0,
    buffer_free: IdFreeList = .{},
    texture_free: IdFreeList = .{},
    sampler_free: IdFreeList = .{},
    shader_free: IdFreeList = .{},
    pipeline_free: IdFreeList = .{},
    bind_free: IdFreeList = .{},
    bundle_free: IdFreeList = .{},
    alive: bool = false,
};
var gpu_quarantine: [32]?*GpuDevice = @splat(null);
var gpu_quarantine_next: usize = 0;
fn gpuBuffer(dev: *GpuDevice, id: c_uint) ?*GpuBuffer {
    if (id == 0 or id > dev.buffer_len) return null;
    const b = &(dev.buffers orelse return null)[id - 1];
    if (!b.alive) return null;
    return b;
}
fn gpuTexture(dev: *GpuDevice, id: c_uint) ?*GpuTexture {
    if (id == 0 or id > dev.texture_len) return null;
    const t = &(dev.textures orelse return null)[id - 1];
    if (!t.alive) return null;
    return t;
}
fn gpuShader(dev: *GpuDevice, id: c_uint) ?*GpuShader {
    if (id == 0 or id > dev.shader_len) return null;
    const s = &(dev.shaders orelse return null)[id - 1];
    if (!s.alive) return null;
    return s;
}
fn gpuPipeline(dev: *GpuDevice, id: c_uint) ?*GpuPipeline {
    if (id == 0 or id > dev.pipeline_len) return null;
    const p = &(dev.pipelines orelse return null)[id - 1];
    if (!p.alive) return null;
    return p;
}
fn gpuBind(dev: *GpuDevice, id: c_uint) ?*GpuBindGroup {
    if (id == 0 or id > dev.bind_len) return null;
    const b = &(dev.bind_groups orelse return null)[id - 1];
    if (!b.alive) return null;
    return b;
}
fn gpuSampler(dev: *GpuDevice, id: c_uint) ?*GpuSampler {
    if (id == 0 or id > dev.sampler_len) return null;
    const s = &(dev.samplers orelse return null)[id - 1];
    if (!s.alive) return null;
    return s;
}
export fn if_gpu_new(width: c_int, height: c_int) callconv(.c) ?*GpuDevice {
    if (width <= 0 or height <= 0 or width > 16384 or height > 16384) return null;
    if (@as(i64, width) * @as(i64, height) > 33554432) return null;
    const dev = abi.create(GpuDevice) orelse return null;
    dev.* = .{};
    dev.w = width;
    dev.h = height;
    dev.vp_w = @floatFromInt(width);
    dev.vp_h = @floatFromInt(height);
    const n = @as(usize, @intCast(width)) * @as(usize, @intCast(height));
    const raw = c.calloc(n, @sizeOf(u32)) orelse {
        abi.destroy(dev);
        return null;
    };
    dev.pixels = @ptrCast(@alignCast(raw));
    const draw = c.malloc(n * @sizeOf(f32)) orelse {
        c.free(raw);
        abi.destroy(dev);
        return null;
    };
    dev.depth = @ptrCast(@alignCast(draw));
    for (0..n) |i| (dev.depth orelse unreachable)[i] = 1;
    const sraw = c.calloc(n, 1) orelse {
        c.free(raw);
        c.free(draw);
        abi.destroy(dev);
        return null;
    };
    dev.stencil = @ptrCast(sraw);
    dev.alive = true;
    return dev;
}
export fn if_gpu_destroy(dev_in: ?*GpuDevice) callconv(.c) void {
    const dev = dev_in orelse return;
    if (!dev.alive) return;
    dev.alive = false;
    if (dev.buffers) |bs| {
        for (0..dev.buffer_len) |i| c.free(@ptrCast(bs[i].data));
        c.free(@ptrCast(bs));
    }
    if (dev.textures) |ts| {
        for (0..dev.texture_len) |i| {
            c.free(@ptrCast(ts[i].fpixels));
            c.free(@ptrCast(ts[i].ipixels));
            c.free(@ptrCast(ts[i].pixels));
            c.free(@ptrCast(ts[i].depth));
            c.free(@ptrCast(ts[i].stencil));
            for (0..16) |lvl| {
                c.free(@ptrCast(ts[i].mip_pixels[lvl]));
                c.free(@ptrCast(ts[i].mip_fpixels[lvl]));
                c.free(@ptrCast(ts[i].mip_ipixels[lvl]));
            }
            c.free(@ptrCast(ts[i].layer_pixels));
            c.free(@ptrCast(ts[i].layer_fpixels));
            c.free(@ptrCast(ts[i].layer_ipixels));
            c.free(@ptrCast(ts[i].msaa_pixels));
            c.free(@ptrCast(ts[i].msaa_fpixels));
            c.free(@ptrCast(ts[i].msaa_ipixels));
            c.free(@ptrCast(ts[i].msaa_depth));
            c.free(@ptrCast(ts[i].msaa_stencil));
        }
        c.free(@ptrCast(ts));
    }
    if (dev.bundles) |bs| {
        for (0..dev.bundle_len) |i| c.free(@ptrCast(bs[i].cmds));
        c.free(@ptrCast(bs));
    }
    c.free(@ptrCast(dev.samplers));
    if (dev.shaders) |ss| {
        for (0..dev.shader_len) |i| c.free(@ptrCast(ss[i].source));
        c.free(@ptrCast(ss));
    }
    c.free(@ptrCast(dev.pipelines));
    c.free(@ptrCast(dev.bind_groups));
    c.free(@ptrCast(dev.msaa_pixels));
    c.free(@ptrCast(dev.msaa_depth));
    c.free(@ptrCast(dev.msaa_stencil));
    idFreeDestroy(&dev.buffer_free);
    idFreeDestroy(&dev.texture_free);
    idFreeDestroy(&dev.sampler_free);
    idFreeDestroy(&dev.shader_free);
    idFreeDestroy(&dev.pipeline_free);
    idFreeDestroy(&dev.bind_free);
    idFreeDestroy(&dev.bundle_free);
    c.free(@ptrCast(dev.pixels));
    c.free(@ptrCast(dev.depth));
    c.free(@ptrCast(dev.stencil));
    dev.pixels = null;
    dev.depth = null;
    dev.stencil = null;
    dev.w = 0;
    dev.h = 0;
    dev.buffers = null;
    dev.buffer_len = 0;
    dev.buffer_cap = 0;
    dev.textures = null;
    dev.texture_len = 0;
    dev.texture_cap = 0;
    dev.samplers = null;
    dev.sampler_len = 0;
    dev.sampler_cap = 0;
    dev.shaders = null;
    dev.shader_len = 0;
    dev.shader_cap = 0;
    dev.pipelines = null;
    dev.pipeline_len = 0;
    dev.pipeline_cap = 0;
    dev.bind_groups = null;
    dev.bind_len = 0;
    dev.bind_cap = 0;
    dev.bundles = null;
    dev.bundle_len = 0;
    dev.bundle_cap = 0;
    dev.msaa_pixels = null;
    dev.msaa_depth = null;
    dev.msaa_stencil = null;
    dev.msaa_ready = false;
    dev.pass_active = false;
    dev.cur_pipeline = 0;
    dev.cur_bind = 0;
    dev.res_valid = false;
    if (gpu_quarantine[gpu_quarantine_next]) |old| abi.destroy(old);
    gpu_quarantine[gpu_quarantine_next] = dev;
    gpu_quarantine_next = (gpu_quarantine_next + 1) % gpu_quarantine.len;
}
export fn if_gpu_pixels(dev: ?*const GpuDevice) callconv(.c) ?[*]const u32 {
    const d = dev orelse return null;
    if (!d.alive) return null;
    return d.pixels;
}
export fn if_gpu_read_pixel(dev: ?*const GpuDevice, x: c_int, y: c_int) callconv(.c) u32 {
    const d = dev orelse return 0;
    if (!d.alive) return 0;
    if (x < 0 or y < 0 or x >= d.w or y >= d.h) return 0;
    const px = d.pixels orelse return 0;
    return px[@as(usize, @intCast(y)) * @as(usize, @intCast(d.w)) + @as(usize, @intCast(x))];
}
export fn if_gpu_resize(dev: ?*GpuDevice, width: c_int, height: c_int) callconv(.c) c_int {
    const d = dev orelse return abi.ERR_INVALID;
    if (!d.alive) return abi.ERR_INVALID;
    gpuResInvalidate(d);
    if (width <= 0 or height <= 0 or width > 16384 or height > 16384) return abi.ERR_INVALID;
    if (@as(i64, width) * @as(i64, height) > 33554432) return abi.ERR_INVALID;
    const n = @as(usize, @intCast(width)) * @as(usize, @intCast(height));
    const raw = c.calloc(n, @sizeOf(u32)) orelse return abi.ERR_OOM;
    const draw = c.malloc(n * @sizeOf(f32)) orelse {
        c.free(raw);
        return abi.ERR_OOM;
    };
    const sraw = c.calloc(n, 1) orelse {
        c.free(raw);
        c.free(draw);
        return abi.ERR_OOM;
    };
    c.free(@ptrCast(d.pixels));
    c.free(@ptrCast(d.depth));
    c.free(@ptrCast(d.stencil));
    c.free(@ptrCast(d.msaa_pixels));
    c.free(@ptrCast(d.msaa_depth));
    c.free(@ptrCast(d.msaa_stencil));
    d.msaa_pixels = null;
    d.msaa_depth = null;
    d.msaa_stencil = null;
    d.msaa_w = 0;
    d.msaa_h = 0;
    d.msaa_count = 0;
    d.msaa_ready = false;
    d.pixels = @ptrCast(@alignCast(raw));
    d.depth = @ptrCast(@alignCast(draw));
    for (0..n) |i| (d.depth orelse unreachable)[i] = 1;
    d.stencil = @ptrCast(sraw);
    d.w = width;
    d.h = height;
    d.vp_w = @floatFromInt(width);
    d.vp_h = @floatFromInt(height);
    return abi.OK;
}
fn gpuResInvalidate(d: *GpuDevice) void {
    d.res_valid = false;
    d.res_calls = 0;
}
fn gpuResourceBytes(d: *GpuDevice) usize {
    if (d.res_valid) {
        d.res_calls += 1;
        if (d.res_calls <= 1024) return @intCast(@min(d.res_bytes, 1073741824));
        d.res_valid = false;
        d.res_calls = 0;
    }
    var total: u64 = 0;
    if (d.w > 0 and d.h > 0) {
        const n = @as(u64, @intCast(d.w)) * @as(u64, @intCast(d.h));
        if (d.pixels != null) total += n * 4;
        if (d.depth != null) total += n * 4;
        if (d.stencil != null) total += n;
    }
    if (d.msaa_w > 0 and d.msaa_h > 0 and d.msaa_count > 0) {
        const n = @as(u64, @intCast(d.msaa_w)) * @as(u64, @intCast(d.msaa_h)) * @as(u64, @intCast(d.msaa_count));
        if (d.msaa_pixels != null) total += n * 4;
        if (d.msaa_depth != null) total += n * 4;
        if (d.msaa_stencil != null) total += n;
    }
    if (total > 1073741824) { d.res_valid = false; d.res_calls = 0; return 1073741824; }
    if (d.buffers) |bs| {
        for (0..d.buffer_len) |i| {
            if (bs[i].alive) total += @min(@as(u64, @intCast(bs[i].len)), 1073741824);
            if (total > 1073741824) { d.res_valid = false; d.res_calls = 0; return 1073741824; }
        }
    }
    if (d.textures) |ts| {
        for (0..d.texture_len) |i| {
            if (!ts[i].alive or ts[i].w <= 0 or ts[i].h <= 0) continue;
            const n = @as(u64, @intCast(ts[i].w)) * @as(u64, @intCast(ts[i].h));
            if (ts[i].pixels != null) total += n * 4;
            if (ts[i].fpixels != null or ts[i].ipixels != null) total += n * 16;
            if (ts[i].layer_pixels != null and ts[i].layer_alloc > 1) total += n * @as(u64, @intCast(ts[i].layer_alloc - 1)) * 4;
            if ((ts[i].layer_fpixels != null or ts[i].layer_ipixels != null) and ts[i].layer_alloc > 1) total += n * @as(u64, @intCast(ts[i].layer_alloc - 1)) * 16;
            if (ts[i].depth != null) total += n * 4;
            if (ts[i].stencil != null) total += n;
            for (1..16) |lvl| {
                if (ts[i].mip_pixels[lvl] != null) {
                    const mw = gpuMipDim(ts[i].w, @intCast(lvl));
                    const mh = gpuMipDim(ts[i].h, @intCast(lvl));
                    total += @as(u64, @intCast(mw)) * @as(u64, @intCast(mh)) * 4;
                }
                if (ts[i].mip_fpixels[lvl] != null or ts[i].mip_ipixels[lvl] != null) {
                    const mw = gpuMipDim(ts[i].w, @intCast(lvl));
                    const mh = gpuMipDim(ts[i].h, @intCast(lvl));
                    total += @as(u64, @intCast(mw)) * @as(u64, @intCast(mh)) * 16;
                }
            }
            const samples: u64 = if (ts[i].sample_count > 1) @intCast(ts[i].sample_count) else 1;
            if (ts[i].msaa_pixels != null) total += n * samples * 4;
            if (ts[i].msaa_fpixels != null or ts[i].msaa_ipixels != null) total += n * samples * 16;
            if (ts[i].msaa_depth != null) total += n * samples * 4;
            if (ts[i].msaa_stencil != null) total += n * samples;
            if (total > 1073741824) { d.res_valid = false; d.res_calls = 0; return 1073741824; }
        }
    }
    if (d.shaders) |ss| {
        for (0..d.shader_len) |i| {
            if (!ss[i].alive) continue;
            if (ss[i].source != null) total += @min(@as(u64, @intCast(ss[i].source_len)), 16777216);
            if (total > 1073741824) { d.res_valid = false; d.res_calls = 0; return 1073741824; }
        }
    }
    if (d.bundles) |bs| {
        for (0..d.bundle_len) |i| {
            if (bs[i].alive and bs[i].cmds != null) total += @as(u64, @intCast(bs[i].cap)) * @sizeOf(GpuBundleCmd);
            if (total > 1073741824) { d.res_valid = false; d.res_calls = 0; return 1073741824; }
        }
    }
    total += @as(u64, @intCast(d.buffer_free.cap + d.texture_free.cap + d.sampler_free.cap + d.shader_free.cap + d.pipeline_free.cap + d.bind_free.cap + d.bundle_free.cap)) * @sizeOf(c_uint) + @as(u64, @intCast(d.buffer_cap)) * @sizeOf(GpuBuffer) + @as(u64, @intCast(d.texture_cap)) * @sizeOf(GpuTexture) + @as(u64, @intCast(d.sampler_cap)) * @sizeOf(GpuSampler) + @as(u64, @intCast(d.shader_cap)) * @sizeOf(GpuShader) + @as(u64, @intCast(d.pipeline_cap)) * @sizeOf(GpuPipeline) + @as(u64, @intCast(d.bind_cap)) * @sizeOf(GpuBindGroup) + @as(u64, @intCast(d.bundle_cap)) * @sizeOf(GpuBundle);
    if (total > 1073741824) { d.res_valid = false; d.res_calls = 0; return 1073741824; }
    d.res_bytes = total;
    d.res_valid = true;
    d.res_calls = 0;
    return @intCast(d.res_bytes);
}
fn gpuBudgetAllows(d: *GpuDevice, add: usize) bool {
    if (add > 536870912) return false;
    const cur = gpuResourceBytes(d);
    if (cur > 536870912 - add) return false;
    d.res_valid = false;
    d.res_calls = 0;
    return true;
}

fn gpuTexelBytes(format: c_int) usize {
    return switch (format) {
        0x8229, 0x8F94, 0x8232, 0x8231, 0x8D48 => 1,
        0x8234, 0x8233, 0x822D, 0x822B, 0x8F95, 0x8238, 0x8237, 0x81A5 => 2,
        0x823C, 0x823B, 0x8230, 0x8D76, 0x8D88, 0x881A, 0x8CAD => 8,
        0x8D70, 0x8D82, 0x8814 => 16,
        else => 4,
    };
}
fn gpuTexelChannels(format: c_int) usize {
    return switch (format) {
        0x8229, 0x8F94, 0x8232, 0x8231, 0x8234, 0x8233, 0x822D, 0x8236, 0x8235, 0x822E, 0x81A5, 0x88F0, 0x6F02, 0x8CAC, 0x8CAD, 0x8D48 => 1,
        0x822B, 0x8F95, 0x8238, 0x8237, 0x823A, 0x8239, 0x822F, 0x823C, 0x823B, 0x8230 => 2,
        else => 4,
    };
}
fn gpuChanBytes(format: c_int) usize {
    const ch = gpuTexelChannels(format);
    const tb = gpuTexelBytes(format);
    if (format == 0x8CAD) return 4;
    return if (ch == 0) 4 else tb / ch;
}
fn gpuIsDepthFormat(format: c_int) bool {
    return format == 0x81A5 or format == 0x88F0 or format == 0x6F02 or format == 0x8CAC or format == 0x8CAD;
}
fn gpuDecodeChan(format: c_int, src: [*]const u8) f32 {
    const cb = gpuChanBytes(format);
    if (cb == 1) {
        if (format == 0x8F94 or format == 0x8F95 or format == 0x8F97) {
            const v: i8 = @bitCast(src[0]);
            return clampf(@as(f32, @floatFromInt(v)) / 127.0 * 0.5 + 0.5, 0, 1);
        }
        if (format == 0x8231 or format == 0x8237 or format == 0x8D8E) {
            const v: i8 = @bitCast(src[0]);
            return if (v < 0) 0 else @as(f32, @floatFromInt(v)) / 255.0;
        }
        return @as(f32, @floatFromInt(src[0])) / 255.0;
    }
    if (cb == 2) {
        const bits: u16 = @as(u16, src[0]) | (@as(u16, src[1]) << 8);
        if (format == 0x822D or format == 0x822F or format == 0x881A) return clampf(glHalfToFloat(bits), 0, 1);
        if (format == 0x8233 or format == 0x8239 or format == 0x8D88) {
            const v: i16 = @bitCast(bits);
            return if (v < 0) 0 else @as(f32, @floatFromInt(v)) / 65535.0;
        }
        return @as(f32, @floatFromInt(bits)) / 65535.0;
    }
    const bits: u32 = @as(u32, src[0]) | (@as(u32, src[1]) << 8) | (@as(u32, src[2]) << 16) | (@as(u32, src[3]) << 24);
    if (format == 0x822E or format == 0x8230 or format == 0x8814 or format == 0x8CAC or format == 0x8CAD) {
        return clampf(@as(f32, @bitCast(bits)), 0, 1);
    }
    if (format == 0x8235 or format == 0x823B or format == 0x8D82) {
        const v: i32 = @bitCast(bits);
        return if (v < 0) 0 else @as(f32, @floatFromInt(v)) / 4294967295.0;
    }
    if (format == 0x88F0 or format == 0x6F02) return @as(f32, @floatFromInt(bits >> 8)) / 16777215.0;
    return @as(f32, @floatFromInt(bits)) / 4294967295.0;
}
fn gpuDecodeTexel(format: c_int, src: [*]const u8) u32 {
    if (format == 0x80E1 or format == 0x6F01) {
        return (@as(u32, src[2]) << 24) | (@as(u32, src[1]) << 16) | (@as(u32, src[0]) << 8) | @as(u32, src[3]);
    }
    const ch = gpuTexelChannels(format);
    const cb = gpuChanBytes(format);
    var vals = [4]f32{ 0, 0, 0, 1 };
    for (0..ch) |ci| vals[ci] = gpuDecodeChan(format, src + ci * cb);
    var out: u32 = 0;
    for (0..4) |ci| {
        const b: u32 = @intFromFloat(@round(clampf(vals[ci], 0, 1) * 255.0));
        out |= b << @intCast((3 - ci) * 8);
    }
    return out;
}
fn gpuEncodeChan(format: c_int, v: f32, dst: [*]u8) void {
    const cb = gpuChanBytes(format);
    const cv = clampf(v, 0, 1);
    if (cb == 1) {
        if (format == 0x8F94 or format == 0x8F95 or format == 0x8F97) {
            dst[0] = @bitCast(@as(i8, @intFromFloat(@round((cv * 2.0 - 1.0) * 127.0))));
        } else {
            dst[0] = @intFromFloat(@round(cv * 255.0));
        }
        return;
    }
    if (cb == 2) {
        const bits: u16 = if (format == 0x822D or format == 0x822F or format == 0x881A) glFloatToHalf(cv) else @intFromFloat(@round(cv * 65535.0));
        dst[0] = @intCast(bits & 0xFF);
        dst[1] = @intCast(bits >> 8);
        return;
    }
    var bits: u32 = 0;
    if (format == 0x822E or format == 0x8230 or format == 0x8814 or format == 0x8CAC or format == 0x8CAD) {
        bits = @bitCast(cv);
    } else if (format == 0x88F0 or format == 0x6F02) {
        bits = @as(u32, @intFromFloat(@round(cv * 16777215.0))) << 8;
    } else {
        bits = @intFromFloat(@round(cv * 4294967295.0));
    }
    dst[0] = @intCast(bits & 0xFF);
    dst[1] = @intCast((bits >> 8) & 0xFF);
    dst[2] = @intCast((bits >> 16) & 0xFF);
    dst[3] = @intCast((bits >> 24) & 0xFF);
}
fn gpuEncodeTexel(format: c_int, packed_col: u32, dst: [*]u8) void {
    if (format == 0x80E1 or format == 0x6F01) {
        dst[0] = @intCast((packed_col >> 8) & 0xFF);
        dst[1] = @intCast((packed_col >> 16) & 0xFF);
        dst[2] = @intCast((packed_col >> 24) & 0xFF);
        dst[3] = @intCast(packed_col & 0xFF);
        return;
    }
    const ch = gpuTexelChannels(format);
    const cb = gpuChanBytes(format);
    for (0..ch) |ci| {
        const b: u32 = (packed_col >> @intCast((3 - ci) * 8)) & 0xFF;
        gpuEncodeChan(format, @as(f32, @floatFromInt(b)) / 255.0, dst + ci * cb);
    }
    if (format == 0x8CAD) {
        dst[4] = 0;
        dst[5] = 0;
        dst[6] = 0;
        dst[7] = 0;
    }
}
fn gpuIsIntegerFormat(format: c_int) bool {
    return switch (format) {
        0x8232, 0x8231, 0x8234, 0x8233, 0x8238, 0x8237, 0x8236, 0x8235, 0x823A, 0x8239, 0x8D7C, 0x8D8E, 0x8D76, 0x8D88, 0x8D70, 0x8D82, 0x906F => true,
        else => false,
    };
}
fn gpuIsSignedFormat(format: c_int) bool {
    return switch (format) {
        0x8231, 0x8233, 0x8237, 0x8235, 0x8239, 0x8D8E, 0x8D88, 0x8D82 => true,
        else => false,
    };
}
fn gpuIsFloatFormat(format: c_int) bool {
    return switch (format) {
        0x822D, 0x822E, 0x822F, 0x8230, 0x881A, 0x8814, 0x8C3D, 0x8C3A => true,
        else => false,
    };
}
fn gpuIsSnormFormat(format: c_int) bool {
    return format == 0x8F94 or format == 0x8F95 or format == 0x8F97;
}
fn gpuNeedsWide(format: c_int) bool {
    if (gpuIsDepthFormat(format) or format == 0x8D48) return false;
    return gpuIsIntegerFormat(format) or gpuIsFloatFormat(format) or gpuIsSnormFormat(format) or format == 0x8059;
}
fn gpuHasWide(t: *const GpuTexture) bool {
    return t.fpixels != null or t.ipixels != null;
}
fn gpuDropMipWide(t: *GpuTexture) void {
    for (0..16) |lvl| {
        c.free(@ptrCast(t.mip_fpixels[lvl]));
        c.free(@ptrCast(t.mip_ipixels[lvl]));
        t.mip_fpixels[lvl] = null;
        t.mip_ipixels[lvl] = null;
    }
}
fn gpuDropLayerWide(t: *GpuTexture) void {
    c.free(@ptrCast(t.layer_fpixels));
    c.free(@ptrCast(t.layer_ipixels));
    t.layer_fpixels = null;
    t.layer_ipixels = null;
}
fn gpuDropMsaaWide(t: *GpuTexture) void {
    c.free(@ptrCast(t.msaa_fpixels));
    c.free(@ptrCast(t.msaa_ipixels));
    t.msaa_fpixels = null;
    t.msaa_ipixels = null;
}
fn gpuWideWriteValue(format: c_int, fp: ?[*]f32, ip: ?[*]u32, idx: usize, value: Value, mask: [4]bool) void {
    const ch = gpuTexelChannels(format);
    if (ip) |p| {
        for (0..4) |ci| {
            if (ci >= ch or !mask[ci]) continue;
            p[idx * 4 + ci] = if (value.has_u) value.u[ci] else @bitCast(@as(i32, @intFromFloat(@round(clampf(value.v[ci], -2147483648.0, 2147483647.0)))));
        }
        return;
    }
    if (fp) |p| {
        for (0..4) |ci| {
            if (ci >= ch or !mask[ci]) continue;
            var v = value.v[ci];
            if (!(v == v)) v = 0;
            if (gpuIsSnormFormat(format)) v = clampf(v, -1, 1);
            if (format == 0x8059) v = clampf(v, 0, 1);
            p[idx * 4 + ci] = v;
        }
    }
}
fn gpuBlendWideValue(pipe: *GpuPipeline, dev: *GpuDevice, format: c_int, src: Value, dst: Value) Value {
    if (gpuIsIntegerFormat(format) or !pipe.blend) return src;
    var out = src;
    for (0..4) |i| {
        const sf = blendFactorChanC(if (i == 3) pipe.blend_src_a else pipe.blend_src, src, dst, i, dev.blend_constant);
        const df = blendFactorChanC(if (i == 3) pipe.blend_dst_a else pipe.blend_dst, src, dst, i, dev.blend_constant);
        const eq = if (i == 3) pipe.blend_op_a else pipe.blend_op;
        out.v[i] = switch (eq) {
            0x800A => src.v[i] * sf - dst.v[i] * df,
            0x800B => dst.v[i] * df - src.v[i] * sf,
            0x8007 => if (src.v[i] < dst.v[i]) src.v[i] else dst.v[i],
            0x8008 => if (src.v[i] > dst.v[i]) src.v[i] else dst.v[i],
            else => src.v[i] * sf + dst.v[i] * df,
        };
    }
    return out;
}
fn gpuDropWide(t: *GpuTexture) void {
    c.free(@ptrCast(t.fpixels));
    c.free(@ptrCast(t.ipixels));
    t.fpixels = null;
    t.ipixels = null;
    gpuDropMipWide(t);
    gpuDropLayerWide(t);
}
fn gpuAlphaDefault(format: c_int) bool {
    return gpuTexelChannels(format) < 4 or format == 0x8C3D or format == 0x8C3A;
}
fn gpuSeedWide(format: c_int, fp: ?[*]f32, ip: ?[*]u32, packed_px: ?[*]const u32, n: usize) void {
    const ch = gpuTexelChannels(format);
    if (ip) |p| {
        for (0..n) |i| {
            for (0..4) |k| p[i * 4 + k] = if (k == 3 and gpuAlphaDefault(format)) 1 else 0;
            if (packed_px) |px| {
                const col = px[i];
                if (ch > 0) p[i * 4 + 0] = (col >> 24) & 0xFF;
                if (ch > 1) p[i * 4 + 1] = (col >> 16) & 0xFF;
                if (ch > 2) p[i * 4 + 2] = (col >> 8) & 0xFF;
                if (ch > 3 and !gpuAlphaDefault(format)) p[i * 4 + 3] = col & 0xFF;
            }
        }
    }
    if (fp) |p| {
        for (0..n) |i| {
            for (0..4) |k| p[i * 4 + k] = if (k == 3 and gpuAlphaDefault(format)) 1 else 0;
            if (packed_px) |px| {
                const col = unpack32(px[i]);
                if (ch > 0) p[i * 4 + 0] = col.v[0];
                if (ch > 1) p[i * 4 + 1] = col.v[1];
                if (ch > 2) p[i * 4 + 2] = col.v[2];
                if (ch > 3 and !gpuAlphaDefault(format)) p[i * 4 + 3] = col.v[3];
            }
        }
    }
}
fn gpuEnsureWide(d: *GpuDevice, t: *GpuTexture) bool {
    if (!gpuNeedsWide(t.format)) return true;
    if (gpuHasWide(t)) return true;
    if (t.w <= 0 or t.h <= 0) return false;
    const n = @as(usize, @intCast(t.w)) * @as(usize, @intCast(t.h));
    if (!gpuBudgetAllows(d, n * 16)) return false;
    if (gpuIsIntegerFormat(t.format)) {
        const raw = c.calloc(n * 4, @sizeOf(u32)) orelse return false;
        t.ipixels = @ptrCast(@alignCast(raw));
        gpuSeedWide(t.format, null, t.ipixels, t.pixels, n);
    } else {
        const raw = c.calloc(n * 4, @sizeOf(f32)) orelse return false;
        t.fpixels = @ptrCast(@alignCast(raw));
        gpuSeedWide(t.format, t.fpixels, null, t.pixels, n);
    }
    gpuResInvalidate(d);
    return true;
}
fn gpuUfloatDecode(bits: u32, mant_bits: u32) f32 {
    const exp: u32 = bits >> @intCast(mant_bits);
    const mant: u32 = bits & ((@as(u32, 1) << @intCast(mant_bits)) - 1);
    const denom: f32 = @floatFromInt(@as(u32, 1) << @intCast(mant_bits));
    if (exp == 0) return (@as(f32, @floatFromInt(mant)) / denom) * powf(2.0, -14.0);
    if (exp == 31) return if (mant == 0) powf(2.0, 16.0) else 0;
    return (1.0 + @as(f32, @floatFromInt(mant)) / denom) * powf(2.0, @as(f32, @floatFromInt(@as(i32, @intCast(exp)) - 15)));
}
fn gpuUfloatEncode(v_in: f32, mant_bits: u32) u32 {
    if (!(v_in > 0)) return 0;
    const mant_mask: u32 = (@as(u32, 1) << @intCast(mant_bits)) - 1;
    const max_v: f32 = (2.0 - 1.0 / @as(f32, @floatFromInt(@as(u32, 1) << @intCast(mant_bits)))) * 32768.0;
    if (v_in >= max_v) return (@as(u32, 30) << @intCast(mant_bits)) | mant_mask;
    const max_exp: u32 = 30;
    var e: i32 = @intFromFloat(floorf(logf(v_in) / 0.6931471805599453));
    if (e > 15) e = 15;
    if (e < -14) e = -14;
    var scaled = v_in / powf(2.0, @floatFromInt(e));
    while (scaled >= 2.0 and e < 15) {
        scaled *= 0.5;
        e += 1;
    }
    while (scaled < 1.0 and e > -14) {
        scaled *= 2.0;
        e -= 1;
    }
    const denom: f32 = @floatFromInt(@as(u32, 1) << @intCast(mant_bits));
    if (e == -14 and scaled < 1.0) {
        const mant: u32 = @intFromFloat(@round(scaled * denom));
        if (mant >= (@as(u32, 1) << @intCast(mant_bits))) return @as(u32, 1) << @intCast(mant_bits);
        return mant;
    }
    var mant: u32 = @intFromFloat(@round((scaled - 1.0) * denom));
    var exp: u32 = @intCast(e + 15);
    if (mant >= (@as(u32, 1) << @intCast(mant_bits))) {
        mant = 0;
        exp += 1;
        if (exp > max_exp) exp = max_exp;
    }
    return (exp << @intCast(mant_bits)) | mant;
}
fn gpuDecodeWideInto(format: c_int, fp_in: ?[*]f32, ip_in: ?[*]u32, idx: usize, src: [*]const u8) void {
    if (ip_in) |ip| {
        if (format == 0x906F) {
            const bits: u32 = @as(u32, src[0]) | (@as(u32, src[1]) << 8) | (@as(u32, src[2]) << 16) | (@as(u32, src[3]) << 24);
            ip[idx * 4 + 0] = bits & 0x3FF;
            ip[idx * 4 + 1] = (bits >> 10) & 0x3FF;
            ip[idx * 4 + 2] = (bits >> 20) & 0x3FF;
            ip[idx * 4 + 3] = (bits >> 30) & 0x3;
            return;
        }
        const ch = gpuTexelChannels(format);
        const cb = gpuChanBytes(format);
        for (0..4) |ci| ip[idx * 4 + ci] = if (ci == 3) 1 else 0;
        for (0..ch) |ci| {
            var bits: u32 = 0;
            for (0..cb) |bi| bits |= @as(u32, src[ci * cb + bi]) << @intCast(bi * 8);
            if (gpuIsSignedFormat(format) and cb < 4 and (bits >> @intCast(cb * 8 - 1)) & 1 != 0) {
                bits |= ~((@as(u32, 1) << @intCast(cb * 8)) - 1);
            }
            ip[idx * 4 + ci] = bits;
        }
        return;
    }
    const fp = fp_in orelse return;
    if (format == 0x8C3D) {
        const bits: u32 = @as(u32, src[0]) | (@as(u32, src[1]) << 8) | (@as(u32, src[2]) << 16) | (@as(u32, src[3]) << 24);
        const shared_exp: i32 = @intCast((bits >> 27) & 0x1F);
        const scale = powf(2.0, @floatFromInt(shared_exp - 24));
        fp[idx * 4 + 0] = @as(f32, @floatFromInt(bits & 0x1FF)) * scale;
        fp[idx * 4 + 1] = @as(f32, @floatFromInt((bits >> 9) & 0x1FF)) * scale;
        fp[idx * 4 + 2] = @as(f32, @floatFromInt((bits >> 18) & 0x1FF)) * scale;
        fp[idx * 4 + 3] = 1;
        return;
    }
    if (format == 0x8C3A) {
        const bits: u32 = @as(u32, src[0]) | (@as(u32, src[1]) << 8) | (@as(u32, src[2]) << 16) | (@as(u32, src[3]) << 24);
        fp[idx * 4 + 0] = gpuUfloatDecode(bits & 0x7FF, 6);
        fp[idx * 4 + 1] = gpuUfloatDecode((bits >> 11) & 0x7FF, 6);
        fp[idx * 4 + 2] = gpuUfloatDecode((bits >> 22) & 0x3FF, 5);
        fp[idx * 4 + 3] = 1;
        return;
    }
    if (format == 0x8059) {
        const bits: u32 = @as(u32, src[0]) | (@as(u32, src[1]) << 8) | (@as(u32, src[2]) << 16) | (@as(u32, src[3]) << 24);
        fp[idx * 4 + 0] = @as(f32, @floatFromInt(bits & 0x3FF)) / 1023.0;
        fp[idx * 4 + 1] = @as(f32, @floatFromInt((bits >> 10) & 0x3FF)) / 1023.0;
        fp[idx * 4 + 2] = @as(f32, @floatFromInt((bits >> 20) & 0x3FF)) / 1023.0;
        fp[idx * 4 + 3] = @as(f32, @floatFromInt((bits >> 30) & 0x3)) / 3.0;
        return;
    }
    const ch = gpuTexelChannels(format);
    const cb = gpuChanBytes(format);
    for (0..4) |ci| fp[idx * 4 + ci] = if (ci == 3) 1 else 0;
    for (0..ch) |ci| {
        const sp = src + ci * cb;
        fp[idx * 4 + ci] = if (cb == 1) blk: {
            const v: i8 = @bitCast(sp[0]);
            break :blk clampf(@as(f32, @floatFromInt(v)) / 127.0, -1, 1);
        } else if (cb == 2) glHalfToFloat(@as(u16, sp[0]) | (@as(u16, sp[1]) << 8)) else @bitCast(@as(u32, sp[0]) | (@as(u32, sp[1]) << 8) | (@as(u32, sp[2]) << 16) | (@as(u32, sp[3]) << 24));
    }
}
fn gpuPack5999(r_in: f32, g_in: f32, b_in: f32) u32 {
    const r = if (r_in > 0) @min(r_in, 65408.0) else 0;
    const g = if (g_in > 0) @min(g_in, 65408.0) else 0;
    const b = if (b_in > 0) @min(b_in, 65408.0) else 0;
    const m = @max(r, @max(g, b));
    if (!(m > 0)) return 0;
    var e: i32 = @intFromFloat(ceilf(logf(m) / 0.6931471805599453));
    if (e < -15) e = -15;
    if (e > 16) e = 16;
    const shared_exp: u32 = @intCast(e + 15);
    const scale = powf(2.0, @floatFromInt(24 - @as(i32, @intCast(shared_exp))));
    const ri: u32 = @intFromFloat(@min(@round(r * scale), 511.0));
    const gi: u32 = @intFromFloat(@min(@round(g * scale), 511.0));
    const bi: u32 = @intFromFloat(@min(@round(b * scale), 511.0));
    return ri | (gi << 9) | (bi << 18) | (shared_exp << 27);
}
fn gpuPack10F11F(r: f32, g: f32, b: f32) u32 {
    return gpuUfloatEncode(r, 6) | (gpuUfloatEncode(g, 6) << 11) | (gpuUfloatEncode(b, 5) << 22);
}
fn gpuEncodeWideFrom(format: c_int, fp_in: ?[*]const f32, ip_in: ?[*]const u32, idx: usize, dst: [*]u8) void {
    if (ip_in) |ip| {
        if (format == 0x906F) {
            const bits: u32 = (ip[idx * 4 + 0] & 0x3FF) | ((ip[idx * 4 + 1] & 0x3FF) << 10) | ((ip[idx * 4 + 2] & 0x3FF) << 20) | ((ip[idx * 4 + 3] & 0x3) << 30);
            for (0..4) |bi| dst[bi] = @intCast((bits >> @intCast(bi * 8)) & 0xFF);
            return;
        }
        const ch = gpuTexelChannels(format);
        const cb = gpuChanBytes(format);
        for (0..ch) |ci| {
            const bits = ip[idx * 4 + ci];
            for (0..cb) |bi| dst[ci * cb + bi] = @intCast((bits >> @intCast(bi * 8)) & 0xFF);
        }
        return;
    }
    const fp = fp_in orelse return;
    if (format == 0x8C3D) {
        const bits: u32 = gpuPack5999(fp[idx * 4 + 0], fp[idx * 4 + 1], fp[idx * 4 + 2]);
        for (0..4) |bi| dst[bi] = @intCast((bits >> @intCast(bi * 8)) & 0xFF);
        return;
    }
    if (format == 0x8C3A) {
        const bits: u32 = gpuPack10F11F(fp[idx * 4 + 0], fp[idx * 4 + 1], fp[idx * 4 + 2]);
        for (0..4) |bi| dst[bi] = @intCast((bits >> @intCast(bi * 8)) & 0xFF);
        return;
    }
    if (format == 0x8059) {
        const r: u32 = @intFromFloat(@round(clampf(fp[idx * 4 + 0], 0, 1) * 1023.0));
        const g: u32 = @intFromFloat(@round(clampf(fp[idx * 4 + 1], 0, 1) * 1023.0));
        const b: u32 = @intFromFloat(@round(clampf(fp[idx * 4 + 2], 0, 1) * 1023.0));
        const a: u32 = @intFromFloat(@round(clampf(fp[idx * 4 + 3], 0, 1) * 3.0));
        const bits: u32 = r | (g << 10) | (b << 20) | (a << 30);
        for (0..4) |bi| dst[bi] = @intCast((bits >> @intCast(bi * 8)) & 0xFF);
        return;
    }
    const ch = gpuTexelChannels(format);
    const cb = gpuChanBytes(format);
    for (0..ch) |ci| {
        const v = fp[idx * 4 + ci];
        const dp = dst + ci * cb;
        if (cb == 1) {
            dp[0] = @bitCast(@as(i8, @intFromFloat(@round(clampf(v, -1, 1) * 127.0))));
        } else if (cb == 2) {
            const half = glFloatToHalf(v);
            dp[0] = @intCast(half & 0xFF);
            dp[1] = @intCast(half >> 8);
        } else {
            const bits: u32 = @bitCast(v);
            for (0..4) |bi| dp[bi] = @intCast((bits >> @intCast(bi * 8)) & 0xFF);
        }
    }
}
fn gpuDecodeWide(t: *GpuTexture, idx: usize, src: [*]const u8) void {
    gpuDecodeWideInto(t.format, t.fpixels, t.ipixels, idx, src);
}
fn gpuEncodeWide(t: *const GpuTexture, idx: usize, dst: [*]u8) void {
    gpuEncodeWideFrom(t.format, t.fpixels, t.ipixels, idx, dst);
}
fn gpuWideValueFrom(format: c_int, fp_in: ?[*]const f32, ip_in: ?[*]const u32, idx: usize) ?Value {
    var r = Value{ .n = 4 };
    if (ip_in) |ip| {
        r.has_u = true;
        r.u_signed = gpuIsSignedFormat(format);
        for (0..4) |ci| {
            r.u[ci] = ip[idx * 4 + ci];
            r.v[ci] = if (r.u_signed) @floatFromInt(@as(i32, @bitCast(ip[idx * 4 + ci]))) else @floatFromInt(ip[idx * 4 + ci]);
        }
        return r;
    }
    if (fp_in) |fp| {
        for (0..4) |ci| r.v[ci] = fp[idx * 4 + ci];
        return r;
    }
    return null;
}
fn gpuWideValue(t: *const GpuTexture, idx: usize) ?Value {
    return gpuWideValueFrom(t.format, t.fpixels, t.ipixels, idx);
}
fn gpuLevelWideValue(tex: *const GpuTexture, level: c_int, idx: usize) ?Value {
    if (level <= 0) return gpuWideValue(tex, idx);
    if (level >= 16) return null;
    return gpuWideValueFrom(tex.format, tex.mip_fpixels[@intCast(level)], tex.mip_ipixels[@intCast(level)], idx);
}
fn gpuFormatIsBgra(format: c_int) bool {
    return format == 0x80E1 or format == 0x6F01;
}
export fn if_gpu_create_buffer(dev: ?*GpuDevice, size: usize, usage: c_int) callconv(.c) c_uint {
    const d = dev orelse return 0;
    if (!d.alive) return 0;
    if (size > 268435456) return 0;
    if (!gpuBudgetAllows(d, size)) return 0;
    var slot_index: usize = d.buffer_len;
    var reused_slot = false;
    if (idFreePop(&d.buffer_free)) |reuse_id| {
        slot_index = reuse_id - 1;
        reused_slot = true;
    } else if (!ensureCap(GpuBuffer, &d.buffers, d.buffer_len, &d.buffer_cap, 65536)) return 0;
    const bs = d.buffers orelse return 0;
    bs[slot_index] = .{ .alive = true, .len = size, .usage = usage };
    if (size > 0) {
        const raw = c.calloc(size, 1) orelse {
            bs[slot_index] = .{};
            if (reused_slot) idFreePush(&d.buffer_free, @intCast(slot_index + 1));
            return 0;
        };
        bs[slot_index].data = @ptrCast(raw);
    }
    if (!reused_slot) d.buffer_len += 1;
    return @intCast(slot_index + 1);
}
export fn if_gpu_write_buffer(dev: ?*GpuDevice, buffer: c_uint, offset: usize, data: ?*const anyopaque, size: usize) callconv(.c) c_int {
    const d = dev orelse return abi.ERR_INVALID;
    if (!d.alive) return abi.ERR_INVALID;
    const src = data orelse return abi.ERR_INVALID;
    const b = gpuBuffer(d, buffer) orelse return abi.ERR_INVALID;
    if (offset > b.len or size > b.len - offset) return abi.ERR_INVALID;
    _ = c.memcpy((b.data orelse return abi.ERR_INVALID) + offset, src, size);
    return abi.OK;
}
export fn if_gpu_read_buffer(dev: ?*GpuDevice, buffer: c_uint, offset: usize, out: ?*anyopaque, size: usize) callconv(.c) c_int {
    const d = dev orelse return abi.ERR_INVALID;
    if (!d.alive) return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const b = gpuBuffer(d, buffer) orelse return abi.ERR_INVALID;
    if (offset > b.len or size > b.len - offset) return abi.ERR_INVALID;
    _ = c.memcpy(o, (b.data orelse return abi.ERR_INVALID) + offset, size);
    return abi.OK;
}
export fn if_gpu_buffer_data(dev: ?*GpuDevice, buffer: c_uint) callconv(.c) ?[*]u8 {
    const d = dev orelse return null;
    if (!d.alive) return null;
    const b = gpuBuffer(d, buffer) orelse return null;
    return b.data;
}
fn gpuClearRefs(d: *GpuDevice, kind: c_int, id: c_uint) void {
    if (id == 0) return;
    if (kind == 0) {
        for (0..8) |i| {
            if (d.vertex_buffers[i] == id) {
                d.vertex_buffers[i] = 0;
                d.vertex_offsets[i] = 0;
            }
        }
        if (d.index_buffer == id) {
            d.index_buffer = 0;
            d.index_offset = 0;
        }
    }
    if (kind == 1) {
        if (d.pass_texture == id) d.pass_texture = 0;
        if (d.pass_depth_texture == id) d.pass_depth_texture = 0;
        if (d.pass_resolve_texture == id) d.pass_resolve_texture = 0;
    }
    if (d.bind_groups) |groups| {
        for (0..d.bind_len) |gi| {
            if (!groups[gi].alive) continue;
            for (0..groups[gi].len) |ei| {
                if (kind == 0 and groups[gi].entries[ei].buffer == id) groups[gi].entries[ei].buffer = 0;
                if (kind == 1 and groups[gi].entries[ei].texture == id) groups[gi].entries[ei].texture = 0;
                if (kind == 2 and groups[gi].entries[ei].sampler == id) groups[gi].entries[ei].sampler = 0;
            }
        }
    }
    if (kind == 3) {
        if (d.pipelines) |pipes| {
            for (0..d.pipeline_len) |pi| {
                if (pipes[pi].alive and pipes[pi].shader == id) pipes[pi].shader = 0;
            }
        }
    }
    if (kind == 4 and d.cur_pipeline == id) d.cur_pipeline = 0;
    if (kind == 5 and d.cur_bind == id) d.cur_bind = 0;
    if (d.bundles) |bundles| {
        for (0..d.bundle_len) |bi| {
            if (!bundles[bi].alive) continue;
            const cmds = bundles[bi].cmds orelse continue;
            for (0..bundles[bi].len) |ci| {
                if (cmds[ci].f != id) continue;
                if (kind == 0 and (cmds[ci].kind == 3 or cmds[ci].kind == 4 or cmds[ci].kind == 9 or cmds[ci].kind == 10)) cmds[ci].f = 0;
                if (kind == 4 and cmds[ci].kind == 1) cmds[ci].f = 0;
                if (kind == 5 and cmds[ci].kind == 2) cmds[ci].f = 0;
            }
        }
    }
}
export fn if_gpu_destroy_buffer(dev: ?*GpuDevice, buffer: c_uint) callconv(.c) void {
    const d = dev orelse return;
    if (!d.alive) return;
    gpuResInvalidate(d);
    gpuClearRefs(d, 0, buffer);
    if (gpuBuffer(d, buffer)) |b| {
        c.free(@ptrCast(b.data));
        b.data = null;
        b.len = 0;
        b.alive = false;
        idFreePush(&d.buffer_free, buffer);
    }
}
fn gpuFormatKnown(format: c_int) bool {
    return switch (format) {
        0, 0x8229, 0x8F94, 0x8232, 0x8231, 0x8234, 0x8233, 0x822D, 0x822B, 0x8F95, 0x8238, 0x8237, 0x8236, 0x8235, 0x822E, 0x823A, 0x8239, 0x822F, 0x8058, 0x8C43, 0x80E1, 0x6F01, 0x8F97, 0x8D7C, 0x8D8E, 0x8C3D, 0x8059, 0x906F, 0x8C3A, 0x823C, 0x823B, 0x8230, 0x8D76, 0x8D88, 0x881A, 0x8D70, 0x8D82, 0x8814, 0x81A5, 0x88F0, 0x6F02, 0x8CAC, 0x8CAD, 0x8D48 => true,
        else => false,
    };
}
export fn if_gpu_create_texture(dev: ?*GpuDevice, width: c_int, height: c_int, format: c_int, usage: c_int) callconv(.c) c_uint {
    const d = dev orelse return 0;
    if (!d.alive) return 0;
    if (!gpuFormatKnown(format)) return 0;
    if (width <= 0 or height <= 0 or width > 16384 or height > 16384) return 0;
    if (@as(i64, width) * @as(i64, height) > 33554432) return 0;
    if (!gpuBudgetAllows(d, @as(usize, @intCast(width)) * @as(usize, @intCast(height)) * 9)) return 0;
    var slot_index: usize = d.texture_len;
    var reused_slot = false;
    if (idFreePop(&d.texture_free)) |reuse_id| {
        slot_index = reuse_id - 1;
        reused_slot = true;
    } else if (!ensureCap(GpuTexture, &d.textures, d.texture_len, &d.texture_cap, 16384)) return 0;
    const ts = d.textures orelse return 0;
    ts[slot_index] = .{ .alive = true, .w = width, .h = height, .format = format, .usage = usage };
    const n = @as(usize, @intCast(width)) * @as(usize, @intCast(height));
    const raw = c.calloc(n, @sizeOf(u32)) orelse {
        ts[slot_index] = .{};
        if (reused_slot) idFreePush(&d.texture_free, @intCast(slot_index + 1));
        return 0;
    };
    ts[slot_index].pixels = @ptrCast(@alignCast(raw));
    const draw = c.malloc(n * @sizeOf(f32)) orelse {
        c.free(raw);
        ts[slot_index] = .{};
        if (reused_slot) idFreePush(&d.texture_free, @intCast(slot_index + 1));
        return 0;
    };
    ts[slot_index].depth = @ptrCast(@alignCast(draw));
    for (0..n) |i| (ts[slot_index].depth orelse unreachable)[i] = 1;
    const sraw = c.calloc(n, 1) orelse {
        c.free(raw);
        c.free(draw);
        ts[slot_index] = .{};
        if (reused_slot) idFreePush(&d.texture_free, @intCast(slot_index + 1));
        return 0;
    };
    ts[slot_index].stencil = @ptrCast(sraw);
    if (!reused_slot) d.texture_len += 1;
    return @intCast(slot_index + 1);
}
export fn if_gpu_write_texture(dev: ?*GpuDevice, texture: c_uint, x: c_int, y: c_int, width: c_int, height: c_int, data: ?[*]const u8, bytes_per_row: usize) callconv(.c) c_int {
    const d = dev orelse return abi.ERR_INVALID;
    if (!d.alive) return abi.ERR_INVALID;
    const src = data orelse return abi.ERR_INVALID;
    const t = gpuTexture(d, texture) orelse return abi.ERR_INVALID;
    const px = t.pixels orelse return abi.ERR_INVALID;
    if (width <= 0 or height <= 0 or width > 16384 or height > 16384) return abi.ERR_INVALID;
    const tb = gpuTexelBytes(t.format);
    if (bytes_per_row < @as(usize, @intCast(width)) * tb or bytes_per_row > 268435456) return abi.ERR_INVALID;
    if (!gpuEnsureWide(d, t)) return abi.ERR_OOM;
    const sx0: i64 = @max(0, -@as(i64, x));
    const sy0: i64 = @max(0, -@as(i64, y));
    const sx1: i64 = @min(@as(i64, width), @as(i64, t.w) - @as(i64, x));
    const sy1: i64 = @min(@as(i64, height), @as(i64, t.h) - @as(i64, y));
    var yy = sy0;
    while (yy < sy1) : (yy += 1) {
        const dy: usize = @intCast(@as(i64, y) + yy);
        var xx = sx0;
        while (xx < sx1) : (xx += 1) {
            const dx: usize = @intCast(@as(i64, x) + xx);
            const off = @as(usize, @intCast(yy)) * bytes_per_row + @as(usize, @intCast(xx)) * tb;
            const didx = dy * @as(usize, @intCast(t.w)) + dx;
            if (gpuIsDepthFormat(t.format)) {
                if (t.depth) |dep| dep[didx] = gpuDecodeChan(t.format, src + off);
                if ((t.format == 0x6F02 or t.format == 0x8CAD) and t.stencil != null) {
                    t.stencil.?[didx] = if (t.format == 0x6F02) src[off] else src[off + 4];
                }
            } else if (t.format == 0x8D48) {
                if (t.stencil) |st| st[didx] = src[off];
            } else {
                px[didx] = gpuDecodeTexel(t.format, src + off);
                if (gpuHasWide(t)) gpuDecodeWide(t, didx, src + off);
            }
        }
    }
    if (t.mip_levels > 1) t.mip_dirty = true;
    t.msaa_ready = false;
    return abi.OK;
}
export fn if_gpu_read_texture(dev: ?*GpuDevice, texture: c_uint, out: ?[*]u8, bytes_per_row: usize) callconv(.c) c_int {
    const d = dev orelse return abi.ERR_INVALID;
    if (!d.alive) return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const t = gpuTexture(d, texture) orelse return abi.ERR_INVALID;
    const px = t.pixels orelse return abi.ERR_INVALID;
    const tb = gpuTexelBytes(t.format);
    if (bytes_per_row < @as(usize, @intCast(t.w)) * tb or bytes_per_row > 268435456) return abi.ERR_INVALID;
    var yy: c_int = 0;
    while (yy < t.h) : (yy += 1) {
        var xx: c_int = 0;
        while (xx < t.w) : (xx += 1) {
            const sidx = @as(usize, @intCast(yy)) * @as(usize, @intCast(t.w)) + @as(usize, @intCast(xx));
            const off = @as(usize, @intCast(yy)) * bytes_per_row + @as(usize, @intCast(xx)) * tb;
            if (gpuIsDepthFormat(t.format)) {
                const dv: f32 = if (t.depth) |dep| dep[sidx] else 1;
                gpuEncodeChan(t.format, dv, o + off);
                if (t.format == 0x6F02) o[off] = if (t.stencil) |st| st[sidx] else 0;
                if (t.format == 0x8CAD) {
                    o[off + 4] = if (t.stencil) |st| st[sidx] else 0;
                    o[off + 5] = 0;
                    o[off + 6] = 0;
                    o[off + 7] = 0;
                }
            } else if (t.format == 0x8D48) {
                o[off] = if (t.stencil) |st| st[sidx] else 0;
            } else if (gpuHasWide(t)) {
                gpuEncodeWide(t, sidx, o + off);
            } else {
                gpuEncodeTexel(t.format, px[sidx], o + off);
            }
        }
    }
    return abi.OK;
}
export fn if_gpu_texture_pixels(dev: ?*GpuDevice, texture: c_uint) callconv(.c) ?[*]u32 {
    const d = dev orelse return null;
    if (!d.alive) return null;
    const t = gpuTexture(d, texture) orelse return null;
    if (gpuHasWide(t)) {
        gpuDropWide(t);
        gpuDropMsaaWide(t);
        t.msaa_ready = false;
        gpuResInvalidate(d);
    }
    return t.pixels;
}
export fn if_gpu_destroy_texture(dev: ?*GpuDevice, texture: c_uint) callconv(.c) void {
    const d = dev orelse return;
    if (!d.alive) return;
    gpuResInvalidate(d);
    gpuClearRefs(d, 1, texture);
    if (gpuTexture(d, texture)) |t| {
        gpuDropWide(t);
        c.free(@ptrCast(t.pixels));
        c.free(@ptrCast(t.depth));
        c.free(@ptrCast(t.stencil));
        for (0..16) |lvl| {
            c.free(@ptrCast(t.mip_pixels[lvl]));
            t.mip_pixels[lvl] = null;
        }
        gpuDropMipWide(t);
        c.free(@ptrCast(t.msaa_pixels));
        gpuDropMsaaWide(t);
        c.free(@ptrCast(t.msaa_depth));
        c.free(@ptrCast(t.msaa_stencil));
        c.free(@ptrCast(t.layer_pixels));
        t.layer_pixels = null;
        gpuDropLayerWide(t);
        t.layer_alloc = 1;
        t.layers = 1;
        t.msaa_pixels = null;
        t.msaa_depth = null;
        t.msaa_stencil = null;
        t.pixels = null;
        t.depth = null;
        t.stencil = null;
        t.w = 0;
        t.h = 0;
        t.mip_levels = 1;
        t.sample_count = 1;
        t.mip_dirty = false;
        t.mip_manual = false;
        t.msaa_ready = false;
        t.alive = false;
        idFreePush(&d.texture_free, texture);
    }
}
export fn if_gpu_create_sampler(dev: ?*GpuDevice, mag: c_int, min: c_int, wrap_u: c_int, wrap_v: c_int) callconv(.c) c_uint {
    const d = dev orelse return 0;
    if (!d.alive) return 0;
    gpuResInvalidate(d);
    if (idFreePop(&d.sampler_free)) |reuse_id| {
        const ss = d.samplers orelse return 0;
        ss[reuse_id - 1] = .{ .alive = true, .mag = mag, .min = min, .wrap_u = wrap_u, .wrap_v = wrap_v };
        return reuse_id;
    }
    if (!ensureCap(GpuSampler, &d.samplers, d.sampler_len, &d.sampler_cap, 16384)) return 0;
    const ss = d.samplers orelse return 0;
    ss[d.sampler_len] = .{ .alive = true, .mag = mag, .min = min, .wrap_u = wrap_u, .wrap_v = wrap_v };
    d.sampler_len += 1;
    return @intCast(d.sampler_len);
}
export fn if_gpu_create_shader(dev: ?*GpuDevice, source: ?[*:0]const u8) callconv(.c) c_uint {
    const d = dev orelse return 0;
    if (!d.alive) return 0;
    const src = source orelse return 0;
    const src_len = c.strlen(src);
    if (src_len > 4194304) return 0;
    if (!gpuBudgetAllows(d, src_len)) return 0;
    var slot_index: usize = d.shader_len;
    var reused_slot = false;
    if (idFreePop(&d.shader_free)) |reuse_id| {
        slot_index = reuse_id - 1;
        reused_slot = true;
    } else if (!ensureCap(GpuShader, &d.shaders, d.shader_len, &d.shader_cap, 16384)) return 0;
    const ss = d.shaders orelse return 0;
    ss[slot_index] = .{ .alive = true, .source = abi.dupeZ(src), .source_len = src_len };
    if (ss[slot_index].source == null) {
        ss[slot_index] = .{};
        if (reused_slot) idFreePush(&d.shader_free, @intCast(slot_index + 1));
        return 0;
    }
    if (!reused_slot) d.shader_len += 1;
    return @intCast(slot_index + 1);
}
export fn if_gpu_create_pipeline(dev: ?*GpuDevice, shader: c_uint, compute: bool, stride: usize, topology: c_int) callconv(.c) c_uint {
    const d = dev orelse return 0;
    if (!d.alive) return 0;
    gpuResInvalidate(d);
    if (topology < 0 or topology > 6) return 0;
    if (gpuShader(d, shader) == null) return 0;
    if (idFreePop(&d.pipeline_free)) |reuse_id| {
        const ps = d.pipelines orelse return 0;
        ps[reuse_id - 1] = .{ .alive = true, .shader = shader, .compute = compute, .stride = stride, .topology = topology };
        return reuse_id;
    }
    if (!ensureCap(GpuPipeline, &d.pipelines, d.pipeline_len, &d.pipeline_cap, 16384)) return 0;
    const ps = d.pipelines orelse return 0;
    ps[d.pipeline_len] = .{ .alive = true, .shader = shader, .compute = compute, .stride = stride, .topology = topology };
    d.pipeline_len += 1;
    return @intCast(d.pipeline_len);
}
export fn if_gpu_pipeline_add_attribute(dev: ?*GpuDevice, pipeline: c_uint, location: c_int, offset: usize, format: c_int) callconv(.c) c_int {
    const d = dev orelse return abi.ERR_INVALID;
    if (!d.alive) return abi.ERR_INVALID;
    const p = gpuPipeline(d, pipeline) orelse return abi.ERR_INVALID;
    if (p.attr_len >= 8) return abi.ERR_INVALID;
    p.attrs[p.attr_len] = .{ .location = location, .offset = offset, .format = format };
    p.attr_len += 1;
    return abi.OK;
}
export fn if_gpu_pipeline_set_blend(dev: ?*GpuDevice, pipeline: c_uint, enabled: bool, src: c_int, dst: c_int) callconv(.c) void {
    const d = dev orelse return;
    if (!d.alive) return;
    const p = gpuPipeline(d, pipeline) orelse return;
    p.blend = enabled;
    p.blend_src = src;
    p.blend_dst = dst;
    p.blend_src_a = src;
    p.blend_dst_a = dst;
}
export fn if_gpu_pipeline_set_depth(dev: ?*GpuDevice, pipeline: c_uint, test_enabled: bool, write: bool, func: c_int) callconv(.c) void {
    const d = dev orelse return;
    if (!d.alive) return;
    const p = gpuPipeline(d, pipeline) orelse return;
    p.depth_test = test_enabled;
    p.depth_write = write;
    p.depth_func = func;
}
export fn if_gpu_pipeline_set_stencil(dev: ?*GpuDevice, pipeline: c_uint, test_enabled: bool, func: c_int, pass_op: c_int, fail_op: c_int) callconv(.c) void {
    const d = dev orelse return;
    if (!d.alive) return;
    const p = gpuPipeline(d, pipeline) orelse return;
    p.stencil_test = test_enabled;
    p.stencil_func = func;
    p.stencil_pass = pass_op;
    p.stencil_fail = fail_op;
}
export fn if_gpu_pipeline_set_cull(dev: ?*GpuDevice, pipeline: c_uint, cull: c_int, front_ccw: bool) callconv(.c) void {
    const d = dev orelse return;
    if (!d.alive) return;
    const p = gpuPipeline(d, pipeline) orelse return;
    p.cull = cull;
    p.front_ccw = front_ccw;
}
export fn if_gpu_create_bind_group(dev: ?*GpuDevice) callconv(.c) c_uint {
    const d = dev orelse return 0;
    if (!d.alive) return 0;
    gpuResInvalidate(d);
    if (idFreePop(&d.bind_free)) |reuse_id| {
        const bs = d.bind_groups orelse return 0;
        bs[reuse_id - 1] = .{ .alive = true };
        return reuse_id;
    }
    if (!ensureCap(GpuBindGroup, &d.bind_groups, d.bind_len, &d.bind_cap, 65536)) return 0;
    const bs = d.bind_groups orelse return 0;
    bs[d.bind_len] = .{ .alive = true };
    d.bind_len += 1;
    return @intCast(d.bind_len);
}
export fn if_gpu_bind_group_add_buffer(dev: ?*GpuDevice, group: c_uint, binding: c_int, buffer: c_uint, offset: usize, size: usize) callconv(.c) c_int {
    const d = dev orelse return abi.ERR_INVALID;
    if (!d.alive) return abi.ERR_INVALID;
    const g = gpuBind(d, group) orelse return abi.ERR_INVALID;
    if (g.len >= 16) return abi.ERR_INVALID;
    g.entries[g.len] = .{ .binding = binding, .buffer = buffer, .offset = offset, .size = size };
    g.len += 1;
    return abi.OK;
}
export fn if_gpu_bind_group_add_texture(dev: ?*GpuDevice, group: c_uint, binding: c_int, texture: c_uint) callconv(.c) c_int {
    const d = dev orelse return abi.ERR_INVALID;
    if (!d.alive) return abi.ERR_INVALID;
    const g = gpuBind(d, group) orelse return abi.ERR_INVALID;
    if (g.len >= 16) return abi.ERR_INVALID;
    g.entries[g.len] = .{ .binding = binding, .texture = texture };
    g.len += 1;
    return abi.OK;
}
export fn if_gpu_bind_group_add_sampler(dev: ?*GpuDevice, group: c_uint, binding: c_int, sampler: c_uint) callconv(.c) c_int {
    const d = dev orelse return abi.ERR_INVALID;
    if (!d.alive) return abi.ERR_INVALID;
    const g = gpuBind(d, group) orelse return abi.ERR_INVALID;
    if (g.len >= 16) return abi.ERR_INVALID;
    g.entries[g.len] = .{ .binding = binding, .sampler = sampler };
    g.len += 1;
    return abi.OK;
}
const WgslBinding = struct {
    binding: c_int = 0,
    name: [48]u8 = @splat(0),
    type_name: [48]u8 = @splat(0),
    kind: c_int = 0,
    elem_size: usize = 4,
    is_int: bool = false,
    mat_n: u8 = 0,
    is_array: bool = false,
};
const WgslField = struct { name: [48]u8 = @splat(0), offset: usize = 0, n: u8 = 1, is_int: bool = false, mat_n: u8 = 0 };
const WgslVar = struct { name: [48]u8 = @splat(0), value: Value = .{} };
const WgslStructField = struct { name: [48]u8 = @splat(0), location: i32 = -1, builtin: i32 = 0, n: u8 = 1 };
const WgslStructDef = struct { name: [48]u8 = @splat(0), fields: [10]WgslStructField = @splat(.{}), field_len: usize = 0 };
const WgslStructVar = struct { name: [48]u8 = @splat(0), def_idx: i32 = -1, fields: [10]Value = @splat(.{}) };
const WgslSharedVar = struct { name: [48]u8 = @splat(0), data: [256]u32 = @splat(0), count: usize = 1, elem_n: u8 = 1, is_float: bool = false };
const WgslShared = struct { vars: [12]WgslSharedVar = @splat(.{}), len: usize = 0 };
const WgslExec = struct {
    dev: *GpuDevice,
    bind: ?*GpuBindGroup,
    src: [*]const u8,
    len: usize,
    pos: usize = 0,
    vars: [128]WgslVar = @splat(.{}),
    var_len: usize = 0,
    bindings: [16]WgslBinding = @splat(.{}),
    binding_len: usize = 0,
    fields: [32]WgslField = @splat(.{}),
    field_len: usize = 0,
    flow: c_int = 0,
    budget: usize = 2000000,
    frag_color: Value = .{ .n = 4 },
    frag_uv: Value = .{ .n = 2 },
    frag_param: [48]u8 = @splat(0),
    ret: Value = .{},
    has_ret: bool = false,
    structs: [8]WgslStructDef = @splat(.{}),
    struct_len: usize = 0,
    struct_vars: [24]WgslStructVar = @splat(.{}),
    struct_var_len: usize = 0,
    shared: ?*WgslShared = null,
    block_depth: usize = 0,
    call_depth: usize = 0,
    ret_struct: WgslStructVar = .{},
    has_ret_struct: bool = false,
    deriv_args: [16]Value = @splat(.{}),
    deriv_dx: [16]Value = @splat(.{}),
    deriv_dy: [16]Value = @splat(.{}),
    deriv_count: usize = 0,
    has_deriv: bool = false,
};
fn wgslSkipWs(ex: *WgslExec) void {
    while (ex.pos < ex.len) {
        const ch = ex.src[ex.pos];
        if (ch == ' ' or ch == '\t' or ch == '\n' or ch == '\r') {
            ex.pos += 1;
            continue;
        }
        if (ch == '/' and ex.pos + 1 < ex.len and ex.src[ex.pos + 1] == '/') {
            while (ex.pos < ex.len and ex.src[ex.pos] != '\n') ex.pos += 1;
            continue;
        }
        if (ch == '/' and ex.pos + 1 < ex.len and ex.src[ex.pos + 1] == '*') {
            ex.pos += 2;
            while (ex.pos + 1 < ex.len and !(ex.src[ex.pos] == '*' and ex.src[ex.pos + 1] == '/')) ex.pos += 1;
            if (ex.pos + 1 < ex.len) ex.pos += 2;
            continue;
        }
        break;
    }
}
fn wgslPeek(ex: *WgslExec) u8 {
    wgslSkipWs(ex);
    if (ex.pos >= ex.len) return 0;
    return ex.src[ex.pos];
}
fn wgslEat(ex: *WgslExec, s: []const u8) bool {
    wgslSkipWs(ex);
    if (ex.pos + s.len > ex.len) return false;
    for (0..s.len) |i| {
        if (ex.src[ex.pos + i] != s[i]) return false;
    }
    if (s.len > 0 and isAlpha(s[s.len - 1])) {
        const after = ex.pos + s.len;
        if (after < ex.len and (isAlpha(ex.src[after]) or isDigit(ex.src[after]))) return false;
    }
    ex.pos += s.len;
    return true;
}
fn wgslIdent(ex: *WgslExec, out: *[48]u8) []const u8 {
    wgslSkipWs(ex);
    const start = ex.pos;
    while (ex.pos < ex.len and (isAlpha(ex.src[ex.pos]) or isDigit(ex.src[ex.pos]))) ex.pos += 1;
    const slice = ex.src[start..ex.pos];
    copyName(out, slice);
    return nameSlice(out);
}
fn wgslFindVar(ex: *WgslExec, name: []const u8) ?*WgslVar {
    var i = ex.var_len;
    while (i > 0) {
        i -= 1;
        if (nameEq(nameSlice(&ex.vars[i].name), name)) return &ex.vars[i];
    }
    return null;
}
fn wgslDeclare(ex: *WgslExec, name: []const u8, value: Value) void {
    if (wgslFindVar(ex, name)) |v| {
        v.value = value;
        return;
    }
    if (ex.var_len >= 128) return;
    copyName(&ex.vars[ex.var_len].name, name);
    ex.vars[ex.var_len].value = value;
    ex.var_len += 1;
}
fn wgslApplyType(value: Value, type_name: []const u8) Value {
    if (type_name.len == 0) return value;
    const is_i = nameEq(type_name, "i32") or containsCi(type_name, "vec2i") or containsCi(type_name, "vec3i") or containsCi(type_name, "vec4i");
    const is_u = nameEq(type_name, "u32") or containsCi(type_name, "vec2u") or containsCi(type_name, "vec3u") or containsCi(type_name, "vec4u");
    const is_f = nameEq(type_name, "f32") or containsCi(type_name, "vec2f") or containsCi(type_name, "vec3f") or containsCi(type_name, "vec4f");
    if (!is_i and !is_u and !is_f) return value;
    var r = value;
    if (is_i or is_u) {
        for (0..r.n) |i| {
            if (!value.has_u) r.u[i] = @bitCast(safeCInt(r.v[i]));
            if (is_i) r.v[i] = @floatFromInt(@as(i32, @bitCast(r.u[i]))) else r.v[i] = @floatFromInt(r.u[i]);
        }
        r.has_u = true;
        r.u_signed = is_i;
        return r;
    }
    if (value.has_u) {
        for (0..r.n) |i| {
            if (value.u_signed) r.v[i] = @floatFromInt(@as(i32, @bitCast(r.u[i]))) else r.v[i] = @floatFromInt(r.u[i]);
        }
    }
    r.has_u = false;
    r.u_signed = false;
    return r;
}
fn findSubstr(src: [*]const u8, len: usize, needle: []const u8, start: usize) ?usize {
    if (needle.len == 0 or len < needle.len) return null;
    var i = start;
    while (i + needle.len <= len) : (i += 1) {
        if (nameEq(src[i .. i + needle.len], needle)) return i;
    }
    return null;
}
fn wgslTypeN(s: []const u8) u8 {
    if (containsCi(s, "vec4") or containsCi(s, "mat4")) return 4;
    if (containsCi(s, "vec3") or containsCi(s, "mat3")) return 3;
    if (containsCi(s, "vec2") or containsCi(s, "mat2")) return 2;
    return 1;
}
fn wgslBuiltinKind(s: []const u8) i32 {
    if (containsCi(s, "position")) return 1;
    if (containsCi(s, "vertex_index")) return 2;
    if (containsCi(s, "instance_index")) return 3;
    if (containsCi(s, "front_facing")) return 4;
    if (containsCi(s, "frag_depth")) return 5;
    if (containsCi(s, "sample_index")) return 6;
    if (containsCi(s, "global_invocation_id")) return 7;
    if (containsCi(s, "local_invocation_id")) return 8;
    if (containsCi(s, "workgroup_id")) return 9;
    if (containsCi(s, "local_invocation_index")) return 10;
    if (containsCi(s, "num_workgroups")) return 11;
    return 0;
}
fn wgslParseStructs(ex: *WgslExec) void {
    if (ex.struct_len > 0) return;
    var search: usize = 0;
    while (findSubstr(ex.src, ex.len, "struct", search)) |si| {
        search = si + 6;
        if (si > 0 and (isAlpha(ex.src[si - 1]) or isDigit(ex.src[si - 1]))) continue;
        var p = si + 6;
        while (p < ex.len and (ex.src[p] == ' ' or ex.src[p] == '\t' or ex.src[p] == '\n' or ex.src[p] == '\r')) p += 1;
        const ns = p;
        while (p < ex.len and (isAlpha(ex.src[p]) or isDigit(ex.src[p]))) p += 1;
        if (p == ns) continue;
        const sname = ex.src[ns..p];
        while (p < ex.len and ex.src[p] != '{') p += 1;
        if (p >= ex.len) break;
        p += 1;
        if (ex.struct_len >= 8) break;
        var def = WgslStructDef{};
        copyName(&def.name, sname);
        while (p < ex.len and ex.src[p] != '}') {
            while (p < ex.len and (ex.src[p] == ' ' or ex.src[p] == '\t' or ex.src[p] == '\n' or ex.src[p] == '\r' or ex.src[p] == ',')) p += 1;
            if (p >= ex.len or ex.src[p] == '}') break;
            var location: i32 = -1;
            var builtin: i32 = 0;
            while (p < ex.len and ex.src[p] == '@') {
                const as = p;
                while (p < ex.len and ex.src[p] != ')' and ex.src[p] != '\n') p += 1;
                if (p < ex.len and ex.src[p] == ')') p += 1;
                const attr = ex.src[as..p];
                if (containsCi(attr, "@location")) {
                    var q: usize = 0;
                    while (q < attr.len and !isDigit(attr[q])) q += 1;
                    var v: i32 = 0;
                    while (q < attr.len and isDigit(attr[q])) : (q += 1) v = v * 10 + (attr[q] - '0');
                    location = v;
                }
                if (containsCi(attr, "@builtin")) builtin = wgslBuiltinKind(attr);
                while (p < ex.len and (ex.src[p] == ' ' or ex.src[p] == '\t' or ex.src[p] == '\n' or ex.src[p] == '\r')) p += 1;
            }
            const fs = p;
            while (p < ex.len and (isAlpha(ex.src[p]) or isDigit(ex.src[p]))) p += 1;
            if (p == fs) {
                p += 1;
                continue;
            }
            const fname = ex.src[fs..p];
            while (p < ex.len and ex.src[p] != ':') p += 1;
            if (p < ex.len) p += 1;
            const ts = p;
            var depth: i32 = 0;
            while (p < ex.len) {
                const ch = ex.src[p];
                if (ch == '<' or ch == '(' or ch == '[') depth += 1;
                if (ch == '>' or ch == ')' or ch == ']') depth -= 1;
                if ((ch == ',' or ch == '}') and depth <= 0) break;
                p += 1;
            }
            if (def.field_len < 10) {
                var fld = WgslStructField{ .location = location, .builtin = builtin, .n = wgslTypeN(ex.src[ts..p]) };
                copyName(&fld.name, fname);
                def.fields[def.field_len] = fld;
                def.field_len += 1;
            }
        }
        ex.structs[ex.struct_len] = def;
        ex.struct_len += 1;
        search = p;
    }
}
fn wgslStructDefIndex(ex: *WgslExec, name: []const u8) i32 {
    for (0..ex.struct_len) |i| {
        if (nameEq(nameSlice(&ex.structs[i].name), name)) return @intCast(i);
    }
    return -1;
}
fn wgslFindStructVar(ex: *WgslExec, name: []const u8) ?*WgslStructVar {
    var i = ex.struct_var_len;
    while (i > 0) {
        i -= 1;
        if (nameEq(nameSlice(&ex.struct_vars[i].name), name)) return &ex.struct_vars[i];
    }
    return null;
}
fn wgslDeclareStructVar(ex: *WgslExec, name: []const u8, def_idx: i32) ?*WgslStructVar {
    if (wgslFindStructVar(ex, name)) |v| {
        v.def_idx = def_idx;
        for (0..10) |i| v.fields[i] = .{};
        return v;
    }
    if (ex.struct_var_len >= 24) return null;
    var v = WgslStructVar{ .def_idx = def_idx };
    copyName(&v.name, name);
    ex.struct_vars[ex.struct_var_len] = v;
    ex.struct_var_len += 1;
    return &ex.struct_vars[ex.struct_var_len - 1];
}
fn wgslStructFieldIndex(ex: *WgslExec, def_idx: i32, name: []const u8) i32 {
    if (def_idx < 0 or def_idx >= @as(i32, @intCast(ex.struct_len))) return -1;
    const def = &ex.structs[@intCast(def_idx)];
    for (0..def.field_len) |i| {
        if (nameEq(nameSlice(&def.fields[i].name), name)) return @intCast(i);
    }
    return -1;
}
fn wgslSharedFind(shared: *WgslShared, name: []const u8) ?*WgslSharedVar {
    for (0..shared.len) |i| {
        if (nameEq(nameSlice(&shared.vars[i].name), name)) return &shared.vars[i];
    }
    return null;
}
fn wgslParseSharedDecls(src: [*]const u8, len: usize, shared: *WgslShared) void {
    if (shared.len > 0) return;
    var search: usize = 0;
    while (findSubstr(src, len, "var<workgroup>", search)) |si| {
        search = si + 14;
        var p = si + 14;
        while (p < len and (src[p] == ' ' or src[p] == '\t' or src[p] == '\n' or src[p] == '\r')) p += 1;
        const ns = p;
        while (p < len and (isAlpha(src[p]) or isDigit(src[p]))) p += 1;
        if (p == ns) continue;
        const vname = src[ns..p];
        while (p < len and src[p] != ':') p += 1;
        if (p < len) p += 1;
        const ts = p;
        while (p < len and src[p] != ';' and src[p] != '=') p += 1;
        const type_slice = src[ts..p];
        if (shared.len >= 12) break;
        var v = WgslSharedVar{};
        copyName(&v.name, vname);
        v.elem_n = wgslTypeN(type_slice);
        v.is_float = containsCi(type_slice, "f32") or containsCi(type_slice, "vec2f") or containsCi(type_slice, "vec3f") or containsCi(type_slice, "vec4f");
        v.count = v.elem_n;
        if (containsCi(type_slice, "array")) {
            var last_num: usize = 0;
            var q: usize = 0;
            while (q < type_slice.len) {
                if (isDigit(type_slice[q])) {
                    var num: usize = 0;
                    while (q < type_slice.len and isDigit(type_slice[q])) : (q += 1) num = num * 10 + (type_slice[q] - '0');
                    last_num = num;
                } else q += 1;
            }
            if (last_num > 0) v.count = last_num * v.elem_n;
        }
        if (v.count > 256) v.count = 256;
        if (v.count == 0) v.count = 1;
        shared.vars[shared.len] = v;
        shared.len += 1;
        search = p;
    }
}
fn sharedRead(v: *WgslSharedVar, offset: usize) Value {
    var r = Value{ .n = v.elem_n };
    for (0..v.elem_n) |k| {
        const idx = offset + k;
        if (idx >= 256) break;
        r.v[k] = if (v.is_float) @bitCast(v.data[idx]) else @floatFromInt(@as(i32, @bitCast(v.data[idx])));
    }
    return r;
}
fn sharedWrite(v: *WgslSharedVar, offset: usize, value: Value) void {
    for (0..v.elem_n) |k| {
        const idx = offset + k;
        if (idx >= 256) break;
        const fv = if (value.n == 1) value.v[0] else value.v[k];
        v.data[idx] = if (v.is_float) @bitCast(fv) else @bitCast(safeCInt(fv));
    }
}
fn wgslInitGlobals(ex: *WgslExec) void {
    wgslParseStructs(ex);
    const saved_pos = ex.pos;
    const first_fn = findSubstr(ex.src, ex.len, "fn ", 0) orelse ex.len;
    var search: usize = 0;
    while (findSubstr(ex.src, ex.len, "var<private>", search)) |si| {
        search = si + 12;
        var p = si + 12;
        while (p < ex.len and (ex.src[p] == ' ' or ex.src[p] == '\t' or ex.src[p] == '\n')) p += 1;
        const ns = p;
        while (p < ex.len and (isAlpha(ex.src[p]) or isDigit(ex.src[p]))) p += 1;
        if (p == ns) continue;
        var name_buf: [48]u8 = @splat(0);
        copyName(&name_buf, ex.src[ns..p]);
        var value = Value{};
        var scan = p;
        while (scan < ex.len and ex.src[scan] != ';' and ex.src[scan] != '=') scan += 1;
        if (scan < ex.len and ex.src[scan] == '=') {
            ex.pos = scan + 1;
            value = wgslExpr(ex);
        }
        wgslDeclare(ex, nameSlice(&name_buf), value);
        search = scan;
    }
    search = 0;
    while (findSubstr(ex.src, first_fn, "const ", search)) |si| {
        search = si + 6;
        if (si > 0 and (isAlpha(ex.src[si - 1]) or isDigit(ex.src[si - 1]))) continue;
        var p = si + 6;
        while (p < first_fn and (ex.src[p] == ' ' or ex.src[p] == '\t')) p += 1;
        const ns = p;
        while (p < first_fn and (isAlpha(ex.src[p]) or isDigit(ex.src[p]))) p += 1;
        if (p == ns) continue;
        var name_buf: [48]u8 = @splat(0);
        copyName(&name_buf, ex.src[ns..p]);
        var scan = p;
        var depth: i32 = 0;
        while (scan < first_fn) {
            const ch = ex.src[scan];
            if (ch == '<' or ch == '(' or ch == '[') depth += 1;
            if (ch == '>' or ch == ')' or ch == ']') depth -= 1;
            if ((ch == '=' or ch == ';') and depth <= 0) break;
            scan += 1;
        }
        if (scan < first_fn and ex.src[scan] == '=') {
            ex.pos = scan + 1;
            const value = wgslExpr(ex);
            wgslDeclare(ex, nameSlice(&name_buf), value);
            search = ex.pos;
        } else {
            search = scan;
        }
    }
    ex.pos = saved_pos;
}
fn wgslBindingFor(ex: *WgslExec, name: []const u8) ?*WgslBinding {
    for (0..ex.binding_len) |i| {
        if (nameEq(nameSlice(&ex.bindings[i].name), name)) return &ex.bindings[i];
    }
    return null;
}
fn wgslBindEntry(ex: *WgslExec, binding: c_int) ?*GpuBindEntry {
    const g = ex.bind orelse return null;
    for (0..g.len) |i| {
        if (g.entries[i].binding == binding) return &g.entries[i];
    }
    if (g.len > 0 and binding == 0) return &g.entries[0];
    return null;
}
fn wgslBufferFloat(ex: *WgslExec, b: *WgslBinding, byte_off: usize) f32 {
    const entry = wgslBindEntry(ex, b.binding) orelse return 0;
    const buf = gpuBuffer(ex.dev, entry.buffer) orelse return 0;
    const data = buf.data orelse return 0;
    const off = entry.offset + byte_off;
    if (off + 4 > buf.len) return 0;
    return @as(*align(1) const f32, @ptrCast(data + off)).*;
}
fn wgslBufferWriteFloat(ex: *WgslExec, b: *WgslBinding, byte_off: usize, value: f32) void {
    const entry = wgslBindEntry(ex, b.binding) orelse return;
    const buf = gpuBuffer(ex.dev, entry.buffer) orelse return;
    const data = buf.data orelse return;
    const off = entry.offset + byte_off;
    if (off + 4 > buf.len) return;
    @as(*align(1) f32, @ptrCast(data + off)).* = value;
}
fn wgslBufferRaw(ex: *WgslExec, b: *WgslBinding, byte_off: usize) u32 {
    const entry = wgslBindEntry(ex, b.binding) orelse return 0;
    const buf = gpuBuffer(ex.dev, entry.buffer) orelse return 0;
    const data = buf.data orelse return 0;
    const off = entry.offset + byte_off;
    if (off + 4 > buf.len) return 0;
    return @as(*align(1) const u32, @ptrCast(data + off)).*;
}
fn wgslBufferWriteRaw(ex: *WgslExec, b: *WgslBinding, byte_off: usize, raw: u32) void {
    const entry = wgslBindEntry(ex, b.binding) orelse return;
    const buf = gpuBuffer(ex.dev, entry.buffer) orelse return;
    const data = buf.data orelse return;
    const off = entry.offset + byte_off;
    if (off + 4 > buf.len) return;
    @as(*align(1) u32, @ptrCast(data + off)).* = raw;
}
fn wgslMatColStride(mat_n: u8) usize {
    return if (mat_n == 3) 16 else @as(usize, mat_n) * 4;
}
fn wgslReadMat(ex: *WgslExec, b: *WgslBinding, byte_off: usize, mat_n: u8) Value {
    var r = Value{ .n = mat_n, .mat_n = mat_n };
    const n: usize = mat_n;
    const stride = wgslMatColStride(mat_n);
    for (0..n) |col| {
        for (0..n) |row| {
            r.v[col * n + row] = wgslBufferFloat(ex, b, byte_off + col * stride + row * 4);
        }
    }
    return r;
}
fn wgslReadElem(ex: *WgslExec, b: *WgslBinding, index: usize) Value {
    if (b.mat_n > 0 and b.is_array) return wgslReadMat(ex, b, index * b.elem_size, b.mat_n);
    var r = Value{};
    r.n = if (b.elem_size >= 16) 4 else if (b.elem_size == 8) 2 else 1;
    const cnt: usize = r.n;
    for (0..cnt) |i| {
        r.v[i] = if (b.is_int) @floatFromInt(@as(i32, @bitCast(wgslBufferRaw(ex, b, index * b.elem_size + i * 4)))) else wgslBufferFloat(ex, b, index * b.elem_size + i * 4);
    }
    return r;
}
fn wgslWriteElem(ex: *WgslExec, b: *WgslBinding, index: usize, value: Value) void {
    const cnt: usize = if (b.elem_size >= 16) 4 else if (b.elem_size == 8) 2 else 1;
    for (0..cnt) |i| {
        const v = if (value.n == 1) value.v[0] else value.v[i];
        if (b.is_int) {
            wgslBufferWriteRaw(ex, b, index * b.elem_size + i * 4, @bitCast(safeCInt(v)));
        } else {
            wgslBufferWriteFloat(ex, b, index * b.elem_size + i * 4, v);
        }
    }
}
fn wgslSampleLevel(tex: *GpuTexture, level: c_int, u_in: f32, v_in: f32, filter: c_int, wrap_u: c_int, wrap_v: c_int) Value {
    var r = Value{ .n = 4 };
    r.v[3] = 1;
    const px = gpuMipPixels(tex, level) orelse return r;
    const mw = gpuMipDim(tex.w, level);
    const mh = gpuMipDim(tex.h, level);
    if (mw <= 0 or mh <= 0) return r;
    var u = u_in;
    var v = v_in;
    if (wrap_u == 1) u = u - floorf(u);
    if (wrap_u == 2) {
        const m = u - 2.0 * floorf(u * 0.5);
        u = if (m > 1) 2.0 - m else m;
    }
    if (wrap_v == 1) v = v - floorf(v);
    if (wrap_v == 2) {
        const m = v - 2.0 * floorf(v * 0.5);
        v = if (m > 1) 2.0 - m else m;
    }
    u = clampf(u, 0, 1);
    v = clampf(v, 0, 1);
    if (filter == 0) {
        var ix: i64 = safeI64(floorf(u * @as(f32, @floatFromInt(mw))));
        var iy: i64 = safeI64(floorf(v * @as(f32, @floatFromInt(mh))));
        if (ix >= mw) ix = mw - 1;
        if (iy >= mh) iy = mh - 1;
        if (ix < 0) ix = 0;
        if (iy < 0) iy = 0;
        const nidx = @as(usize, @intCast(iy)) * @as(usize, @intCast(mw)) + @as(usize, @intCast(ix));
        if (gpuLevelWideValue(tex, level, nidx)) |wv| return wv;
        const nearest = unpack32(px[nidx]);
        if (gpuIsSrgbFormat(tex.format)) return glSrgbDecodeValue(nearest);
        return nearest;
    }
    const fx = u * @as(f32, @floatFromInt(mw)) - 0.5;
    const fy = v * @as(f32, @floatFromInt(mh)) - 0.5;
    const x0 = floorf(fx);
    const y0 = floorf(fy);
    const tx = fx - x0;
    const ty = fy - y0;
    var out = Value{ .n = 4 };
    for (0..2) |j| {
        for (0..2) |i| {
            var ix: i64 = @as(i64, @intFromFloat(x0)) + @as(i64, @intCast(i));
            var iy: i64 = @as(i64, @intFromFloat(y0)) + @as(i64, @intCast(j));
            if (wrap_u == 1) ix = @mod(ix, @as(i64, mw)) else {
                if (ix < 0) ix = 0;
                if (ix >= mw) ix = mw - 1;
            }
            if (wrap_v == 1) iy = @mod(iy, @as(i64, mh)) else {
                if (iy < 0) iy = 0;
                if (iy >= mh) iy = mh - 1;
            }
            const wgt = (if (i == 0) 1.0 - tx else tx) * (if (j == 0) 1.0 - ty else ty);
            const tidx = @as(usize, @intCast(iy)) * @as(usize, @intCast(mw)) + @as(usize, @intCast(ix));
            var col = gpuLevelWideValue(tex, level, tidx) orelse unpack32(px[tidx]);
            if (gpuIsSrgbFormat(tex.format)) col = glSrgbDecodeValue(col);
            for (0..4) |k| out.v[k] += col.v[k] * wgt;
        }
    }
    return out;
}
fn wgslSampleTextureLod(ex: *WgslExec, tex_name: []const u8, samp_name: []const u8, uv: Value, lod_in: f32, mode: c_int) Value {
    var r = Value{ .n = 4 };
    r.v[3] = 1;
    const b = wgslBindingFor(ex, tex_name) orelse return r;
    const entry = wgslBindEntry(ex, b.binding) orelse return r;
    const tex = gpuTexture(ex.dev, entry.texture) orelse return r;
    if (tex.pixels == null or tex.w <= 0 or tex.h <= 0) return r;
    var smp_found: ?*GpuSampler = null;
    if (samp_name.len > 0) {
        if (wgslBindingFor(ex, samp_name)) |sb| {
            if (wgslBindEntry(ex, sb.binding)) |se| {
                if (se.sampler != 0) smp_found = gpuSampler(ex.dev, se.sampler);
            }
        }
    }
    if (smp_found == null and ex.bind != null) {
        const g = ex.bind orelse unreachable;
        for (0..g.len) |i| {
            if (g.entries[i].sampler != 0) {
                if (gpuSampler(ex.dev, g.entries[i].sampler)) |smp| smp_found = smp;
            }
        }
    }
    var sampler_mag: c_int = 1;
    var sampler_min: c_int = 1;
    var sampler_mipmap: c_int = 1;
    var wrap_u: c_int = 0;
    var wrap_v: c_int = 0;
    var lod_min: f32 = 0;
    var lod_max: f32 = 32;
    var max_aniso: c_int = 1;
    if (smp_found) |smp| {
        sampler_mag = smp.mag;
        sampler_min = smp.min;
        sampler_mipmap = smp.mipmap;
        wrap_u = smp.wrap_u;
        wrap_v = smp.wrap_v;
        lod_min = smp.lod_min;
        lod_max = smp.lod_max;
        max_aniso = smp.max_anisotropy;
    }
    if (tex.mip_levels > 1 and tex.mip_dirty and !tex.mip_manual) _ = gpuGenerateMips(null, tex);
    var lod: f32 = 0;
    if (mode == 1 or mode == 3) {
        lod = lod_in;
    } else if (mode == 4) {
        const grad_rho = lod_in * @as(f32, @floatFromInt(if (tex.w > tex.h) tex.w else tex.h));
        if (grad_rho > 1) lod = logf(grad_rho) / 0.6931471805599453;
    } else {
        const fw = @as(f32, @floatFromInt(tex.w));
        const fh = @as(f32, @floatFromInt(tex.h));
        const rho_x = @sqrt((ex.dev.cur_uv_dx[0] * fw) * (ex.dev.cur_uv_dx[0] * fw) + (ex.dev.cur_uv_dx[1] * fh) * (ex.dev.cur_uv_dx[1] * fh));
        const rho_y = @sqrt((ex.dev.cur_uv_dy[0] * fw) * (ex.dev.cur_uv_dy[0] * fw) + (ex.dev.cur_uv_dy[1] * fh) * (ex.dev.cur_uv_dy[1] * fh));
        var rho = if (rho_x > rho_y) rho_x else rho_y;
        if (max_aniso > 1 and rho > 0) {
            const rho_min = if (rho_x < rho_y) rho_x else rho_y;
            if (rho_min > 0) {
                var ratio = rho / rho_min;
                const cap = @as(f32, @floatFromInt(max_aniso));
                if (ratio > cap) ratio = cap;
                if (ratio > 1) rho = rho / ratio;
            }
        }
        if (rho > 1) lod = logf(rho) / 0.6931471805599453;
        if (mode == 2) lod += lod_in;
    }
    const max_level: f32 = @floatFromInt(tex.mip_levels - 1);
    lod = clampf(lod, lod_min, lod_max);
    lod = clampf(lod, 0, max_level);
    if (mode == 3) {
        return wgslSampleLevel(tex, safeCInt(@round(clampf(lod, -64, 64))), uv.v[0], uv.v[1], 0, 0, 0);
    }
    const filter: c_int = if (lod <= 0) sampler_mag else sampler_min;
    if (tex.mip_levels <= 1 or sampler_mipmap == 0) {
        const level: c_int = safeCInt(@round(clampf(lod, -64, 64)));
        return wgslSampleLevel(tex, level, uv.v[0], uv.v[1], filter, wrap_u, wrap_v);
    }
    const level0: c_int = safeCInt(floorf(clampf(lod, -64, 64)));
    const frac = lod - floorf(lod);
    const c0 = wgslSampleLevel(tex, level0, uv.v[0], uv.v[1], filter, wrap_u, wrap_v);
    if (frac <= 0 or level0 >= tex.mip_levels - 1) return c0;
    const c1 = wgslSampleLevel(tex, level0 + 1, uv.v[0], uv.v[1], filter, wrap_u, wrap_v);
    var out = Value{ .n = 4 };
    for (0..4) |k| out.v[k] = c0.v[k] + (c1.v[k] - c0.v[k]) * frac;
    return out;
}
fn wgslSampleTexture(ex: *WgslExec, tex_name: []const u8, uv: Value) Value {
    return wgslSampleTextureLod(ex, tex_name, "", uv, 0, 0);
}
fn wgslExpr(ex: *WgslExec) Value {
    return wgslBinary(ex, 0);
}
fn wgslBinary(ex: *WgslExec, min_prec: c_int) Value {
    var left = wgslUnary(ex);
    while (true) {
        if (ex.budget == 0) return left;
        ex.budget -= 1;
        const saved = ex.pos;
        wgslSkipWs(ex);
        var op: c_int = 0;
        var prec: c_int = 0;
        if (wgslEat(ex, "||")) {
            op = OP.or_op;
            prec = 1;
        } else if (wgslEat(ex, "&&")) {
            op = OP.and_op;
            prec = 2;
        } else if (wgslEat(ex, "==")) {
            op = OP.eq;
            prec = 3;
        } else if (wgslEat(ex, "!=")) {
            op = OP.ne;
            prec = 3;
        } else if (wgslEat(ex, "<=")) {
            op = OP.le;
            prec = 4;
        } else if (wgslEat(ex, ">=")) {
            op = OP.ge;
            prec = 4;
        } else if (wgslEat(ex, "<<")) {
            op = OP.shl;
            prec = 5;
        } else if (wgslEat(ex, ">>")) {
            op = OP.shr;
            prec = 5;
        } else if (wgslEat(ex, "<")) {
            op = OP.lt;
            prec = 4;
        } else if (wgslEat(ex, ">")) {
            op = OP.gt;
            prec = 4;
        } else if (wgslEat(ex, "+")) {
            op = OP.add;
            prec = 6;
        } else if (wgslEat(ex, "-")) {
            op = OP.sub;
            prec = 6;
        } else if (wgslEat(ex, "*")) {
            op = OP.mul;
            prec = 7;
        } else if (wgslEat(ex, "/")) {
            op = OP.div;
            prec = 7;
        } else if (wgslEat(ex, "%")) {
            op = OP.mod;
            prec = 7;
        } else if (wgslEat(ex, "|")) {
            op = OP.bit_or;
            prec = 2;
        } else if (wgslEat(ex, "^")) {
            op = OP.bit_xor;
            prec = 2;
        } else if (wgslEat(ex, "&")) {
            op = OP.bit_and;
            prec = 2;
        } else {
            ex.pos = saved;
            break;
        }
        if (prec < min_prec) {
            ex.pos = saved;
            break;
        }
        const right = wgslBinary(ex, prec + 1);
        left = applyBinary(op, left, right);
    }
    return left;
}
fn wgslUnary(ex: *WgslExec) Value {
    if (wgslEat(ex, "++") or wgslEat(ex, "--")) {
        const delta: f32 = if (ex.src[ex.pos - 1] == '+') 1 else -1;
        var name_buf: [48]u8 = @splat(0);
        const name = wgslIdent(ex, &name_buf);
        if (wgslFindVar(ex, name)) |v| {
            v.value.v[0] += delta;
            return v.value;
        }
        return scalar(0);
    }
    if (wgslEat(ex, "-")) {
        var v = wgslUnary(ex);
        for (0..v.n) |i| {
            v.v[i] = -v.v[i];
            if (v.has_u) v.u[i] = 0 -% v.u[i];
        }
        return v;
    }
    if (wgslEat(ex, "!")) {
        var v = wgslUnary(ex);
        for (0..v.n) |i| v.v[i] = if (v.v[i] == 0) 1 else 0;
        return v;
    }
    if (wgslEat(ex, "~")) {
        var v = wgslUnary(ex);
        for (0..v.n) |i| {
            if (v.has_u) {
                v.u[i] = ~v.u[i];
                v.v[i] = @floatFromInt(@as(i32, @bitCast(v.u[i])));
            } else {
                v.v[i] = @floatFromInt(~safeI64(v.v[i]));
            }
        }
        return v;
    }
    if (wgslEat(ex, "+")) return wgslUnary(ex);
    return wgslPostfix(ex);
}
fn wgslPostfix(ex: *WgslExec) Value {
    var v = wgslPrimary(ex);
    while (true) {
        if (wgslEat(ex, ".")) {
            var name_buf: [48]u8 = @splat(0);
            const member = wgslIdent(ex, &name_buf);
            if (nameEq(member, "old_value")) {
                v = scalar(v.v[0]);
                continue;
            }
            if (nameEq(member, "exchanged")) {
                v = scalar(v.v[1]);
                continue;
            }
            if (ex.has_ret_struct and (nameEq(member, "fract") or nameEq(member, "exp") or nameEq(member, "whole"))) {
                v = if (nameEq(member, "fract")) ex.ret_struct.fields[0] else ex.ret_struct.fields[1];
                continue;
            }
            if (member.len > 0 and member.len <= 4) {
                var all_swizzle = true;
                for (0..member.len) |i| {
                    const ch = member[i];
                    if (!(ch == 'x' or ch == 'y' or ch == 'z' or ch == 'w' or ch == 'r' or ch == 'g' or ch == 'b' or ch == 'a')) all_swizzle = false;
                }
                if (all_swizzle) {
                    var r = Value{ .n = @intCast(member.len), .has_u = v.has_u, .u_signed = v.u_signed };
                    for (0..member.len) |i| {
                        const si = swizzleIndex(member[i]);
                        r.v[i] = if (si >= 0 and si < 4) v.v[@intCast(si)] else 0;
                        r.u[i] = if (si >= 0 and si < 4) valueBits(v, @intCast(si)) else 0;
                    }
                    v = r;
                    continue;
                }
            }
            v = scalar(0);
            continue;
        }
        if (wgslEat(ex, "[")) {
            const idx = wgslExpr(ex);
            _ = wgslEat(ex, "]");
            var ii: i64 = safeI64(idx.v[0]);
            if (ii < 0) ii = 0;
            if (ii >= v.n) ii = v.n - 1;
            if (v.mat_n > 0) {
                const n: usize = v.mat_n;
                var r = Value{ .n = @intCast(n) };
                for (0..n) |row| r.v[row] = v.v[@as(usize, @intCast(ii)) * n + row];
                v = r;
            } else if (v.has_u) {
                const signed = v.u_signed;
                v = bitsValue(v.u[@intCast(ii)]);
                v.u_signed = signed;
                if (signed) v.v[0] = @floatFromInt(@as(i32, @bitCast(v.u[0]))) else v.v[0] = @floatFromInt(v.u[0]);
            } else {
                v = scalar(v.v[@intCast(ii)]);
            }
            continue;
        }
        break;
    }
    return v;
}
const WgslPtr = struct {
    kind: c_int = 0,
    binding: ?*WgslBinding = null,
    shared_var: ?*WgslSharedVar = null,
    name: [48]u8 = @splat(0),
    offset: usize = 0,
    index: usize = 0,
    has_index: bool = false,
    member: i32 = -1,
};
fn wgslPtrReadRaw(ex: *WgslExec, ptr: WgslPtr) u32 {
    if (ptr.kind == 1) {
        const v = ptr.shared_var orelse return 0;
        if (ptr.offset >= 256) return 0;
        return v.data[ptr.offset];
    }
    if (ptr.kind == 2) {
        if (wgslFindVar(ex, nameSlice(&ptr.name))) |v| {
            const idx: usize = if (ptr.member >= 0) @intCast(ptr.member) else if (ptr.has_index) ptr.index else 0;
            if (idx < 4) return @bitCast(safeCInt(v.value.v[idx]));
        }
        return 0;
    }
    const b = ptr.binding orelse return 0;
    const entry = wgslBindEntry(ex, b.binding) orelse return 0;
    const buf = gpuBuffer(ex.dev, entry.buffer) orelse return 0;
    const data = buf.data orelse return 0;
    var byte_off = entry.offset + ptr.offset;
    if (ptr.has_index) byte_off += ptr.index * b.elem_size;
    if (ptr.member >= 0) byte_off += @as(usize, @intCast(ptr.member)) * 4;
    if (byte_off + 4 > buf.len) return 0;
    return @as(*align(1) const u32, @ptrCast(data + byte_off)).*;
}
fn wgslPtrWriteRaw(ex: *WgslExec, ptr: WgslPtr, raw: u32) void {
    if (ptr.kind == 1) {
        const v = ptr.shared_var orelse return;
        if (ptr.offset < 256) v.data[ptr.offset] = raw;
        return;
    }
    if (ptr.kind == 2) {
        if (wgslFindVar(ex, nameSlice(&ptr.name))) |v| {
            const idx: usize = if (ptr.member >= 0) @intCast(ptr.member) else if (ptr.has_index) ptr.index else 0;
            if (idx < 4) v.value.v[idx] = @floatFromInt(@as(i32, @bitCast(raw)));
        }
        return;
    }
    const b = ptr.binding orelse return;
    const entry = wgslBindEntry(ex, b.binding) orelse return;
    const buf = gpuBuffer(ex.dev, entry.buffer) orelse return;
    const data = buf.data orelse return;
    var byte_off = entry.offset + ptr.offset;
    if (ptr.has_index) byte_off += ptr.index * b.elem_size;
    if (ptr.member >= 0) byte_off += @as(usize, @intCast(ptr.member)) * 4;
    if (byte_off + 4 > buf.len) return;
    @as(*align(1) u32, @ptrCast(data + byte_off)).* = raw;
}
fn wgslParsePointer(ex: *WgslExec, out: *WgslPtr) bool {
    _ = wgslEat(ex, "&");
    var name_buf: [48]u8 = @splat(0);
    const name = wgslIdent(ex, &name_buf);
    if (name.len == 0) return false;
    var ptr = WgslPtr{};
    copyName(&ptr.name, name);
    if (ex.shared) |shared| {
        if (wgslSharedFind(shared, name)) |sv| {
            ptr.kind = 1;
            ptr.shared_var = sv;
        }
    }
    if (ptr.kind == 0) {
        if (wgslBindingFor(ex, name)) |b| {
            ptr.kind = 0;
            ptr.binding = b;
        } else {
            ptr.kind = 2;
        }
    }
    if (wgslEat(ex, "[")) {
        const idx = wgslExpr(ex);
        _ = wgslEat(ex, "]");
        ptr.has_index = true;
        ptr.index = safeUnit(idx.v[0]);
        if (ptr.kind == 1) ptr.offset = ptr.index * (ptr.shared_var orelse unreachable).elem_n;
    }
    if (wgslEat(ex, ".")) {
        var member_buf: [48]u8 = @splat(0);
        const member = wgslIdent(ex, &member_buf);
        if (member.len == 1 and swizzleIndex(member[0]) >= 0) {
            ptr.member = swizzleIndex(member[0]);
            if (ptr.kind == 1) ptr.offset += @intCast(ptr.member);
        } else {
            for (0..ex.field_len) |fi| {
                if (nameEq(nameSlice(&ex.fields[fi].name), member)) ptr.offset = ex.fields[fi].offset;
            }
            if (wgslEat(ex, "[")) {
                const idx = wgslExpr(ex);
                _ = wgslEat(ex, "]");
                ptr.has_index = true;
                ptr.index = safeUnit(idx.v[0]);
            }
            if (wgslEat(ex, ".")) {
                var m2: [48]u8 = @splat(0);
                const member2 = wgslIdent(ex, &m2);
                if (member2.len == 1) ptr.member = swizzleIndex(member2[0]);
            }
        }
    }
    out.* = ptr;
    return true;
}
fn wgslAtomicCall(ex: *WgslExec, name: []const u8) Value {
    var ptr = WgslPtr{};
    if (!wgslParsePointer(ex, &ptr)) return scalar(0);
    if (nameEq(name, "workgroupUniformLoad")) {
        _ = wgslEat(ex, ")");
        if (ptr.kind == 1) {
            const v = ptr.shared_var orelse return scalar(0);
            return sharedRead(v, ptr.offset);
        }
        return scalar(@floatFromInt(@as(i32, @bitCast(wgslPtrReadRaw(ex, ptr)))));
    }
    if (nameEq(name, "atomicLoad")) {
        _ = wgslEat(ex, ")");
        return scalar(@floatFromInt(@as(i32, @bitCast(wgslPtrReadRaw(ex, ptr)))));
    }
    _ = wgslEat(ex, ",");
    const arg = wgslExpr(ex);
    const old = wgslPtrReadRaw(ex, ptr);
    const old_i: i32 = @bitCast(old);
    const arg_i: i32 = safeCInt(arg.v[0]);
    if (nameEq(name, "atomicStore")) {
        wgslPtrWriteRaw(ex, ptr, @bitCast(arg_i));
        _ = wgslEat(ex, ")");
        return scalar(0);
    }
    if (nameEq(name, "atomicCompareExchangeWeak")) {
        _ = wgslEat(ex, ",");
        const val = wgslExpr(ex);
        _ = wgslEat(ex, ")");
        const exchanged = old_i == arg_i;
        if (exchanged) wgslPtrWriteRaw(ex, ptr, @bitCast(safeCInt(val.v[0])));
        var r = Value{ .n = 2 };
        r.v[0] = @floatFromInt(old_i);
        r.v[1] = if (exchanged) 1 else 0;
        return r;
    }
    _ = wgslEat(ex, ")");
    const new_i: i32 = if (nameEq(name, "atomicAdd")) old_i +% arg_i else if (nameEq(name, "atomicSub")) old_i -% arg_i else if (nameEq(name, "atomicAnd")) old_i & arg_i else if (nameEq(name, "atomicOr")) old_i | arg_i else if (nameEq(name, "atomicXor")) old_i ^ arg_i else if (nameEq(name, "atomicMin")) @min(old_i, arg_i) else if (nameEq(name, "atomicMax")) @max(old_i, arg_i) else if (nameEq(name, "atomicExchange")) arg_i else old_i;
    wgslPtrWriteRaw(ex, ptr, @bitCast(new_i));
    return scalar(@floatFromInt(old_i));
}
fn wgslFindUserFn(ex: *WgslExec, name: []const u8, params_start: *usize, params_end: *usize, body_start: *usize, body_end: *usize) bool {
    var search: usize = 0;
    while (findSubstr(ex.src, ex.len, "fn ", search)) |si| {
        search = si + 3;
        var p = si + 3;
        while (p < ex.len and (ex.src[p] == ' ' or ex.src[p] == '\t')) p += 1;
        const ns = p;
        while (p < ex.len and (isAlpha(ex.src[p]) or isDigit(ex.src[p]))) p += 1;
        if (!nameEq(ex.src[ns..p], name)) continue;
        while (p < ex.len and ex.src[p] != '(') p += 1;
        if (p >= ex.len) return false;
        params_start.* = p + 1;
        var depth: usize = 0;
        var q = p;
        while (q < ex.len) : (q += 1) {
            if (ex.src[q] == '(') depth += 1;
            if (ex.src[q] == ')') {
                depth -= 1;
                if (depth == 0) break;
            }
        }
        params_end.* = q;
        var r = q;
        while (r < ex.len and ex.src[r] != '{') r += 1;
        if (r >= ex.len) return false;
        body_start.* = r;
        depth = 0;
        var s = r;
        while (s < ex.len) : (s += 1) {
            if (ex.src[s] == '{') depth += 1;
            if (ex.src[s] == '}') {
                depth -= 1;
                if (depth == 0) break;
            }
        }
        body_end.* = if (s < ex.len) s + 1 else ex.len;
        return true;
    }
    return false;
}
fn wgslBuiltinStructDef(ex: *WgslExec, is_frexp: bool, n: u8) i32 {
    const def_name: []const u8 = if (is_frexp) "__frexp_result" else "__modf_result";
    const existing = wgslStructDefIndex(ex, def_name);
    if (existing >= 0) return existing;
    if (ex.struct_len >= 8) return -1;
    var def = WgslStructDef{};
    copyName(&def.name, def_name);
    var f0 = WgslStructField{ .n = n };
    copyName(&f0.name, "fract");
    def.fields[0] = f0;
    var f1 = WgslStructField{ .n = n };
    copyName(&f1.name, if (is_frexp) "exp" else "whole");
    def.fields[1] = f1;
    def.field_len = 2;
    ex.structs[ex.struct_len] = def;
    ex.struct_len += 1;
    return @intCast(ex.struct_len - 1);
}
fn wgslFrexpModfStruct(ex: *WgslExec, is_frexp: bool, a: Value) WgslStructVar {
    var sv = WgslStructVar{ .def_idx = wgslBuiltinStructDef(ex, is_frexp, a.n) };
    var fract = Value{ .n = a.n };
    var other = Value{ .n = a.n };
    for (0..a.n) |i| {
        const x = a.v[i];
        if (is_frexp) {
            if (x == 0 or x != x or x > 3.0e38 or x < -3.0e38) {
                fract.v[i] = x;
                other.v[i] = 0;
            } else {
                const bits: u32 = @bitCast(x);
                const biased: i32 = @intCast((bits >> 23) & 0xff);
                if (biased == 0) {
                    const scaled = x * 16777216.0;
                    const sbits: u32 = @bitCast(scaled);
                    const sbiased: i32 = @intCast((sbits >> 23) & 0xff);
                    fract.v[i] = @bitCast((sbits & 0x807fffff) | (126 << 23));
                    other.v[i] = @floatFromInt(sbiased - 126 - 24);
                } else {
                    fract.v[i] = @bitCast((bits & 0x807fffff) | (126 << 23));
                    other.v[i] = @floatFromInt(biased - 126);
                }
            }
        } else {
            const whole = truncf(x);
            fract.v[i] = x - whole;
            other.v[i] = whole;
        }
    }
    sv.fields[0] = fract;
    sv.fields[1] = other;
    return sv;
}
fn wgslTryStructExpr(ex: *WgslExec, out: *WgslStructVar) bool {
    const saved = ex.pos;
    var name_buf: [48]u8 = @splat(0);
    const name = wgslIdent(ex, &name_buf);
    if (name.len == 0) {
        ex.pos = saved;
        return false;
    }
    var name_copy: [48]u8 = @splat(0);
    copyName(&name_copy, name);
    const nm = nameSlice(&name_copy);
    if (wgslFindStructVar(ex, nm)) |sv| {
        const pk = wgslPeek(ex);
        if (pk == '.' or pk == '(' or pk == '[') {
            ex.pos = saved;
            return false;
        }
        out.* = sv.*;
        return true;
    }
    const def_idx = wgslStructDefIndex(ex, nm);
    if (def_idx >= 0 and wgslPeek(ex) == '(') {
        ex.pos += 1;
        var sv = WgslStructVar{ .def_idx = def_idx };
        var fi: usize = 0;
        if (wgslPeek(ex) != ')') {
            while (fi < 10) {
                var arg_struct = WgslStructVar{};
                if (wgslTryStructExpr(ex, &arg_struct)) {
                    sv.fields[fi] = if (arg_struct.def_idx >= 0) arg_struct.fields[0] else scalar(0);
                } else {
                    sv.fields[fi] = wgslExpr(ex);
                }
                fi += 1;
                if (!wgslEat(ex, ",")) break;
            }
        }
        _ = wgslEat(ex, ")");
        out.* = sv;
        return true;
    }
    if ((nameEq(nm, "frexp") or nameEq(nm, "modf")) and wgslPeek(ex) == '(') {
        ex.pos += 1;
        const arg = wgslExpr(ex);
        _ = wgslEat(ex, ")");
        out.* = wgslFrexpModfStruct(ex, nameEq(nm, "frexp"), arg);
        return true;
    }
    var ps: usize = 0;
    var pe: usize = 0;
    var bs: usize = 0;
    var be: usize = 0;
    if (wgslPeek(ex) == '(' and wgslFindUserFn(ex, nm, &ps, &pe, &bs, &be)) {
        ex.pos = saved;
        var name2: [48]u8 = @splat(0);
        _ = wgslIdent(ex, &name2);
        _ = wgslCallUserFn(ex, nm);
        if (ex.has_ret_struct) {
            out.* = ex.ret_struct;
            return true;
        }
        return false;
    }
    ex.pos = saved;
    return false;
}
fn wgslCallUserFn(ex: *WgslExec, name: []const u8) Value {
    var ps: usize = 0;
    var pe: usize = 0;
    var bs: usize = 0;
    var be: usize = 0;
    if (!wgslFindUserFn(ex, name, &ps, &pe, &bs, &be)) return scalar(0);
    if (ex.call_depth >= 16) return scalar(0);
    if (!wgslEat(ex, "(")) return scalar(0);
    var args: [8]Value = @splat(.{});
    var arg_structs: [8]WgslStructVar = @splat(.{});
    var arg_is_struct: [8]bool = @splat(false);
    var argc: usize = 0;
    if (wgslPeek(ex) != ')') {
        while (argc < 8) {
            var sv = WgslStructVar{};
            if (wgslTryStructExpr(ex, &sv)) {
                arg_structs[argc] = sv;
                arg_is_struct[argc] = true;
                args[argc] = sv.fields[0];
            } else {
                args[argc] = wgslExpr(ex);
            }
            argc += 1;
            if (!wgslEat(ex, ",")) break;
        }
    }
    _ = wgslEat(ex, ")");
    const saved_pos = ex.pos;
    const saved_len = ex.len;
    const saved_vars = ex.var_len;
    const saved_struct_vars = ex.struct_var_len;
    const saved_flow = ex.flow;
    const saved_ret = ex.ret;
    const saved_has_ret = ex.has_ret;
    var param_names: [8][48]u8 = @splat(@splat(0));
    var param_types: [8][48]u8 = @splat(@splat(0));
    var param_len: usize = 0;
    {
        var p = ps;
        while (p < pe and param_len < 8) {
            while (p < pe and (ex.src[p] == ' ' or ex.src[p] == '\t' or ex.src[p] == '\n' or ex.src[p] == '\r' or ex.src[p] == ',')) p += 1;
            if (p >= pe) break;
            while (p < pe and ex.src[p] == '@') {
                while (p < pe and ex.src[p] != ')') p += 1;
                if (p < pe) p += 1;
                while (p < pe and (ex.src[p] == ' ' or ex.src[p] == '\t' or ex.src[p] == '\n')) p += 1;
            }
            const ns = p;
            while (p < pe and (isAlpha(ex.src[p]) or isDigit(ex.src[p]))) p += 1;
            if (p == ns) break;
            copyName(&param_names[param_len], ex.src[ns..p]);
            while (p < pe and ex.src[p] != ':') p += 1;
            if (p < pe) p += 1;
            while (p < pe and (ex.src[p] == ' ' or ex.src[p] == '\t')) p += 1;
            const ts = p;
            var depth: i32 = 0;
            while (p < pe) {
                const ch = ex.src[p];
                if (ch == '<' or ch == '(' or ch == '[') depth += 1;
                if (ch == '>' or ch == ')' or ch == ']') depth -= 1;
                if (ch == ',' and depth <= 0) break;
                p += 1;
            }
            copyName(&param_types[param_len], ex.src[ts..p]);
            param_len += 1;
        }
    }
    for (0..param_len) |i| {
        const pname = nameSlice(&param_names[i]);
        const ptype = nameSlice(&param_types[i]);
        const def_idx = wgslStructDefIndex(ex, ptype);
        if (def_idx >= 0 and i < argc and arg_is_struct[i]) {
            if (wgslDeclareStructVar(ex, pname, def_idx)) |sv| sv.fields = arg_structs[i].fields;
        } else {
            wgslDeclare(ex, pname, wgslApplyType(if (i < argc) args[i] else scalar(0), ptype));
        }
    }
    ex.pos = bs;
    ex.len = be;
    ex.flow = 0;
    ex.has_ret = false;
    ex.has_ret_struct = false;
    ex.call_depth += 1;
    wgslExecBlock(ex);
    ex.call_depth -= 1;
    const result = ex.ret;
    const result_struct = ex.ret_struct;
    const has_struct = ex.has_ret_struct;
    ex.pos = saved_pos;
    ex.len = saved_len;
    ex.var_len = saved_vars;
    ex.struct_var_len = saved_struct_vars;
    ex.flow = saved_flow;
    ex.ret = saved_ret;
    ex.has_ret = saved_has_ret;
    ex.ret_struct = result_struct;
    ex.has_ret_struct = has_struct;
    if (has_struct) return result_struct.fields[0];
    return result;
}
fn wgslPrimary(ex: *WgslExec) Value {
    ex.has_ret_struct = false;
    wgslSkipWs(ex);
    if (ex.pos >= ex.len) return scalar(0);
    const ch = ex.src[ex.pos];
    if (ch == '(') {
        ex.pos += 1;
        const v = wgslExpr(ex);
        _ = wgslEat(ex, ")");
        return v;
    }
    if (isDigit(ch) or (ch == '.' and ex.pos + 1 < ex.len and isDigit(ex.src[ex.pos + 1]))) {
        const start = ex.pos;
        while (ex.pos < ex.len and (isDigit(ex.src[ex.pos]) or ex.src[ex.pos] == '.' or ex.src[ex.pos] == 'e' or ex.src[ex.pos] == 'E' or ex.src[ex.pos] == 'x' or ex.src[ex.pos] == 'X' or (ex.src[ex.pos] >= 'a' and ex.src[ex.pos] <= 'f') or (ex.src[ex.pos] >= 'A' and ex.src[ex.pos] <= 'F') or ex.src[ex.pos] == 'u' or ex.src[ex.pos] == 'i' or ex.src[ex.pos] == 'f' or ex.src[ex.pos] == '_')) {
            if ((ex.src[ex.pos] == 'e' or ex.src[ex.pos] == 'E') and ex.pos + 1 < ex.len and (ex.src[ex.pos + 1] == '+' or ex.src[ex.pos + 1] == '-')) ex.pos += 1;
            ex.pos += 1;
        }
        var buf: [64]u8 = @splat(0);
        var w: usize = 0;
        const is_hex = ex.pos - start > 2 and ex.src[start] == '0' and (ex.src[start + 1] == 'x' or ex.src[start + 1] == 'X');
        for (start..ex.pos) |i| {
            const cch = ex.src[i];
            if (cch == '_') continue;
            if (i + 1 == ex.pos and (cch == 'u' or (!is_hex and (cch == 'i' or cch == 'f')))) continue;
            if (w < 63) {
                buf[w] = cch;
                w += 1;
            }
        }
        if (w > 2 and buf[0] == '0' and (buf[1] == 'x' or buf[1] == 'X')) {
            var hv: u32 = 0;
            for (2..w) |hi| {
                const hc = buf[hi];
                const digit: u32 = if (hc >= '0' and hc <= '9') hc - '0' else if (hc >= 'a' and hc <= 'f') hc - 'a' + 10 else if (hc >= 'A' and hc <= 'F') hc - 'A' + 10 else break;
                hv = (hv << 4) | digit;
            }
            var hv_value = bitsValue(hv);
            hv_value.u_signed = ex.src[ex.pos - 1] == 'i' or (ex.src[ex.pos - 1] != 'u' and hv <= 0x7fffffff);
            return hv_value;
        }
        var is_int = w > 0;
        for (0..w) |di| {
            if (!isDigit(buf[di])) is_int = false;
        }
        if (is_int) {
            var iv: u64 = 0;
            for (0..w) |di| iv = iv * 10 + (buf[di] - '0');
            var iv_value = bitsValue(@intCast(iv & 0xffffffff));
            iv_value.u_signed = ex.src[ex.pos - 1] == 'i' or (ex.src[ex.pos - 1] != 'u' and iv <= 0x7fffffff);
            return iv_value;
        }
        return scalar(@floatCast(c.strtod(@ptrCast(&buf), null)));
    }
    if (isAlpha(ch)) {
        var name_buf: [48]u8 = @splat(0);
        const name = wgslIdent(ex, &name_buf);
        var name_copy: [48]u8 = @splat(0);
        copyName(&name_copy, name);
        const nm = nameSlice(&name_copy);
        if (nameEq(nm, "true")) return scalar(1);
        if (nameEq(nm, "false")) return scalar(0);
        var bitcast_target: [48]u8 = @splat(0);
        if (wgslPeek(ex) == '<' and nameEq(nm, "bitcast")) {
            ex.pos += 1;
            var tb: [48]u8 = @splat(0);
            const tname = wgslIdent(ex, &tb);
            copyName(&bitcast_target, tname);
            var depth: usize = 1;
            while (ex.pos < ex.len and depth > 0) {
                const cch = ex.src[ex.pos];
                ex.pos += 1;
                if (cch == '<') depth += 1;
                if (cch == '>') depth -= 1;
            }
        }
        if (wgslPeek(ex) == '<' and (nameEq(nm, "vec2") or nameEq(nm, "vec3") or nameEq(nm, "vec4") or nameEq(nm, "mat2x2") or nameEq(nm, "mat3x3") or nameEq(nm, "mat4x4") or nameEq(nm, "array"))) {
            var depth: usize = 0;
            while (ex.pos < ex.len) {
                const cch = ex.src[ex.pos];
                ex.pos += 1;
                if (cch == '<') depth += 1;
                if (cch == '>') {
                    depth -= 1;
                    if (depth == 0) break;
                }
            }
        }
        if (wgslPeek(ex) == '(') {
            if (nameEq(nm, "dpdx") or nameEq(nm, "dpdy") or nameEq(nm, "fwidth") or nameEq(nm, "dpdxCoarse") or nameEq(nm, "dpdyCoarse") or nameEq(nm, "fwidthCoarse") or nameEq(nm, "dpdxFine") or nameEq(nm, "dpdyFine") or nameEq(nm, "fwidthFine")) {
                ex.pos += 1;
                const a = wgslExpr(ex);
                _ = wgslEat(ex, ")");
                const idx = ex.deriv_count;
                if (idx < 16) {
                    ex.deriv_args[idx] = a;
                    ex.deriv_count += 1;
                }
                var r = a;
                for (0..16) |i| r.v[i] = 0;
                if (ex.has_deriv and idx < 16) {
                    for (0..a.n) |i| {
                        r.v[i] = if (nm[2] == 'd' and nm[3] == 'x') ex.deriv_dx[idx].v[i] else if (nm[2] == 'd' and nm[3] == 'y') ex.deriv_dy[idx].v[i] else absf(ex.deriv_dx[idx].v[i]) + absf(ex.deriv_dy[idx].v[i]);
                    }
                }
                return r;
            }
            if (nameEq(nm, "frexp") or nameEq(nm, "modf")) {
                ex.pos += 1;
                const arg = wgslExpr(ex);
                _ = wgslEat(ex, ")");
                const sv = wgslFrexpModfStruct(ex, nameEq(nm, "frexp"), arg);
                ex.ret_struct = sv;
                ex.has_ret_struct = true;
                return sv.fields[0];
            }
            if ((nm.len > 6 and nameEq(nm[0..6], "atomic")) or nameEq(nm, "workgroupUniformLoad")) {
                ex.pos += 1;
                return wgslAtomicCall(ex, nm);
            }
            {
                const def_idx = wgslStructDefIndex(ex, nm);
                if (def_idx >= 0) {
                    ex.pos += 1;
                    var sv = WgslStructVar{ .def_idx = def_idx };
                    var fi: usize = 0;
                    if (wgslPeek(ex) != ')') {
                        while (fi < 10) {
                            sv.fields[fi] = wgslExpr(ex);
                            fi += 1;
                            if (!wgslEat(ex, ",")) break;
                        }
                    }
                    _ = wgslEat(ex, ")");
                    ex.ret_struct = sv;
                    ex.has_ret_struct = true;
                    return sv.fields[0];
                }
                var ps: usize = 0;
                var pe: usize = 0;
                var bs: usize = 0;
                var be: usize = 0;
                if (wgslFindUserFn(ex, nm, &ps, &pe, &bs, &be)) {
                    return wgslCallUserFn(ex, nm);
                }
            }
            ex.pos += 1;
            if (nameEq(nm, "arrayLength")) {
                _ = wgslEat(ex, "&");
                var arr_buf: [48]u8 = @splat(0);
                const arr_name = wgslIdent(ex, &arr_buf);
                var arr_copy: [48]u8 = @splat(0);
                copyName(&arr_copy, arr_name);
                _ = wgslEat(ex, ")");
                if (wgslBindingFor(ex, nameSlice(&arr_copy))) |b| {
                    if (wgslBindEntry(ex, b.binding)) |entry| {
                        if (gpuBuffer(ex.dev, entry.buffer)) |buf| {
                            const bytes: usize = if (entry.size > 0) entry.size else if (buf.len > entry.offset) buf.len - entry.offset else 0;
                            const elem: usize = if (b.elem_size > 0) b.elem_size else 4;
                            return bitsValue(@intCast(bytes / elem));
                        }
                    }
                }
                return bitsValue(0);
            }
            if (nameEq(nm, "textureGather") or nameEq(nm, "textureGatherCompare") or nameEq(nm, "textureSampleCompare") or nameEq(nm, "textureSampleCompareLevel")) {
                var component: usize = 0;
                if (nameEq(nm, "textureGather")) {
                    const cv = wgslExpr(ex);
                    component = safeUnit(cv.v[0]);
                    if (component > 3) component = 3;
                    _ = wgslEat(ex, ",");
                }
                var gtex_buf: [48]u8 = @splat(0);
                const gtex_name = wgslIdent(ex, &gtex_buf);
                var gtex_copy: [48]u8 = @splat(0);
                copyName(&gtex_copy, gtex_name);
                _ = wgslEat(ex, ",");
                var gsamp_buf: [48]u8 = @splat(0);
                const gsamp_name = wgslIdent(ex, &gsamp_buf);
                var gsamp_copy: [48]u8 = @splat(0);
                copyName(&gsamp_copy, gsamp_name);
                _ = wgslEat(ex, ",");
                const guv = wgslExpr(ex);
                var depth: f32 = 0;
                var have_depth = false;
                while (wgslEat(ex, ",")) {
                    const ev = wgslExpr(ex);
                    if (!have_depth) {
                        depth = ev.v[0];
                        have_depth = true;
                    }
                }
                _ = wgslEat(ex, ")");
                if (nameEq(nm, "textureSampleCompare") or nameEq(nm, "textureSampleCompareLevel")) {
                    const sampled = wgslSampleTextureLod(ex, nameSlice(&gtex_copy), nameSlice(&gsamp_copy), guv, 0, 0);
                    return scalar(if (depth <= sampled.v[0]) 1 else 0);
                }
                var tw: f32 = 1;
                var th: f32 = 1;
                if (wgslBindingFor(ex, nameSlice(&gtex_copy))) |b| {
                    if (wgslBindEntry(ex, b.binding)) |entry| {
                        if (gpuTexture(ex.dev, entry.texture)) |tex| {
                            if (tex.w > 0) tw = @floatFromInt(tex.w);
                            if (tex.h > 0) th = @floatFromInt(tex.h);
                        }
                    }
                }
                const offsets = [4][2]f32{ .{ -0.5, 0.5 }, .{ 0.5, 0.5 }, .{ 0.5, -0.5 }, .{ -0.5, -0.5 } };
                var r = Value{ .n = 4 };
                for (0..4) |i| {
                    var ouv = guv;
                    ouv.v[0] += offsets[i][0] / tw;
                    ouv.v[1] += offsets[i][1] / th;
                    const sampled = wgslSampleTextureLod(ex, nameSlice(&gtex_copy), nameSlice(&gsamp_copy), ouv, 0, 0);
                    r.v[i] = if (nameEq(nm, "textureGatherCompare")) (if (depth <= sampled.v[0]) @as(f32, 1) else @as(f32, 0)) else sampled.v[component];
                }
                return r;
            }
            if (nameEq(nm, "textureSample") or nameEq(nm, "textureSampleLevel") or nameEq(nm, "textureSampleBias") or nameEq(nm, "textureSampleGrad") or nameEq(nm, "textureLoad")) {
                var tex_buf: [48]u8 = @splat(0);
                const tex_name = wgslIdent(ex, &tex_buf);
                var tex_copy: [48]u8 = @splat(0);
                copyName(&tex_copy, tex_name);
                var samp_copy: [48]u8 = @splat(0);
                _ = wgslEat(ex, ",");
                if (!nameEq(nm, "textureLoad")) {
                    var samp_buf: [48]u8 = @splat(0);
                    const samp_name = wgslIdent(ex, &samp_buf);
                    copyName(&samp_copy, samp_name);
                    _ = wgslEat(ex, ",");
                }
                var uv = wgslExpr(ex);
                var extra: f32 = 0;
                var has_extra = false;
                var extra2: f32 = 0;
                var has_extra2 = false;
                var grad_rho: f32 = 0;
                while (wgslEat(ex, ",")) {
                    const ev = wgslExpr(ex);
                    if (!has_extra) {
                        extra = ev.v[0];
                        has_extra = true;
                    } else if (!has_extra2) {
                        extra2 = ev.v[0];
                        has_extra2 = true;
                    }
                    var ev_len_sq: f32 = 0;
                    for (0..2) |k| {
                        if (ev.v[k] == ev.v[k]) ev_len_sq += ev.v[k] * ev.v[k];
                    }
                    grad_rho = @max(grad_rho, @sqrt(ev_len_sq));
                }
                _ = wgslEat(ex, ")");
                if (nameEq(nm, "textureLoad")) {
                    var level: c_int = if (has_extra2) safeCInt(extra2) else if (has_extra) safeCInt(extra) else 0;
                    var load_layer: c_int = if (has_extra2) safeCInt(extra) else if (uv.n >= 3) safeCInt(uv.v[2]) else 0;
                    if (load_layer != 0) {
                        if (level != 0) return Value{ .n = 4 };
                        if (wgslBindingFor(ex, nameSlice(&tex_copy))) |b| {
                            if (wgslBindEntry(ex, b.binding)) |entry| {
                                if (gpuTexture(ex.dev, entry.texture)) |tex| {
                                    const lpx = gpuLayerPtr(tex, load_layer) orelse return Value{ .n = 4 };
                                    const lx = safeCInt(uv.v[0]);
                                    const ly = safeCInt(uv.v[1]);
                                    if (lx < 0 or ly < 0 or lx >= tex.w or ly >= tex.h) return Value{ .n = 4 };
                                    const lidx = @as(usize, @intCast(ly)) * @as(usize, @intCast(tex.w)) + @as(usize, @intCast(lx));
                                    const layer_base = @as(usize, @intCast(load_layer - 1)) * @as(usize, @intCast(tex.w)) * @as(usize, @intCast(tex.h));
                                    if (gpuWideValueFrom(tex.format, tex.layer_fpixels, tex.layer_ipixels, layer_base + lidx)) |wv| return wv;
                                    var lr = unpack32(lpx[lidx]);
                                    if (gpuIsSrgbFormat(tex.format)) lr = glSrgbDecodeValue(lr);
                                    return lr;
                                }
                            }
                        }
                        return Value{ .n = 4 };
                    }
                    load_layer = 0;
                    if (wgslBindingFor(ex, nameSlice(&tex_copy))) |b| {
                        if (wgslBindEntry(ex, b.binding)) |entry| {
                            if (gpuTexture(ex.dev, entry.texture)) |tex| {
                                if (tex.sample_count > 1 and has_extra and !has_extra2) {
                                    if (safeCInt(extra) < 0 or safeCInt(extra) >= tex.sample_count) return Value{ .n = 4 };
                                    level = 0;
                                }
                                if (level < 0 or level >= tex.mip_levels) return Value{ .n = 4 };
                                const mw = gpuMipDim(tex.w, level);
                                const mh = gpuMipDim(tex.h, level);
                                if (mw > 0 and mh > 0) {
                                    if (!(uv.v[0] >= 0) or !(uv.v[1] >= 0) or uv.v[0] >= @as(f32, @floatFromInt(mw)) or uv.v[1] >= @as(f32, @floatFromInt(mh))) {
                                        return Value{ .n = 4 };
                                    }
                                    uv.v[0] = (uv.v[0] + 0.5) / @as(f32, @floatFromInt(mw));
                                    uv.v[1] = (uv.v[1] + 0.5) / @as(f32, @floatFromInt(mh));
                                }
                            }
                        }
                    }
                    return wgslSampleTextureLod(ex, nameSlice(&tex_copy), "", uv, @floatFromInt(level), 3);
                }
                if (nameEq(nm, "textureSampleLevel")) {
                    return wgslSampleTextureLod(ex, nameSlice(&tex_copy), nameSlice(&samp_copy), uv, extra, 1);
                }
                if (nameEq(nm, "textureSampleBias")) {
                    return wgslSampleTextureLod(ex, nameSlice(&tex_copy), nameSlice(&samp_copy), uv, if (extra == extra) extra else 0, 2);
                }
                if (nameEq(nm, "textureSampleGrad")) {
                    return wgslSampleTextureLod(ex, nameSlice(&tex_copy), nameSlice(&samp_copy), uv, grad_rho, 4);
                }
                return wgslSampleTextureLod(ex, nameSlice(&tex_copy), nameSlice(&samp_copy), uv, 0, 0);
            }
            if (nameEq(nm, "textureDimensions") or nameEq(nm, "textureNumLevels") or nameEq(nm, "textureNumLayers")) {
                var tex_buf: [48]u8 = @splat(0);
                const tex_name = wgslIdent(ex, &tex_buf);
                var tex_copy2: [48]u8 = @splat(0);
                copyName(&tex_copy2, tex_name);
                var level: c_int = 0;
                while (wgslEat(ex, ",")) {
                    const ev = wgslExpr(ex);
                    level = safeCInt(ev.v[0]);
                }
                _ = wgslEat(ex, ")");
                if (nameEq(nm, "textureNumLayers")) {
                    if (wgslBindingFor(ex, nameSlice(&tex_copy2))) |b| {
                        if (wgslBindEntry(ex, b.binding)) |entry| {
                            if (gpuTexture(ex.dev, entry.texture)) |tex| {
                                return scalar(@floatFromInt(if (tex.layers > 0) tex.layers else 1));
                            }
                        }
                    }
                    return scalar(1);
                }
                if (nameEq(nm, "textureNumLevels")) {
                    if (wgslBindingFor(ex, nameSlice(&tex_copy2))) |b| {
                        if (wgslBindEntry(ex, b.binding)) |entry| {
                            if (gpuTexture(ex.dev, entry.texture)) |tex| {
                                return scalar(@floatFromInt(tex.mip_levels));
                            }
                        }
                    }
                    return scalar(1);
                }
                var r = Value{ .n = 2 };
                if (wgslBindingFor(ex, nameSlice(&tex_copy2))) |b| {
                    if (wgslBindEntry(ex, b.binding)) |entry| {
                        if (gpuTexture(ex.dev, entry.texture)) |tex| {
                            if (level >= 0 and level < tex.mip_levels) {
                                r.v[0] = @floatFromInt(gpuMipDim(tex.w, level));
                                r.v[1] = @floatFromInt(gpuMipDim(tex.h, level));
                            }
                        }
                    }
                }
                return r;
            }
            var args: [8]Value = @splat(.{});
            var argc: usize = 0;
            if (wgslPeek(ex) != ')') {
                while (argc < 8) {
                    args[argc] = wgslExpr(ex);
                    argc += 1;
                    if (!wgslEat(ex, ",")) break;
                }
            }
            _ = wgslEat(ex, ")");
            if (nameEq(nm, "vec2") or nameEq(nm, "vec2f") or nameEq(nm, "vec2i") or nameEq(nm, "vec2u")) { var cv = constructValue("vec2", &args, argc); if (nameEq(nm, "vec2i") or nameEq(nm, "vec2u")) { cv.has_u = true; cv.u_signed = nameEq(nm, "vec2i"); for (0..cv.n) |ci| { if (!args[0].has_u or argc > 1) cv.u[ci] = @bitCast(safeCInt(cv.v[ci])); if (cv.u_signed) cv.v[ci] = @floatFromInt(@as(i32, @bitCast(cv.u[ci]))) else cv.v[ci] = @floatFromInt(cv.u[ci]); } } else if (cv.has_u) { for (0..cv.n) |ci| { if (cv.u_signed) cv.v[ci] = @floatFromInt(@as(i32, @bitCast(cv.u[ci]))) else cv.v[ci] = @floatFromInt(cv.u[ci]); } cv.has_u = false; cv.u_signed = false; } return cv; }
            if (nameEq(nm, "vec3") or nameEq(nm, "vec3f") or nameEq(nm, "vec3i") or nameEq(nm, "vec3u")) { var cv = constructValue("vec3", &args, argc); if (nameEq(nm, "vec3i") or nameEq(nm, "vec3u")) { cv.has_u = true; cv.u_signed = nameEq(nm, "vec3i"); for (0..cv.n) |ci| { if (!args[0].has_u or argc > 1) cv.u[ci] = @bitCast(safeCInt(cv.v[ci])); if (cv.u_signed) cv.v[ci] = @floatFromInt(@as(i32, @bitCast(cv.u[ci]))) else cv.v[ci] = @floatFromInt(cv.u[ci]); } } else if (cv.has_u) { for (0..cv.n) |ci| { if (cv.u_signed) cv.v[ci] = @floatFromInt(@as(i32, @bitCast(cv.u[ci]))) else cv.v[ci] = @floatFromInt(cv.u[ci]); } cv.has_u = false; cv.u_signed = false; } return cv; }
            if (nameEq(nm, "vec4") or nameEq(nm, "vec4f") or nameEq(nm, "vec4i") or nameEq(nm, "vec4u")) { var cv = constructValue("vec4", &args, argc); if (nameEq(nm, "vec4i") or nameEq(nm, "vec4u")) { cv.has_u = true; cv.u_signed = nameEq(nm, "vec4i"); for (0..cv.n) |ci| { if (!args[0].has_u or argc > 1) cv.u[ci] = @bitCast(safeCInt(cv.v[ci])); if (cv.u_signed) cv.v[ci] = @floatFromInt(@as(i32, @bitCast(cv.u[ci]))) else cv.v[ci] = @floatFromInt(cv.u[ci]); } } else if (cv.has_u) { for (0..cv.n) |ci| { if (cv.u_signed) cv.v[ci] = @floatFromInt(@as(i32, @bitCast(cv.u[ci]))) else cv.v[ci] = @floatFromInt(cv.u[ci]); } cv.has_u = false; cv.u_signed = false; } return cv; }
            if (nameEq(nm, "mat2x2") or nameEq(nm, "mat2x2f")) return constructValue("mat2", &args, argc);
            if (nameEq(nm, "mat3x3") or nameEq(nm, "mat3x3f")) return constructValue("mat3", &args, argc);
            if (nameEq(nm, "mat4x4") or nameEq(nm, "mat4x4f")) return constructValue("mat4", &args, argc);
            if (nameEq(nm, "f32") or nameEq(nm, "i32") or nameEq(nm, "u32") or nameEq(nm, "bool")) {
                if (argc == 0) return scalar(0);
                if (nameEq(nm, "u32") or nameEq(nm, "i32")) {
                    if (args[0].has_u) {
                        var cv = bitsValue(args[0].u[0]);
                        cv.u_signed = nameEq(nm, "i32");
                        if (cv.u_signed) cv.v[0] = @floatFromInt(@as(i32, @bitCast(cv.u[0]))) else cv.v[0] = @floatFromInt(cv.u[0]);
                        return cv;
                    }
                    const iv: i64 = safeI64(args[0].v[0]);
                    var cv = bitsValue(@bitCast(@as(i32, @truncate(iv))));
                    cv.u_signed = nameEq(nm, "i32");
                    if (cv.u_signed) cv.v[0] = @floatFromInt(@as(i32, @bitCast(cv.u[0]))) else cv.v[0] = @floatFromInt(cv.u[0]);
                    return cv;
                }
                if (nameEq(nm, "bool")) {
                    if (args[0].has_u) return scalar(if (args[0].u[0] != 0) 1 else 0);
                    return scalar(if (args[0].v[0] != 0) 1 else 0);
                }
                if (args[0].has_u) {
                    if (args[0].u_signed) return scalar(@floatFromInt(@as(i32, @bitCast(args[0].u[0]))));
                    return scalar(@floatFromInt(args[0].u[0]));
                }
                return scalar(args[0].v[0]);
            }
            if (nameEq(nm, "bitcast")) {
                if (argc == 0) return scalar(0);
                const target = nameSlice(&bitcast_target);
                var r = args[0];
                const to_float = nameEq(target, "f32") or nameEq(target, "vec2f") or nameEq(target, "vec3f") or nameEq(target, "vec4f");
                r.has_u = !to_float;
                r.u_signed = nameEq(target, "i32") or nameEq(target, "vec2i") or nameEq(target, "vec3i") or nameEq(target, "vec4i");
                for (0..args[0].n) |i| {
                    if (to_float) {
                        r.v[i] = @bitCast(valueBits(args[0], i));
                        r.u[i] = valueBits(args[0], i);
                    } else {
                        const bits: u32 = if (args[0].has_u) valueBits(args[0], i) else @bitCast(args[0].v[i]);
                        r.u[i] = bits;
                        r.v[i] = @floatFromInt(@as(i32, @bitCast(bits)));
                    }
                }
                return r;
            }
            if (nameEq(nm, "select")) {
                if (argc >= 3) return if (args[2].v[0] != 0) args[1] else args[0];
                return scalar(0);
            }
            return builtinCall(nm, &args, argc);
        }
        if (wgslEat(ex, "++") or wgslEat(ex, "--")) {
            const delta: f32 = if (ex.src[ex.pos - 1] == '+') 1 else -1;
            if (wgslFindVar(ex, nm)) |v| {
                const old_v = v.value;
                v.value.v[0] += delta;
                return old_v;
            }
            return scalar(0);
        }
        if (wgslFindStructVar(ex, nm)) |sv| {
            const saved = ex.pos;
            if (wgslEat(ex, ".")) {
                var field_buf: [48]u8 = @splat(0);
                const field = wgslIdent(ex, &field_buf);
                const fi = wgslStructFieldIndex(ex, sv.def_idx, field);
                if (fi >= 0) return sv.fields[@intCast(fi)];
                ex.pos = saved;
            }
            ex.ret_struct = sv.*;
            ex.has_ret_struct = true;
            return sv.fields[0];
        }
        if (ex.shared) |shared| {
            if (wgslSharedFind(shared, nm)) |sv| {
                if (wgslEat(ex, "[")) {
                    const idx = wgslExpr(ex);
                    _ = wgslEat(ex, "]");
                    const ii: usize = safeUnit(idx.v[0]);
                    return sharedRead(sv, ii * sv.elem_n);
                }
                return sharedRead(sv, 0);
            }
        }
        if (wgslBindingFor(ex, nm)) |b| {
            const saved = ex.pos;
            if (wgslEat(ex, "[")) {
                const idx = wgslExpr(ex);
                _ = wgslEat(ex, "]");
                const ii: usize = safeUnit(idx.v[0]);
                if (b.mat_n > 0 and !b.is_array) {
                    const n: usize = b.mat_n;
                    const col = if (ii >= n) n - 1 else ii;
                    var r = Value{ .n = b.mat_n };
                    for (0..n) |row| r.v[row] = wgslBufferFloat(ex, b, col * wgslMatColStride(b.mat_n) + row * 4);
                    return r;
                }
                return wgslReadElem(ex, b, ii);
            }
            if (wgslEat(ex, ".")) {
                var field_buf: [48]u8 = @splat(0);
                const field = wgslIdent(ex, &field_buf);
                for (0..ex.field_len) |fi| {
                    if (nameEq(nameSlice(&ex.fields[fi].name), field)) {
                        if (ex.fields[fi].mat_n > 0) return wgslReadMat(ex, b, ex.fields[fi].offset, ex.fields[fi].mat_n);
                        var r = Value{ .n = ex.fields[fi].n };
                        for (0..ex.fields[fi].n) |k| r.v[k] = if (ex.fields[fi].is_int) @floatFromInt(@as(i32, @bitCast(wgslBufferRaw(ex, b, ex.fields[fi].offset + k * 4)))) else wgslBufferFloat(ex, b, ex.fields[fi].offset + k * 4);
                        return r;
                    }
                }
                if (field.len <= 4) {
                    var all_swizzle = true;
                    for (0..field.len) |i| {
                        const cch = field[i];
                        if (!(cch == 'x' or cch == 'y' or cch == 'z' or cch == 'w' or cch == 'r' or cch == 'g' or cch == 'b' or cch == 'a')) all_swizzle = false;
                    }
                    if (all_swizzle) {
                        var base = Value{ .n = 4 };
                        for (0..4) |k| base.v[k] = wgslBufferFloat(ex, b, k * 4);
                        var r = Value{ .n = @intCast(field.len) };
                        for (0..field.len) |i| r.v[i] = base.v[@intCast(swizzleIndex(field[i]))];
                        return r;
                    }
                }
                ex.pos = saved;
            } else {
                ex.pos = saved;
            }
            if (b.mat_n > 0 and !b.is_array) return wgslReadMat(ex, b, 0, b.mat_n);
            var r = Value{ .n = 4 };
            for (0..4) |k| r.v[k] = wgslBufferFloat(ex, b, k * 4);
            return r;
        }
        if (nameEq(nm, nameSlice(&ex.frag_param)) and ex.frag_param[0] != 0) {
            const saved = ex.pos;
            if (wgslEat(ex, ".")) {
                var field_buf: [48]u8 = @splat(0);
                const field = wgslIdent(ex, &field_buf);
                if (containsCi(field, "color") or containsCi(field, "colour")) return ex.frag_color;
                if (containsCi(field, "uv") or containsCi(field, "texcoord") or containsCi(field, "coord")) return ex.frag_uv;
                if (containsCi(field, "position") or containsCi(field, "pos")) return ex.frag_color;
                ex.pos = saved;
            }
        }
        if (wgslFindVar(ex, nm)) |v| return v.value;
        return scalar(0);
    }
    if (ex.pos < ex.len) ex.pos += 1;
    return scalar(0);
}
fn containsCi(hay: []const u8, needle: []const u8) bool {
    if (needle.len > hay.len) return false;
    for (0..hay.len - needle.len + 1) |i| {
        var ok = true;
        for (0..needle.len) |j| {
            var a = hay[i + j];
            var b = needle[j];
            if (a >= 'A' and a <= 'Z') a += 32;
            if (b >= 'A' and b <= 'Z') b += 32;
            if (a != b) ok = false;
        }
        if (ok) return true;
    }
    return false;
}
fn wgslSkipBalanced(ex: *WgslExec, open: u8, close: u8) void {
    wgslSkipWs(ex);
    if (ex.pos >= ex.len or ex.src[ex.pos] != open) return;
    var depth: usize = 0;
    while (ex.pos < ex.len) {
        const ch = ex.src[ex.pos];
        ex.pos += 1;
        if (ch == open) depth += 1;
        if (ch == close) {
            depth -= 1;
            if (depth == 0) break;
        }
    }
}
fn wgslSkipStatement(ex: *WgslExec) void {
    wgslSkipWs(ex);
    if (wgslPeek(ex) == '{') {
        wgslSkipBalanced(ex, '{', '}');
        return;
    }
    var depth: i32 = 0;
    while (ex.pos < ex.len) {
        const ch = ex.src[ex.pos];
        ex.pos += 1;
        if (ch == '(' or ch == '[') depth += 1;
        if (ch == ')' or ch == ']') depth -= 1;
        if (ch == ';' and depth <= 0) break;
        if (ch == '{' and depth <= 0) {
            ex.pos -= 1;
            wgslSkipBalanced(ex, '{', '}');
            break;
        }
    }
}
fn wgslExecBlock(ex: *WgslExec) void {
    if (!wgslEat(ex, "{")) return;
    ex.block_depth += 1;
    const saved_vars = ex.var_len;
    const saved_struct_vars = ex.struct_var_len;
    while (true) {
        wgslSkipWs(ex);
        if (ex.pos >= ex.len) break;
        if (wgslEat(ex, "}")) break;
        wgslExecStatement(ex);
        if (ex.flow != 0) break;
    }
    if (ex.flow == 5) return;
    ex.block_depth -= 1;
    ex.var_len = saved_vars;
    if (ex.flow != 3) ex.struct_var_len = saved_struct_vars;
}
fn wgslResumeBlock(ex: *WgslExec) void {
    ex.flow = 0;
    while (true) {
        wgslSkipWs(ex);
        if (ex.pos >= ex.len) break;
        if (wgslPeek(ex) == '}') {
            ex.pos += 1;
            if (ex.block_depth > 0) ex.block_depth -= 1;
            if (ex.block_depth == 0) break;
            continue;
        }
        wgslExecStatement(ex);
        if (ex.flow != 0) break;
    }
}
fn wgslExecStatement(ex: *WgslExec) void {
    if (ex.budget == 0) return;
    ex.budget -= 1;
    wgslSkipWs(ex);
    if (ex.pos >= ex.len) return;
    if (wgslPeek(ex) == '{') {
        wgslExecBlock(ex);
        return;
    }
    if (wgslEat(ex, "let") or wgslEat(ex, "var")) {
        if (wgslPeek(ex) == '<') {
            var depth: usize = 0;
            while (ex.pos < ex.len) {
                const ch = ex.src[ex.pos];
                ex.pos += 1;
                if (ch == '<') depth += 1;
                if (ch == '>') {
                    depth -= 1;
                    if (depth == 0) break;
                }
            }
        }
        var name_buf: [48]u8 = @splat(0);
        const name = wgslIdent(ex, &name_buf);
        var name_copy: [48]u8 = @splat(0);
        copyName(&name_copy, name);
        var type_buf: [48]u8 = @splat(0);
        if (wgslEat(ex, ":")) {
            const ts = ex.pos;
            var depth: i32 = 0;
            while (ex.pos < ex.len) {
                const ch = ex.src[ex.pos];
                if (ch == '<' or ch == '(' or ch == '[') depth += 1;
                if (ch == '>' or ch == ')' or ch == ']') depth -= 1;
                if ((ch == '=' or ch == ';') and depth <= 0) break;
                ex.pos += 1;
            }
            var te = ex.pos;
            while (te > ts and (ex.src[te - 1] == ' ' or ex.src[te - 1] == '\t')) te -= 1;
            var tb = ts;
            while (tb < te and (ex.src[tb] == ' ' or ex.src[tb] == '\t')) tb += 1;
            copyName(&type_buf, ex.src[tb..te]);
        }
        const def_idx = wgslStructDefIndex(ex, nameSlice(&type_buf));
        if (wgslEat(ex, "=")) {
            var sv = WgslStructVar{};
            if (wgslTryStructExpr(ex, &sv)) {
                const di = if (def_idx >= 0) def_idx else sv.def_idx;
                if (wgslDeclareStructVar(ex, nameSlice(&name_copy), di)) |dst| dst.fields = sv.fields;
                _ = wgslEat(ex, ";");
                return;
            }
            const value = wgslApplyType(wgslExpr(ex), nameSlice(&type_buf));
            _ = wgslEat(ex, ";");
            if (def_idx >= 0) {
                if (wgslDeclareStructVar(ex, nameSlice(&name_copy), def_idx)) |dst| dst.fields[0] = value;
            } else {
                wgslDeclare(ex, nameSlice(&name_copy), value);
            }
            return;
        }
        _ = wgslEat(ex, ";");
        if (def_idx >= 0) {
            _ = wgslDeclareStructVar(ex, nameSlice(&name_copy), def_idx);
        } else {
            var value = Value{ .n = wgslTypeN(nameSlice(&type_buf)) };
            if (containsCi(nameSlice(&type_buf), "mat")) value.mat_n = value.n;
            wgslDeclare(ex, nameSlice(&name_copy), wgslApplyType(value, nameSlice(&type_buf)));
        }
        return;
    }
    if (wgslEat(ex, "workgroupBarrier") or wgslEat(ex, "storageBarrier") or wgslEat(ex, "textureBarrier")) {
        _ = wgslEat(ex, "(");
        _ = wgslEat(ex, ")");
        _ = wgslEat(ex, ";");
        ex.flow = 5;
        return;
    }
    if (wgslEat(ex, "if")) {
        const cond = wgslExpr(ex);
        if (cond.v[0] != 0) {
            wgslExecBlock(ex);
            const saved = ex.pos;
            if (wgslEat(ex, "else")) {
                if (wgslPeek(ex) == 'i') {
                    wgslSkipStatement(ex);
                } else {
                    wgslSkipBalanced(ex, '{', '}');
                }
            } else {
                ex.pos = saved;
            }
        } else {
            wgslSkipBalanced(ex, '{', '}');
            if (wgslEat(ex, "else")) {
                if (wgslPeek(ex) == 'i') {
                    wgslExecStatement(ex);
                } else {
                    wgslExecBlock(ex);
                }
            }
        }
        return;
    }
    if (wgslEat(ex, "for")) {
        _ = wgslEat(ex, "(");
        const saved_vars = ex.var_len;
        wgslExecStatement(ex);
        const cond_start = ex.pos;
        var iter: usize = 0;
        while (iter < 100000 and ex.budget > 0) : (iter += 1) {
            ex.pos = cond_start;
            var cond = scalar(1);
            if (wgslPeek(ex) != ';') cond = wgslExpr(ex);
            _ = wgslEat(ex, ";");
            const inc_start = ex.pos;
            var depth: i32 = 0;
            while (ex.pos < ex.len) {
                const ch = ex.src[ex.pos];
                if (ch == '(' or ch == '[') depth += 1;
                if (ch == ')' and depth == 0) break;
                if (ch == ')' or ch == ']') depth -= 1;
                ex.pos += 1;
            }
            const inc_end = ex.pos;
            _ = wgslEat(ex, ")");
            const body_start = ex.pos;
            if (cond.v[0] == 0) {
                wgslSkipBalanced(ex, '{', '}');
                break;
            }
            ex.flow = 0;
            wgslExecBlock(ex);
            if (ex.flow == 1) {
                ex.flow = 0;
                break;
            }
            if (ex.flow == 3 or ex.flow == 4) break;
            ex.flow = 0;
            ex.pos = inc_start;
            const saved_len = ex.len;
            ex.len = inc_end;
            wgslExecStatement(ex);
            if (ex.pos < ex.len) {
                while (ex.pos < ex.len) _ = wgslExpr(ex);
            }
            ex.len = saved_len;
            ex.pos = body_start;
            wgslSkipBalanced(ex, '{', '}');
        }
        ex.var_len = saved_vars;
        return;
    }
    if (wgslEat(ex, "while")) {
        const cond_start = ex.pos;
        var iter: usize = 0;
        while (iter < 100000 and ex.budget > 0) : (iter += 1) {
            ex.pos = cond_start;
            const cond = wgslExpr(ex);
            const body_start = ex.pos;
            if (cond.v[0] == 0) {
                wgslSkipBalanced(ex, '{', '}');
                break;
            }
            ex.flow = 0;
            wgslExecBlock(ex);
            if (ex.flow == 1) {
                ex.flow = 0;
                break;
            }
            if (ex.flow == 3 or ex.flow == 4) break;
            ex.flow = 0;
            _ = body_start;
        }
        return;
    }
    if (wgslEat(ex, "loop")) {
        const body_start = ex.pos;
        var iter: usize = 0;
        while (iter < 100000 and ex.budget > 0) : (iter += 1) {
            ex.pos = body_start;
            _ = wgslEat(ex, "{");
            ex.flow = 0;
            var continuing_start: ?usize = null;
            while (true) {
                wgslSkipWs(ex);
                if (ex.pos >= ex.len) break;
                if (wgslPeek(ex) == '}') {
                    ex.pos += 1;
                    break;
                }
                const before = ex.pos;
                if (wgslEat(ex, "continuing")) {
                    continuing_start = before;
                    wgslSkipBalanced(ex, '{', '}');
                    continue;
                }
                wgslExecStatement(ex);
                if (ex.flow != 0) {
                    if (continuing_start == null) {
                        var scan = body_start;
                        var scan_depth: usize = 0;
                        while (scan < ex.len) : (scan += 1) {
                            const ch = ex.src[scan];
                            if (ch == '{') scan_depth += 1;
                            if (ch == '}') {
                                scan_depth -= 1;
                                if (scan_depth == 0) break;
                            }
                            if (scan_depth == 1 and scan + 10 <= ex.len and nameEq(ex.src[scan .. scan + 10], "continuing")) continuing_start = scan;
                        }
                    }
                    ex.pos = body_start;
                    wgslSkipBalanced(ex, '{', '}');
                    break;
                }
            }
            if (ex.flow == 1) {
                ex.flow = 0;
                break;
            }
            if (ex.flow == 3 or ex.flow == 4) break;
            ex.flow = 0;
            if (continuing_start) |cs| {
                ex.pos = cs;
                _ = wgslEat(ex, "continuing");
                wgslExecBlock(ex);
                if (ex.flow == 1) {
                    ex.flow = 0;
                    break;
                }
                ex.flow = 0;
            }
        }
        return;
    }
    if (wgslEat(ex, "return")) {
        if (wgslPeek(ex) != ';' and wgslPeek(ex) != '}') {
            var sv = WgslStructVar{};
            if (wgslTryStructExpr(ex, &sv)) {
                ex.ret_struct = sv;
                ex.has_ret_struct = true;
                ex.ret = sv.fields[0];
            } else {
                ex.ret = wgslExpr(ex);
            }
            ex.has_ret = true;
        }
        _ = wgslEat(ex, ";");
        ex.flow = 3;
        return;
    }
    if (wgslEat(ex, "break")) {
        _ = wgslEat(ex, ";");
        ex.flow = 1;
        return;
    }
    if (wgslEat(ex, "continue")) {
        _ = wgslEat(ex, ";");
        ex.flow = 2;
        return;
    }
    if (wgslEat(ex, "discard")) {
        _ = wgslEat(ex, ";");
        ex.flow = 4;
        return;
    }
    if (wgslEat(ex, "switch")) {
        const selector = wgslExpr(ex);
        if (!wgslEat(ex, "{")) return;
        var chosen: ?usize = null;
        var default_pos: ?usize = null;
        var scan_pos = ex.pos;
        while (true) {
            ex.pos = scan_pos;
            wgslSkipWs(ex);
            if (ex.pos >= ex.len or wgslPeek(ex) == '}') break;
            var is_default = false;
            var matched = false;
            if (wgslEat(ex, "case")) {
                while (true) {
                    const case_val = wgslExpr(ex);
                    if (safeI64(case_val.v[0]) == safeI64(selector.v[0])) matched = true;
                    if (!wgslEat(ex, ",")) break;
                }
            } else if (wgslEat(ex, "default")) {
                is_default = true;
            } else {
                break;
            }
            _ = wgslEat(ex, ":");
            wgslSkipWs(ex);
            const block_pos = ex.pos;
            if (matched and chosen == null) chosen = block_pos;
            if (is_default and default_pos == null) default_pos = block_pos;
            if (wgslPeek(ex) == '{') {
                wgslSkipBalanced(ex, '{', '}');
            } else {
                while (ex.pos < ex.len and ex.src[ex.pos] != '}') {
                    const before = ex.pos;
                    wgslSkipWs(ex);
                    if (wgslPeek(ex) == 'c' or wgslPeek(ex) == 'd') {
                        const save2 = ex.pos;
                        if (wgslEat(ex, "case") or wgslEat(ex, "default")) {
                            ex.pos = save2;
                            break;
                        }
                        ex.pos = save2;
                    }
                    wgslSkipStatement(ex);
                    if (ex.pos == before) break;
                }
            }
            scan_pos = ex.pos;
        }
        const exec_pos = chosen orelse default_pos;
        if (exec_pos) |ep| {
            ex.pos = ep;
            if (wgslPeek(ex) == '{') {
                wgslExecBlock(ex);
            } else {
                while (ex.pos < ex.len) {
                    wgslSkipWs(ex);
                    if (wgslPeek(ex) == '}') break;
                    const save2 = ex.pos;
                    if (wgslEat(ex, "case") or wgslEat(ex, "default")) {
                        ex.pos = save2;
                        break;
                    }
                    ex.pos = save2;
                    wgslExecStatement(ex);
                    if (ex.flow != 0) break;
                }
            }
            if (ex.flow == 1) ex.flow = 0;
            if (ex.flow == 5 or ex.flow == 3 or ex.flow == 4) return;
        }
        var depth: usize = 1;
        while (ex.pos < ex.len and depth > 0) {
            const ch = ex.src[ex.pos];
            ex.pos += 1;
            if (ch == '{') depth += 1;
            if (ch == '}') depth -= 1;
        }
        return;
    }
    const start = ex.pos;
    var name_buf: [48]u8 = @splat(0);
    const name = wgslIdent(ex, &name_buf);
    if (name.len == 0) {
        ex.pos += 1;
        return;
    }
    var name_copy: [48]u8 = @splat(0);
    copyName(&name_copy, name);
    var index: ?usize = null;
    var member: [48]u8 = @splat(0);
    var has_member = false;
    if (wgslEat(ex, "[")) {
        const idx = wgslExpr(ex);
        _ = wgslEat(ex, "]");
        index = safeUnit(idx.v[0]);
    }
    if (wgslEat(ex, ".")) {
        _ = wgslIdent(ex, &member);
        has_member = true;
    }
    var compound: c_int = 0;
    var is_assign = false;
    if (wgslEat(ex, "+=")) {
        compound = OP.add;
        is_assign = true;
    } else if (wgslEat(ex, "-=")) {
        compound = OP.sub;
        is_assign = true;
    } else if (wgslEat(ex, "*=")) {
        compound = OP.mul;
        is_assign = true;
    } else if (wgslEat(ex, "/=")) {
        compound = OP.div;
        is_assign = true;
    } else if (wgslEat(ex, "%=")) {
        compound = OP.mod;
        is_assign = true;
    } else if (wgslEat(ex, "=")) {
        is_assign = true;
    }
    if (!is_assign) {
        ex.pos = start;
        _ = wgslExpr(ex);
        _ = wgslEat(ex, ";");
        return;
    }
    ex.has_ret_struct = false;
    var rhs = wgslExpr(ex);
    _ = wgslEat(ex, ";");
    if (compound != 0) {
        var cur = Value{};
        if (wgslFindStructVar(ex, nameSlice(&name_copy))) |sv| {
            if (has_member) {
                const fi = wgslStructFieldIndex(ex, sv.def_idx, nameSlice(&member));
                if (fi >= 0) cur = sv.fields[@intCast(fi)];
            } else cur = sv.fields[0];
        } else if (ex.shared != null and wgslSharedFind(ex.shared orelse unreachable, nameSlice(&name_copy)) != null) {
            const sv = wgslSharedFind(ex.shared orelse unreachable, nameSlice(&name_copy)) orelse unreachable;
            const off = (index orelse 0) * sv.elem_n;
            cur = sharedRead(sv, off);
            if (has_member and nameSlice(&member).len == 1) {
                const si = swizzleIndex(nameSlice(&member)[0]);
                if (si >= 0) cur = scalar(cur.v[@intCast(si)]);
            }
        } else if (wgslBindingFor(ex, nameSlice(&name_copy))) |b| {
            if (index) |ii| cur = wgslReadElem(ex, b, ii);
        } else if (wgslFindVar(ex, nameSlice(&name_copy))) |v| {
            cur = v.value;
            if (has_member) {
                const si = swizzleIndex(nameSlice(&member)[0]);
                if (si >= 0) cur = scalar(cur.v[@intCast(si)]);
            }
        }
        rhs = applyBinary(compound, cur, rhs);
    }
    if (wgslFindStructVar(ex, nameSlice(&name_copy))) |sv| {
        if (has_member) {
            const fi = wgslStructFieldIndex(ex, sv.def_idx, nameSlice(&member));
            if (fi >= 0) {
                if (index) |ii| {
                    if (ii < 4) sv.fields[@intCast(fi)].v[ii] = rhs.v[0];
                } else {
                    sv.fields[@intCast(fi)] = rhs;
                }
            }
        } else if (ex.has_ret_struct) {
            sv.fields = ex.ret_struct.fields;
            if (ex.ret_struct.def_idx >= 0) sv.def_idx = ex.ret_struct.def_idx;
        } else {
            sv.fields[0] = rhs;
        }
        return;
    }
    if (ex.shared) |shared| {
        if (wgslSharedFind(shared, nameSlice(&name_copy))) |sv| {
            const off = (index orelse 0) * sv.elem_n;
            if (has_member and nameSlice(&member).len >= 1 and swizzleIndex(nameSlice(&member)[0]) >= 0 and nameSlice(&member).len <= 4) {
                var cur = sharedRead(sv, off);
                const m = nameSlice(&member);
                var all_swizzle = true;
                for (0..m.len) |i| {
                    if (swizzleIndex(m[i]) < 0) all_swizzle = false;
                }
                if (all_swizzle) {
                    for (0..m.len) |i| cur.v[@intCast(swizzleIndex(m[i]))] = if (rhs.n == 1) rhs.v[0] else rhs.v[i];
                    sharedWrite(sv, off, cur);
                    return;
                }
            }
            sharedWrite(sv, off, rhs);
            return;
        }
    }
    if (wgslBindingFor(ex, nameSlice(&name_copy))) |b| {
        if (index) |ii| {
            if (has_member) {
                var cur = wgslReadElem(ex, b, ii);
                const m = nameSlice(&member);
                for (0..m.len) |i| {
                    const si = swizzleIndex(m[i]);
                    if (si >= 0 and si < 4) cur.v[@intCast(si)] = if (rhs.n == 1) rhs.v[0] else rhs.v[i];
                }
                wgslWriteElem(ex, b, ii, cur);
            } else {
                wgslWriteElem(ex, b, ii, rhs);
            }
            return;
        }
        if (has_member) {
            for (0..ex.field_len) |fi| {
                if (nameEq(nameSlice(&ex.fields[fi].name), nameSlice(&member))) {
                    const cnt: usize = ex.fields[fi].n;
                    for (0..cnt) |k| {
                        const fv = if (rhs.n == 1) rhs.v[0] else rhs.v[k];
                        if (ex.fields[fi].is_int) {
                            wgslBufferWriteRaw(ex, b, ex.fields[fi].offset + k * 4, @bitCast(safeCInt(fv)));
                        } else {
                            wgslBufferWriteFloat(ex, b, ex.fields[fi].offset + k * 4, fv);
                        }
                    }
                    return;
                }
            }
        }
        wgslWriteElem(ex, b, 0, rhs);
        return;
    }
    if (wgslFindVar(ex, nameSlice(&name_copy))) |v| {
        if (has_member) {
            const m = nameSlice(&member);
            for (0..m.len) |i| {
                const si = swizzleIndex(m[i]);
                if (si >= 0 and si < 4) v.value.v[@intCast(si)] = if (rhs.n == 1) rhs.v[0] else rhs.v[i];
            }
        } else if (index) |ii| {
            if (ii < 4) v.value.v[ii] = rhs.v[0];
        } else {
            const keep_n = v.value.n;
            v.value = rhs;
            if (rhs.n == 1 and keep_n > 1) {
                v.value.n = keep_n;
                for (0..keep_n) |i| v.value.v[i] = rhs.v[0];
            }
        }
        return;
    }
    wgslDeclare(ex, nameSlice(&name_copy), rhs);
}
fn wgslParseBindings(ex: *WgslExec, source: [*]const u8, len: usize) void {
    var i: usize = 0;
    while (i + 9 < len) : (i += 1) {
        if (!nameEq(source[i .. i + 9], "@binding(")) continue;
        var j = i + 9;
        var binding: c_int = 0;
        while (j < len and isDigit(source[j])) : (j += 1) binding = binding * 10 + (source[j] - '0');
        var k = j;
        while (k + 3 < len and !nameEq(source[k .. k + 3], "var")) k += 1;
        if (k + 3 >= len) continue;
        var kind: c_int = 0;
        var elem_size: usize = 4;
        var scan = k;
        while (scan < len and source[scan] != ';' and scan < k + 300) : (scan += 1) {}
        const decl = source[k..scan];
        if (containsCi(decl, "storage")) kind = 1;
        if (containsCi(decl, "uniform")) kind = 2;
        if (containsCi(decl, "texture")) kind = 3;
        if (containsCi(decl, "sampler")) kind = 4;
        if (containsCi(decl, "vec4")) elem_size = 16;
        if (containsCi(decl, "vec3")) elem_size = 16;
        if (containsCi(decl, "vec2")) elem_size = 8;
        var mat_n: u8 = 0;
        if (containsCi(decl, "mat4")) {
            mat_n = 4;
            elem_size = 64;
        } else if (containsCi(decl, "mat3")) {
            mat_n = 3;
            elem_size = 48;
        } else if (containsCi(decl, "mat2")) {
            mat_n = 2;
            elem_size = 16;
        }
        var p = k + 3;
        while (p < len and (source[p] == ' ' or source[p] == '\t' or source[p] == '\n' or source[p] == '\r')) p += 1;
        if (p < len and source[p] == '<') {
            while (p < len and source[p] != '>') p += 1;
            if (p < len) p += 1;
            while (p < len and (source[p] == ' ' or source[p] == '\t' or source[p] == '\n' or source[p] == '\r')) p += 1;
        }
        const name_start = p;
        while (p < len and (isAlpha(source[p]) or isDigit(source[p]))) p += 1;
        if (p == name_start) continue;
        if (ex.binding_len >= 16) break;
        var b = WgslBinding{ .binding = binding, .kind = kind, .elem_size = elem_size, .is_int = (containsCi(decl, "u32") or containsCi(decl, "i32")) and !containsCi(decl, "f32"), .mat_n = mat_n, .is_array = containsCi(decl, "array") };
        copyName(&b.name, source[name_start..p]);
        while (p < len and source[p] != ':') p += 1;
        if (p < len) p += 1;
        while (p < len and (source[p] == ' ' or source[p] == '\t')) p += 1;
        const type_start = p;
        while (p < len and (isAlpha(source[p]) or isDigit(source[p]))) p += 1;
        copyName(&b.type_name, source[type_start..p]);
        ex.bindings[ex.binding_len] = b;
        ex.binding_len += 1;
        i = scan;
    }
    for (0..ex.binding_len) |bi| {
        const type_name = nameSlice(&ex.bindings[bi].type_name);
        if (type_name.len == 0) continue;
        var s: usize = 0;
        while (s + 6 < len) : (s += 1) {
            if (!nameEq(source[s .. s + 6], "struct")) continue;
            var p = s + 6;
            while (p < len and (source[p] == ' ' or source[p] == '\t' or source[p] == '\n')) p += 1;
            const ns = p;
            while (p < len and (isAlpha(source[p]) or isDigit(source[p]))) p += 1;
            if (!nameEq(source[ns..p], type_name)) continue;
            while (p < len and source[p] != '{') p += 1;
            if (p >= len) break;
            p += 1;
            var offset: usize = 0;
            while (p < len and source[p] != '}') {
                while (p < len and (source[p] == ' ' or source[p] == '\t' or source[p] == '\n' or source[p] == '\r' or source[p] == ',')) p += 1;
                if (p < len and source[p] == '@') {
                    while (p < len and source[p] != ')') p += 1;
                    if (p < len) p += 1;
                    continue;
                }
                if (p >= len or source[p] == '}') break;
                const fs = p;
                while (p < len and (isAlpha(source[p]) or isDigit(source[p]))) p += 1;
                if (p == fs) {
                    p += 1;
                    continue;
                }
                const field_name = source[fs..p];
                while (p < len and source[p] != ':') p += 1;
                if (p < len) p += 1;
                while (p < len and (source[p] == ' ' or source[p] == '\t')) p += 1;
                const ts = p;
                while (p < len and source[p] != ',' and source[p] != '}') p += 1;
                const type_slice = source[ts..p];
                var n: u8 = 1;
                var field_mat_n: u8 = 0;
                var align_sz: usize = 4;
                var size: usize = 4;
                if (containsCi(type_slice, "vec4")) {
                    n = 4;
                    align_sz = 16;
                    size = 16;
                } else if (containsCi(type_slice, "vec3")) {
                    n = 3;
                    align_sz = 16;
                    size = 12;
                } else if (containsCi(type_slice, "vec2")) {
                    n = 2;
                    align_sz = 8;
                    size = 8;
                } else if (containsCi(type_slice, "mat4")) {
                    n = 4;
                    field_mat_n = 4;
                    align_sz = 16;
                    size = 64;
                } else if (containsCi(type_slice, "mat3")) {
                    n = 3;
                    field_mat_n = 3;
                    align_sz = 16;
                    size = 48;
                } else if (containsCi(type_slice, "mat2")) {
                    n = 2;
                    field_mat_n = 2;
                    align_sz = 8;
                    size = 16;
                }
                offset = (offset + align_sz - 1) / align_sz * align_sz;
                if (ex.field_len < 32) {
                    var dup = false;
                    for (0..ex.field_len) |fi| {
                        if (nameEq(nameSlice(&ex.fields[fi].name), field_name)) dup = true;
                    }
                    if (!dup) {
                        copyName(&ex.fields[ex.field_len].name, field_name);
                        ex.fields[ex.field_len].offset = offset;
                        ex.fields[ex.field_len].n = n;
                        ex.fields[ex.field_len].mat_n = field_mat_n;
                        ex.fields[ex.field_len].is_int = (containsCi(type_slice, "u32") or containsCi(type_slice, "i32")) and !containsCi(type_slice, "f32");
                        ex.field_len += 1;
                    }
                }
                offset += size;
            }
            break;
        }
    }
}
fn wgslFindFnBody(source: [*]const u8, len: usize, stage: []const u8) ?[2]usize {
    var search_from: usize = 0;
    if (stage.len > 0) {
        var i: usize = 0;
        var found = false;
        while (i + stage.len < len) : (i += 1) {
            if (nameEq(source[i .. i + stage.len], stage)) {
                search_from = i;
                found = true;
                break;
            }
        }
        if (!found) search_from = 0;
    }
    var i = search_from;
    while (i + 2 < len) : (i += 1) {
        if (nameEq(source[i .. i + 2], "fn") and (i == 0 or !(isAlpha(source[i - 1]) or isDigit(source[i - 1])))) {
            var p = i + 2;
            while (p < len and source[p] != '{' and source[p] != ';') p += 1;
            if (p < len and source[p] == '{') {
                var depth: usize = 0;
                var q = p;
                while (q < len) : (q += 1) {
                    if (source[q] == '{') depth += 1;
                    if (source[q] == '}') {
                        depth -= 1;
                        if (depth == 0) return .{ p, q + 1 };
                    }
                }
                return .{ p, len };
            }
        }
    }
    return null;
}
fn wgslBuiltinParam(source: [*]const u8, len: usize, builtin: []const u8, out: *[48]u8) void {
    var i: usize = 0;
    while (i + builtin.len < len) : (i += 1) {
        if (nameEq(source[i .. i + builtin.len], builtin)) {
            var p = i + builtin.len;
            while (p < len and (source[p] == ' ' or source[p] == '\t' or source[p] == '\n')) p += 1;
            const ns = p;
            while (p < len and (isAlpha(source[p]) or isDigit(source[p]))) p += 1;
            if (p > ns) copyName(out, source[ns..p]);
            return;
        }
    }
}
fn gpuIsSrgbFormat(format: c_int) bool {
    return glIsSrgbFormat(format);
}
fn gpuFormatFromName(s: []const u8) ?c_int {
    const table = [_]struct { name: []const u8, code: c_int }{
        .{ .name = "r8unorm", .code = 0x8229 },
        .{ .name = "r8snorm", .code = 0x8F94 },
        .{ .name = "r8uint", .code = 0x8232 },
        .{ .name = "r8sint", .code = 0x8231 },
        .{ .name = "r16uint", .code = 0x8234 },
        .{ .name = "r16sint", .code = 0x8233 },
        .{ .name = "r16float", .code = 0x822D },
        .{ .name = "rg8unorm", .code = 0x822B },
        .{ .name = "rg8snorm", .code = 0x8F95 },
        .{ .name = "rg8uint", .code = 0x8238 },
        .{ .name = "rg8sint", .code = 0x8237 },
        .{ .name = "r32uint", .code = 0x8236 },
        .{ .name = "r32sint", .code = 0x8235 },
        .{ .name = "r32float", .code = 0x822E },
        .{ .name = "rg16uint", .code = 0x823A },
        .{ .name = "rg16sint", .code = 0x8239 },
        .{ .name = "rg16float", .code = 0x822F },
        .{ .name = "rgba8unorm", .code = 0x8058 },
        .{ .name = "rgba8unorm-srgb", .code = 0x8C43 },
        .{ .name = "bgra8unorm", .code = 0x80E1 },
        .{ .name = "bgra8unorm-srgb", .code = 0x6F01 },
        .{ .name = "rgba8snorm", .code = 0x8F97 },
        .{ .name = "rgba8uint", .code = 0x8D7C },
        .{ .name = "rgba8sint", .code = 0x8D8E },
        .{ .name = "rgb9e5ufloat", .code = 0x8C3D },
        .{ .name = "rgb10a2unorm", .code = 0x8059 },
        .{ .name = "rgb10a2uint", .code = 0x906F },
        .{ .name = "rg11b10ufloat", .code = 0x8C3A },
        .{ .name = "rg32uint", .code = 0x823C },
        .{ .name = "rg32sint", .code = 0x823B },
        .{ .name = "rg32float", .code = 0x8230 },
        .{ .name = "rgba16uint", .code = 0x8D76 },
        .{ .name = "rgba16sint", .code = 0x8D88 },
        .{ .name = "rgba16float", .code = 0x881A },
        .{ .name = "rgba32uint", .code = 0x8D70 },
        .{ .name = "rgba32sint", .code = 0x8D82 },
        .{ .name = "rgba32float", .code = 0x8814 },
        .{ .name = "depth16unorm", .code = 0x81A5 },
        .{ .name = "depth24plus", .code = 0x88F0 },
        .{ .name = "depth24plus-stencil8", .code = 0x6F02 },
        .{ .name = "depth32float", .code = 0x8CAC },
        .{ .name = "depth32float-stencil8", .code = 0x8CAD },
        .{ .name = "stencil8", .code = 0x8D48 },
    };
    for (table) |entry| {
        if (nameEq(s, entry.name)) return entry.code;
    }
    return null;
}
export fn if_gpu_format_code_from_name(name: ?[*]const u8, name_len: usize) callconv(.c) c_int {
    const n = name orelse return 0;
    if (name_len == 0 or name_len > 64) return 0;
    return gpuFormatFromName(n[0..name_len]) orelse 0;
}
fn gpuEnsureLayerWide(d: *GpuDevice, t: *GpuTexture) bool {
    if (!gpuNeedsWide(t.format)) return true;
    if (t.layer_fpixels != null or t.layer_ipixels != null) return true;
    if (t.layer_alloc <= 1 or t.w <= 0 or t.h <= 0) return true;
    const count = @as(usize, @intCast(t.layer_alloc - 1)) * @as(usize, @intCast(t.w)) * @as(usize, @intCast(t.h));
    if (!gpuBudgetAllows(d, count * 16)) return false;
    if (gpuIsIntegerFormat(t.format)) {
        const raw = c.calloc(count * 4, @sizeOf(u32)) orelse return false;
        t.layer_ipixels = @ptrCast(@alignCast(raw));
        gpuSeedWide(t.format, null, t.layer_ipixels, t.layer_pixels, count);
    } else {
        const raw = c.calloc(count * 4, @sizeOf(f32)) orelse return false;
        t.layer_fpixels = @ptrCast(@alignCast(raw));
        gpuSeedWide(t.format, t.layer_fpixels, null, t.layer_pixels, count);
    }
    gpuResInvalidate(d);
    return true;
}
fn gpuLayerPtr(t: *GpuTexture, layer: c_int) ?[*]u32 {
    if (layer < 0 or layer >= t.layers or layer >= t.layer_alloc) return null;
    if (layer == 0) return t.pixels;
    const base = t.layer_pixels orelse return null;
    const n = @as(usize, @intCast(t.w)) * @as(usize, @intCast(t.h));
    return base + @as(usize, @intCast(layer - 1)) * n;
}
fn gpuTarget(dev: *GpuDevice) Target {
    if (dev.pass_texture != 0) {
        if (gpuTexture(dev, dev.pass_texture)) |t| {
            var depth = t.depth;
            var stencil = t.stencil;
            if (dev.pass_depth_texture != 0) {
                if (gpuTexture(dev, dev.pass_depth_texture)) |dt| {
                    depth = dt.depth;
                    stencil = dt.stencil;
                }
            }
            return .{ .pixels = t.pixels, .depth = depth, .stencil = stencil, .w = t.w, .h = t.h, .format = t.format };
        }
    }
    return .{ .pixels = dev.pixels, .depth = dev.depth, .stencil = dev.stencil, .w = dev.w, .h = dev.h };
}
export fn if_gpu_begin_render_pass(dev: ?*GpuDevice, texture: c_uint, depth_texture: c_uint, r: f32, g: f32, b: f32, a: f32, depth_clear: f32, stencil_clear: c_int, load_op: c_int) callconv(.c) c_int {
    const d = dev orelse return abi.ERR_INVALID;
    if (!d.alive) return abi.ERR_INVALID;
    if (texture != 0 and gpuTexture(d, texture) == null) return abi.ERR_INVALID;
    if (depth_texture != 0 and gpuTexture(d, depth_texture) == null) return abi.ERR_INVALID;
    d.pass_texture = texture;
    d.pass_depth_texture = depth_texture;
    if (texture != 0) {
        if (gpuTexture(d, texture)) |t| {
            if (t.mip_fpixels[1] != null or t.mip_ipixels[1] != null or t.layer_fpixels != null or t.layer_ipixels != null) {
                gpuDropMipWide(t);
                gpuDropLayerWide(t);
                gpuResInvalidate(d);
            }
            if (gpuNeedsWide(t.format) and !gpuEnsureWide(d, t)) {
                d.pass_texture = 0;
                d.pass_depth_texture = 0;
                return abi.ERR_OOM;
            }
            if (t.sample_count > 1 and !gpuEnsureMsaaTexture(d, t)) {
                d.pass_texture = 0;
                d.pass_depth_texture = 0;
                return abi.ERR_OOM;
            }
            if (t.mip_levels > 1) t.mip_dirty = true;
            t.msaa_ready = false;
        }
    }
    d.pass_resolve_texture = 0;
    const target = gpuTarget(d);
    if (target.w <= 0 or target.h <= 0) {
        d.pass_texture = 0;
        d.pass_depth_texture = 0;
        return abi.ERR_INVALID;
    }
    d.pass_active = true;
    const n = @as(usize, @intCast(target.w)) * @as(usize, @intCast(target.h));
    if (load_op == 0) {
        var col = Value{ .n = 4 };
        col.v = .{ r, g, b, a, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
        const packed_col = glPackTargetPixel(col, 0, .{ true, true, true, true }, gpuIsSrgbFormat(target.format));
        if (target.pixels) |px| {
            for (0..n) |i| px[i] = packed_col;
        }
        if (texture != 0) {
            if (gpuTexture(d, texture)) |t| {
                if (gpuHasWide(t)) {
                    for (0..n) |i| gpuWideWriteValue(t.format, t.fpixels, t.ipixels, i, col, .{ true, true, true, true });
                }
            }
        }
        if (target.depth) |dep| {
            for (0..n) |i| dep[i] = clampf(depth_clear, 0, 1);
        }
        if (target.stencil) |st| {
            for (0..n) |i| st[i] = @intCast(stencil_clear & 0xFF);
        }
        if (texture != 0) {
            if (gpuTexture(d, texture)) |t| {
                if (t.sample_count > 1) {
                    const total = n * @as(usize, @intCast(t.sample_count));
                    if (t.msaa_pixels) |mp| {
                        for (0..total) |i| mp[i] = packed_col;
                    }
                    if (t.msaa_fpixels != null or t.msaa_ipixels != null) {
                        for (0..total) |i| gpuWideWriteValue(t.format, t.msaa_fpixels, t.msaa_ipixels, i, col, .{ true, true, true, true });
                    }
                    if (t.msaa_depth) |md| {
                        for (0..total) |i| md[i] = clampf(depth_clear, 0, 1);
                    }
                    if (t.msaa_stencil) |ms| {
                        for (0..total) |i| ms[i] = @intCast(stencil_clear & 0xFF);
                    }
                    t.msaa_ready = true;
                }
            }
        } else if (d.msaa_pixels != null and d.msaa_w == target.w and d.msaa_h == target.h and d.msaa_count > 1) {
            const total = n * @as(usize, @intCast(d.msaa_count));
            if (d.msaa_pixels) |mp| {
                for (0..total) |i| mp[i] = packed_col;
            }
            if (d.msaa_depth) |md| {
                for (0..total) |i| md[i] = clampf(depth_clear, 0, 1);
            }
            if (d.msaa_stencil) |ms| {
                for (0..total) |i| ms[i] = @intCast(stencil_clear & 0xFF);
            }
            d.msaa_ready = true;
        } else {
            d.msaa_ready = false;
        }
    }
    return abi.OK;
}
export fn if_gpu_end_pass_ex(dev: ?*GpuDevice) callconv(.c) c_int {
    const d = dev orelse return abi.ERR_INVALID;
    if (!d.alive) return abi.ERR_INVALID;
    var rc: c_int = abi.OK;
    if (d.pass_resolve_texture != 0 and d.pass_texture != 0 and d.pass_resolve_texture != d.pass_texture) {
        if (gpuTexture(d, d.pass_texture)) |src| {
            if (gpuTexture(d, d.pass_resolve_texture)) |dst| {
                rc = gpuResolveMsaa(d, src, dst);
            } else rc = abi.ERR_INVALID;
        } else rc = abi.ERR_INVALID;
    } else if (d.pass_texture != 0) {
        if (gpuTexture(d, d.pass_texture)) |src| {
            if (src.sample_count > 1 and src.msaa_ready) rc = gpuResolveMsaa(d, src, src);
        } else rc = abi.ERR_INVALID;
    }
    d.pass_resolve_texture = 0;
    d.pass_active = false;
    return rc;
}
export fn if_gpu_end_pass(dev: ?*GpuDevice) callconv(.c) void {
    _ = if_gpu_end_pass_ex(dev);
}
export fn if_gpu_set_pipeline(dev: ?*GpuDevice, pipeline: c_uint) callconv(.c) void {
    const d = dev orelse return;
    if (!d.alive) return;
    d.cur_pipeline = pipeline;
}
export fn if_gpu_set_bind_group(dev: ?*GpuDevice, group: c_uint) callconv(.c) void {
    const d = dev orelse return;
    if (!d.alive) return;
    d.cur_bind = group;
}
export fn if_gpu_set_vertex_buffer(dev: ?*GpuDevice, slot: c_int, buffer: c_uint, offset: usize) callconv(.c) void {
    const d = dev orelse return;
    if (!d.alive) return;
    if (slot < 0 or slot >= 8) return;
    d.vertex_buffers[@intCast(slot)] = buffer;
    d.vertex_offsets[@intCast(slot)] = offset;
}
export fn if_gpu_set_index_buffer(dev: ?*GpuDevice, buffer: c_uint, offset: usize, format: c_int) callconv(.c) void {
    const d = dev orelse return;
    if (!d.alive) return;
    if (format != 0 and format != 1) return;
    d.index_buffer = buffer;
    d.index_offset = offset;
    d.index_format = format;
}
export fn if_gpu_set_viewport(dev: ?*GpuDevice, x: f32, y: f32, w: f32, h: f32, min_depth: f32, max_depth: f32) callconv(.c) void {
    const d = dev orelse return;
    if (!d.alive) return;
    d.vp_x = x;
    d.vp_y = y;
    d.vp_w = w;
    d.vp_h = h;
    d.vp_min_depth = min_depth;
    d.vp_max_depth = max_depth;
}
export fn if_gpu_set_scissor(dev: ?*GpuDevice, x: c_int, y: c_int, w: c_int, h: c_int) callconv(.c) void {
    const d = dev orelse return;
    if (!d.alive) return;
    d.sc_x = x;
    d.sc_y = y;
    d.sc_w = w;
    d.sc_h = h;
    d.has_scissor = true;
}
export fn if_gpu_set_stencil_reference(dev: ?*GpuDevice, ref: c_int) callconv(.c) void {
    const d = dev orelse return;
    if (!d.alive) return;
    d.stencil_ref = ref;
}
export fn if_gpu_set_blend_constant(dev: ?*GpuDevice, r: f32, g: f32, b: f32, a: f32) callconv(.c) void {
    const d = dev orelse return;
    if (!d.alive) return;
    d.blend_constant = .{ r, g, b, a };
}
fn gpuHalfToFloat(h: u16) f32 {
    const sign: u32 = (@as(u32, h) & 0x8000) << 16;
    const exp: u32 = (@as(u32, h) >> 10) & 0x1F;
    const frac: u32 = @as(u32, h) & 0x3FF;
    var bits: u32 = 0;
    if (exp == 0) {
        if (frac == 0) {
            bits = sign;
        } else {
            var e: i32 = -14;
            var f = frac;
            while ((f & 0x400) == 0) {
                f <<= 1;
                e -= 1;
            }
            f &= 0x3FF;
            bits = sign | (@as(u32, @intCast(e + 127)) << 23) | (f << 13);
        }
    } else if (exp == 31) {
        bits = sign | 0x7F800000 | (frac << 13);
    } else {
        bits = sign | ((exp + 112) << 23) | (frac << 13);
    }
    return @bitCast(bits);
}
const WgslStageParam = struct { name: [48]u8 = @splat(0), type_name: [48]u8 = @splat(0), location: i32 = -1, builtin: i32 = 0, n: u8 = 1 };
const WgslStage = struct {
    params: [10]WgslStageParam = @splat(.{}),
    param_len: usize = 0,
    body_start: usize = 0,
    body_end: usize = 0,
    ret_type: [48]u8 = @splat(0),
    ret_location: i32 = -1,
    ret_builtin: i32 = 0,
    found: bool = false,
};
fn wgslParseStage(ex: *WgslExec, stage: []const u8) WgslStage {
    var st = WgslStage{};
    const si = findSubstr(ex.src, ex.len, stage, 0) orelse return st;
    const fi = findSubstr(ex.src, ex.len, "fn ", si) orelse return st;
    var p = fi + 3;
    while (p < ex.len and ex.src[p] != '(') p += 1;
    if (p >= ex.len) return st;
    const params_start = p + 1;
    var depth: usize = 0;
    var q = p;
    while (q < ex.len) : (q += 1) {
        if (ex.src[q] == '(') depth += 1;
        if (ex.src[q] == ')') {
            depth -= 1;
            if (depth == 0) break;
        }
    }
    const params_end = q;
    var r = q + 1;
    while (r < ex.len and ex.src[r] != '{') r += 1;
    if (r >= ex.len) return st;
    st.body_start = r;
    depth = 0;
    var s = r;
    while (s < ex.len) : (s += 1) {
        if (ex.src[s] == '{') depth += 1;
        if (ex.src[s] == '}') {
            depth -= 1;
            if (depth == 0) break;
        }
    }
    st.body_end = if (s < ex.len) s + 1 else ex.len;
    const ret_slice = ex.src[params_end + 1 .. r];
    if (findSubstr(ret_slice.ptr, ret_slice.len, "->", 0)) |ai| {
        const after = ret_slice[ai + 2 ..];
        if (containsCi(after, "@location")) {
            var qq: usize = 0;
            while (qq < after.len and !isDigit(after[qq])) qq += 1;
            var v: i32 = 0;
            while (qq < after.len and isDigit(after[qq])) : (qq += 1) v = v * 10 + (after[qq] - '0');
            st.ret_location = v;
        }
        if (containsCi(after, "@builtin")) st.ret_builtin = wgslBuiltinKind(after);
        var tp: usize = 0;
        while (tp < after.len) {
            if (after[tp] == '@') {
                while (tp < after.len and after[tp] != ')') tp += 1;
                if (tp < after.len) tp += 1;
                continue;
            }
            if (isAlpha(after[tp])) break;
            tp += 1;
        }
        const ts = tp;
        while (tp < after.len and (isAlpha(after[tp]) or isDigit(after[tp]))) tp += 1;
        copyName(&st.ret_type, after[ts..tp]);
    }
    var pp = params_start;
    while (pp < params_end and st.param_len < 10) {
        while (pp < params_end and (ex.src[pp] == ' ' or ex.src[pp] == '\t' or ex.src[pp] == '\n' or ex.src[pp] == '\r' or ex.src[pp] == ',')) pp += 1;
        if (pp >= params_end) break;
        var param = WgslStageParam{};
        while (pp < params_end and ex.src[pp] == '@') {
            const as = pp;
            while (pp < params_end and ex.src[pp] != ')') pp += 1;
            if (pp < params_end) pp += 1;
            const attr = ex.src[as..pp];
            if (containsCi(attr, "@location")) {
                var qq: usize = 0;
                while (qq < attr.len and !isDigit(attr[qq])) qq += 1;
                var v: i32 = 0;
                while (qq < attr.len and isDigit(attr[qq])) : (qq += 1) v = v * 10 + (attr[qq] - '0');
                param.location = v;
            }
            if (containsCi(attr, "@builtin")) param.builtin = wgslBuiltinKind(attr);
            while (pp < params_end and (ex.src[pp] == ' ' or ex.src[pp] == '\t' or ex.src[pp] == '\n')) pp += 1;
        }
        const ns = pp;
        while (pp < params_end and (isAlpha(ex.src[pp]) or isDigit(ex.src[pp]))) pp += 1;
        if (pp == ns) break;
        copyName(&param.name, ex.src[ns..pp]);
        while (pp < params_end and ex.src[pp] != ':') pp += 1;
        if (pp < params_end) pp += 1;
        while (pp < params_end and (ex.src[pp] == ' ' or ex.src[pp] == '\t')) pp += 1;
        const ts = pp;
        var d2: i32 = 0;
        while (pp < params_end) {
            const ch = ex.src[pp];
            if (ch == '<' or ch == '(' or ch == '[') d2 += 1;
            if (ch == '>' or ch == ')' or ch == ']') d2 -= 1;
            if (ch == ',' and d2 <= 0) break;
            pp += 1;
        }
        var te = pp;
        while (te > ts and (ex.src[te - 1] == ' ' or ex.src[te - 1] == '\t')) te -= 1;
        copyName(&param.type_name, ex.src[ts..te]);
        param.n = wgslTypeN(ex.src[ts..te]);
        st.params[st.param_len] = param;
        st.param_len += 1;
    }
    st.found = true;
    return st;
}
fn wgslStageInputValue(builtin: i32, location: i32, n: u8, loc_values: *const [8]Value, has_loc: *const [8]bool, builtins: *const [12]Value) Value {
    if (builtin > 0 and builtin < 12) return builtins[@intCast(builtin)];
    if (location >= 0 and location < 8 and has_loc[@intCast(location)]) {
        var v = loc_values[@intCast(location)];
        v.n = n;
        if (n == 4 and loc_values[@intCast(location)].n < 4) v.v[3] = 1;
        return v;
    }
    var v = Value{ .n = n };
    if (n == 4) v.v[3] = 1;
    return v;
}
fn wgslDeclareStageParams(ex: *WgslExec, st: *const WgslStage, loc_values: *const [8]Value, has_loc: *const [8]bool, builtins: *const [12]Value) void {
    for (0..st.param_len) |i| {
        const param = &st.params[i];
        const pname = nameSlice(&param.name);
        const def_idx = wgslStructDefIndex(ex, nameSlice(&param.type_name));
        if (def_idx >= 0) {
            if (wgslDeclareStructVar(ex, pname, def_idx)) |sv| {
                const def = &ex.structs[@intCast(def_idx)];
                for (0..def.field_len) |fi| {
                    sv.fields[fi] = wgslStageInputValue(def.fields[fi].builtin, def.fields[fi].location, def.fields[fi].n, loc_values, has_loc, builtins);
                }
            }
        } else {
            wgslDeclare(ex, pname, wgslStageInputValue(param.builtin, param.location, param.n, loc_values, has_loc, builtins));
        }
    }
}
fn gpuFetchAttr(dev: *GpuDevice, pipe: *GpuPipeline, vertex_index: usize, instance_index: usize, location: c_int) ?Value {
    for (0..pipe.attr_len) |ai| {
        const at = pipe.attrs[ai];
        if (at.location != location) continue;
        if (at.slot < 0 or at.slot >= 8) continue;
        const buf = gpuBuffer(dev, dev.vertex_buffers[@intCast(at.slot)]) orelse return null;
        const data = buf.data orelse return null;
        const slot_stride = pipe.slot_strides[@intCast(at.slot)];
        const stride = if (slot_stride > 0) slot_stride else if (pipe.stride > 0) pipe.stride else 16;
        const fetch_index = if (pipe.slot_instance[@intCast(at.slot)]) instance_index else vertex_index;
        if (stride != 0 and fetch_index > (buf.len -| at.offset -| dev.vertex_offsets[@intCast(at.slot)]) / stride) return null;
        const base = dev.vertex_offsets[@intCast(at.slot)] + fetch_index * stride + at.offset;
        if (base > buf.len) return null;
        var r = Value{ .n = 4 };
        r.v[3] = 1;
        const cnt: usize = switch (at.format) {
            0, 4, 5 => 1,
            1, 8 => 2,
            2 => 3,
            else => 4,
        };
        r.n = @intCast(cnt);
        for (0..cnt) |k| {
            r.v[k] = switch (at.format) {
                0, 1, 2, 3 => blk: {
                    const off = base + k * 4;
                    if (off + 4 > buf.len) break :blk 0;
                    break :blk @as(*align(1) const f32, @ptrCast(data + off)).*;
                },
                4 => blk: {
                    const off = base + k * 4;
                    if (off + 4 > buf.len) break :blk 0;
                    break :blk @floatFromInt(@as(*align(1) const u32, @ptrCast(data + off)).*);
                },
                5 => blk: {
                    const off = base + k * 4;
                    if (off + 4 > buf.len) break :blk 0;
                    break :blk @floatFromInt(@as(*align(1) const i32, @ptrCast(data + off)).*);
                },
                6, 9 => blk: {
                    const off = base + k;
                    if (off >= buf.len) break :blk 0;
                    break :blk @as(f32, @floatFromInt(data[off])) / 255.0;
                },
                7 => blk: {
                    const off = base + k;
                    if (off >= buf.len) break :blk 0;
                    break :blk clampf(@as(f32, @floatFromInt(@as(i8, @bitCast(data[off])))) / 127.0, -1, 1);
                },
                8 => blk: {
                    const off = base + k * 2;
                    if (off + 2 > buf.len) break :blk 0;
                    break :blk gpuHalfToFloat(@as(*align(1) const u16, @ptrCast(data + off)).*);
                },
                else => 0,
            };
        }
        if (cnt < 4) r.v[3] = 1;
        return r;
    }
    return null;
}
const GpuVertex = struct {
    pos: Value = .{ .n = 4, .v = .{ 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 } },
    color: Value = .{ .n = 4, .v = .{ 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 } },
    uv: Value = .{ .n = 2 },
    has_color: bool = false,
    has_uv: bool = false,
    varyings: [8]Value = @splat(.{}),
    has_varying: [8]bool = @splat(false),
};
fn gpuVertex(dev: *GpuDevice, pipe: *GpuPipeline, index: usize, instance: usize) GpuVertex {
    var v = GpuVertex{};
    if (gpuFetchAttr(dev, pipe, index, instance, 0)) |pos| {
        v.pos = pos;
        v.pos.n = 4;
        if (pos.n == 2) {
            v.pos.v[2] = 0;
            v.pos.v[3] = 1;
        } else if (pos.n == 3) {
            v.pos.v[3] = 1;
        }
    } else if (pipe.attr_len == 0 and gpuBuffer(dev, dev.vertex_buffers[0]) != null) {
        const buf = gpuBuffer(dev, dev.vertex_buffers[0]).?;
        const data = buf.data orelse @as([*]u8, @ptrFromInt(16));
        const stride = if (pipe.stride > 0) pipe.stride else 8;
        const base = if (stride != 0 and index > (buf.len -| dev.vertex_offsets[0]) / stride) buf.len else dev.vertex_offsets[0] + index * stride;
        const floats = stride / 4;
        for (0..@min(floats, 4)) |k| {
            const off = base + k * 4;
            if (off + 4 <= buf.len) v.pos.v[k] = @as(*align(1) const f32, @ptrCast(data + off)).*;
        }
        if (floats == 2) {
            v.pos.v[2] = 0;
            v.pos.v[3] = 1;
        } else if (floats == 3) {
            v.pos.v[3] = 1;
        }
        if (floats >= 7) {
            v.has_color = true;
            for (0..4) |k| {
                const off = base + (3 + k) * 4;
                if (off + 4 <= buf.len) v.color.v[k] = @as(*align(1) const f32, @ptrCast(data + off)).*;
            }
        }
    }
    if (gpuFetchAttr(dev, pipe, index, instance, 1)) |col| {
        v.color = col;
        v.color.n = 4;
        if (col.n < 4) v.color.v[3] = 1;
        v.has_color = true;
    }
    if (gpuFetchAttr(dev, pipe, index, instance, 2)) |uv| {
        v.uv = uv;
        v.uv.n = 2;
        v.has_uv = true;
    }
    for (0..8) |loc| {
        if (gpuFetchAttr(dev, pipe, index, instance, @intCast(loc))) |av| {
            v.varyings[loc] = av;
            v.has_varying[loc] = true;
        }
    }
    if (v.has_color and !v.has_varying[0]) {
        v.varyings[0] = v.color;
        v.has_varying[0] = true;
    }
    if (v.has_uv and !v.has_varying[1]) {
        v.varyings[1] = v.uv;
        v.has_varying[1] = true;
    }
    _ = gpuRunVertexShader(dev, pipe, index, instance, &v);
    return v;
}
fn gpuRunVertexShader(dev: *GpuDevice, pipe: *GpuPipeline, index: usize, instance: usize, base: *GpuVertex) bool {
    const shader = gpuShader(dev, pipe.shader) orelse return false;
    const source = shader.source orelse return false;
    const len = c.strlen(source);
    if (findSubstr(source, len, "@vertex", 0) == null) return false;
    var ex = WgslExec{ .dev = dev, .bind = gpuBind(dev, dev.cur_bind), .src = source, .len = len };
    wgslParseBindings(&ex, source, len);
    wgslInitGlobals(&ex);
    const st = wgslParseStage(&ex, "@vertex");
    if (!st.found) return false;
    var loc_values: [8]Value = @splat(.{});
    var has_loc: [8]bool = @splat(false);
    for (0..8) |loc| {
        if (gpuFetchAttr(dev, pipe, index, instance, @intCast(loc))) |v| {
            loc_values[loc] = v;
            has_loc[loc] = true;
        }
    }
    if (pipe.attr_len == 0) {
        loc_values[0] = base.pos;
        has_loc[0] = true;
        if (base.has_color) {
            loc_values[1] = base.color;
            has_loc[1] = true;
        }
    }
    var builtins: [12]Value = @splat(.{});
    builtins[2] = scalar(@floatFromInt(index));
    builtins[3] = scalar(@floatFromInt(instance));
    wgslDeclareStageParams(&ex, &st, &loc_values, &has_loc, &builtins);
    ex.pos = st.body_start;
    const saved_len = ex.len;
    ex.len = st.body_end;
    wgslExecBlock(&ex);
    ex.len = saved_len;
    if (ex.flow == 4) return false;
    if (ex.has_ret_struct) {
        const sv = ex.ret_struct;
        if (sv.def_idx >= 0) {
            const def = &ex.structs[@intCast(sv.def_idx)];
            for (0..def.field_len) |fi| {
                const fld = def.fields[fi];
                var val = sv.fields[fi];
                if (fld.builtin == 1) {
                    val.n = 4;
                    base.pos = val;
                } else if (fld.location >= 0 and fld.location < 8) {
                    base.varyings[@intCast(fld.location)] = val;
                    base.has_varying[@intCast(fld.location)] = true;
                    if (fld.location == 0) {
                        base.color = val;
                        base.color.n = 4;
                        if (val.n < 4) base.color.v[3] = 1;
                        base.has_color = true;
                    }
                    if (fld.location == 1) {
                        base.uv = val;
                        base.uv.n = 2;
                        base.has_uv = true;
                    }
                }
            }
            return true;
        }
    }
    if (ex.has_ret) {
        var val = ex.ret;
        val.n = 4;
        if (ex.ret.n == 2) {
            val.v[2] = 0;
            val.v[3] = 1;
        } else if (ex.ret.n == 3) {
            val.v[3] = 1;
        }
        base.pos = val;
        return true;
    }
    return false;
}
fn gpuFragmentOnce(dev: *GpuDevice, pipe: *GpuPipeline, varyings: *const [8]Value, has_varying: *const [8]bool, color: Value, uv: Value, frag_pos: Value, front: bool, deriv_dx: ?*const [16]Value, deriv_dy: ?*const [16]Value, args_out: ?*[16]Value, count_out: ?*usize) Value {
    const shader = gpuShader(dev, pipe.shader) orelse return color;
    const source = shader.source orelse return color;
    const len = c.strlen(source);
    var ex = WgslExec{ .dev = dev, .bind = gpuBind(dev, dev.cur_bind), .src = source, .len = len };
    if (deriv_dx) |dx| {
        ex.deriv_dx = dx.*;
        ex.has_deriv = true;
    }
    if (deriv_dy) |dy| ex.deriv_dy = dy.*;
    wgslParseBindings(&ex, source, len);
    wgslInitGlobals(&ex);
    const st = wgslParseStage(&ex, "@fragment");
    if (!st.found) return color;
    var loc_values = varyings.*;
    var has_loc = has_varying.*;
    if (!has_loc[0]) {
        loc_values[0] = color;
        has_loc[0] = true;
    }
    if (!has_loc[1]) {
        loc_values[1] = uv;
        has_loc[1] = true;
    }
    var builtins: [12]Value = @splat(.{});
    builtins[1] = frag_pos;
    builtins[4] = scalar(if (front) 1 else 0);
    builtins[6] = scalar(0);
    wgslDeclareStageParams(&ex, &st, &loc_values, &has_loc, &builtins);
    ex.frag_color = color;
    ex.frag_uv = uv;
    wgslBuiltinParam(source, len, "@location(0)", &ex.frag_param);
    if (wgslFindVar(&ex, "color") == null) wgslDeclare(&ex, "color", color);
    if (wgslFindVar(&ex, "v_color") == null) wgslDeclare(&ex, "v_color", color);
    if (wgslFindVar(&ex, "uv") == null) wgslDeclare(&ex, "uv", uv);
    if (wgslFindVar(&ex, "v_uv") == null) wgslDeclare(&ex, "v_uv", uv);
    if (wgslFindVar(&ex, "texcoord") == null) wgslDeclare(&ex, "texcoord", uv);
    ex.pos = st.body_start;
    const saved_len = ex.len;
    ex.len = st.body_end;
    wgslExecBlock(&ex);
    ex.len = saved_len;
    if (args_out) |ao| ao.* = ex.deriv_args;
    if (count_out) |co| co.* = ex.deriv_count;
    if (ex.flow == 4) {
        var r = Value{ .n = 4 };
        r.v[3] = -1;
        return r;
    }
    if (ex.has_ret_struct) {
        const sv = ex.ret_struct;
        if (sv.def_idx >= 0) {
            const def = &ex.structs[@intCast(sv.def_idx)];
            for (0..def.field_len) |fi| {
                if (def.fields[fi].location == 0 or def.fields[fi].builtin == 0) {
                    var r = sv.fields[fi];
                    r.n = 4;
                    if (sv.fields[fi].n < 4) r.v[3] = 1;
                    return r;
                }
            }
        }
    }
    if (ex.has_ret) {
        var r = ex.ret;
        r.n = 4;
        if (ex.ret.n < 4) r.v[3] = 1;
        return r;
    }
    return color;
}
fn gpuFragmentColor(dev: *GpuDevice, pipe: *GpuPipeline, varyings: *const [8]Value, has_varying: *const [8]bool, grad_dx: *const [8]Value, grad_dy: *const [8]Value, color: Value, uv: Value, frag_pos: Value, front: bool) Value {
    const shader = gpuShader(dev, pipe.shader) orelse return color;
    const source = shader.source orelse return color;
    const len = c.strlen(source);
    const uses_deriv = findSubstr(source, len, "dpdx", 0) != null or findSubstr(source, len, "dpdy", 0) != null or findSubstr(source, len, "fwidth", 0) != null;
    if (!uses_deriv) {
        return gpuFragmentOnce(dev, pipe, varyings, has_varying, color, uv, frag_pos, front, null, null, null, null);
    }
    var center_args: [16]Value = @splat(.{});
    var center_count: usize = 0;
    _ = gpuFragmentOnce(dev, pipe, varyings, has_varying, color, uv, frag_pos, front, null, null, &center_args, &center_count);
    var varyings_x: [8]Value = @splat(.{});
    var varyings_y: [8]Value = @splat(.{});
    for (0..8) |i| {
        varyings_x[i] = varyings[i];
        varyings_y[i] = varyings[i];
        for (0..4) |k| {
            varyings_x[i].v[k] += grad_dx[i].v[k];
            varyings_y[i].v[k] += grad_dy[i].v[k];
        }
    }
    var color_x = color;
    var color_y = color;
    var uv_x = uv;
    var uv_y = uv;
    for (0..4) |k| {
        color_x.v[k] += grad_dx[0].v[k];
        color_y.v[k] += grad_dy[0].v[k];
    }
    for (0..2) |k| {
        uv_x.v[k] += grad_dx[1].v[k];
        uv_y.v[k] += grad_dy[1].v[k];
    }
    var dx_args: [16]Value = @splat(.{});
    var dy_args: [16]Value = @splat(.{});
    var dummy: usize = 0;
    var fp_x = frag_pos;
    fp_x.v[0] += 1;
    _ = gpuFragmentOnce(dev, pipe, &varyings_x, has_varying, color_x, uv_x, fp_x, front, null, null, &dx_args, &dummy);
    var fp_y = frag_pos;
    fp_y.v[1] += 1;
    _ = gpuFragmentOnce(dev, pipe, &varyings_y, has_varying, color_y, uv_y, fp_y, front, null, null, &dy_args, &dummy);
    var deriv_dx: [16]Value = @splat(.{});
    var deriv_dy: [16]Value = @splat(.{});
    for (0..16) |i| {
        deriv_dx[i].n = center_args[i].n;
        deriv_dy[i].n = center_args[i].n;
        for (0..16) |k| {
            deriv_dx[i].v[k] = dx_args[i].v[k] - center_args[i].v[k];
            deriv_dy[i].v[k] = dy_args[i].v[k] - center_args[i].v[k];
        }
    }
    return gpuFragmentOnce(dev, pipe, varyings, has_varying, color, uv, frag_pos, front, &deriv_dx, &deriv_dy, null, null);
}
fn gpuWriteFragment(dev: *GpuDevice, pipe: *GpuPipeline, target: Target, x: c_int, y: c_int, depth: f32, color_in: Value) void {
    if (x < 0 or y < 0 or x >= target.w or y >= target.h) return;
    const sample_count = gpuEffectiveSampleCount(dev, pipe);
    if (sample_count <= 1 and pipe.alpha_to_coverage and color_in.v[3] < 1) {
        const hash = (@as(u32, @intCast(x)) *% 2246822519) ^ (@as(u32, @intCast(y)) *% 3266489917);
        if (@as(f32, @floatFromInt(hash & 0xFFFF)) / 65535.0 > clampf(color_in.v[3], 0, 1)) return;
    }
    if (dev.has_scissor) {
        if (x < dev.sc_x or x >= dev.sc_x + dev.sc_w or y < dev.sc_y or y >= dev.sc_y + dev.sc_h) return;
    }
    const pixels = target.pixels orelse return;
    const idx = @as(usize, @intCast(y)) * @as(usize, @intCast(target.w)) + @as(usize, @intCast(x));
    if (sample_count > 1) {
        var msaa_px: ?[*]u32 = null;
        var msaa_dep: ?[*]f32 = null;
        var msaa_st: ?[*]u8 = null;
        var ready_ptr: ?*bool = null;
        var wide_tex: ?*GpuTexture = null;
        if (dev.pass_texture != 0) {
            const t = gpuTexture(dev, dev.pass_texture) orelse {
                dev.draw_error = abi.ERR_INVALID;
                return;
            };
            if (!gpuEnsureMsaaTexture(dev, t)) {
                dev.draw_error = abi.ERR_OOM;
                return;
            }
            if (gpuNeedsWide(t.format) and !gpuEnsureWide(dev, t)) {
                dev.draw_error = abi.ERR_OOM;
                return;
            }
            wide_tex = t;
            msaa_px = t.msaa_pixels;
            msaa_dep = t.msaa_depth;
            msaa_st = t.msaa_stencil;
            ready_ptr = &t.msaa_ready;
        } else {
            if (!gpuEnsureMsaaDevice(dev, target.w, target.h, sample_count)) {
                dev.draw_error = abi.ERR_OOM;
                return;
            }
            msaa_px = dev.msaa_pixels;
            msaa_dep = dev.msaa_depth;
            msaa_st = dev.msaa_stencil;
            ready_ptr = &dev.msaa_ready;
        }
        const samples = msaa_px orelse return;
        const count: usize = @intCast(sample_count);
        if (ready_ptr) |rp| {
            if (!rp.*) {
                const total = @as(usize, @intCast(target.w)) * @as(usize, @intCast(target.h));
                for (0..total) |pi| {
                    for (0..count) |s| {
                        samples[pi * count + s] = pixels[pi];
                        if (msaa_dep) |md| md[pi * count + s] = if (target.depth) |dep| dep[pi] else 1;
                        if (msaa_st) |ms| ms[pi * count + s] = if (target.stencil) |st| st[pi] else 0;
                        if (wide_tex) |t| {
                            if (gpuWideValue(t, pi)) |wv| gpuWideWriteValue(t.format, t.msaa_fpixels, t.msaa_ipixels, pi * count + s, wv, .{ true, true, true, true });
                        }
                    }
                }
                rp.* = true;
            }
        }
        var mask = dev.cur_coverage_mask;
        if (pipe.alpha_to_coverage) {
            const keep: usize = @intFromFloat(@round(clampf(color_in.v[3], 0, 1) * @as(f32, @floatFromInt(count))));
            var alpha_mask: u32 = 0;
            for (0..count) |s| {
                if (s < keep) alpha_mask |= @as(u32, 1) << @intCast(s);
            }
            mask &= alpha_mask;
        }
        const biased = clampf(depth + pipe.depth_bias, 0, 1);
        var color = color_in;
        for (0..4) |i| color.v[i] = clampf(color.v[i], 0, 1);
        for (0..count) |s| {
            if ((mask >> @intCast(s)) & 1 == 0) continue;
            const sidx = idx * count + s;
            if (pipe.stencil_test and msaa_st != null) {
                const stored = (msaa_st orelse unreachable)[sidx];
                const ref: c_uint = @intCast(dev.stencil_ref & 0xFF);
                if (!stencilCompare(pipe.stencil_func, ref, stored)) {
                    (msaa_st orelse unreachable)[sidx] = stencilApply(pipe.stencil_fail, stored, dev.stencil_ref);
                    continue;
                }
            }
            if (pipe.depth_test) {
                if (msaa_dep) |md| {
                    const pass = switch (pipe.depth_func) {
                        0x0200 => false,
                        0x0201 => biased < md[sidx],
                        0x0202 => biased == md[sidx],
                        0x0203 => biased <= md[sidx],
                        0x0204 => biased > md[sidx],
                        0x0205 => biased != md[sidx],
                        0x0206 => biased >= md[sidx],
                        0x0207 => true,
                        else => biased < md[sidx],
                    };
                    if (!pass) continue;
                }
            }
            if (msaa_dep) |md| {
                if (pipe.depth_write) md[sidx] = biased;
            }
            if (pipe.stencil_test and msaa_st != null) {
                const stored = (msaa_st orelse unreachable)[sidx];
                (msaa_st orelse unreachable)[sidx] = stencilApply(pipe.stencil_pass, stored, dev.stencil_ref);
            }
            const target_srgb = gpuIsSrgbFormat(target.format);
            var dst = unpack32(samples[sidx]);
            if (target_srgb) dst = glSrgbDecodeValue(dst);
            var out = color;
            if (pipe.blend) {
                for (0..4) |i| {
                    const sf = blendFactorChanC(if (i == 3) pipe.blend_src_a else pipe.blend_src, color, dst, i, dev.blend_constant);
                    const df = blendFactorChanC(if (i == 3) pipe.blend_dst_a else pipe.blend_dst, color, dst, i, dev.blend_constant);
                    const eq = if (i == 3) pipe.blend_op_a else pipe.blend_op;
                    out.v[i] = switch (eq) {
                        0x800A => color.v[i] * sf - dst.v[i] * df,
                        0x800B => dst.v[i] * df - color.v[i] * sf,
                        0x8007 => if (color.v[i] < dst.v[i]) color.v[i] else dst.v[i],
                        0x8008 => if (color.v[i] > dst.v[i]) color.v[i] else dst.v[i],
                        else => color.v[i] * sf + dst.v[i] * df,
                    };
                }
            }
            samples[sidx] = glPackTargetPixel(out, samples[sidx], .{ (pipe.color_mask & 1) != 0, (pipe.color_mask & 2) != 0, (pipe.color_mask & 4) != 0, (pipe.color_mask & 8) != 0 }, target_srgb);
            if (wide_tex) |t| {
                if (t.msaa_fpixels != null or t.msaa_ipixels != null) {
                    const dst_wide = gpuWideValueFrom(t.format, t.msaa_fpixels, t.msaa_ipixels, sidx) orelse Value{ .n = 4 };
                    const wide_out = gpuBlendWideValue(pipe, dev, t.format, color_in, dst_wide);
                    gpuWideWriteValue(t.format, t.msaa_fpixels, t.msaa_ipixels, sidx, wide_out, .{ (pipe.color_mask & 1) != 0, (pipe.color_mask & 2) != 0, (pipe.color_mask & 4) != 0, (pipe.color_mask & 8) != 0 });
                }
            }
        }
        const resolve_srgb = gpuIsSrgbFormat(target.format);
        var sum = [4]f32{ 0, 0, 0, 0 };
        for (0..count) |s| {
            var col = unpack32(samples[idx * count + s]);
            if (resolve_srgb) col = glSrgbDecodeValue(col);
            for (0..3) |k| sum[k] += col.v[k] * col.v[3];
            sum[3] += col.v[3];
        }
        var resolved = Value{ .n = 4 };
        resolved.v[3] = sum[3] / @as(f32, @floatFromInt(count));
        if (resolved.v[3] > 0) {
            for (0..3) |k| resolved.v[k] = (sum[k] / @as(f32, @floatFromInt(count))) / resolved.v[3];
        }
        pixels[idx] = glPackTargetPixel(resolved, 0, .{ true, true, true, true }, resolve_srgb);
        if (wide_tex) |t| {
            if (t.msaa_fpixels != null or t.msaa_ipixels != null) {
                var wsum = [4]f64{ 0, 0, 0, 0 };
                var usum = [4]u64{ 0, 0, 0, 0 };
                var isum = [4]i64{ 0, 0, 0, 0 };
                for (0..count) |sm| {
                    if (gpuWideValueFrom(t.format, t.msaa_fpixels, t.msaa_ipixels, idx * count + sm)) |wv| {
                        for (0..4) |k| {
                            wsum[k] += wv.v[k];
                            usum[k] += wv.u[k];
                            isum[k] += @as(i32, @bitCast(wv.u[k]));
                        }
                    }
                }
                var avg = Value{ .n = 4, .has_u = t.msaa_ipixels != null, .u_signed = gpuIsSignedFormat(t.format) };
                for (0..4) |k| {
                    avg.v[k] = @floatCast(wsum[k] / @as(f64, @floatFromInt(count)));
                    avg.u[k] = if (avg.u_signed) @bitCast(@as(i32, @intCast(@divFloor(isum[k] + @as(i64, @intCast(count / 2)), @as(i64, @intCast(count)))))) else @intCast((usum[k] + count / 2) / count);
                }
                gpuWideWriteValue(t.format, t.fpixels, t.ipixels, idx, avg, .{ true, true, true, true });
                if (dev.pass_resolve_texture != 0 and dev.pass_resolve_texture != dev.pass_texture) {
                    if (gpuTexture(dev, dev.pass_resolve_texture)) |rt| {
                        if (rt.format == t.format and x < rt.w and y < rt.h) {
                            if (gpuEnsureWide(dev, rt)) {
                                gpuWideWriteValue(rt.format, rt.fpixels, rt.ipixels, @as(usize, @intCast(y)) * @as(usize, @intCast(rt.w)) + @as(usize, @intCast(x)), avg, .{ true, true, true, true });
                            } else dev.draw_error = abi.ERR_OOM;
                        }
                    }
                }
            }
        }
        if (target.depth) |dep| {
            if (msaa_dep) |md| dep[idx] = md[idx * count];
        }
        if (target.stencil) |st| {
            if (msaa_st) |ms| st[idx] = ms[idx * count];
        }
        if (dev.pass_resolve_texture != 0 and dev.pass_resolve_texture != dev.pass_texture) {
            if (gpuTexture(dev, dev.pass_resolve_texture)) |rt| {
                if (rt.pixels) |rp| {
                    if (x < rt.w and y < rt.h) {
                        rp[@as(usize, @intCast(y)) * @as(usize, @intCast(rt.w)) + @as(usize, @intCast(x))] = pixels[idx];
                    }
                }
            }
        }
        return;
    }
    if (pipe.stencil_test and target.stencil != null) {
        const stored = (target.stencil orelse unreachable)[idx];
        const ref: c_uint = @intCast(dev.stencil_ref & 0xFF);
        if (!stencilCompare(pipe.stencil_func, ref, stored)) {
            (target.stencil orelse unreachable)[idx] = stencilApply(pipe.stencil_fail, stored, dev.stencil_ref);
            return;
        }
    }
    const biased_depth = clampf(depth + pipe.depth_bias, 0, 1);
    if (pipe.depth_test) {
        if (target.depth) |dep| {
            const pass = switch (pipe.depth_func) {
                0x0200 => false,
                0x0201 => biased_depth < dep[idx],
                0x0202 => biased_depth == dep[idx],
                0x0203 => biased_depth <= dep[idx],
                0x0204 => biased_depth > dep[idx],
                0x0205 => biased_depth != dep[idx],
                0x0206 => biased_depth >= dep[idx],
                0x0207 => true,
                else => biased_depth < dep[idx],
            };
            if (!pass) return;
        }
    }
    if (target.depth) |dep| {
        if (pipe.depth_write) dep[idx] = biased_depth;
    }
    if (pipe.stencil_test and target.stencil != null) {
        const stored = (target.stencil orelse unreachable)[idx];
        (target.stencil orelse unreachable)[idx] = stencilApply(pipe.stencil_pass, stored, dev.stencil_ref);
    }
    var color = color_in;
    for (0..4) |i| color.v[i] = clampf(color.v[i], 0, 1);
    const target_srgb = gpuIsSrgbFormat(target.format);
    var dst = unpack32(pixels[idx]);
    if (target_srgb) dst = glSrgbDecodeValue(dst);
    var out = color;
    if (pipe.blend) {
        for (0..4) |i| {
            const sf = blendFactorChanC(if (i == 3) pipe.blend_src_a else pipe.blend_src, color, dst, i, dev.blend_constant);
            const df = blendFactorChanC(if (i == 3) pipe.blend_dst_a else pipe.blend_dst, color, dst, i, dev.blend_constant);
            const eq = if (i == 3) pipe.blend_op_a else pipe.blend_op;
            out.v[i] = switch (eq) {
                0x800A => color.v[i] * sf - dst.v[i] * df,
                0x800B => dst.v[i] * df - color.v[i] * sf,
                0x8007 => if (color.v[i] < dst.v[i]) color.v[i] else dst.v[i],
                0x8008 => if (color.v[i] > dst.v[i]) color.v[i] else dst.v[i],
                else => color.v[i] * sf + dst.v[i] * df,
            };
        }
    }
    pixels[idx] = glPackTargetPixel(out, pixels[idx], .{ (pipe.color_mask & 1) != 0, (pipe.color_mask & 2) != 0, (pipe.color_mask & 4) != 0, (pipe.color_mask & 8) != 0 }, target_srgb);
    if (dev.pass_texture != 0) {
        if (gpuTexture(dev, dev.pass_texture)) |t| {
            if (gpuNeedsWide(t.format) and !gpuEnsureWide(dev, t)) dev.draw_error = abi.ERR_OOM;
            if (gpuNeedsWide(t.format) and gpuEnsureWide(dev, t)) {
                const dst_wide = gpuWideValue(t, idx) orelse Value{ .n = 4 };
                const wide_out = gpuBlendWideValue(pipe, dev, t.format, color_in, dst_wide);
                gpuWideWriteValue(t.format, t.fpixels, t.ipixels, idx, wide_out, .{ (pipe.color_mask & 1) != 0, (pipe.color_mask & 2) != 0, (pipe.color_mask & 4) != 0, (pipe.color_mask & 8) != 0 });
                if (dev.pass_resolve_texture != 0 and dev.pass_resolve_texture != dev.pass_texture) {
                    if (gpuTexture(dev, dev.pass_resolve_texture)) |rt| {
                        if (rt.format == t.format and gpuNeedsWide(rt.format) and !gpuEnsureWide(dev, rt)) dev.draw_error = abi.ERR_OOM;
                        if (rt.format == t.format and gpuEnsureWide(dev, rt) and x < rt.w and y < rt.h and rt.pixels != null) {
                            const ridx = @as(usize, @intCast(y)) * @as(usize, @intCast(rt.w)) + @as(usize, @intCast(x));
                            rt.pixels.?[ridx] = pixels[idx];
                            gpuWideWriteValue(rt.format, rt.fpixels, rt.ipixels, ridx, wide_out, .{ (pipe.color_mask & 1) != 0, (pipe.color_mask & 2) != 0, (pipe.color_mask & 4) != 0, (pipe.color_mask & 8) != 0 });
                        }
                    }
                }
            }
        }
    }
}
fn gpuScreen(dev: *GpuDevice, v: GpuVertex) [3]f32 {
    const w = if (v.pos.v[3] == 0) 1 else v.pos.v[3];
    const ndc_x = v.pos.v[0] / w;
    const ndc_y = v.pos.v[1] / w;
    const ndc_z = v.pos.v[2] / w;
    const sx = dev.vp_x + (ndc_x + 1.0) * 0.5 * dev.vp_w;
    const sy = dev.vp_y + (1.0 - ndc_y) * 0.5 * dev.vp_h;
    const depth = dev.vp_min_depth + ndc_z * (dev.vp_max_depth - dev.vp_min_depth);
    return .{ sx, sy, depth };
}
fn lerpGpuVertex(a: GpuVertex, b: GpuVertex, t: f32) GpuVertex {
    var r = a;
    for (0..4) |k| {
        r.pos.v[k] = a.pos.v[k] + (b.pos.v[k] - a.pos.v[k]) * t;
        r.color.v[k] = a.color.v[k] + (b.color.v[k] - a.color.v[k]) * t;
    }
    for (0..2) |k| r.uv.v[k] = a.uv.v[k] + (b.uv.v[k] - a.uv.v[k]) * t;
    for (0..8) |loc| {
        r.varyings[loc] = a.varyings[loc];
        for (0..16) |k| r.varyings[loc].v[k] = a.varyings[loc].v[k] + (b.varyings[loc].v[k] - a.varyings[loc].v[k]) * t;
        r.has_varying[loc] = a.has_varying[loc] or b.has_varying[loc];
    }
    return r;
}
fn clipDistGpu(pos: Value, plane: usize) f32 {
    return switch (plane) {
        0 => pos.v[3] + pos.v[0],
        1 => pos.v[3] - pos.v[0],
        2 => pos.v[3] + pos.v[1],
        3 => pos.v[3] - pos.v[1],
        4 => pos.v[2],
        else => pos.v[3] - pos.v[2],
    };
}
fn gpuRasterTriangle(dev: *GpuDevice, pipe: *GpuPipeline, target: Target, verts: [3]GpuVertex) void {
    for (verts) |v| {
        if (!posFinite(v.pos)) return;
    }
    var poly: [16]GpuVertex = @splat(.{});
    var poly_len: usize = 3;
    for (0..3) |i| poly[i] = verts[i];
    for (0..6) |plane| {
        if (poly_len == 0) return;
        var out_poly: [16]GpuVertex = @splat(.{});
        var out_len: usize = 0;
        for (0..poly_len) |i| {
            const cur = poly[i];
            const prev = poly[(i + poly_len - 1) % poly_len];
            const dc = clipDistGpu(cur.pos, plane);
            const dp = clipDistGpu(prev.pos, plane);
            if ((dc >= 0) != (dp >= 0)) {
                if (out_len < 16) {
                    out_poly[out_len] = lerpGpuVertex(prev, cur, dp / (dp - dc));
                    out_len += 1;
                }
            }
            if (dc >= 0 and out_len < 16) {
                out_poly[out_len] = cur;
                out_len += 1;
            }
        }
        poly = out_poly;
        poly_len = out_len;
    }
    if (poly_len < 3) return;
    for (1..poly_len - 1) |i| {
        gpuRasterTriangleClipped(dev, pipe, target, .{ poly[0], poly[i], poly[i + 1] });
    }
}
fn gpuRasterTriangleClipped(dev: *GpuDevice, pipe: *GpuPipeline, target: Target, verts: [3]GpuVertex) void {
    for (verts) |v| {
        if (v.pos.v[3] <= 0) return;
    }
    const p0 = gpuScreen(dev, verts[0]);
    const p1 = gpuScreen(dev, verts[1]);
    const p2 = gpuScreen(dev, verts[2]);
    const area = (p1[0] - p0[0]) * (p2[1] - p0[1]) - (p1[1] - p0[1]) * (p2[0] - p0[0]);
    if (absf(area) < 1.0e-9) return;
    const front = if (pipe.front_ccw) area < 0 else area > 0;
    if (pipe.cull == 1 and !front) return;
    if (pipe.cull == 2 and front) return;
    var minx = p0[0];
    var maxx = p0[0];
    var miny = p0[1];
    var maxy = p0[1];
    for ([2][3]f32{ p1, p2 }) |p| {
        if (p[0] < minx) minx = p[0];
        if (p[0] > maxx) maxx = p[0];
        if (p[1] < miny) miny = p[1];
        if (p[1] > maxy) maxy = p[1];
    }
    var x0: c_int = safeCInt(floorf(clampf(minx, -1048576, 1048576)));
    var y0: c_int = safeCInt(floorf(clampf(miny, -1048576, 1048576)));
    var x1: c_int = safeCInt(floorf(clampf(maxx, -1048576, 1048575))) + 1;
    var y1: c_int = safeCInt(floorf(clampf(maxy, -1048576, 1048575))) + 1;
    if (x0 < 0) x0 = 0;
    if (y0 < 0) y0 = 0;
    if (x1 > target.w) x1 = target.w;
    if (y1 > target.h) y1 = target.h;
    var y = y0;
    while (y < y1) : (y += 1) {
        var x = x0;
        while (x < x1) : (x += 1) {
            const px = @as(f32, @floatFromInt(x)) + 0.5;
            const py = @as(f32, @floatFromInt(y)) + 0.5;
            const w0 = ((p1[0] - px) * (p2[1] - py) - (p1[1] - py) * (p2[0] - px)) / area;
            const w1 = ((p2[0] - px) * (p0[1] - py) - (p2[1] - py) * (p0[0] - px)) / area;
            const w2 = 1.0 - w0 - w1;
            const sample_count = gpuEffectiveSampleCount(dev, pipe);
            var coverage_mask: u32 = 0xF;
            if (sample_count > 1) {
                coverage_mask = 0;
                const cnt: usize = @intCast(sample_count);
                for (0..cnt) |s| {
                    const sp = gpuSamplePos(sample_count, s);
                    const sx = @as(f32, @floatFromInt(x)) + sp[0];
                    const sy = @as(f32, @floatFromInt(y)) + sp[1];
                    const sw0 = ((p1[0] - sx) * (p2[1] - sy) - (p1[1] - sy) * (p2[0] - sx)) / area;
                    const sw1 = ((p2[0] - sx) * (p0[1] - sy) - (p2[1] - sy) * (p0[0] - sx)) / area;
                    const sw2 = 1.0 - sw0 - sw1;
                    if (sw0 >= 0 and sw1 >= 0 and sw2 >= 0) coverage_mask |= @as(u32, 1) << @intCast(s);
                }
                if (coverage_mask == 0) continue;
            } else if (w0 < 0 or w1 < 0 or w2 < 0) continue;
            const iw0 = w0 / verts[0].pos.v[3];
            const iw1 = w1 / verts[1].pos.v[3];
            const iw2 = w2 / verts[2].pos.v[3];
            const iw_sum = iw0 + iw1 + iw2;
            if (iw_sum == 0) continue;
            var color = Value{ .n = 4 };
            var uv = Value{ .n = 2 };
            for (0..4) |k| color.v[k] = (verts[0].color.v[k] * iw0 + verts[1].color.v[k] * iw1 + verts[2].color.v[k] * iw2) / iw_sum;
            for (0..2) |k| uv.v[k] = (verts[0].uv.v[k] * iw0 + verts[1].uv.v[k] * iw1 + verts[2].uv.v[k] * iw2) / iw_sum;
            var varyings: [8]Value = @splat(.{});
            var has_varying: [8]bool = @splat(false);
            var grad_dx: [8]Value = @splat(.{});
            var grad_dy: [8]Value = @splat(.{});
            var uv_dx: [2]f32 = .{ 0, 0 };
            var uv_dy: [2]f32 = .{ 0, 0 };
            for (0..8) |loc| {
                has_varying[loc] = verts[0].has_varying[loc] or verts[1].has_varying[loc] or verts[2].has_varying[loc];
                varyings[loc].n = verts[0].varyings[loc].n;
                for (0..4) |k| varyings[loc].v[k] = (verts[0].varyings[loc].v[k] * iw0 + verts[1].varyings[loc].v[k] * iw1 + verts[2].varyings[loc].v[k] * iw2) / iw_sum;
            }
            {
                const qx = px + 1;
                const dw0 = ((p1[0] - qx) * (p2[1] - py) - (p1[1] - py) * (p2[0] - qx)) / area;
                const dw1 = ((p2[0] - qx) * (p0[1] - py) - (p2[1] - py) * (p0[0] - qx)) / area;
                const dw2 = 1.0 - dw0 - dw1;
                const diw0 = dw0 / verts[0].pos.v[3];
                const diw1 = dw1 / verts[1].pos.v[3];
                const diw2 = dw2 / verts[2].pos.v[3];
                const diw_sum = diw0 + diw1 + diw2;
                const qy = py + 1;
                const ew0 = ((p1[0] - px) * (p2[1] - qy) - (p1[1] - qy) * (p2[0] - px)) / area;
                const ew1 = ((p2[0] - px) * (p0[1] - qy) - (p2[1] - qy) * (p0[0] - px)) / area;
                const ew2 = 1.0 - ew0 - ew1;
                const eiw0 = ew0 / verts[0].pos.v[3];
                const eiw1 = ew1 / verts[1].pos.v[3];
                const eiw2 = ew2 / verts[2].pos.v[3];
                const eiw_sum = eiw0 + eiw1 + eiw2;
                if (diw_sum != 0 and eiw_sum != 0) {
                    for (0..8) |loc| {
                        for (0..4) |k| {
                            grad_dx[loc].v[k] = (verts[0].varyings[loc].v[k] * diw0 + verts[1].varyings[loc].v[k] * diw1 + verts[2].varyings[loc].v[k] * diw2) / diw_sum - varyings[loc].v[k];
                            grad_dy[loc].v[k] = (verts[0].varyings[loc].v[k] * eiw0 + verts[1].varyings[loc].v[k] * eiw1 + verts[2].varyings[loc].v[k] * eiw2) / eiw_sum - varyings[loc].v[k];
                        }
                    }
                    for (0..2) |k| {
                        uv_dx[k] = (verts[0].uv.v[k] * diw0 + verts[1].uv.v[k] * diw1 + verts[2].uv.v[k] * diw2) / diw_sum - uv.v[k];
                        uv_dy[k] = (verts[0].uv.v[k] * eiw0 + verts[1].uv.v[k] * eiw1 + verts[2].uv.v[k] * eiw2) / eiw_sum - uv.v[k];
                    }
                    if (uv_dx[0] == 0 and uv_dx[1] == 0 and uv_dy[0] == 0 and uv_dy[1] == 0 and has_varying[0]) {
                        uv_dx = .{ grad_dx[0].v[0], grad_dx[0].v[1] };
                        uv_dy = .{ grad_dy[0].v[0], grad_dy[0].v[1] };
                    }
                }
            }
            const depth = p0[2] * w0 + p1[2] * w1 + p2[2] * w2;
            var frag_pos = Value{ .n = 4 };
            frag_pos.v = .{ px, py, depth, iw_sum, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
            const saved_uv_dx = dev.cur_uv_dx;
            const saved_uv_dy = dev.cur_uv_dy;
            const saved_mask = dev.cur_coverage_mask;
            dev.cur_uv_dx = uv_dx;
            dev.cur_uv_dy = uv_dy;
            dev.cur_coverage_mask = coverage_mask;
            const frag = gpuFragmentColor(dev, pipe, &varyings, &has_varying, &grad_dx, &grad_dy, color, uv, frag_pos, front);
            if (frag.v[3] >= 0) gpuWriteFragment(dev, pipe, target, x, y, depth, frag);
            dev.cur_uv_dx = saved_uv_dx;
            dev.cur_uv_dy = saved_uv_dy;
            dev.cur_coverage_mask = saved_mask;
        }
    }
}
fn gpuDrawIndices(dev: *GpuDevice, indices: [*]const usize, count: usize, instance_count: usize, first_instance: usize) c_int {
    const pipe = gpuPipeline(dev, dev.cur_pipeline) orelse return abi.ERR_INVALID;
    const target = gpuTarget(dev);
    if (target.w <= 0 or target.h <= 0) return abi.ERR_INVALID;
    dev.draw_error = 0;
    {
        const sample_count = gpuEffectiveSampleCount(dev, pipe);
        if (dev.pass_texture != 0) {
            const t = gpuTexture(dev, dev.pass_texture) orelse return abi.ERR_INVALID;
            if (gpuNeedsWide(t.format) and !gpuEnsureWide(dev, t)) return abi.ERR_OOM;
            if (sample_count > 1 and !gpuEnsureMsaaTexture(dev, t)) return abi.ERR_OOM;
            if (dev.pass_resolve_texture != 0 and dev.pass_resolve_texture != dev.pass_texture) {
                const rt = gpuTexture(dev, dev.pass_resolve_texture) orelse return abi.ERR_INVALID;
                if (rt.format == t.format and gpuNeedsWide(rt.format) and !gpuEnsureWide(dev, rt)) return abi.ERR_OOM;
            }
        } else if (sample_count > 1 and !gpuEnsureMsaaDevice(dev, target.w, target.h, sample_count)) {
            return abi.ERR_OOM;
        }
    }
    var inst: usize = 0;
    while (inst < instance_count) : (inst += 1) {
    const instance = first_instance + inst;
    if (pipe.topology == 0) {
        for (0..count) |i| {
            const v = gpuVertex(dev, pipe, indices[i], instance);
            const p = gpuScreen(dev, v);
            const zero_grad: [8]Value = @splat(.{});
            var frag_pos = Value{ .n = 4 };
            frag_pos.v = .{ p[0], p[1], p[2], 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
            const frag = gpuFragmentColor(dev, pipe, &v.varyings, &v.has_varying, &zero_grad, &zero_grad, v.color, v.uv, frag_pos, true);
            var outside = !posFinite(v.pos);
            for (0..6) |plane| {
                if (clipDistGpu(v.pos, plane) < 0) outside = true;
            }
            if (!outside and frag.v[3] >= 0) gpuWriteFragment(dev, pipe, target, @intFromFloat(clampf(floorf(p[0]), -32768, 32768)), @intFromFloat(clampf(floorf(p[1]), -32768, 32768)), p[2], frag);
        }
        continue;
    }
    if (pipe.topology == 1 or pipe.topology == 2 or pipe.topology == 3) {
        var i: usize = 0;
        const step: usize = if (pipe.topology == 1) 2 else 1;
        const seg_count: usize = if (pipe.topology == 2) count else count -| 1;
        while (i < seg_count) : (i += step) {
            const a = gpuVertex(dev, pipe, indices[i], instance);
            const b = gpuVertex(dev, pipe, indices[(i + 1) % count], instance);
            var t0: f32 = 0;
            var t1: f32 = 1;
            var line_out = !posFinite(a.pos) or !posFinite(b.pos);
            for (0..6) |plane| {
                const da = clipDistGpu(a.pos, plane);
                const db = clipDistGpu(b.pos, plane);
                if (da < 0 and db < 0) line_out = true;
                if ((da < 0) != (db < 0)) {
                    const t = da / (da - db);
                    if (da < 0) {
                        if (t > t0) t0 = t;
                    } else if (t < t1) t1 = t;
                }
            }
            if (line_out or t0 > t1) continue;
            const a_clip = lerpGpuVertex(a, b, t0);
            const b_clip = lerpGpuVertex(a, b, t1);
            const pa = gpuScreen(dev, a_clip);
            const pb = gpuScreen(dev, b_clip);
            const dx = pb[0] - pa[0];
            const dy = pb[1] - pa[1];
            const steps_f = if (absf(dx) > absf(dy)) absf(dx) else absf(dy);
            var steps: usize = @intFromFloat(clampf(steps_f + 1, 1, 100000));
            if (steps < 1) steps = 1;
            if (steps > 100000) steps = 100000;
            for (0..steps + 1) |si| {
                const t = @as(f32, @floatFromInt(si)) / @as(f32, @floatFromInt(steps));
                var color = Value{ .n = 4 };
                var uv = Value{ .n = 2 };
                for (0..4) |k| color.v[k] = a_clip.color.v[k] + (b_clip.color.v[k] - a_clip.color.v[k]) * t;
                for (0..2) |k| uv.v[k] = a_clip.uv.v[k] + (b_clip.uv.v[k] - a_clip.uv.v[k]) * t;
                var varyings: [8]Value = @splat(.{});
                var has_varying: [8]bool = @splat(false);
                for (0..8) |loc| {
                    has_varying[loc] = a_clip.has_varying[loc] or b_clip.has_varying[loc];
                    varyings[loc].n = a_clip.varyings[loc].n;
                    for (0..4) |k| varyings[loc].v[k] = a_clip.varyings[loc].v[k] + (b_clip.varyings[loc].v[k] - a_clip.varyings[loc].v[k]) * t;
                }
                const zero_grad: [8]Value = @splat(.{});
                var frag_pos = Value{ .n = 4 };
                frag_pos.v = .{ pa[0] + dx * t, pa[1] + dy * t, pa[2] + (pb[2] - pa[2]) * t, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
                const frag = gpuFragmentColor(dev, pipe, &varyings, &has_varying, &zero_grad, &zero_grad, color, uv, frag_pos, true);
                if (frag.v[3] >= 0) gpuWriteFragment(dev, pipe, target, @intFromFloat(clampf(floorf(pa[0] + dx * t), -32768, 32768)), @intFromFloat(clampf(floorf(pa[1] + dy * t), -32768, 32768)), pa[2] + (pb[2] - pa[2]) * t, frag);
            }
        }
        continue;
    }
    if (pipe.topology == 6) {
        if (count >= 3) {
            const center = gpuVertex(dev, pipe, indices[0], instance);
            var i: usize = 1;
            while (i + 1 < count) : (i += 1) {
                gpuRasterTriangle(dev, pipe, target, .{ center, gpuVertex(dev, pipe, indices[i], instance), gpuVertex(dev, pipe, indices[i + 1], instance) });
            }
        }
        continue;
    }
    if (pipe.topology == 5) {
        var i: usize = 0;
        while (i + 2 < count) : (i += 1) {
            const a = gpuVertex(dev, pipe, indices[i], instance);
            var b = gpuVertex(dev, pipe, indices[i + 1], instance);
            var cc = gpuVertex(dev, pipe, indices[i + 2], instance);
            if (@mod(i, 2) == 1) {
                const tmp = b;
                b = cc;
                cc = tmp;
            }
            gpuRasterTriangle(dev, pipe, target, .{ a, b, cc });
        }
        continue;
    }
    var i: usize = 0;
    while (i + 2 < count) : (i += 3) {
        gpuRasterTriangle(dev, pipe, target, .{ gpuVertex(dev, pipe, indices[i], instance), gpuVertex(dev, pipe, indices[i + 1], instance), gpuVertex(dev, pipe, indices[i + 2], instance) });
    }
    }
    if (dev.draw_error != 0) return dev.draw_error;
    return abi.OK;
}
export fn if_gpu_draw(dev: ?*GpuDevice, vertex_count: c_int, first_vertex: c_int) callconv(.c) c_int {
    const d = dev orelse return abi.ERR_INVALID;
    if (!d.alive) return abi.ERR_INVALID;
    if (vertex_count <= 0 or vertex_count > 4194304 or first_vertex < 0 or first_vertex > 16777216) return abi.ERR_INVALID;
    const n: usize = @intCast(vertex_count);
    const raw = c.malloc(n * @sizeOf(usize)) orelse return abi.ERR_OOM;
    defer c.free(raw);
    const indices: [*]usize = @ptrCast(@alignCast(raw));
    for (0..n) |i| indices[i] = @as(usize, @intCast(first_vertex)) + i;
    return gpuDrawIndices(d, indices, n, 1, 0);
}
export fn if_gpu_draw_indexed(dev: ?*GpuDevice, index_count: c_int, first_index: c_int, base_vertex: c_int) callconv(.c) c_int {
    const d = dev orelse return abi.ERR_INVALID;
    if (!d.alive) return abi.ERR_INVALID;
    if (index_count <= 0 or index_count > 4194304 or first_index < 0 or first_index > 16777216) return abi.ERR_INVALID;
    const buf = gpuBuffer(d, d.index_buffer) orelse return abi.ERR_INVALID;
    const data = buf.data orelse return abi.ERR_INVALID;
    const n: usize = @intCast(index_count);
    const raw = c.malloc(n * @sizeOf(usize)) orelse return abi.ERR_OOM;
    defer c.free(raw);
    const indices: [*]usize = @ptrCast(@alignCast(raw));
    for (0..n) |i| {
        const elem: usize = @as(usize, @intCast(first_index)) + i;
        var idx: usize = 0;
        if (d.index_offset > buf.len) return abi.ERR_INVALID;
        if (d.index_format == 1) {
            const off = d.index_offset + elem * 4;
            if (off > buf.len or buf.len - off < 4) return abi.ERR_INVALID;
            idx = @as(*align(1) const u32, @ptrCast(data + off)).*;
        } else {
            const off = d.index_offset + elem * 2;
            if (off > buf.len or buf.len - off < 2) return abi.ERR_INVALID;
            idx = @as(*align(1) const u16, @ptrCast(data + off)).*;
        }
        const final_idx = @as(i64, @intCast(idx)) + @as(i64, base_vertex);
        if (final_idx < 0 or final_idx > 16777216) return abi.ERR_INVALID;
        indices[i] = @intCast(final_idx);
    }
    return gpuDrawIndices(d, indices, n, 1, 0);
}
export fn if_gpu_dispatch(dev: ?*GpuDevice, x: c_int, y: c_int, z: c_int) callconv(.c) c_int {
    const d = dev orelse return abi.ERR_INVALID;
    if (!d.alive) return abi.ERR_INVALID;
    if (x <= 0 or y <= 0 or z <= 0) return abi.ERR_INVALID;
    const total = @as(i64, x) * @as(i64, y) * @as(i64, z);
    if (total > 4194304) return abi.ERR_INVALID;
    const pipe = gpuPipeline(d, d.cur_pipeline) orelse return abi.ERR_INVALID;
    const shader = gpuShader(d, pipe.shader) orelse return abi.ERR_INVALID;
    const source = shader.source orelse return abi.ERR_INVALID;
    const len = c.strlen(source);
    var wg_x: c_int = 1;
    var wg_y: c_int = 1;
    var wg_z: c_int = 1;
    {
        var i: usize = 0;
        while (i + 11 < len) : (i += 1) {
            if (nameEq(source[i .. i + 11], "@workgroup_")) {
                var p = i;
                while (p < len and source[p] != '(') p += 1;
                if (p < len) p += 1;
                var vals = [3]c_int{ 1, 1, 1 };
                var vi: usize = 0;
                while (p < len and source[p] != ')' and vi < 3) {
                    while (p < len and !isDigit(source[p]) and source[p] != ')') p += 1;
                    var val: c_int = 0;
                    var any = false;
                    while (p < len and isDigit(source[p])) : (p += 1) {
                        if (val <= 1024) val = val * 10 + (source[p] - '0');
                        any = true;
                    }
                    if (any) {
                        vals[vi] = val;
                        vi += 1;
                    }
                }
                wg_x = vals[0];
                wg_y = vals[1];
                wg_z = vals[2];
                break;
            }
        }
    }
    if (wg_x <= 0) wg_x = 1;
    if (wg_y <= 0) wg_y = 1;
    if (wg_z <= 0) wg_z = 1;
    if (wg_x > 1024 or wg_y > 1024 or wg_z > 1024) return abi.ERR_INVALID;
    const wg_total = @as(i64, wg_x) * @as(i64, wg_y) * @as(i64, wg_z);
    if (wg_total > 1024) return abi.ERR_INVALID;
    const wg_count: usize = @intCast(wg_total);
    const raw = c.malloc(wg_count * @sizeOf(WgslExec)) orelse return abi.ERR_OOM;
    defer c.free(raw);
    const execs: [*]WgslExec = @ptrCast(@alignCast(raw));
    const state_raw = c.calloc(wg_count, 1) orelse return abi.ERR_OOM;
    defer c.free(state_raw);
    const states: [*]u8 = @ptrCast(state_raw);
    var wz: c_int = 0;
    while (wz < z) : (wz += 1) {
        var wy: c_int = 0;
        while (wy < y) : (wy += 1) {
            var wx: c_int = 0;
            while (wx < x) : (wx += 1) {
                var shared = WgslShared{};
                wgslParseSharedDecls(source, len, &shared);
                var idx: usize = 0;
                var lz: c_int = 0;
                while (lz < wg_z) : (lz += 1) {
                    var ly: c_int = 0;
                    while (ly < wg_y) : (ly += 1) {
                        var lx: c_int = 0;
                        while (lx < wg_x) : (lx += 1) {
                            execs[idx] = WgslExec{ .dev = d, .bind = gpuBind(d, d.cur_bind), .src = source, .len = len, .shared = &shared };
                            const ex = &execs[idx];
                            wgslParseBindings(ex, source, len);
                            wgslInitGlobals(ex);
                            const st = wgslParseStage(ex, "@compute");
                            if (!st.found) return abi.ERR_PARSE;
                            var gid = Value{ .n = 3 };
                            gid.v[0] = @floatFromInt(wx * wg_x + lx);
                            gid.v[1] = @floatFromInt(wy * wg_y + ly);
                            gid.v[2] = @floatFromInt(wz * wg_z + lz);
                            var lid = Value{ .n = 3 };
                            lid.v[0] = @floatFromInt(lx);
                            lid.v[1] = @floatFromInt(ly);
                            lid.v[2] = @floatFromInt(lz);
                            var wid = Value{ .n = 3 };
                            wid.v[0] = @floatFromInt(wx);
                            wid.v[1] = @floatFromInt(wy);
                            wid.v[2] = @floatFromInt(wz);
                            var num_wg = Value{ .n = 3 };
                            num_wg.v[0] = @floatFromInt(x);
                            num_wg.v[1] = @floatFromInt(y);
                            num_wg.v[2] = @floatFromInt(z);
                            const loc_values: [8]Value = @splat(.{});
                            const has_loc: [8]bool = @splat(false);
                            var builtins: [12]Value = @splat(.{});
                            builtins[7] = gid;
                            builtins[8] = lid;
                            builtins[9] = wid;
                            builtins[10] = scalar(@floatFromInt(idx));
                            builtins[11] = num_wg;
                            wgslDeclareStageParams(ex, &st, &loc_values, &has_loc, &builtins);
                            wgslDeclare(ex, "global_invocation_id", gid);
                            wgslDeclare(ex, "local_invocation_id", lid);
                            wgslDeclare(ex, "workgroup_id", wid);
                            wgslDeclare(ex, "local_invocation_index", scalar(@floatFromInt(idx)));
                            wgslDeclare(ex, "num_workgroups", num_wg);
                            ex.pos = st.body_start;
                            ex.len = st.body_end;
                            states[idx] = 0;
                            idx += 1;
                        }
                    }
                }
                var phase: usize = 0;
                while (phase < 10000) : (phase += 1) {
                    var all_done = true;
                    for (0..wg_count) |i| {
                        if (states[i] == 2) continue;
                        all_done = false;
                        const ex = &execs[i];
                        if (states[i] == 0) {
                            wgslExecBlock(ex);
                        } else {
                            wgslResumeBlock(ex);
                        }
                        states[i] = if (ex.flow == 5) 1 else 2;
                    }
                    if (all_done) break;
                    var any_suspended = false;
                    for (0..wg_count) |i| {
                        if (states[i] == 1) any_suspended = true;
                    }
                    if (!any_suspended) break;
                }
            }
        }
    }
    return abi.OK;
}
export fn if_gpu_copy_buffer_to_buffer(dev: ?*GpuDevice, src_id: c_uint, src_off: usize, dst_id: c_uint, dst_off: usize, size: usize) callconv(.c) c_int {
    const d = dev orelse return abi.ERR_INVALID;
    if (!d.alive) return abi.ERR_INVALID;
    const src = gpuBuffer(d, src_id) orelse return abi.ERR_INVALID;
    const dst = gpuBuffer(d, dst_id) orelse return abi.ERR_INVALID;
    if (src_off > src.len or size > src.len - src_off or dst_off > dst.len or size > dst.len - dst_off) return abi.ERR_INVALID;
    _ = c.memmove((dst.data orelse return abi.ERR_INVALID) + dst_off, (src.data orelse return abi.ERR_INVALID) + src_off, size);
    return abi.OK;
}
export fn if_gpu_copy_texture_to_texture(dev: ?*GpuDevice, src_id: c_uint, dst_id: c_uint, width: c_int, height: c_int) callconv(.c) c_int {
    const d = dev orelse return abi.ERR_INVALID;
    if (!d.alive) return abi.ERR_INVALID;
    const src = gpuTexture(d, src_id) orelse return abi.ERR_INVALID;
    const dst = gpuTexture(d, dst_id) orelse return abi.ERR_INVALID;
    const sp = src.pixels orelse return abi.ERR_INVALID;
    const dp = dst.pixels orelse return abi.ERR_INVALID;
    if (width <= 0 or height <= 0 or width > 16384 or height > 16384) return abi.ERR_INVALID;
    const copy_wide = gpuHasWide(src) and src.format == dst.format;
    if (copy_wide and !gpuEnsureWide(d, dst)) return abi.ERR_OOM;
    if (!copy_wide and gpuHasWide(dst)) {
        gpuDropWide(dst);
        gpuResInvalidate(d);
    } else if (copy_wide) {
        gpuDropMipWide(dst);
        gpuResInvalidate(d);
    }
    if (dst.mip_levels > 1) dst.mip_dirty = true;
    dst.msaa_ready = false;
    var yy: c_int = 0;
    while (yy < height and yy < src.h and yy < dst.h) : (yy += 1) {
        var xx: c_int = 0;
        while (xx < width and xx < src.w and xx < dst.w) : (xx += 1) {
            const sidx = @as(usize, @intCast(yy)) * @as(usize, @intCast(src.w)) + @as(usize, @intCast(xx));
            const didx = @as(usize, @intCast(yy)) * @as(usize, @intCast(dst.w)) + @as(usize, @intCast(xx));
            dp[didx] = sp[sidx];
            if (src.depth != null and dst.depth != null) dst.depth.?[didx] = src.depth.?[sidx];
            if (src.stencil != null and dst.stencil != null) dst.stencil.?[didx] = src.stencil.?[sidx];
            if (copy_wide) {
                if (src.fpixels != null and dst.fpixels != null) {
                    for (0..4) |ci| dst.fpixels.?[didx * 4 + ci] = src.fpixels.?[sidx * 4 + ci];
                }
                if (src.ipixels != null and dst.ipixels != null) {
                    for (0..4) |ci| dst.ipixels.?[didx * 4 + ci] = src.ipixels.?[sidx * 4 + ci];
                }
            }
        }
    }
    return abi.OK;
}
export fn if_gpu_copy_buffer_to_texture(dev: ?*GpuDevice, buffer: c_uint, offset: usize, bytes_per_row: usize, texture: c_uint, width: c_int, height: c_int) callconv(.c) c_int {
    return if_gpu_copy_buffer_to_texture_ex(dev, buffer, offset, bytes_per_row, texture, 0, 0, width, height);
}
export fn if_gpu_copy_texture_to_buffer(dev: ?*GpuDevice, texture: c_uint, buffer: c_uint, offset: usize, bytes_per_row: usize) callconv(.c) c_int {
    const d = dev orelse return abi.ERR_INVALID;
    if (!d.alive) return abi.ERR_INVALID;
    const buf = gpuBuffer(d, buffer) orelse return abi.ERR_INVALID;
    const data = buf.data orelse return abi.ERR_INVALID;
    const tex = gpuTexture(d, texture) orelse return abi.ERR_INVALID;
    if (offset > buf.len or bytes_per_row > 268435456) return abi.ERR_INVALID;
    if (tex.h > 0 and bytes_per_row > (buf.len - offset) / @as(usize, @intCast(tex.h))) return abi.ERR_INVALID;
    return if_gpu_read_texture(dev, texture, data + offset, bytes_per_row);
}
export fn if_gpu_submit(dev: ?*GpuDevice) callconv(.c) c_int {
    const d = dev orelse return abi.ERR_INVALID;
    if (!d.alive) return abi.ERR_INVALID;
    return abi.OK;
}
export fn if_gpu_get_limits(dev: ?*const GpuDevice, out: ?[*]c_int, cap: usize) callconv(.c) c_int {
    const d = dev orelse return abi.ERR_INVALID;
    if (!d.alive) return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const vals = [_]c_int{ 8192, 8192, 256, 8, 16, 4194304, 65535, 65535 };
    const n = if (cap < vals.len) cap else vals.len;
    for (0..n) |i| o[i] = vals[i];
    return abi.OK;
}
export fn if_gl_blend_color(gl: ?*Gl, r: f32, gg: f32, b: f32, a: f32) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    g.blend_color = .{ clampf(r, 0, 1), clampf(gg, 0, 1), clampf(b, 0, 1), clampf(a, 0, 1) };
}
export fn if_gl_vertex_attrib_divisor(gl: ?*Gl, index: c_uint, divisor: c_uint) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    if (index < 16) g.attribs[index].divisor = divisor;
}
export fn if_gl_vertex_attrib_i_pointer(gl: ?*Gl, index: c_uint, size: c_int, atype: c_int, stride: c_int, offset: usize) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    if (index >= 16) return;
    g.attribs[index].size = size;
    g.attribs[index].type = atype;
    g.attribs[index].normalized = false;
    g.attribs[index].stride = stride;
    g.attribs[index].offset = offset;
    g.attribs[index].buffer = g.bound_array;
    g.attribs[index].is_integer = true;
}
export fn if_gl_gen_vertex_array(gl: ?*Gl) callconv(.c) c_uint {
    const g = gl orelse return 0;
    if (!g.alive) return 0;
    glResInvalidate(g);
    if (idFreePop(&g.vao_free)) |reuse_id| {
        const vs = g.vaos orelse return 0;
        vs[reuse_id - 1] = .{ .alive = true };
        return reuse_id;
    }
    if (!ensureCap(Vao, &g.vaos, g.vao_len, &g.vao_cap, 16384)) return 0;
    const vs = g.vaos orelse return 0;
    vs[g.vao_len] = .{ .alive = true };
    g.vao_len += 1;
    return @intCast(g.vao_len);
}
export fn if_gl_bind_vertex_array(gl: ?*Gl, vao: c_uint) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    if (vao != 0 and getVao(g, vao) == null) {
        setError(g, 0x0501);
        return;
    }
    if (g.bound_vao == vao) return;
    if (g.bound_vao == 0) {
        g.def_attribs = g.attribs;
        g.def_element = g.bound_element;
    } else if (getVao(g, g.bound_vao)) |old| {
        old.attribs = g.attribs;
        old.bound_element = g.bound_element;
    }
    g.bound_vao = vao;
    if (vao == 0) {
        g.attribs = g.def_attribs;
        g.bound_element = g.def_element;
    } else if (getVao(g, vao)) |v| {
        g.attribs = v.attribs;
        g.bound_element = v.bound_element;
    }
}
export fn if_gl_delete_vertex_array(gl: ?*Gl, vao: c_uint) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    glResInvalidate(g);
    if (g.bound_vao == vao) if_gl_bind_vertex_array(gl, 0);
    if (getVao(g, vao)) |v| {
        v.alive = false;
        idFreePush(&g.vao_free, vao);
    }
}
export fn if_gl_is_vertex_array(gl: ?*const Gl, vao: c_uint) callconv(.c) bool {
    const g = @constCast(gl orelse return false);
    return getVao(g, vao) != null;
}
export fn if_gl_draw_arrays_instanced(gl: ?*Gl, mode: c_int, first: c_int, count: c_int, instance_count: c_int) callconv(.c) c_int {
    const g = gl orelse return abi.ERR_INVALID;
    if (!g.alive) return abi.ERR_INVALID;
    if (first < 0 or count < 0 or instance_count < 0 or count > 4194304 or instance_count > 1048576) return abi.ERR_INVALID;
    if (@as(i64, count) * @as(i64, instance_count) > 16777216) return abi.ERR_INVALID;
    const n: usize = @intCast(count);
    const raw = c.malloc(if (n == 0) 1 else n * @sizeOf(usize)) orelse return abi.ERR_OOM;
    const indices: [*]usize = @ptrCast(@alignCast(raw));
    defer c.free(raw);
    for (0..n) |i| indices[i] = @as(usize, @intCast(first)) + i;
    return drawCommon(g, mode, indices, n, @intCast(instance_count));
}
export fn if_gl_draw_elements_instanced(gl: ?*Gl, mode: c_int, count: c_int, itype: c_int, offset: usize, instance_count: c_int) callconv(.c) c_int {
    const g = gl orelse return abi.ERR_INVALID;
    if (!g.alive) return abi.ERR_INVALID;
    if (count < 0 or instance_count < 0 or count > 4194304 or instance_count > 1048576) return abi.ERR_INVALID;
    if (@as(i64, count) * @as(i64, instance_count) > 16777216) return abi.ERR_INVALID;
    const buf = getBuffer(g, g.bound_element) orelse return abi.ERR_INVALID;
    const data = buf.data orelse return abi.ERR_INVALID;
    if (offset > buf.len) return abi.ERR_INVALID;
    const n: usize = @intCast(count);
    const raw = c.malloc(if (n == 0) 1 else n * @sizeOf(usize)) orelse return abi.ERR_OOM;
    const indices: [*]usize = @ptrCast(@alignCast(raw));
    defer c.free(raw);
    const comp_size: usize = switch (itype) {
        0x1401 => 1,
        0x1403 => 2,
        0x1405 => 4,
        else => return abi.ERR_INVALID,
    };
    for (0..n) |i| {
        const off = offset + i * comp_size;
        if (off + comp_size > buf.len) return abi.ERR_INVALID;
        indices[i] = switch (itype) {
            0x1401 => data[off],
            0x1403 => @as(*align(1) const u16, @ptrCast(data + off)).*,
            else => @as(*align(1) const u32, @ptrCast(data + off)).*,
        };
    }
    return drawCommon(g, mode, indices, n, @intCast(instance_count));
}
export fn if_gl_draw_range_elements(gl: ?*Gl, mode: c_int, start: c_uint, end: c_uint, count: c_int, itype: c_int, offset: usize) callconv(.c) c_int {
    _ = start;
    _ = end;
    return if_gl_draw_elements(gl, mode, count, itype, offset);
}
export fn if_gpu_pipeline_add_attribute_slot(dev: ?*GpuDevice, pipeline: c_uint, location: c_int, offset: usize, format: c_int, slot: c_int) callconv(.c) c_int {
    const d = dev orelse return abi.ERR_INVALID;
    if (!d.alive) return abi.ERR_INVALID;
    const p = gpuPipeline(d, pipeline) orelse return abi.ERR_INVALID;
    if (p.attr_len >= 8 or slot < 0 or slot >= 8) return abi.ERR_INVALID;
    p.attrs[p.attr_len] = .{ .location = location, .offset = offset, .format = format, .slot = slot };
    p.attr_len += 1;
    return abi.OK;
}
export fn if_gpu_pipeline_set_buffer_layout(dev: ?*GpuDevice, pipeline: c_uint, slot: c_int, stride: usize, instance_step: bool) callconv(.c) c_int {
    const d = dev orelse return abi.ERR_INVALID;
    if (!d.alive) return abi.ERR_INVALID;
    const p = gpuPipeline(d, pipeline) orelse return abi.ERR_INVALID;
    if (slot < 0 or slot >= 8) return abi.ERR_INVALID;
    p.slot_strides[@intCast(slot)] = stride;
    p.slot_instance[@intCast(slot)] = instance_step;
    return abi.OK;
}
export fn if_gpu_pipeline_set_blend_state(dev: ?*GpuDevice, pipeline: c_uint, enabled: bool, src: c_int, dst: c_int, op: c_int, src_a: c_int, dst_a: c_int, op_a: c_int) callconv(.c) void {
    const d = dev orelse return;
    if (!d.alive) return;
    const p = gpuPipeline(d, pipeline) orelse return;
    p.blend = enabled;
    p.blend_src = src;
    p.blend_dst = dst;
    p.blend_op = op;
    p.blend_src_a = src_a;
    p.blend_dst_a = dst_a;
    p.blend_op_a = op_a;
}
export fn if_gpu_pipeline_set_depth_bias(dev: ?*GpuDevice, pipeline: c_uint, bias: f32) callconv(.c) void {
    const d = dev orelse return;
    if (!d.alive) return;
    const p = gpuPipeline(d, pipeline) orelse return;
    p.depth_bias = bias;
}
export fn if_gpu_pipeline_set_alpha_to_coverage(dev: ?*GpuDevice, pipeline: c_uint, enabled: bool) callconv(.c) void {
    const d = dev orelse return;
    if (!d.alive) return;
    const p = gpuPipeline(d, pipeline) orelse return;
    p.alpha_to_coverage = enabled;
}
export fn if_gpu_pipeline_set_color_mask(dev: ?*GpuDevice, pipeline: c_uint, mask: c_int) callconv(.c) void {
    const d = dev orelse return;
    if (!d.alive) return;
    const p = gpuPipeline(d, pipeline) orelse return;
    p.color_mask = mask & 15;
}
export fn if_gpu_draw_instanced(dev: ?*GpuDevice, vertex_count: c_int, instance_count: c_int, first_vertex: c_int, first_instance: c_int) callconv(.c) c_int {
    const d = dev orelse return abi.ERR_INVALID;
    if (!d.alive) return abi.ERR_INVALID;
    if (vertex_count <= 0 or vertex_count > 4194304 or instance_count <= 0 or instance_count > 1048576 or @as(i64, vertex_count) * @as(i64, instance_count) > 16777216 or first_vertex < 0 or first_vertex > 16777216 or first_instance < 0 or first_instance > 1048576) return abi.ERR_INVALID;
    const n: usize = @intCast(vertex_count);
    const raw = c.malloc(n * @sizeOf(usize)) orelse return abi.ERR_OOM;
    defer c.free(raw);
    const indices: [*]usize = @ptrCast(@alignCast(raw));
    for (0..n) |i| indices[i] = @as(usize, @intCast(first_vertex)) + i;
    return gpuDrawIndices(d, indices, n, @intCast(instance_count), @intCast(first_instance));
}
export fn if_gpu_draw_indexed_instanced(dev: ?*GpuDevice, index_count: c_int, instance_count: c_int, first_index: c_int, base_vertex: c_int, first_instance: c_int) callconv(.c) c_int {
    const d = dev orelse return abi.ERR_INVALID;
    if (!d.alive) return abi.ERR_INVALID;
    if (index_count <= 0 or index_count > 4194304 or instance_count <= 0 or instance_count > 1048576 or @as(i64, index_count) * @as(i64, instance_count) > 16777216 or first_index < 0 or first_index > 16777216 or first_instance < 0 or first_instance > 1048576) return abi.ERR_INVALID;
    const buf = gpuBuffer(d, d.index_buffer) orelse return abi.ERR_INVALID;
    const data = buf.data orelse return abi.ERR_INVALID;
    const n: usize = @intCast(index_count);
    const raw = c.malloc(n * @sizeOf(usize)) orelse return abi.ERR_OOM;
    defer c.free(raw);
    const indices: [*]usize = @ptrCast(@alignCast(raw));
    for (0..n) |i| {
        const elem: usize = @as(usize, @intCast(first_index)) + i;
        var idx: usize = 0;
        if (d.index_offset > buf.len) return abi.ERR_INVALID;
        if (d.index_format == 1) {
            const off = d.index_offset + elem * 4;
            if (off > buf.len or buf.len - off < 4) return abi.ERR_INVALID;
            idx = @as(*align(1) const u32, @ptrCast(data + off)).*;
        } else {
            const off = d.index_offset + elem * 2;
            if (off > buf.len or buf.len - off < 2) return abi.ERR_INVALID;
            idx = @as(*align(1) const u16, @ptrCast(data + off)).*;
        }
        const final_idx = @as(i64, @intCast(idx)) + @as(i64, base_vertex);
        if (final_idx < 0 or final_idx > 16777216) return abi.ERR_INVALID;
        indices[i] = @intCast(final_idx);
    }
    return gpuDrawIndices(d, indices, n, @intCast(instance_count), @intCast(first_instance));
}
export fn if_gpu_copy_texture_to_texture_ex(dev: ?*GpuDevice, src_id: c_uint, src_x: c_int, src_y: c_int, dst_id: c_uint, dst_x: c_int, dst_y: c_int, width: c_int, height: c_int) callconv(.c) c_int {
    const d = dev orelse return abi.ERR_INVALID;
    if (!d.alive) return abi.ERR_INVALID;
    const src = gpuTexture(d, src_id) orelse return abi.ERR_INVALID;
    const dst = gpuTexture(d, dst_id) orelse return abi.ERR_INVALID;
    const sp = src.pixels orelse return abi.ERR_INVALID;
    const dp = dst.pixels orelse return abi.ERR_INVALID;
    if (width <= 0 or height <= 0 or width > 16384 or height > 16384) return abi.ERR_INVALID;
    if (src_id == dst_id and src_x < dst_x + width and dst_x < src_x + width and src_y < dst_y + height and dst_y < src_y + height and (src_x != dst_x or src_y != dst_y)) return abi.ERR_INVALID;
    const copy_wide = gpuHasWide(src) and src.format == dst.format;
    if (copy_wide and !gpuEnsureWide(d, dst)) return abi.ERR_OOM;
    if (!copy_wide and gpuHasWide(dst)) {
        gpuDropWide(dst);
        gpuResInvalidate(d);
    } else if (copy_wide) {
        gpuDropMipWide(dst);
        gpuResInvalidate(d);
    }
    if (dst.mip_levels > 1) dst.mip_dirty = true;
    dst.msaa_ready = false;
    var yy: c_int = 0;
    while (yy < height) : (yy += 1) {
        const sy64 = @as(i64, src_y) + yy;
        const dy64 = @as(i64, dst_y) + yy;
        if (sy64 < 0 or sy64 >= src.h or dy64 < 0 or dy64 >= dst.h) continue;
        const sy: c_int = @intCast(sy64);
        const dy: c_int = @intCast(dy64);
        var xx: c_int = 0;
        while (xx < width) : (xx += 1) {
            const sx64 = @as(i64, src_x) + xx;
            const dx64 = @as(i64, dst_x) + xx;
            if (sx64 < 0 or sx64 >= src.w or dx64 < 0 or dx64 >= dst.w) continue;
            const sx: c_int = @intCast(sx64);
            const dx: c_int = @intCast(dx64);
            const sidx = @as(usize, @intCast(sy)) * @as(usize, @intCast(src.w)) + @as(usize, @intCast(sx));
            const didx = @as(usize, @intCast(dy)) * @as(usize, @intCast(dst.w)) + @as(usize, @intCast(dx));
            dp[didx] = sp[sidx];
            if (src.depth != null and dst.depth != null) dst.depth.?[didx] = src.depth.?[sidx];
            if (src.stencil != null and dst.stencil != null) dst.stencil.?[didx] = src.stencil.?[sidx];
            if (copy_wide) {
                if (src.fpixels != null and dst.fpixels != null) {
                    for (0..4) |ci| dst.fpixels.?[didx * 4 + ci] = src.fpixels.?[sidx * 4 + ci];
                }
                if (src.ipixels != null and dst.ipixels != null) {
                    for (0..4) |ci| dst.ipixels.?[didx * 4 + ci] = src.ipixels.?[sidx * 4 + ci];
                }
            }
        }
    }
    return abi.OK;
}

export fn if_gpu_copy_buffer_to_texture_ex(dev: ?*GpuDevice, buffer: c_uint, offset: usize, bytes_per_row: usize, texture: c_uint, dst_x: c_int, dst_y: c_int, width: c_int, height: c_int) callconv(.c) c_int {
    const d = dev orelse return abi.ERR_INVALID;
    if (!d.alive) return abi.ERR_INVALID;
    const buf = gpuBuffer(d, buffer) orelse return abi.ERR_INVALID;
    const data = buf.data orelse return abi.ERR_INVALID;
    const tex = gpuTexture(d, texture) orelse return abi.ERR_INVALID;
    if (offset > buf.len or width <= 0 or width > 16384 or height <= 0 or height > 16384 or bytes_per_row > 268435456) return abi.ERR_INVALID;
    const tb = gpuTexelBytes(tex.format);
    if (bytes_per_row < @as(usize, @intCast(width)) * tb) return abi.ERR_INVALID;
    const need = @as(usize, @intCast(height - 1)) * bytes_per_row + @as(usize, @intCast(width)) * tb;
    if (need > buf.len - offset) return abi.ERR_INVALID;
    return if_gpu_write_texture(dev, texture, dst_x, dst_y, width, height, data + offset, bytes_per_row);
}
export fn if_gpu_copy_texture_to_buffer_ex(dev: ?*GpuDevice, texture: c_uint, src_x: c_int, src_y: c_int, width: c_int, height: c_int, buffer: c_uint, offset: usize, bytes_per_row: usize) callconv(.c) c_int {
    const d = dev orelse return abi.ERR_INVALID;
    if (!d.alive) return abi.ERR_INVALID;
    const tex = gpuTexture(d, texture) orelse return abi.ERR_INVALID;
    const buf = gpuBuffer(d, buffer) orelse return abi.ERR_INVALID;
    const sp = tex.pixels orelse return abi.ERR_INVALID;
    const data = buf.data orelse return abi.ERR_INVALID;
    if (width <= 0 or height <= 0 or width > 16384 or height > 16384 or bytes_per_row > 268435456 or offset > buf.len) return abi.ERR_INVALID;
    const tb0 = gpuTexelBytes(tex.format);
    if (bytes_per_row < @as(usize, @intCast(width)) * tb0) return abi.ERR_INVALID;
    const need = @as(usize, @intCast(height - 1)) * bytes_per_row + @as(usize, @intCast(width)) * tb0;
    if (need > buf.len - offset) return abi.ERR_INVALID;
    var yy: c_int = 0;
    while (yy < height) : (yy += 1) {
        const sy64 = @as(i64, src_y) + yy;
        var xx: c_int = 0;
        while (xx < width) : (xx += 1) {
            const sx64 = @as(i64, src_x) + xx;
            const tb = gpuTexelBytes(tex.format);
            const base = offset + @as(usize, @intCast(yy)) * bytes_per_row + @as(usize, @intCast(xx)) * tb;
            if (sy64 < 0 or sy64 >= tex.h or sx64 < 0 or sx64 >= tex.w) {
                for (0..tb) |bi| data[base + bi] = 0;
                continue;
            }
            const sy: c_int = @intCast(sy64);
            const sx: c_int = @intCast(sx64);
            const sidx = @as(usize, @intCast(sy)) * @as(usize, @intCast(tex.w)) + @as(usize, @intCast(sx));
            const px = sp[sidx];
            if (gpuIsDepthFormat(tex.format)) {
                const dv: f32 = if (tex.depth) |dep| dep[sidx] else 1;
                gpuEncodeChan(tex.format, dv, data + base);
                if (tex.format == 0x6F02) data[base] = if (tex.stencil) |st| st[sidx] else 0;
                if (tex.format == 0x8CAD) {
                    data[base + 4] = if (tex.stencil) |st| st[sidx] else 0;
                    data[base + 5] = 0;
                    data[base + 6] = 0;
                    data[base + 7] = 0;
                }
            } else if (tex.format == 0x8D48) {
                data[base] = if (tex.stencil) |st| st[sidx] else 0;
            } else if (gpuHasWide(tex)) {
                gpuEncodeWide(tex, sidx, data + base);
            } else {
                gpuEncodeTexel(tex.format, px, data + base);
            }
        }
    }
    return abi.OK;
}
fn gpuMipDim(base: c_int, level: c_int) c_int {
    var d = base;
    var i: c_int = 0;
    while (i < level) : (i += 1) {
        d = @divTrunc(d, 2);
        if (d < 1) d = 1;
    }
    return d;
}
fn gpuMaxMipLevels(w: c_int, h: c_int) c_int {
    var d = if (w > h) w else h;
    var levels: c_int = 1;
    while (d > 1) : (d = @divTrunc(d, 2)) levels += 1;
    return levels;
}
fn gpuMipPixels(tex: *GpuTexture, level: c_int) ?[*]u32 {
    if (level <= 0) return tex.pixels;
    if (level >= 16) return null;
    return tex.mip_pixels[@intCast(level)];
}
fn gpuEnsureMips(dev: ?*GpuDevice, tex: *GpuTexture) bool {
    if (tex.w <= 0 or tex.h <= 0) return false;
    const want_wide = gpuNeedsWide(tex.format);
    var need: u64 = 0;
    {
        var lvl0: c_int = 1;
        while (lvl0 < tex.mip_levels and lvl0 < 16) : (lvl0 += 1) {
            const mn = @as(u64, @intCast(gpuMipDim(tex.w, lvl0))) * @as(u64, @intCast(gpuMipDim(tex.h, lvl0)));
            if (tex.mip_pixels[@intCast(lvl0)] == null) need += mn * 4;
            if (want_wide and tex.mip_fpixels[@intCast(lvl0)] == null and tex.mip_ipixels[@intCast(lvl0)] == null) need += mn * 16;
        }
    }
    if (need > 0 and dev == null) return false;
    if (need > 536870912 or (dev != null and !gpuBudgetAllows(dev.?, @intCast(need)))) return false;
    var lvl: c_int = 1;
    while (lvl < tex.mip_levels and lvl < 16) : (lvl += 1) {
        const mw = gpuMipDim(tex.w, lvl);
        const mh = gpuMipDim(tex.h, lvl);
        const n = @as(usize, @intCast(mw)) * @as(usize, @intCast(mh));
        if (tex.mip_pixels[@intCast(lvl)] == null) {
            const raw = c.calloc(n, @sizeOf(u32)) orelse {
                if (dev) |dv| gpuResInvalidate(dv);
                return false;
            };
            tex.mip_pixels[@intCast(lvl)] = @ptrCast(@alignCast(raw));
        }
        if (want_wide and tex.mip_fpixels[@intCast(lvl)] == null and tex.mip_ipixels[@intCast(lvl)] == null) {
            if (gpuIsIntegerFormat(tex.format)) {
                const raw = c.calloc(n * 4, @sizeOf(u32)) orelse {
                    if (dev) |dv| gpuResInvalidate(dv);
                    return false;
                };
                tex.mip_ipixels[@intCast(lvl)] = @ptrCast(@alignCast(raw));
                gpuSeedWide(tex.format, null, tex.mip_ipixels[@intCast(lvl)], tex.mip_pixels[@intCast(lvl)], n);
            } else {
                const raw = c.calloc(n * 4, @sizeOf(f32)) orelse {
                    if (dev) |dv| gpuResInvalidate(dv);
                    return false;
                };
                tex.mip_fpixels[@intCast(lvl)] = @ptrCast(@alignCast(raw));
                gpuSeedWide(tex.format, tex.mip_fpixels[@intCast(lvl)], null, tex.mip_pixels[@intCast(lvl)], n);
            }
        }
    }
    if (dev) |dv| gpuResInvalidate(dv);
    return true;
}
fn gpuGenerateMips(dev: ?*GpuDevice, tex: *GpuTexture) bool {
    if (tex.mip_levels <= 1) return true;
    if (gpuIsDepthFormat(tex.format) or tex.format == 0x8D48) return false;
    if (!gpuEnsureMips(dev, tex)) return false;
    var lvl: c_int = 1;
    while (lvl < tex.mip_levels and lvl < 16) : (lvl += 1) {
        const sw = gpuMipDim(tex.w, lvl - 1);
        const sh = gpuMipDim(tex.h, lvl - 1);
        const dw = gpuMipDim(tex.w, lvl);
        const dh = gpuMipDim(tex.h, lvl);
        const src = gpuMipPixels(tex, lvl - 1) orelse return false;
        const dst = gpuMipPixels(tex, lvl) orelse return false;
        var y: c_int = 0;
        while (y < dh) : (y += 1) {
            var x: c_int = 0;
            while (x < dw) : (x += 1) {
                var sum = [4]f32{ 0, 0, 0, 0 };
                var cnt: f32 = 0;
                for (0..2) |dy| {
                    for (0..2) |dx| {
                        var sx = x * 2 + @as(c_int, @intCast(dx));
                        var sy = y * 2 + @as(c_int, @intCast(dy));
                        if (sx >= sw) sx = sw - 1;
                        if (sy >= sh) sy = sh - 1;
                        const sidx = @as(usize, @intCast(sy)) * @as(usize, @intCast(sw)) + @as(usize, @intCast(sx));
                        var col = gpuLevelWideValue(tex, lvl - 1, sidx) orelse unpack32(src[sidx]);
                        if (gpuIsSrgbFormat(tex.format)) col = glSrgbDecodeValue(col);
                        if (gpuNeedsWide(tex.format)) {
                            for (0..4) |k| sum[k] += col.v[k];
                        } else {
                            for (0..3) |k| sum[k] += col.v[k] * col.v[3];
                            sum[3] += col.v[3];
                        }
                        cnt += 1;
                    }
                }
                var out = Value{ .n = 4 };
                if (gpuNeedsWide(tex.format)) {
                    for (0..4) |k| out.v[k] = sum[k] / cnt;
                } else {
                    out.v[3] = sum[3] / cnt;
                    if (out.v[3] > 0) {
                        for (0..3) |k| out.v[k] = (sum[k] / cnt) / out.v[3];
                    }
                }
                const didx = @as(usize, @intCast(y)) * @as(usize, @intCast(dw)) + @as(usize, @intCast(x));
                dst[didx] = glPackTargetPixel(out, 0, .{ true, true, true, true }, gpuIsSrgbFormat(tex.format));
                if (tex.mip_fpixels[@intCast(lvl)]) |fp| {
                    for (0..4) |k| fp[didx * 4 + k] = out.v[k];
                }
                if (tex.mip_ipixels[@intCast(lvl)]) |ip| {
                    const signed = gpuIsSignedFormat(tex.format);
                    for (0..4) |k| {
                        ip[didx * 4 + k] = if (signed) @bitCast(@as(i32, @intFromFloat(@round(clampf(out.v[k], -2147483648.0, 2147483647.0))))) else @intFromFloat(@round(clampf(out.v[k], 0, 4294967295.0)));
                    }
                }
            }
        }
    }
    tex.mip_dirty = false;
    return true;
}
fn gpuEnsureMsaaTexture(dev: ?*GpuDevice, tex: *GpuTexture) bool {
    if (tex.sample_count <= 1) return true;
    const want_wide = gpuNeedsWide(tex.format);
    if (tex.msaa_pixels != null and tex.msaa_depth != null and tex.msaa_stencil != null and (!want_wide or tex.msaa_fpixels != null or tex.msaa_ipixels != null)) return true;
    const n = @as(usize, @intCast(tex.w)) * @as(usize, @intCast(tex.h)) * @as(usize, @intCast(tex.sample_count));
    var need: usize = 0;
    if (tex.msaa_pixels == null) need += n * 4;
    if (want_wide and tex.msaa_fpixels == null and tex.msaa_ipixels == null) need += n * 16;
    if (tex.msaa_depth == null) need += n * 4;
    if (tex.msaa_stencil == null) need += n;
    if (need > 0 and dev == null) return false;
    if (dev != null and !gpuBudgetAllows(dev.?, need)) return false;
    if (tex.msaa_pixels == null) {
        const raw = c.calloc(n, @sizeOf(u32)) orelse return false;
        tex.msaa_pixels = @ptrCast(@alignCast(raw));
    }
    if (tex.msaa_depth == null) {
        const raw = c.malloc(n * @sizeOf(f32)) orelse return false;
        tex.msaa_depth = @ptrCast(@alignCast(raw));
        for (0..n) |i| (tex.msaa_depth orelse unreachable)[i] = 1;
    }
    if (tex.msaa_stencil == null) {
        const raw = c.calloc(n, 1) orelse {
            if (dev) |dv| gpuResInvalidate(dv);
            return false;
        };
        tex.msaa_stencil = @ptrCast(raw);
    }
    if (want_wide and tex.msaa_fpixels == null and tex.msaa_ipixels == null) {
        if (gpuIsIntegerFormat(tex.format)) {
            const raw = c.calloc(n * 4, @sizeOf(u32)) orelse return false;
            tex.msaa_ipixels = @ptrCast(@alignCast(raw));
        } else {
            const raw = c.calloc(n * 4, @sizeOf(f32)) orelse return false;
            tex.msaa_fpixels = @ptrCast(@alignCast(raw));
        }
        if (dev) |dv| gpuResInvalidate(dv);
        tex.msaa_ready = false;
    }
    return true;
}
fn gpuEnsureMsaaDevice(dev: *GpuDevice, w: c_int, h: c_int, count: c_int) bool {
    if (w <= 0 or h <= 0 or count <= 1 or count > 4) return false;
    if (dev.msaa_pixels != null and dev.msaa_w == w and dev.msaa_h == h and dev.msaa_count == count) return true;
    const n = @as(usize, @intCast(w)) * @as(usize, @intCast(h)) * @as(usize, @intCast(count));
    var old_bytes: usize = 0;
    if (dev.msaa_w > 0 and dev.msaa_h > 0 and dev.msaa_count > 0) {
        const on = @as(usize, @intCast(dev.msaa_w)) * @as(usize, @intCast(dev.msaa_h)) * @as(usize, @intCast(dev.msaa_count));
        if (dev.msaa_pixels != null) old_bytes += on * 4;
        if (dev.msaa_depth != null) old_bytes += on * 4;
        if (dev.msaa_stencil != null) old_bytes += on;
    }
    const cur = gpuResourceBytes(dev);
    const base = if (cur > old_bytes) cur - old_bytes else 0;
    if (n * 9 > 536870912 or base > 536870912 - n * 9) return false;
    dev.res_valid = false;
    dev.res_calls = 0;
    const raw = c.calloc(n, @sizeOf(u32)) orelse return false;
    const draw = c.malloc(n * @sizeOf(f32)) orelse {
        c.free(raw);
        return false;
    };
    const sraw = c.calloc(n, 1) orelse {
        c.free(raw);
        c.free(draw);
        return false;
    };
    c.free(@ptrCast(dev.msaa_pixels));
    c.free(@ptrCast(dev.msaa_depth));
    c.free(@ptrCast(dev.msaa_stencil));
    dev.msaa_pixels = @ptrCast(@alignCast(raw));
    dev.msaa_depth = @ptrCast(@alignCast(draw));
    for (0..n) |i| (dev.msaa_depth orelse unreachable)[i] = 1;
    dev.msaa_stencil = @ptrCast(sraw);
    dev.msaa_w = w;
    dev.msaa_h = h;
    dev.msaa_count = count;
    dev.msaa_ready = false;
    return true;
}
fn gpuEffectiveSampleCount(dev: *GpuDevice, pipe: *GpuPipeline) c_int {
    if (dev.pass_texture != 0) {
        if (gpuTexture(dev, dev.pass_texture)) |t| {
            if (t.sample_count > 1) return t.sample_count;
        }
    }
    return pipe.sample_count;
}
fn gpuSamplePos(count: c_int, s: usize) [2]f32 {
    if (count == 2) {
        return if (s == 0) .{ 0.75, 0.25 } else .{ 0.25, 0.75 };
    }
    const pos = [4][2]f32{ .{ 0.375, 0.125 }, .{ 0.875, 0.375 }, .{ 0.125, 0.625 }, .{ 0.625, 0.875 } };
    return pos[s & 3];
}
fn gpuResolveMsaa(dev: *GpuDevice, src: *GpuTexture, dst: *GpuTexture) c_int {
    const sp = src.pixels orelse return abi.ERR_INVALID;
    const dp = dst.pixels orelse return abi.ERR_INVALID;
    gpuDropMipWide(dst);
    gpuDropLayerWide(dst);
    if (gpuNeedsWide(dst.format) and src.format == dst.format and !gpuEnsureWide(dev, dst)) return abi.ERR_OOM;
    if (dst.mip_levels > 1) dst.mip_dirty = true;
    dst.msaa_ready = false;
    gpuResInvalidate(dev);
    if (src.sample_count <= 1 or src.msaa_pixels == null) {
        const w = if (src.w < dst.w) src.w else dst.w;
        const h = if (src.h < dst.h) src.h else dst.h;
        var y: c_int = 0;
        while (y < h) : (y += 1) {
            var x: c_int = 0;
            while (x < w) : (x += 1) {
                const sidx = @as(usize, @intCast(y)) * @as(usize, @intCast(src.w)) + @as(usize, @intCast(x));
                const didx = @as(usize, @intCast(y)) * @as(usize, @intCast(dst.w)) + @as(usize, @intCast(x));
                dp[didx] = sp[sidx];
                if (src.format == dst.format) {
                    if (gpuWideValue(src, sidx)) |wv| gpuWideWriteValue(dst.format, dst.fpixels, dst.ipixels, didx, wv, .{ true, true, true, true });
                }
            }
        }
        return abi.OK;
    }
    const samples = src.msaa_pixels orelse return abi.ERR_INVALID;
    const count: usize = @intCast(src.sample_count);
    const w = if (src.w < dst.w) src.w else dst.w;
    const h = if (src.h < dst.h) src.h else dst.h;
    var y: c_int = 0;
    while (y < h) : (y += 1) {
        var x: c_int = 0;
        while (x < w) : (x += 1) {
            const idx = @as(usize, @intCast(y)) * @as(usize, @intCast(src.w)) + @as(usize, @intCast(x));
            var sum = [4]f32{ 0, 0, 0, 0 };
            for (0..count) |s| {
                var col = unpack32(samples[idx * count + s]);
                if (gpuIsSrgbFormat(src.format)) col = glSrgbDecodeValue(col);
                for (0..3) |k| sum[k] += col.v[k] * col.v[3];
                sum[3] += col.v[3];
            }
            var out = Value{ .n = 4 };
            out.v[3] = sum[3] / @as(f32, @floatFromInt(count));
            if (out.v[3] > 0) {
                for (0..3) |k| out.v[k] = (sum[k] / @as(f32, @floatFromInt(count))) / out.v[3];
            }
            const didx = @as(usize, @intCast(y)) * @as(usize, @intCast(dst.w)) + @as(usize, @intCast(x));
            dp[didx] = glPackTargetPixel(out, 0, .{ true, true, true, true }, gpuIsSrgbFormat(dst.format));
            if (src.format == dst.format and (src.msaa_fpixels != null or src.msaa_ipixels != null)) {
                var wsum = [4]f64{ 0, 0, 0, 0 };
                var usum = [4]u64{ 0, 0, 0, 0 };
                var isum = [4]i64{ 0, 0, 0, 0 };
                for (0..count) |sm| {
                    if (gpuWideValueFrom(src.format, src.msaa_fpixels, src.msaa_ipixels, idx * count + sm)) |wv| {
                        for (0..4) |k| {
                            wsum[k] += wv.v[k];
                            usum[k] += wv.u[k];
                            isum[k] += @as(i32, @bitCast(wv.u[k]));
                        }
                    }
                }
                var avg = Value{ .n = 4, .has_u = src.msaa_ipixels != null, .u_signed = gpuIsSignedFormat(src.format) };
                for (0..4) |k| {
                    avg.v[k] = @floatCast(wsum[k] / @as(f64, @floatFromInt(count)));
                    avg.u[k] = if (avg.u_signed) @bitCast(@as(i32, @intCast(@divFloor(isum[k] + @as(i64, @intCast(count / 2)), @as(i64, @intCast(count)))))) else @intCast((usum[k] + count / 2) / count);
                }
                gpuWideWriteValue(dst.format, dst.fpixels, dst.ipixels, didx, avg, .{ true, true, true, true });
            }
        }
    }
    return abi.OK;
}
export fn if_gpu_create_texture_ex(dev: ?*GpuDevice, width: c_int, height: c_int, format: c_int, usage: c_int, mip_levels: c_int, sample_count: c_int) callconv(.c) c_uint {
    const d = dev orelse return 0;
    if (!d.alive) return 0;
    if (sample_count != 1 and sample_count != 2 and sample_count != 4) return 0;
    const id = if_gpu_create_texture(dev, width, height, format, usage);
    if (id == 0) return 0;
    const t = gpuTexture(d, id) orelse return 0;
    const max_levels = gpuMaxMipLevels(width, height);
    var levels = mip_levels;
    if (levels < 1) levels = 1;
    if (levels > max_levels) levels = max_levels;
    if (sample_count > 1) levels = 1;
    t.mip_levels = levels;
    t.sample_count = sample_count;
    {
        var extra: u64 = 0;
        var lvl: c_int = 1;
        while (lvl < levels and lvl < 16) : (lvl += 1) {
            extra += @as(u64, @intCast(gpuMipDim(width, lvl))) * @as(u64, @intCast(gpuMipDim(height, lvl))) * (if (gpuNeedsWide(format)) @as(u64, 20) else 4);
        }
        if (sample_count > 1) {
            extra += @as(u64, @intCast(width)) * @as(u64, @intCast(height)) * @as(u64, @intCast(sample_count)) * (9 + @as(u64, if (gpuNeedsWide(format)) 16 else 0));
        }
        if (extra > 536870912 or !gpuBudgetAllows(d, @intCast(extra))) {
            if_gpu_destroy_texture(dev, id);
            return 0;
        }
    }
    if (levels > 1 and !gpuEnsureMips(d, t)) {
        if_gpu_destroy_texture(dev, id);
        return 0;
    }
    if (sample_count > 1 and !gpuEnsureMsaaTexture(d, t)) {
        if_gpu_destroy_texture(dev, id);
        return 0;
    }
    return id;
}
export fn if_gpu_texture_mip_levels(dev: ?*GpuDevice, texture: c_uint) callconv(.c) c_int {
    const d = dev orelse return 0;
    if (!d.alive) return 0;
    const t = gpuTexture(d, texture) orelse return 0;
    return t.mip_levels;
}
export fn if_gpu_texture_sample_count(dev: ?*GpuDevice, texture: c_uint) callconv(.c) c_int {
    const d = dev orelse return 0;
    if (!d.alive) return 0;
    const t = gpuTexture(d, texture) orelse return 0;
    return t.sample_count;
}
export fn if_gpu_texture_mip_size(dev: ?*GpuDevice, texture: c_uint, level: c_int, out_w: ?*c_int, out_h: ?*c_int) callconv(.c) c_int {
    const d = dev orelse return abi.ERR_INVALID;
    if (!d.alive) return abi.ERR_INVALID;
    const t = gpuTexture(d, texture) orelse return abi.ERR_INVALID;
    if (level < 0 or level >= t.mip_levels) return abi.ERR_INVALID;
    if (out_w) |p| p.* = gpuMipDim(t.w, level);
    if (out_h) |p| p.* = gpuMipDim(t.h, level);
    return abi.OK;
}
export fn if_gpu_generate_mipmaps(dev: ?*GpuDevice, texture: c_uint) callconv(.c) c_int {
    const d = dev orelse return abi.ERR_INVALID;
    if (!d.alive) return abi.ERR_INVALID;
    const t = gpuTexture(d, texture) orelse return abi.ERR_INVALID;
    if (t.sample_count > 1) return abi.ERR_INVALID;
    if (gpuIsDepthFormat(t.format) or t.format == 0x8D48) return abi.ERR_UNSUPPORTED;
    t.mip_manual = false;
    return if (gpuGenerateMips(d, t)) abi.OK else abi.ERR_OOM;
}
export fn if_gpu_write_texture_mip(dev: ?*GpuDevice, texture: c_uint, level: c_int, x: c_int, y: c_int, width: c_int, height: c_int, data: ?[*]const u8, bytes_per_row: usize) callconv(.c) c_int {
    const d = dev orelse return abi.ERR_INVALID;
    if (!d.alive) return abi.ERR_INVALID;
    const src = data orelse return abi.ERR_INVALID;
    const t = gpuTexture(d, texture) orelse return abi.ERR_INVALID;
    if (level < 0 or level >= t.mip_levels) return abi.ERR_INVALID;
    if (level == 0) return if_gpu_write_texture(dev, texture, x, y, width, height, data, bytes_per_row);
    if (gpuIsDepthFormat(t.format) or t.format == 0x8D48) return abi.ERR_UNSUPPORTED;
    const mw = gpuMipDim(t.w, level);
    const mh = gpuMipDim(t.h, level);
    const tb = gpuTexelBytes(t.format);
    if (width <= 0 or height <= 0 or width > 16384 or height > 16384 or bytes_per_row < @as(usize, @intCast(width)) * tb or bytes_per_row > 268435456) return abi.ERR_INVALID;
    if (!gpuEnsureMips(d, t)) return abi.ERR_OOM;
    const px = gpuMipPixels(t, level) orelse return abi.ERR_INVALID;
    var yy: c_int = 0;
    while (yy < height) : (yy += 1) {
        const dy64 = @as(i64, y) + yy;
        if (dy64 < 0 or dy64 >= mh) continue;
        const dy: c_int = @intCast(dy64);
        var xx: c_int = 0;
        while (xx < width) : (xx += 1) {
            const dx64 = @as(i64, x) + xx;
            if (dx64 < 0 or dx64 >= mw) continue;
            const dx: c_int = @intCast(dx64);
            const off = @as(usize, @intCast(yy)) * bytes_per_row + @as(usize, @intCast(xx)) * tb;
            const didx = @as(usize, @intCast(dy)) * @as(usize, @intCast(mw)) + @as(usize, @intCast(dx));
            px[didx] = gpuDecodeTexel(t.format, src + off);
            if (t.mip_fpixels[@intCast(level)] != null or t.mip_ipixels[@intCast(level)] != null) gpuDecodeWideInto(t.format, t.mip_fpixels[@intCast(level)], t.mip_ipixels[@intCast(level)], didx, src + off);
        }
    }
    t.mip_manual = true;
    return abi.OK;
}
export fn if_gpu_read_texture_mip(dev: ?*GpuDevice, texture: c_uint, level: c_int, out: ?[*]u8, bytes_per_row: usize) callconv(.c) c_int {
    const d = dev orelse return abi.ERR_INVALID;
    if (!d.alive) return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const t = gpuTexture(d, texture) orelse return abi.ERR_INVALID;
    if (level < 0 or level >= t.mip_levels) return abi.ERR_INVALID;
    if (level == 0) return if_gpu_read_texture(dev, texture, out, bytes_per_row);
    if (gpuIsDepthFormat(t.format) or t.format == 0x8D48) return abi.ERR_UNSUPPORTED;
    if (t.mip_dirty and !t.mip_manual and !gpuGenerateMips(d, t)) return abi.ERR_OOM;
    const px = gpuMipPixels(t, level) orelse return abi.ERR_INVALID;
    const mw = gpuMipDim(t.w, level);
    const mh = gpuMipDim(t.h, level);
    const tb = gpuTexelBytes(t.format);
    if (bytes_per_row < @as(usize, @intCast(mw)) * tb or bytes_per_row > 268435456) return abi.ERR_INVALID;
    var yy: c_int = 0;
    while (yy < mh) : (yy += 1) {
        var xx: c_int = 0;
        while (xx < mw) : (xx += 1) {
            const sidx = @as(usize, @intCast(yy)) * @as(usize, @intCast(mw)) + @as(usize, @intCast(xx));
            const rgba = px[sidx];
            const off = @as(usize, @intCast(yy)) * bytes_per_row + @as(usize, @intCast(xx)) * tb;
            if (t.mip_fpixels[@intCast(level)] != null or t.mip_ipixels[@intCast(level)] != null) {
                gpuEncodeWideFrom(t.format, t.mip_fpixels[@intCast(level)], t.mip_ipixels[@intCast(level)], sidx, o + off);
            } else {
                gpuEncodeTexel(t.format, rgba, o + off);
            }
        }
    }
    return abi.OK;
}
export fn if_gpu_texture_mip_pixels(dev: ?*GpuDevice, texture: c_uint, level: c_int) callconv(.c) ?[*]u32 {
    const d = dev orelse return null;
    if (!d.alive) return null;
    const t = gpuTexture(d, texture) orelse return null;
    if (level < 0 or level >= t.mip_levels) return null;
    if (level > 0 and t.mip_dirty and !t.mip_manual) _ = gpuGenerateMips(d, t);
    if (level > 0 and level < 16 and (t.mip_fpixels[@intCast(level)] != null or t.mip_ipixels[@intCast(level)] != null)) {
        c.free(@ptrCast(t.mip_fpixels[@intCast(level)]));
        c.free(@ptrCast(t.mip_ipixels[@intCast(level)]));
        t.mip_fpixels[@intCast(level)] = null;
        t.mip_ipixels[@intCast(level)] = null;
        t.mip_manual = true;
        gpuResInvalidate(d);
    }
    return gpuMipPixels(t, level);
}
export fn if_gpu_create_sampler_ex(dev: ?*GpuDevice, mag: c_int, min: c_int, mipmap: c_int, wrap_u: c_int, wrap_v: c_int, lod_min: f32, lod_max: f32, max_anisotropy: c_int) callconv(.c) c_uint {
    const d = dev orelse return 0;
    if (!d.alive) return 0;
    const id = if_gpu_create_sampler(dev, mag, min, wrap_u, wrap_v);
    if (id == 0) return 0;
    const s = gpuSampler(d, id) orelse return 0;
    s.mipmap = mipmap;
    s.lod_min = lod_min;
    s.lod_max = lod_max;
    s.max_anisotropy = if (max_anisotropy > 1) max_anisotropy else 1;
    return id;
}
export fn if_gpu_pipeline_set_multisample(dev: ?*GpuDevice, pipeline: c_uint, sample_count: c_int, alpha_to_coverage: bool) callconv(.c) c_int {
    const d = dev orelse return abi.ERR_INVALID;
    if (!d.alive) return abi.ERR_INVALID;
    const p = gpuPipeline(d, pipeline) orelse return abi.ERR_INVALID;
    if (sample_count != 1 and sample_count != 2 and sample_count != 4) return abi.ERR_INVALID;
    p.sample_count = sample_count;
    p.alpha_to_coverage = alpha_to_coverage;
    return abi.OK;
}
export fn if_gpu_set_resolve_target(dev: ?*GpuDevice, texture: c_uint) callconv(.c) void {
    const d = dev orelse return;
    if (!d.alive) return;
    d.pass_resolve_texture = texture;
    if (texture != 0 and texture != d.pass_texture) {
        if (gpuTexture(d, texture)) |rt| {
            gpuDropMipWide(rt);
            gpuDropLayerWide(rt);
            if (rt.mip_levels > 1) rt.mip_dirty = true;
            rt.msaa_ready = false;
            gpuResInvalidate(d);
        }
    }
}
export fn if_gpu_begin_render_pass_ex(dev: ?*GpuDevice, texture: c_uint, resolve_texture: c_uint, depth_texture: c_uint, r: f32, g: f32, b: f32, a: f32, depth_clear: f32, stencil_clear: c_int, load_op: c_int) callconv(.c) c_int {
    if (dev) |d| {
        if (resolve_texture != 0 and gpuTexture(d, resolve_texture) == null) return abi.ERR_INVALID;
    }
    const rc = if_gpu_begin_render_pass(dev, texture, depth_texture, r, g, b, a, depth_clear, stencil_clear, load_op);
    if (rc == abi.OK and resolve_texture != 0) {
        if (dev) |d| {
            if (gpuTexture(d, resolve_texture)) |rt| {
                if (gpuNeedsWide(rt.format) and !gpuEnsureWide(d, rt)) {
                    d.pass_resolve_texture = 0;
                    d.pass_texture = 0;
                    d.pass_depth_texture = 0;
                    d.pass_active = false;
                    return abi.ERR_OOM;
                }
            }
        }
        if_gpu_set_resolve_target(dev, resolve_texture);
    }
    return rc;
}
export fn if_gpu_resolve_texture(dev: ?*GpuDevice, src_id: c_uint, dst_id: c_uint) callconv(.c) c_int {
    const d = dev orelse return abi.ERR_INVALID;
    if (!d.alive) return abi.ERR_INVALID;
    const src = gpuTexture(d, src_id) orelse return abi.ERR_INVALID;
    const dst = gpuTexture(d, dst_id) orelse return abi.ERR_INVALID;
    if (src_id == dst_id and src.sample_count > 1) {
        if (!gpuEnsureMsaaTexture(d, src)) return abi.ERR_OOM;
        return gpuResolveMsaa(d, src, dst);
    }
    return gpuResolveMsaa(d, src, dst);
}
fn gpuReadIndirectU32(dev: *GpuDevice, buffer: c_uint, offset: usize, index: usize, out: *u32) bool {
    const buf = gpuBuffer(dev, buffer) orelse return false;
    const data = buf.data orelse return false;
    const off = offset + index * 4;
    if (off + 4 > buf.len) return false;
    out.* = @as(*align(1) const u32, @ptrCast(data + off)).*;
    return true;
}
export fn if_gpu_draw_indirect(dev: ?*GpuDevice, buffer: c_uint, offset: usize) callconv(.c) c_int {
    const d = dev orelse return abi.ERR_INVALID;
    if (!d.alive) return abi.ERR_INVALID;
    if (offset % 4 != 0) return abi.ERR_INVALID;
    var vals: [4]u32 = @splat(0);
    for (0..4) |i| {
        if (!gpuReadIndirectU32(d, buffer, offset, i, &vals[i])) return abi.ERR_INVALID;
    }
    if (vals[0] == 0 or vals[1] == 0) return abi.OK;
    if (vals[0] > 4194304 or vals[1] > 1048576 or vals[2] > 16777216 or vals[3] > 1048576) return abi.ERR_INVALID;
    return if_gpu_draw_instanced(dev, @intCast(vals[0]), @intCast(vals[1]), @intCast(vals[2]), @intCast(vals[3]));
}
export fn if_gpu_draw_indexed_indirect(dev: ?*GpuDevice, buffer: c_uint, offset: usize) callconv(.c) c_int {
    const d = dev orelse return abi.ERR_INVALID;
    if (!d.alive) return abi.ERR_INVALID;
    if (offset % 4 != 0) return abi.ERR_INVALID;
    var vals: [5]u32 = @splat(0);
    for (0..5) |i| {
        if (!gpuReadIndirectU32(d, buffer, offset, i, &vals[i])) return abi.ERR_INVALID;
    }
    if (vals[0] == 0 or vals[1] == 0) return abi.OK;
    if (vals[0] > 4194304 or vals[1] > 1048576 or vals[2] > 16777216 or vals[4] > 1048576) return abi.ERR_INVALID;
    return if_gpu_draw_indexed_instanced(dev, @intCast(vals[0]), @intCast(vals[1]), @intCast(vals[2]), @bitCast(vals[3]), @intCast(vals[4]));
}
export fn if_gpu_dispatch_indirect(dev: ?*GpuDevice, buffer: c_uint, offset: usize) callconv(.c) c_int {
    const d = dev orelse return abi.ERR_INVALID;
    if (!d.alive) return abi.ERR_INVALID;
    if (offset % 4 != 0) return abi.ERR_INVALID;
    var vals: [3]u32 = @splat(0);
    for (0..3) |i| {
        if (!gpuReadIndirectU32(d, buffer, offset, i, &vals[i])) return abi.ERR_INVALID;
    }
    if (vals[0] == 0 or vals[1] == 0 or vals[2] == 0) return abi.OK;
    if (vals[0] > 65535 or vals[1] > 65535 or vals[2] > 65535) return abi.ERR_INVALID;
    return if_gpu_dispatch(dev, @intCast(vals[0]), @intCast(vals[1]), @intCast(vals[2]));
}
fn gpuBundle(dev: *GpuDevice, id: c_uint) ?*GpuBundle {
    if (id == 0 or id > dev.bundle_len) return null;
    const b = &(dev.bundles orelse return null)[id - 1];
    if (!b.alive) return null;
    return b;
}
fn gpuBundleRecord(dev: *GpuDevice, bundle: c_uint, cmd: GpuBundleCmd) c_int {
    const b = gpuBundle(dev, bundle) orelse return abi.ERR_INVALID;
    if (b.finished) return abi.ERR_INVALID;
    if (b.len >= b.cap) {
        const grow = (if (b.cap == 0) @as(usize, 8) else b.cap) * @sizeOf(GpuBundleCmd);
        if (!gpuBudgetAllows(dev, grow)) return abi.ERR_OOM;
    }
    if (!ensureCap(GpuBundleCmd, &b.cmds, b.len, &b.cap, 262144)) return abi.ERR_OOM;
    gpuResInvalidate(dev);
    (b.cmds orelse return abi.ERR_OOM)[b.len] = cmd;
    b.len += 1;
    return abi.OK;
}
export fn if_gpu_create_render_bundle_encoder(dev: ?*GpuDevice) callconv(.c) c_uint {
    const d = dev orelse return 0;
    if (!d.alive) return 0;
    gpuResInvalidate(d);
    if (idFreePop(&d.bundle_free)) |reuse_id| {
        const bs = d.bundles orelse return 0;
        bs[reuse_id - 1] = .{ .alive = true };
        return reuse_id;
    }
    if (!ensureCap(GpuBundle, &d.bundles, d.bundle_len, &d.bundle_cap, 16384)) return 0;
    const bs = d.bundles orelse return 0;
    bs[d.bundle_len] = .{ .alive = true };
    d.bundle_len += 1;
    return @intCast(d.bundle_len);
}
export fn if_gpu_bundle_set_pipeline(dev: ?*GpuDevice, bundle: c_uint, pipeline: c_uint) callconv(.c) c_int {
    const d = dev orelse return abi.ERR_INVALID;
    if (!d.alive) return abi.ERR_INVALID;
    if (gpuPipeline(d, pipeline) == null) return abi.ERR_INVALID;
    return gpuBundleRecord(d, bundle, .{ .kind = 1, .f = pipeline });
}
export fn if_gpu_bundle_set_bind_group(dev: ?*GpuDevice, bundle: c_uint, group: c_uint) callconv(.c) c_int {
    const d = dev orelse return abi.ERR_INVALID;
    if (!d.alive) return abi.ERR_INVALID;
    if (gpuBind(d, group) == null) return abi.ERR_INVALID;
    return gpuBundleRecord(d, bundle, .{ .kind = 2, .f = group });
}
export fn if_gpu_bundle_set_vertex_buffer(dev: ?*GpuDevice, bundle: c_uint, slot: c_int, buffer: c_uint, offset: usize) callconv(.c) c_int {
    const d = dev orelse return abi.ERR_INVALID;
    if (!d.alive) return abi.ERR_INVALID;
    if (slot < 0 or slot >= 8) return abi.ERR_INVALID;
    if (gpuBuffer(d, buffer) == null) return abi.ERR_INVALID;
    return gpuBundleRecord(d, bundle, .{ .kind = 3, .a = slot, .f = buffer, .e = offset });
}
export fn if_gpu_bundle_set_index_buffer(dev: ?*GpuDevice, bundle: c_uint, buffer: c_uint, offset: usize, format: c_int) callconv(.c) c_int {
    const d = dev orelse return abi.ERR_INVALID;
    if (!d.alive) return abi.ERR_INVALID;
    if (format != 0 and format != 1) return abi.ERR_INVALID;
    if (gpuBuffer(d, buffer) == null) return abi.ERR_INVALID;
    return gpuBundleRecord(d, bundle, .{ .kind = 4, .a = format, .f = buffer, .e = offset });
}
export fn if_gpu_bundle_draw(dev: ?*GpuDevice, bundle: c_uint, vertex_count: c_int, first_vertex: c_int) callconv(.c) c_int {
    const d = dev orelse return abi.ERR_INVALID;
    if (!d.alive) return abi.ERR_INVALID;
    if (vertex_count <= 0 or vertex_count > 4194304 or first_vertex < 0 or first_vertex > 16777216) return abi.ERR_INVALID;
    return gpuBundleRecord(d, bundle, .{ .kind = 5, .a = vertex_count, .b = first_vertex });
}
export fn if_gpu_bundle_draw_indexed(dev: ?*GpuDevice, bundle: c_uint, index_count: c_int, first_index: c_int, base_vertex: c_int) callconv(.c) c_int {
    const d = dev orelse return abi.ERR_INVALID;
    if (!d.alive) return abi.ERR_INVALID;
    if (index_count <= 0 or index_count > 4194304 or first_index < 0 or first_index > 16777216) return abi.ERR_INVALID;
    return gpuBundleRecord(d, bundle, .{ .kind = 6, .a = index_count, .b = first_index, .cc = base_vertex });
}
export fn if_gpu_bundle_draw_instanced(dev: ?*GpuDevice, bundle: c_uint, vertex_count: c_int, instance_count: c_int, first_vertex: c_int, first_instance: c_int) callconv(.c) c_int {
    const d = dev orelse return abi.ERR_INVALID;
    if (!d.alive) return abi.ERR_INVALID;
    if (vertex_count <= 0 or vertex_count > 4194304 or instance_count <= 0 or instance_count > 1048576 or @as(i64, vertex_count) * @as(i64, instance_count) > 16777216 or first_vertex < 0 or first_vertex > 16777216 or first_instance < 0 or first_instance > 1048576) return abi.ERR_INVALID;
    return gpuBundleRecord(d, bundle, .{ .kind = 7, .a = vertex_count, .b = instance_count, .cc = first_vertex, .d = first_instance });
}
export fn if_gpu_bundle_draw_indexed_instanced(dev: ?*GpuDevice, bundle: c_uint, index_count: c_int, instance_count: c_int, first_index: c_int, base_vertex: c_int, first_instance: c_int) callconv(.c) c_int {
    const d = dev orelse return abi.ERR_INVALID;
    if (!d.alive) return abi.ERR_INVALID;
    if (index_count <= 0 or index_count > 4194304 or instance_count <= 0 or instance_count > 1048576 or @as(i64, index_count) * @as(i64, instance_count) > 16777216 or first_index < 0 or first_index > 16777216 or first_instance < 0 or first_instance > 1048576) return abi.ERR_INVALID;
    return gpuBundleRecord(d, bundle, .{ .kind = 8, .a = index_count, .b = instance_count, .cc = first_index, .d = base_vertex, .e = @intCast(first_instance) });
}
export fn if_gpu_bundle_draw_indirect(dev: ?*GpuDevice, bundle: c_uint, buffer: c_uint, offset: usize) callconv(.c) c_int {
    const d = dev orelse return abi.ERR_INVALID;
    if (!d.alive) return abi.ERR_INVALID;
    if (gpuBuffer(d, buffer) == null) return abi.ERR_INVALID;
    return gpuBundleRecord(d, bundle, .{ .kind = 9, .f = buffer, .e = offset });
}
export fn if_gpu_bundle_draw_indexed_indirect(dev: ?*GpuDevice, bundle: c_uint, buffer: c_uint, offset: usize) callconv(.c) c_int {
    const d = dev orelse return abi.ERR_INVALID;
    if (!d.alive) return abi.ERR_INVALID;
    if (gpuBuffer(d, buffer) == null) return abi.ERR_INVALID;
    return gpuBundleRecord(d, bundle, .{ .kind = 10, .f = buffer, .e = offset });
}
export fn if_gpu_finish_render_bundle(dev: ?*GpuDevice, bundle: c_uint) callconv(.c) c_int {
    const d = dev orelse return abi.ERR_INVALID;
    if (!d.alive) return abi.ERR_INVALID;
    const b = gpuBundle(d, bundle) orelse return abi.ERR_INVALID;
    if (b.finished) return abi.ERR_INVALID;
    b.finished = true;
    return abi.OK;
}
export fn if_gpu_bundle_command_count(dev: ?*GpuDevice, bundle: c_uint) callconv(.c) c_int {
    const d = dev orelse return -1;
    if (!d.alive) return -1;
    const b = gpuBundle(d, bundle) orelse return -1;
    return @intCast(b.len);
}
export fn if_gpu_destroy_render_bundle(dev: ?*GpuDevice, bundle: c_uint) callconv(.c) void {
    const d = dev orelse return;
    if (!d.alive) return;
    gpuResInvalidate(d);
    if (gpuBundle(d, bundle)) |b| {
        c.free(@ptrCast(b.cmds));
        b.cmds = null;
        b.len = 0;
        b.cap = 0;
        b.finished = false;
        b.alive = false;
        idFreePush(&d.bundle_free, bundle);
    }
}
export fn if_gpu_execute_bundle(dev: ?*GpuDevice, bundle: c_uint) callconv(.c) c_int {
    const d = dev orelse return abi.ERR_INVALID;
    if (!d.alive) return abi.ERR_INVALID;
    const b = gpuBundle(d, bundle) orelse return abi.ERR_INVALID;
    if (!b.finished) return abi.ERR_INVALID;
    const saved_pipeline = d.cur_pipeline;
    const saved_bind = d.cur_bind;
    const saved_vb = d.vertex_buffers;
    const saved_vo = d.vertex_offsets;
    const saved_ib = d.index_buffer;
    const saved_io = d.index_offset;
    const saved_if = d.index_format;
    var rc: c_int = abi.OK;
    if (b.cmds) |cmds| {
        for (0..b.len) |i| {
            const cmd = cmds[i];
            const r: c_int = switch (cmd.kind) {
                1 => blk: {
                    if (gpuPipeline(d, cmd.f) == null) break :blk abi.ERR_INVALID;
                    d.cur_pipeline = cmd.f;
                    break :blk abi.OK;
                },
                2 => blk: {
                    if (gpuBind(d, cmd.f) == null) break :blk abi.ERR_INVALID;
                    d.cur_bind = cmd.f;
                    break :blk abi.OK;
                },
                3 => blk: {
                    d.vertex_buffers[@intCast(cmd.a)] = cmd.f;
                    d.vertex_offsets[@intCast(cmd.a)] = cmd.e;
                    break :blk abi.OK;
                },
                4 => blk: {
                    d.index_buffer = cmd.f;
                    d.index_offset = cmd.e;
                    d.index_format = cmd.a;
                    break :blk abi.OK;
                },
                5 => if_gpu_draw(dev, cmd.a, cmd.b),
                6 => if_gpu_draw_indexed(dev, cmd.a, cmd.b, cmd.cc),
                7 => if_gpu_draw_instanced(dev, cmd.a, cmd.b, cmd.cc, cmd.d),
                8 => if_gpu_draw_indexed_instanced(dev, cmd.a, cmd.b, cmd.cc, cmd.d, @intCast(cmd.e)),
                9 => if_gpu_draw_indirect(dev, cmd.f, cmd.e),
                10 => if_gpu_draw_indexed_indirect(dev, cmd.f, cmd.e),
                else => abi.ERR_INVALID,
            };
            if (r != abi.OK) rc = r;
        }
    }
    d.cur_pipeline = saved_pipeline;
    d.cur_bind = saved_bind;
    d.vertex_buffers = saved_vb;
    d.vertex_offsets = saved_vo;
    d.index_buffer = saved_ib;
    d.index_offset = saved_io;
    d.index_format = saved_if;
    return rc;
}

export fn if_gl_sampler_parameteri(gl: ?*Gl, sampler: c_uint, pname: c_int, param: c_int) callconv(.c) void {
    const g = gl orelse return;
    if (!g.alive) return;
    const smp = getGlSampler(g, sampler) orelse return;
    switch (pname) {
        0x2802, 0x2803, 0x8072 => {
            if (param != 0x812F and param != 0x2901 and param != 0x8370) {
                setError(g, 0x0500);
                return;
            }
            if (pname == 0x2802) smp.wrap_s = param else if (pname == 0x2803) smp.wrap_t = param else smp.wrap_r = param;
        },
        0x2800 => {
            if (param != 0x2600 and param != 0x2601) {
                setError(g, 0x0500);
                return;
            }
            smp.mag = param;
        },
        0x2801 => {
            if (param != 0x2600 and param != 0x2601 and (param < 0x2700 or param > 0x2703)) {
                setError(g, 0x0500);
                return;
            }
            smp.min = param;
        },
        0x884C => smp.compare_mode = param,
        0x884D => smp.compare_func = param,
        else => setError(g, 0x0500),
    }
}

const GlTimespec = extern struct { sec: i64, nsec: i64 };
extern "c" fn clock_gettime(clk: c_int, ts: *GlTimespec) c_int;
fn glNowNs() u64 {
    var ts = GlTimespec{ .sec = 0, .nsec = 0 };
    if (clock_gettime(1, &ts) != 0) return 0;
    return @as(u64, @intCast(ts.sec)) * 1000000000 + @as(u64, @intCast(ts.nsec));
}

fn glFloatToHalf(v: f32) u16 {
    const bits: u32 = @bitCast(v);
    const sign: u16 = @intCast((bits >> 16) & 0x8000);
    var exp: i32 = @as(i32, @intCast((bits >> 23) & 0xFF)) - 112;
    var frac: u32 = bits & 0x7FFFFF;
    if (exp >= 31) return sign | 0x7C00;
    if (exp <= 0) {
        if (exp < -10) return sign;
        frac |= 0x800000;
        const shift: u5 = @intCast(14 - exp);
        var half_frac: u32 = frac >> shift;
        if ((frac >> (shift - 1)) & 1 != 0) half_frac += 1;
        return sign | @as(u16, @intCast(half_frac));
    }
    if (frac & 0x1000 != 0) {
        frac += 0x2000;
        if (frac & 0x800000 != 0) {
            frac = 0;
            exp += 1;
            if (exp >= 31) return sign | 0x7C00;
        }
    }
    return sign | @as(u16, @intCast(exp << 10)) | @as(u16, @intCast(frac >> 13));
}
fn glReadPixelsTypedStrideFlip(gl: ?*Gl, x: c_int, y: c_int, w: c_int, h: c_int, format: c_int, tex_type: c_int, out: ?[*]u8, row_stride: usize, flip_y: bool) c_int {
    const g = gl orelse return abi.ERR_INVALID;
    if (!g.alive) return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (w <= 0 or h <= 0 or w > 16384 or h > 16384) return abi.ERR_INVALID;
    if (@as(i64, w) * @as(i64, h) > 33554432) return abi.ERR_INVALID;
    const channels: usize = switch (format) {
        0x1908, 0x8D99, 0x80E1 => 4,
        0x1907, 0x8D98 => 3,
        0x8228, 0x8227, 0x190A => 2,
        0x1903, 0x1909, 0x8D94, 0x1906, 0x1902, 0x1901 => 1,
        else => return abi.ERR_INVALID,
    };
    const packed_bytes = glPackedTexelBytes(tex_type);
    const elem_size: usize = switch (tex_type) {
        0x1406, 0x1405, 0x1404 => 4,
        0x140B, 0x1403, 0x1402 => 2,
        0x1401, 0x1400 => 1,
        else => if (packed_bytes != 0) packed_bytes else return abi.ERR_INVALID,
    };
    const texel_bytes = if (packed_bytes != 0) packed_bytes else channels * elem_size;
    const tight_stride = @as(usize, @intCast(w)) * texel_bytes;
    const stride = if (row_stride == 0) glAlignedStride(tight_stride, g.pack_alignment) else row_stride;
    if (stride < tight_stride or stride > 268435456) return abi.ERR_INVALID;
    const target = currentReadTarget(g);
    if (format == 0x1902) {
        if (target.depth == null) return abi.ERR_INVALID;
    } else if (format == 0x1901) {
        if (target.stencil == null) return abi.ERR_INVALID;
    } else if (target.pixels == null and target.fpixels == null and target.ipixels == null) return abi.ERR_INVALID;
    var row: c_int = 0;
    while (row < h) : (row += 1) {
        const gl_y: i64 = if (flip_y) @as(i64, y) + (@as(i64, h) - 1 - row) else @as(i64, y) + row;
        const src_y: i64 = @as(i64, target.h) - 1 - gl_y;
        var col: c_int = 0;
        while (col < w) : (col += 1) {
            const sx: i64 = @as(i64, x) + col;
            var vals = [4]f32{ 0, 0, 0, 0 };
            var bits4 = [4]u32{ 0, 0, 0, 0 };
            var have_bits = false;
            if (sx >= 0 and sx < target.w and src_y >= 0 and src_y < target.h) {
                const sidx = @as(usize, @intCast(src_y)) * @as(usize, @intCast(target.w)) + @as(usize, @intCast(sx));
                if (format == 0x1902) {
                    if (target.depth) |dep| vals[0] = clampf(dep[sidx], 0, 1);
                    have_bits = true;
                    bits4[0] = @intFromFloat(@round(vals[0] * 4294967295.0));
                } else if (format == 0x1901) {
                    if (target.stencil) |st| {
                        bits4[0] = st[sidx];
                        vals[0] = @as(f32, @floatFromInt(st[sidx])) / 255.0;
                    }
                    have_bits = true;
                } else if (target.ipixels) |ip| {
                    have_bits = true;
                    for (0..4) |ci| {
                        bits4[ci] = ip[sidx * 4 + ci];
                        vals[ci] = if (glTexIsSignedInteger(target.format)) @floatFromInt(@as(i32, @bitCast(bits4[ci]))) else @floatFromInt(bits4[ci]);
                    }
                } else if (target.fpixels) |fp| {
                    for (0..4) |ci| vals[ci] = fp[sidx * 4 + ci];
                } else if (target.pixels) |pixels| {
                    const v = unpack32(pixels[sidx]);
                    for (0..4) |ci| vals[ci] = v.v[ci];
                }
                if (format != 0x1902 and format != 0x1901 and glTexChannels(target.format, target.format) < 4) {
                    vals[3] = 1;
                    if (have_bits) bits4[3] = 1;
                }
            }
            const base = @as(usize, @intCast(row)) * stride + @as(usize, @intCast(col)) * texel_bytes;
            if (packed_bytes != 0) {
                if (tex_type == 0x8C3B or tex_type == 0x8C3E) {
                    const bits: u32 = if (tex_type == 0x8C3B) gpuPack10F11F(vals[0], vals[1], vals[2]) else gpuPack5999(vals[0], vals[1], vals[2]);
                    for (0..packed_bytes) |bi| o[base + bi] = @intCast((bits >> @intCast(bi * 8)) & 0xFF);
                    continue;
                }
                const maxes: [4]u32 = switch (tex_type) {
                    0x8363 => .{ 31, 63, 31, 1 },
                    0x8033 => .{ 15, 15, 15, 15 },
                    0x8034 => .{ 31, 31, 31, 1 },
                    else => .{ 1023, 1023, 1023, 3 },
                };
                var comp = [4]u32{ 0, 0, 0, 0 };
                for (0..4) |ci| {
                    comp[ci] = if (have_bits) @min(bits4[ci], maxes[ci]) else @intFromFloat(@round(clampf(vals[ci], 0, 1) * @as(f32, @floatFromInt(maxes[ci]))));
                }
                const bits: u32 = switch (tex_type) {
                    0x8363 => (comp[0] << 11) | (comp[1] << 5) | comp[2],
                    0x8033 => (comp[0] << 12) | (comp[1] << 8) | (comp[2] << 4) | comp[3],
                    0x8034 => (comp[0] << 11) | (comp[1] << 6) | (comp[2] << 1) | comp[3],
                    else => comp[0] | (comp[1] << 10) | (comp[2] << 20) | (comp[3] << 30),
                };
                for (0..packed_bytes) |bi| o[base + bi] = @intCast((bits >> @intCast(bi * 8)) & 0xFF);
                continue;
            }
            for (0..channels) |ci_out| {
                const ci: usize = if (format == 0x80E1 and ci_out == 0) 2 else if (format == 0x80E1 and ci_out == 2) 0 else if (format == 0x1906) 3 else if (format == 0x190A and ci_out == 0) 0 else if (format == 0x190A and ci_out == 1) 3 else ci_out;
                switch (tex_type) {
                    0x1406 => {
                        const bits: u32 = @bitCast(vals[ci]);
                        o[base + ci_out * 4] = @intCast(bits & 0xFF);
                        o[base + ci_out * 4 + 1] = @intCast((bits >> 8) & 0xFF);
                        o[base + ci_out * 4 + 2] = @intCast((bits >> 16) & 0xFF);
                        o[base + ci_out * 4 + 3] = @intCast((bits >> 24) & 0xFF);
                    },
                    0x140B => {
                        const half = glFloatToHalf(vals[ci]);
                        o[base + ci_out * 2] = @intCast(half & 0xFF);
                        o[base + ci_out * 2 + 1] = @intCast(half >> 8);
                    },
                    0x1405 => {
                        const iv: u32 = if (have_bits) bits4[ci] else @intFromFloat(@round(clampf(vals[ci], 0, 4294967295.0)));
                        o[base + ci_out * 4] = @intCast(iv & 0xFF);
                        o[base + ci_out * 4 + 1] = @intCast((iv >> 8) & 0xFF);
                        o[base + ci_out * 4 + 2] = @intCast((iv >> 16) & 0xFF);
                        o[base + ci_out * 4 + 3] = @intCast((iv >> 24) & 0xFF);
                    },
                    0x1404 => {
                        const iv: u32 = if (have_bits) bits4[ci] else @bitCast(@as(i32, @intFromFloat(@round(clampf(vals[ci], -2147483648.0, 2147483647.0)))));
                        o[base + ci_out * 4] = @intCast(iv & 0xFF);
                        o[base + ci_out * 4 + 1] = @intCast((iv >> 8) & 0xFF);
                        o[base + ci_out * 4 + 2] = @intCast((iv >> 16) & 0xFF);
                        o[base + ci_out * 4 + 3] = @intCast((iv >> 24) & 0xFF);
                    },
                    0x1403 => {
                        const iv: u32 = if (format == 0x1902 or format == 0x1901) @intFromFloat(@round(clampf(vals[ci], 0, 1) * 65535.0)) else if (have_bits) (if (glTexIsSignedInteger(target.format)) @as(u32, @intCast(@max(0, @min(65535, @as(i64, @as(i32, @bitCast(bits4[ci]))))))) else @min(bits4[ci], 65535)) else @intFromFloat(@round(clampf(vals[ci], 0, 1) * 65535.0));
                        o[base + ci_out * 2] = @intCast(iv & 0xFF);
                        o[base + ci_out * 2 + 1] = @intCast((iv >> 8) & 0xFF);
                    },
                    0x1402 => {
                        const sv: i32 = if (have_bits) @max(-32768, @min(32767, @as(i32, @bitCast(bits4[ci])))) else @intFromFloat(@round(clampf(vals[ci], -1, 1) * 32767.0));
                        const iv: u32 = @bitCast(sv);
                        o[base + ci_out * 2] = @intCast(iv & 0xFF);
                        o[base + ci_out * 2 + 1] = @intCast((iv >> 8) & 0xFF);
                    },
                    0x1400 => {
                        const sv: i32 = if (have_bits) @max(-128, @min(127, @as(i32, @bitCast(bits4[ci])))) else @intFromFloat(@round(clampf(vals[ci], -1, 1) * 127.0));
                        o[base + ci_out] = @bitCast(@as(i8, @intCast(sv)));
                    },
                    else => {
                        o[base + ci_out] = if (format == 0x1902 or format == 0x1901) @intFromFloat(@round(clampf(vals[ci], 0, 1) * 255.0)) else if (have_bits) (if (glTexIsSignedInteger(target.format)) @as(u8, @intCast(@max(0, @min(255, @as(i64, @as(i32, @bitCast(bits4[ci]))))))) else @as(u8, @intCast(@min(bits4[ci], 255)))) else @intFromFloat(@round(clampf(vals[ci], 0, 1) * 255.0));
                    },
                }
            }
        }
    }
    return abi.OK;
}
export fn if_gl_read_pixels_typed(gl: ?*Gl, x: c_int, y: c_int, w: c_int, h: c_int, format: c_int, tex_type: c_int, out: ?[*]u8) callconv(.c) c_int {
    return glReadPixelsTypedStrideFlip(gl, x, y, w, h, format, tex_type, out, 0, false);
}

fn glBcColor565(v: u16) [3]u32 {
    const r: u32 = (v >> 11) & 0x1F;
    const g: u32 = (v >> 5) & 0x3F;
    const b: u32 = v & 0x1F;
    return .{ (r << 3) | (r >> 2), (g << 2) | (g >> 4), (b << 3) | (b >> 2) };
}
fn glDecodeBcBlock(block: [*]const u8, format_in: c_int, out: *[16]u32) void {
    const format: c_int = switch (format_in) {
        0x8C4C => 0x83F0,
        0x8C4D => 0x83F1,
        0x8C4E => 0x83F2,
        0x8C4F => 0x83F3,
        else => format_in,
    };
    var alphas: [16]u32 = @splat(255);
    var color_off: usize = 0;
    if (format == 0x83F2) {
        for (0..16) |i| {
            const byte = block[i / 2];
            const nib: u32 = if (i % 2 == 0) byte & 0xF else byte >> 4;
            alphas[i] = nib * 17;
        }
        color_off = 8;
    } else if (format == 0x83F3) {
        const a0: i32 = block[0];
        const a1: i32 = block[1];
        var table: [8]u32 = undefined;
        table[0] = @intCast(a0);
        table[1] = @intCast(a1);
        if (a0 > a1) {
            for (1..7) |i| table[1 + i] = @intCast(@divTrunc((7 - @as(i32, @intCast(i))) * a0 + @as(i32, @intCast(i)) * a1, 7));
        } else {
            for (1..5) |i| table[1 + i] = @intCast(@divTrunc((5 - @as(i32, @intCast(i))) * a0 + @as(i32, @intCast(i)) * a1, 5));
            table[6] = 0;
            table[7] = 255;
        }
        var bits: u64 = 0;
        for (0..6) |i| bits |= @as(u64, block[2 + i]) << @intCast(i * 8);
        for (0..16) |i| alphas[i] = table[@intCast((bits >> @intCast(i * 3)) & 7)];
        color_off = 8;
    }
    const c0: u16 = @as(u16, block[color_off]) | (@as(u16, block[color_off + 1]) << 8);
    const c1: u16 = @as(u16, block[color_off + 2]) | (@as(u16, block[color_off + 3]) << 8);
    const col0 = glBcColor565(c0);
    const col1 = glBcColor565(c1);
    var palette: [4][4]u32 = undefined;
    palette[0] = .{ col0[0], col0[1], col0[2], 255 };
    palette[1] = .{ col1[0], col1[1], col1[2], 255 };
    if (c0 > c1 or format == 0x83F2 or format == 0x83F3) {
        for (0..3) |ch| {
            palette[2][ch] = (2 * col0[ch] + col1[ch]) / 3;
            palette[3][ch] = (col0[ch] + 2 * col1[ch]) / 3;
        }
        palette[2][3] = 255;
        palette[3][3] = 255;
    } else {
        for (0..3) |ch| palette[2][ch] = (col0[ch] + col1[ch]) / 2;
        palette[2][3] = 255;
        palette[3] = .{ 0, 0, 0, 0 };
    }
    const indices: u32 = @as(u32, block[color_off + 4]) | (@as(u32, block[color_off + 5]) << 8) | (@as(u32, block[color_off + 6]) << 16) | (@as(u32, block[color_off + 7]) << 24);
    for (0..16) |i| {
        const pi: usize = @intCast((indices >> @intCast(i * 2)) & 3);
        var col = palette[pi];
        if (format == 0x83F2 or format == 0x83F3) col[3] = alphas[i];
        if (format == 0x83F0) col[3] = 255;
        out[i] = (col[0] << 24) | (col[1] << 16) | (col[2] << 8) | col[3];
    }
}
const etc1_modifiers = [8][4]i32{
    .{ 2, 8, -2, -8 },
    .{ 5, 17, -5, -17 },
    .{ 9, 29, -9, -29 },
    .{ 13, 42, -13, -42 },
    .{ 18, 60, -18, -60 },
    .{ 24, 80, -24, -80 },
    .{ 33, 106, -33, -106 },
    .{ 47, 183, -47, -183 },
};
fn glDecodeEtc1Block(block: [*]const u8, out: *[16]u32) void {
    const flip = (block[3] & 1) != 0;
    const diff = (block[3] & 2) != 0;
    var base: [2][3]i32 = undefined;
    if (diff) {
        const r: i32 = block[0] >> 3;
        const g: i32 = block[1] >> 3;
        const b: i32 = block[2] >> 3;
        var dr: i32 = block[0] & 7;
        var dg: i32 = block[1] & 7;
        var db: i32 = block[2] & 7;
        if (dr >= 4) dr -= 8;
        if (dg >= 4) dg -= 8;
        if (db >= 4) db -= 8;
        base[0] = .{ (r << 3) | (r >> 2), (g << 3) | (g >> 2), (b << 3) | (b >> 2) };
        const r2 = r + dr;
        const g2 = g + dg;
        const b2 = b + db;
        base[1] = .{ (r2 << 3) | (r2 >> 2), (g2 << 3) | (g2 >> 2), (b2 << 3) | (b2 >> 2) };
    } else {
        const r1: i32 = block[0] >> 4;
        const r2: i32 = block[0] & 0xF;
        const g1: i32 = block[1] >> 4;
        const g2: i32 = block[1] & 0xF;
        const b1: i32 = block[2] >> 4;
        const b2: i32 = block[2] & 0xF;
        base[0] = .{ (r1 << 4) | r1, (g1 << 4) | g1, (b1 << 4) | b1 };
        base[1] = .{ (r2 << 4) | r2, (g2 << 4) | g2, (b2 << 4) | b2 };
    }
    const table1: usize = block[3] >> 5;
    const table2: usize = (block[3] >> 2) & 7;
    const msb: u32 = (@as(u32, block[4]) << 8) | block[5];
    const lsb: u32 = (@as(u32, block[6]) << 8) | block[7];
    for (0..16) |i| {
        const x: usize = i % 4;
        const y: usize = i / 4;
        const sub: usize = if (flip) (if (y < 2) @as(usize, 0) else 1) else (if (x < 2) @as(usize, 0) else 1);
        const bit: u5 = @intCast(x * 4 + y);
        const idx: usize = @intCast(((msb >> bit) & 1) * 2 + ((lsb >> bit) & 1));
        const table = if (sub == 0) etc1_modifiers[table1] else etc1_modifiers[table2];
        const mod = table[idx];
        var col: [3]u32 = undefined;
        for (0..3) |ch| col[ch] = @intCast(@max(0, @min(255, base[sub][ch] + mod)));
        out[i] = (col[0] << 24) | (col[1] << 16) | (col[2] << 8) | 255;
    }
}
const eac_alpha_modifiers = [16][8]i32{
    .{ -3, -6, -9, -15, 2, 5, 8, 14 },
    .{ -3, -7, -10, -13, 2, 6, 9, 12 },
    .{ -2, -5, -8, -13, 1, 4, 7, 12 },
    .{ -2, -4, -6, -13, 1, 3, 5, 12 },
    .{ -3, -6, -8, -12, 2, 5, 7, 11 },
    .{ -3, -7, -9, -11, 2, 6, 8, 10 },
    .{ -4, -7, -8, -11, 3, 6, 7, 10 },
    .{ -3, -5, -8, -11, 2, 4, 7, 10 },
    .{ -2, -6, -8, -10, 1, 5, 7, 9 },
    .{ -2, -5, -8, -10, 1, 4, 7, 9 },
    .{ -2, -4, -8, -10, 1, 3, 7, 9 },
    .{ -2, -5, -7, -10, 1, 4, 6, 9 },
    .{ -3, -4, -7, -10, 2, 3, 6, 9 },
    .{ -1, -2, -3, -10, 0, 1, 2, 9 },
    .{ -4, -6, -8, -9, 3, 5, 7, 8 },
    .{ -3, -5, -7, -9, 2, 4, 6, 8 },
};
fn glDecodeEacBlock(block: [*]const u8, out: *[16]u32) void {
    const base: i32 = block[0];
    const mult: i32 = block[1] >> 4;
    const table = eac_alpha_modifiers[block[1] & 15];
    var bits: u64 = 0;
    for (0..6) |i| bits |= @as(u64, block[2 + i]) << @intCast((5 - i) * 8);
    for (0..16) |i| {
        const stored = (i % 4) * 4 + i / 4;
        const idx: usize = @intCast((bits >> @intCast((15 - stored) * 3)) & 7);
        const v = base + table[idx] * mult;
        out[i] = @intCast(@max(0, @min(255, v)));
    }
}
const etc2_distances = [8]i32{ 3, 6, 11, 16, 23, 32, 41, 64 };
fn glEtcWord(block: [*]const u8) u64 {
    var w: u64 = 0;
    for (0..8) |i| w = (w << 8) | block[i];
    return w;
}
fn glEtcBits(w: u64, lo: u6, n: u6) u32 {
    return @intCast((w >> lo) & ((@as(u64, 1) << n) - 1));
}
fn glEtcExt4(v: u32) i32 {
    const x: i32 = @intCast(v & 0xF);
    return (x << 4) | x;
}
fn glEtcExt5(v: i32) i32 {
    return (v << 3) | (v >> 2);
}
fn glEtcExt6(v: u32) i32 {
    const x: i32 = @intCast(v & 0x3F);
    return (x << 2) | (x >> 4);
}
fn glEtcExt7(v: u32) i32 {
    const x: i32 = @intCast(v & 0x7F);
    return (x << 1) | (x >> 6);
}
fn glEtcClamp255(v: i32) u32 {
    return @intCast(@max(0, @min(255, v)));
}
fn glEtcPixelIndex(w: u64, x: usize, y: usize) usize {
    const stored = x * 4 + y;
    const bit: u6 = @intCast(stored);
    const msb = (w >> (16 + @as(u6, bit))) & 1;
    const lsb = (w >> bit) & 1;
    return @intCast(msb * 2 + lsb);
}
fn glDecodeEtc2RgbBlock(block: [*]const u8, punchthrough: bool, out: *[16]u32) void {
    const w = glEtcWord(block);
    const is_opaque = if (punchthrough) ((w >> 33) & 1) != 0 else true;
    if (!punchthrough and ((w >> 33) & 1) == 0) {
        glDecodeEtc1Block(block, out);
        return;
    }
    const r: i32 = @intCast(glEtcBits(w, 59, 5));
    const g: i32 = @intCast(glEtcBits(w, 51, 5));
    const b: i32 = @intCast(glEtcBits(w, 43, 5));
    var dr: i32 = @intCast(glEtcBits(w, 56, 3));
    var dg: i32 = @intCast(glEtcBits(w, 48, 3));
    var db: i32 = @intCast(glEtcBits(w, 40, 3));
    if (dr >= 4) dr -= 8;
    if (dg >= 4) dg -= 8;
    if (db >= 4) db -= 8;
    if (r + dr < 0 or r + dr > 31) {
        const r1 = (glEtcBits(w, 59, 2) << 2) | glEtcBits(w, 56, 2);
        const c1 = [3]i32{ glEtcExt4(r1), glEtcExt4(glEtcBits(w, 52, 4)), glEtcExt4(glEtcBits(w, 48, 4)) };
        const c2 = [3]i32{ glEtcExt4(glEtcBits(w, 44, 4)), glEtcExt4(glEtcBits(w, 40, 4)), glEtcExt4(glEtcBits(w, 36, 4)) };
        const dist = etc2_distances[(glEtcBits(w, 34, 2) << 1) | glEtcBits(w, 32, 1)];
        for (0..16) |i| {
            const idx = glEtcPixelIndex(w, i % 4, i / 4);
            if (!is_opaque and idx == 2) {
                out[i] = 0;
                continue;
            }
            var col: [3]u32 = undefined;
            for (0..3) |ch| {
                const v = switch (idx) {
                    0 => c1[ch],
                    1 => c2[ch] + dist,
                    2 => c2[ch],
                    else => c2[ch] - dist,
                };
                col[ch] = glEtcClamp255(v);
            }
            out[i] = (col[0] << 24) | (col[1] << 16) | (col[2] << 8) | 255;
        }
        return;
    }
    if (g + dg < 0 or g + dg > 31) {
        const r1 = glEtcBits(w, 59, 4);
        const g1 = (glEtcBits(w, 56, 3) << 1) | glEtcBits(w, 52, 1);
        const b1 = (glEtcBits(w, 51, 1) << 3) | (glEtcBits(w, 49, 1) << 2) | (glEtcBits(w, 48, 1) << 1) | glEtcBits(w, 47, 1);
        const r2 = glEtcBits(w, 43, 4);
        const g2 = glEtcBits(w, 39, 4);
        const b2 = glEtcBits(w, 35, 4);
        const c1 = [3]i32{ glEtcExt4(r1), glEtcExt4(g1), glEtcExt4(b1) };
        const c2 = [3]i32{ glEtcExt4(r2), glEtcExt4(g2), glEtcExt4(b2) };
        const packed1 = (r1 << 8) | (g1 << 4) | b1;
        const packed2 = (r2 << 8) | (g2 << 4) | b2;
        const cmp_bit: u32 = if (packed1 > packed2) 1 else 0;
        const dist = etc2_distances[(glEtcBits(w, 34, 1) << 2) | (glEtcBits(w, 32, 1) << 1) | cmp_bit];
        for (0..16) |i| {
            const idx = glEtcPixelIndex(w, i % 4, i / 4);
            if (!is_opaque and idx == 2) {
                out[i] = 0;
                continue;
            }
            var col: [3]u32 = undefined;
            for (0..3) |ch| {
                const v = switch (idx) {
                    0 => c1[ch] + dist,
                    1 => c1[ch] - dist,
                    2 => c2[ch] + dist,
                    else => c2[ch] - dist,
                };
                col[ch] = glEtcClamp255(v);
            }
            out[i] = (col[0] << 24) | (col[1] << 16) | (col[2] << 8) | 255;
        }
        return;
    }
    if (b + db < 0 or b + db > 31) {
        const ro = glEtcExt6(glEtcBits(w, 57, 6));
        const go = glEtcExt7((glEtcBits(w, 56, 1) << 6) | glEtcBits(w, 49, 6));
        const bo = glEtcExt6((glEtcBits(w, 48, 1) << 5) | (glEtcBits(w, 44, 1) << 4) | (glEtcBits(w, 43, 1) << 3) | (glEtcBits(w, 41, 1) << 2) | glEtcBits(w, 39, 2));
        const rh = glEtcExt6((glEtcBits(w, 34, 5) << 1) | glEtcBits(w, 32, 1));
        const gh = glEtcExt7(glEtcBits(w, 25, 7));
        const bh = glEtcExt6(glEtcBits(w, 19, 6));
        const rv = glEtcExt6(glEtcBits(w, 13, 6));
        const gv = glEtcExt7(glEtcBits(w, 6, 7));
        const bv = glEtcExt6(glEtcBits(w, 0, 6));
        for (0..16) |i| {
            const x: i32 = @intCast(i % 4);
            const y: i32 = @intCast(i / 4);
            const rr = glEtcClamp255((x * (rh - ro) + y * (rv - ro) + 4 * ro + 2) >> 2);
            const gg = glEtcClamp255((x * (gh - go) + y * (gv - go) + 4 * go + 2) >> 2);
            const bb = glEtcClamp255((x * (bh - bo) + y * (bv - bo) + 4 * bo + 2) >> 2);
            out[i] = (rr << 24) | (gg << 16) | (bb << 8) | 255;
        }
        return;
    }
    const flip = ((w >> 32) & 1) != 0;
    const base = [2][3]i32{
        .{ glEtcExt5(r), glEtcExt5(g), glEtcExt5(b) },
        .{ glEtcExt5(r + dr), glEtcExt5(g + dg), glEtcExt5(b + db) },
    };
    const table1: usize = glEtcBits(w, 37, 3);
    const table2: usize = glEtcBits(w, 34, 3);
    for (0..16) |i| {
        const x = i % 4;
        const y = i / 4;
        const sub: usize = if (flip) (if (y < 2) @as(usize, 0) else 1) else (if (x < 2) @as(usize, 0) else 1);
        const idx = glEtcPixelIndex(w, x, y);
        if (!is_opaque and idx == 2) {
            out[i] = 0;
            continue;
        }
        const table = if (sub == 0) etc1_modifiers[table1] else etc1_modifiers[table2];
        const mod = if (!is_opaque and idx == 0) @as(i32, 0) else table[idx];
        var col: [3]u32 = undefined;
        for (0..3) |ch| col[ch] = glEtcClamp255(base[sub][ch] + mod);
        out[i] = (col[0] << 24) | (col[1] << 16) | (col[2] << 8) | 255;
    }
}
fn glDecodeEacBlockFloat(block: [*]const u8, signed: bool, out: *[16]f32) void {
    const base: f32 = if (signed) @floatFromInt(@as(i8, @bitCast(block[0]))) else @floatFromInt(block[0]);
    const mult: f32 = @floatFromInt(block[1] >> 4);
    const table = eac_alpha_modifiers[block[1] & 15];
    var bits: u64 = 0;
    for (0..6) |i| bits |= @as(u64, block[2 + i]) << @intCast((5 - i) * 8);
    const denom: f32 = if (signed) 127.9375 else 255.875;
    for (0..16) |i| {
        const stored = (i % 4) * 4 + i / 4;
        const idx: usize = @intCast((bits >> @intCast((15 - stored) * 3)) & 7);
        const v = (base + 0.5 + @as(f32, @floatFromInt(table[idx])) * mult) / denom;
        out[i] = if (signed) @max(-1.0, @min(1.0, v)) else @max(0.0, @min(1.0, v));
    }
}
fn glDecodeEtc2Block(block: [*]const u8, format: c_int, out: *[16]u32) void {
    if (format == 0x9270 or format == 0x9271) {
        var vals: [16]f32 = undefined;
        glDecodeEacBlockFloat(block, format == 0x9271, &vals);
        for (0..16) |i| {
            const mapped = if (format == 0x9271) vals[i] * 0.5 + 0.5 else @max(0.0, vals[i]);
            const v = glEtcClamp255(@intFromFloat(@round(clampf(mapped, 0, 1) * 255.0)));
            out[i] = (v << 24) | 0xFF;
        }
        return;
    }
    if (format == 0x9272 or format == 0x9273) {
        var rvals: [16]f32 = undefined;
        var gvals: [16]f32 = undefined;
        glDecodeEacBlockFloat(block, format == 0x9273, &rvals);
        glDecodeEacBlockFloat(block + 8, format == 0x9273, &gvals);
        for (0..16) |i| {
            const rm = if (format == 0x9273) rvals[i] * 0.5 + 0.5 else @max(0.0, rvals[i]);
            const gm = if (format == 0x9273) gvals[i] * 0.5 + 0.5 else @max(0.0, gvals[i]);
            const rv = glEtcClamp255(@intFromFloat(@round(clampf(rm, 0, 1) * 255.0)));
            const gv = glEtcClamp255(@intFromFloat(@round(clampf(gm, 0, 1) * 255.0)));
            out[i] = (rv << 24) | (gv << 16) | 0xFF;
        }
        return;
    }
    if (format == 0x9278 or format == 0x9279) {
        var alphas: [16]u32 = undefined;
        glDecodeEacBlock(block, &alphas);
        glDecodeEtc2RgbBlock(block + 8, false, out);
        for (0..16) |i| out[i] = (out[i] & 0xFFFFFF00) | alphas[i];
        return;
    }
    if (format == 0x9276 or format == 0x9277) {
        glDecodeEtc2RgbBlock(block, true, out);
        return;
    }
    glDecodeEtc2RgbBlock(block, false, out);
}
fn glDecodeRgtcBlockFloat(block: [*]const u8, signed: bool, out: *[16]f32) void {
    var table: [8]i32 = undefined;
    if (signed) {
        const e0: i32 = @as(i8, @bitCast(block[0]));
        const e1: i32 = @as(i8, @bitCast(block[1]));
        table[0] = e0;
        table[1] = e1;
        if (e0 > e1) {
            for (1..7) |i| table[1 + i] = @divTrunc((7 - @as(i32, @intCast(i))) * e0 + @as(i32, @intCast(i)) * e1, 7);
        } else {
            for (1..5) |i| table[1 + i] = @divTrunc((5 - @as(i32, @intCast(i))) * e0 + @as(i32, @intCast(i)) * e1, 5);
            table[6] = -127;
            table[7] = 127;
        }
    } else {
        const e0: i32 = block[0];
        const e1: i32 = block[1];
        table[0] = e0;
        table[1] = e1;
        if (e0 > e1) {
            for (1..7) |i| table[1 + i] = @divTrunc((7 - @as(i32, @intCast(i))) * e0 + @as(i32, @intCast(i)) * e1, 7);
        } else {
            for (1..5) |i| table[1 + i] = @divTrunc((5 - @as(i32, @intCast(i))) * e0 + @as(i32, @intCast(i)) * e1, 5);
            table[6] = 0;
            table[7] = 255;
        }
    }
    var bits: u64 = 0;
    for (0..6) |i| bits |= @as(u64, block[2 + i]) << @intCast(i * 8);
    const denom: f32 = if (signed) 127.0 else 255.0;
    for (0..16) |i| {
        const v: f32 = @floatFromInt(table[@intCast((bits >> @intCast(i * 3)) & 7)]);
        out[i] = @max(-1.0, @min(1.0, v / denom));
    }
}
fn glCompressedBlockSize(format: c_int) usize {
    return switch (format) {
        0x83F0, 0x83F1, 0x8C4C, 0x8C4D, 0x8D64, 0x8DBB, 0x8DBC, 0x9270, 0x9271, 0x9274, 0x9275, 0x9276, 0x9277 => 8,
        0x83F2, 0x83F3, 0x8C4E, 0x8C4F, 0x8DBD, 0x8DBE, 0x9272, 0x9273, 0x9278, 0x9279 => 16,
        else => 0,
    };
}
fn glCompressedKnownUnsupported(format: c_int) bool {
    if (format >= 0x93B0 and format <= 0x93BD) return true;
    if (format >= 0x93D0 and format <= 0x93DD) return true;
    if (format >= 0x8E8C and format <= 0x8E8F) return true;
    if (format >= 0x8C00 and format <= 0x8C03) return true;
    if (format >= 0x8A54 and format <= 0x8A57) return true;
    if (format == 0x9137 or format == 0x9138) return true;
    if (format == 0x8C92 or format == 0x8C93 or format == 0x87EE) return true;
    return false;
}
fn glCompressedIsFloat(format: c_int) bool {
    return format == 0x9270 or format == 0x9271 or format == 0x9272 or format == 0x9273 or (format >= 0x8DBB and format <= 0x8DBE);
}
fn glDecodeCompressedBlock(block: [*]const u8, format: c_int, out: *[16]u32) void {
    if (format == 0x8D64) {
        glDecodeEtc1Block(block, out);
    } else if (format >= 0x8DBB and format <= 0x8DBE) {
        var rvals: [16]f32 = undefined;
        var gvals: [16]f32 = @splat(0);
        glDecodeRgtcBlockFloat(block, format == 0x8DBC or format == 0x8DBE, &rvals);
        if (format >= 0x8DBD) glDecodeRgtcBlockFloat(block + 8, format == 0x8DBE, &gvals);
        for (0..16) |i| {
            const signed = format == 0x8DBC or format == 0x8DBE;
            const rm = if (signed) rvals[i] * 0.5 + 0.5 else @max(0.0, rvals[i]);
            const gm = if (signed) gvals[i] * 0.5 + 0.5 else @max(0.0, gvals[i]);
            const rv = glEtcClamp255(@intFromFloat(@round(clampf(rm, 0, 1) * 255.0)));
            const gv = glEtcClamp255(@intFromFloat(@round(clampf(gm, 0, 1) * 255.0)));
            out[i] = (rv << 24) | (gv << 16) | 0xFF;
        }
    } else if (format >= 0x9270 and format <= 0x9279) {
        glDecodeEtc2Block(block, format, out);
    } else {
        glDecodeBcBlock(block, format, out);
    }
}
fn glDecodeCompressedBlockFloat(block: [*]const u8, format: c_int, out: *[16][4]f32) void {
    var rvals: [16]f32 = undefined;
    var gvals: [16]f32 = @splat(0);
    if (format >= 0x8DBB and format <= 0x8DBE) {
        glDecodeRgtcBlockFloat(block, format == 0x8DBC or format == 0x8DBE, &rvals);
        if (format >= 0x8DBD) glDecodeRgtcBlockFloat(block + 8, format == 0x8DBE, &gvals);
    } else {
        glDecodeEacBlockFloat(block, format == 0x9271 or format == 0x9273, &rvals);
        if (format == 0x9272 or format == 0x9273) {
            glDecodeEacBlockFloat(block + 8, format == 0x9273, &gvals);
        }
    }
    for (0..16) |i| out[i] = .{ rvals[i], gvals[i], 0, 1 };
}

export fn if_gl_new_version(width: c_int, height: c_int, es_version: c_int) callconv(.c) ?*Gl {
    if (es_version != 1 and es_version != 2) return null;
    const gl = if_gl_new(width, height) orelse return null;
    gl.es_version = es_version;
    return gl;
}
export fn if_gl_get_parameter_string(gl: ?*const Gl, pname: c_int) callconv(.c) ?[*:0]const u8 {
    const g = gl orelse return null;
    if (!g.alive) return null;
    return switch (pname) {
        0x1F00 => "Illca",
        0x1F01 => "Illca Software WebGL",
        0x1F02 => if (g.es_version == 2) "WebGL 2.0 (OpenGL ES 3.0 Illca)" else "WebGL 1.0 (OpenGL ES 2.0 Illca)",
        0x8B8C => if (g.es_version == 2) "WebGL GLSL ES 3.00 (OpenGL ES GLSL ES 3.0 Illca)" else "WebGL GLSL ES 1.00 (OpenGL ES GLSL ES 1.0 Illca)",
        else => null,
    };
}
const gl_extensions_es1 = [_][*:0]const u8{
    "ANGLE_instanced_arrays",
    "EXT_blend_minmax",
    "EXT_disjoint_timer_query",
    "EXT_frag_depth",
    "EXT_shader_texture_lod",
    "EXT_sRGB",
    "EXT_texture_filter_anisotropic",
    "OES_element_index_uint",
    "OES_standard_derivatives",
    "OES_texture_float",
    "OES_texture_float_linear",
    "OES_texture_half_float",
    "OES_texture_half_float_linear",
    "OES_vertex_array_object",
    "WEBGL_color_buffer_float",
    "WEBGL_compressed_texture_etc1",
    "WEBGL_compressed_texture_s3tc",
    "WEBGL_debug_renderer_info",
    "WEBGL_depth_texture",
    "WEBGL_draw_buffers",
    "WEBGL_lose_context",
};
const gl_extensions_es2 = [_][*:0]const u8{
    "EXT_color_buffer_float",
    "EXT_color_buffer_half_float",
    "EXT_disjoint_timer_query_webgl2",
    "EXT_float_blend",
    "EXT_texture_filter_anisotropic",
    "EXT_texture_norm16",
    "OES_texture_float_linear",
    "WEBGL_compressed_texture_etc",
    "WEBGL_compressed_texture_s3tc",
    "WEBGL_debug_renderer_info",
    "WEBGL_lose_context",
};
export fn if_gl_supported_extension_count(gl: ?*const Gl) callconv(.c) c_int {
    const g = gl orelse return 0;
    if (!g.alive) return 0;
    return @intCast(if (g.es_version == 2) gl_extensions_es2.len else gl_extensions_es1.len);
}
export fn if_gl_supported_extension(gl: ?*const Gl, index: c_int) callconv(.c) ?[*:0]const u8 {
    const g = gl orelse return null;
    if (!g.alive) return null;
    if (index < 0) return null;
    const list: []const [*:0]const u8 = if (g.es_version == 2) &gl_extensions_es2 else &gl_extensions_es1;
    if (@as(usize, @intCast(index)) >= list.len) return null;
    return list[@intCast(index)];
}
export fn if_gl_extension_supported(gl: ?*const Gl, name: ?[*:0]const u8) callconv(.c) bool {
    const g = gl orelse return false;
    if (!g.alive) return false;
    const n = name orelse return false;
    const list: []const [*:0]const u8 = if (g.es_version == 2) &gl_extensions_es2 else &gl_extensions_es1;
    for (list) |ext| {
        if (c.strcmp(ext, n) == 0) return true;
    }
    return false;
}
const GlNodeEntry = struct {
    node: ?*anyopaque = null,
    gl: ?*Gl = null,
};
var gl_nodes: [256]GlNodeEntry = @splat(.{});
export fn if_gl_register_node(gl: ?*Gl, node: ?*anyopaque) callconv(.c) c_int {
    const g = gl orelse return abi.ERR_INVALID;
    if (!g.alive) return abi.ERR_INVALID;
    const n = node orelse return abi.ERR_INVALID;
    var free_slot: ?usize = null;
    for (0..gl_nodes.len) |i| {
        if (gl_nodes[i].node == n) {
            gl_nodes[i].gl = g;
            return abi.OK;
        }
        if (gl_nodes[i].node == null and free_slot == null) free_slot = i;
    }
    const slot = free_slot orelse return abi.ERR_OOM;
    gl_nodes[slot] = .{ .node = n, .gl = g };
    return abi.OK;
}
export fn if_gl_for_node(node: ?*const anyopaque) callconv(.c) ?*Gl {
    const n = node orelse return null;
    for (0..gl_nodes.len) |i| {
        if (gl_nodes[i].node == @constCast(n)) return gl_nodes[i].gl;
    }
    return null;
}
export fn if_gl_pixels_rgba(gl: ?*const Gl, out: ?[*]u8, cap: usize) callconv(.c) c_int {
    const g = gl orelse return abi.ERR_INVALID;
    if (!g.alive) return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const pixels = g.pixels orelse return abi.ERR_INVALID;
    const n = @as(usize, @intCast(if (g.w > 0) g.w else 0)) * @as(usize, @intCast(if (g.h > 0) g.h else 0));
    if (cap < n * 4) return abi.ERR_INVALID;
    for (0..n) |i| {
        const col = pixels[i];
        o[i * 4] = @intCast((col >> 24) & 0xFF);
        o[i * 4 + 1] = @intCast((col >> 16) & 0xFF);
        o[i * 4 + 2] = @intCast((col >> 8) & 0xFF);
        o[i * 4 + 3] = @intCast(col & 0xFF);
    }
    return abi.OK;
}
fn glCrc32(data: [*]const u8, len: usize) u32 {
    var crc: u32 = 0xFFFFFFFF;
    for (0..len) |i| {
        crc ^= data[i];
        for (0..8) |_| {
            crc = if ((crc & 1) != 0) (crc >> 1) ^ 0xEDB88320 else crc >> 1;
        }
    }
    return crc ^ 0xFFFFFFFF;
}
fn glAdler32(data: [*]const u8, len: usize) u32 {
    var a: u32 = 1;
    var b: u32 = 0;
    for (0..len) |i| {
        a = (a + data[i]) % 65521;
        b = (b + a) % 65521;
    }
    return (b << 16) | a;
}
fn glWriteBe32(out: [*]u8, off: usize, v: u32) void {
    out[off] = @intCast((v >> 24) & 0xFF);
    out[off + 1] = @intCast((v >> 16) & 0xFF);
    out[off + 2] = @intCast((v >> 8) & 0xFF);
    out[off + 3] = @intCast(v & 0xFF);
}
export fn if_gl_encode_png(gl: ?*const Gl, out: ?*?[*]u8, out_len: ?*usize) callconv(.c) c_int {
    const g = gl orelse return abi.ERR_INVALID;
    if (!g.alive) return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const ol = out_len orelse return abi.ERR_INVALID;
    const pixels = g.pixels orelse return abi.ERR_INVALID;
    if (g.w <= 0 or g.h <= 0) return abi.ERR_INVALID;
    const raw_len = @as(usize, @intCast(g.h)) * (1 + @as(usize, @intCast(g.w)) * 4);
    const raw = c.malloc(raw_len) orelse return abi.ERR_OOM;
    defer c.free(raw);
    const raw_bytes: [*]u8 = @ptrCast(raw);
    var pos: usize = 0;
    var y: c_int = 0;
    while (y < g.h) : (y += 1) {
        raw_bytes[pos] = 0;
        pos += 1;
        var x: c_int = 0;
        while (x < g.w) : (x += 1) {
            const col = pixels[@as(usize, @intCast(y)) * @as(usize, @intCast(g.w)) + @as(usize, @intCast(x))];
            raw_bytes[pos] = @intCast((col >> 24) & 0xFF);
            raw_bytes[pos + 1] = @intCast((col >> 16) & 0xFF);
            raw_bytes[pos + 2] = @intCast((col >> 8) & 0xFF);
            raw_bytes[pos + 3] = @intCast(col & 0xFF);
            pos += 4;
        }
    }
    const blocks = (raw_len + 65534) / 65535;
    const idat_len = 2 + raw_len + blocks * 5 + 4;
    const total = 8 + 25 + 12 + idat_len + 12;
    const buf_raw = c.malloc(total) orelse return abi.ERR_OOM;
    const buf: [*]u8 = @ptrCast(buf_raw);
    const sig = [8]u8{ 137, 80, 78, 71, 13, 10, 26, 10 };
    _ = c.memcpy(buf, &sig, 8);
    var p: usize = 8;
    glWriteBe32(buf, p, 13);
    _ = c.memcpy(buf + p + 4, "IHDR", 4);
    glWriteBe32(buf, p + 8, @intCast(g.w));
    glWriteBe32(buf, p + 12, @intCast(g.h));
    buf[p + 16] = 8;
    buf[p + 17] = 6;
    buf[p + 18] = 0;
    buf[p + 19] = 0;
    buf[p + 20] = 0;
    glWriteBe32(buf, p + 21, glCrc32(buf + p + 4, 17));
    p += 25;
    glWriteBe32(buf, p, @intCast(idat_len));
    _ = c.memcpy(buf + p + 4, "IDAT", 4);
    var q = p + 8;
    buf[q] = 0x78;
    buf[q + 1] = 0x01;
    q += 2;
    var off: usize = 0;
    while (off < raw_len) {
        var chunk = raw_len - off;
        if (chunk > 65535) chunk = 65535;
        buf[q] = if (off + chunk >= raw_len) 1 else 0;
        buf[q + 1] = @intCast(chunk & 0xFF);
        buf[q + 2] = @intCast((chunk >> 8) & 0xFF);
        const nchunk = ~@as(u16, @intCast(chunk));
        buf[q + 3] = @intCast(nchunk & 0xFF);
        buf[q + 4] = @intCast((nchunk >> 8) & 0xFF);
        _ = c.memcpy(buf + q + 5, raw_bytes + off, chunk);
        q += 5 + chunk;
        off += chunk;
    }
    glWriteBe32(buf, q, glAdler32(raw_bytes, raw_len));
    q += 4;
    glWriteBe32(buf, q, glCrc32(buf + p + 4, 4 + idat_len));
    p = q + 4;
    glWriteBe32(buf, p, 0);
    _ = c.memcpy(buf + p + 4, "IEND", 4);
    glWriteBe32(buf, p + 8, glCrc32(buf + p + 4, 4));
    o.* = buf;
    ol.* = total;
    return abi.OK;
}
export fn if_gl_to_data_url_png(gl: ?*const Gl, out: ?*?[*:0]u8) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    var png: ?[*]u8 = null;
    var png_len: usize = 0;
    const rc = if_gl_encode_png(gl, &png, &png_len);
    if (rc != abi.OK) return rc;
    defer c.free(@ptrCast(png));
    const data = png orelse return abi.ERR_OOM;
    const prefix = "data:image/png;base64,";
    const b64_len = ((png_len + 2) / 3) * 4;
    const raw = c.malloc(prefix.len + b64_len + 1) orelse return abi.ERR_OOM;
    const buf: [*]u8 = @ptrCast(raw);
    _ = c.memcpy(buf, prefix.ptr, prefix.len);
    const table = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    var i: usize = 0;
    var w = prefix.len;
    while (i < png_len) : (i += 3) {
        const b0: u32 = data[i];
        const b1: u32 = if (i + 1 < png_len) data[i + 1] else 0;
        const b2: u32 = if (i + 2 < png_len) data[i + 2] else 0;
        buf[w] = table[(b0 >> 2) & 63];
        buf[w + 1] = table[((b0 & 3) << 4 | b1 >> 4) & 63];
        buf[w + 2] = if (i + 1 < png_len) table[((b1 & 15) << 2 | b2 >> 6) & 63] else '=';
        buf[w + 3] = if (i + 2 < png_len) table[b2 & 63] else '=';
        w += 4;
    }
    buf[w] = 0;
    o.* = @ptrCast(buf);
    return abi.OK;
}
