const abi = @import("abi.zig");
const c = abi.c;
extern "c" fn floor(x: f64) f64;
extern "c" fn fabs(x: f64) f64;
extern fn if_buf_init(b: *abi.Buf) void;
extern fn if_buf_free(b: *abi.Buf) void;
extern fn if_buf_append(b: *abi.Buf, data: ?*const anyopaque, n: usize) c_int;
extern fn if_buf_append_char(b: *abi.Buf, ch: u8) c_int;
extern fn if_buf_cstr(b: *abi.Buf) ?[*:0]const u8;

const Track = extern struct { kind: c_int, value: f32, min_kind: c_int, min_value: f32, max_kind: c_int, max_value: f32 };
const Item = extern struct { col_start: c_int, row_start: c_int, col_span: c_int, row_span: c_int, col_end: c_int, row_end: c_int, content_w: f32, content_h: f32, width: f32, height: f32, justify_self: c_int, align_self: c_int };
const Params = extern struct { container_w: f32, container_h: f32, gap_x: f32, gap_y: f32, justify_content: c_int, align_content: c_int, justify_items: c_int, align_items: c_int, auto_flow: c_int };
const Rect = extern struct { x: f32, y: f32, w: f32, h: f32, col: c_int, row: c_int };
const ItemExt = extern struct { order: c_int, baseline: f32, last_baseline: f32 };
const ItemExt2 = extern struct { order: c_int, baseline: f32, last_baseline: f32, baseline_x: f32, last_baseline_x: f32 };
const ItemExt3 = extern struct { order: c_int, baseline: f32, last_baseline: f32, baseline_x: f32, last_baseline_x: f32, min_content_w: f32, max_content_w: f32, min_content_h: f32, max_content_h: f32 };
fn ext3ToExt2(ext3: ?[*]const ItemExt3, nitems: usize) ?[*]ItemExt2 {
    const src = ext3 orelse return null;
    if (nitems == 0) return null;
    const raw = c.calloc(nitems, @sizeOf(ItemExt2)) orelse return null;
    const dst: [*]ItemExt2 = @ptrCast(@alignCast(raw));
    for (0..nitems) |i| {
        dst[i] = .{ .order = src[i].order, .baseline = src[i].baseline, .last_baseline = src[i].last_baseline, .baseline_x = src[i].baseline_x, .last_baseline_x = src[i].last_baseline_x };
    }
    return dst;
}
fn contentMinMax(v: f32, fallback: f64) f64 {
    if (v >= 0 and v == v) return @min(@as(f64, v), 10000000);
    return fallback;
}
fn extOrder(ext: ?[*]const ItemExt, ext2: ?[*]const ItemExt2, i: usize) c_int {
    if (ext2) |e| return e[i].order;
    if (ext) |e| return e[i].order;
    return 0;
}
fn validBase(v: f32) bool { return v >= 0 and v < 10000000; }
fn extBaseline(ext: ?[*]const ItemExt, ext2: ?[*]const ItemExt2, i: usize, axis_x: bool, last: bool, size: f64) f64 {
    if (ext2) |e| {
        if (axis_x) {
            if (last and validBase(e[i].last_baseline_x)) return e[i].last_baseline_x;
            if (validBase(e[i].baseline_x)) return e[i].baseline_x;
        }
        if (last and validBase(e[i].last_baseline)) return e[i].last_baseline;
        if (validBase(e[i].baseline)) return e[i].baseline;
        return size;
    }
    if (ext) |e| {
        if (last and validBase(e[i].last_baseline)) return e[i].last_baseline;
        if (validBase(e[i].baseline)) return e[i].baseline;
    }
    return size;
}
const ParamsEx = extern struct { direction: c_int };
const CalcLengthEx = extern struct { op: c_int, px: [3]f32, pct: [3]f32 };
const TrackEx = extern struct { kind: c_int, value: CalcLengthEx, min_value: CalcLengthEx, max_value: CalcLengthEx };
const CalcTreeNode = extern struct { op: c_int, px: f32, pct: f32, child: [3]c_int };
const CalcLengthTree = extern struct { node_count: c_int, root: c_int, nodes: [32]CalcTreeNode };
const TrackTree = extern struct { kind: c_int, value: CalcLengthTree, min_value: CalcLengthTree, max_value: CalcLengthTree };
fn emptyCalcTree() CalcLengthTree {
    var tree: CalcLengthTree = undefined;
    tree.node_count = 0;
    tree.root = -1;
    for (0..32) |i| tree.nodes[i] = .{ .op = 0, .px = 0, .pct = 0, .child = .{ -1, -1, -1 } };
    return tree;
}
fn calcTreeLeaf(px: f64, pct: f64) CalcLengthTree {
    var tree = emptyCalcTree();
    tree.node_count = 1;
    tree.root = 0;
    const spx: f64 = if (px != px) 0 else if (px > 1.0e12) 1.0e12 else if (px < -1.0e12) -1.0e12 else px;
    const spct: f64 = if (pct != pct) 0 else if (pct > 1.0e9) 1.0e9 else if (pct < -1.0e9) -1.0e9 else pct;
    tree.nodes[0] = .{ .op = 0, .px = @floatCast(spx), .pct = @floatCast(spct), .child = .{ -1, -1, -1 } };
    return tree;
}
fn calcTreeResolveNode(tree: *const CalcLengthTree, idx: i32, container: f64, depth: usize) ?f64 {
    if (idx < 0 or idx >= 32 or idx >= tree.node_count or tree.node_count > 32 or depth > 40) return null;
    if (container != container) return null;
    const node = tree.nodes[@intCast(idx)];
    if (node.op == 0) {
        if (node.pct != 0 and container <= 0) return null;
        return node.px + if (container > 0) node.pct * container / 100.0 else 0;
    }
    if (node.op == 4) {
        const a = calcTreeResolveNode(tree, node.child[0], container, depth + 1) orelse return null;
        const b = calcTreeResolveNode(tree, node.child[1], container, depth + 1) orelse return null;
        return a + b;
    }
    if (node.op == 1 or node.op == 2) {
        const a = calcTreeResolveNode(tree, node.child[0], container, depth + 1) orelse return null;
        const b = calcTreeResolveNode(tree, node.child[1], container, depth + 1) orelse return null;
        return if (node.op == 1) @min(a, b) else @max(a, b);
    }
    if (node.op == 3) {
        const lo = calcTreeResolveNode(tree, node.child[0], container, depth + 1) orelse return null;
        const mid = calcTreeResolveNode(tree, node.child[1], container, depth + 1) orelse return null;
        const hi = calcTreeResolveNode(tree, node.child[2], container, depth + 1) orelse return null;
        if (mid < lo) return lo;
        if (mid > hi) return hi;
        return mid;
    }
    return null;
}
fn calcTreeResolve(tree: CalcLengthTree, container: f64) ?f64 {
    const v = calcTreeResolveNode(&tree, tree.root, container, 0) orelse return null;
    if (v != v or v > 1.0e15 or v < -1.0e15) return null;
    return v;
}
fn calcTreeEqual(a: CalcLengthTree, b: CalcLengthTree) bool {
    if (a.node_count != b.node_count or a.root != b.root) return false;
    const n: usize = if (a.node_count > 0) @intCast(a.node_count) else 0;
    for (0..@min(n, 32)) |i| {
        if (a.nodes[i].op != b.nodes[i].op or a.nodes[i].px != b.nodes[i].px or a.nodes[i].pct != b.nodes[i].pct) return false;
        for (0..3) |k| if (a.nodes[i].child[k] != b.nodes[i].child[k]) return false;
    }
    return true;
}
var calc_tree_registry: ?[*]CalcLengthTree = null;
var calc_tree_registry_len: usize = 0;
var calc_tree_registry_cap: usize = 0;
var calc_tree_index: ?[*]i32 = null;
var calc_tree_index_cap: usize = 0;
fn calcTreeEnsureIndex() bool {
    if (calc_tree_index != null and calc_tree_registry_len * 2 < calc_tree_index_cap) return true;
    if (calc_tree_index_cap >= 8192 and calc_tree_index != null) return true;
    const ncap = if (calc_tree_index_cap != 0) calc_tree_index_cap * 2 else 1024;
    const raw = c.malloc(ncap * @sizeOf(i32)) orelse return calc_tree_index != null;
    const nindex: [*]i32 = @ptrCast(@alignCast(raw));
    for (0..ncap) |i| nindex[i] = -1;
    if (calc_tree_registry) |reg| {
        for (0..calc_tree_registry_len) |i| {
            var slot = calcTreeHashCap(reg[i], ncap);
            while (nindex[slot] >= 0) slot = (slot + 1) & (ncap - 1);
            nindex[slot] = @intCast(i);
        }
    }
    c.free(@ptrCast(calc_tree_index));
    calc_tree_index = nindex;
    calc_tree_index_cap = ncap;
    return true;
}
fn calcTreeHashCap(tree: CalcLengthTree, cap: usize) usize {
    var h: u64 = 1469598103934665603 ^ @as(u64, @bitCast(@as(i64, tree.node_count))) ^ @as(u64, @bitCast(@as(i64, tree.root)));
    const n: usize = if (tree.node_count > 0) @min(@as(usize, @intCast(tree.node_count)), 32) else 0;
    for (0..n) |i| {
        h ^= @as(u64, @bitCast(@as(i64, tree.nodes[i].op)));
        h *%= 1099511628211;
        h ^= @as(u64, @bitCast(@as(f64, tree.nodes[i].px)));
        h *%= 1099511628211;
        h ^= @as(u64, @bitCast(@as(f64, tree.nodes[i].pct)));
        h *%= 1099511628211;
        for (0..3) |k| {
            h ^= @as(u64, @bitCast(@as(i64, tree.nodes[i].child[k])));
            h *%= 1099511628211;
        }
    }
    return @intCast(h & @as(u64, @intCast(cap - 1)));
}
fn calcTreeRegister(tree: CalcLengthTree) ?usize {
    if (tree.node_count <= 0 or tree.node_count > 32 or tree.root < 0 or tree.root >= tree.node_count) return null;
    const nn: usize = @intCast(tree.node_count);
    for (0..nn) |i| {
        if (tree.nodes[i].px != tree.nodes[i].px or tree.nodes[i].pct != tree.nodes[i].pct) return null;
        if (tree.nodes[i].px < -1.0e12 or tree.nodes[i].px > 1.0e12 or tree.nodes[i].pct < -1.0e9 or tree.nodes[i].pct > 1.0e9) return null;
        for (0..3) |k| {
            const ch = tree.nodes[i].child[k];
            if (ch < -1 or ch >= tree.node_count) return null;
        }
    }
    if (!calcTreeEnsureIndex()) return null;
    const index = calc_tree_index orelse return null;
    var slot = calcTreeHashCap(tree, calc_tree_index_cap);
    var probes: usize = 0;
    while (probes < calc_tree_index_cap) : (probes += 1) {
        const idx = index[slot];
        if (idx < 0) break;
        if (@as(usize, @intCast(idx)) < calc_tree_registry_len) {
            if (calc_tree_registry) |reg| {
                if (calcTreeEqual(reg[@intCast(idx)], tree)) return @as(usize, @intCast(idx)) + 1;
            }
        }
        slot = (slot + 1) & (calc_tree_index_cap - 1);
    }
    if (calc_tree_registry_len >= 4096 or probes >= calc_tree_index_cap) return null;
    if (calc_tree_registry_len == calc_tree_registry_cap) {
        const ncap = if (calc_tree_registry_cap != 0) calc_tree_registry_cap * 2 else 256;
        const raw = c.realloc(@ptrCast(calc_tree_registry), ncap * @sizeOf(CalcLengthTree)) orelse return null;
        calc_tree_registry = @ptrCast(@alignCast(raw));
        calc_tree_registry_cap = ncap;
    }
    const reg = calc_tree_registry orelse return null;
    reg[calc_tree_registry_len] = tree;
    index[slot] = @intCast(calc_tree_registry_len);
    calc_tree_registry_len += 1;
    return calc_tree_registry_len;
}
fn calcTreeById(id: f64) ?CalcLengthTree {
    if (id < 1 or id > @as(f64, @floatFromInt(calc_tree_registry_len)) or id != floor(id)) return null;
    const reg = calc_tree_registry orelse return null;
    return reg[@as(usize, @intFromFloat(id)) - 1];
}
fn calcExToTree(ex: CalcLengthEx) ?CalcLengthTree {
    if (ex.op == 6) return calcTreeById(ex.px[0]);
    if (ex.op == 0) return calcTreeLeaf(ex.px[0], ex.pct[0]);
    if (ex.op == 4 or ex.op == 5) {
        var tree = emptyCalcTree();
        tree.node_count = 1;
        tree.root = 0;
        tree.nodes[0] = .{ .op = if (ex.op == 4) 6 else 7, .px = ex.px[0], .pct = 0, .child = .{ -1, -1, -1 } };
        return tree;
    }
    if (ex.op == 1 or ex.op == 2 or ex.op == 3) {
        var tree = emptyCalcTree();
        tree.node_count = 4;
        tree.root = 3;
        for (0..3) |i| tree.nodes[i] = .{ .op = 0, .px = ex.px[i], .pct = ex.pct[i], .child = .{ -1, -1, -1 } };
        if (ex.op == 3) {
            tree.nodes[3] = .{ .op = 3, .px = 0, .pct = 0, .child = .{ 0, 1, 2 } };
        } else {
            tree.node_count = 5;
            tree.root = 4;
            tree.nodes[3] = .{ .op = ex.op, .px = 0, .pct = 0, .child = .{ 0, 1, -1 } };
            tree.nodes[4] = .{ .op = ex.op, .px = 0, .pct = 0, .child = .{ 3, 2, -1 } };
        }
        return tree;
    }
    return null;
}

const K_PX: c_int = 0;
const K_PCT: c_int = 1;
const K_FR: c_int = 2;
const K_AUTO: c_int = 3;
const K_MINMAX: c_int = 4;
const K_CALC: c_int = 5;
const K_EXPR: c_int = 6;
const K_MIN_CONTENT: c_int = 7;
const K_MAX_CONTENT: c_int = 8;
const K_FIT_CONTENT: c_int = 9;
const AL_START: c_int = 0;
const AL_CENTER: c_int = 1;
const AL_END: c_int = 2;
const AL_STRETCH: c_int = 3;
const AL_BETWEEN: c_int = 4;
const AL_AROUND: c_int = 5;
const AL_EVENLY: c_int = 6;
const AL_SAFE: c_int = 16;
const AL_UNSAFE: c_int = 32;
fn alignBase(v: c_int) c_int {
    return if (v < 0) v else v & 15;
}
fn alignSafe(v: c_int) bool {
    return v >= 0 and (v & AL_SAFE) != 0;
}
export fn if_align_base(v: c_int) callconv(.c) c_int {
    return alignBase(v);
}
export fn if_align_is_safe(v: c_int) callconv(.c) bool {
    return alignSafe(v);
}
export fn if_align_resolve_overflow(v: c_int, overflow: bool) callconv(.c) c_int {
    const base = alignBase(v);
    if (overflow and alignSafe(v) and (base == AL_CENTER or base == AL_END or base == AL_AROUND or base == AL_EVENLY)) return AL_START;
    return base;
}
fn skipLineNames(p: *[*]const u8) bool {
    while (true) {
        skipWs(p);
        if (p.*[0] != '[') return true;
        p.* += 1;
        while (p.*[0] != 0 and p.*[0] != ']') p.* += 1;
        if (p.*[0] != ']') return false;
        p.* += 1;
    }
}

fn isSpace(ch: u8) bool { return ch == ' ' or ch == '\t' or ch == '\n' or ch == '\r' or ch == 11 or ch == 12; }
fn isAlpha(ch: u8) bool { return (ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z'); }
fn isDigit(ch: u8) bool { return ch >= '0' and ch <= '9'; }
fn lowerCh(ch: u8) u8 { return if (ch >= 'A' and ch <= 'Z') ch + 32 else ch; }
fn skipWs(p: *[*]const u8) void { while (isSpace(p.*[0])) p.* += 1; }
fn startsWord(p: [*]const u8, word: []const u8) bool {
    for (word, 0..) |w, i| if (lowerCh(p[i]) != w) return false;
    const after = p[word.len];
    return !isAlpha(after) and !isDigit(after) and after != '-' and after != '_';
}
fn startsFn(p: [*]const u8, word: []const u8) bool {
    for (word, 0..) |w, i| if (lowerCh(p[i]) != w) return false;
    return p[word.len] == '(';
}
fn eqCiSlice(s: []const u8, word: []const u8) bool {
    if (s.len != word.len) return false;
    for (s, word) |a, b| if (lowerCh(a) != b) return false;
    return true;
}
fn parseNumber(p: *[*]const u8, out: *f64) bool {
    skipWs(p);
    const s = p.*;
    var i: usize = 0;
    if (s[i] == '+' or s[i] == '-') i += 1;
    var digits = false;
    while (isDigit(s[i])) { i += 1; digits = true; }
    if (s[i] == '.') { i += 1; while (isDigit(s[i])) { i += 1; digits = true; } }
    if (!digits) return false;
    if (s[i] == 'e' or s[i] == 'E') {
        var j = i + 1;
        if (s[j] == '+' or s[j] == '-') j += 1;
        if (isDigit(s[j])) { while (isDigit(s[j])) j += 1; i = j; }
    }
    var end: [*]u8 = @constCast(s);
    const v = c.strtod(@ptrCast(s), &end);
    if (v != v or v > 1e15 or v < -1e15) return false;
    p.* = s + i;
    out.* = v;
    return true;
}
fn parseUnit(p: *[*]const u8, font: f64, kind: *c_int, value: *f64) bool {
    if (!parseUnitRaw(p, font, kind, value)) return false;
    if (value.* != value.*) value.* = 0;
    if (value.* > 1.0e15) value.* = 1.0e15;
    if (value.* < -1.0e15) value.* = -1.0e15;
    return true;
}
fn parseUnitRaw(p: *[*]const u8, font: f64, kind: *c_int, value: *f64) bool {
    var num: f64 = 0;
    if (!parseNumber(p, &num)) return false;
    const s = p.*;
    if (s[0] == '%') { p.* += 1; kind.* = K_PCT; value.* = num; return true; }
    if (startsWord(s, "px")) { p.* += 2; kind.* = K_PX; value.* = num; return true; }
    if (startsWord(s, "fr")) { p.* += 2; kind.* = K_FR; value.* = if (num < 0) 0 else num; return true; }
    if (startsWord(s, "rem")) { p.* += 3; kind.* = K_PX; value.* = num * font; return true; }
    if (startsWord(s, "em")) { p.* += 2; kind.* = K_PX; value.* = num * font; return true; }
    if (startsWord(s, "in")) { p.* += 2; kind.* = K_PX; value.* = num * 96; return true; }
    if (startsWord(s, "cm")) { p.* += 2; kind.* = K_PX; value.* = num * 96 / 2.54; return true; }
    if (startsWord(s, "mm")) { p.* += 2; kind.* = K_PX; value.* = num * 96 / 25.4; return true; }
    if (startsWord(s, "pt")) { p.* += 2; kind.* = K_PX; value.* = num * 96 / 72; return true; }
    if (startsWord(s, "pc")) { p.* += 2; kind.* = K_PX; value.* = num * 16; return true; }
    if (startsWord(s, "q")) { p.* += 1; kind.* = K_PX; value.* = num * 96 / 101.6; return true; }
    if (startsWord(s, "svw") or startsWord(s, "dvw") or startsWord(s, "lvw")) { p.* += 3; kind.* = K_PX; value.* = num * g_grid_viewport_w / 100.0; return true; }
    if (startsWord(s, "svh") or startsWord(s, "dvh") or startsWord(s, "lvh")) { p.* += 3; kind.* = K_PX; value.* = num * g_grid_viewport_h / 100.0; return true; }
    if (startsWord(s, "vmin")) { p.* += 4; kind.* = K_PX; value.* = num * @min(g_grid_viewport_w, g_grid_viewport_h) / 100.0; return true; }
    if (startsWord(s, "vmax")) { p.* += 4; kind.* = K_PX; value.* = num * @max(g_grid_viewport_w, g_grid_viewport_h) / 100.0; return true; }
    if (startsWord(s, "vw")) { p.* += 2; kind.* = K_PX; value.* = num * g_grid_viewport_w / 100.0; return true; }
    if (startsWord(s, "vh")) { p.* += 2; kind.* = K_PX; value.* = num * g_grid_viewport_h / 100.0; return true; }
    if (startsWord(s, "ch")) { p.* += 2; kind.* = K_PX; value.* = num * font * 0.5; return true; }
    if (startsWord(s, "ex")) { p.* += 2; kind.* = K_PX; value.* = num * font * 0.5; return true; }
    if (isAlpha(s[0])) return false;
    kind.* = K_PX;
    value.* = num;
    return true;
}

const CalcNodeG = struct { op: c_int = 0, px: f64 = 0, pct: f64 = 0, child: [3]i32 = .{ -1, -1, -1 } };
const CalcValG = struct { px: f64 = 0, pct: f64 = 0, num: f64 = 0, is_len: bool = false, nodes: [32]CalcNodeG = @splat(.{}), nnodes: usize = 0, root: i32 = -1 };
fn calcIsTree(v: CalcValG) bool { return v.root >= 0; }
fn calcNodeResolve(v: *const CalcValG, idx: i32, container: f64, depth: usize) ?f64 {
    if (idx < 0 or idx >= @as(i32, @intCast(v.nnodes)) or depth > 40) return null;
    const node = v.nodes[@intCast(idx)];
    if (node.op == 0) {
        if (node.pct != 0 and container <= 0) return null;
        return node.px + if (container > 0) node.pct * container / 100.0 else 0;
    }
    if (node.op == 4) {
        const a = calcNodeResolve(v, node.child[0], container, depth + 1) orelse return null;
        const b = calcNodeResolve(v, node.child[1], container, depth + 1) orelse return null;
        return a + b;
    }
    if (node.op == 1 or node.op == 2) {
        const a = calcNodeResolve(v, node.child[0], container, depth + 1) orelse return null;
        const b = calcNodeResolve(v, node.child[1], container, depth + 1) orelse return null;
        return if (node.op == 1) @min(a, b) else @max(a, b);
    }
    if (node.op == 3) {
        const lo = calcNodeResolve(v, node.child[0], container, depth + 1) orelse return null;
        const mid = calcNodeResolve(v, node.child[1], container, depth + 1) orelse return null;
        const hi = calcNodeResolve(v, node.child[2], container, depth + 1) orelse return null;
        if (mid < lo) return lo;
        if (mid > hi) return hi;
        return mid;
    }
    return null;
}
fn calcResolve(v: CalcValG, container: f64) ?f64 {
    const r: f64 = blk: {
        if (calcIsTree(v)) break :blk calcNodeResolve(&v, v.root, container, 0) orelse return null;
        if (!v.is_len) break :blk v.num;
        if (v.pct == 0) break :blk v.px;
        if (container > 0) break :blk v.px + v.pct * container / 100.0;
        return null;
    };
    if (r != r or r > 1.0e15 or r < -1.0e15) return null;
    return r;
}
fn calcNegate(v: *CalcValG) void {
    if (!calcIsTree(v.*)) {
        v.px = -v.px;
        v.pct = -v.pct;
        v.num = -v.num;
        return;
    }
    for (0..v.nnodes) |i| {
        if (v.nodes[i].op == 0) {
            v.nodes[i].px = -v.nodes[i].px;
            v.nodes[i].pct = -v.nodes[i].pct;
        } else if (v.nodes[i].op == 1) {
            v.nodes[i].op = 2;
        } else if (v.nodes[i].op == 2) {
            v.nodes[i].op = 1;
        } else if (v.nodes[i].op == 3) {
            const tmp = v.nodes[i].child[0];
            v.nodes[i].child[0] = v.nodes[i].child[2];
            v.nodes[i].child[2] = tmp;
        }
    }
}
fn calcScale(v: *CalcValG, factor: f64) void {
    if (factor < 0) calcNegate(v);
    const f = if (factor < 0) -factor else factor;
    if (calcIsTree(v.*)) {
        for (0..v.nnodes) |i| {
            if (v.nodes[i].op == 0) {
                v.nodes[i].px *= f;
                v.nodes[i].pct *= f;
            }
        }
    } else {
        v.px *= f;
        v.pct *= f;
        v.num *= f;
    }
}
fn calcAddLeaf(v: *CalcValG, px: f64, pct: f64) void {
    if (calcIsTree(v.*)) {
        for (0..v.nnodes) |i| {
            if (v.nodes[i].op == 0) {
                v.nodes[i].px += px;
                v.nodes[i].pct += pct;
            }
        }
    } else if (v.is_len) {
        v.px += px;
        v.pct += pct;
    } else {
        v.num += px;
    }
}
fn calcAppendVal(dst: *CalcValG, src: CalcValG) ?i32 {
    const base: i32 = @intCast(dst.nnodes);
    if (calcIsTree(src)) {
        if (dst.nnodes + src.nnodes > 32) return null;
        for (0..src.nnodes) |i| {
            var node = src.nodes[i];
            for (0..3) |k| {
                if (node.child[k] >= 0) node.child[k] += base;
            }
            dst.nodes[dst.nnodes] = node;
            dst.nnodes += 1;
        }
        return src.root + base;
    }
    if (dst.nnodes + 1 > 32) return null;
    dst.nodes[dst.nnodes] = .{ .op = 0, .px = if (src.is_len) src.px else src.num, .pct = if (src.is_len) src.pct else 0, .child = .{ -1, -1, -1 } };
    dst.nnodes += 1;
    return base;
}
fn calcCombine(op: c_int, a: CalcValG, b: CalcValG) ?CalcValG {
    var out = CalcValG{ .is_len = a.is_len };
    const ra = calcAppendVal(&out, a) orelse return null;
    const rb = calcAppendVal(&out, b) orelse return null;
    if (out.nnodes + 1 > 32) return null;
    out.nodes[out.nnodes] = .{ .op = op, .px = 0, .pct = 0, .child = .{ ra, rb, -1 } };
    out.root = @intCast(out.nnodes);
    out.nnodes += 1;
    return out;
}
fn calcCombine3(op: c_int, a: CalcValG, b: CalcValG, cval: CalcValG) ?CalcValG {
    var out = CalcValG{ .is_len = a.is_len };
    const ra = calcAppendVal(&out, a) orelse return null;
    const rb = calcAppendVal(&out, b) orelse return null;
    const rc = calcAppendVal(&out, cval) orelse return null;
    if (out.nnodes + 1 > 32) return null;
    out.nodes[out.nnodes] = .{ .op = op, .px = 0, .pct = 0, .child = .{ ra, rb, rc } };
    out.root = @intCast(out.nnodes);
    out.nnodes += 1;
    return out;
}
fn calcTreeHasAdd(v: CalcValG) bool {
    for (0..v.nnodes) |i| if (v.nodes[i].op == 4) return true;
    return false;
}
fn calcAddVal(a: CalcValG, b: CalcValG) ?CalcValG {
    if (!calcIsTree(a) and !calcIsTree(b)) {
        var out = a;
        out.px += b.px;
        out.pct += b.pct;
        out.num += b.num;
        return out;
    }
    if (calcIsTree(a) and !calcIsTree(b) and !calcTreeHasAdd(a)) {
        var out = a;
        calcAddLeaf(&out, if (b.is_len) b.px else b.num, if (b.is_len) b.pct else 0);
        return out;
    }
    if (!calcIsTree(a) and calcIsTree(b) and !calcTreeHasAdd(b)) {
        var out = b;
        calcAddLeaf(&out, if (a.is_len) a.px else a.num, if (a.is_len) a.pct else 0);
        return out;
    }
    return calcCombine(4, a, b);
}
fn calcCollectLeaves(v: *const CalcValG, idx: i32, want_op: c_int, out_px: *[8]f64, out_pct: *[8]f64, count: *usize, depth: usize) bool {
    if (depth > 40) return false;
    if (idx < 0) {
        if (count.* >= 8) return false;
        out_px[count.*] = if (v.is_len) v.px else v.num;
        out_pct[count.*] = if (v.is_len) v.pct else 0;
        count.* += 1;
        return true;
    }
    if (idx >= @as(i32, @intCast(v.nnodes))) return false;
    const node = v.nodes[@intCast(idx)];
    if (node.op == 0) {
        if (count.* >= 8) return false;
        out_px[count.*] = node.px;
        out_pct[count.*] = node.pct;
        count.* += 1;
        return true;
    }
    if (node.op != want_op) return false;
    if (!calcCollectLeaves(v, node.child[0], want_op, out_px, out_pct, count, depth + 1)) return false;
    return calcCollectLeaves(v, node.child[1], want_op, out_px, out_pct, count, depth + 1);
}
fn calcValBounded(v: CalcValG) bool {
    for ([_]f64{ v.px, v.pct, v.num }) |f| {
        if (f != f or f > 1.0e15 or f < -1.0e15) return false;
    }
    for (0..v.nnodes) |i| {
        if (v.nodes[i].px != v.nodes[i].px or v.nodes[i].px > 1.0e15 or v.nodes[i].px < -1.0e15) return false;
        if (v.nodes[i].pct != v.nodes[i].pct or v.nodes[i].pct > 1.0e15 or v.nodes[i].pct < -1.0e15) return false;
    }
    return true;
}
fn calcValToTree(v: CalcValG) ?CalcLengthTree {
    if (!calcValBounded(v)) return null;
    var tree = emptyCalcTree();
    if (!calcIsTree(v)) {
        tree.node_count = 1;
        tree.root = 0;
        tree.nodes[0] = .{ .op = 0, .px = @floatCast(if (v.is_len) v.px else v.num), .pct = @floatCast(if (v.is_len) v.pct else 0), .child = .{ -1, -1, -1 } };
        return tree;
    }
    if (v.nnodes > 32) return null;
    tree.node_count = @intCast(v.nnodes);
    tree.root = v.root;
    for (0..v.nnodes) |i| {
        tree.nodes[i] = .{ .op = v.nodes[i].op, .px = @floatCast(v.nodes[i].px), .pct = @floatCast(v.nodes[i].pct), .child = v.nodes[i].child };
    }
    return tree;
}
fn calcToKind(v: CalcValG, container: f64, kind: *c_int, value: *f64) bool {
    if (calcIsTree(v)) {
        const r = calcResolve(v, container) orelse return false;
        kind.* = K_PX;
        value.* = r;
        return true;
    }
    if (!v.is_len) {
        if (v.num != 0) return false;
        kind.* = K_PX;
        value.* = 0;
        return true;
    }
    if (v.pct == 0) {
        kind.* = K_PX;
        value.* = v.px;
        return true;
    }
    if (v.px == 0) {
        kind.* = K_PCT;
        value.* = v.pct;
        return true;
    }
    if (container > 0) {
        kind.* = K_PX;
        value.* = v.px + v.pct * container / 100.0;
        return true;
    }
    return false;
}
const CalcParserG = struct {
    p: *[*]const u8,
    font: f64,
    container: f64,
    depth: usize = 0,
    fn parseExpr(self: *CalcParserG) ?CalcValG {
        var left = self.parseTerm() orelse return null;
        while (true) {
            skipWs(self.p);
            if (self.p.*[0] != '+' and self.p.*[0] != '-') break;
            const op = self.p.*[0];
            self.p.* += 1;
            const right = self.parseTerm() orelse return null;
            if (left.is_len != right.is_len) return null;
            const sign: f64 = if (op == '+') 1 else -1;
            var rhs = right;
            if (sign < 0) calcNegate(&rhs);
            left = calcAddVal(left, rhs) orelse return null;
        }
        return left;
    }
    fn parseTerm(self: *CalcParserG) ?CalcValG {
        var left = self.parseFactor() orelse return null;
        while (true) {
            skipWs(self.p);
            if (self.p.*[0] != '*' and self.p.*[0] != '/') break;
            const op = self.p.*[0];
            self.p.* += 1;
            const right = self.parseFactor() orelse return null;
            if (op == '*') {
                if (!right.is_len and !calcIsTree(right)) {
                    calcScale(&left, right.num);
                } else if (!left.is_len and !calcIsTree(left)) {
                    var d = right;
                    calcScale(&d, left.num);
                    left = d;
                } else return null;
            } else {
                if (!right.is_len and !calcIsTree(right)) {
                    if (right.num == 0) return null;
                    calcScale(&left, 1.0 / right.num);
                } else if (left.is_len and right.is_len) {
                    const ln = calcResolve(left, self.container) orelse return null;
                    const rn = calcResolve(right, self.container) orelse return null;
                    if (rn == 0) return null;
                    left = .{ .num = ln / rn, .is_len = false };
                } else return null;
            }
        }
        return left;
    }
    fn parseFactor(self: *CalcParserG) ?CalcValG {
        if (self.depth >= 128) return null;
        self.depth += 1;
        defer self.depth -= 1;
        skipWs(self.p);
        if (self.p.*[0] == '+' or self.p.*[0] == '-') {
            const sign: f64 = if (self.p.*[0] == '-') -1 else 1;
            self.p.* += 1;
            var v = self.parseFactor() orelse return null;
            if (sign < 0) calcNegate(&v);
            return v;
        }
        if (self.p.*[0] == '(') {
            self.p.* += 1;
            const v = self.parseExpr() orelse return null;
            skipWs(self.p);
            if (self.p.*[0] != ')') return null;
            self.p.* += 1;
            return v;
        }
        const words = [_][]const u8{ "calc", "min", "max", "clamp" };
        for (words) |word| {
            if (!startsFn(self.p.*, word)) continue;
            self.p.* += word.len + 1;
            var args: [8]CalcValG = undefined;
            var nargs: usize = 0;
            while (true) {
                if (nargs >= 8) return null;
                args[nargs] = self.parseExpr() orelse return null;
                nargs += 1;
                skipWs(self.p);
                if (self.p.*[0] == ',') {
                    self.p.* += 1;
                    continue;
                }
                break;
            }
            skipWs(self.p);
            if (self.p.*[0] != ')') return null;
            self.p.* += 1;
            if (eqCiSlice(word, "calc")) {
                if (nargs != 1) return null;
                return args[0];
            }
            for (args[1..nargs]) |a| if (a.is_len != args[0].is_len) return null;
            if (eqCiSlice(word, "clamp")) {
                if (nargs != 3) return null;
                var all_leaf = true;
                for (args[0..nargs]) |a| if (calcIsTree(a)) { all_leaf = false; };
                if (all_leaf) {
                    var comparable = !args[0].is_len;
                    if (!comparable) {
                        var all_px = true;
                        var all_pct = true;
                        for (args[0..nargs]) |a| {
                            if (a.pct != 0) all_px = false;
                            if (a.px != 0) all_pct = false;
                        }
                        comparable = all_px or all_pct;
                    }
                    if (comparable) {
                        const key = struct {
                            fn f(a: CalcValG) f64 {
                                if (!a.is_len) return a.num;
                                if (a.px == 0 and a.pct != 0) return a.pct;
                                return a.px;
                            }
                        }.f;
                        if (key(args[1]) < key(args[0])) return args[0];
                        if (key(args[1]) > key(args[2])) return args[2];
                        return args[1];
                    }
                }
                return calcCombine3(3, args[0], args[1], args[2]);
            }
            const want_op: c_int = if (eqCiSlice(word, "min")) 1 else 2;
            var red: [8]CalcValG = undefined;
            var red_n: usize = 0;
            var have_px = false;
            var have_pct = false;
            var best_px: f64 = 0;
            var best_pct: f64 = 0;
            for (args[0..nargs]) |a| {
                if (!calcIsTree(a) and a.is_len and a.pct == 0) {
                    if (!have_px or (want_op == 1 and a.px < best_px) or (want_op == 2 and a.px > best_px)) best_px = a.px;
                    have_px = true;
                } else if (!calcIsTree(a) and a.is_len and a.px == 0) {
                    if (!have_pct or (want_op == 1 and a.pct < best_pct) or (want_op == 2 and a.pct > best_pct)) best_pct = a.pct;
                    have_pct = true;
                } else {
                    red[red_n] = a;
                    red_n += 1;
                }
            }
            if (have_px) {
                red[red_n] = .{ .px = best_px, .is_len = true };
                red_n += 1;
            }
            if (have_pct) {
                red[red_n] = .{ .pct = best_pct, .is_len = true };
                red_n += 1;
            }
            if (red_n == 0) return null;
            if (red_n == 1) return red[0];
            var all_leaf = true;
            for (red[0..red_n]) |a| if (calcIsTree(a)) { all_leaf = false; };
            if (all_leaf and !args[0].is_len) {
                var best: usize = 0;
                for (1..red_n) |i| {
                    if ((want_op == 1 and red[i].num < red[best].num) or (want_op == 2 and red[i].num > red[best].num)) best = i;
                }
                return red[best];
            }
            var acc = red[0];
            for (red[1..red_n]) |a| {
                acc = calcCombine(want_op, acc, a) orelse return null;
            }
            return acc;
        }
        var kind: c_int = K_PX;
        var value: f64 = 0;
        const save = self.p.*;
        if (!parseUnit(self.p, self.font, &kind, &value)) {
            self.p.* = save;
            return null;
        }
        if (kind == K_FR) return null;
        if (kind == K_PCT) return .{ .pct = value, .is_len = true };
        const had_unit = blk: {
            var q = save;
            var n: f64 = 0;
            _ = parseNumber(&q, &n);
            break :blk q[0] != 0 and (isAlpha(q[0]) or q[0] == '%');
        };
        if (!had_unit) return .{ .num = value, .is_len = false };
        return .{ .px = value, .is_len = true };
    }
};
fn startsCalcG(p: [*]const u8) bool {
    return startsFn(p, "calc") or startsFn(p, "min") or startsFn(p, "max") or startsFn(p, "clamp");
}
fn calcTreeToEx(tree: CalcLengthTree) ?CalcLengthEx {
    if (tree.root >= 0 and tree.root < tree.node_count) {
        const root = tree.nodes[@intCast(tree.root)];
        if (root.op == 0) {
            return .{ .op = 0, .px = .{ root.px, 0, 0 }, .pct = .{ root.pct, 0, 0 } };
        }
        if (root.op == 6) return .{ .op = 4, .px = .{ 0, 0, 0 }, .pct = .{ 0, 0, 0 } };
        if (root.op == 7) return .{ .op = 5, .px = .{ root.px, 0, 0 }, .pct = .{ 0, 0, 0 } };
    }
    const id = calcTreeRegister(tree) orelse return null;
    return .{ .op = 6, .px = .{ @floatFromInt(id), 0, 0 }, .pct = .{ 0, 0, 0 } };
}
fn calcValToEx(v: CalcValG) ?CalcLengthEx {
    if (!calcValBounded(v)) return null;
    if (!calcIsTree(v)) {
        return .{ .op = 0, .px = .{ @floatCast(v.px), 0, 0 }, .pct = .{ @floatCast(v.pct), 0, 0 } };
    }
    const root = v.nodes[@intCast(v.root)];
    if (root.op == 1 or root.op == 2) {
        var leaf_px: [8]f64 = undefined;
        var leaf_pct: [8]f64 = undefined;
        var count: usize = 0;
        if (calcCollectLeaves(&v, v.root, root.op, &leaf_px, &leaf_pct, &count, 0) and count >= 1 and count <= 3) {
            var ex = CalcLengthEx{ .op = root.op, .px = .{ 0, 0, 0 }, .pct = .{ 0, 0, 0 } };
            for (0..count) |i| {
                ex.px[i] = @floatCast(leaf_px[i]);
                ex.pct[i] = @floatCast(leaf_pct[i]);
            }
            if (count == 1) {
                ex.op = 0;
            } else if (count == 2) {
                ex.px[2] = ex.px[1];
                ex.pct[2] = ex.pct[1];
            }
            return ex;
        }
    }
    if (root.op == 3) {
        var flat = true;
        var ex = CalcLengthEx{ .op = 3, .px = .{ 0, 0, 0 }, .pct = .{ 0, 0, 0 } };
        for (0..3) |i| {
            const child = root.child[i];
            if (child < 0 or child >= @as(i32, @intCast(v.nnodes)) or v.nodes[@intCast(child)].op != 0) {
                flat = false;
                break;
            }
            ex.px[i] = @floatCast(v.nodes[@intCast(child)].px);
            ex.pct[i] = @floatCast(v.nodes[@intCast(child)].pct);
        }
        if (flat) return ex;
    }
    const tree = calcValToTree(v) orelse return null;
    return calcTreeToEx(tree);
}
fn calcExResolve(ex: CalcLengthEx, container: f64) ?f64 {
    const v = calcExResolveInner(ex, container) orelse return null;
    if (v != v or v > 1.0e15 or v < -1.0e15) return null;
    return v;
}
fn calcExResolveInner(ex: CalcLengthEx, container: f64) ?f64 {
    if (ex.op == 4 or ex.op == 5 or ex.op == 7 or ex.op == 8) return null;
    if (ex.op == 9) {
        if (ex.pct[0] != 0 and container <= 0) return null;
        return ex.px[0] + if (container > 0) ex.pct[0] * container / 100.0 else 0;
    }
    if (ex.op == 6) {
        const tree = calcTreeById(ex.px[0]) orelse return null;
        return calcTreeResolve(tree, container);
    }
    if (ex.op == 0) {
        if (ex.pct[0] != 0 and container <= 0) return null;
        return ex.px[0] + if (container > 0) ex.pct[0] * container / 100.0 else 0;
    }
    var vals: [3]f64 = undefined;
    for (0..3) |i| {
        if (ex.pct[i] != 0 and container <= 0) return null;
        vals[i] = ex.px[i] + if (container > 0) ex.pct[i] * container / 100.0 else 0;
    }
    if (ex.op == 3) {
        if (vals[1] < vals[0]) return vals[0];
        if (vals[1] > vals[2]) return vals[2];
        return vals[1];
    }
    if (ex.op == 1) return @min(vals[0], @min(vals[1], vals[2]));
    if (ex.op == 2) return @max(vals[0], @max(vals[1], vals[2]));
    return null;
}
fn parseCalcArgEx(p: *[*]const u8, font: f64, container: f64, out: *CalcLengthEx) bool {
    var parser = CalcParserG{ .p = p, .font = font, .container = container };
    const v = parser.parseExpr() orelse return false;
    if (!v.is_len) {
        if (v.num != 0) return false;
        out.* = .{ .op = 0, .px = .{ 0, 0, 0 }, .pct = .{ 0, 0, 0 } };
        return true;
    }
    out.* = calcValToEx(v) orelse return false;
    return true;
}
fn parseCalcArg(p: *[*]const u8, font: f64, container: f64, kind: *c_int, value: *f64) bool {
    var parser = CalcParserG{ .p = p, .font = font, .container = container };
    const v = parser.parseExpr() orelse return false;
    return calcToKind(v, container, kind, value);
}
fn skipParens(p: *[*]const u8) bool {
    if (p.*[0] != '(') return false;
    var depth: i32 = 0;
    while (p.*[0] != 0) {
        if (p.*[0] == '(') depth += 1;
        if (p.*[0] == ')') { depth -= 1; p.* += 1; if (depth == 0) return true; continue; }
        p.* += 1;
    }
    return false;
}
fn parseMinMaxArgEx(p: *[*]const u8, font: f64, container: f64, out: *CalcLengthEx) bool {
    skipWs(p);
    if (startsWord(p.*, "auto") or startsWord(p.*, "min-content") or startsWord(p.*, "max-content")) {
        const op: c_int = if (startsWord(p.*, "min-content")) 7 else if (startsWord(p.*, "max-content")) 8 else 4;
        while (isAlpha(p.*[0]) or p.*[0] == '-') p.* += 1;
        out.* = .{ .op = op, .px = .{ 0, 0, 0 }, .pct = .{ 0, 0, 0 } };
        return true;
    }
    if (startsFn(p.*, "fit-content")) {
        p.* += 11;
        if (p.*[0] != '(') return false;
        p.* += 1;
        skipWs(p);
        if (startsCalcG(p.*)) {
            if (!parseCalcArgEx(p, font, container, out)) return false;
        } else {
            var kind: c_int = K_PX;
            var value: f64 = 0;
            if (!parseUnit(p, font, &kind, &value)) return false;
            if (kind == K_FR) return false;
            out.* = .{ .op = 0, .px = .{ @floatCast(if (kind == K_PCT) 0 else value), 0, 0 }, .pct = .{ @floatCast(if (kind == K_PCT) value else 0), 0, 0 } };
        }
        if (out.op == 5) return false;
        if (out.op == 0) {
            out.op = 9;
        } else if (calcExResolve(out.*, container)) |limit| {
            out.* = .{ .op = 9, .px = .{ @floatCast(limit), 0, 0 }, .pct = .{ 0, 0, 0 } };
        } else {
            return false;
        }
        skipWs(p);
        if (p.*[0] != ')') return false;
        p.* += 1;
        return true;
    }
    if (startsCalcG(p.*)) return parseCalcArgEx(p, font, container, out);
    var kind: c_int = K_PX;
    var value: f64 = 0;
    if (!parseUnit(p, font, &kind, &value)) return false;
    if (kind == K_FR) {
        out.* = .{ .op = 5, .px = .{ @floatCast(value), 0, 0 }, .pct = .{ 0, 0, 0 } };
        return true;
    }
    out.* = .{ .op = 0, .px = .{ @floatCast(if (kind == K_PCT) 0 else value), 0, 0 }, .pct = .{ @floatCast(if (kind == K_PCT) value else 0), 0, 0 } };
    return true;
}
fn defaultCalcEx() CalcLengthEx { return .{ .op = 4, .px = .{ 0, 0, 0 }, .pct = .{ 0, 0, 0 } }; }
fn defaultTrack() Track { return .{ .kind = K_AUTO, .value = 0, .min_kind = K_AUTO, .min_value = 0, .max_kind = K_AUTO, .max_value = 0 }; }
fn defaultTrackEx() TrackEx { return .{ .kind = K_AUTO, .value = defaultCalcEx(), .min_value = defaultCalcEx(), .max_value = defaultCalcEx() }; }
fn parseOneTrackEx(p: *[*]const u8, font: f64, container: f64, out: *TrackEx) bool {
    if (!skipLineNames(p)) return false;
    skipWs(p);
    out.* = defaultTrackEx();
    if (startsFn(p.*, "minmax")) {
        p.* += 6;
        if (p.*[0] != '(') return false;
        p.* += 1;
        var mn = defaultCalcEx();
        var mx = defaultCalcEx();
        if (!parseMinMaxArgEx(p, font, container, &mn)) return false;
        skipWs(p);
        if (p.*[0] != ',') return false;
        p.* += 1;
        if (!parseMinMaxArgEx(p, font, container, &mx)) return false;
        skipWs(p);
        if (p.*[0] != ')') return false;
        p.* += 1;
        if (mn.op == 5) mn = .{ .op = 0, .px = .{ 0, 0, 0 }, .pct = .{ 0, 0, 0 } };
        out.kind = K_MINMAX;
        out.min_value = mn;
        out.max_value = mx;
        return true;
    }
    if (startsWord(p.*, "auto") or startsWord(p.*, "min-content") or startsWord(p.*, "max-content")) {
        out.kind = if (startsWord(p.*, "min-content")) K_MIN_CONTENT else if (startsWord(p.*, "max-content")) K_MAX_CONTENT else K_AUTO;
        while (isAlpha(p.*[0]) or p.*[0] == '-') p.* += 1;
        return true;
    }
    if (startsFn(p.*, "fit-content")) {
        p.* += 11;
        if (p.*[0] != '(') return false;
        p.* += 1;
        var inner = defaultCalcEx();
        skipWs(p);
        if (startsCalcG(p.*)) {
            if (!parseCalcArgEx(p, font, container, &inner)) return false;
        } else {
            var kind: c_int = K_PX;
            var value: f64 = 0;
            if (!parseUnit(p, font, &kind, &value)) return false;
            if (kind == K_FR) return false;
            inner = .{ .op = 0, .px = .{ @floatCast(if (kind == K_PCT) 0 else value), 0, 0 }, .pct = .{ @floatCast(if (kind == K_PCT) value else 0), 0, 0 } };
        }
        skipWs(p);
        if (p.*[0] != ')') return false;
        p.* += 1;
        out.kind = K_FIT_CONTENT;
        out.value = if (inner.op == 0) .{ .op = 9, .px = inner.px, .pct = inner.pct } else inner;
        out.min_value = .{ .op = 7, .px = .{ 0, 0, 0 }, .pct = .{ 0, 0, 0 } };
        out.max_value = out.value;
        return true;
    }
    if (startsCalcG(p.*)) {
        var ex = defaultCalcEx();
        if (!parseCalcArgEx(p, font, container, &ex)) return false;
        out.kind = if (ex.op == 0 and ex.pct[0] == 0) K_PX else if (ex.op == 0 and ex.px[0] == 0) K_PCT else K_CALC;
        out.value = ex;
        return true;
    }
    var kind: c_int = K_PX;
    var value: f64 = 0;
    if (!parseUnit(p, font, &kind, &value)) return false;
    out.kind = kind;
    if (kind == K_FR) {
        out.value = .{ .op = 5, .px = .{ @floatCast(value), 0, 0 }, .pct = .{ 0, 0, 0 } };
    } else {
        out.value = .{ .op = 0, .px = .{ @floatCast(if (kind == K_PCT) 0 else value), 0, 0 }, .pct = .{ @floatCast(if (kind == K_PCT) value else 0), 0, 0 } };
    }
    return true;
}
fn calcExToKindValue(ex: CalcLengthEx, container: f64, kind: *c_int, value: *f32, pct_storage: ?*f32) bool {
    if (ex.op == 4 or ex.op == 7 or ex.op == 8) {
        kind.* = if (ex.op == 7) K_MIN_CONTENT else if (ex.op == 8) K_MAX_CONTENT else K_AUTO;
        value.* = 0;
        return true;
    }
    if (ex.op == 9) {
        if (ex.pct[0] == 0) {
            kind.* = K_FIT_CONTENT;
            value.* = ex.px[0];
            return true;
        }
        if (ex.px[0] == 0) {
            kind.* = K_FIT_CONTENT;
            value.* = -ex.pct[0];
            return true;
        }
        if (container > 0) {
            kind.* = K_FIT_CONTENT;
            value.* = @floatCast(ex.px[0] + ex.pct[0] * container / 100.0);
            return true;
        }
        if (pct_storage) |storage| {
            kind.* = K_FIT_CONTENT;
            value.* = ex.px[0];
            storage.* = ex.pct[0];
            return true;
        }
        return false;
    }
    if (ex.op == 5) {
        kind.* = K_FR;
        value.* = ex.px[0];
        return true;
    }
    if (ex.op == 0) {
        if (ex.pct[0] == 0) {
            kind.* = K_PX;
            value.* = ex.px[0];
            return true;
        }
        if (ex.px[0] == 0) {
            kind.* = K_PCT;
            value.* = ex.pct[0];
            return true;
        }
        if (container > 0) {
            kind.* = K_PX;
            value.* = @floatCast(ex.px[0] + ex.pct[0] * container / 100.0);
            return true;
        }
        if (pct_storage) |storage| {
            kind.* = K_CALC;
            value.* = ex.px[0];
            storage.* = ex.pct[0];
            return true;
        }
        const tree = calcTreeLeaf(ex.px[0], ex.pct[0]);
        const id = calcTreeRegister(tree) orelse return false;
        kind.* = K_EXPR;
        value.* = @floatFromInt(id);
        return true;
    }
    if (container > 0) {
        const r = calcExResolve(ex, container) orelse return false;
        kind.* = K_PX;
        value.* = @floatCast(r);
        return true;
    }
    if (calcExResolve(ex, -1)) |r| {
        kind.* = K_PX;
        value.* = @floatCast(r);
        return true;
    }
    const tree = calcExToTree(ex) orelse return false;
    const id = calcTreeRegister(tree) orelse return false;
    kind.* = K_EXPR;
    value.* = @floatFromInt(id);
    return true;
}
fn trackExToTrack(ex_in: TrackEx, container: f64, out: *Track) bool {
    var ex = ex_in;
    var auto_fit: c_int = 0;
    if (ex.kind >= 100) {
        auto_fit = 100;
        ex.kind -= 100;
    }
    out.* = defaultTrack();
    if (ex.kind == K_MINMAX) {
        const min_mixed = ex.min_value.op == 0 and ex.min_value.px[0] != 0 and ex.min_value.pct[0] != 0 and container <= 0;
        const max_mixed = ex.max_value.op == 0 and ex.max_value.px[0] != 0 and ex.max_value.pct[0] != 0 and container <= 0;
        var pct_storage: f32 = 0;
        const min_storage: ?*f32 = if (min_mixed and !max_mixed) &pct_storage else null;
        const max_storage: ?*f32 = if (max_mixed and !min_mixed) &pct_storage else null;
        if (!calcExToKindValue(ex.min_value, container, &out.min_kind, &out.min_value, min_storage)) return false;
        if (!calcExToKindValue(ex.max_value, container, &out.max_kind, &out.max_value, max_storage)) return false;
        out.kind = K_MINMAX + auto_fit;
        out.value = pct_storage;
        return true;
    }
    if (ex.kind == K_AUTO or ex.kind == K_MIN_CONTENT or ex.kind == K_MAX_CONTENT) {
        out.kind = ex.kind + auto_fit;
        return true;
    }
    if (ex.kind == K_FIT_CONTENT) {
        var pct_storage: f32 = 0;
        if (!calcExToKindValue(ex.value, container, &out.kind, &out.value, &pct_storage)) return false;
        if (out.kind != K_FIT_CONTENT) return false;
        out.min_kind = K_MIN_CONTENT;
        out.min_value = 0;
        out.max_kind = K_FIT_CONTENT;
        out.max_value = pct_storage;
        out.kind += auto_fit;
        return true;
    }
    var pct_storage: f32 = 0;
    const mixed = ex.value.op == 0 and ex.value.px[0] != 0 and ex.value.pct[0] != 0 and container <= 0;
    if (!calcExToKindValue(ex.value, container, &out.kind, &out.value, if (mixed) &pct_storage else null)) return false;
    if (out.kind == K_CALC) {
        out.min_kind = K_PCT;
        out.min_value = pct_storage;
    }
    out.kind += auto_fit;
    return true;
}
fn parseOneTrack(p: *[*]const u8, font: f64, container: f64, out: *Track) bool {
    var ex = defaultTrackEx();
    if (!parseOneTrackEx(p, font, container, &ex)) return false;
    return trackExToTrack(ex, container, out);
}
const TrackMeasure = struct { other_sum: f64 = 0, other_n: usize = 0, inner_sum: f64 = 0, inner_n: usize = 0, auto_count: usize = 0 };
fn trackCountingSize(t: Track, container: f64) f64 {
    var tt = t;
    if (tt.kind >= 100) tt.kind -= 100;
    if (tt.kind == K_PX) return @max(0, tt.value);
    if (tt.kind == K_PCT) return if (container > 0) @max(0, container * tt.value / 100.0) else 0;
    if (tt.kind == K_CALC) return if (container > 0) @max(0, tt.value + container * tt.min_value / 100.0) else @max(0, tt.value);
    if (tt.kind == K_EXPR) {
        if (calcTreeById(tt.value)) |tree| {
            if (calcTreeResolve(tree, container)) |v| return finiteSize(v);
        }
        return 0;
    }
    if (tt.kind == K_FIT_CONTENT) {
        if (tt.value < 0) return if (container > 0) @max(0, container * (-@as(f64, tt.value)) / 100.0) else 0;
        return @max(0, tt.value);
    }
    if (tt.kind == K_MINMAX) {
        if (tt.max_kind == K_EXPR) {
            if (calcTreeById(tt.max_value)) |tree| {
                if (calcTreeResolve(tree, container)) |v| return finiteSize(v);
            }
        }
        if (tt.min_kind == K_EXPR) {
            if (calcTreeById(tt.min_value)) |tree| {
                if (calcTreeResolve(tree, container)) |v| return finiteSize(v);
            }
        }
        if (tt.max_kind == K_PX) return @max(0, tt.max_value);
        if (tt.max_kind == K_PCT and container > 0) return @max(0, container * tt.max_value / 100.0);
        if (tt.max_kind == K_CALC and container > 0) return @max(0, tt.max_value + container * tt.value / 100.0);
        if (tt.min_kind == K_PX) return @max(0, tt.min_value);
        if (tt.min_kind == K_PCT and container > 0) return @max(0, container * tt.min_value / 100.0);
        if (tt.min_kind == K_CALC and container > 0) return @max(0, tt.min_value + container * tt.value / 100.0);
        return 0;
    }
    return 0;
}
fn trackExCountingSize(t: TrackEx, container: f64) f64 {
    var tt = t;
    if (tt.kind >= 100) tt.kind -= 100;
    if (tt.kind == K_MINMAX) {
        if (calcExResolve(tt.max_value, container)) |v| return @max(0, v);
        if (calcExResolve(tt.min_value, container)) |v| return @max(0, v);
        return 0;
    }
    if (calcExResolve(tt.value, container)) |v| return @max(0, v);
    return 0;
}
fn parseTracksImpl(s: [*:0]const u8, font_in: f32, container: f64, gap: f64, out: ?[*]Track, cap: usize, out_len: ?*usize) c_int {
    return parseTracksCached(s, font_in, container, gap, out, cap, out_len);
}
var g_grid_viewport_w: f64 = 0;
var g_grid_viewport_h: f64 = 0;
export fn if_grid_set_viewport(w: f32, h: f32) callconv(.c) void {
    g_grid_viewport_w = if (w >= 0 and w < 1.0e9) w else 0;
    g_grid_viewport_h = if (h >= 0 and h < 1.0e9) h else 0;
}
const TrackCacheEntry = struct { text: ?[*:0]u8 = null, font: f32 = 0, container: f64 = 0, gap: f64 = 0, vw: f64 = 0, vh: f64 = 0, n: usize = 0, tracks: [32]Track = undefined, valid: bool = false };
var track_cache: [256]TrackCacheEntry = @splat(.{});
var track_cache_hits: u64 = 0;
fn parseTracksCached(s: [*:0]const u8, font_in: f32, container: f64, gap: f64, out: ?[*]Track, cap: usize, out_len: ?*usize) c_int {
    const len_ptr = out_len orelse return abi.ERR_INVALID;
    const text_len = c.strlen(s);
    if (text_len <= 1024 and font_in == font_in and container == container and gap == gap) {
        var hash: u64 = 1469598103934665603;
        for (0..text_len) |i| { hash ^= s[i]; hash *%= 1099511628211; }
        hash ^= @as(u64, @bitCast(@as(f64, font_in))) *% 1099511628211;
        hash ^= @as(u64, @bitCast(container)) *% 1099511628211;
        hash ^= @as(u64, @bitCast(gap)) *% 1099511628211;
        hash ^= @as(u64, @bitCast(g_grid_viewport_w)) *% 1099511628211;
        hash ^= @as(u64, @bitCast(g_grid_viewport_h)) *% 1099511628211;
        var slot = &track_cache[@intCast(hash % track_cache.len)];
        for (0..4) |probe| {
            const cand = &track_cache[@intCast((hash + probe) % track_cache.len)];
            if (!cand.valid) { slot = cand; break; }
            if (cand.font == font_in and cand.container == container and cand.gap == gap and cand.vw == g_grid_viewport_w and cand.vh == g_grid_viewport_h and cand.text != null and c.strcmp(cand.text.?, s) == 0) { slot = cand; break; }
        }
        if (slot.valid and slot.font == font_in and slot.container == container and slot.gap == gap and slot.vw == g_grid_viewport_w and slot.vh == g_grid_viewport_h and slot.text != null and c.strcmp(slot.text.?, s) == 0) {
            if (out) |o| {
                if (slot.n > cap) { len_ptr.* = 0; return abi.ERR_INVALID; }
                for (0..slot.n) |i| o[i] = slot.tracks[i];
            }
            len_ptr.* = slot.n;
            track_cache_hits += 1;
            return abi.OK;
        }
        var tmp: [32]Track = undefined;
        var n: usize = 0;
        const rc = parseTracksInner(s, font_in, container, gap, &tmp, tmp.len, &n, -1, null);
        if (rc == abi.OK) {
            if (out) |o| {
                if (n > cap) { len_ptr.* = 0; return abi.ERR_INVALID; }
                for (0..n) |i| o[i] = tmp[i];
            }
            len_ptr.* = n;
            const raw = c.malloc(text_len + 1);
            if (raw) |r| {
                const dup: [*:0]u8 = @ptrCast(r);
                _ = c.memcpy(dup, s, text_len + 1);
                if (slot.text) |old| c.free(@ptrCast(old));
                slot.* = .{ .text = dup, .font = font_in, .container = container, .gap = gap, .vw = g_grid_viewport_w, .vh = g_grid_viewport_h, .n = n, .valid = true };
                for (0..n) |i| slot.tracks[i] = tmp[i];
            }
            return abi.OK;
        }
        if (rc != abi.ERR_INVALID) return rc;
    }
    return parseTracksInner(s, font_in, container, gap, out, cap, out_len, -1, null);
}
fn parseTracksInner(s: [*:0]const u8, font_in: f32, container: f64, gap: f64, out: ?[*]Track, cap: usize, out_len: ?*usize, forced_reps: i64, measure: ?*TrackMeasure) c_int {
    const len_ptr = out_len orelse return abi.ERR_INVALID;
    len_ptr.* = 0;
    const font: f64 = if (font_in > 0 and font_in < 100000) font_in else 16;
    var p: [*]const u8 = s;
    skipWs(&p);
    if (p[0] == 0) return abi.OK;
    if (startsWord(p, "none")) {
        p += 4;
        skipWs(&p);
        if (p[0] != 0) return abi.ERR_PARSE;
        return abi.OK;
    }
    var n: usize = 0;
    while (true) {
        if (n > 10000) return abi.ERR_INVALID;
        if (!skipLineNames(&p)) return abi.ERR_PARSE;
        if (p[0] == 0) break;
        if (startsFn(p, "repeat")) {
            p += 6;
            if (p[0] != '(') return abi.ERR_PARSE;
            p += 1;
            skipWs(&p);
            var count: usize = 0;
            var auto_fill = false;
            var auto_fit = false;
            if (startsWord(p, "auto-fill") or startsWord(p, "auto-fit")) {
                auto_fill = true;
                auto_fit = startsWord(p, "auto-fit");
                while (isAlpha(p[0]) or p[0] == '-') p += 1;
            } else {
                var num: f64 = 0;
                if (!parseNumber(&p, &num)) return abi.ERR_PARSE;
                if (num < 1 or num > 10000 or num != floor(num)) return abi.ERR_PARSE;
                count = @intFromFloat(num);
            }
            skipWs(&p);
            if (p[0] != ',') return abi.ERR_PARSE;
            p += 1;
            var inner: [64]Track = undefined;
            var inner_n: usize = 0;
            while (true) {
                if (!skipLineNames(&p)) return abi.ERR_PARSE;
                if (p[0] == ')') { p += 1; break; }
                if (p[0] == 0) return abi.ERR_PARSE;
                if (startsFn(p, "repeat")) return abi.ERR_PARSE;
                if (inner_n >= 64) return abi.ERR_INVALID;
                if (!parseOneTrack(&p, font, container, &inner[inner_n])) return abi.ERR_PARSE;
                inner_n += 1;
            }
            if (inner_n == 0) return abi.ERR_PARSE;
            if (auto_fill) {
                var sum: f64 = 0;
                for (inner[0..inner_n]) |t| sum += trackCountingSize(t, container);
                if (measure) |m| {
                    m.auto_count += 1;
                    m.inner_sum = sum;
                    m.inner_n = inner_n;
                    count = 0;
                } else if (forced_reps >= 0) {
                    count = @intCast(forced_reps);
                } else {
                    if (!(container > 0)) return abi.ERR_UNSUPPORTED;
                    var m = TrackMeasure{};
                    var measure_len: usize = 0;
                    const mrc = parseTracksInner(s, font_in, container, gap, null, 0, &measure_len, -1, &m);
                    if (mrc != abi.OK) return mrc;
                    if (m.auto_count > 1) return abi.ERR_PARSE;
                    if (!(sum > 0)) {
                        count = 1;
                    } else {
                        const denom = sum + gap * @as(f64, @floatFromInt(inner_n));
                        const budget = container - m.other_sum - gap * @as(f64, @floatFromInt(m.other_n)) + gap;
                        var cnt = floor(budget / denom);
                        if (!(cnt >= 1)) cnt = 1;
                        if (cnt > 10000) cnt = 10000;
                        count = @intFromFloat(cnt);
                    }
                    return parseTracksInner(s, font_in, container, gap, out, cap, out_len, @intCast(count), null);
                }
            }
            if (count > (10000 -| n) / inner_n) return abi.ERR_INVALID;
            if (measure) |m| {
                if (!auto_fill) {
                    for (inner[0..inner_n]) |t| m.other_sum += trackCountingSize(t, container) * @as(f64, @floatFromInt(count));
                    m.other_n += inner_n * count;
                }
            }
            var r: usize = 0;
            while (r < count) : (r += 1) {
                for (inner[0..inner_n]) |t0| {
                    var t = t0;
                    if (auto_fit) t.kind += 100;
                    if (out) |o| {
                        if (n >= cap) return abi.ERR_INVALID;
                        o[n] = t;
                    }
                    n += 1;
                }
            }
            continue;
        }
        var t: Track = defaultTrack();
        if (!parseOneTrack(&p, font, container, &t)) return abi.ERR_PARSE;
        if (measure) |m| {
            m.other_sum += trackCountingSize(t, container);
            m.other_n += 1;
        }
        if (out) |o| {
            if (n >= cap) return abi.ERR_INVALID;
            o[n] = t;
        }
        n += 1;
    }
    len_ptr.* = n;
    return abi.OK;
}
export fn if_grid_parse_tracks(s: ?[*:0]const u8, font_size: f32, out: ?[*]Track, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    return parseTracksImpl(text, font_size, -1, 0, out, cap, out_len);
}
export fn if_grid_parse_tracks_for(s: ?[*:0]const u8, font_size: f32, container: f32, gap: f32, out: ?[*]Track, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    return parseTracksImpl(text, font_size, container, if (gap > 0) gap else 0, out, cap, out_len);
}
const Side = struct { kind: c_int, value: i32 };
fn parseSide(s: []const u8, out: *Side) bool {
    var buf: [128]u8 = undefined;
    if (s.len >= buf.len) return false;
    @memcpy(buf[0..s.len], s);
    buf[s.len] = 0;
    var p: [*]const u8 = &buf;
    skipWs(&p);
    out.* = .{ .kind = 0, .value = 0 };
    if (p[0] == 0) return false;
    if (startsWord(p, "auto")) {
        p += 4;
        skipWs(&p);
        return p[0] == 0;
    }
    if (startsWord(p, "span")) {
        p += 4;
        var num: f64 = 0;
        if (!parseNumber(&p, &num)) return false;
        skipWs(&p);
        if (p[0] != 0) return false;
        if (num < 1 or num > 10000 or num != floor(num)) return false;
        out.kind = 2;
        out.value = @intFromFloat(num);
        return true;
    }
    var num: f64 = 0;
    if (!parseNumber(&p, &num)) return false;
    if (num == 0 or num != floor(num) or num > 10000 or num < -10000) return false;
    skipWs(&p);
    if (startsWord(p, "span")) {
        p += 4;
        var sn: f64 = 0;
        if (!parseNumber(&p, &sn)) return false;
        if (sn < 1 or sn > 10000 or sn != floor(sn)) return false;
        skipWs(&p);
        if (p[0] != 0) return false;
        out.kind = 3;
        out.value = @intFromFloat(num);
        return true;
    }
    if (p[0] != 0) return false;
    out.kind = 1;
    out.value = @intFromFloat(num);
    return true;
}
fn trimSlice(s: []const u8) []const u8 {
    var a: usize = 0;
    var b: usize = s.len;
    while (a < b and isSpace(s[a])) a += 1;
    while (b > a and isSpace(s[b - 1])) b -= 1;
    return s[a..b];
}
export fn if_grid_parse_placement(s: ?[*:0]const u8, out_start: ?*c_int, out_span: ?*c_int, out_end: ?*c_int) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    const ps = out_start orelse return abi.ERR_INVALID;
    const pspan = out_span orelse return abi.ERR_INVALID;
    const pend = out_end orelse return abi.ERR_INVALID;
    ps.* = 0;
    pspan.* = 1;
    pend.* = 0;
    const whole = text[0..c.strlen(text)];
    var slash: ?usize = null;
    for (whole, 0..) |ch, i| if (ch == '/') { slash = i; break; };
    var a: Side = .{ .kind = 0, .value = 0 };
    if (!parseSide(trimSlice(if (slash) |i| whole[0..i] else whole), &a)) return abi.ERR_PARSE;
    if (slash == null) {
        if (a.kind == 1 or a.kind == 3) ps.* = a.value;
        if (a.kind == 2) pspan.* = a.value;
        return abi.OK;
    }
    var b: Side = .{ .kind = 0, .value = 0 };
    if (!parseSide(trimSlice(whole[slash.? + 1 ..]), &b)) return abi.ERR_PARSE;
    if (a.kind == 1 or a.kind == 3) ps.* = a.value;
    if (a.kind == 2) pspan.* = a.value;
    if (b.kind == 2) {
        if (a.kind == 2) return abi.ERR_PARSE;
        pspan.* = b.value;
    } else if (b.kind == 1 or b.kind == 3) {
        pend.* = b.value;
        if ((a.kind == 1 or a.kind == 3) and ((a.value > 0 and b.value > 0) or (a.value < 0 and b.value < 0))) {
            const d = b.value - a.value;
            pspan.* = if (d > 0) d else 1;
            pend.* = 0;
        }
    }
    return abi.OK;
}
export fn if_grid_parse_area(s: ?[*:0]const u8, row_start: ?*c_int, col_start: ?*c_int, row_span: ?*c_int, col_span: ?*c_int) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    const prs = row_start orelse return abi.ERR_INVALID;
    const pcs = col_start orelse return abi.ERR_INVALID;
    const prspan = row_span orelse return abi.ERR_INVALID;
    const pcspan = col_span orelse return abi.ERR_INVALID;
    prs.* = 0;
    pcs.* = 0;
    prspan.* = 1;
    pcspan.* = 1;
    const whole = text[0..c.strlen(text)];
    var parts: [4][]const u8 = undefined;
    var n: usize = 0;
    var start: usize = 0;
    for (whole, 0..) |ch, i| {
        if (ch == '/') {
            if (n >= 4) return abi.ERR_PARSE;
            parts[n] = trimSlice(whole[start..i]);
            n += 1;
            start = i + 1;
        }
    }
    if (n >= 4) return abi.ERR_PARSE;
    parts[n] = trimSlice(whole[start..]);
    n += 1;
    var sides: [4]Side = .{ .{ .kind = 0, .value = 0 }, .{ .kind = 0, .value = 0 }, .{ .kind = 0, .value = 0 }, .{ .kind = 0, .value = 0 } };
    for (0..n) |i| if (!parseSide(parts[i], &sides[i])) return abi.ERR_PARSE;
    if (sides[0].kind == 1) prs.* = sides[0].value;
    if (sides[0].kind == 2) prspan.* = sides[0].value;
    if (n > 1) {
        if (sides[1].kind == 1) pcs.* = sides[1].value;
        if (sides[1].kind == 2) pcspan.* = sides[1].value;
    }
    if (n > 2) {
        if (sides[2].kind == 2) prspan.* = sides[2].value;
        if (sides[2].kind == 1 and prs.* != 0 and ((prs.* > 0 and sides[2].value > 0) or (prs.* < 0 and sides[2].value < 0))) {
            const d = sides[2].value - prs.*;
            prspan.* = if (d > 0) d else 1;
        }
    }
    if (n > 3) {
        if (sides[3].kind == 2) pcspan.* = sides[3].value;
        if (sides[3].kind == 1 and pcs.* != 0 and ((pcs.* > 0 and sides[3].value > 0) or (pcs.* < 0 and sides[3].value < 0))) {
            const d = sides[3].value - pcs.*;
            pcspan.* = if (d > 0) d else 1;
        }
    }
    return abi.OK;
}
fn calcResolveBasis(v: CalcValG, basis: f64) f64 {
    if (basis > 0) {
        if (calcResolve(v, basis)) |r| return r;
        return 0;
    }
    var w = v;
    w.pct = 0;
    for (0..w.nnodes) |i| w.nodes[i].pct = 0;
    if (calcResolve(w, 1)) |r| return r;
    return 0;
}
export fn if_grid_parse_gap(s: ?[*:0]const u8, font_size: f32, basis_x: f32, basis_y: f32, out_row: ?*f32, out_col: ?*f32) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    const pr = out_row orelse return abi.ERR_INVALID;
    const pc = out_col orelse return abi.ERR_INVALID;
    const font: f64 = if (font_size > 0 and font_size < 100000) font_size else 16;
    var p: [*]const u8 = text;
    skipWs(&p);
    if (startsWord(p, "normal")) { pr.* = 0; pc.* = 0; return abi.OK; }
    var vals: [2]CalcValG = .{ .{}, .{} };
    var n: usize = 0;
    while (true) {
        skipWs(&p);
        if (p[0] == 0) break;
        if (n >= 2) return abi.ERR_PARSE;
        if (startsCalcG(p)) {
            var parser = CalcParserG{ .p = &p, .font = font, .container = -1 };
            vals[n] = parser.parseExpr() orelse return abi.ERR_PARSE;
            if (!vals[n].is_len and vals[n].num != 0) return abi.ERR_PARSE;
        } else {
            var kind: c_int = K_PX;
            var value: f64 = 0;
            if (!parseUnit(&p, font, &kind, &value)) return abi.ERR_PARSE;
            if (kind == K_FR) return abi.ERR_PARSE;
            if (kind == K_PCT) {
                vals[n] = .{ .pct = value, .is_len = true };
            } else {
                vals[n] = .{ .px = value, .is_len = true };
            }
        }
        n += 1;
    }
    if (n == 0) return abi.ERR_PARSE;
    const resolve = struct {
        fn f(v: CalcValG, basis: f32) f32 {
            const r = calcResolveBasis(v, basis);
            return @floatCast(if (r < 0) 0 else r);
        }
    }.f;
    if (n == 1) {
        pr.* = resolve(vals[0], basis_y);
        pc.* = resolve(vals[0], basis_x);
    } else {
        pr.* = resolve(vals[0], basis_y);
        pc.* = resolve(vals[1], basis_x);
    }
    return abi.OK;
}
export fn if_grid_parse_align(s: ?[*:0]const u8, out_align: ?*c_int) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    const out = out_align orelse return abi.ERR_INVALID;
    const whole = trimSlice(text[0..c.strlen(text)]);
    var buf: [64]u8 = undefined;
    if (whole.len >= buf.len) return abi.ERR_PARSE;
    for (whole, 0..) |ch, i| buf[i] = lowerCh(ch);
    var t: []const u8 = buf[0..whole.len];
    var overflow_flag: c_int = 0;
    if (t.len > 5 and eqCiSlice(t[0..4], "safe") and isSpace(t[4])) {
        overflow_flag = AL_SAFE;
        t = trimSlice(t[5..]);
    } else if (t.len > 7 and eqCiSlice(t[0..6], "unsafe") and isSpace(t[6])) {
        overflow_flag = AL_UNSAFE;
        t = trimSlice(t[7..]);
    }
    const table = [_]struct { name: []const u8, v: c_int }{
        .{ .name = "start", .v = 0 }, .{ .name = "flex-start", .v = 0 }, .{ .name = "self-start", .v = 0 }, .{ .name = "left", .v = 0 },
        .{ .name = "center", .v = 1 },
        .{ .name = "end", .v = 2 }, .{ .name = "flex-end", .v = 2 }, .{ .name = "self-end", .v = 2 }, .{ .name = "right", .v = 2 },
        .{ .name = "stretch", .v = 3 }, .{ .name = "normal", .v = 3 },
        .{ .name = "space-between", .v = 4 }, .{ .name = "space-around", .v = 5 }, .{ .name = "space-evenly", .v = 6 },
        .{ .name = "baseline", .v = 7 }, .{ .name = "first baseline", .v = 7 }, .{ .name = "last baseline", .v = 8 },
    };
    for (table) |e| if (eqCiSlice(t, e.name)) {
        if (overflow_flag != 0 and e.v != AL_START and e.v != AL_CENTER and e.v != AL_END) return abi.ERR_PARSE;
        out.* = e.v | overflow_flag;
        return abi.OK;
    };
    return abi.ERR_PARSE;
}
const Occ = struct {
    cells: ?[*]u8 = null,
    rows: usize = 0,
    cols: usize = 0,
    fn ensure(self: *Occ, need_rows: usize, need_cols: usize) bool {
        if (need_rows <= self.rows and need_cols <= self.cols) return true;
        if (need_rows > 65536 or need_cols > 65536) return false;
        if (need_cols != 0 and need_rows > 16777216 / need_cols) return false;
        var nr = if (self.rows == 0) 8 else self.rows;
        var nc = if (self.cols == 0) 8 else self.cols;
        while (nr < need_rows) nr *= 2;
        while (nc < need_cols) nc *= 2;
        if (nr > 16777216 / nc) {
            nr = @max(need_rows, self.rows);
            nc = @max(need_cols, self.cols);
            if (nc == 0 or nr > 16777216 / nc) return false;
        }
        const raw = c.calloc(nr * nc, 1) orelse return false;
        const cells: [*]u8 = @ptrCast(raw);
        if (self.cells) |old| {
            for (0..self.rows) |r| _ = c.memcpy(cells + r * nc, old + r * self.cols, self.cols);
            c.free(old);
        }
        self.cells = cells;
        self.rows = nr;
        self.cols = nc;
        return true;
    }
    fn fits(self: *Occ, r: usize, col: usize, rs: usize, cs: usize) bool {
        const cells = self.cells orelse return true;
        if (r >= self.rows or col >= self.cols) return true;
        const rend = @min(r +| rs, self.rows);
        const cend = @min(col +| cs, self.cols);
        var i = r;
        while (i < rend) : (i += 1) {
            if (c.memchr(cells + i * self.cols + col, 1, cend - col) != null) return false;
        }
        return true;
    }
    fn mark(self: *Occ, r: usize, col: usize, rs: usize, cs: usize) bool {
        if (!self.ensure(r + rs, col + cs)) return false;
        const cells = self.cells.?;
        for (0..rs) |i| _ = c.memset(cells + (r + i) * self.cols + col, 1, cs);
        return true;
    }
    fn deinit(self: *Occ) void {
        if (self.cells) |cells| c.free(cells);
        self.cells = null;
    }
};
fn clampSpan(v: c_int) usize {
    if (v < 1) return 1;
    if (v > 10000) return 10000;
    return @intCast(v);
}
fn resolveLine(line: c_int, explicit: usize) i64 {
    if (line > 0) return @as(i64, line) - 1;
    const l = @as(i64, @intCast(explicit)) + 1 + @as(i64, line);
    return if (l < 0) 0 else l;
}
fn resolveArg(kind: c_int, value: f64, container: f64, content: f64) f64 {
    return resolveArgMinMax(kind, value, container, content, content, content);
}
fn finiteSize(v: f64) f64 {
    if (!(v > 0)) return 0;
    if (v > 10000000) return 10000000;
    return v;
}
fn satSize(v: f32) f32 {
    if (v != v) return 0;
    if (v > 10000000) return 10000000;
    if (v < -10000000) return -10000000;
    return v;
}
fn satBase(v: f32) f32 {
    if (!(v >= 0)) return -1;
    if (v > 10000000) return 10000000;
    return v;
}
fn satMargin(v: f32) f32 {
    if (v != v) return v;
    return satSize(v);
}
fn satGrow(v: f32, fallback: f32) f32 {
    if (!(v >= 0)) return fallback;
    if (v >= 1000000) return 999999;
    return v;
}
fn resolveArgMinMax(kind: c_int, value: f64, container_in: f64, content_min_in: f64, content_max_in: f64, fallback_in: f64) f64 {
    const container = finiteSize(container_in);
    const content_min = finiteSize(content_min_in);
    const content_max = @max(content_min, finiteSize(content_max_in));
    const fallback = if (fallback_in != fallback_in) 0 else if (fallback_in > 10000000) 10000000 else fallback_in;
    if (kind == K_PX) return finiteSize(value);
    if (kind == K_PCT) return if (container > 0 and value > 0 and value < 1000000) finiteSize(container * value / 100.0) else if (value > 0) fallback else 0;
    if (kind == K_MIN_CONTENT) return content_min;
    if (kind == K_AUTO or kind == K_MAX_CONTENT) return content_max;
    if (kind == K_FIT_CONTENT) {
        const limit = if (value < 0 and value > -1000000) (if (container > 0) container * (-value) / 100.0 else content_max) else finiteSize(value);
        return @min(content_max, @max(content_min, finiteSize(limit)));
    }
    if (kind == K_EXPR) {
        if (calcTreeById(value)) |tree| {
            if (calcTreeResolve(tree, container)) |v| return finiteSize(v);
        }
        return fallback;
    }
    return 0;
}
fn allocF64(n: usize) ?[*]f64 {
    const raw = c.calloc(if (n == 0) 1 else n, @sizeOf(f64)) orelse return null;
    return @ptrCast(@alignCast(raw));
}
fn sizeAxis(tracks: ?[*]const Track, explicit: usize, total: usize, container: f64, gap: f64, pos: [*]const i64, span: [*]const usize, content: [*]const f64, nitems: usize, content_align: c_int, sizes: [*]f64, offsets: [*]f64) bool {
    return sizeAxisEx(tracks, explicit, total, container, gap, pos, span, content, null, null, nitems, content_align, sizes, offsets, null, 0, true);
}
fn sizeAxisEx(tracks: ?[*]const Track, explicit: usize, total: usize, container_in: f64, gap_in: f64, pos: [*]const i64, span: [*]const usize, content: [*]const f64, content_min: ?[*]const f64, content_max: ?[*]const f64, nitems: usize, content_align: c_int, sizes: [*]f64, offsets: [*]f64, implicit: ?[*]const Track, implicit_n: usize, collapse_auto_fit: bool) bool {
    if (total == 0) return true;
    const container = finiteSize(container_in);
    const gap = finiteSize(gap_in);
    const base = allocF64(total) orelse return false;
    defer c.free(base);
    const growth = allocF64(total) orelse return false;
    defer c.free(growth);
    const flex = allocF64(total) orelse return false;
    defer c.free(flex);
    const stretchable = allocF64(total) orelse return false;
    defer c.free(stretchable);
    const contrib = allocF64(total) orelse return false;
    defer c.free(contrib);
    const contrib_min = allocF64(total) orelse return false;
    defer c.free(contrib_min);
    const contrib_max = allocF64(total) orelse return false;
    defer c.free(contrib_max);
    const collapsed = allocF64(total) orelse return false;
    defer c.free(collapsed);
    for (0..nitems) |i| {
        if (span[i] != 1) continue;
        if (pos[i] < 0) continue;
        const p: usize = @intCast(pos[i]);
        if (p >= total) continue;
        const cv = finiteSize(content[i]);
        if (cv > contrib[p]) contrib[p] = cv;
        const cmin = finiteSize(if (content_min) |cm| cm[i] else content[i]);
        const cmax = @max(cmin, finiteSize(if (content_max) |cm| cm[i] else content[i]));
        if (cmin > contrib_min[p]) contrib_min[p] = cmin;
        if (cmax > contrib_max[p]) contrib_max[p] = cmax;
    }
    var need_occupied = false;
    if (collapse_auto_fit) {
        if (tracks) |tr| for (0..explicit) |ti| {
            if (tr[ti].kind >= 100) need_occupied = true;
        };
        if (implicit_n > 0) {
            if (implicit) |tr| for (0..implicit_n) |ti| {
                if (tr[ti].kind >= 100) need_occupied = true;
            };
        }
    }
    const occupied_diff = allocF64(if (need_occupied) total + 1 else 1) orelse return false;
    defer c.free(occupied_diff);
    if (need_occupied) for (0..nitems) |k| {
        const p0 = @max(@as(i64, 0), pos[k]);
        const p1 = @min(@as(i64, @intCast(total)), pos[k] + @as(i64, @intCast(span[k])));
        if (p1 > p0) {
            occupied_diff[@intCast(p0)] += 1;
            occupied_diff[@intCast(p1)] -= 1;
        }
    };
    if (need_occupied) {
        var occupied_run: f64 = 0;
        for (0..total) |i| {
            occupied_run += occupied_diff[i];
            occupied_diff[i] = occupied_run;
        }
    }
    for (0..total) |i| {
        var t = defaultTrack();
        if (i < explicit) {
            if (tracks) |tr| { t = tr[i]; }
        } else if (implicit_n > 0) {
            if (implicit) |tr| { t = tr[(i - explicit) % implicit_n]; }
        }
        var auto_fit_track = false;
        if (t.kind >= 100) {
            auto_fit_track = true;
            t.kind -= 100;
        }
        if (auto_fit_track and collapse_auto_fit) {
            if (occupied_diff[i] <= 0) collapsed[i] = 1;
        }
        const ct = contrib[i];
        const ct_min = if (content_min != null) contrib_min[i] else ct;
        const ct_max = if (content_max != null) contrib_max[i] else ct;
        growth[i] = 1e30;
        if (t.kind == K_PX) {
            base[i] = @max(0, t.value);
            growth[i] = base[i];
        } else if (t.kind == K_PCT) {
            if (container > 0) {
                base[i] = @max(0, container * t.value / 100.0);
                growth[i] = base[i];
            } else {
                base[i] = ct;
                growth[i] = ct;
                stretchable[i] = 1;
            }
        } else if (t.kind == K_FR) {
            base[i] = ct_min;
            flex[i] = @max(0, t.value);
        } else if (t.kind == K_CALC) {
            if (container > 0) {
                base[i] = @max(0, t.value + container * t.min_value / 100.0);
                growth[i] = base[i];
            } else {
                base[i] = @max(ct, @max(0, t.value));
                growth[i] = base[i];
                stretchable[i] = 1;
            }
        } else if (t.kind == K_EXPR) {
            if (calcTreeById(t.value)) |tree| {
                if (calcTreeResolve(tree, container)) |v| {
                    base[i] = @max(0, v);
                    growth[i] = base[i];
                } else {
                    base[i] = ct;
                    growth[i] = ct;
                    stretchable[i] = 1;
                }
            } else {
                base[i] = ct;
                growth[i] = ct;
                stretchable[i] = 1;
            }
        } else if (t.kind == K_MIN_CONTENT) {
            base[i] = ct_min;
            growth[i] = ct_min;
        } else if (t.kind == K_MAX_CONTENT) {
            base[i] = ct_max;
            growth[i] = ct_max;
        } else if (t.kind == K_FIT_CONTENT) {
            var limit: f64 = 0;
            if (t.max_value != 0 and container > 0) {
                limit = @max(0, t.value + container * t.max_value / 100.0);
            } else if (t.value < 0) {
                limit = if (container > 0) container * (-@as(f64, t.value)) / 100.0 else ct;
            } else {
                limit = @max(0, t.value);
            }
            base[i] = if (content_min != null or content_max != null) @min(ct_max, @max(ct_min, limit)) else @min(ct, limit);
            growth[i] = base[i];
        } else if (t.kind == K_MINMAX) {
            const mn = if (t.min_kind == K_AUTO) ct_min else if (t.min_kind == K_CALC) (if (container > 0) @max(0, t.min_value + container * t.value / 100.0) else ct_min) else resolveArgMinMax(t.min_kind, t.min_value, container, ct_min, ct_max, ct_min);
            if (t.max_kind == K_FR) {
                base[i] = mn;
                flex[i] = @max(0, t.max_value);
            } else {
                const mx = if (t.max_kind == K_CALC) (if (container > 0) @max(0, t.max_value + container * t.value / 100.0) else ct_max) else resolveArgMinMax(t.max_kind, t.max_value, container, ct_min, ct_max, ct_max);
                const mn_definite = t.min_kind == K_PX or (t.min_kind == K_PCT and container > 0) or (t.min_kind == K_CALC and container > 0) or (t.min_kind == K_EXPR and container > 0);
                growth[i] = if (mn_definite and mn > mx) mn else mx;
                base[i] = @min(mn, growth[i]);
                if (t.max_kind == K_AUTO) stretchable[i] = 1;
            }
        } else {
            if (content_min != null or content_max != null) {
                base[i] = if (container > 0) ct_min else @max(ct_min, ct_max);
                growth[i] = @max(ct_min, ct_max);
            } else {
                base[i] = ct;
                growth[i] = ct;
            }
            stretchable[i] = 1;
        }
        if (collapsed[i] > 0) {
            base[i] = 0;
            growth[i] = 0;
            flex[i] = 0;
            stretchable[i] = 0;
        }
        base[i] = finiteSize(base[i]);
        growth[i] = if (growth[i] >= 1e29) growth[i] else @max(base[i], finiteSize(growth[i]));
        flex[i] = if (flex[i] > 0 and flex[i] < 1000000) flex[i] else 0;
        sizes[i] = base[i];
    }
    var max_span: usize = 1;
    for (0..nitems) |i| if (span[i] > max_span) { max_span = span[i]; };
    var sp: usize = 2;
    while (sp <= max_span) : (sp += 1) {
        for (0..nitems) |i| {
            if (span[i] != sp) continue;
            if (pos[i] < 0) continue;
            const p: usize = @intCast(pos[i]);
            if (p + sp > total) continue;
            if (content_min != null and content_max != null) {
                var all_auto = true;
                for (0..sp) |j| {
                    var kind: c_int = K_AUTO;
                    if (p + j < explicit) {
                        if (tracks) |tr| kind = tr[p + j].kind;
                    } else if (implicit_n > 0) {
                        if (implicit) |tr| kind = tr[(p + j - explicit) % implicit_n].kind;
                    }
                    if (kind >= 100) kind -= 100;
                    if (kind != K_AUTO and kind != K_MINMAX) all_auto = false;
                    if (kind == K_MINMAX) {
                        var tt = defaultTrack();
                        if (p + j < explicit) {
                            if (tracks) |tr| tt = tr[p + j];
                        } else if (implicit_n > 0) {
                            if (implicit) |tr| tt = tr[(p + j - explicit) % implicit_n];
                        }
                        if (tt.min_kind != K_AUTO or tt.max_kind != K_AUTO) all_auto = false;
                    }
                    if (collapsed[p + j] > 0) all_auto = false;
                }
                if (all_auto) {
                    const gaps_sp = gap * @as(f64, @floatFromInt(sp - 1));
                    var have_min: f64 = gaps_sp;
                    var have_growth: f64 = gaps_sp;
                    for (0..sp) |j| {
                        have_min += sizes[p + j];
                        have_growth += growth[p + j];
                    }
                    const want_min = finiteSize(content_min.?[i]);
                    const want_max = @max(want_min, finiteSize(content_max.?[i]));
                    if (want_min > have_min) {
                        const add = (want_min - have_min) / @as(f64, @floatFromInt(sp));
                        for (0..sp) |j| {
                            sizes[p + j] += add;
                            base[p + j] = sizes[p + j];
                            if (growth[p + j] < sizes[p + j]) growth[p + j] = sizes[p + j];
                        }
                        have_growth = gaps_sp;
                        for (0..sp) |j| have_growth += growth[p + j];
                    }
                    if (want_max > have_growth) {
                        const add = (want_max - have_growth) / @as(f64, @floatFromInt(sp));
                        for (0..sp) |j| growth[p + j] += add;
                    }
                    if (container <= 0) {
                        var have_now: f64 = gaps_sp;
                        for (0..sp) |j| have_now += sizes[p + j];
                        if (want_max > have_now) {
                            const add = (want_max - have_now) / @as(f64, @floatFromInt(sp));
                            for (0..sp) |j| {
                                sizes[p + j] += add;
                                base[p + j] = sizes[p + j];
                            }
                        }
                    }
                    continue;
                }
            }
            var have: f64 = gap * @as(f64, @floatFromInt(sp - 1));
            for (0..sp) |j| have += sizes[p + j];
            var want = finiteSize(content[i]);
            if (content_min) |cm| {
                var all_min = true;
                for (0..sp) |j| {
                    var kind: c_int = K_AUTO;
                    if (p + j < explicit) {
                        if (tracks) |tr| kind = tr[p + j].kind;
                    } else if (implicit_n > 0) {
                        if (implicit) |tr| kind = tr[(p + j - explicit) % implicit_n].kind;
                    }
                    if (kind >= 100) kind -= 100;
                    if (kind != K_MIN_CONTENT) all_min = false;
                }
                if (all_min) want = finiteSize(cm[i]);
            }
            var deficit = want - have;
            var guard: usize = 0;
            while (deficit > 0.0001 and guard < 64) : (guard += 1) {
                var total_weight: f64 = 0;
                for (0..sp) |j| {
                    const idx = p + j;
                    if (flex[idx] > 0 or stretchable[idx] > 0 or growth[idx] > sizes[idx] + 0.0001) {
                        total_weight += if (flex[idx] > 0) flex[idx] else 1;
                    }
                }
                if (total_weight <= 0) break;
                var used: f64 = 0;
                for (0..sp) |j| {
                    const idx = p + j;
                    if (!(flex[idx] > 0 or stretchable[idx] > 0 or growth[idx] > sizes[idx] + 0.0001)) continue;
                    const weight: f64 = if (flex[idx] > 0) flex[idx] else 1;
                    var add = deficit * weight / total_weight;
                    if (flex[idx] == 0 and stretchable[idx] == 0) add = @min(add, growth[idx] - sizes[idx]);
                    if (add < 0) add = 0;
                    sizes[idx] += add;
                    base[idx] = sizes[idx];
                    if (stretchable[idx] > 0 and growth[idx] < sizes[idx]) growth[idx] = sizes[idx];
                    used += add;
                }
                if (used <= 0.0001) break;
                deficit -= used;
            }
        }
    }
    if (container <= 0) {
        var fr_size: f64 = 0;
        for (0..total) |i| {
            if (flex[i] > 0 and base[i] / flex[i] > fr_size) fr_size = base[i] / flex[i];
        }
        if (fr_size > 0) {
            for (0..total) |i| {
                if (flex[i] > 0) sizes[i] = @max(base[i], flex[i] * fr_size);
            }
        }
    }
    var eff_total: usize = 0;
    for (0..total) |i| if (collapsed[i] == 0) { eff_total += 1; };
    const gaps_total = if (eff_total > 1) gap * @as(f64, @floatFromInt(eff_total - 1)) else 0;
    if (container > 0) {
        var guard: usize = 0;
        while (guard < 128) : (guard += 1) {
            var sum: f64 = gaps_total;
            for (0..total) |i| sum += sizes[i];
            const free = container - sum;
            if (free <= 0.0001) break;
            var eligible: usize = 0;
            for (0..total) |i| if (flex[i] == 0 and growth[i] > sizes[i] + 0.0001) { eligible += 1; };
            if (eligible == 0) break;
            const share = free / @as(f64, @floatFromInt(eligible));
            var used: f64 = 0;
            for (0..total) |i| {
                if (!(flex[i] == 0 and growth[i] > sizes[i] + 0.0001)) continue;
                const add = @min(share, growth[i] - sizes[i]);
                sizes[i] += add;
                used += add;
            }
            if (used <= 0.0001) break;
        }
        var sum_flex: f64 = 0;
        for (0..total) |i| sum_flex += flex[i];
        if (sum_flex > 0) {
            const frozen = allocF64(total) orelse return false;
            defer c.free(frozen);
            var nonfr: f64 = gaps_total;
            for (0..total) |i| if (flex[i] == 0) { nonfr += sizes[i]; };
            var iter: usize = 0;
            while (iter < total + 2) : (iter += 1) {
                var frozen_sum: f64 = 0;
                var active_flex: f64 = 0;
                for (0..total) |i| {
                    if (flex[i] > 0 and frozen[i] > 0) frozen_sum += sizes[i];
                    if (flex[i] > 0 and frozen[i] == 0) active_flex += flex[i];
                }
                if (active_flex <= 0) break;
                const remaining = container - nonfr - frozen_sum;
                const unit = remaining / @max(active_flex, 1);
                var froze_any = false;
                for (0..total) |i| {
                    if (flex[i] > 0 and frozen[i] == 0 and base[i] > unit * flex[i] + 0.0001) {
                        frozen[i] = 1;
                        sizes[i] = base[i];
                        froze_any = true;
                    }
                }
                if (!froze_any) {
                    for (0..total) |i| {
                        if (flex[i] > 0 and frozen[i] == 0) sizes[i] = @max(base[i], unit * flex[i]);
                    }
                    break;
                }
            }
        }
        if (alignBase(content_align) == AL_STRETCH) {
            var sum: f64 = gaps_total;
            for (0..total) |i| sum += sizes[i];
            const free = container - sum;
            if (free > 0.0001) {
                var cnt: usize = 0;
                for (0..total) |i| if (stretchable[i] > 0) { cnt += 1; };
                if (cnt > 0) {
                    const share = free / @as(f64, @floatFromInt(cnt));
                    for (0..total) |i| if (stretchable[i] > 0) { sizes[i] += share; };
                }
            }
        }
    }
    var sum_all: f64 = gaps_total;
    for (0..total) |i| sum_all += sizes[i];
    var start: f64 = 0;
    var extra: f64 = 0;
    if (container > 0) {
        const leftover = container - sum_all;
        const ca = alignBase(content_align);
        const ca_safe = alignSafe(content_align);
        if (ca == AL_CENTER) {
            start = if (ca_safe and leftover < 0) 0 else leftover / 2;
        } else if (ca == AL_END or ca == 8) {
            start = if (ca_safe and leftover < 0) 0 else leftover;
        } else if (leftover > 0) {
            if (ca == AL_BETWEEN and eff_total > 1) {
                extra = leftover / @as(f64, @floatFromInt(eff_total - 1));
            } else if (ca == AL_AROUND and eff_total > 0) {
                const unit = leftover / @as(f64, @floatFromInt(eff_total));
                start = unit / 2;
                extra = unit;
            } else if (ca == AL_EVENLY) {
                const unit = leftover / @as(f64, @floatFromInt(eff_total + 1));
                start = unit;
                extra = unit;
            }
        } else if (leftover < 0 and (ca == AL_AROUND or ca == AL_EVENLY)) {
            start = if (ca_safe) 0 else leftover / 2;
        }
    }
    var cur = start;
    var remaining_tracks = eff_total;
    for (0..total) |i| {
        offsets[i] = cur;
        if (collapsed[i] > 0) continue;
        cur += sizes[i];
        remaining_tracks -= 1;
        if (remaining_tracks > 0) cur += gap + extra;
    }
    return true;
}
export fn if_grid_layout(cols: ?[*]const Track, ncols: usize, rows: ?[*]const Track, nrows: usize, items: ?[*]const Item, nitems: usize, params: ?*const Params, out: ?[*]Rect, col_sizes: ?[*]f32, col_cap: usize, row_sizes: ?[*]f32, row_cap: usize, out_ncols: ?*usize, out_nrows: ?*usize) callconv(.c) c_int {
    return gridLayoutImpl(cols, ncols, rows, nrows, null, 0, null, 0, items, nitems, null, null, null, 0, params, out, col_sizes, col_cap, row_sizes, row_cap, out_ncols, out_nrows);
}
export fn if_grid_layout_implicit(cols: ?[*]const Track, ncols: usize, rows: ?[*]const Track, nrows: usize, auto_cols: ?[*]const Track, nauto_cols: usize, auto_rows: ?[*]const Track, nauto_rows: usize, items: ?[*]const Item, nitems: usize, params: ?*const Params, out: ?[*]Rect, col_sizes: ?[*]f32, col_cap: usize, row_sizes: ?[*]f32, row_cap: usize, out_ncols: ?*usize, out_nrows: ?*usize) callconv(.c) c_int {
    return gridLayoutImpl(cols, ncols, rows, nrows, auto_cols, nauto_cols, auto_rows, nauto_rows, items, nitems, null, null, null, 0, params, out, col_sizes, col_cap, row_sizes, row_cap, out_ncols, out_nrows);
}
fn gridLayoutImpl(cols: ?[*]const Track, ncols: usize, rows: ?[*]const Track, nrows: usize, auto_cols: ?[*]const Track, nauto_cols: usize, auto_rows: ?[*]const Track, nauto_rows: usize, items: ?[*]const Item, nitems: usize, ext: ?[*]const ItemExt, ext2: ?[*]const ItemExt2, ext3: ?[*]const ItemExt3, direction: c_int, params: ?*const Params, out: ?[*]Rect, col_sizes: ?[*]f32, col_cap: usize, row_sizes: ?[*]f32, row_cap: usize, out_ncols: ?*usize, out_nrows: ?*usize) c_int {
    const par = params orelse return abi.ERR_INVALID;
    const ext2_alloc = if (ext2 == null) ext3ToExt2(ext3, nitems) else null;
    defer if (ext2_alloc) |arr| c.free(arr);
    const ext2_eff: ?[*]const ItemExt2 = if (ext2) |e| e else if (ext2_alloc) |arr| arr else null;
    if (nitems > 0 and (items == null or out == null)) return abi.ERR_INVALID;
    if (ncols > 0 and cols == null) return abi.ERR_INVALID;
    if (nrows > 0 and rows == null) return abi.ERR_INVALID;
    if (nitems > 100000 or ncols > 10000 or nrows > 10000) return abi.ERR_INVALID;
    if (items) |its| {
        for (0..nitems) |i| {
            const it0 = its[i];
            if (it0.col_start > 10001 or it0.col_start < -10001 or it0.col_end > 10001 or it0.col_end < -10001 or it0.row_start > 10001 or it0.row_start < -10001 or it0.row_end > 10001 or it0.row_end < -10001) return abi.ERR_INVALID;
        }
    }
    const gap_x: f64 = if (par.gap_x > 0) par.gap_x else 0;
    const gap_y: f64 = if (par.gap_y > 0) par.gap_y else 0;
    const n = if (nitems == 0) 1 else nitems;
    const pcol = allocF64(n) orelse return abi.ERR_OOM;
    defer c.free(pcol);
    const prow = allocF64(n) orelse return abi.ERR_OOM;
    defer c.free(prow);
    const scol_raw = c.calloc(n, @sizeOf(usize)) orelse return abi.ERR_OOM;
    defer c.free(scol_raw);
    const scol: [*]usize = @ptrCast(@alignCast(scol_raw));
    const srow_raw = c.calloc(n, @sizeOf(usize)) orelse return abi.ERR_OOM;
    defer c.free(srow_raw);
    const srow: [*]usize = @ptrCast(@alignCast(srow_raw));
    const placed_raw = c.calloc(n, 1) orelse return abi.ERR_OOM;
    defer c.free(placed_raw);
    const placed: [*]u8 = @ptrCast(placed_raw);
    const def_col_raw = c.calloc(n, 1) orelse return abi.ERR_OOM;
    defer c.free(def_col_raw);
    const def_col: [*]u8 = @ptrCast(def_col_raw);
    const def_row_raw = c.calloc(n, 1) orelse return abi.ERR_OOM;
    defer c.free(def_row_raw);
    const def_row: [*]u8 = @ptrCast(def_row_raw);
    const seq_raw = c.calloc(n, @sizeOf(usize)) orelse return abi.ERR_OOM;
    defer c.free(seq_raw);
    const seq: [*]usize = @ptrCast(@alignCast(seq_raw));
    for (0..nitems) |i| seq[i] = i;
    if ((ext != null or ext2_eff != null) and nitems > 1) {
        const tmp_raw = c.calloc(n, @sizeOf(usize)) orelse return abi.ERR_OOM;
        defer c.free(tmp_raw);
        const tmp: [*]usize = @ptrCast(@alignCast(tmp_raw));
        var width: usize = 1;
        while (width < nitems) : (width *= 2) {
            var lo: usize = 0;
            while (lo < nitems) : (lo += width * 2) {
                const mid = @min(lo + width, nitems);
                const hi = @min(lo + width * 2, nitems);
                var a = lo;
                var b = mid;
                var k = lo;
                while (a < mid and b < hi) : (k += 1) {
                    const ka = seq[a];
                    const kb = seq[b];
                    if (extOrder(ext, ext2_eff, ka) < extOrder(ext, ext2_eff, kb) or (extOrder(ext, ext2_eff, ka) == extOrder(ext, ext2_eff, kb) and ka < kb)) {
                        tmp[k] = ka;
                        a += 1;
                    } else {
                        tmp[k] = kb;
                        b += 1;
                    }
                }
                while (a < mid) : (a += 1) { tmp[k] = seq[a]; k += 1; }
                while (b < hi) : (b += 1) { tmp[k] = seq[b]; k += 1; }
                for (lo..hi) |i| seq[i] = tmp[i];
            }
        }
    }
    for (0..nitems) |i| {
        const it = items.?[i];
        scol[i] = clampSpan(it.col_span);
        srow[i] = clampSpan(it.row_span);
        if (it.col_start != 0) {
            def_col[i] = 1;
            pcol[i] = @floatFromInt(resolveLine(it.col_start, ncols));
            if (it.col_end != 0) {
                const end = resolveLine(it.col_end, ncols);
                const d = end - @as(i64, @intFromFloat(pcol[i]));
                scol[i] = if (d > 0) @intCast(@min(d, 10000)) else 1;
            }
        } else if (it.col_end != 0) {
            def_col[i] = 1;
            const end = resolveLine(it.col_end, ncols);
            var start = end - @as(i64, @intCast(scol[i]));
            if (start < 0) start = 0;
            pcol[i] = @floatFromInt(start);
        }
        if (it.row_start != 0) {
            def_row[i] = 1;
            prow[i] = @floatFromInt(resolveLine(it.row_start, nrows));
            if (it.row_end != 0) {
                const end = resolveLine(it.row_end, nrows);
                const d = end - @as(i64, @intFromFloat(prow[i]));
                srow[i] = if (d > 0) @intCast(@min(d, 10000)) else 1;
            }
        } else if (it.row_end != 0) {
            def_row[i] = 1;
            const end = resolveLine(it.row_end, nrows);
            var start = end - @as(i64, @intCast(srow[i]));
            if (start < 0) start = 0;
            prow[i] = @floatFromInt(start);
        }
    }
    var occ = Occ{};
    defer occ.deinit();
    const PlaceCursor = struct { kind: u8 = 0, fixed: usize = 0, rs: usize = 0, cs: usize = 0, limit: usize = 0, a: usize = 0, b: usize = 0, valid: bool = false };
    var place_cursors: [64]PlaceCursor = @splat(.{});
    var place_cursor_next: usize = 0;
    var total_cols: usize = ncols;
    var total_rows: usize = nrows;
    for (0..nitems) |si| {
        const i = seq[si];
        if (def_col[i] == 0 or def_row[i] == 0) continue;
        const cc: usize = @intFromFloat(pcol[i]);
        const rr: usize = @intFromFloat(prow[i]);
        if (!occ.mark(rr, cc, srow[i], scol[i])) return abi.ERR_OOM;
        placed[i] = 1;
        if (cc + scol[i] > total_cols) total_cols = cc + scol[i];
        if (rr + srow[i] > total_rows) total_rows = rr + srow[i];
    }
    for (0..nitems) |si| {
        const i = seq[si];
        if (placed[i] != 0 or def_row[i] == 0 or def_col[i] != 0) continue;
        const rr: usize = @intFromFloat(prow[i]);
        var cc: usize = 0;
        var cursor_slot: ?*PlaceCursor = null;
        for (&place_cursors) |*e| {
            if (e.valid and e.kind == 0 and e.fixed == rr and e.rs == srow[i] and e.cs == scol[i]) {
                cc = e.a;
                cursor_slot = e;
                break;
            }
        }
        while (!occ.fits(rr, cc, srow[i], scol[i])) {
            cc += 1;
            if (cc > 100000) return abi.ERR_INVALID;
        }
        if (cursor_slot) |e| {
            e.a = cc;
        } else {
            place_cursors[place_cursor_next % 64] = .{ .kind = 0, .fixed = rr, .rs = srow[i], .cs = scol[i], .a = cc, .valid = true };
            place_cursor_next += 1;
        }
        if (!occ.mark(rr, cc, srow[i], scol[i])) return abi.ERR_OOM;
        pcol[i] = @floatFromInt(cc);
        placed[i] = 1;
        if (cc + scol[i] > total_cols) total_cols = cc + scol[i];
        if (rr + srow[i] > total_rows) total_rows = rr + srow[i];
    }
    for (0..nitems) |si| {
        const i = seq[si];
        if (placed[i] != 0 or def_col[i] == 0 or def_row[i] != 0) continue;
        const cc: usize = @intFromFloat(pcol[i]);
        var rr: usize = 0;
        var cursor_slot: ?*PlaceCursor = null;
        for (&place_cursors) |*e| {
            if (e.valid and e.kind == 1 and e.fixed == cc and e.rs == srow[i] and e.cs == scol[i]) {
                rr = e.a;
                cursor_slot = e;
                break;
            }
        }
        while (!occ.fits(rr, cc, srow[i], scol[i])) {
            rr += 1;
            if (rr > 100000) return abi.ERR_INVALID;
        }
        if (cursor_slot) |e| {
            e.a = rr;
        } else {
            place_cursors[place_cursor_next % 64] = .{ .kind = 1, .fixed = cc, .rs = srow[i], .cs = scol[i], .a = rr, .valid = true };
            place_cursor_next += 1;
        }
        if (!occ.mark(rr, cc, srow[i], scol[i])) return abi.ERR_OOM;
        prow[i] = @floatFromInt(rr);
        placed[i] = 1;
        if (cc + scol[i] > total_cols) total_cols = cc + scol[i];
        if (rr + srow[i] > total_rows) total_rows = rr + srow[i];
    }
    const column_flow = par.auto_flow == 1 or par.auto_flow == 3;
    const dense = par.auto_flow == 2 or par.auto_flow == 3;
    var cur_r: usize = 0;
    var cur_c: usize = 0;
    for (0..nitems) |si| {
        const i = seq[si];
        if (placed[i] != 0) continue;
        if (!column_flow) {
            var limit = total_cols;
            if (limit < scol[i]) limit = scol[i];
            if (limit == 0) limit = 1;
            var rr = if (dense) 0 else cur_r;
            var dense_cc: usize = 0;
            var cursor_slot: ?*PlaceCursor = null;
            if (dense) {
                for (&place_cursors) |*e| {
                    if (e.valid and e.kind == 2 and e.rs == srow[i] and e.cs == scol[i] and e.limit == limit) {
                        rr = e.a;
                        dense_cc = e.b;
                        cursor_slot = e;
                        break;
                    }
                }
            }
            var done = false;
            while (!done) {
                var cc: usize = if (dense and rr == (if (cursor_slot) |e| e.a else rr)) dense_cc else if (!dense and rr == cur_r) cur_c else 0;
                while (cc + scol[i] <= limit) : (cc += 1) {
                    if (occ.fits(rr, cc, srow[i], scol[i])) {
                        if (!occ.mark(rr, cc, srow[i], scol[i])) return abi.ERR_OOM;
                        pcol[i] = @floatFromInt(cc);
                        prow[i] = @floatFromInt(rr);
                        placed[i] = 1;
                        if (cc + scol[i] > total_cols) total_cols = cc + scol[i];
                        if (rr + srow[i] > total_rows) total_rows = rr + srow[i];
                        cur_r = rr;
                        cur_c = cc;
                        if (dense) {
                            if (cursor_slot) |e| {
                                e.a = rr;
                                e.b = cc;
                            } else {
                                place_cursors[place_cursor_next % 64] = .{ .kind = 2, .rs = srow[i], .cs = scol[i], .limit = limit, .a = rr, .b = cc, .valid = true };
                                place_cursor_next += 1;
                            }
                        }
                        done = true;
                        break;
                    }
                }
                if (!done) rr += 1;
                if (rr > 100000) return abi.ERR_INVALID;
            }
        } else {
            var limit = total_rows;
            if (limit < srow[i]) limit = srow[i];
            if (limit == 0) limit = 1;
            var cc = if (dense) 0 else cur_c;
            var dense_rr: usize = 0;
            var cursor_slot: ?*PlaceCursor = null;
            if (dense) {
                for (&place_cursors) |*e| {
                    if (e.valid and e.kind == 3 and e.rs == srow[i] and e.cs == scol[i] and e.limit == limit) {
                        cc = e.a;
                        dense_rr = e.b;
                        cursor_slot = e;
                        break;
                    }
                }
            }
            var done = false;
            while (!done) {
                var rr: usize = if (dense and cc == (if (cursor_slot) |e| e.a else cc)) dense_rr else if (!dense and cc == cur_c) cur_r else 0;
                while (rr + srow[i] <= limit) : (rr += 1) {
                    if (occ.fits(rr, cc, srow[i], scol[i])) {
                        if (!occ.mark(rr, cc, srow[i], scol[i])) return abi.ERR_OOM;
                        pcol[i] = @floatFromInt(cc);
                        prow[i] = @floatFromInt(rr);
                        placed[i] = 1;
                        if (cc + scol[i] > total_cols) total_cols = cc + scol[i];
                        if (rr + srow[i] > total_rows) total_rows = rr + srow[i];
                        cur_r = rr;
                        cur_c = cc;
                        if (dense) {
                            if (cursor_slot) |e| {
                                e.a = cc;
                                e.b = rr;
                            } else {
                                place_cursors[place_cursor_next % 64] = .{ .kind = 3, .rs = srow[i], .cs = scol[i], .limit = limit, .a = cc, .b = rr, .valid = true };
                                place_cursor_next += 1;
                            }
                        }
                        done = true;
                        break;
                    }
                }
                if (!done) cc += 1;
                if (cc > 100000) return abi.ERR_INVALID;
            }
        }
    }
    if (out_ncols) |p| p.* = total_cols;
    if (out_nrows) |p| p.* = total_rows;
    if (col_sizes != null and col_cap < total_cols) return abi.ERR_INVALID;
    if (row_sizes != null and row_cap < total_rows) return abi.ERR_INVALID;
    const cpos_raw = c.calloc(n, @sizeOf(i64)) orelse return abi.ERR_OOM;
    defer c.free(cpos_raw);
    const cpos: [*]i64 = @ptrCast(@alignCast(cpos_raw));
    const rpos_raw = c.calloc(n, @sizeOf(i64)) orelse return abi.ERR_OOM;
    defer c.free(rpos_raw);
    const rpos: [*]i64 = @ptrCast(@alignCast(rpos_raw));
    const ccontent = allocF64(n) orelse return abi.ERR_OOM;
    defer c.free(ccontent);
    const rcontent = allocF64(n) orelse return abi.ERR_OOM;
    defer c.free(rcontent);
    const ccontent_min = allocF64(n) orelse return abi.ERR_OOM;
    defer c.free(ccontent_min);
    const ccontent_max = allocF64(n) orelse return abi.ERR_OOM;
    defer c.free(ccontent_max);
    const rcontent_min = allocF64(n) orelse return abi.ERR_OOM;
    defer c.free(rcontent_min);
    const rcontent_max = allocF64(n) orelse return abi.ERR_OOM;
    defer c.free(rcontent_max);
    for (0..nitems) |i| {
        cpos[i] = @intFromFloat(pcol[i]);
        rpos[i] = @intFromFloat(prow[i]);
        const it = items.?[i];
        ccontent[i] = finiteSize(if (it.width >= 0) it.width else @max(0, it.content_w));
        rcontent[i] = finiteSize(if (it.height >= 0) it.height else @max(0, it.content_h));
        ccontent_min[i] = ccontent[i];
        ccontent_max[i] = ccontent[i];
        rcontent_min[i] = rcontent[i];
        rcontent_max[i] = rcontent[i];
        if (ext3) |e3| {
            if (it.width < 0) {
                ccontent_min[i] = contentMinMax(e3[i].min_content_w, ccontent[i]);
                ccontent_max[i] = @max(ccontent_min[i], contentMinMax(e3[i].max_content_w, ccontent[i]));
            }
            if (it.height < 0) {
                rcontent_min[i] = contentMinMax(e3[i].min_content_h, rcontent[i]);
                rcontent_max[i] = @max(rcontent_min[i], contentMinMax(e3[i].max_content_h, rcontent[i]));
            }
        }
    }
    const row_base = allocF64(if (total_rows == 0) 1 else total_rows) orelse return abi.ERR_OOM;
    defer c.free(row_base);
    const row_below = allocF64(if (total_rows == 0) 1 else total_rows) orelse return abi.ERR_OOM;
    defer c.free(row_below);
    const item_base = allocF64(n) orelse return abi.ERR_OOM;
    defer c.free(item_base);
    for (0..nitems) |i| item_base[i] = -1;
    for (0..nitems) |i| {
        const it = items.?[i];
        const als = alignBase(if (it.align_self >= 0) it.align_self else par.align_items);
        if (als != 7 and als != 8) continue;
        const h: f64 = finiteSize(if (it.height >= 0) it.height else @max(0, it.content_h));
        const base = extBaseline(ext, ext2_eff, i, false, als == 8, h);
        item_base[i] = base;
        const rr: usize = @intCast(rpos[i]);
        if (base > row_base[rr]) row_base[rr] = base;
        if (h - base > row_below[rr]) row_below[rr] = h - base;
    }
    for (0..nitems) |i| {
        if (item_base[i] < 0 or srow[i] != 1) continue;
        const rr: usize = @intCast(rpos[i]);
        const need = row_base[rr] + row_below[rr];
        if (need > rcontent[i]) rcontent[i] = need;
        if (need > rcontent_min[i]) rcontent_min[i] = need;
        if (need > rcontent_max[i]) rcontent_max[i] = need;
    }
    const col_base = allocF64(if (total_cols == 0) 1 else total_cols) orelse return abi.ERR_OOM;
    defer c.free(col_base);
    const col_below = allocF64(if (total_cols == 0) 1 else total_cols) orelse return abi.ERR_OOM;
    defer c.free(col_below);
    const item_base_x = allocF64(n) orelse return abi.ERR_OOM;
    defer c.free(item_base_x);
    for (0..nitems) |i| item_base_x[i] = -1;
    for (0..nitems) |i| {
        const it = items.?[i];
        const js = alignBase(if (it.justify_self >= 0) it.justify_self else par.justify_items);
        if (js != 7 and js != 8) continue;
        const w: f64 = finiteSize(if (it.width >= 0) it.width else @max(0, it.content_w));
        const base = extBaseline(ext, ext2_eff, i, true, js == 8, w);
        item_base_x[i] = base;
        const cc: usize = @intCast(cpos[i]);
        if (base > col_base[cc]) col_base[cc] = base;
        if (w - base > col_below[cc]) col_below[cc] = w - base;
    }
    for (0..nitems) |i| {
        if (item_base_x[i] < 0 or scol[i] != 1) continue;
        const cc: usize = @intCast(cpos[i]);
        const need = col_base[cc] + col_below[cc];
        if (need > ccontent[i]) ccontent[i] = need;
        if (need > ccontent_min[i]) ccontent_min[i] = need;
        if (need > ccontent_max[i]) ccontent_max[i] = need;
    }
    const csizes = allocF64(if (total_cols == 0) 1 else total_cols) orelse return abi.ERR_OOM;
    defer c.free(csizes);
    const coffs = allocF64(if (total_cols == 0) 1 else total_cols) orelse return abi.ERR_OOM;
    defer c.free(coffs);
    const rsizes = allocF64(if (total_rows == 0) 1 else total_rows) orelse return abi.ERR_OOM;
    defer c.free(rsizes);
    const roffs = allocF64(if (total_rows == 0) 1 else total_rows) orelse return abi.ERR_OOM;
    defer c.free(roffs);
    if (!sizeAxisEx(cols, ncols, total_cols, par.container_w, gap_x, cpos, scol, ccontent, if (ext3 != null) ccontent_min else null, if (ext3 != null) ccontent_max else null, nitems, par.justify_content, csizes, coffs, auto_cols, nauto_cols, true)) return abi.ERR_OOM;
    if (!sizeAxisEx(rows, nrows, total_rows, par.container_h, gap_y, rpos, srow, rcontent, if (ext3 != null) rcontent_min else null, if (ext3 != null) rcontent_max else null, nitems, par.align_content, rsizes, roffs, auto_rows, nauto_rows, true)) return abi.ERR_OOM;
    if (col_sizes) |cs| for (0..total_cols) |i| { cs[i] = @floatCast(csizes[i]); };
    if (row_sizes) |rs| for (0..total_rows) |i| { rs[i] = @floatCast(rsizes[i]); };
    for (0..nitems) |i| {
        const it = items.?[i];
        const cc: usize = @intCast(cpos[i]);
        const rr: usize = @intCast(rpos[i]);
        var cell_x: f64 = 0;
        var cell_w: f64 = 0;
        var cell_y: f64 = 0;
        var cell_h: f64 = 0;
        if (total_cols > 0) {
            cell_x = coffs[cc];
            cell_w = csizes[cc + scol[i] - 1] + coffs[cc + scol[i] - 1] - coffs[cc];
        }
        if (total_rows > 0) {
            cell_y = roffs[rr];
            cell_h = rsizes[rr + srow[i] - 1] + roffs[rr + srow[i] - 1] - roffs[rr];
        }
        const js_raw = if (it.justify_self >= 0) it.justify_self else par.justify_items;
        const als_raw = if (it.align_self >= 0) it.align_self else par.align_items;
        const js = alignBase(js_raw);
        const als = alignBase(als_raw);
        var w: f64 = 0;
        var h: f64 = 0;
        if (it.width >= 0) w = finiteSize(it.width) else if (js == AL_STRETCH) w = finiteSize(cell_w) else if (cell_w > 0) w = finiteSize(if_fit_content_width(@floatCast(ccontent_min[i]), @floatCast(@max(0, it.content_w)), @floatCast(cell_w))) else w = finiteSize(@max(0, it.content_w));
        if (it.height >= 0) h = finiteSize(it.height) else if (als == AL_STRETCH) h = finiteSize(cell_h) else h = finiteSize(@max(0, it.content_h));
        var x = cell_x;
        var y = cell_y;
        if (js == AL_CENTER) x = cell_x + (cell_w - w) / 2 else if (js == AL_END) x = cell_x + cell_w - w;
        if (als == AL_CENTER) y = cell_y + (cell_h - h) / 2 else if (als == AL_END) y = cell_y + cell_h - h;
        if (alignSafe(js_raw) and w > cell_w) x = cell_x;
        if (alignSafe(als_raw) and h > cell_h) y = cell_y;
        if ((als == 7 or als == 8) and item_base[i] >= 0) y = cell_y + row_base[rr] - item_base[i];
        if ((js == 7 or js == 8) and item_base_x[i] >= 0) x = cell_x + col_base[cc] - item_base_x[i];
        if (direction == 1) {
            var extent: f64 = par.container_w;
            if (extent <= 0) {
                extent = 0;
                for (0..total_cols) |ci| {
                    if (coffs[ci] + csizes[ci] > extent) extent = coffs[ci] + csizes[ci];
                }
            }
            x = extent - (x + w);
        }
        out.?[i] = .{ .x = @floatCast(if (x != x) 0 else @max(-1.0e12, @min(1.0e12, x))), .y = @floatCast(if (y != y) 0 else @max(-1.0e12, @min(1.0e12, y))), .w = @floatCast(w), .h = @floatCast(h), .col = @intCast(cc), .row = @intCast(rr) };
    }
    return abi.OK;
}
export fn if_grid_layout_css(cols_css: ?[*:0]const u8, rows_css: ?[*:0]const u8, font_size: f32, items: ?[*]const Item, nitems: usize, params: ?*const Params, out: ?[*]Rect, col_sizes: ?[*]f32, col_cap: usize, row_sizes: ?[*]f32, row_cap: usize, out_ncols: ?*usize, out_nrows: ?*usize) callconv(.c) c_int {
    const par = params orelse return abi.ERR_INVALID;
    if (rows_css != null and if_grid_is_masonry(rows_css)) {
        var total: f32 = 0;
        const rc = if_grid_masonry_layout_css(cols_css, font_size, items, nitems, params, 0, out, col_sizes, col_cap, out_ncols, &total);
        if (out_nrows) |o| o.* = 0;
        if (row_sizes != null and row_cap > 0) row_sizes.?[0] = total;
        return rc;
    }
    if (cols_css != null and if_grid_is_masonry(cols_css)) {
        var total: f32 = 0;
        const rc = if_grid_masonry_layout_css(rows_css, font_size, items, nitems, params, 1, out, row_sizes, row_cap, out_nrows, &total);
        if (out_ncols) |o| o.* = 0;
        if (col_sizes != null and col_cap > 0) col_sizes.?[0] = total;
        return rc;
    }
    var col_tracks: [512]Track = undefined;
    var row_tracks: [512]Track = undefined;
    var ncols: usize = 0;
    var nrows: usize = 0;
    if (cols_css) |s| {
        const rc = parseTracksImpl(s, font_size, par.container_w, if (par.gap_x > 0) par.gap_x else 0, &col_tracks, 512, &ncols);
        if (rc != abi.OK) return rc;
    }
    if (rows_css) |s| {
        const rc = parseTracksImpl(s, font_size, par.container_h, if (par.gap_y > 0) par.gap_y else 0, &row_tracks, 512, &nrows);
        if (rc != abi.OK) return rc;
    }
    return if_grid_layout(if (ncols > 0) &col_tracks else null, ncols, if (nrows > 0) &row_tracks else null, nrows, items, nitems, params, out, col_sizes, col_cap, row_sizes, row_cap, out_ncols, out_nrows);
}
export fn if_grid_layout_css_implicit(cols_css: ?[*:0]const u8, rows_css: ?[*:0]const u8, auto_cols_css: ?[*:0]const u8, auto_rows_css: ?[*:0]const u8, font_size: f32, items: ?[*]const Item, nitems: usize, params: ?*const Params, out: ?[*]Rect, col_sizes: ?[*]f32, col_cap: usize, row_sizes: ?[*]f32, row_cap: usize, out_ncols: ?*usize, out_nrows: ?*usize) callconv(.c) c_int {
    const par = params orelse return abi.ERR_INVALID;
    var col_tracks: [512]Track = undefined;
    var row_tracks: [512]Track = undefined;
    var auto_col_tracks: [64]Track = undefined;
    var auto_row_tracks: [64]Track = undefined;
    var ncols: usize = 0;
    var nrows: usize = 0;
    var nauto_cols: usize = 0;
    var nauto_rows: usize = 0;
    if (cols_css) |text| {
        const rc = parseTracksImpl(text, font_size, par.container_w, if (par.gap_x > 0) par.gap_x else 0, &col_tracks, 512, &ncols);
        if (rc != abi.OK) return rc;
    }
    if (rows_css) |text| {
        const rc = parseTracksImpl(text, font_size, par.container_h, if (par.gap_y > 0) par.gap_y else 0, &row_tracks, 512, &nrows);
        if (rc != abi.OK) return rc;
    }
    if (auto_cols_css) |text| {
        const rc = parseTracksImpl(text, font_size, par.container_w, if (par.gap_x > 0) par.gap_x else 0, &auto_col_tracks, 64, &nauto_cols);
        if (rc != abi.OK) return rc;
    }
    if (auto_rows_css) |text| {
        const rc = parseTracksImpl(text, font_size, par.container_h, if (par.gap_y > 0) par.gap_y else 0, &auto_row_tracks, 64, &nauto_rows);
        if (rc != abi.OK) return rc;
    }
    return gridLayoutImpl(if (ncols > 0) &col_tracks else null, ncols, if (nrows > 0) &row_tracks else null, nrows, if (nauto_cols > 0) &auto_col_tracks else null, nauto_cols, if (nauto_rows > 0) &auto_row_tracks else null, nauto_rows, items, nitems, null, null, null, 0, params, out, col_sizes, col_cap, row_sizes, row_cap, out_ncols, out_nrows);
}
const Area = extern struct { name: [64]u8, row: c_int, col: c_int, row_span: c_int, col_span: c_int };
const NamedLine = extern struct { name: [64]u8, line: c_int };
fn copyName64(dst: *[64]u8, s: []const u8) void {
    @memset(dst, 0);
    const n = @min(s.len, 63);
    @memcpy(dst[0..n], s[0..n]);
}
export fn if_grid_parse_template_areas(s: ?[*:0]const u8, out: ?[*]Area, cap: usize, out_len: ?*usize, out_rows: ?*usize, out_cols: ?*usize) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    const len_ptr = out_len orelse return abi.ERR_INVALID;
    len_ptr.* = 0;
    if (out_rows) |o| o.* = 0;
    if (out_cols) |o| o.* = 0;
    const whole = trimSlice(text[0..c.strlen(text)]);
    if (whole.len == 0 or eqCiSlice(whole, "none")) return abi.OK;
    const Acc = struct { name: [64]u8 = @splat(0), min_r: usize = 0, min_c: usize = 0, max_r: usize = 0, max_c: usize = 0, count: usize = 0 };
    var accs: ?[*]Acc = null;
    var nacc: usize = 0;
    var acc_cap: usize = 0;
    defer c.free(@ptrCast(accs));
    var index_cap: usize = 1024;
    while (index_cap < 32768 and index_cap < whole.len) index_cap *= 2;
    const index_raw = c.calloc(index_cap, @sizeOf(i32)) orelse return abi.ERR_OOM;
    defer c.free(index_raw);
    const index: [*]i32 = @ptrCast(@alignCast(index_raw));
    for (0..index_cap) |ii| index[ii] = -1;
    var rows: usize = 0;
    var cols: usize = 0;
    var i: usize = 0;
    while (i < whole.len) {
        while (i < whole.len and isSpace(whole[i])) i += 1;
        if (i >= whole.len) break;
        const q = whole[i];
        if (q != '"' and q != '\'') return abi.ERR_PARSE;
        i += 1;
        const row_start = i;
        while (i < whole.len and whole[i] != q) i += 1;
        if (i >= whole.len) return abi.ERR_PARSE;
        const row_text = whole[row_start..i];
        i += 1;
        if (rows >= 128) return abi.ERR_INVALID;
        var col: usize = 0;
        var j: usize = 0;
        while (j < row_text.len) {
            while (j < row_text.len and isSpace(row_text[j])) j += 1;
            if (j >= row_text.len) break;
            const cell_start = j;
            while (j < row_text.len and !isSpace(row_text[j])) j += 1;
            const cell = row_text[cell_start..j];
            if (col >= 128) return abi.ERR_INVALID;
            var all_dots = cell.len > 0;
            for (cell) |ch| if (ch != '.') {
                all_dots = false;
            };
            if (!all_dots) {
                if (cell.len >= 64) return abi.ERR_INVALID;
                var h: usize = 5381;
                for (cell) |ch| h = h *% 33 +% ch;
                var slot = h & (index_cap - 1);
                var found: ?usize = null;
                var probes: usize = 0;
                while (index[slot] >= 0 and probes < index_cap) : (probes += 1) {
                    const ai: usize = @intCast(index[slot]);
                    if (c.strlen(@ptrCast(&accs.?[ai].name)) == cell.len and c.memcmp(@ptrCast(&accs.?[ai].name), cell.ptr, cell.len) == 0) {
                        found = ai;
                        break;
                    }
                    slot = (slot + 1) & (index_cap - 1);
                }
                if (probes >= index_cap) return abi.ERR_INVALID;
                const ai = found orelse blk: {
                    if (nacc == acc_cap) {
                        const ncap = if (acc_cap != 0) acc_cap * 2 else 16;
                        const raw = c.realloc(@ptrCast(accs), ncap * @sizeOf(Acc)) orelse return abi.ERR_OOM;
                        accs = @ptrCast(@alignCast(raw));
                        acc_cap = ncap;
                    }
                    const ni = nacc;
                    nacc += 1;
                    accs.?[ni] = .{ .min_r = rows, .min_c = col, .max_r = rows, .max_c = col, .count = 0 };
                    copyName64(&accs.?[ni].name, cell);
                    index[slot] = @intCast(ni);
                    break :blk ni;
                };
                const acc = &accs.?[ai];
                if (rows < acc.min_r) acc.min_r = rows;
                if (col < acc.min_c) acc.min_c = col;
                if (rows > acc.max_r) acc.max_r = rows;
                if (col > acc.max_c) acc.max_c = col;
                acc.count += 1;
            }
            col += 1;
        }
        if (col == 0) return abi.ERR_PARSE;
        if (rows == 0) cols = col else if (col != cols) return abi.ERR_PARSE;
        rows += 1;
    }
    if (rows == 0) return abi.ERR_PARSE;
    var n: usize = 0;
    for (0..nacc) |ai| {
        const acc = &accs.?[ai];
        const row_span = acc.max_r - acc.min_r + 1;
        const col_span = acc.max_c - acc.min_c + 1;
        if (acc.count != row_span * col_span) return abi.ERR_PARSE;
        if (out) |o| {
            if (n >= cap) return abi.ERR_INVALID;
            o[n] = .{ .name = @splat(0), .row = @intCast(acc.min_r + 1), .col = @intCast(acc.min_c + 1), .row_span = @intCast(row_span), .col_span = @intCast(col_span) };
            copyName64(&o[n].name, acc.name[0..c.strlen(@ptrCast(&acc.name))]);
        }
        n += 1;
    }
    len_ptr.* = n;
    if (out_rows) |o| o.* = rows;
    if (out_cols) |o| o.* = cols;
    return abi.OK;
}
export fn if_grid_area_lookup(areas: ?[*]const Area, count: usize, name: ?[*:0]const u8, out: ?*Area) callconv(.c) c_int {
    const list = areas orelse return abi.ERR_INVALID;
    const wanted = name orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    for (0..count) |i| {
        if (c.strcmp(@ptrCast(&list[i].name), wanted) == 0) {
            o.* = list[i];
            return abi.OK;
        }
    }
    const start_suffix = "-start";
    const end_suffix = "-end";
    const wlen = c.strlen(wanted);
    for (0..count) |i| {
        const aname: [*:0]const u8 = @ptrCast(&list[i].name);
        const alen = c.strlen(aname);
        if (wlen == alen + start_suffix.len and c.memcmp(wanted, aname, alen) == 0 and c.memcmp(wanted + alen, start_suffix.ptr, start_suffix.len) == 0) {
            o.* = list[i];
            o.row_span = 1;
            o.col_span = 1;
            return abi.OK;
        }
        if (wlen == alen + end_suffix.len and c.memcmp(wanted, aname, alen) == 0 and c.memcmp(wanted + alen, end_suffix.ptr, end_suffix.len) == 0) {
            o.* = list[i];
            o.row += list[i].row_span;
            o.col += list[i].col_span;
            o.row_span = 1;
            o.col_span = 1;
            return abi.OK;
        }
    }
    return abi.ERR_NOT_FOUND;
}

const LineNameWalk = struct {
    names: *[512]NamedLine,
    count: *usize,
    track_count: usize = 0,
    allow_tracks: bool = true,
    subgrid_lines: bool = false,
    font_size: f32 = 16,
    container: f32 = -1,
    gap: f32 = 0,
    auto_reps_override: usize = 0,
    fn record(self: *LineNameWalk, name: []const u8) bool {
        if (self.count.* >= self.names.len) return false;
        self.names[self.count.*] = .{ .name = @splat(0), .line = @intCast(self.track_count + 1) };
        copyName64(&self.names[self.count.*].name, name);
        self.count.* += 1;
        return true;
    }
    fn walk(self: *LineNameWalk, text: []const u8, depth: usize) bool {
        if (depth > 8) return false;
        var i: usize = 0;
        while (i < text.len) {
            while (i < text.len and isSpace(text[i])) i += 1;
            if (i >= text.len) break;
            if (text[i] == '[') {
                i += 1;
                while (true) {
                    while (i < text.len and isSpace(text[i])) i += 1;
                    if (i < text.len and text[i] == ']') {
                        i += 1;
                        break;
                    }
                    const name_start = i;
                    while (i < text.len and !isSpace(text[i]) and text[i] != ']') i += 1;
                    if (i == name_start) return false;
                    if (!self.record(text[name_start..i])) return false;
                }
                if (self.subgrid_lines) self.track_count += 1;
                continue;
            }
            const word_start = i;
            while (i < text.len and (isAlpha(text[i]) or text[i] == '-')) i += 1;
            const word = text[word_start..i];
            var j = i;
            while (j < text.len and isSpace(text[j])) j += 1;
            if (eqCiSlice(word, "repeat") and j < text.len and text[j] == '(') {
                var d: i32 = 0;
                var k = j;
                var comma: ?usize = null;
                while (k < text.len) : (k += 1) {
                    if (text[k] == '(') d += 1;
                    if (text[k] == ')') {
                        d -= 1;
                        if (d == 0) break;
                    }
                    if (text[k] == ',' and d == 1 and comma == null) comma = k;
                }
                if (k >= text.len or d != 0) return false;
                const ci = comma orelse return false;
                const count_text = trimSlice(text[j + 1 .. ci]);
                const inner = text[ci + 1 .. k];
                var reps: usize = 0;
                if (eqCiSlice(count_text, "auto-fill") or eqCiSlice(count_text, "auto-fit")) {
                    if (self.subgrid_lines) return false;
                    if (self.auto_reps_override > 0) {
                        reps = self.auto_reps_override;
                        var rr: usize = 0;
                        while (rr < reps) : (rr += 1) {
                            if (!self.walk(inner, depth + 1)) return false;
                        }
                        i = k + 1;
                        continue;
                    }
                    var inner_tracks: [64]Track = undefined;
                    var inner_n: usize = 0;
                    var stripped: [2048]u8 = undefined;
                    if (inner.len >= stripped.len) return false;
                    var w: usize = 0;
                    var q: usize = 0;
                    while (q < inner.len) {
                        if (inner[q] == '[') {
                            while (q < inner.len and inner[q] != ']') q += 1;
                            if (q < inner.len) q += 1;
                            stripped[w] = ' ';
                            w += 1;
                            continue;
                        }
                        stripped[w] = inner[q];
                        w += 1;
                        q += 1;
                    }
                    stripped[w] = 0;
                    if (parseTracksImpl(@ptrCast(&stripped), self.font_size, -1, 0, &inner_tracks, 64, &inner_n) != abi.OK) return false;
                    if (inner_n == 0) return false;
                    var rep_buf: [4096]u8 = undefined;
                    const prefix = if (eqCiSlice(count_text, "auto-fill")) "repeat(auto-fill," else "repeat(auto-fit,";
                    if (prefix.len + w + 1 >= rep_buf.len) return false;
                    @memcpy(rep_buf[0..prefix.len], prefix);
                    @memcpy(rep_buf[prefix.len .. prefix.len + w], stripped[0..w]);
                    rep_buf[prefix.len + w] = ')';
                    rep_buf[prefix.len + w + 1] = 0;
                    var expanded: [512]Track = undefined;
                    var expanded_n: usize = 0;
                    if (parseTracksImpl(@ptrCast(&rep_buf), self.font_size, self.container, if (self.gap > 0) self.gap else 0, &expanded, 512, &expanded_n) != abi.OK) return false;
                    reps = expanded_n / inner_n;
                    if (reps == 0) reps = 1;
                } else {
                    var buf: [32]u8 = undefined;
                    if (count_text.len >= buf.len) return false;
                    @memcpy(buf[0..count_text.len], count_text);
                    buf[count_text.len] = 0;
                    var pp: [*]const u8 = &buf;
                    var num: f64 = 0;
                    if (!parseNumber(&pp, &num)) return false;
                    if (num < 1 or num > 10000 or num != floor(num)) return false;
                    reps = @intFromFloat(num);
                }
                var r: usize = 0;
                while (r < reps) : (r += 1) {
                    if (!self.walk(inner, depth + 1)) return false;
                }
                i = k + 1;
                continue;
            }
            if (!self.allow_tracks) return false;
            if (j < text.len and text[j] == '(' and word.len > 0) {
                var d: i32 = 0;
                var k = j;
                while (k < text.len) : (k += 1) {
                    if (text[k] == '(') d += 1;
                    if (text[k] == ')') {
                        d -= 1;
                        if (d == 0) {
                            k += 1;
                            break;
                        }
                    }
                }
                if (d != 0) return false;
                i = k;
            } else {
                i = word_start;
                while (i < text.len and !isSpace(text[i]) and text[i] != '[') i += 1;
                if (i == word_start) return false;
            }
            self.track_count += 1;
        }
        return true;
    }
};
export fn if_grid_parse_named_lines(s: ?[*:0]const u8, font_size: f32, container: f32, gap: f32, tracks: ?[*]Track, track_cap: usize, out_ntracks: ?*usize, lines: ?[*]NamedLine, line_cap: usize, out_nlines: ?*usize, out_is_subgrid: ?*bool) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    const ntracks_ptr = out_ntracks orelse return abi.ERR_INVALID;
    const nlines_ptr = out_nlines orelse return abi.ERR_INVALID;
    ntracks_ptr.* = 0;
    nlines_ptr.* = 0;
    if (out_is_subgrid) |o| o.* = false;
    const whole = trimSlice(text[0..c.strlen(text)]);
    if (whole.len == 0 or eqCiSlice(whole, "none")) return abi.OK;
    if (whole.len >= 7 and eqCiSlice(whole[0..7], "subgrid") and (whole.len == 7 or isSpace(whole[7]) or whole[7] == '[')) {
        if (out_is_subgrid) |o| o.* = true;
        var sub_names: [512]NamedLine = undefined;
        var sub_count: usize = 0;
        var walker = LineNameWalk{ .names = &sub_names, .count = &sub_count, .allow_tracks = false, .subgrid_lines = true, .font_size = font_size, .container = container, .gap = gap };
        if (!walker.walk(trimSlice(whole[7..]), 0)) return abi.ERR_PARSE;
        if (lines) |arr| {
            if (sub_count > line_cap) return abi.ERR_INVALID;
            for (0..sub_count) |k| arr[k] = sub_names[k];
        }
        nlines_ptr.* = sub_count;
        return abi.OK;
    }
    var cleaned: abi.Buf = undefined;
    if_buf_init(&cleaned);
    defer if_buf_free(&cleaned);
    var i: usize = 0;
    while (i < whole.len) {
        if (whole[i] == '[') {
            while (i < whole.len and whole[i] != ']') i += 1;
            if (i >= whole.len) return abi.ERR_PARSE;
            i += 1;
            _ = if_buf_append_char(&cleaned, ' ');
            continue;
        }
        _ = if_buf_append_char(&cleaned, whole[i]);
        i += 1;
    }
    const cleaned_text = if_buf_cstr(&cleaned) orelse return abi.ERR_OOM;
    var parsed_tracks: [512]Track = undefined;
    var nparsed: usize = 0;
    const rc = parseTracksImpl(cleaned_text, font_size, container, if (gap > 0) gap else 0, &parsed_tracks, parsed_tracks.len, &nparsed);
    if (rc != abi.OK) return rc;
    var auto_reps: usize = 0;
    {
        const cleaned_slice = cleaned_text[0..c.strlen(cleaned_text)];
        var replaced: [4096]u8 = undefined;
        if (cleaned_slice.len < replaced.len) {
            var w: usize = 0;
            var q: usize = 0;
            var found_auto = false;
            var inner_n: usize = 0;
            while (q < cleaned_slice.len) {
                const rest = cleaned_slice[q..];
                if ((rest.len >= 9 and eqCiSlice(rest[0..9], "auto-fill")) or (rest.len >= 8 and eqCiSlice(rest[0..8], "auto-fit"))) {
                    const word_len: usize = if (rest.len >= 9 and eqCiSlice(rest[0..9], "auto-fill")) 9 else 8;
                    found_auto = true;
                    replaced[w] = '1';
                    w += 1;
                    q += word_len;
                    var d: i32 = 0;
                    var comma: ?usize = null;
                    var k2 = q;
                    while (k2 < cleaned_slice.len) : (k2 += 1) {
                        if (cleaned_slice[k2] == '(') d += 1;
                        if (cleaned_slice[k2] == ')') {
                            if (d == 0) break;
                            d -= 1;
                        }
                        if (cleaned_slice[k2] == ',' and comma == null and d == 0) comma = k2;
                    }
                    if (comma) |ci2| {
                        if (k2 > ci2 + 1 and k2 - ci2 < 2048) {
                            var inner_buf: [2048]u8 = undefined;
                            const inner_text = cleaned_slice[ci2 + 1 .. k2];
                            @memcpy(inner_buf[0..inner_text.len], inner_text);
                            inner_buf[inner_text.len] = 0;
                            var inner_tracks: [64]Track = undefined;
                            _ = parseTracksImpl(@ptrCast(&inner_buf), font_size, -1, 0, &inner_tracks, 64, &inner_n);
                        }
                    }
                    continue;
                }
                replaced[w] = cleaned_slice[q];
                w += 1;
                q += 1;
            }
            replaced[w] = 0;
            if (found_auto and inner_n > 0) {
                var one_tracks: [512]Track = undefined;
                var n_one: usize = 0;
                if (parseTracksImpl(@ptrCast(&replaced), font_size, container, if (gap > 0) gap else 0, &one_tracks, 512, &n_one) == abi.OK and nparsed >= n_one) {
                    auto_reps = 1 + (nparsed - n_one) / inner_n;
                }
            }
        }
    }
    var line_names: [512]NamedLine = undefined;
    var nline_names: usize = 0;
    var walker = LineNameWalk{ .names = &line_names, .count = &nline_names, .allow_tracks = true, .font_size = font_size, .container = container, .gap = gap, .auto_reps_override = auto_reps };
    if (!walker.walk(whole, 0)) return abi.ERR_PARSE;
    if (tracks) |arr| {
        if (nparsed > track_cap) return abi.ERR_INVALID;
        for (0..nparsed) |k| arr[k] = parsed_tracks[k];
    }
    ntracks_ptr.* = nparsed;
    if (lines) |arr| {
        if (nline_names > line_cap) return abi.ERR_INVALID;
        for (0..nline_names) |k| arr[k] = line_names[k];
    }
    nlines_ptr.* = nline_names;
    return abi.OK;
}
export fn if_grid_resolve_line_name(lines: ?[*]const NamedLine, count: usize, name: ?[*:0]const u8, occurrence: c_int, out_line: ?*c_int) callconv(.c) c_int {
    const list = lines orelse return abi.ERR_INVALID;
    const wanted = name orelse return abi.ERR_INVALID;
    const o = out_line orelse return abi.ERR_INVALID;
    var remaining = if (occurrence == 0) 1 else occurrence;
    if (remaining > 0) {
        for (0..count) |i| {
            if (c.strcmp(@ptrCast(&list[i].name), wanted) == 0) {
                remaining -= 1;
                if (remaining == 0) {
                    o.* = list[i].line;
                    return abi.OK;
                }
            }
        }
    } else {
        var i = count;
        while (i > 0) {
            i -= 1;
            if (c.strcmp(@ptrCast(&list[i].name), wanted) == 0) {
                remaining += 1;
                if (remaining == 0) {
                    o.* = list[i].line;
                    return abi.OK;
                }
            }
        }
    }
    return abi.ERR_NOT_FOUND;
}
const NamedSide = struct { kind: c_int, value: i32, name: [64]u8, occ: i32 };
fn namedSideInit() NamedSide {
    var side = NamedSide{ .kind = 0, .value = 0, .name = @splat(0), .occ = 1 };
    _ = &side;
    return side;
}
fn parseIntToken(tok: []const u8, out: *i32) bool {
    var buf: [32]u8 = undefined;
    if (tok.len == 0 or tok.len >= buf.len) return false;
    @memcpy(buf[0..tok.len], tok);
    buf[tok.len] = 0;
    var p: [*]const u8 = &buf;
    var num: f64 = 0;
    if (!parseNumber(&p, &num)) return false;
    if (p[0] != 0 or num != floor(num) or num > 10000 or num < -10000) return false;
    out.* = @intFromFloat(num);
    return true;
}
fn parseNamedSide(text: []const u8, out: *NamedSide) bool {
    out.* = namedSideInit();
    var toks: [4][]const u8 = undefined;
    var n: usize = 0;
    var i: usize = 0;
    while (i < text.len) {
        while (i < text.len and isSpace(text[i])) i += 1;
        if (i >= text.len) break;
        const start = i;
        while (i < text.len and !isSpace(text[i])) i += 1;
        if (n >= 4) return false;
        toks[n] = text[start..i];
        n += 1;
    }
    if (n == 0) return false;
    if (n == 1 and eqCiSlice(toks[0], "auto")) return true;
    var idx: usize = 0;
    var is_span = false;
    if (eqCiSlice(toks[0], "span")) {
        is_span = true;
        idx = 1;
        if (n < 2) return false;
    }
    var num: i32 = 0;
    var have_num = false;
    var name: ?[]const u8 = null;
    while (idx < n) : (idx += 1) {
        var v: i32 = 0;
        if (parseIntToken(toks[idx], &v)) {
            if (have_num) return false;
            have_num = true;
            num = v;
        } else if (gridIsIdentText(toks[idx])) {
            if (name != null) return false;
            name = toks[idx];
        } else return false;
    }
    if (is_span) {
        if (name) |nm| {
            if (have_num and num == 0) return false;
            out.kind = 4;
            out.occ = if (have_num) num else 1;
            copyName64(&out.name, nm);
            return true;
        }
        if (!have_num or num < 1) return false;
        out.kind = 2;
        out.value = num;
        return true;
    }
    if (name) |nm| {
        if (have_num and num == 0) return false;
        out.kind = 3;
        out.occ = if (have_num) num else 1;
        copyName64(&out.name, nm);
        return true;
    }
    if (!have_num or num == 0) return false;
    out.kind = 1;
    out.value = num;
    return true;
}
fn lookupNamedLine(lines: [*]const NamedLine, count: usize, name: []const u8, occ: i32) ?c_int {
    var buf: [64]u8 = @splat(0);
    copyName64(&buf, name);
    var line: c_int = 0;
    if (if_grid_resolve_line_name(lines, count, @ptrCast(&buf), occ, &line) == abi.OK) return line;
    return null;
}
fn nthNamedAfter(lines: [*]const NamedLine, count: usize, name: []const u8, occ: i32, after: c_int) ?c_int {
    var remaining = occ;
    if (remaining > 0) {
        for (0..count) |i| {
            if (!eqExactSlice(sliceName64(&lines[i].name), name)) continue;
            if (lines[i].line <= after) continue;
            remaining -= 1;
            if (remaining == 0) return lines[i].line;
        }
        return null;
    }
    var i = count;
    while (i > 0) {
        i -= 1;
        if (!eqExactSlice(sliceName64(&lines[i].name), name)) continue;
        if (lines[i].line <= after) continue;
        remaining += 1;
        if (remaining == 0) return lines[i].line;
    }
    return null;
}
fn nthNamedBefore(lines: [*]const NamedLine, count: usize, name: []const u8, occ: i32, before: c_int) ?c_int {
    var remaining = occ;
    if (remaining > 0) {
        var i = count;
        while (i > 0) {
            i -= 1;
            if (!eqExactSlice(sliceName64(&lines[i].name), name)) continue;
            if (lines[i].line >= before) continue;
            remaining -= 1;
            if (remaining == 0) return lines[i].line;
        }
        return null;
    }
    for (0..count) |i| {
        if (!eqExactSlice(sliceName64(&lines[i].name), name)) continue;
        if (lines[i].line >= before) continue;
        remaining += 1;
        if (remaining == 0) return lines[i].line;
    }
    return null;
}
fn eqExactSlice(a: []const u8, b: []const u8) bool {
    if (a.len != b.len) return false;
    for (a, b) |x, y| if (x != y) return false;
    return true;
}
fn sliceName64(name: *const [64]u8) []const u8 {
    var n: usize = 0;
    while (n < 64 and name[n] != 0) n += 1;
    return name[0..n];
}
export fn if_grid_parse_placement_named(s: ?[*:0]const u8, lines: ?[*]const NamedLine, count: usize, out_start: ?*c_int, out_span: ?*c_int, out_end: ?*c_int) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    const list = lines orelse return abi.ERR_INVALID;
    const ps = out_start orelse return abi.ERR_INVALID;
    const pspan = out_span orelse return abi.ERR_INVALID;
    const pend = out_end orelse return abi.ERR_INVALID;
    ps.* = 0;
    pspan.* = 1;
    pend.* = 0;
    const whole = text[0..c.strlen(text)];
    var slash: ?usize = null;
    for (whole, 0..) |ch, i| if (ch == '/') {
        slash = i;
        break;
    };
    var a = namedSideInit();
    if (!parseNamedSide(trimSlice(if (slash) |i| whole[0..i] else whole), &a)) return abi.ERR_PARSE;
    var b = namedSideInit();
    if (slash) |i| {
        if (!parseNamedSide(trimSlice(whole[i + 1 ..]), &b)) return abi.ERR_PARSE;
    }
    var start_line: ?c_int = null;
    var end_line: ?c_int = null;
    if (a.kind == 1) start_line = a.value;
    if (a.kind == 3) {
        const nm = sliceName64(&a.name);
        if (lookupNamedLine(list, count, nm, a.occ)) |line| {
            start_line = line;
        } else if (slash == null) {
            var start_name: [80]u8 = undefined;
            var end_name: [80]u8 = undefined;
            if (nm.len + 7 >= start_name.len) return abi.ERR_NOT_FOUND;
            @memcpy(start_name[0..nm.len], nm);
            @memcpy(start_name[nm.len .. nm.len + 6], "-start");
            @memcpy(end_name[0..nm.len], nm);
            @memcpy(end_name[nm.len .. nm.len + 4], "-end");
            const sl = lookupNamedLine(list, count, start_name[0 .. nm.len + 6], 1) orelse return abi.ERR_NOT_FOUND;
            const el = lookupNamedLine(list, count, end_name[0 .. nm.len + 4], 1) orelse return abi.ERR_NOT_FOUND;
            ps.* = sl;
            pspan.* = if (el > sl) el - sl else 1;
            return abi.OK;
        } else return abi.ERR_NOT_FOUND;
    }
    if (b.kind == 1) end_line = b.value;
    if (b.kind == 3) {
        end_line = lookupNamedLine(list, count, sliceName64(&b.name), b.occ) orelse return abi.ERR_NOT_FOUND;
    }
    if (a.kind == 4 and start_line == null and end_line == null) return abi.ERR_UNSUPPORTED;
    if (a.kind == 4) {
        const el = end_line orelse return abi.ERR_UNSUPPORTED;
        const sl = nthNamedBefore(list, count, sliceName64(&a.name), a.occ, el) orelse return abi.ERR_NOT_FOUND;
        ps.* = sl;
        pspan.* = if (el > sl) el - sl else 1;
        return abi.OK;
    }
    if (b.kind == 4) {
        const sl = start_line orelse return abi.ERR_UNSUPPORTED;
        const el = nthNamedAfter(list, count, sliceName64(&b.name), b.occ, sl) orelse return abi.ERR_NOT_FOUND;
        ps.* = sl;
        pspan.* = if (el > sl) el - sl else 1;
        return abi.OK;
    }
    if (start_line) |sl| ps.* = sl;
    if (a.kind == 2) pspan.* = a.value;
    if (b.kind == 2) {
        if (a.kind == 2) return abi.ERR_PARSE;
        pspan.* = b.value;
    }
    if (end_line) |el| {
        if (start_line) |sl| {
            pspan.* = if (el > sl) el - sl else 1;
        } else if (a.kind == 2) {
            const sl = el - a.value;
            ps.* = if (sl < 1) 1 else sl;
            pspan.* = if (el > ps.*) el - ps.* else 1;
        } else {
            pend.* = el;
        }
    }
    return abi.OK;
}
export fn if_grid_subgrid_tracks(parent_sizes: ?[*]const f32, parent_count: usize, parent_gap: f32, start_line: c_int, span: c_int, out_sizes: ?[*]f32, out_offsets: ?[*]f32, cap: usize, out_len: ?*usize, out_total: ?*f32) callconv(.c) c_int {
    const sizes = parent_sizes orelse return abi.ERR_INVALID;
    const len_ptr = out_len orelse return abi.ERR_INVALID;
    if (start_line == 0 or span < 1 or parent_count == 0) return abi.ERR_INVALID;
    var start_i: i64 = if (start_line > 0) start_line - 1 else @as(i64, @intCast(parent_count)) + 1 + start_line;
    if (start_i < 0) start_i = 0;
    if (start_i >= @as(i64, @intCast(parent_count))) return abi.ERR_INVALID;
    const start: usize = @intCast(start_i);
    const count: usize = @min(@as(usize, @intCast(span)), parent_count - start);
    if (count > cap and (out_sizes != null or out_offsets != null)) return abi.ERR_INVALID;
    const gap: f64 = if (parent_gap > 0 and parent_gap < 10000000) parent_gap else 0;
    var offset: f64 = 0;
    var total: f64 = 0;
    for (0..count) |i| {
        const raw_size = sizes[start + i];
        const size: f64 = if (raw_size > 0 and raw_size < 10000000) raw_size else 0;
        if (out_sizes) |o| o[i] = @floatCast(size);
        if (out_offsets) |o| o[i] = @floatCast(offset);
        offset += size + gap;
        total += size;
        if (i + 1 < count) total += gap;
    }
    len_ptr.* = count;
    if (out_total) |o| o.* = @floatCast(total);
    return abi.OK;
}
export fn if_grid_subgrid_gap(parent_gap: f32, own_gap: f32, has_own: bool) callconv(.c) f32 {
    const chosen = if (has_own) own_gap else parent_gap;
    return if (chosen > 0 and chosen < 10000000) chosen else 0;
}
export fn if_grid_subgrid_layout(col_parent_sizes: ?[*]const f32, col_parent_count: usize, col_gap: f32, col_start_line: c_int, col_span: c_int, row_parent_sizes: ?[*]const f32, row_parent_count: usize, row_gap: f32, row_start_line: c_int, row_span: c_int, items: ?[*]const Item, nitems: usize, params: ?*const Params, out: ?[*]Rect, col_sizes: ?[*]f32, col_cap: usize, row_sizes: ?[*]f32, row_cap: usize, out_ncols: ?*usize, out_nrows: ?*usize) callconv(.c) c_int {
    const par = params orelse return abi.ERR_INVALID;
    var col_tracks: [512]Track = undefined;
    var row_tracks: [512]Track = undefined;
    var ncols: usize = 0;
    var nrows: usize = 0;
    var par2 = par.*;
    if (col_parent_sizes != null) {
        var sizes_buf: [512]f32 = undefined;
        var total: f32 = 0;
        const rc = if_grid_subgrid_tracks(col_parent_sizes, col_parent_count, col_gap, col_start_line, col_span, &sizes_buf, null, 512, &ncols, &total);
        if (rc != abi.OK) return rc;
        for (0..ncols) |k| {
            col_tracks[k] = defaultTrack();
            col_tracks[k].kind = K_PX;
            col_tracks[k].value = sizes_buf[k];
        }
        par2.gap_x = if (col_gap > 0 and col_gap < 10000000) col_gap else 0;
        if (par2.container_w <= 0) par2.container_w = total;
    }
    if (row_parent_sizes != null) {
        var sizes_buf: [512]f32 = undefined;
        var total: f32 = 0;
        const rc = if_grid_subgrid_tracks(row_parent_sizes, row_parent_count, row_gap, row_start_line, row_span, &sizes_buf, null, 512, &nrows, &total);
        if (rc != abi.OK) return rc;
        for (0..nrows) |k| {
            row_tracks[k] = defaultTrack();
            row_tracks[k].kind = K_PX;
            row_tracks[k].value = sizes_buf[k];
        }
        par2.gap_y = if (row_gap > 0 and row_gap < 10000000) row_gap else 0;
        if (par2.container_h <= 0) par2.container_h = total;
    }
    return if_grid_layout(if (ncols > 0) &col_tracks else null, ncols, if (nrows > 0) &row_tracks else null, nrows, items, nitems, &par2, out, col_sizes, col_cap, row_sizes, row_cap, out_ncols, out_nrows);
}
export fn if_grid_parse_template(s: ?[*:0]const u8, font_size: f32, areas: ?[*]Area, area_cap: usize, out_nareas: ?*usize, row_tracks: ?[*]Track, row_cap: usize, out_nrows: ?*usize, col_tracks: ?[*]Track, col_cap: usize, out_ncols: ?*usize) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    const whole = trimSlice(text[0..c.strlen(text)]);
    if (whole.len == 0 or eqCiSlice(whole, "none")) {
        if (out_nareas) |o| o.* = 0;
        if (out_nrows) |o| o.* = 0;
        if (out_ncols) |o| o.* = 0;
        return abi.OK;
    }
    var slash: ?usize = null;
    var depth: i32 = 0;
    var quote: u8 = 0;
    for (whole, 0..) |ch, i| {
        if (quote != 0) {
            if (ch == quote) quote = 0;
            continue;
        }
        if (ch == '"' or ch == '\'') quote = ch;
        if (ch == '(' or ch == '[') depth += 1;
        if (ch == ')' or ch == ']') depth -= 1;
        if (ch == '/' and depth == 0) {
            slash = i;
            break;
        }
    }
    const rows_part = if (slash) |i| trimSlice(whole[0..i]) else whole;
    const cols_part = if (slash) |i| trimSlice(whole[i + 1 ..]) else "";
    var areas_buf: abi.Buf = undefined;
    if_buf_init(&areas_buf);
    defer if_buf_free(&areas_buf);
    var row_sizes: [128]Track = undefined;
    var nrow_sizes: usize = 0;
    var i: usize = 0;
    var saw_area = false;
    while (i < rows_part.len) {
        while (i < rows_part.len and isSpace(rows_part[i])) i += 1;
        if (i >= rows_part.len) break;
        if (rows_part[i] == '"' or rows_part[i] == '\'') {
            const q = rows_part[i];
            const start = i;
            i += 1;
            while (i < rows_part.len and rows_part[i] != q) i += 1;
            if (i >= rows_part.len) return abi.ERR_PARSE;
            i += 1;
            _ = if_buf_append(&areas_buf, rows_part[start..i].ptr, i - start);
            _ = if_buf_append_char(&areas_buf, ' ');
            saw_area = true;
            var j = i;
            while (j < rows_part.len and isSpace(rows_part[j])) j += 1;
            if (j < rows_part.len and rows_part[j] != '"' and rows_part[j] != '\'' and rows_part[j] != '[') {
                var token_buf: [256]u8 = undefined;
                var token_len: usize = 0;
                var d: i32 = 0;
                while (j < rows_part.len) {
                    const ch = rows_part[j];
                    if (ch == '(') d += 1;
                    if (ch == ')') d -= 1;
                    if (d == 0 and (isSpace(ch) or ch == '"' or ch == '\'')) break;
                    if (token_len + 1 >= token_buf.len) return abi.ERR_INVALID;
                    token_buf[token_len] = ch;
                    token_len += 1;
                    j += 1;
                }
                token_buf[token_len] = 0;
                var parsed: [4]Track = undefined;
                var nparsed: usize = 0;
                const rc = parseTracksImpl(@ptrCast(&token_buf), font_size, -1, 0, &parsed, parsed.len, &nparsed);
                if (rc != abi.OK or nparsed != 1) return abi.ERR_PARSE;
                if (nrow_sizes >= row_sizes.len) return abi.ERR_INVALID;
                row_sizes[nrow_sizes] = parsed[0];
                nrow_sizes += 1;
                i = j;
            } else {
                if (nrow_sizes >= row_sizes.len) return abi.ERR_INVALID;
                row_sizes[nrow_sizes] = defaultTrack();
                nrow_sizes += 1;
                i = j;
            }
            continue;
        }
        if (rows_part[i] == '[') {
            while (i < rows_part.len and rows_part[i] != ']') i += 1;
            if (i < rows_part.len) i += 1;
            continue;
        }
        var token_buf: [512]u8 = undefined;
        var token_len: usize = 0;
        var d: i32 = 0;
        while (i < rows_part.len) {
            const ch = rows_part[i];
            if (ch == '(') d += 1;
            if (ch == ')') d -= 1;
            if (d == 0 and isSpace(ch)) break;
            if (token_len + 1 >= token_buf.len) return abi.ERR_INVALID;
            token_buf[token_len] = ch;
            token_len += 1;
            i += 1;
        }
        token_buf[token_len] = 0;
        if (eqCiSlice(token_buf[0..token_len], "repeat")) return abi.ERR_UNSUPPORTED;
        var parsed: [4]Track = undefined;
        var nparsed: usize = 0;
        const rc = parseTracksImpl(@ptrCast(&token_buf), font_size, -1, 0, &parsed, parsed.len, &nparsed);
        if (rc != abi.OK) return rc;
        for (0..nparsed) |k| {
            if (nrow_sizes >= row_sizes.len) return abi.ERR_INVALID;
            row_sizes[nrow_sizes] = parsed[k];
            nrow_sizes += 1;
        }
    }
    if (saw_area) {
        const areas_text = if_buf_cstr(&areas_buf) orelse return abi.ERR_OOM;
        var nareas: usize = 0;
        var area_rows: usize = 0;
        var area_cols: usize = 0;
        const rc = if_grid_parse_template_areas(areas_text, areas, area_cap, &nareas, &area_rows, &area_cols);
        if (rc != abi.OK) return rc;
        if (out_nareas) |o| o.* = nareas;
        if (nrow_sizes != area_rows) return abi.ERR_PARSE;
    } else if (out_nareas) |o| o.* = 0;
    if (row_tracks) |arr| {
        if (nrow_sizes > row_cap) return abi.ERR_INVALID;
        for (0..nrow_sizes) |k| arr[k] = row_sizes[k];
    }
    if (out_nrows) |o| o.* = nrow_sizes;
    if (cols_part.len > 0) {
        var cols_buf: [4096]u8 = undefined;
        if (cols_part.len >= cols_buf.len) return abi.ERR_INVALID;
        @memcpy(cols_buf[0..cols_part.len], cols_part);
        cols_buf[cols_part.len] = 0;
        var ncols: usize = 0;
        const rc = parseTracksImpl(@ptrCast(&cols_buf), font_size, -1, 0, col_tracks, col_cap, &ncols);
        if (rc != abi.OK) return rc;
        if (out_ncols) |o| o.* = ncols;
    } else if (out_ncols) |o| o.* = 0;
    return abi.OK;
}
export fn if_fit_content_width(min_content: f32, max_content: f32, available: f32) callconv(.c) f32 {
    const mn = @max(0, min_content);
    const mx = @max(mn, max_content);
    if (available < 0) return mx;
    return @min(mx, @max(mn, available));
}
export fn if_shrink_to_fit_width(min_content: f32, preferred: f32, available: f32) callconv(.c) f32 {
    return if_fit_content_width(min_content, preferred, available);
}
const FlexItem = extern struct {
    basis: f32,
    grow: f32,
    shrink: f32,
    min_main: f32,
    max_main: f32,
    cross_size: f32,
    min_cross: f32,
    max_cross: f32,
    margin_main_start: f32,
    margin_main_end: f32,
    margin_cross_start: f32,
    margin_cross_end: f32,
    order: c_int,
    align_self: c_int,
    baseline: f32,
};
const FlexParams = extern struct {
    container_main: f32,
    container_cross: f32,
    gap_main: f32,
    gap_cross: f32,
    wrap: c_int,
    main_reverse: bool,
    justify_content: c_int,
    align_content: c_int,
    align_items: c_int,
};
const FlexRect = extern struct { main_pos: f32, cross_pos: f32, main_size: f32, cross_size: f32, line: c_int };
fn flexClamp(v: f64, mn: f64, mx: f64) f64 {
    var result = v;
    if (result < mn) result = mn;
    if (mx >= 0 and result > mx) result = mx;
    if (result < mn) result = mn;
    return result;
}
fn flexFin(v: f32, fallback: f64) f64 {
    if (v != v) return fallback;
    if (v > 10000000) return 10000000;
    if (v < -10000000) return -10000000;
    return v;
}
fn flexMargin(v: f32) f64 {
    if (v != v) return 0;
    return flexFin(v, 0);
}
fn flexGrowOf(it: FlexItem) f64 {
    const g = flexFin(it.grow, 0);
    return if (g > 0) g else 0;
}
fn flexShrinkOf(it: FlexItem) f64 {
    const s = flexFin(it.shrink, 0);
    return if (s > 0) s else 0;
}
export fn if_flex_auto_margin() callconv(.c) f32 {
    const bits: u32 = 0x7fc00000;
    return @bitCast(bits);
}
export fn if_flex_layout(items: ?[*]const FlexItem, count: usize, params: ?*const FlexParams, out: ?[*]FlexRect, out_lines: ?*usize, out_main_used: ?*f32, out_cross_used: ?*f32) callconv(.c) c_int {
    const par = params orelse return abi.ERR_INVALID;
    if (count > 0 and (items == null or out == null)) return abi.ERR_INVALID;
    if (count > 100000) return abi.ERR_INVALID;
    if (out_lines) |o| o.* = 0;
    if (out_main_used) |o| o.* = 0;
    if (out_cross_used) |o| o.* = 0;
    if (count == 0) return abi.OK;
    const list = items.?;
    const order_raw = c.malloc(count * @sizeOf(usize)) orelse return abi.ERR_OOM;
    defer c.free(order_raw);
    const order: [*]usize = @ptrCast(@alignCast(order_raw));
    for (0..count) |i| order[i] = i;
    const tmp_raw = c.malloc(count * @sizeOf(usize)) orelse return abi.ERR_OOM;
    defer c.free(tmp_raw);
    const tmp: [*]usize = @ptrCast(@alignCast(tmp_raw));
    var width: usize = 1;
    while (width < count) : (width *= 2) {
        var lo: usize = 0;
        while (lo < count) : (lo += width * 2) {
            const mid = @min(lo + width, count);
            const hi = @min(lo + width * 2, count);
            var a = lo;
            var b = mid;
            var k = lo;
            while (a < mid and b < hi) : (k += 1) {
                const ka = order[a];
                const kb = order[b];
                if (list[ka].order < list[kb].order or (list[ka].order == list[kb].order and ka < kb)) {
                    tmp[k] = ka;
                    a += 1;
                } else {
                    tmp[k] = kb;
                    b += 1;
                }
            }
            while (a < mid) : (a += 1) { tmp[k] = order[a]; k += 1; }
            while (b < hi) : (b += 1) { tmp[k] = order[b]; k += 1; }
            for (lo..hi) |i| order[i] = tmp[i];
        }
    }
    const sizes = allocF64(count) orelse return abi.ERR_OOM;
    defer c.free(sizes);
    const hypothetical = allocF64(count) orelse return abi.ERR_OOM;
    defer c.free(hypothetical);
    for (0..count) |k| {
        const it = list[k];
        const mn = @max(0, flexFin(it.min_main, 0));
        hypothetical[k] = flexClamp(@max(0, flexFin(it.basis, 0)), mn, flexFin(it.max_main, -1));
        sizes[k] = hypothetical[k];
    }
    const container_main: f64 = if (!(par.container_main >= 0)) -1 else @min(@as(f64, par.container_main), 10000000);
    const container_cross: f64 = if (!(par.container_cross >= 0)) -1 else @min(@as(f64, par.container_cross), 10000000);
    const gap_main: f64 = @max(0, flexFin(par.gap_main, 0));
    const gap_cross: f64 = @max(0, flexFin(par.gap_cross, 0));
    const line_starts_raw = c.malloc((count + 1) * @sizeOf(usize)) orelse return abi.ERR_OOM;
    defer c.free(line_starts_raw);
    const line_starts: [*]usize = @ptrCast(@alignCast(line_starts_raw));
    var nlines: usize = 0;
    var pos: usize = 0;
    while (pos < count) {
        line_starts[nlines] = pos;
        nlines += 1;
        if (par.wrap == 0 or container_main < 0) {
            pos = count;
            break;
        }
        var line_total: f64 = 0;
        var end = pos;
        while (end < count) {
            const k = order[end];
            const outer = hypothetical[k] + flexMargin(list[k].margin_main_start) + flexMargin(list[k].margin_main_end);
            const add = outer + if (end > pos) gap_main else 0;
            if (end > pos and line_total + add > container_main + 0.01) break;
            line_total += add;
            end += 1;
        }
        if (end == pos) end = pos + 1;
        pos = end;
    }
    line_starts[nlines] = count;
    const line_cross = allocF64(nlines) orelse return abi.ERR_OOM;
    defer c.free(line_cross);
    const line_main_used = allocF64(nlines) orelse return abi.ERR_OOM;
    defer c.free(line_main_used);
    const line_auto_share = allocF64(nlines) orelse return abi.ERR_OOM;
    defer c.free(line_auto_share);
    for (0..nlines) |line| line_auto_share[line] = 0;
    var max_main_used: f64 = 0;
    for (0..nlines) |line| {
        const start = line_starts[line];
        const end = line_starts[line + 1];
        const n_in_line = end - start;
        const gaps = if (n_in_line > 1) gap_main * @as(f64, @floatFromInt(n_in_line - 1)) else 0;
        var margins: f64 = 0;
        var sum_hypo: f64 = 0;
        var n_auto_main: usize = 0;
        for (start..end) |oi| {
            const k = order[oi];
            margins += flexMargin(list[k].margin_main_start) + flexMargin(list[k].margin_main_end);
            if (list[k].margin_main_start != list[k].margin_main_start) n_auto_main += 1;
            if (list[k].margin_main_end != list[k].margin_main_end) n_auto_main += 1;
            sum_hypo += hypothetical[k];
        }
        if (container_main >= 0) {
            const free_space = container_main - gaps - margins - sum_hypo;
            if (free_space > 0.001) {
                const frozen_raw = c.calloc(count, 1) orelse return abi.ERR_OOM;
                defer c.free(frozen_raw);
                const frozen: [*]u8 = @ptrCast(frozen_raw);
                var remaining = free_space;
                var guard: usize = 0;
                while (guard < n_in_line + 2) : (guard += 1) {
                    var grow_sum: f64 = 0;
                    for (start..end) |oi| {
                        const k = order[oi];
                        if (frozen[k] == 0) grow_sum += flexGrowOf(list[k]);
                    }
                    if (grow_sum <= 0 or remaining <= 0.001) break;
                    const distributable = if (grow_sum < 1) @min(remaining, free_space * grow_sum) else remaining;
                    var froze_any = false;
                    for (start..end) |oi| {
                        const k = order[oi];
                        if (frozen[k] != 0 or flexGrowOf(list[k]) <= 0) continue;
                        const target = hypothetical[k] + distributable * flexGrowOf(list[k]) / grow_sum;
                        const clamped = flexClamp(target, @max(0, flexFin(list[k].min_main, 0)), flexFin(list[k].max_main, -1));
                        if (clamped < target - 0.001) {
                            sizes[k] = clamped;
                            frozen[k] = 1;
                            froze_any = true;
                        }
                    }
                    if (!froze_any) {
                        for (start..end) |oi| {
                            const k = order[oi];
                            if (frozen[k] != 0 or flexGrowOf(list[k]) <= 0) continue;
                            sizes[k] = hypothetical[k] + distributable * flexGrowOf(list[k]) / grow_sum;
                        }
                        break;
                    }
                    remaining = free_space;
                    for (start..end) |oi| {
                        const k = order[oi];
                        if (frozen[k] != 0) remaining -= sizes[k] - hypothetical[k];
                    }
                }
            } else if (free_space < -0.001) {
                const initial_excess = -free_space;
                const frozen_raw = c.calloc(count, 1) orelse return abi.ERR_OOM;
                defer c.free(frozen_raw);
                const frozen: [*]u8 = @ptrCast(frozen_raw);
                var guard: usize = 0;
                while (guard < n_in_line + 2) : (guard += 1) {
                    var current_total: f64 = gaps + margins;
                    for (start..end) |oi| current_total += sizes[order[oi]];
                    const excess = current_total - container_main;
                    if (excess <= 0.001) break;
                    var weight_sum: f64 = 0;
                    var shrink_sum: f64 = 0;
                    for (start..end) |oi| {
                        const k = order[oi];
                        if (frozen[k] == 0) {
                            weight_sum += flexShrinkOf(list[k]) * hypothetical[k];
                            shrink_sum += flexShrinkOf(list[k]);
                        }
                    }
                    if (weight_sum <= 0) break;
                    const distributable = if (shrink_sum < 1) @min(excess, initial_excess * shrink_sum) else excess;
                    var froze_any = false;
                    for (start..end) |oi| {
                        const k = order[oi];
                        if (frozen[k] != 0 or flexShrinkOf(list[k]) <= 0) continue;
                        const cut = distributable * (flexShrinkOf(list[k]) * hypothetical[k]) / weight_sum;
                        const target = hypothetical[k] - cut;
                        const clamped = flexClamp(target, @max(0, flexFin(list[k].min_main, 0)), flexFin(list[k].max_main, -1));
                        if (clamped > target + 0.001) {
                            sizes[k] = clamped;
                            frozen[k] = 1;
                            froze_any = true;
                        }
                    }
                    if (!froze_any) {
                        for (start..end) |oi| {
                            const k = order[oi];
                            if (frozen[k] != 0 or flexShrinkOf(list[k]) <= 0) continue;
                            const cut = distributable * (flexShrinkOf(list[k]) * hypothetical[k]) / weight_sum;
                            sizes[k] = flexClamp(hypothetical[k] - cut, @max(0, flexFin(list[k].min_main, 0)), flexFin(list[k].max_main, -1));
                        }
                        break;
                    }
                }
            }
        }
        var used_main: f64 = gaps + margins;
        var cross: f64 = 0;
        var max_baseline: f64 = 0;
        var max_below_baseline: f64 = 0;
        for (start..end) |oi| {
            const k = order[oi];
            used_main += sizes[k];
            const align_self = alignBase(if (list[k].align_self >= 0) list[k].align_self else par.align_items);
            var item_cross: f64 = 0;
            if (list[k].cross_size >= 0 and list[k].cross_size == list[k].cross_size) {
                item_cross = flexClamp(list[k].cross_size, @max(0, flexFin(list[k].min_cross, 0)), flexFin(list[k].max_cross, -1));
            } else {
                item_cross = flexClamp(0, @max(0, flexFin(list[k].min_cross, 0)), flexFin(list[k].max_cross, -1));
            }
            const outer_cross = item_cross + flexMargin(list[k].margin_cross_start) + flexMargin(list[k].margin_cross_end);
            if ((align_self == 7 or align_self == 8) and list[k].baseline >= 0 and list[k].baseline < 10000000) {
                const above = flexMargin(list[k].margin_cross_start) + list[k].baseline;
                const below = outer_cross - above;
                if (above > max_baseline) max_baseline = above;
                if (below > max_below_baseline) max_below_baseline = below;
            } else if (outer_cross > cross) {
                cross = outer_cross;
            }
        }
        if (max_baseline + max_below_baseline > cross) cross = max_baseline + max_below_baseline;
        if (cross < 0) cross = 0;
        line_cross[line] = cross;
        if (container_main >= 0 and n_auto_main > 0) {
            const leftover = container_main - used_main;
            if (leftover > 0) {
                line_auto_share[line] = leftover / @as(f64, @floatFromInt(n_auto_main));
                used_main = container_main;
            }
        }
        line_main_used[line] = used_main;
        if (used_main > max_main_used) max_main_used = used_main;
    }
    var total_cross: f64 = 0;
    for (0..nlines) |line| total_cross += line_cross[line];
    if (nlines > 1) total_cross += gap_cross * @as(f64, @floatFromInt(nlines - 1));
    var cross_start: f64 = 0;
    var cross_extra_gap: f64 = 0;
    if (container_cross >= 0) {
        const leftover = container_cross - total_cross;
        if (nlines == 1 and par.wrap == 0) {
            line_cross[0] = container_cross;
            total_cross = container_cross;
        } else if (leftover > 0) {
            if (alignBase(par.align_content) == AL_CENTER) {
                cross_start = leftover / 2;
            } else if (alignBase(par.align_content) == AL_END or alignBase(par.align_content) == 8) {
                cross_start = leftover;
            } else if (alignBase(par.align_content) == AL_BETWEEN and nlines > 1) {
                cross_extra_gap = leftover / @as(f64, @floatFromInt(nlines - 1));
            } else if (alignBase(par.align_content) == AL_AROUND) {
                const unit = leftover / @as(f64, @floatFromInt(nlines));
                cross_start = unit / 2;
                cross_extra_gap = unit;
            } else if (alignBase(par.align_content) == AL_EVENLY) {
                const unit = leftover / @as(f64, @floatFromInt(nlines + 1));
                cross_start = unit;
                cross_extra_gap = unit;
            } else if (alignBase(par.align_content) == AL_STRETCH) {
                const share = leftover / @as(f64, @floatFromInt(nlines));
                for (0..nlines) |line| line_cross[line] += share;
                total_cross = container_cross;
            }
        } else if (leftover < 0 and !alignSafe(par.align_content)) {
            if (alignBase(par.align_content) == AL_CENTER or alignBase(par.align_content) == AL_AROUND or alignBase(par.align_content) == AL_EVENLY) {
                cross_start = leftover / 2;
            } else if (alignBase(par.align_content) == AL_END or alignBase(par.align_content) == 8) {
                cross_start = leftover;
            }
        }
    }
    const line_offsets = allocF64(nlines) orelse return abi.ERR_OOM;
    defer c.free(line_offsets);
    {
        var cursor = cross_start;
        for (0..nlines) |line| {
            line_offsets[line] = cursor;
            cursor += line_cross[line] + gap_cross + cross_extra_gap;
        }
        if (par.wrap == 2) {
            const span = if (container_cross >= 0) container_cross else total_cross;
            for (0..nlines) |line| {
                line_offsets[line] = span - (line_offsets[line] + line_cross[line]);
            }
        }
    }
    for (0..nlines) |line| {
        const start = line_starts[line];
        const end = line_starts[line + 1];
        const n_in_line = end - start;
        var main_start: f64 = 0;
        var extra_gap: f64 = 0;
        if (container_main >= 0 and line_auto_share[line] <= 0) {
            const leftover = container_main - line_main_used[line];
            const jc = alignBase(par.justify_content);
            const jc_safe = alignSafe(par.justify_content);
            if (jc == AL_CENTER) {
                main_start = if (jc_safe and leftover < 0) 0 else leftover / 2;
            } else if (jc == AL_END or jc == 8) {
                main_start = if (jc_safe and leftover < 0) 0 else leftover;
            } else if (leftover > 0) {
                if (jc == AL_BETWEEN and n_in_line > 1) {
                    extra_gap = leftover / @as(f64, @floatFromInt(n_in_line - 1));
                } else if (jc == AL_AROUND) {
                    const unit = leftover / @as(f64, @floatFromInt(n_in_line));
                    main_start = unit / 2;
                    extra_gap = unit;
                } else if (jc == AL_EVENLY) {
                    const unit = leftover / @as(f64, @floatFromInt(n_in_line + 1));
                    main_start = unit;
                    extra_gap = unit;
                }
            } else if (leftover < 0 and (jc == AL_AROUND or jc == AL_EVENLY)) {
                main_start = if (jc_safe) 0 else leftover / 2;
            }
        }
        var max_baseline: f64 = 0;
        for (start..end) |oi| {
            const k = order[oi];
            const align_self = alignBase(if (list[k].align_self >= 0) list[k].align_self else par.align_items);
            if ((align_self == 7 or align_self == 8) and list[k].baseline >= 0 and list[k].baseline < 10000000) {
                const above = flexMargin(list[k].margin_cross_start) + list[k].baseline;
                if (above > max_baseline) max_baseline = above;
            }
        }
        var cursor = main_start;
        for (start..end) |oi| {
            const k = order[oi];
            const it = list[k];
            const margin_start: f64 = if (it.margin_main_start != it.margin_main_start) line_auto_share[line] else flexMargin(it.margin_main_start);
            const margin_end: f64 = if (it.margin_main_end != it.margin_main_end) line_auto_share[line] else flexMargin(it.margin_main_end);
            var main_pos = cursor + margin_start;
            if (par.main_reverse and container_main >= 0) {
                main_pos = container_main - (cursor + margin_start + sizes[k]);
            }
            cursor += margin_start + sizes[k] + margin_end + gap_main + extra_gap;
            const align_self_raw = if (it.align_self >= 0) it.align_self else par.align_items;
            var align_self = alignBase(align_self_raw);
            if (par.wrap == 2) {
                if (align_self == AL_START) align_self = AL_END else if (align_self == AL_END) align_self = AL_START;
            }
            const cross_auto_start = it.margin_cross_start != it.margin_cross_start;
            const cross_auto_end = it.margin_cross_end != it.margin_cross_end;
            const has_cross_auto = cross_auto_start or cross_auto_end;
            var item_cross: f64 = 0;
            if (it.cross_size >= 0 and it.cross_size == it.cross_size) {
                item_cross = flexClamp(it.cross_size, @max(0, flexFin(it.min_cross, 0)), flexFin(it.max_cross, -1));
            } else if (align_self == AL_STRETCH and !has_cross_auto) {
                item_cross = flexClamp(line_cross[line] - flexMargin(it.margin_cross_start) - flexMargin(it.margin_cross_end), @max(0, flexFin(it.min_cross, 0)), flexFin(it.max_cross, -1));
            } else {
                item_cross = flexClamp(0, @max(0, flexFin(it.min_cross, 0)), flexFin(it.max_cross, -1));
            }
            const outer_cross = item_cross + flexMargin(it.margin_cross_start) + flexMargin(it.margin_cross_end);
            var cross_pos = line_offsets[line] + flexMargin(it.margin_cross_start);
            if (has_cross_auto) {
                const free_cross = line_cross[line] - outer_cross;
                const n_auto: f64 = @as(f64, @floatFromInt(@as(usize, @intFromBool(cross_auto_start)) + @as(usize, @intFromBool(cross_auto_end))));
                const share = if (free_cross > 0) free_cross / n_auto else 0;
                const resolved_start = if (cross_auto_start) share else flexMargin(it.margin_cross_start);
                cross_pos = line_offsets[line] + resolved_start;
            } else if (align_self == AL_CENTER) {
                cross_pos = line_offsets[line] + (line_cross[line] - outer_cross) / 2 + flexMargin(it.margin_cross_start);
                if (alignSafe(align_self_raw) and outer_cross > line_cross[line]) cross_pos = line_offsets[line] + flexMargin(it.margin_cross_start);
            } else if (align_self == AL_END) {
                cross_pos = line_offsets[line] + line_cross[line] - outer_cross + flexMargin(it.margin_cross_start);
                if (alignSafe(align_self_raw) and outer_cross > line_cross[line]) cross_pos = line_offsets[line] + flexMargin(it.margin_cross_start);
            } else if ((align_self == 7 or align_self == 8) and it.baseline >= 0 and it.baseline < 10000000) {
                const rel = max_baseline - it.baseline;
                cross_pos = line_offsets[line] + if (par.wrap == 2) line_cross[line] - rel - item_cross else rel;
            }
            out.?[k] = .{
                .main_pos = @floatCast(main_pos),
                .cross_pos = @floatCast(cross_pos),
                .main_size = @floatCast(sizes[k]),
                .cross_size = @floatCast(item_cross),
                .line = @intCast(line),
            };
        }
    }
    if (out_lines) |o| o.* = nlines;
    if (out_main_used) |o| o.* = @floatCast(max_main_used);
    if (out_cross_used) |o| o.* = @floatCast(total_cross);
    return abi.OK;
}
export fn if_flex_measure(items: ?[*]const FlexItem, count: usize, params: ?*const FlexParams, available_main: f32, out_main: ?*f32, out_cross: ?*f32) callconv(.c) c_int {
    const par_in = params orelse return abi.ERR_INVALID;
    if (count == 0) {
        if (out_main) |o| o.* = 0;
        if (out_cross) |o| o.* = 0;
        return abi.OK;
    }
    const rects_raw = c.malloc(count * @sizeOf(FlexRect)) orelse return abi.ERR_OOM;
    defer c.free(rects_raw);
    const rects: [*]FlexRect = @ptrCast(@alignCast(rects_raw));
    var par = par_in.*;
    var min_content: f64 = 0;
    var max_content: f64 = 0;
    if (items) |list| {
        for (0..count) |k| {
            const hypo = flexClamp(@max(0, flexFin(list[k].basis, 0)), @max(0, flexFin(list[k].min_main, 0)), flexFin(list[k].max_main, -1));
            const fixed_margins = flexMargin(list[k].margin_main_start) + flexMargin(list[k].margin_main_end);
            const outer = hypo + fixed_margins;
            const min_outer = @max(0, flexFin(list[k].min_main, 0)) + fixed_margins;
            if (par.wrap == 0) {
                min_content += min_outer;
            } else if (min_outer > min_content) {
                min_content = min_outer;
            }
            max_content += outer;
        }
        if (count > 1 and par.gap_main > 0) {
            const gap_total = par.gap_main * @as(f64, @floatFromInt(count - 1));
            max_content += gap_total;
            if (par.wrap == 0) min_content += gap_total;
        }
        if (min_content < 0) min_content = 0;
        if (max_content < min_content) max_content = min_content;
    }
    par.container_main = @floatCast(if_fit_content_width(@floatCast(min_content), @floatCast(max_content), available_main));
    var lines: usize = 0;
    var main_used: f32 = 0;
    var cross_used: f32 = 0;
    const rc = if_flex_layout(items, count, &par, rects, &lines, &main_used, &cross_used);
    if (rc != abi.OK) return rc;
    if (out_main) |o| o.* = @min(par.container_main, @max(main_used, @as(f32, @floatCast(min_content))));
    if (out_cross) |o| o.* = cross_used;
    return abi.OK;
}
const TableCell = extern struct {
    row: c_int,
    col: c_int,
    row_span: c_int,
    col_span: c_int,
    min_w: f32,
    max_w: f32,
    specified_w: f32,
    percent_w: f32,
    content_h: f32,
    specified_h: f32,
};
const TableParams = extern struct {
    container_w: f32,
    border_spacing_x: f32,
    border_spacing_y: f32,
    fixed_layout: bool,
    ncols: c_int,
    nrows: c_int,
};
const TableRect = extern struct { x: f32, y: f32, w: f32, h: f32 };
export fn if_table_layout(cells: ?[*]const TableCell, count: usize, params: ?*const TableParams, out: ?[*]TableRect, col_widths: ?[*]f32, col_cap: usize, row_heights: ?[*]f32, row_cap: usize, out_ncols: ?*usize, out_nrows: ?*usize, out_total_w: ?*f32, out_total_h: ?*f32) callconv(.c) c_int {
    const par_in = params orelse return abi.ERR_INVALID;
    if (count > 0 and (cells == null or out == null)) return abi.ERR_INVALID;
    if (count > 100000) return abi.ERR_INVALID;
    if (par_in.ncols > 100000 or par_in.nrows > 100000) return abi.ERR_INVALID;
    var par_storage = par_in.*;
    par_storage.container_w = @floatCast(finiteSize(par_storage.container_w));
    par_storage.border_spacing_x = @floatCast(finiteSize(par_storage.border_spacing_x));
    par_storage.border_spacing_y = @floatCast(finiteSize(par_storage.border_spacing_y));
    const par = &par_storage;
    if (cells) |list0| {
        for (0..count) |i| {
            const ce: i64 = @as(i64, @max(0, list0[i].col)) + @as(i64, @max(1, list0[i].col_span));
            const re: i64 = @as(i64, @max(0, list0[i].row)) + @as(i64, @max(1, list0[i].row_span));
            if (ce > 100000 or re > 100000) return abi.ERR_INVALID;
        }
    }
    var ncols: usize = if (par.ncols > 0) @intCast(par.ncols) else 0;
    var nrows: usize = if (par.nrows > 0) @intCast(par.nrows) else 0;
    if (cells) |list| {
        for (0..count) |i| {
            const col_end: usize = @intCast(@max(0, list[i].col) + @max(1, list[i].col_span));
            const row_end: usize = @intCast(@max(0, list[i].row) + @max(1, list[i].row_span));
            if (col_end > ncols) ncols = col_end;
            if (row_end > nrows) nrows = row_end;
        }
    }
    if (out_ncols) |o| o.* = ncols;
    if (out_nrows) |o| o.* = nrows;
    if (col_widths != null and col_cap < ncols) return abi.ERR_INVALID;
    if (row_heights != null and row_cap < nrows) return abi.ERR_INVALID;
    if (ncols == 0 or nrows == 0) {
        if (out_total_w) |o| o.* = 0;
        if (out_total_h) |o| o.* = 0;
        return abi.OK;
    }
    const col_min = allocF64(ncols) orelse return abi.ERR_OOM;
    defer c.free(col_min);
    const col_max = allocF64(ncols) orelse return abi.ERR_OOM;
    defer c.free(col_max);
    const col_width = allocF64(ncols) orelse return abi.ERR_OOM;
    defer c.free(col_width);
    const col_percent = allocF64(ncols) orelse return abi.ERR_OOM;
    defer c.free(col_percent);
    for (0..ncols) |i| col_percent[i] = -1;
    const list = cells.?;
    if (par.fixed_layout) {
        for (0..count) |i| {
            if (list[i].row != 0) continue;
            const col: usize = @intCast(@max(0, list[i].col));
            const span: usize = @intCast(@max(1, list[i].col_span));
            if (list[i].specified_w >= 0) {
                const share = finiteSize(list[i].specified_w) / @as(f64, @floatFromInt(span));
                for (0..span) |j| if (col + j < ncols) {
                    col_width[col + j] = share;
                    col_min[col + j] = share;
                    col_max[col + j] = share;
                };
            } else if (list[i].percent_w >= 0 and par.container_w > 0) {
                const share = @as(f64, par.container_w) * finiteSize(list[i].percent_w) / 100.0 / @as(f64, @floatFromInt(span));
                for (0..span) |j| if (col + j < ncols) {
                    col_width[col + j] = share;
                    col_min[col + j] = share;
                    col_max[col + j] = share;
                };
            }
        }
        var specified_total: f64 = 0;
        var unspecified: usize = 0;
        for (0..ncols) |i| {
            if (col_width[i] > 0) specified_total += col_width[i] else unspecified += 1;
        }
        const spacing: f64 = if (par.border_spacing_x > 0) par.border_spacing_x * @as(f64, @floatFromInt(ncols + 1)) else 0;
        if (unspecified > 0) {
            const each = if (par.container_w > specified_total + spacing) (par.container_w - specified_total - spacing) / @as(f64, @floatFromInt(unspecified)) else 0;
            for (0..ncols) |i| if (col_width[i] == 0) {
                col_width[i] = each;
                col_min[i] = each;
                col_max[i] = each;
            };
        }
    } else {
        var max_span: usize = 1;
        for (0..count) |i| {
            const span: usize = @intCast(@max(1, list[i].col_span));
            if (span > max_span) max_span = span;
        }
        var span_pass: usize = 1;
        while (span_pass <= max_span) : (span_pass += 1) {
            for (0..count) |i| {
                const span: usize = @intCast(@max(1, list[i].col_span));
                if (span != span_pass) continue;
                const col: usize = @intCast(@max(0, list[i].col));
                var cell_min: f64 = finiteSize(list[i].min_w);
                var cell_max: f64 = @max(cell_min, finiteSize(list[i].max_w));
                if (list[i].specified_w >= 0) {
                    cell_min = @max(cell_min, finiteSize(list[i].specified_w));
                    cell_max = @max(cell_max, finiteSize(list[i].specified_w));
                }
                if (span == 1) {
                    if (cell_min > col_min[col]) col_min[col] = cell_min;
                    if (cell_max > col_max[col]) col_max[col] = cell_max;
                    if (list[i].percent_w >= 0) col_percent[col] = finiteSize(list[i].percent_w);
                } else {
                    var have_min: f64 = 0;
                    var have_max: f64 = 0;
                    for (0..span) |j| {
                        have_min += col_min[col + j];
                        have_max += col_max[col + j];
                    }
                    const spacing: f64 = if (par.border_spacing_x > 0) par.border_spacing_x * @as(f64, @floatFromInt(span - 1)) else 0;
                    if (cell_min > have_min + spacing) {
                        const add = (cell_min - have_min - spacing) / @as(f64, @floatFromInt(span));
                        for (0..span) |j| col_min[col + j] += add;
                    }
                    if (cell_max > have_max + spacing) {
                        const add = (cell_max - have_max - spacing) / @as(f64, @floatFromInt(span));
                        for (0..span) |j| col_max[col + j] += add;
                    }
                }
            }
        }
        for (0..ncols) |i| {
            if (col_max[i] < col_min[i]) col_max[i] = col_min[i];
            col_width[i] = col_max[i];
        }
        const spacing: f64 = if (par.border_spacing_x > 0) par.border_spacing_x * @as(f64, @floatFromInt(ncols + 1)) else 0;
        if (par.container_w > 0) {
            var percent_total: f64 = 0;
            for (0..ncols) |i| {
                if (col_percent[i] >= 0) {
                    const target = par.container_w * col_percent[i] / 100.0;
                    if (target > col_min[i]) {
                        col_width[i] = target;
                        col_max[i] = @max(col_max[i], target);
                    } else {
                        col_width[i] = col_min[i];
                    }
                    percent_total += col_width[i];
                }
            }
            var total: f64 = spacing;
            for (0..ncols) |i| total += col_width[i];
            if (total < par.container_w) {
                var guard: usize = 0;
                while (guard < 64) : (guard += 1) {
                    var current: f64 = spacing;
                    for (0..ncols) |i| current += col_width[i];
                    const free_space = par.container_w - current;
                    if (free_space <= 0.001) break;
                    var weight: f64 = 0;
                    for (0..ncols) |i| {
                        if (col_percent[i] < 0) weight += @max(1, col_max[i]);
                    }
                    if (weight <= 0) {
                        const share = free_space / @as(f64, @floatFromInt(ncols));
                        for (0..ncols) |i| col_width[i] += share;
                        break;
                    }
                    for (0..ncols) |i| {
                        if (col_percent[i] < 0) col_width[i] += free_space * @max(1, col_max[i]) / weight;
                    }
                    break;
                }
            } else if (total > par.container_w) {
                var guard: usize = 0;
                while (guard < 128) : (guard += 1) {
                    var current: f64 = spacing;
                    for (0..ncols) |i| current += col_width[i];
                    const excess = current - par.container_w;
                    if (excess <= 0.001) break;
                    var shrinkable: f64 = 0;
                    for (0..ncols) |i| shrinkable += @max(0, col_width[i] - col_min[i]);
                    if (shrinkable <= 0.001) break;
                    var used: f64 = 0;
                    for (0..ncols) |i| {
                        const room = @max(0, col_width[i] - col_min[i]);
                        const cut = @min(room, excess * room / shrinkable);
                        col_width[i] -= cut;
                        used += cut;
                    }
                    if (used <= 0.001) break;
                }
            }
        }
    }
    const row_height = allocF64(nrows) orelse return abi.ERR_OOM;
    defer c.free(row_height);
    var max_row_span: usize = 1;
    for (0..count) |i| {
        const span: usize = @intCast(@max(1, list[i].row_span));
        if (span > max_row_span) max_row_span = span;
    }
    var rspan_pass: usize = 1;
    while (rspan_pass <= max_row_span) : (rspan_pass += 1) {
        for (0..count) |i| {
            const span: usize = @intCast(@max(1, list[i].row_span));
            if (span != rspan_pass) continue;
            const row: usize = @intCast(@max(0, list[i].row));
            var need: f64 = finiteSize(list[i].content_h);
            if (finiteSize(list[i].specified_h) > need) need = finiteSize(list[i].specified_h);
            if (span == 1) {
                if (need > row_height[row]) row_height[row] = need;
            } else {
                var have: f64 = 0;
                for (0..span) |j| have += row_height[row + j];
                const spacing: f64 = if (par.border_spacing_y > 0) par.border_spacing_y * @as(f64, @floatFromInt(span - 1)) else 0;
                if (need > have + spacing) {
                    const add = (need - have - spacing) / @as(f64, @floatFromInt(span));
                    for (0..span) |j| row_height[row + j] += add;
                }
            }
        }
    }
    const spacing_x: f64 = if (par.border_spacing_x > 0) par.border_spacing_x else 0;
    const spacing_y: f64 = if (par.border_spacing_y > 0) par.border_spacing_y else 0;
    const col_offsets = allocF64(ncols) orelse return abi.ERR_OOM;
    defer c.free(col_offsets);
    const row_offsets = allocF64(nrows) orelse return abi.ERR_OOM;
    defer c.free(row_offsets);
    var cursor: f64 = spacing_x;
    for (0..ncols) |i| {
        col_offsets[i] = cursor;
        cursor += col_width[i] + spacing_x;
    }
    const total_w = cursor;
    cursor = spacing_y;
    for (0..nrows) |i| {
        row_offsets[i] = cursor;
        cursor += row_height[i] + spacing_y;
    }
    const total_h = cursor;
    if (col_widths) |arr| for (0..ncols) |i| {
        arr[i] = @floatCast(col_width[i]);
    };
    if (row_heights) |arr| for (0..nrows) |i| {
        arr[i] = @floatCast(row_height[i]);
    };
    for (0..count) |i| {
        const col: usize = @intCast(@max(0, list[i].col));
        const row: usize = @intCast(@max(0, list[i].row));
        const cspan: usize = @intCast(@max(1, list[i].col_span));
        const rspan: usize = @intCast(@max(1, list[i].row_span));
        var w: f64 = spacing_x * @as(f64, @floatFromInt(cspan - 1));
        for (0..cspan) |j| w += col_width[col + j];
        var h: f64 = spacing_y * @as(f64, @floatFromInt(rspan - 1));
        for (0..rspan) |j| h += row_height[row + j];
        out.?[i] = .{ .x = @floatCast(col_offsets[col]), .y = @floatCast(row_offsets[row]), .w = @floatCast(w), .h = @floatCast(h) };
    }
    if (out_total_w) |o| o.* = @floatCast(total_w);
    if (out_total_h) |o| o.* = @floatCast(total_h);
    return abi.OK;
}

export fn if_grid_is_masonry(s: ?[*:0]const u8) callconv(.c) bool {
    const text = s orelse return false;
    return eqCiSlice(trimSlice(text[0..c.strlen(text)]), "masonry");
}
const MasonryItem = struct {
    span: usize,
    definite: i64,
    track_content: f64,
    track_min: f64 = 0,
    track_max: f64 = 0,
    cross_size: f64,
    track_size_pref: f64,
    self_align: c_int,
    cross_self: c_int = -1,
};
fn masonryPlace(items: [*]const MasonryItem, nitems: usize, sizes: [*]const f64, offsets: [*]const f64, ntracks: usize, gap_track: f64, gap_cross: f64, default_align: c_int, seq: ?[*]const usize, collapsed: ?[*]const u8, out_track_pos: [*]f64, out_cross_pos: [*]f64, out_track_size: [*]f64, out_start: [*]usize) f64 {
    const running = allocF64(ntracks) orelse return 0;
    defer c.free(running);
    for (0..nitems) |si| {
        const i = if (seq) |q| q[si] else si;
        const it = items[i];
        const span = @min(it.span, ntracks);
        var start: usize = 0;
        if (it.definite >= 0) {
            start = @min(@as(usize, @intCast(it.definite)), ntracks - span);
        } else {
            var best: f64 = 1e30;
            var s: usize = 0;
            while (s + span <= ntracks) : (s += 1) {
                if (collapsed) |mask| {
                    var blocked = false;
                    for (0..span) |j| if (mask[s + j] != 0) { blocked = true; };
                    if (blocked) continue;
                }
                var pos: f64 = 0;
                for (0..span) |j| pos = @max(pos, running[s + j]);
                if (pos < best - 0.0001) {
                    best = pos;
                    start = s;
                }
            }
        }
        var cross_pos: f64 = 0;
        for (0..span) |j| cross_pos = @max(cross_pos, running[start + j]);
        var cell: f64 = gap_track * @as(f64, @floatFromInt(span - 1));
        for (0..span) |j| cell += sizes[start + j];
        const self_align_raw = if (it.self_align >= 0) it.self_align else default_align;
        const self_align = alignBase(self_align_raw);
        var track_size: f64 = 0;
        if (it.track_size_pref >= 0) {
            track_size = it.track_size_pref;
        } else if (self_align == AL_STRETCH) {
            track_size = @max(cell, @max(0, it.track_min));
        } else if (it.track_max > 0 or it.track_min > 0) {
            track_size = @max(@max(0, it.track_min), @min(cell, @max(it.track_max, it.track_min)));
        } else {
            track_size = @max(0, it.track_content);
        }
        var track_pos = offsets[start];
        if (self_align == AL_CENTER) {
            track_pos += (cell - track_size) / 2;
        } else if (self_align == AL_END) {
            track_pos += cell - track_size;
        }
        if (alignSafe(self_align_raw) and track_size > cell) track_pos = offsets[start];
        out_track_pos[i] = track_pos;
        out_cross_pos[i] = cross_pos;
        out_track_size[i] = track_size;
        out_start[i] = start;
        for (0..span) |j| running[start + j] = cross_pos + it.cross_size + gap_cross;
    }
    var total: f64 = 0;
    for (0..ntracks) |i| total = @max(total, running[i]);
    if (total > 0) total -= gap_cross;
    return @max(0, total);
}
export fn if_grid_masonry_layout(tracks: ?[*]const Track, ntracks_in: usize, items: ?[*]const Item, nitems: usize, params: ?*const Params, axis: c_int, out: ?[*]Rect, track_sizes: ?[*]f32, track_cap: usize, out_ntracks: ?*usize, out_cross_total: ?*f32) callconv(.c) c_int {
    return masonryLayoutImpl(tracks, ntracks_in, items, nitems, null, null, null, 0, params, axis, out, track_sizes, track_cap, out_ntracks, out_cross_total);
}
fn masonryLayoutImpl(tracks: ?[*]const Track, ntracks_in: usize, items: ?[*]const Item, nitems: usize, ext: ?[*]const ItemExt, ext2: ?[*]const ItemExt2, ext3: ?[*]const ItemExt3, direction: c_int, params: ?*const Params, axis: c_int, out: ?[*]Rect, track_sizes: ?[*]f32, track_cap: usize, out_ntracks: ?*usize, out_cross_total: ?*f32) c_int {
    const par = params orelse return abi.ERR_INVALID;
    const ext2_alloc = if (ext2 == null) ext3ToExt2(ext3, nitems) else null;
    defer if (ext2_alloc) |arr| c.free(arr);
    const ext2_eff: ?[*]const ItemExt2 = if (ext2) |e| e else if (ext2_alloc) |arr| arr else null;
    if (axis != 0 and axis != 1) return abi.ERR_INVALID;
    if (nitems > 0 and (items == null or out == null)) return abi.ERR_INVALID;
    if (ntracks_in > 0 and tracks == null) return abi.ERR_INVALID;
    if (nitems > 100000 or ntracks_in > 10000) return abi.ERR_INVALID;
    const ntracks = if (ntracks_in == 0) 1 else ntracks_in;
    if (track_sizes != null and track_cap < ntracks) return abi.ERR_INVALID;
    const gap_track: f64 = finiteSize(if (axis == 0) (if (par.gap_x > 0) par.gap_x else 0) else (if (par.gap_y > 0) par.gap_y else 0));
    const gap_cross: f64 = finiteSize(if (axis == 0) (if (par.gap_y > 0) par.gap_y else 0) else (if (par.gap_x > 0) par.gap_x else 0));
    const container_track: f64 = finiteSize(if (axis == 0) par.container_w else par.container_h);
    const container_cross: f64 = finiteSize(if (axis == 0) par.container_h else par.container_w);
    const track_align = if (axis == 0) par.justify_content else par.align_content;
    const cross_align = if (axis == 0) par.align_content else par.justify_content;
    const default_self = if (axis == 0) par.justify_items else par.align_items;
    const default_cross_self = if (axis == 0) par.align_items else par.justify_items;
    const n = if (nitems == 0) 1 else nitems;
    const mitems_mem = c.calloc(n, @sizeOf(MasonryItem)) orelse return abi.ERR_OOM;
    defer c.free(mitems_mem);
    const mitems: [*]MasonryItem = @ptrCast(@alignCast(mitems_mem));
    const pos = allocF64(n) orelse return abi.ERR_OOM;
    defer c.free(pos);
    const pos_i64_mem = c.calloc(n, @sizeOf(i64)) orelse return abi.ERR_OOM;
    defer c.free(pos_i64_mem);
    const pos_i64: [*]i64 = @ptrCast(@alignCast(pos_i64_mem));
    const spans_mem = c.calloc(n, @sizeOf(usize)) orelse return abi.ERR_OOM;
    defer c.free(spans_mem);
    const spans: [*]usize = @ptrCast(@alignCast(spans_mem));
    const contents = allocF64(n) orelse return abi.ERR_OOM;
    defer c.free(contents);
    const contents_min = allocF64(n) orelse return abi.ERR_OOM;
    defer c.free(contents_min);
    const contents_max = allocF64(n) orelse return abi.ERR_OOM;
    defer c.free(contents_max);
    const track_pos = allocF64(n) orelse return abi.ERR_OOM;
    defer c.free(track_pos);
    const cross_pos = allocF64(n) orelse return abi.ERR_OOM;
    defer c.free(cross_pos);
    const track_item_sizes = allocF64(n) orelse return abi.ERR_OOM;
    defer c.free(track_item_sizes);
    const starts_mem = c.calloc(n, @sizeOf(usize)) orelse return abi.ERR_OOM;
    defer c.free(starts_mem);
    const starts: [*]usize = @ptrCast(@alignCast(starts_mem));
    const sizes = allocF64(ntracks) orelse return abi.ERR_OOM;
    defer c.free(sizes);
    const offsets = allocF64(ntracks) orelse return abi.ERR_OOM;
    defer c.free(offsets);
    for (0..nitems) |i| {
        const it = items.?[i];
        if (axis == 0) {
            mitems[i] = .{
                .span = clampSpan(it.col_span),
                .definite = if (it.col_start != 0) resolveLine(it.col_start, ntracks) else -1,
                .track_content = @floatCast(finiteSize(@max(0, it.content_w))),
                .cross_size = @floatCast(finiteSize(if (it.height >= 0) it.height else @max(0, it.content_h))),
                .track_size_pref = if (it.width >= 0) @floatCast(finiteSize(it.width)) else it.width,
                .self_align = it.justify_self,
                .cross_self = it.align_self,
            };
        } else {
            mitems[i] = .{
                .span = clampSpan(it.row_span),
                .definite = if (it.row_start != 0) resolveLine(it.row_start, ntracks) else -1,
                .track_content = @floatCast(finiteSize(@max(0, it.content_h))),
                .cross_size = @floatCast(finiteSize(if (it.width >= 0) it.width else @max(0, it.content_w))),
                .track_size_pref = if (it.height >= 0) @floatCast(finiteSize(it.height)) else it.height,
                .self_align = it.align_self,
                .cross_self = it.justify_self,
            };
        }
        if (mitems[i].span > ntracks) mitems[i].span = ntracks;
        spans[i] = mitems[i].span;
        contents[i] = if (mitems[i].track_size_pref >= 0) mitems[i].track_size_pref else mitems[i].track_content;
        contents_min[i] = contents[i];
        contents_max[i] = contents[i];
        if (ext3) |e3| {
            if (mitems[i].track_size_pref < 0) {
                if (axis == 0) {
                    contents_min[i] = contentMinMax(e3[i].min_content_w, contents[i]);
                    contents_max[i] = @max(contents_min[i], contentMinMax(e3[i].max_content_w, contents[i]));
                } else {
                    contents_min[i] = contentMinMax(e3[i].min_content_h, contents[i]);
                    contents_max[i] = @max(contents_min[i], contentMinMax(e3[i].max_content_h, contents[i]));
                }
            }
        }
        if (ext3) |e3| {
            if (mitems[i].track_size_pref < 0) {
                const min_v = if (axis == 0) e3[i].min_content_w else e3[i].min_content_h;
                const max_v = if (axis == 0) e3[i].max_content_w else e3[i].max_content_h;
                if (min_v >= 0 and min_v == min_v) mitems[i].track_min = @floatCast(finiteSize(min_v));
                mitems[i].track_max = if (max_v >= 0 and max_v == max_v) @floatCast(@max(finiteSize(max_v), @as(f64, mitems[i].track_min))) else @floatCast(@max(contents[i], @as(f64, mitems[i].track_min)));
            }
        }
        pos_i64[i] = if (mitems[i].definite >= 0) mitems[i].definite else 0;
    }
    const seq_raw = c.calloc(n, @sizeOf(usize)) orelse return abi.ERR_OOM;
    defer c.free(seq_raw);
    const seq: [*]usize = @ptrCast(@alignCast(seq_raw));
    for (0..nitems) |i| seq[i] = i;
    if ((ext != null or ext2_eff != null) and nitems > 1) {
        const tmp_raw = c.calloc(n, @sizeOf(usize)) orelse return abi.ERR_OOM;
        defer c.free(tmp_raw);
        const tmp: [*]usize = @ptrCast(@alignCast(tmp_raw));
        var width: usize = 1;
        while (width < nitems) : (width *= 2) {
            var lo: usize = 0;
            while (lo < nitems) : (lo += width * 2) {
                const mid = @min(lo + width, nitems);
                const hi = @min(lo + width * 2, nitems);
                var a = lo;
                var b = mid;
                var k = lo;
                while (a < mid and b < hi) : (k += 1) {
                    const ka = seq[a];
                    const kb = seq[b];
                    if (extOrder(ext, ext2_eff, ka) < extOrder(ext, ext2_eff, kb) or (extOrder(ext, ext2_eff, ka) == extOrder(ext, ext2_eff, kb) and ka < kb)) {
                        tmp[k] = ka;
                        a += 1;
                    } else {
                        tmp[k] = kb;
                        b += 1;
                    }
                }
                while (a < mid) : (a += 1) { tmp[k] = seq[a]; k += 1; }
                while (b < hi) : (b += 1) { tmp[k] = seq[b]; k += 1; }
                for (lo..hi) |i| seq[i] = tmp[i];
            }
        }
    }
    const collapsed_raw = c.calloc(ntracks, 1) orelse return abi.ERR_OOM;
    defer c.free(collapsed_raw);
    const collapsed: [*]u8 = @ptrCast(collapsed_raw);
    const prev_starts_raw = c.calloc(n, @sizeOf(usize)) orelse return abi.ERR_OOM;
    defer c.free(prev_starts_raw);
    const prev_starts: [*]usize = @ptrCast(@alignCast(prev_starts_raw));
    for (0..nitems) |i| prev_starts[i] = ntracks + 1;
    const occ_diff = allocF64(ntracks + 1) orelse return abi.ERR_OOM;
    defer c.free(occ_diff);
    var total: f64 = 0;
    var iter: usize = 0;
    while (iter < 4) : (iter += 1) {
        if (!sizeAxisEx(tracks, ntracks_in, ntracks, container_track, gap_track, pos_i64, spans, contents, if (ext3 != null) contents_min else null, if (ext3 != null) contents_max else null, nitems, track_align, sizes, offsets, null, 0, iter > 0)) return abi.ERR_OOM;
        total = masonryPlace(mitems, nitems, sizes, offsets, ntracks, gap_track, gap_cross, default_self, seq, if (iter > 0) collapsed else null, track_pos, cross_pos, track_item_sizes, starts);
        var stable = iter > 0;
        for (0..nitems) |i| if (starts[i] != prev_starts[i]) { stable = false; };
        for (0..nitems) |i| {
            prev_starts[i] = starts[i];
            pos_i64[i] = @intCast(starts[i]);
        }
        for (0..ntracks + 1) |t| occ_diff[t] = 0;
        for (0..nitems) |i| {
            const e = starts[i] + @min(mitems[i].span, ntracks - starts[i]);
            if (e > starts[i]) {
                occ_diff[starts[i]] += 1;
                occ_diff[e] -= 1;
            }
        }
        var occ_run: f64 = 0;
        for (0..ntracks) |t| {
            occ_run += occ_diff[t];
            const occupied = occ_run > 0;
            const is_auto_fit = t < ntracks_in and tracks != null and tracks.?[t].kind >= 100;
            const want: u8 = if (is_auto_fit and !occupied) 1 else 0;
            if (collapsed[t] != want) stable = false;
            collapsed[t] = want;
        }
        if (stable) break;
    }
    if ((ext != null or ext2_eff != null) and nitems > 0) {
        const first_idx_raw = c.malloc(ntracks * @sizeOf(i64)) orelse return abi.ERR_OOM;
        defer c.free(first_idx_raw);
        const first_idx: [*]i64 = @ptrCast(@alignCast(first_idx_raw));
        const last_idx_raw = c.malloc(ntracks * @sizeOf(i64)) orelse return abi.ERR_OOM;
        defer c.free(last_idx_raw);
        const last_idx: [*]i64 = @ptrCast(@alignCast(last_idx_raw));
        for (0..ntracks) |t| {
            first_idx[t] = -1;
            last_idx[t] = -1;
        }
        for (0..nitems) |si| {
            const i = seq[si];
            const span = @min(mitems[i].span, ntracks - starts[i]);
            for (0..span) |j| {
                const t = starts[i] + j;
                if (first_idx[t] < 0 or cross_pos[i] < cross_pos[@intCast(first_idx[t])] - 0.0001) first_idx[t] = @intCast(i);
                if (last_idx[t] < 0 or cross_pos[i] >= cross_pos[@intCast(last_idx[t])] - 0.0001) last_idx[t] = @intCast(i);
            }
        }
        const cross_axis_x = axis == 1;
        var target_first: f64 = -1e30;
        for (0..ntracks) |t| {
            if (first_idx[t] < 0) continue;
            const i: usize = @intCast(first_idx[t]);
            const als = alignBase(if (mitems[i].cross_self >= 0) mitems[i].cross_self else default_cross_self);
            if (als != 7) continue;
            const base = extBaseline(ext, ext2_eff, i, cross_axis_x, false, mitems[i].cross_size);
            if (cross_pos[i] + base > target_first) target_first = cross_pos[i] + base;
        }
        if (target_first > -1e29) {
            const item_shift = allocF64(n) orelse return abi.ERR_OOM;
            defer c.free(item_shift);
            const fixed_raw = c.calloc(n, 1) orelse return abi.ERR_OOM;
            defer c.free(fixed_raw);
            const fixed: [*]u8 = @ptrCast(fixed_raw);
            for (0..ntracks) |t| {
                if (first_idx[t] < 0) continue;
                const i: usize = @intCast(first_idx[t]);
                const als = alignBase(if (mitems[i].cross_self >= 0) mitems[i].cross_self else default_cross_self);
                if (als != 7) continue;
                const base = extBaseline(ext, ext2_eff, i, cross_axis_x, false, mitems[i].cross_size);
                const shift = target_first - (cross_pos[i] + base);
                if (shift > item_shift[i]) item_shift[i] = shift;
                fixed[i] = 1;
            }
            const order_raw = c.calloc(n, @sizeOf(usize)) orelse return abi.ERR_OOM;
            defer c.free(order_raw);
            const order: [*]usize = @ptrCast(@alignCast(order_raw));
            const otmp_raw = c.calloc(n, @sizeOf(usize)) orelse return abi.ERR_OOM;
            defer c.free(otmp_raw);
            const otmp: [*]usize = @ptrCast(@alignCast(otmp_raw));
            for (0..nitems) |i| order[i] = i;
            var width: usize = 1;
            while (width < nitems) : (width *= 2) {
                var lo: usize = 0;
                while (lo < nitems) : (lo += width * 2) {
                    const mid = @min(lo + width, nitems);
                    const hi = @min(lo + width * 2, nitems);
                    var a = lo;
                    var b = mid;
                    var k = lo;
                    while (a < mid and b < hi) : (k += 1) {
                        if (cross_pos[order[a]] <= cross_pos[order[b]]) {
                            otmp[k] = order[a];
                            a += 1;
                        } else {
                            otmp[k] = order[b];
                            b += 1;
                        }
                    }
                    while (a < mid) : (a += 1) { otmp[k] = order[a]; k += 1; }
                    while (b < hi) : (b += 1) { otmp[k] = order[b]; k += 1; }
                    for (lo..hi) |i| order[i] = otmp[i];
                }
            }
            const track_best = allocF64(ntracks) orelse return abi.ERR_OOM;
            defer c.free(track_best);
            for (0..ntracks) |t| track_best[t] = -1e30;
            var gi: usize = 0;
            while (gi < nitems) {
                var gj = gi + 1;
                while (gj < nitems and cross_pos[order[gj]] <= cross_pos[order[gi]] + 0.0001) gj += 1;
                for (gi..gj) |oi| {
                    const i = order[oi];
                    if (fixed[i] != 0) continue;
                    const span = @min(mitems[i].span, ntracks - starts[i]);
                    var need: f64 = 0;
                    for (0..span) |j| {
                        const cand = track_best[starts[i] + j] + gap_cross - cross_pos[i];
                        if (cand > need) need = cand;
                    }
                    item_shift[i] = need;
                }
                for (gi..gj) |oi| {
                    const i = order[oi];
                    const span = @min(mitems[i].span, ntracks - starts[i]);
                    const bottom = cross_pos[i] + item_shift[i] + mitems[i].cross_size;
                    for (0..span) |j| {
                        if (bottom > track_best[starts[i] + j]) track_best[starts[i] + j] = bottom;
                    }
                }
                gi = gj;
            }
            for (0..nitems) |i| cross_pos[i] += item_shift[i];
        }
        var target_last: f64 = -1e30;
        for (0..ntracks) |t| {
            if (last_idx[t] < 0) continue;
            const i: usize = @intCast(last_idx[t]);
            const als = alignBase(if (mitems[i].cross_self >= 0) mitems[i].cross_self else default_cross_self);
            if (als != 8) continue;
            const base = extBaseline(ext, ext2_eff, i, cross_axis_x, true, mitems[i].cross_size);
            if (cross_pos[i] + base > target_last) target_last = cross_pos[i] + base;
        }
        if (target_last > -1e29) {
            for (0..nitems) |i| {
                const span = @min(mitems[i].span, ntracks - starts[i]);
                var is_last = false;
                for (0..span) |j| {
                    if (last_idx[starts[i] + j] == @as(i64, @intCast(i))) is_last = true;
                }
                if (!is_last) continue;
                const als = alignBase(if (mitems[i].cross_self >= 0) mitems[i].cross_self else default_cross_self);
                if (als != 8) continue;
                const base = extBaseline(ext, ext2_eff, i, cross_axis_x, true, mitems[i].cross_size);
                const shift = target_last - (cross_pos[i] + base);
                if (shift > 0) cross_pos[i] += shift;
            }
        }
        total = 0;
        for (0..nitems) |i| {
            if (cross_pos[i] + mitems[i].cross_size > total) total = cross_pos[i] + mitems[i].cross_size;
        }
    }
    if (container_cross > 0 and nitems > 0) {
        const leftover = container_cross - total;
        const ca = alignBase(cross_align);
        const ca_safe = alignSafe(cross_align);
        if (ca == AL_CENTER) {
            if (!(ca_safe and leftover < 0)) {
                for (0..nitems) |i| cross_pos[i] += leftover / 2;
            }
        } else if (ca == AL_END or ca == 8) {
            if (!(ca_safe and leftover < 0)) {
                for (0..nitems) |i| cross_pos[i] += leftover;
            }
        } else if (leftover > 0 and (ca == AL_BETWEEN or ca == AL_AROUND or ca == AL_EVENLY)) {
            const desired = allocF64(n) orelse return abi.ERR_OOM;
            defer c.free(desired);
            const track_seen = allocF64(ntracks) orelse return abi.ERR_OOM;
            defer c.free(track_seen);
            const track_count = allocF64(ntracks) orelse return abi.ERR_OOM;
            defer c.free(track_count);
            const track_total = allocF64(ntracks) orelse return abi.ERR_OOM;
            defer c.free(track_total);
            const track_last_shift = allocF64(ntracks) orelse return abi.ERR_OOM;
            defer c.free(track_last_shift);
            for (0..nitems) |i| {
                const span = @min(mitems[i].span, ntracks - starts[i]);
                for (0..span) |j| {
                    track_count[starts[i] + j] += 1;
                    const bottom = cross_pos[i] + mitems[i].cross_size;
                    if (bottom > track_total[starts[i] + j]) track_total[starts[i] + j] = bottom;
                }
            }
            for (0..nitems) |i| {
                const span = @min(mitems[i].span, ntracks - starts[i]);
                var best: f64 = 1e30;
                for (0..span) |j| {
                    const t = starts[i] + j;
                    const count = track_count[t];
                    const col_leftover = @max(0, container_cross - track_total[t]);
                    const seen = track_seen[t];
                    var shift: f64 = 0;
                    if (ca == AL_BETWEEN and count > 1) {
                        shift = col_leftover * seen / (count - 1);
                    } else if (ca == AL_AROUND and count > 0) {
                        const unit = col_leftover / count;
                        shift = unit / 2 + unit * seen;
                    } else if (ca == AL_EVENLY and count > 0) {
                        const unit = col_leftover / (count + 1);
                        shift = unit + unit * seen;
                    }
                    if (shift < best) best = shift;
                }
                desired[i] = if (best >= 1e29) 0 else best;
                for (0..span) |j| track_seen[starts[i] + j] += 1;
            }
            for (0..nitems) |i| {
                const span = @min(mitems[i].span, ntracks - starts[i]);
                var shift = desired[i];
                for (0..span) |j| {
                    if (track_last_shift[starts[i] + j] > shift) shift = track_last_shift[starts[i] + j];
                }
                cross_pos[i] += shift;
                for (0..span) |j| track_last_shift[starts[i] + j] = shift;
            }
        }
    }
    if (axis == 0 and (ext != null or ext2_eff != null)) {
        const group_base = allocF64(ntracks) orelse return abi.ERR_OOM;
        defer c.free(group_base);
        const group_top = allocF64(ntracks) orelse return abi.ERR_OOM;
        defer c.free(group_top);
        for (0..ntracks) |t| group_top[t] = 1e30;
        for (0..nitems) |i| {
            const js = alignBase(if (mitems[i].self_align >= 0) mitems[i].self_align else default_self);
            if (js != 7 and js != 8) continue;
            const base = extBaseline(ext, ext2_eff, i, true, js == 8, track_item_sizes[i]);
            const span = @min(mitems[i].span, ntracks - starts[i]);
            for (0..span) |j| {
                if (base > group_base[starts[i] + j]) group_base[starts[i] + j] = base;
                if (track_pos[i] < group_top[starts[i] + j]) group_top[starts[i] + j] = track_pos[i];
            }
        }
        for (0..nitems) |i| {
            const js = alignBase(if (mitems[i].self_align >= 0) mitems[i].self_align else default_self);
            if (js != 7 and js != 8) continue;
            const base = extBaseline(ext, ext2_eff, i, true, js == 8, track_item_sizes[i]);
            track_pos[i] = group_top[starts[i]] + group_base[starts[i]] - base;
        }
    }
    if (axis == 1 and (ext != null or ext2_eff != null)) {
        const group_base = allocF64(ntracks) orelse return abi.ERR_OOM;
        defer c.free(group_base);
        const group_top = allocF64(ntracks) orelse return abi.ERR_OOM;
        defer c.free(group_top);
        for (0..ntracks) |t| group_top[t] = 1e30;
        for (0..nitems) |i| {
            const als = alignBase(if (mitems[i].self_align >= 0) mitems[i].self_align else default_self);
            if (als != 7 and als != 8) continue;
            const base = extBaseline(ext, ext2_eff, i, false, als == 8, track_item_sizes[i]);
            const span = @min(mitems[i].span, ntracks - starts[i]);
            for (0..span) |j| {
                if (base > group_base[starts[i] + j]) group_base[starts[i] + j] = base;
                if (track_pos[i] < group_top[starts[i] + j]) group_top[starts[i] + j] = track_pos[i];
            }
        }
        for (0..nitems) |i| {
            const als = alignBase(if (mitems[i].self_align >= 0) mitems[i].self_align else default_self);
            if (als != 7 and als != 8) continue;
            const base = extBaseline(ext, ext2_eff, i, false, als == 8, track_item_sizes[i]);
            track_pos[i] = group_top[starts[i]] + group_base[starts[i]] - base;
        }
    }
    if (direction == 1) {
        if (axis == 0) {
            var extent: f64 = par.container_w;
            if (extent <= 0) {
                extent = 0;
                for (0..ntracks) |t| {
                    if (offsets[t] + sizes[t] > extent) extent = offsets[t] + sizes[t];
                }
            }
            for (0..nitems) |i| track_pos[i] = extent - (track_pos[i] + track_item_sizes[i]);
        } else {
            var extent: f64 = par.container_w;
            if (extent <= 0) {
                extent = 0;
                for (0..nitems) |i| {
                    if (cross_pos[i] + mitems[i].cross_size > extent) extent = cross_pos[i] + mitems[i].cross_size;
                }
            }
            for (0..nitems) |i| cross_pos[i] = extent - (cross_pos[i] + mitems[i].cross_size);
        }
    }
    if (track_sizes) |arr| {
        for (0..ntracks) |i| arr[i] = @floatCast(sizes[i]);
    }
    if (out_ntracks) |o| o.* = ntracks;
    if (out_cross_total) |o| o.* = @floatCast(total);
    for (0..nitems) |i| {
        if (axis == 0) {
            out.?[i] = .{
                .x = @floatCast(track_pos[i]),
                .y = @floatCast(cross_pos[i]),
                .w = @floatCast(track_item_sizes[i]),
                .h = @floatCast(mitems[i].cross_size),
                .col = @intCast(starts[i]),
                .row = -1,
            };
        } else {
            out.?[i] = .{
                .x = @floatCast(cross_pos[i]),
                .y = @floatCast(track_pos[i]),
                .w = @floatCast(mitems[i].cross_size),
                .h = @floatCast(track_item_sizes[i]),
                .col = -1,
                .row = @intCast(starts[i]),
            };
        }
    }
    return abi.OK;
}
export fn if_grid_masonry_layout_css(tracks_css: ?[*:0]const u8, font_size: f32, items: ?[*]const Item, nitems: usize, params: ?*const Params, axis: c_int, out: ?[*]Rect, track_sizes: ?[*]f32, track_cap: usize, out_ntracks: ?*usize, out_cross_total: ?*f32) callconv(.c) c_int {
    const par = params orelse return abi.ERR_INVALID;
    var tracks: [512]Track = undefined;
    var ntracks: usize = 0;
    if (tracks_css) |s| {
        const container: f32 = if (axis == 0) par.container_w else par.container_h;
        const gap: f32 = if (axis == 0) par.gap_x else par.gap_y;
        const rc = parseTracksImpl(s, font_size, container, if (gap > 0) gap else 0, &tracks, 512, &ntracks);
        if (rc != abi.OK) return rc;
    }
    return if_grid_masonry_layout(if (ntracks > 0) &tracks else null, ntracks, items, nitems, params, axis, out, track_sizes, track_cap, out_ntracks, out_cross_total);
}
fn gridIsIdentText(s: []const u8) bool {
    const t = trimSlice(s);
    if (t.len == 0) return false;
    if (isDigit(t[0])) return false;
    if (eqCiSlice(t, "auto") or eqCiSlice(t, "span") or eqCiSlice(t, "none")) return false;
    for (t) |ch| {
        if (!isAlpha(ch) and !isDigit(ch) and ch != '-' and ch != '_' and ch < 128) return false;
    }
    return true;
}
export fn if_grid_item_from_css(grid_column: ?[*:0]const u8, grid_row: ?[*:0]const u8, grid_area: ?[*:0]const u8, template_areas: ?[*:0]const u8, content_w: f32, content_h: f32, width: f32, height: f32, justify_self: c_int, align_self: c_int, out: ?*Item) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    o.* = .{
        .col_start = 0,
        .row_start = 0,
        .col_span = 1,
        .row_span = 1,
        .col_end = 0,
        .row_end = 0,
        .content_w = @floatCast(finiteSize(content_w)),
        .content_h = @floatCast(finiteSize(content_h)),
        .width = if (width >= 0) @floatCast(finiteSize(width)) else -1,
        .height = if (height >= 0) @floatCast(finiteSize(height)) else -1,
        .justify_self = justify_self,
        .align_self = align_self,
    };
    if (grid_area) |area_text| {
        const whole = trimSlice(area_text[0..c.strlen(area_text)]);
        if (whole.len > 0 and gridIsIdentText(whole)) {
            if (template_areas) |areas_text| {
                var areas: [256]Area = undefined;
                var nareas: usize = 0;
                var arows: usize = 0;
                var acols: usize = 0;
                if (if_grid_parse_template_areas(areas_text, &areas, 256, &nareas, &arows, &acols) == abi.OK) {
                    var name_buf: [128]u8 = undefined;
                    if (whole.len >= name_buf.len) return abi.ERR_INVALID;
                    @memcpy(name_buf[0..whole.len], whole);
                    name_buf[whole.len] = 0;
                    var found: Area = undefined;
                    if (if_grid_area_lookup(&areas, nareas, @ptrCast(&name_buf), &found) == abi.OK) {
                        o.row_start = found.row;
                        o.col_start = found.col;
                        o.row_span = @max(1, found.row_span);
                        o.col_span = @max(1, found.col_span);
                        return abi.OK;
                    }
                }
            }
        } else if (whole.len > 0) {
            var rs: c_int = 0;
            var cs: c_int = 0;
            var rspan: c_int = 1;
            var cspan: c_int = 1;
            if (if_grid_parse_area(area_text, &rs, &cs, &rspan, &cspan) == abi.OK) {
                o.row_start = rs;
                o.col_start = cs;
                o.row_span = @max(1, rspan);
                o.col_span = @max(1, cspan);
            }
        }
    }
    if (grid_column) |text| {
        var start: c_int = 0;
        var span: c_int = 1;
        var end: c_int = 0;
        if (if_grid_parse_placement(text, &start, &span, &end) == abi.OK) {
            if (start != 0) o.col_start = start;
            if (span > 1 or o.col_span == 1) o.col_span = @max(1, span);
            if (end != 0) o.col_end = end;
        }
    }
    if (grid_row) |text| {
        var start: c_int = 0;
        var span: c_int = 1;
        var end: c_int = 0;
        if (if_grid_parse_placement(text, &start, &span, &end) == abi.OK) {
            if (start != 0) o.row_start = start;
            if (span > 1 or o.row_span == 1) o.row_span = @max(1, span);
            if (end != 0) o.row_end = end;
        }
    }
    return abi.OK;
}
export fn if_grid_params_from_css(container_w: f32, container_h: f32, gap_css: ?[*:0]const u8, row_gap_css: ?[*:0]const u8, column_gap_css: ?[*:0]const u8, font_size: f32, justify_content: c_int, align_content: c_int, justify_items: c_int, align_items: c_int, auto_flow_css: ?[*:0]const u8, out: ?*Params) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    o.* = .{
        .container_w = if (container_w >= 0) @floatCast(finiteSize(container_w)) else -1,
        .container_h = if (container_h >= 0) @floatCast(finiteSize(container_h)) else -1,
        .gap_x = 0,
        .gap_y = 0,
        .justify_content = justify_content,
        .align_content = align_content,
        .justify_items = justify_items,
        .align_items = align_items,
        .auto_flow = 0,
    };
    if (gap_css) |text| {
        var row_gap: f32 = 0;
        var col_gap: f32 = 0;
        if (if_grid_parse_gap(text, font_size, container_w, container_h, &row_gap, &col_gap) == abi.OK) {
            o.gap_y = row_gap;
            o.gap_x = col_gap;
        }
    }
    if (row_gap_css) |text| {
        var row_gap: f32 = 0;
        var col_gap: f32 = 0;
        if (if_grid_parse_gap(text, font_size, container_w, container_h, &row_gap, &col_gap) == abi.OK) o.gap_y = row_gap;
    }
    if (column_gap_css) |text| {
        var row_gap: f32 = 0;
        var col_gap: f32 = 0;
        if (if_grid_parse_gap(text, font_size, container_w, container_h, &row_gap, &col_gap) == abi.OK) o.gap_x = col_gap;
    }
    if (auto_flow_css) |text| {
        const whole = text[0..c.strlen(text)];
        var column = false;
        var dense = false;
        var pos: usize = 0;
        while (pos < whole.len) {
            while (pos < whole.len and isSpace(whole[pos])) pos += 1;
            const start = pos;
            while (pos < whole.len and !isSpace(whole[pos])) pos += 1;
            const word = whole[start..pos];
            if (eqCiSlice(word, "column")) column = true;
            if (eqCiSlice(word, "dense")) dense = true;
        }
        o.auto_flow = if (column and dense) 3 else if (column) 1 else if (dense) 2 else 0;
    }
    return abi.OK;
}
export fn if_grid_layout_full_css(cols_css: ?[*:0]const u8, rows_css: ?[*:0]const u8, areas_css: ?[*:0]const u8, font_size: f32, items: ?[*]const Item, nitems: usize, params: ?*const Params, out: ?[*]Rect, col_sizes: ?[*]f32, col_cap: usize, row_sizes: ?[*]f32, row_cap: usize, out_ncols: ?*usize, out_nrows: ?*usize) callconv(.c) c_int {
    const par = params orelse return abi.ERR_INVALID;
    if (areas_css == null or cols_css != null) {
        return if_grid_layout_css(cols_css, rows_css, font_size, items, nitems, params, out, col_sizes, col_cap, row_sizes, row_cap, out_ncols, out_nrows);
    }
    var areas: [256]Area = undefined;
    var nareas: usize = 0;
    var arows: usize = 0;
    var acols: usize = 0;
    const rc = if_grid_parse_template_areas(areas_css, &areas, 256, &nareas, &arows, &acols);
    if (rc != abi.OK or acols == 0) {
        return if_grid_layout_css(cols_css, rows_css, font_size, items, nitems, params, out, col_sizes, col_cap, row_sizes, row_cap, out_ncols, out_nrows);
    }
    var cols_buf: [4096]u8 = undefined;
    var used: usize = 0;
    for (0..acols) |i| {
        const piece: []const u8 = if (i == 0) "1fr" else " 1fr";
        if (used + piece.len >= cols_buf.len) return abi.ERR_INVALID;
        @memcpy(cols_buf[used .. used + piece.len], piece);
        used += piece.len;
    }
    cols_buf[used] = 0;
    _ = par;
    return if_grid_layout_css(@ptrCast(&cols_buf), rows_css, font_size, items, nitems, params, out, col_sizes, col_cap, row_sizes, row_cap, out_ncols, out_nrows);
}
export fn if_flex_item_from_css(flex_css: ?[*:0]const u8, flex_grow: f32, flex_shrink: f32, basis_px: f32, font_size: f32, percent_basis: f32, min_main: f32, max_main: f32, cross_size: f32, min_cross: f32, max_cross: f32, margin_main_start: f32, margin_main_end: f32, margin_cross_start: f32, margin_cross_end: f32, order: c_int, align_self: c_int, baseline: f32, out: ?*FlexItem) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    o.* = .{
        .basis = if (basis_px >= 0) @floatCast(finiteSize(basis_px)) else -1,
        .grow = satGrow(flex_grow, 0),
        .shrink = satGrow(flex_shrink, 1),
        .min_main = @floatCast(finiteSize(min_main)),
        .max_main = if (max_main >= 0) @floatCast(finiteSize(max_main)) else -1,
        .cross_size = if (cross_size >= 0) @floatCast(finiteSize(cross_size)) else -1,
        .min_cross = @floatCast(finiteSize(min_cross)),
        .max_cross = if (max_cross >= 0) @floatCast(finiteSize(max_cross)) else -1,
        .margin_main_start = satMargin(margin_main_start),
        .margin_main_end = satMargin(margin_main_end),
        .margin_cross_start = satMargin(margin_cross_start),
        .margin_cross_end = satMargin(margin_cross_end),
        .order = order,
        .align_self = align_self,
        .baseline = satBase(baseline),
    };
    const text = flex_css orelse return abi.OK;
    const whole = trimSlice(text[0..c.strlen(text)]);
    if (whole.len == 0) return abi.OK;
    if (eqCiSlice(whole, "none")) {
        o.grow = 0;
        o.shrink = 0;
        return abi.OK;
    }
    if (eqCiSlice(whole, "auto")) {
        o.grow = 1;
        o.shrink = 1;
        return abi.OK;
    }
    if (eqCiSlice(whole, "initial")) {
        o.grow = 0;
        o.shrink = 1;
        return abi.OK;
    }
    var buf: [512]u8 = undefined;
    if (whole.len >= buf.len) return abi.ERR_PARSE;
    @memcpy(buf[0..whole.len], whole);
    buf[whole.len] = 0;
    var p: [*]const u8 = &buf;
    var numbers: [2]f64 = .{ 0, 0 };
    var n_numbers: usize = 0;
    var saw_basis = false;
    const font: f64 = if (font_size > 0 and font_size < 100000) font_size else 16;
    while (true) {
        skipWs(&p);
        if (p[0] == 0) break;
        if (startsWord(p, "auto") or startsWord(p, "content") or startsWord(p, "min-content") or startsWord(p, "max-content") or startsWord(p, "fit-content")) {
            while (isAlpha(p[0]) or p[0] == '-') p += 1;
            if (saw_basis) return abi.ERR_PARSE;
            saw_basis = true;
            continue;
        }
        const save = p;
        var kind: c_int = K_PX;
        var value: f64 = 0;
        if (!parseUnit(&p, font, &kind, &value)) return abi.ERR_PARSE;
        if (kind == K_PX and @intFromPtr(p) - @intFromPtr(save) > 0 and !isAlpha(p[0]) and p[0] != '%') {
            var q = save;
            if (q[0] == '+' or q[0] == '-') q += 1;
            var has_unit = false;
            while (isDigit(q[0]) or q[0] == '.') q += 1;
            if (isAlpha(q[0]) or q[0] == '%') has_unit = true;
            if (!has_unit) {
                if (n_numbers >= 2) return abi.ERR_PARSE;
                numbers[n_numbers] = value;
                n_numbers += 1;
                continue;
            }
        }
        if (value < 0 or saw_basis) return abi.ERR_PARSE;
        if (kind == K_PCT) {
            o.basis = if (percent_basis > 0 and percent_basis < 10000000) @floatCast(finiteSize(value * percent_basis / 100.0)) else o.basis;
        } else if (kind == K_PX) {
            o.basis = @floatCast(finiteSize(value));
        } else {
            return abi.ERR_PARSE;
        }
        saw_basis = true;
    }
    if (n_numbers >= 1 and numbers[0] < 0) return abi.ERR_PARSE;
    if (n_numbers >= 2 and numbers[1] < 0) return abi.ERR_PARSE;
    if (n_numbers >= 1) {
        o.grow = satGrow(@floatCast(numbers[0]), 0);
    } else if (saw_basis) {
        o.grow = 1;
    }
    if (n_numbers >= 2) {
        o.shrink = satGrow(@floatCast(numbers[1]), 1);
    } else if (n_numbers == 1 and !saw_basis) {
        o.shrink = 1;
        o.basis = 0;
    } else if (saw_basis) {
        o.shrink = 1;
    }
    return abi.OK;
}
export fn if_flex_params_from_css(container_main: f32, container_cross: f32, gap_main: f32, gap_cross: f32, direction: c_int, wrap: c_int, justify_content: c_int, align_content: c_int, align_items: c_int, out: ?*FlexParams, out_is_row: ?*bool) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    const is_row = direction == 0 or direction == 2;
    o.* = .{
        .container_main = if (container_main >= 0) @floatCast(finiteSize(container_main)) else -1,
        .container_cross = if (container_cross >= 0) @floatCast(finiteSize(container_cross)) else -1,
        .gap_main = @floatCast(finiteSize(gap_main)),
        .gap_cross = @floatCast(finiteSize(gap_cross)),
        .wrap = wrap,
        .main_reverse = direction == 2 or direction == 3,
        .justify_content = justify_content,
        .align_content = align_content,
        .align_items = align_items,
    };
    if (out_is_row) |r| r.* = is_row;
    return abi.OK;
}
export fn if_flex_rect_to_xy(rect: ?*const FlexRect, is_row: bool, origin_x: f32, origin_y: f32, out_x: ?*f32, out_y: ?*f32, out_w: ?*f32, out_h: ?*f32) callconv(.c) c_int {
    const r = rect orelse return abi.ERR_INVALID;
    if (out_x) |o| o.* = satSize(satSize(origin_x) + satSize(if (is_row) r.main_pos else r.cross_pos));
    if (out_y) |o| o.* = satSize(satSize(origin_y) + satSize(if (is_row) r.cross_pos else r.main_pos));
    if (out_w) |o| o.* = @floatCast(finiteSize(if (is_row) r.main_size else r.cross_size));
    if (out_h) |o| o.* = @floatCast(finiteSize(if (is_row) r.cross_size else r.main_size));
    return abi.OK;
}
export fn if_table_cell_from_css(row: c_int, col: c_int, row_span: c_int, col_span: c_int, min_w: f32, max_w: f32, width_css: ?[*:0]const u8, height_css: ?[*:0]const u8, font_size: f32, content_h: f32, out: ?*TableCell) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    o.* = .{
        .row = @min(@max(0, row), 99999),
        .col = @min(@max(0, col), 99999),
        .row_span = @min(@max(1, row_span), 100000),
        .col_span = @min(@max(1, col_span), 100000),
        .min_w = @floatCast(finiteSize(min_w)),
        .max_w = @floatCast(finiteSize(max_w)),
        .specified_w = -1,
        .percent_w = -1,
        .content_h = @floatCast(finiteSize(content_h)),
        .specified_h = -1,
    };
    const font: f64 = if (font_size > 0 and font_size < 100000) font_size else 16;
    if (width_css) |text| {
        const whole = trimSlice(text[0..c.strlen(text)]);
        if (whole.len > 0 and !eqCiSlice(whole, "auto")) {
            var buf: [128]u8 = undefined;
            if (whole.len < buf.len) {
                @memcpy(buf[0..whole.len], whole);
                buf[whole.len] = 0;
                var p: [*]const u8 = &buf;
                var kind: c_int = K_PX;
                var value: f64 = 0;
                if (parseUnit(&p, font, &kind, &value)) {
                    if (kind == K_PCT) o.percent_w = @floatCast(finiteSize(value)) else if (kind == K_PX) o.specified_w = @floatCast(finiteSize(value));
                }
            }
        }
    }
    if (height_css) |text| {
        const whole = trimSlice(text[0..c.strlen(text)]);
        if (whole.len > 0 and !eqCiSlice(whole, "auto")) {
            var buf: [128]u8 = undefined;
            if (whole.len < buf.len) {
                @memcpy(buf[0..whole.len], whole);
                buf[whole.len] = 0;
                var p: [*]const u8 = &buf;
                var kind: c_int = K_PX;
                var value: f64 = 0;
                if (parseUnit(&p, font, &kind, &value) and kind == K_PX) o.specified_h = @floatCast(finiteSize(value));
            }
        }
    }
    return abi.OK;
}
const DisplayInfo = extern struct { display: c_int, outer: c_int, inner: c_int, flags: u32 };
fn displayInfoFor(display: c_int, outer: c_int, inner: c_int, list_item: bool) DisplayInfo {
    var flags: u32 = 0;
    if (outer == 0) flags |= 1;
    if (outer == 1) flags |= 2;
    if (display != 4 and display != 5) flags |= 4;
    if (inner == 2) flags |= 8;
    if (inner == 3) flags |= 16;
    if (inner >= 6 and inner <= 13) flags |= 32;
    if (outer == 1 and (inner == 1 or inner == 2 or inner == 3 or inner == 4)) flags |= 64;
    if (inner == 1 or inner == 2 or inner == 3 or inner == 4 or (outer == 1 and inner == 0 and display == 2)) flags |= 128;
    if (list_item) flags |= 256;
    return .{ .display = display, .outer = outer, .inner = inner, .flags = flags };
}
export fn if_display_parse(s: ?[*:0]const u8, out: ?*DisplayInfo) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const whole = trimSlice(text[0..c.strlen(text)]);
    var buf: [96]u8 = undefined;
    if (whole.len == 0 or whole.len >= buf.len) return abi.ERR_PARSE;
    for (whole, 0..) |ch, i| buf[i] = lowerCh(ch);
    var rest = trimSlice(buf[0..whole.len]);
    var list_item = false;
    if (eqCiSlice(rest, "list-item")) {
        o.* = displayInfoFor(0, 0, 0, true);
        return abi.OK;
    }
    if (rest.len > 10 and eqCiSlice(rest[rest.len - 9 ..], "list-item") and isSpace(rest[rest.len - 10])) {
        list_item = true;
        rest = trimSlice(rest[0 .. rest.len - 9]);
    }
    const single = [_]struct { name: []const u8, display: c_int, outer: c_int, inner: c_int }{
        .{ .name = "block", .display = 0, .outer = 0, .inner = 0 },
        .{ .name = "inline", .display = 1, .outer = 1, .inner = 0 },
        .{ .name = "inline-block", .display = 2, .outer = 1, .inner = 1 },
        .{ .name = "flex", .display = 3, .outer = 0, .inner = 2 },
        .{ .name = "inline-flex", .display = 10, .outer = 1, .inner = 2 },
        .{ .name = "grid", .display = 6, .outer = 0, .inner = 3 },
        .{ .name = "inline-grid", .display = 11, .outer = 1, .inner = 3 },
        .{ .name = "flow-root", .display = 12, .outer = 0, .inner = 1 },
        .{ .name = "none", .display = 4, .outer = 2, .inner = 0 },
        .{ .name = "contents", .display = 5, .outer = 3, .inner = 0 },
        .{ .name = "table", .display = 7, .outer = 0, .inner = 4 },
        .{ .name = "inline-table", .display = 2, .outer = 1, .inner = 4 },
        .{ .name = "table-row", .display = 8, .outer = 0, .inner = 6 },
        .{ .name = "table-cell", .display = 9, .outer = 0, .inner = 7 },
        .{ .name = "table-row-group", .display = 0, .outer = 0, .inner = 8 },
        .{ .name = "table-header-group", .display = 0, .outer = 0, .inner = 9 },
        .{ .name = "table-footer-group", .display = 0, .outer = 0, .inner = 10 },
        .{ .name = "table-column", .display = 0, .outer = 0, .inner = 11 },
        .{ .name = "table-column-group", .display = 0, .outer = 0, .inner = 12 },
        .{ .name = "table-caption", .display = 0, .outer = 0, .inner = 13 },
        .{ .name = "ruby", .display = 1, .outer = 1, .inner = 5 },
        .{ .name = "ruby-base", .display = 1, .outer = 1, .inner = 14 },
        .{ .name = "ruby-text", .display = 1, .outer = 1, .inner = 15 },
        .{ .name = "ruby-base-container", .display = 1, .outer = 1, .inner = 14 },
        .{ .name = "ruby-text-container", .display = 1, .outer = 1, .inner = 15 },
        .{ .name = "-webkit-box", .display = 3, .outer = 0, .inner = 2 },
        .{ .name = "-webkit-inline-box", .display = 10, .outer = 1, .inner = 2 },
        .{ .name = "-webkit-flex", .display = 3, .outer = 0, .inner = 2 },
        .{ .name = "-webkit-inline-flex", .display = 10, .outer = 1, .inner = 2 },
        .{ .name = "-ms-flexbox", .display = 3, .outer = 0, .inner = 2 },
        .{ .name = "-ms-inline-flexbox", .display = 10, .outer = 1, .inner = 2 },
        .{ .name = "-ms-grid", .display = 6, .outer = 0, .inner = 3 },
        .{ .name = "-ms-inline-grid", .display = 11, .outer = 1, .inner = 3 },
    };
    for (single) |e| {
        if (eqCiSlice(rest, e.name)) {
            o.* = displayInfoFor(e.display, e.outer, e.inner, list_item);
            return abi.OK;
        }
    }
    var words: [3][]const u8 = undefined;
    var nwords: usize = 0;
    var i: usize = 0;
    while (i < rest.len) {
        while (i < rest.len and isSpace(rest[i])) i += 1;
        if (i >= rest.len) break;
        const start = i;
        while (i < rest.len and !isSpace(rest[i])) i += 1;
        if (nwords >= 3) return abi.ERR_PARSE;
        words[nwords] = rest[start..i];
        nwords += 1;
    }
    if (nwords != 2) return abi.ERR_PARSE;
    const outer: c_int = if (eqCiSlice(words[0], "block")) 0 else if (eqCiSlice(words[0], "inline")) 1 else return abi.ERR_PARSE;
    const inner: c_int = if (eqCiSlice(words[1], "flow")) 0 else if (eqCiSlice(words[1], "flow-root")) 1 else if (eqCiSlice(words[1], "flex")) 2 else if (eqCiSlice(words[1], "grid")) 3 else if (eqCiSlice(words[1], "table")) 4 else if (eqCiSlice(words[1], "ruby")) 5 else return abi.ERR_PARSE;
    const display: c_int = switch (inner) {
        0 => if (outer == 0) 0 else 1,
        1 => if (outer == 0) 12 else 2,
        2 => if (outer == 0) 3 else 10,
        3 => if (outer == 0) 6 else 11,
        4 => if (outer == 0) 7 else 2,
        5 => 1,
        else => return abi.ERR_PARSE,
    };
    o.* = displayInfoFor(display, outer, inner, list_item);
    return abi.OK;
}
export fn if_display_blockify(display: c_int) callconv(.c) c_int {
    return switch (display) {
        1, 2 => 0,
        10 => 3,
        11 => 6,
        else => display,
    };
}
export fn if_display_inlinify(display: c_int) callconv(.c) c_int {
    return switch (display) {
        0, 12 => 2,
        3 => 10,
        6 => 11,
        7 => 2,
        else => display,
    };
}
export fn if_display_info(display: c_int, out: ?*DisplayInfo) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    o.* = switch (display) {
        0 => displayInfoFor(0, 0, 0, false),
        1 => displayInfoFor(1, 1, 0, false),
        2 => displayInfoFor(2, 1, 1, false),
        3 => displayInfoFor(3, 0, 2, false),
        4 => displayInfoFor(4, 2, 0, false),
        5 => displayInfoFor(5, 3, 0, false),
        6 => displayInfoFor(6, 0, 3, false),
        7 => displayInfoFor(7, 0, 4, false),
        8 => displayInfoFor(8, 0, 6, false),
        9 => displayInfoFor(9, 0, 7, false),
        10 => displayInfoFor(10, 1, 2, false),
        11 => displayInfoFor(11, 1, 3, false),
        12 => displayInfoFor(12, 0, 1, false),
        else => return abi.ERR_INVALID,
    };
    return abi.OK;
}
export fn if_flex_parse_flow(s: ?[*:0]const u8, out_direction: ?*c_int, out_wrap: ?*c_int) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    const od = out_direction orelse return abi.ERR_INVALID;
    const ow = out_wrap orelse return abi.ERR_INVALID;
    const whole = trimSlice(text[0..c.strlen(text)]);
    var buf: [96]u8 = undefined;
    if (whole.len == 0 or whole.len >= buf.len) return abi.ERR_PARSE;
    for (whole, 0..) |ch, i| buf[i] = lowerCh(ch);
    const rest = buf[0..whole.len];
    var direction: c_int = 0;
    var wrap: c_int = 0;
    var have_direction = false;
    var have_wrap = false;
    var i: usize = 0;
    var nwords: usize = 0;
    while (i < rest.len) {
        while (i < rest.len and isSpace(rest[i])) i += 1;
        if (i >= rest.len) break;
        const start = i;
        while (i < rest.len and !isSpace(rest[i])) i += 1;
        const word = rest[start..i];
        nwords += 1;
        if (eqCiSlice(word, "row") or eqCiSlice(word, "column") or eqCiSlice(word, "row-reverse") or eqCiSlice(word, "column-reverse")) {
            if (have_direction) return abi.ERR_PARSE;
            have_direction = true;
            direction = if (eqCiSlice(word, "column")) 1 else if (eqCiSlice(word, "row-reverse")) 2 else if (eqCiSlice(word, "column-reverse")) 3 else 0;
        } else if (eqCiSlice(word, "nowrap") or eqCiSlice(word, "wrap") or eqCiSlice(word, "wrap-reverse")) {
            if (have_wrap) return abi.ERR_PARSE;
            have_wrap = true;
            wrap = if (eqCiSlice(word, "wrap")) 1 else if (eqCiSlice(word, "wrap-reverse")) 2 else 0;
        } else {
            return abi.ERR_PARSE;
        }
    }
    if (nwords == 0 or nwords > 2) return abi.ERR_PARSE;
    od.* = direction;
    ow.* = wrap;
    return abi.OK;
}

export fn if_grid_parse_order(s: ?[*:0]const u8, out_order: ?*c_int) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    const out = out_order orelse return abi.ERR_INVALID;
    const whole = trimSlice(text[0..c.strlen(text)]);
    var buf: [64]u8 = undefined;
    if (whole.len == 0 or whole.len >= buf.len) return abi.ERR_PARSE;
    @memcpy(buf[0..whole.len], whole);
    buf[whole.len] = 0;
    var p: [*]const u8 = &buf;
    var num: f64 = 0;
    if (!parseNumber(&p, &num)) return abi.ERR_PARSE;
    skipWs(&p);
    if (p[0] != 0 or num != floor(num) or num > 1000000000 or num < -1000000000) return abi.ERR_PARSE;
    out.* = @intFromFloat(num);
    return abi.OK;
}
export fn if_grid_parse_direction(s: ?[*:0]const u8, out_direction: ?*c_int) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    const out = out_direction orelse return abi.ERR_INVALID;
    const whole = trimSlice(text[0..c.strlen(text)]);
    if (eqCiSlice(whole, "ltr")) {
        out.* = 0;
        return abi.OK;
    }
    if (eqCiSlice(whole, "rtl")) {
        out.* = 1;
        return abi.OK;
    }
    return abi.ERR_PARSE;
}
export fn if_grid_item_ext_from_css(order_css: ?[*:0]const u8, baseline: f32, last_baseline: f32, out: ?*ItemExt) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    o.* = .{ .order = 0, .baseline = satBase(baseline), .last_baseline = satBase(last_baseline) };
    if (order_css) |text| {
        var order: c_int = 0;
        const rc = if_grid_parse_order(text, &order);
        if (rc != abi.OK) return rc;
        o.order = order;
    }
    return abi.OK;
}
export fn if_grid_params_ex_from_css(direction_css: ?[*:0]const u8, out: ?*ParamsEx) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    o.* = .{ .direction = 0 };
    if (direction_css) |text| {
        var direction: c_int = 0;
        const rc = if_grid_parse_direction(text, &direction);
        if (rc != abi.OK) return rc;
        o.direction = direction;
    }
    return abi.OK;
}
export fn if_grid_layout_ex(cols: ?[*]const Track, ncols: usize, rows: ?[*]const Track, nrows: usize, items: ?[*]const Item, ext: ?[*]const ItemExt, nitems: usize, params: ?*const Params, params_ex: ?*const ParamsEx, out: ?[*]Rect, col_sizes: ?[*]f32, col_cap: usize, row_sizes: ?[*]f32, row_cap: usize, out_ncols: ?*usize, out_nrows: ?*usize) callconv(.c) c_int {
    const direction: c_int = if (params_ex) |pe| pe.direction else 0;
    return gridLayoutImpl(cols, ncols, rows, nrows, null, 0, null, 0, items, nitems, ext, null, null, direction, params, out, col_sizes, col_cap, row_sizes, row_cap, out_ncols, out_nrows);
}
export fn if_grid_layout_css_ex(cols_css: ?[*:0]const u8, rows_css: ?[*:0]const u8, font_size: f32, items: ?[*]const Item, ext: ?[*]const ItemExt, nitems: usize, params: ?*const Params, params_ex: ?*const ParamsEx, out: ?[*]Rect, col_sizes: ?[*]f32, col_cap: usize, row_sizes: ?[*]f32, row_cap: usize, out_ncols: ?*usize, out_nrows: ?*usize) callconv(.c) c_int {
    const par = params orelse return abi.ERR_INVALID;
    const direction: c_int = if (params_ex) |pe| pe.direction else 0;
    if (rows_css != null and if_grid_is_masonry(rows_css)) {
        var total: f32 = 0;
        const rc = if_grid_masonry_layout_css_ex(cols_css, font_size, items, ext, nitems, params, params_ex, 0, out, col_sizes, col_cap, out_ncols, &total);
        if (out_nrows) |o| o.* = 0;
        if (row_sizes != null and row_cap > 0) row_sizes.?[0] = total;
        return rc;
    }
    if (cols_css != null and if_grid_is_masonry(cols_css)) {
        var total: f32 = 0;
        const rc = if_grid_masonry_layout_css_ex(rows_css, font_size, items, ext, nitems, params, params_ex, 1, out, row_sizes, row_cap, out_nrows, &total);
        if (out_ncols) |o| o.* = 0;
        if (col_sizes != null and col_cap > 0) col_sizes.?[0] = total;
        return rc;
    }
    var col_tracks: [512]Track = undefined;
    var row_tracks: [512]Track = undefined;
    var ncols: usize = 0;
    var nrows: usize = 0;
    if (cols_css) |text| {
        const rc = parseTracksImpl(text, font_size, par.container_w, if (par.gap_x > 0) par.gap_x else 0, &col_tracks, 512, &ncols);
        if (rc != abi.OK) return rc;
    }
    if (rows_css) |text| {
        const rc = parseTracksImpl(text, font_size, par.container_h, if (par.gap_y > 0) par.gap_y else 0, &row_tracks, 512, &nrows);
        if (rc != abi.OK) return rc;
    }
    return gridLayoutImpl(if (ncols > 0) &col_tracks else null, ncols, if (nrows > 0) &row_tracks else null, nrows, null, 0, null, 0, items, nitems, ext, null, null, direction, params, out, col_sizes, col_cap, row_sizes, row_cap, out_ncols, out_nrows);
}
export fn if_grid_layout_css_implicit_ex(cols_css: ?[*:0]const u8, rows_css: ?[*:0]const u8, auto_cols_css: ?[*:0]const u8, auto_rows_css: ?[*:0]const u8, font_size: f32, items: ?[*]const Item, ext: ?[*]const ItemExt, nitems: usize, params: ?*const Params, params_ex: ?*const ParamsEx, out: ?[*]Rect, col_sizes: ?[*]f32, col_cap: usize, row_sizes: ?[*]f32, row_cap: usize, out_ncols: ?*usize, out_nrows: ?*usize) callconv(.c) c_int {
    const par = params orelse return abi.ERR_INVALID;
    const direction: c_int = if (params_ex) |pe| pe.direction else 0;
    var col_tracks: [512]Track = undefined;
    var row_tracks: [512]Track = undefined;
    var auto_col_tracks: [64]Track = undefined;
    var auto_row_tracks: [64]Track = undefined;
    var ncols: usize = 0;
    var nrows: usize = 0;
    var nauto_cols: usize = 0;
    var nauto_rows: usize = 0;
    if (cols_css) |text| {
        const rc = parseTracksImpl(text, font_size, par.container_w, if (par.gap_x > 0) par.gap_x else 0, &col_tracks, 512, &ncols);
        if (rc != abi.OK) return rc;
    }
    if (rows_css) |text| {
        const rc = parseTracksImpl(text, font_size, par.container_h, if (par.gap_y > 0) par.gap_y else 0, &row_tracks, 512, &nrows);
        if (rc != abi.OK) return rc;
    }
    if (auto_cols_css) |text| {
        const rc = parseTracksImpl(text, font_size, par.container_w, if (par.gap_x > 0) par.gap_x else 0, &auto_col_tracks, 64, &nauto_cols);
        if (rc != abi.OK) return rc;
    }
    if (auto_rows_css) |text| {
        const rc = parseTracksImpl(text, font_size, par.container_h, if (par.gap_y > 0) par.gap_y else 0, &auto_row_tracks, 64, &nauto_rows);
        if (rc != abi.OK) return rc;
    }
    return gridLayoutImpl(if (ncols > 0) &col_tracks else null, ncols, if (nrows > 0) &row_tracks else null, nrows, if (nauto_cols > 0) &auto_col_tracks else null, nauto_cols, if (nauto_rows > 0) &auto_row_tracks else null, nauto_rows, items, nitems, ext, null, null, direction, params, out, col_sizes, col_cap, row_sizes, row_cap, out_ncols, out_nrows);
}
export fn if_grid_masonry_layout_ex(tracks: ?[*]const Track, ntracks: usize, items: ?[*]const Item, ext: ?[*]const ItemExt, nitems: usize, params: ?*const Params, params_ex: ?*const ParamsEx, axis: c_int, out: ?[*]Rect, track_sizes: ?[*]f32, track_cap: usize, out_ntracks: ?*usize, out_cross_total: ?*f32) callconv(.c) c_int {
    const direction: c_int = if (params_ex) |pe| pe.direction else 0;
    return masonryLayoutImpl(tracks, ntracks, items, nitems, ext, null, null, direction, params, axis, out, track_sizes, track_cap, out_ntracks, out_cross_total);
}
export fn if_grid_masonry_layout_css_ex(tracks_css: ?[*:0]const u8, font_size: f32, items: ?[*]const Item, ext: ?[*]const ItemExt, nitems: usize, params: ?*const Params, params_ex: ?*const ParamsEx, axis: c_int, out: ?[*]Rect, track_sizes: ?[*]f32, track_cap: usize, out_ntracks: ?*usize, out_cross_total: ?*f32) callconv(.c) c_int {
    const par = params orelse return abi.ERR_INVALID;
    const direction: c_int = if (params_ex) |pe| pe.direction else 0;
    var tracks: [512]Track = undefined;
    var ntracks: usize = 0;
    if (tracks_css) |text| {
        const container: f32 = if (axis == 0) par.container_w else par.container_h;
        const gap: f32 = if (axis == 0) par.gap_x else par.gap_y;
        const rc = parseTracksImpl(text, font_size, container, if (gap > 0) gap else 0, &tracks, 512, &ntracks);
        if (rc != abi.OK) return rc;
    }
    return masonryLayoutImpl(if (ntracks > 0) &tracks else null, ntracks, items, nitems, ext, null, null, direction, params, axis, out, track_sizes, track_cap, out_ntracks, out_cross_total);
}

fn parseTracksInnerEx(s: [*:0]const u8, font_in: f32, container: f64, gap: f64, out: ?[ *]TrackEx, cap: usize, out_len: ?*usize, forced_reps: i64, measure: ?*TrackMeasure) c_int {
    const len_ptr = out_len orelse return abi.ERR_INVALID;
    len_ptr.* = 0;
    const font: f64 = if (font_in > 0 and font_in < 100000) font_in else 16;
    var p: [*]const u8 = s;
    skipWs(&p);
    if (p[0] == 0) return abi.OK;
    if (startsWord(p, "none")) {
        p += 4;
        skipWs(&p);
        if (p[0] != 0) return abi.ERR_PARSE;
        return abi.OK;
    }
    var n: usize = 0;
    while (true) {
        if (n > 10000) return abi.ERR_INVALID;
        if (!skipLineNames(&p)) return abi.ERR_PARSE;
        if (p[0] == 0) break;
        if (startsFn(p, "repeat")) {
            p += 6;
            if (p[0] != '(') return abi.ERR_PARSE;
            p += 1;
            skipWs(&p);
            var count: usize = 0;
            var auto_fill = false;
            var auto_fit = false;
            if (startsWord(p, "auto-fill") or startsWord(p, "auto-fit")) {
                auto_fill = true;
                auto_fit = startsWord(p, "auto-fit");
                while (isAlpha(p[0]) or p[0] == '-') p += 1;
            } else {
                var num: f64 = 0;
                if (!parseNumber(&p, &num)) return abi.ERR_PARSE;
                if (num < 1 or num > 10000 or num != floor(num)) return abi.ERR_PARSE;
                count = @intFromFloat(num);
            }
            skipWs(&p);
            if (p[0] != ',') return abi.ERR_PARSE;
            p += 1;
            var inner: [64]TrackEx = undefined;
            var inner_n: usize = 0;
            while (true) {
                if (!skipLineNames(&p)) return abi.ERR_PARSE;
                if (p[0] == ')') { p += 1; break; }
                if (p[0] == 0) return abi.ERR_PARSE;
                if (startsFn(p, "repeat")) return abi.ERR_PARSE;
                if (inner_n >= 64) return abi.ERR_INVALID;
                if (!parseOneTrackEx(&p, font, container, &inner[inner_n])) return abi.ERR_PARSE;
                inner_n += 1;
            }
            if (inner_n == 0) return abi.ERR_PARSE;
            if (auto_fill) {
                var sum: f64 = 0;
                for (inner[0..inner_n]) |t| sum += trackExCountingSize(t, container);
                if (measure) |m| {
                    m.auto_count += 1;
                    m.inner_sum = sum;
                    m.inner_n = inner_n;
                    count = 0;
                } else if (forced_reps >= 0) {
                    count = @intCast(forced_reps);
                } else {
                    if (!(container > 0)) return abi.ERR_UNSUPPORTED;
                    var m = TrackMeasure{};
                    var measure_len: usize = 0;
                    const mrc = parseTracksInnerEx(s, font_in, container, gap, null, 0, &measure_len, -1, &m);
                    if (mrc != abi.OK) return mrc;
                    if (m.auto_count > 1) return abi.ERR_PARSE;
                    if (!(sum > 0)) {
                        count = 1;
                    } else {
                        const denom = sum + gap * @as(f64, @floatFromInt(inner_n));
                        const budget = container - m.other_sum - gap * @as(f64, @floatFromInt(m.other_n)) + gap;
                        var cnt = floor(budget / denom);
                        if (!(cnt >= 1)) cnt = 1;
                        if (cnt > 10000) cnt = 10000;
                        count = @intFromFloat(cnt);
                    }
                    return parseTracksInnerEx(s, font_in, container, gap, out, cap, out_len, @intCast(count), null);
                }
            }
            if (count > (10000 -| n) / inner_n) return abi.ERR_INVALID;
            if (measure) |m| {
                if (!auto_fill) {
                    for (inner[0..inner_n]) |t| m.other_sum += trackExCountingSize(t, container) * @as(f64, @floatFromInt(count));
                    m.other_n += inner_n * count;
                }
            }
            var r: usize = 0;
            while (r < count) : (r += 1) {
                for (inner[0..inner_n]) |t0| {
                    var t = t0;
                    if (auto_fit) t.kind += 100;
                    if (out) |o| {
                        if (n >= cap) return abi.ERR_INVALID;
                        o[n] = t;
                    }
                    n += 1;
                }
            }
            continue;
        }
        var t: TrackEx = defaultTrackEx();
        if (!parseOneTrackEx(&p, font, container, &t)) return abi.ERR_PARSE;
        if (measure) |m| {
            m.other_sum += trackExCountingSize(t, container);
            m.other_n += 1;
        }
        if (out) |o| {
            if (n >= cap) return abi.ERR_INVALID;
            o[n] = t;
        }
        n += 1;
    }
    len_ptr.* = n;
    return abi.OK;
}

export fn if_grid_parse_tracks_ex(s: ?[*:0]const u8, font_size: f32, container: f32, gap: f32, out: ?[*]TrackEx, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    return parseTracksInnerEx(text, font_size, container, if (gap > 0) gap else 0, out, cap, out_len, -1, null);
}
export fn if_grid_tracks_ex_resolve(in_tracks: ?[*]const TrackEx, count: usize, container: f32, out: ?[*]Track, cap: usize) callconv(.c) c_int {
    if (count > 0 and (in_tracks == null or out == null)) return abi.ERR_INVALID;
    if (count > cap) return abi.ERR_INVALID;
    for (0..count) |i| {
        if (!trackExToTrack(in_tracks.?[i], container, &out.?[i])) return abi.ERR_UNSUPPORTED;
    }
    return abi.OK;
}
export fn if_grid_parse_calc_length(s: ?[*:0]const u8, font_size: f32, out: ?*CalcLengthEx) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const font: f64 = if (font_size > 0 and font_size < 100000) font_size else 16;
    var p: [*]const u8 = text;
    skipWs(&p);
    if (startsWord(p, "auto")) {
        o.* = defaultCalcEx();
        return abi.OK;
    }
    if (startsCalcG(p)) {
        if (!parseCalcArgEx(&p, font, -1, o)) return abi.ERR_PARSE;
    } else {
        var kind: c_int = K_PX;
        var value: f64 = 0;
        if (!parseUnit(&p, font, &kind, &value)) return abi.ERR_PARSE;
        if (kind == K_FR) return abi.ERR_PARSE;
        o.* = .{ .op = 0, .px = .{ @floatCast(if (kind == K_PCT) 0 else value), 0, 0 }, .pct = .{ @floatCast(if (kind == K_PCT) value else 0), 0, 0 } };
    }
    skipWs(&p);
    if (p[0] != 0) return abi.ERR_PARSE;
    return abi.OK;
}
export fn if_grid_calc_length_resolve(len: ?*const CalcLengthEx, container: f32, out_px: ?*f32) callconv(.c) c_int {
    const l = len orelse return abi.ERR_INVALID;
    const o = out_px orelse return abi.ERR_INVALID;
    const r = calcExResolve(l.*, container) orelse return abi.ERR_UNSUPPORTED;
    o.* = @floatCast(r);
    return abi.OK;
}
export fn if_grid_track_calc_resolve(track: ?*const Track, container: f32, out_px: ?*f32) callconv(.c) c_int {
    const t = track orelse return abi.ERR_INVALID;
    const o = out_px orelse return abi.ERR_INVALID;
    var tt = t.*;
    if (tt.kind >= 100) tt.kind -= 100;
    if (tt.kind == K_PX) {
        if (tt.value != tt.value or tt.value > 1.0e15 or tt.value < -1.0e15) return abi.ERR_UNSUPPORTED;
        o.* = tt.value;
        return abi.OK;
    }
    if (tt.kind == K_PCT) {
        if (!(container > 0) or container > 1.0e12) return abi.ERR_UNSUPPORTED;
        const v = @as(f64, container) * tt.value / 100.0;
        if (v != v or v > 1.0e15 or v < -1.0e15) return abi.ERR_UNSUPPORTED;
        o.* = @floatCast(v);
        return abi.OK;
    }
    if (tt.kind == K_CALC) {
        if (!(container > 0) or container > 1.0e12) return abi.ERR_UNSUPPORTED;
        const v = @as(f64, tt.value) + @as(f64, container) * tt.min_value / 100.0;
        if (v != v or v > 1.0e15 or v < -1.0e15) return abi.ERR_UNSUPPORTED;
        o.* = @floatCast(v);
        return abi.OK;
    }
    if (tt.kind == K_EXPR) {
        const tree = calcTreeById(tt.value) orelse return abi.ERR_UNSUPPORTED;
        const v = calcTreeResolve(tree, container) orelse return abi.ERR_UNSUPPORTED;
        o.* = @floatCast(v);
        return abi.OK;
    }
    if (tt.kind == K_MINMAX) {
        if (tt.max_kind == K_FR or tt.max_kind == K_AUTO) return abi.ERR_UNSUPPORTED;
        const mx = if (tt.max_kind == K_CALC) (if (container > 0) tt.max_value + container * tt.value / 100.0 else -1) else resolveArg(tt.max_kind, tt.max_value, container, -1);
        if (mx < 0) return abi.ERR_UNSUPPORTED;
        const mn = if (tt.min_kind == K_CALC) (if (container > 0) tt.min_value + container * tt.value / 100.0 else -1) else resolveArg(tt.min_kind, tt.min_value, container, -1);
        o.* = @floatCast(if (mn > mx) mn else mx);
        return abi.OK;
    }
    return abi.ERR_UNSUPPORTED;
}
export fn if_grid_parse_gap_calc(s: ?[*:0]const u8, font_size: f32, out_row: ?*CalcLengthEx, out_col: ?*CalcLengthEx) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    const pr = out_row orelse return abi.ERR_INVALID;
    const pc = out_col orelse return abi.ERR_INVALID;
    const font: f64 = if (font_size > 0 and font_size < 100000) font_size else 16;
    var p: [*]const u8 = text;
    skipWs(&p);
    if (startsWord(p, "normal")) {
        pr.* = .{ .op = 0, .px = .{ 0, 0, 0 }, .pct = .{ 0, 0, 0 } };
        pc.* = pr.*;
        return abi.OK;
    }
    var vals: [2]CalcLengthEx = undefined;
    var n: usize = 0;
    while (true) {
        skipWs(&p);
        if (p[0] == 0) break;
        if (n >= 2) return abi.ERR_PARSE;
        if (startsCalcG(p)) {
            if (!parseCalcArgEx(&p, font, -1, &vals[n])) return abi.ERR_PARSE;
        } else {
            var kind: c_int = K_PX;
            var value: f64 = 0;
            if (!parseUnit(&p, font, &kind, &value)) return abi.ERR_PARSE;
            if (kind == K_FR) return abi.ERR_PARSE;
            vals[n] = .{ .op = 0, .px = .{ @floatCast(if (kind == K_PCT) 0 else value), 0, 0 }, .pct = .{ @floatCast(if (kind == K_PCT) value else 0), 0, 0 } };
        }
        n += 1;
    }
    if (n == 0) return abi.ERR_PARSE;
    pr.* = vals[0];
    pc.* = if (n == 1) vals[0] else vals[1];
    return abi.OK;
}
fn baselineOf(e: ItemExt, last: bool, size: f64) f64 {
    var base: f64 = if (last and e.last_baseline >= 0 and e.last_baseline < 10000000) e.last_baseline else e.baseline;
    if (base < 0 or base != base) base = size;
    if (base > 10000000) base = 10000000;
    return base;
}
export fn if_grid_container_baseline(rects: ?[*]const Rect, ext: ?[*]const ItemExt, count: usize, out_first_y: ?*f32, out_last_y: ?*f32, out_first_x: ?*f32, out_last_x: ?*f32) callconv(.c) c_int {
    return containerBaselineImpl(rects, ext, null, count, out_first_y, out_last_y, out_first_x, out_last_x);
}
export fn if_grid_container_baseline_ex2(rects: ?[*]const Rect, ext2: ?[*]const ItemExt2, count: usize, out_first_y: ?*f32, out_last_y: ?*f32, out_first_x: ?*f32, out_last_x: ?*f32) callconv(.c) c_int {
    return containerBaselineImpl(rects, null, ext2, count, out_first_y, out_last_y, out_first_x, out_last_x);
}
fn containerBaselineImpl(rects: ?[*]const Rect, ext: ?[*]const ItemExt, ext2: ?[*]const ItemExt2, count: usize, out_first_y: ?*f32, out_last_y: ?*f32, out_first_x: ?*f32, out_last_x: ?*f32) c_int {
    if (count > 100000) return abi.ERR_INVALID;
    if (count > 0 and (rects == null or (ext == null and ext2 == null))) return abi.ERR_INVALID;
    var min_row: c_int = 0;
    var max_row: c_int = 0;
    var min_col: c_int = 0;
    var max_col: c_int = 0;
    var have = false;
    for (0..count) |i| {
        const r = rects.?[i];
        if (r.row < 0 or r.col < 0) continue;
        if (r.x != r.x or r.y != r.y or r.w != r.w or r.h != r.h) continue;
        if (r.x > 10000000 or r.x < -10000000 or r.y > 10000000 or r.y < -10000000 or r.w > 10000000 or r.w < 0 or r.h > 10000000 or r.h < 0) continue;
        if (!have) {
            min_row = r.row;
            max_row = r.row;
            min_col = r.col;
            max_col = r.col;
            have = true;
        } else {
            if (r.row < min_row) min_row = r.row;
            if (r.row > max_row) max_row = r.row;
            if (r.col < min_col) min_col = r.col;
            if (r.col > max_col) max_col = r.col;
        }
    }
    if (!have) return abi.ERR_NOT_FOUND;
    var first_y: f64 = -1e30;
    var last_y: f64 = -1e30;
    var first_x: f64 = -1e30;
    var last_x: f64 = -1e30;
    for (0..count) |i| {
        const r = rects.?[i];
        if (r.x != r.x or r.y != r.y or r.w != r.w or r.h != r.h) continue;
        if (r.x > 10000000 or r.x < -10000000 or r.y > 10000000 or r.y < -10000000 or r.w > 10000000 or r.w < 0 or r.h > 10000000 or r.h < 0) continue;
        if (r.row == min_row) first_y = @max(first_y, r.y + extBaseline(ext, ext2, i, false, false, r.h));
        if (r.row == max_row) last_y = @max(last_y, r.y + extBaseline(ext, ext2, i, false, true, r.h));
        if (r.col == min_col) first_x = @max(first_x, r.x + extBaseline(ext, ext2, i, true, false, r.w));
        if (r.col == max_col) last_x = @max(last_x, r.x + extBaseline(ext, ext2, i, true, true, r.w));
    }
    if (out_first_y) |o| o.* = @floatCast(first_y);
    if (out_last_y) |o| o.* = @floatCast(last_y);
    if (out_first_x) |o| o.* = @floatCast(first_x);
    if (out_last_x) |o| o.* = @floatCast(last_x);
    return abi.OK;
}
export fn if_grid_masonry_container_baseline(rects: ?[*]const Rect, ext: ?[*]const ItemExt, count: usize, axis: c_int, out_first: ?*f32, out_last: ?*f32) callconv(.c) c_int {
    return masonryContainerBaselineImpl(rects, ext, null, count, axis, null, out_first, out_last);
}
export fn if_grid_masonry_container_baseline_ex2(rects: ?[*]const Rect, ext2: ?[*]const ItemExt2, count: usize, axis: c_int, out_first: ?*f32, out_last: ?*f32) callconv(.c) c_int {
    return masonryContainerBaselineImpl(rects, null, ext2, count, axis, null, out_first, out_last);
}
fn masonryContainerBaselineImpl(rects: ?[*]const Rect, ext: ?[*]const ItemExt, ext2: ?[*]const ItemExt2, count: usize, axis: c_int, spans: ?[*]const c_int, out_first: ?*f32, out_last: ?*f32) c_int {
    if (count > 100000) return abi.ERR_INVALID;
    if (axis != 0 and axis != 1) return abi.ERR_INVALID;
    if (count > 0 and (rects == null or (ext == null and ext2 == null))) return abi.ERR_INVALID;
    var first: f64 = -1e30;
    var last: f64 = -1e30;
    var have = false;
    for (0..count) |i| {
        const r = rects.?[i];
        const track = if (axis == 0) r.col else r.row;
        if (track < 0) continue;
        if (r.x != r.x or r.y != r.y or r.w != r.w or r.h != r.h) continue;
        if (r.x > 10000000 or r.x < -10000000 or r.y > 10000000 or r.y < -10000000 or r.w > 10000000 or r.w < 0 or r.h > 10000000 or r.h < 0) continue;
        var is_first = true;
        var is_last = true;
        const span_i: c_int = if (spans) |sp| @min(@max(1, sp[i]), 10000) else 1;
        for (0..count) |j| {
            if (j == i) continue;
            const q = rects.?[j];
            const qt = if (axis == 0) q.col else q.row;
            if (qt < 0) continue;
            if (q.x != q.x or q.y != q.y) continue;
            if (q.x > 10000000 or q.x < -10000000 or q.y > 10000000 or q.y < -10000000) continue;
            const span_j: c_int = if (spans) |sp| @min(@max(1, sp[j]), 10000) else 1;
            if (qt + span_j <= track or track + span_i <= qt) continue;
            const rp: f64 = if (axis == 0) r.y else r.x;
            const qp: f64 = if (axis == 0) q.y else q.x;
            if (qp < rp - 0.0001) is_first = false;
            if (qp > rp + 0.0001) is_last = false;
        }
        const pos: f64 = if (axis == 0) r.y else r.x;
        const size: f64 = if (axis == 0) r.h else r.w;
        if (is_first) {
            first = @max(first, pos + extBaseline(ext, ext2, i, axis == 1, false, size));
            have = true;
        }
        if (is_last) {
            last = @max(last, pos + extBaseline(ext, ext2, i, axis == 1, true, size));
            have = true;
        }
    }
    if (!have) return abi.ERR_NOT_FOUND;
    if (out_first) |o| o.* = @floatCast(first);
    if (out_last) |o| o.* = @floatCast(last);
    return abi.OK;
}
export fn if_flex_container_baseline(rects: ?[*]const FlexRect, items: ?[*]const FlexItem, count: usize, out_first: ?*f32, out_last: ?*f32) callconv(.c) c_int {
    if (count > 100000) return abi.ERR_INVALID;
    if (count > 0 and (rects == null or items == null)) return abi.ERR_INVALID;
    if (count == 0) return abi.ERR_NOT_FOUND;
    var min_line: c_int = rects.?[0].line;
    var max_line: c_int = rects.?[0].line;
    for (0..count) |i| {
        if (rects.?[i].line < min_line) min_line = rects.?[i].line;
        if (rects.?[i].line > max_line) max_line = rects.?[i].line;
    }
    var first: f64 = -1e30;
    var last: f64 = -1e30;
    for (0..count) |i| {
        var base: f64 = items.?[i].baseline;
        if (!(base >= 0) or base > 10000000) base = finiteSize(rects.?[i].cross_size);
        const cpos: f64 = satSize(rects.?[i].cross_pos);
        if (rects.?[i].line == min_line) first = @max(first, cpos + base);
        if (rects.?[i].line == max_line) last = @max(last, cpos + base);
    }
    if (out_first) |o| o.* = @floatCast(first);
    if (out_last) |o| o.* = @floatCast(last);
    return abi.OK;
}

export fn if_grid_item_ext2_from_css(order_css: ?[*:0]const u8, baseline: f32, last_baseline: f32, baseline_x: f32, last_baseline_x: f32, out: ?*ItemExt2) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    o.* = .{ .order = 0, .baseline = satBase(baseline), .last_baseline = satBase(last_baseline), .baseline_x = satBase(baseline_x), .last_baseline_x = satBase(last_baseline_x) };
    if (order_css) |text| {
        var order: c_int = 0;
        const rc = if_grid_parse_order(text, &order);
        if (rc != abi.OK) return rc;
        o.order = order;
    }
    return abi.OK;
}
export fn if_grid_item_ext_to_ext2(ext: ?*const ItemExt, out: ?*ItemExt2) callconv(.c) c_int {
    const e = ext orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    o.* = .{ .order = e.order, .baseline = satBase(e.baseline), .last_baseline = satBase(e.last_baseline), .baseline_x = -1, .last_baseline_x = -1 };
    return abi.OK;
}
export fn if_grid_layout_ex2(cols: ?[*]const Track, ncols: usize, rows: ?[*]const Track, nrows: usize, items: ?[*]const Item, ext2: ?[*]const ItemExt2, nitems: usize, params: ?*const Params, params_ex: ?*const ParamsEx, out: ?[*]Rect, col_sizes: ?[*]f32, col_cap: usize, row_sizes: ?[*]f32, row_cap: usize, out_ncols: ?*usize, out_nrows: ?*usize) callconv(.c) c_int {
    const direction: c_int = if (params_ex) |pe| pe.direction else 0;
    return gridLayoutImpl(cols, ncols, rows, nrows, null, 0, null, 0, items, nitems, null, ext2, null, direction, params, out, col_sizes, col_cap, row_sizes, row_cap, out_ncols, out_nrows);
}
export fn if_grid_masonry_layout_ex2(tracks: ?[*]const Track, ntracks: usize, items: ?[*]const Item, ext2: ?[*]const ItemExt2, nitems: usize, params: ?*const Params, params_ex: ?*const ParamsEx, axis: c_int, out: ?[*]Rect, track_sizes: ?[*]f32, track_cap: usize, out_ntracks: ?*usize, out_cross_total: ?*f32) callconv(.c) c_int {
    const direction: c_int = if (params_ex) |pe| pe.direction else 0;
    return masonryLayoutImpl(tracks, ntracks, items, nitems, null, ext2, null, direction, params, axis, out, track_sizes, track_cap, out_ntracks, out_cross_total);
}
export fn if_grid_item_ext2_to_ext3(ext2: ?*const ItemExt2, min_content_w: f32, max_content_w: f32, min_content_h: f32, max_content_h: f32, out: ?*ItemExt3) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    const e: ItemExt2 = if (ext2) |v| v.* else .{ .order = 0, .baseline = -1, .last_baseline = -1, .baseline_x = -1, .last_baseline_x = -1 };
    o.* = .{ .order = e.order, .baseline = satBase(e.baseline), .last_baseline = satBase(e.last_baseline), .baseline_x = satBase(e.baseline_x), .last_baseline_x = satBase(e.last_baseline_x), .min_content_w = @floatCast(finiteSize(min_content_w)), .max_content_w = @floatCast(finiteSize(max_content_w)), .min_content_h = @floatCast(finiteSize(min_content_h)), .max_content_h = @floatCast(finiteSize(max_content_h)) };
    return abi.OK;
}
export fn if_grid_items_ext3_from_content(items: ?[*]const Item, ext2: ?[*]const ItemExt2, nitems: usize, out: ?[*]ItemExt3) callconv(.c) c_int {
    if (nitems > 0 and (items == null or out == null)) return abi.ERR_INVALID;
    for (0..nitems) |i| {
        const it = items.?[i];
        const cw: f32 = @floatCast(finiteSize(it.content_w));
        const ch: f32 = @floatCast(finiteSize(it.content_h));
        const e: ItemExt2 = if (ext2) |arr| arr[i] else .{ .order = 0, .baseline = -1, .last_baseline = -1, .baseline_x = -1, .last_baseline_x = -1 };
        out.?[i] = .{ .order = e.order, .baseline = satBase(e.baseline), .last_baseline = satBase(e.last_baseline), .baseline_x = satBase(e.baseline_x), .last_baseline_x = satBase(e.last_baseline_x), .min_content_w = cw, .max_content_w = cw, .min_content_h = ch, .max_content_h = ch };
    }
    return abi.OK;
}
export fn if_grid_ext3_supplied_count(ext3: ?[*]const ItemExt3, nitems: usize) callconv(.c) c_int {
    const arr = ext3 orelse return 0;
    var count: c_int = 0;
    for (0..nitems) |i| {
        const e = arr[i];
        if (e.min_content_w >= 0 and e.max_content_w >= e.min_content_w and e.min_content_h >= 0 and e.max_content_h >= e.min_content_h) count += 1;
    }
    return count;
}
export fn if_grid_layout_ex3(cols: ?[*]const Track, ncols: usize, rows: ?[*]const Track, nrows: usize, items: ?[*]const Item, ext3: ?[*]const ItemExt3, nitems: usize, params: ?*const Params, params_ex: ?*const ParamsEx, out: ?[*]Rect, col_sizes: ?[*]f32, col_cap: usize, row_sizes: ?[*]f32, row_cap: usize, out_ncols: ?*usize, out_nrows: ?*usize) callconv(.c) c_int {
    const direction: c_int = if (params_ex) |pe| pe.direction else 0;
    return gridLayoutImpl(cols, ncols, rows, nrows, null, 0, null, 0, items, nitems, null, null, ext3, direction, params, out, col_sizes, col_cap, row_sizes, row_cap, out_ncols, out_nrows);
}
export fn if_grid_masonry_layout_ex3(tracks: ?[*]const Track, ntracks: usize, items: ?[*]const Item, ext3: ?[*]const ItemExt3, nitems: usize, params: ?*const Params, params_ex: ?*const ParamsEx, axis: c_int, out: ?[*]Rect, track_sizes: ?[*]f32, track_cap: usize, out_ntracks: ?*usize, out_cross_total: ?*f32) callconv(.c) c_int {
    const direction: c_int = if (params_ex) |pe| pe.direction else 0;
    return masonryLayoutImpl(tracks, ntracks, items, nitems, null, null, ext3, direction, params, axis, out, track_sizes, track_cap, out_ntracks, out_cross_total);
}
export fn if_grid_layout_css_ex3(cols_css: ?[*:0]const u8, rows_css: ?[*:0]const u8, font_size: f32, items: ?[*]const Item, ext3: ?[*]const ItemExt3, nitems: usize, params: ?*const Params, params_ex: ?*const ParamsEx, out: ?[*]Rect, col_sizes: ?[*]f32, col_cap: usize, row_sizes: ?[*]f32, row_cap: usize, out_ncols: ?*usize, out_nrows: ?*usize) callconv(.c) c_int {
    const par = params orelse return abi.ERR_INVALID;
    if (rows_css != null and if_grid_is_masonry(rows_css)) {
        var total: f32 = 0;
        const rc = if_grid_masonry_layout_css_ex3(cols_css, font_size, items, ext3, nitems, params, params_ex, 0, out, col_sizes, col_cap, out_ncols, &total);
        if (out_nrows) |o| o.* = 0;
        if (row_sizes != null and row_cap > 0) row_sizes.?[0] = total;
        return rc;
    }
    if (cols_css != null and if_grid_is_masonry(cols_css)) {
        var total: f32 = 0;
        const rc = if_grid_masonry_layout_css_ex3(rows_css, font_size, items, ext3, nitems, params, params_ex, 1, out, row_sizes, row_cap, out_nrows, &total);
        if (out_ncols) |o| o.* = 0;
        if (col_sizes != null and col_cap > 0) col_sizes.?[0] = total;
        return rc;
    }
    var col_tracks: [512]Track = undefined;
    var row_tracks: [512]Track = undefined;
    var ncols: usize = 0;
    var nrows: usize = 0;
    if (cols_css) |text| {
        const rc = parseTracksInner(text, font_size, par.container_w, if (par.gap_x > 0) par.gap_x else 0, &col_tracks, 512, &ncols, -1, null);
        if (rc != abi.OK) return rc;
    }
    if (rows_css) |text| {
        const rc = parseTracksInner(text, font_size, par.container_h, if (par.gap_y > 0) par.gap_y else 0, &row_tracks, 512, &nrows, -1, null);
        if (rc != abi.OK) return rc;
    }
    const direction: c_int = if (params_ex) |pe| pe.direction else 0;
    return gridLayoutImpl(if (ncols > 0) &col_tracks else null, ncols, if (nrows > 0) &row_tracks else null, nrows, null, 0, null, 0, items, nitems, null, null, ext3, direction, params, out, col_sizes, col_cap, row_sizes, row_cap, out_ncols, out_nrows);
}
export fn if_grid_layout_css_implicit_ex3(cols_css: ?[*:0]const u8, rows_css: ?[*:0]const u8, auto_cols_css: ?[*:0]const u8, auto_rows_css: ?[*:0]const u8, font_size: f32, items: ?[*]const Item, ext3: ?[*]const ItemExt3, nitems: usize, params: ?*const Params, params_ex: ?*const ParamsEx, out: ?[*]Rect, col_sizes: ?[*]f32, col_cap: usize, row_sizes: ?[*]f32, row_cap: usize, out_ncols: ?*usize, out_nrows: ?*usize) callconv(.c) c_int {
    const par = params orelse return abi.ERR_INVALID;
    if (rows_css != null and if_grid_is_masonry(rows_css)) {
        var total: f32 = 0;
        const rc = if_grid_masonry_layout_css_ex3(cols_css, font_size, items, ext3, nitems, params, params_ex, 0, out, col_sizes, col_cap, out_ncols, &total);
        if (out_nrows) |o| o.* = 0;
        if (row_sizes != null and row_cap > 0) row_sizes.?[0] = total;
        return rc;
    }
    if (cols_css != null and if_grid_is_masonry(cols_css)) {
        var total: f32 = 0;
        const rc = if_grid_masonry_layout_css_ex3(rows_css, font_size, items, ext3, nitems, params, params_ex, 1, out, row_sizes, row_cap, out_nrows, &total);
        if (out_ncols) |o| o.* = 0;
        if (col_sizes != null and col_cap > 0) col_sizes.?[0] = total;
        return rc;
    }
    var col_tracks: [512]Track = undefined;
    var row_tracks: [512]Track = undefined;
    var auto_col_tracks: [64]Track = undefined;
    var auto_row_tracks: [64]Track = undefined;
    var ncols: usize = 0;
    var nrows: usize = 0;
    var nauto_cols: usize = 0;
    var nauto_rows: usize = 0;
    if (cols_css) |text| {
        const rc = parseTracksInner(text, font_size, par.container_w, if (par.gap_x > 0) par.gap_x else 0, &col_tracks, 512, &ncols, -1, null);
        if (rc != abi.OK) return rc;
    }
    if (rows_css) |text| {
        const rc = parseTracksInner(text, font_size, par.container_h, if (par.gap_y > 0) par.gap_y else 0, &row_tracks, 512, &nrows, -1, null);
        if (rc != abi.OK) return rc;
    }
    if (auto_cols_css) |text| {
        const rc = parseTracksInner(text, font_size, par.container_w, if (par.gap_x > 0) par.gap_x else 0, &auto_col_tracks, 64, &nauto_cols, -1, null);
        if (rc != abi.OK) return rc;
    }
    if (auto_rows_css) |text| {
        const rc = parseTracksInner(text, font_size, par.container_h, if (par.gap_y > 0) par.gap_y else 0, &auto_row_tracks, 64, &nauto_rows, -1, null);
        if (rc != abi.OK) return rc;
    }
    const direction: c_int = if (params_ex) |pe| pe.direction else 0;
    return gridLayoutImpl(if (ncols > 0) &col_tracks else null, ncols, if (nrows > 0) &row_tracks else null, nrows, if (nauto_cols > 0) &auto_col_tracks else null, nauto_cols, if (nauto_rows > 0) &auto_row_tracks else null, nauto_rows, items, nitems, null, null, ext3, direction, params, out, col_sizes, col_cap, row_sizes, row_cap, out_ncols, out_nrows);
}
export fn if_grid_masonry_layout_css_ex3(tracks_css: ?[*:0]const u8, font_size: f32, items: ?[*]const Item, ext3: ?[*]const ItemExt3, nitems: usize, params: ?*const Params, params_ex: ?*const ParamsEx, axis: c_int, out: ?[*]Rect, track_sizes: ?[*]f32, track_cap: usize, out_ntracks: ?*usize, out_cross_total: ?*f32) callconv(.c) c_int {
    const par = params orelse return abi.ERR_INVALID;
    const text = tracks_css orelse return abi.ERR_INVALID;
    var tracks: [512]Track = undefined;
    var ntracks: usize = 0;
    const container: f64 = if (axis == 0) par.container_w else par.container_h;
    const gap: f64 = if (axis == 0) (if (par.gap_x > 0) par.gap_x else 0) else (if (par.gap_y > 0) par.gap_y else 0);
    const rc = parseTracksInner(text, font_size, container, gap, &tracks, 512, &ntracks, -1, null);
    if (rc != abi.OK) return rc;
    const direction: c_int = if (params_ex) |pe| pe.direction else 0;
    return masonryLayoutImpl(if (ntracks > 0) &tracks else null, ntracks, items, nitems, null, null, ext3, direction, params, axis, out, track_sizes, track_cap, out_ntracks, out_cross_total);
}
fn resolveTracksExAlloc(in_tracks: ?[*]const TrackEx, count: usize, container: f64) ?[*]Track {
    if (count == 0) return null;
    const mem = c.calloc(count, @sizeOf(Track)) orelse return null;
    const arr: [*]Track = @ptrCast(@alignCast(mem));
    for (0..count) |i| {
        if (!trackExToTrack(in_tracks.?[i], container, &arr[i])) {
            c.free(mem);
            return null;
        }
    }
    return arr;
}
export fn if_grid_layout_tracks_ex(cols_ex: ?[*]const TrackEx, ncols: usize, rows_ex: ?[*]const TrackEx, nrows: usize, items: ?[*]const Item, ext2: ?[*]const ItemExt2, nitems: usize, params: ?*const Params, params_ex: ?*const ParamsEx, out: ?[*]Rect, col_sizes: ?[*]f32, col_cap: usize, row_sizes: ?[*]f32, row_cap: usize, out_ncols: ?*usize, out_nrows: ?*usize) callconv(.c) c_int {
    const par = params orelse return abi.ERR_INVALID;
    if (ncols > 0 and cols_ex == null) return abi.ERR_INVALID;
    if (nrows > 0 and rows_ex == null) return abi.ERR_INVALID;
    if (ncols > 10000 or nrows > 10000) return abi.ERR_INVALID;
    const cols = resolveTracksExAlloc(cols_ex, ncols, par.container_w);
    defer if (cols) |arr| c.free(arr);
    if (ncols > 0 and cols == null) return abi.ERR_UNSUPPORTED;
    const rows = resolveTracksExAlloc(rows_ex, nrows, par.container_h);
    defer if (rows) |arr| c.free(arr);
    if (nrows > 0 and rows == null) return abi.ERR_UNSUPPORTED;
    const direction: c_int = if (params_ex) |pe| pe.direction else 0;
    return gridLayoutImpl(cols, ncols, rows, nrows, null, 0, null, 0, items, nitems, null, ext2, null, direction, params, out, col_sizes, col_cap, row_sizes, row_cap, out_ncols, out_nrows);
}
export fn if_grid_masonry_layout_tracks_ex(tracks_ex: ?[*]const TrackEx, ntracks: usize, items: ?[*]const Item, ext2: ?[*]const ItemExt2, nitems: usize, params: ?*const Params, params_ex: ?*const ParamsEx, axis: c_int, out: ?[*]Rect, track_sizes: ?[*]f32, track_cap: usize, out_ntracks: ?*usize, out_cross_total: ?*f32) callconv(.c) c_int {
    const par = params orelse return abi.ERR_INVALID;
    if (axis != 0 and axis != 1) return abi.ERR_INVALID;
    if (ntracks > 0 and tracks_ex == null) return abi.ERR_INVALID;
    if (ntracks > 10000) return abi.ERR_INVALID;
    const container: f64 = if (axis == 0) par.container_w else par.container_h;
    const tracks = resolveTracksExAlloc(tracks_ex, ntracks, container);
    defer if (tracks) |arr| c.free(arr);
    if (ntracks > 0 and tracks == null) return abi.ERR_UNSUPPORTED;
    const direction: c_int = if (params_ex) |pe| pe.direction else 0;
    return masonryLayoutImpl(tracks, ntracks, items, nitems, null, ext2, null, direction, params, axis, out, track_sizes, track_cap, out_ntracks, out_cross_total);
}
export fn if_grid_layout_css_tracks_ex(cols_css: ?[*:0]const u8, rows_css: ?[*:0]const u8, font_size: f32, items: ?[*]const Item, ext2: ?[*]const ItemExt2, nitems: usize, params: ?*const Params, params_ex: ?*const ParamsEx, out: ?[*]Rect, col_sizes: ?[*]f32, col_cap: usize, row_sizes: ?[*]f32, row_cap: usize, out_ncols: ?*usize, out_nrows: ?*usize) callconv(.c) c_int {
    const par = params orelse return abi.ERR_INVALID;
    var col_ex: [512]TrackEx = undefined;
    var row_ex: [512]TrackEx = undefined;
    var ncols: usize = 0;
    var nrows: usize = 0;
    if (cols_css) |text| {
        var rc = parseTracksInnerEx(text, font_size, -1, if (par.gap_x > 0) par.gap_x else 0, &col_ex, 512, &ncols, -1, null);
        if (rc == abi.ERR_UNSUPPORTED) rc = parseTracksInnerEx(text, font_size, par.container_w, if (par.gap_x > 0) par.gap_x else 0, &col_ex, 512, &ncols, -1, null);
        if (rc != abi.OK) return rc;
    }
    if (rows_css) |text| {
        var rc = parseTracksInnerEx(text, font_size, -1, if (par.gap_y > 0) par.gap_y else 0, &row_ex, 512, &nrows, -1, null);
        if (rc == abi.ERR_UNSUPPORTED) rc = parseTracksInnerEx(text, font_size, par.container_h, if (par.gap_y > 0) par.gap_y else 0, &row_ex, 512, &nrows, -1, null);
        if (rc != abi.OK) return rc;
    }
    return if_grid_layout_tracks_ex(if (ncols > 0) &col_ex else null, ncols, if (nrows > 0) &row_ex else null, nrows, items, ext2, nitems, params, params_ex, out, col_sizes, col_cap, row_sizes, row_cap, out_ncols, out_nrows);
}
export fn if_grid_gap_calc_resolve(row: ?*const CalcLengthEx, col: ?*const CalcLengthEx, basis_x: f32, basis_y: f32, out_gap_x: ?*f32, out_gap_y: ?*f32) callconv(.c) c_int {
    const r = row orelse return abi.ERR_INVALID;
    const cl = col orelse return abi.ERR_INVALID;
    const resolve = struct {
        fn f(ex: CalcLengthEx, basis: f64) f64 {
            if (ex.op == 4 or ex.op == 5) return 0;
            if (basis > 0) {
                if (calcExResolve(ex, basis)) |v| return @max(0, v);
                return 0;
            }
            if (ex.op == 6) {
                if (calcTreeById(ex.px[0])) |tree_in| {
                    var tree = tree_in;
                    const n: usize = if (tree.node_count > 0) @intCast(tree.node_count) else 0;
                    for (0..@min(n, 32)) |i| tree.nodes[i].pct = 0;
                    if (calcTreeResolve(tree, 1)) |v| return @max(0, v);
                }
                return 0;
            }
            var w = ex;
            for (0..3) |i| w.pct[i] = 0;
            if (calcExResolve(w, 1)) |v| return @max(0, v);
            return 0;
        }
    }.f;
    if (out_gap_y) |o| o.* = @floatCast(resolve(r.*, basis_y));
    if (out_gap_x) |o| o.* = @floatCast(resolve(cl.*, basis_x));
    return abi.OK;
}
export fn if_grid_params_gap_calc(params: ?*Params, gap_css: ?[*:0]const u8, font_size: f32) callconv(.c) c_int {
    const par = params orelse return abi.ERR_INVALID;
    const text = gap_css orelse return abi.ERR_INVALID;
    var row: CalcLengthEx = undefined;
    var col: CalcLengthEx = undefined;
    const rc = if_grid_parse_gap_calc(text, font_size, &row, &col);
    if (rc != abi.OK) return rc;
    return if_grid_gap_calc_resolve(&row, &col, par.container_w, par.container_h, &par.gap_x, &par.gap_y);
}
fn trackExToTrackTree(ex: TrackEx, out: *TrackTree) bool {
    out.kind = ex.kind;
    out.value = calcExToTree(ex.value) orelse return false;
    out.min_value = calcExToTree(ex.min_value) orelse return false;
    out.max_value = calcExToTree(ex.max_value) orelse return false;
    return true;
}
fn trackTreeToTrackEx(tree: TrackTree, out: *TrackEx) bool {
    out.kind = tree.kind;
    out.value = calcTreeToEx(tree.value) orelse return false;
    out.min_value = calcTreeToEx(tree.min_value) orelse return false;
    out.max_value = calcTreeToEx(tree.max_value) orelse return false;
    return true;
}
