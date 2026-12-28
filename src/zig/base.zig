const builtin = @import("builtin");
const abi = @import("abi.zig");
const c = abi.c;

const max_usize: usize = ~@as(usize, 0);

const lower_table: [256]u8 = blk: {
    var t: [256]u8 = undefined;
    for (0..256) |i| {
        t[i] = if (i >= 'A' and i <= 'Z') @intCast(i + 32) else @intCast(i);
    }
    break :blk t;
};
const space_table: [256]bool = blk: {
    var t: [256]bool = undefined;
    for (0..256) |i| {
        t[i] = i == ' ' or i == '\t' or i == '\n' or i == 0x0B or i == 0x0C or i == '\r';
    }
    break :blk t;
};
const digit_table: [256]bool = blk: {
    var t: [256]bool = undefined;
    for (0..256) |i| {
        t[i] = i >= '0' and i <= '9';
    }
    break :blk t;
};
const alpha_table: [256]bool = blk: {
    var t: [256]bool = undefined;
    for (0..256) |i| {
        t[i] = (i >= 'a' and i <= 'z') or (i >= 'A' and i <= 'Z');
    }
    break :blk t;
};

fn lowerByte(ch: u8) u8 {
    return lower_table[ch];
}
fn isSpace(ch: u8) bool {
    return space_table[ch];
}
fn isDigit(ch: u8) bool {
    return digit_table[ch];
}
fn isAlpha(ch: u8) bool {
    return alpha_table[ch];
}
fn freePtr(p: ?*anyopaque) void {
    c.free(p);
}

extern fn if_mem_alloc_ex(mem: ?*anyopaque, size: usize, alignment: usize, category: c_int, tab: u32, origin: u32) ?*anyopaque;
extern fn if_mem_realloc_ex(mem: ?*anyopaque, ptr: ?*anyopaque, new_size: usize, alignment: usize, category: c_int, tab: u32, origin: u32) ?*anyopaque;
extern fn if_mem_free(mem: ?*anyopaque, ptr: ?*anyopaque) void;
const mem_owner_of_fn = @extern(*const fn (?*anyopaque) callconv(.c) ?*anyopaque, .{ .name = "if_mem_owner_of", .linkage = .weak });
const idna_to_ascii_fn = @extern(*const fn (?[*:0]const u8, ?*abi.Buf) callconv(.c) c_int, .{ .name = "if_idna_to_ascii", .linkage = .weak });
fn bufOwnerMem(data: ?*anyopaque) ?*anyopaque {
    const d = data orelse return null;
    if (mem_owner_of_fn) |f| {
        if (@intFromPtr(f) != 0) return f(d);
    }
    return null;
}

const ArenaBlock = struct {
    next: ?*ArenaBlock,
    cap: usize,
    used: usize,
    data: [*]u8,
    seq: u64 = 0,
};
const ArenaImpl = struct {
    head: ?*ArenaBlock,
    block_size: usize,
    bytes_used: usize,
    bytes_reserved: usize,
    mem: ?*anyopaque = null,
    category: c_int = 0,
    tab: u32 = 0,
    origin: u32 = 0,
    accounted: usize = 0,
    impl_accounted: bool = false,
    block_count: usize = 0,
    alloc_count: usize = 0,
    failed_count: usize = 0,
    injected_count: usize = 0,
    fail_at: usize = 0,
    fail_every: usize = 0,
    alloc_seq: usize = 0,
    fail_permille: u32 = 0,
    rng: u64 = 0x9e3779b97f4a7c15,
    cp_head: ?*ArenaBlock = null,
    cp_depth: usize = 0,
    limit: usize = 0,
    next_seq: u64 = 1,
    cp_entries: ?[*]ArenaCpEntry = null,
    cp_cap: usize = 0,
    cp_generation: u64 = 1,
};
const ArenaCpEntry = struct {
    seq: u64 = 0,
    head: ?*ArenaBlock = null,
    used: usize = 0,
    bytes: usize = 0,
    reserved: usize = 0,
    blocks: usize = 0,
};

fn arenaShouldInject(a: *ArenaImpl) bool {
    a.alloc_seq += 1;
    if (a.fail_at != 0) {
        a.fail_at -= 1;
        if (a.fail_at == 0) {
            a.injected_count += 1;
            return true;
        }
    }
    if (a.fail_every != 0 and a.alloc_seq % a.fail_every == 0) {
        a.injected_count += 1;
        return true;
    }
    if (a.fail_permille != 0) {
        var x = a.rng;
        x ^= x >> 12;
        x ^= x << 25;
        x ^= x >> 27;
        a.rng = x;
        const r = (x *% 0x2545f4914f6cdd1d) >> 32;
        if (r % 1000 < a.fail_permille) {
            a.injected_count += 1;
            return true;
        }
    }
    return false;
}

fn arenaRawAlloc(a: *ArenaImpl, size: usize) ?*anyopaque {
    if (a.mem) |m| return if_mem_alloc_ex(m, size, 16, a.category, a.tab, a.origin);
    return c.malloc(size);
}

fn arenaRawFree(a: *ArenaImpl, ptr: ?*anyopaque) void {
    if (ptr == null) return;
    if (a.mem) |m| {
        if_mem_free(m, ptr);
    } else {
        c.free(ptr);
    }
}

fn arenaImpl(a: ?*abi.Arena) ?*ArenaImpl {
    const p = a orelse return null;
    return @ptrCast(@alignCast(p));
}
fn arenaImplConst(a: ?*const abi.Arena) ?*const ArenaImpl {
    const p = a orelse return null;
    return @ptrCast(@alignCast(p));
}

export fn if_arena_new(block_size: usize) callconv(.c) ?*abi.Arena {
    return if_arena_new_ex(block_size, null, 0, 0, 0);
}

export fn if_arena_new_ex(block_size: usize, mem: ?*anyopaque, category: c_int, tab: u32, origin: u32) callconv(.c) ?*abi.Arena {
    const raw = if (mem) |m| if_mem_alloc_ex(m, @sizeOf(ArenaImpl), 16, category, tab, origin) orelse return null else c.malloc(@sizeOf(ArenaImpl)) orelse return null;
    const a: *ArenaImpl = @ptrCast(@alignCast(raw));
    a.* = .{
        .head = null,
        .block_size = if (block_size != 0) block_size else 8192,
        .bytes_used = 0,
        .bytes_reserved = 0,
        .mem = mem,
        .category = category,
        .tab = tab,
        .origin = origin,
        .accounted = if (mem != null) @sizeOf(ArenaImpl) else 0,
        .impl_accounted = mem != null,
    };
    if (a.block_size < 64) a.block_size = 64;
    if (a.block_size > 1024 * 1024) a.block_size = 1024 * 1024;
    return @ptrCast(a);
}

export fn if_arena_attach_mem(a_in: ?*abi.Arena, mem: ?*anyopaque, category: c_int, tab: u32, origin: u32) callconv(.c) c_int {
    const a = arenaImpl(a_in) orelse return abi.ERR_INVALID;
    if (mem == null or a.mem != null or a.head != null or a.cp_entries != null) return abi.ERR_INVALID;
    a.mem = mem;
    a.category = category;
    a.tab = tab;
    a.origin = origin;
    a.accounted = @sizeOf(ArenaImpl);
    return abi.OK;
}

export fn if_arena_detach_mem(a_in: ?*abi.Arena) callconv(.c) c_int {
    const a = arenaImpl(a_in) orelse return abi.ERR_INVALID;
    if (a.mem == null or a.head != null or a.impl_accounted) return abi.ERR_INVALID;
    if (a.cp_entries) |entries| {
        if (a.mem) |m| if_mem_free(m, @ptrCast(entries));
        a.cp_entries = null;
        a.cp_cap = 0;
        a.cp_depth = 0;
    }
    a.mem = null;
    a.category = 0;
    a.tab = 0;
    a.origin = 0;
    a.accounted = 0;
    return abi.OK;
}

export fn if_arena_reset(a_in: ?*abi.Arena) callconv(.c) void {
    const a = arenaImpl(a_in) orelse return;
    var b = a.head;
    while (b) |blk| {
        const next = blk.next;
        arenaRawFree(a, @ptrCast(blk));
        b = next;
    }
    a.head = null;
    a.bytes_used = 0;
    a.bytes_reserved = 0;
    a.block_count = 0;
    a.cp_head = null;
    a.cp_depth = 0;
    a.accounted = if (a.mem != null) @sizeOf(ArenaImpl) + a.cp_cap * @sizeOf(ArenaCpEntry) else 0;
    a.cp_generation +%= 1;
    if (a.cp_generation == 0) a.cp_generation = 1;
}


export fn if_arena_destroy(a_in: ?*abi.Arena) callconv(.c) void {
    const a = arenaImpl(a_in) orelse return;
    if_arena_reset(a_in);
    arenaRawFree(a, @ptrCast(a.cp_entries));
    a.cp_entries = null;
    a.cp_cap = 0;
    if (a.impl_accounted) {
        if (a.mem) |m| if_mem_free(m, @ptrCast(a));
    } else {
        c.free(@ptrCast(a));
    }
}

pub const ArenaCheckpoint = extern struct { head: ?*anyopaque = null, head_used: usize = 0, bytes_used: usize = 0, bytes_reserved: usize = 0, block_count: usize = 0 };
export fn if_arena_checkpoint(a_in: ?*abi.Arena, out: ?*ArenaCheckpoint) callconv(.c) c_int {
    if (out) |o| o.* = .{};
    const a = arenaImpl(a_in) orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (a.cp_depth >= 64) return abi.ERR_OOM;
    if (a.cp_depth == a.cp_cap) {
        const new_cap: usize = if (a.cp_cap == 0) 8 else a.cp_cap * 2;
        const raw = if (a.mem) |m| if_mem_realloc_ex(m, @ptrCast(a.cp_entries), new_cap * @sizeOf(ArenaCpEntry), 16, a.category, a.tab, a.origin) else c.realloc(@ptrCast(a.cp_entries), new_cap * @sizeOf(ArenaCpEntry));
        const grown = raw orelse return abi.ERR_OOM;
        if (a.mem != null) a.accounted += (new_cap - a.cp_cap) * @sizeOf(ArenaCpEntry);
        a.cp_entries = @ptrCast(@alignCast(grown));
        a.cp_cap = new_cap;
    }
    if (a.cp_depth == 0) a.cp_head = a.head;
    const entries = a.cp_entries orelse return abi.ERR_OOM;
    entries[a.cp_depth] = .{ .seq = a.next_seq, .head = a.head, .used = if (a.head) |h| h.used else 0, .bytes = a.bytes_used, .reserved = a.bytes_reserved, .blocks = a.block_count };
    a.next_seq += 1;
    if (a.next_seq == 0) a.next_seq = 1;
    a.cp_depth += 1;
    o.* = .{ .head = if (a.head) |h| @ptrCast(h) else null, .head_used = if (a.head) |h| h.used else 0, .bytes_used = a.bytes_used, .bytes_reserved = a.bytes_reserved, .block_count = a.block_count };
    return abi.OK;
}
export fn if_arena_rewind(a_in: ?*abi.Arena, cp: ?*const ArenaCheckpoint) callconv(.c) c_int {
    const a = arenaImpl(a_in) orelse return abi.ERR_INVALID;
    const cpt = cp orelse return abi.ERR_INVALID;
    if (cpt.bytes_used > cpt.bytes_reserved) return abi.ERR_INVALID;
    if (cpt.bytes_reserved > a.bytes_reserved or cpt.block_count > a.block_count) return abi.ERR_INVALID;
    if (cpt.head == null and (cpt.head_used != 0 or cpt.bytes_used != 0 or cpt.bytes_reserved != 0 or cpt.block_count != 0)) return abi.ERR_INVALID;
    if (a.cp_depth == 0 and cpt.head != null) return abi.ERR_INVALID;
    var b = a.head;
    var found = cpt.head == null;
    var match_depth: ?usize = null;
    if (a.cp_depth > 0) {
        var d = a.cp_depth;
        const entries = a.cp_entries orelse return abi.ERR_INVALID;
        while (d > 0) {
            d -= 1;
            const h: ?*anyopaque = if (entries[d].head) |hh| @ptrCast(hh) else null;
            if (h == cpt.head and entries[d].used == cpt.head_used and entries[d].bytes == cpt.bytes_used and entries[d].reserved == cpt.bytes_reserved and entries[d].blocks == cpt.block_count) { match_depth = d; found = true; break; }
        }
        if (match_depth == null) return abi.ERR_INVALID;
    }
    if (!found) {
        while (b) |blk| {
            if (@as(?*anyopaque, @ptrCast(blk)) == cpt.head) { found = true; break; }
            b = blk.next;
        }
    }
    if (!found) return abi.ERR_INVALID;
    if (cpt.head) |hh| {
        const hb: *ArenaBlock = @ptrCast(@alignCast(hh));
        if (cpt.head_used > hb.cap) return abi.ERR_INVALID;
    }
    b = a.head;
    while (b) |blk| {
        if (@as(?*anyopaque, @ptrCast(blk)) == cpt.head) break;
        const next = blk.next;
        if (a.mem != null) a.accounted = abi.satSub(a.accounted, @sizeOf(ArenaBlock) + blk.cap);
        arenaRawFree(a, @ptrCast(blk));
        b = next;
    }
    a.head = if (cpt.head) |h| @ptrCast(@alignCast(h)) else null;
    if (match_depth) |d| {
        a.cp_depth = d;
    } else if (a.cp_depth > 0) {
        a.cp_depth -= 1;
    }
    if (a.cp_depth == 0) a.cp_head = null else a.cp_head = a.cp_entries.?[0].head;
    if (a.head) |h| h.used = cpt.head_used;
    if (match_depth != null) {
        a.bytes_used = cpt.bytes_used;
        a.bytes_reserved = cpt.bytes_reserved;
        a.block_count = cpt.block_count;
    } else {
        var used_sum: usize = 0;
        var reserved_sum: usize = 0;
        var count_sum: usize = 0;
        var chain = a.head;
        while (chain) |blk| : (chain = blk.next) {
            used_sum = abi.satAdd(used_sum, blk.used);
            reserved_sum = abi.satAdd(reserved_sum, blk.cap);
            count_sum += 1;
        }
        a.bytes_used = used_sum;
        a.bytes_reserved = reserved_sum;
        a.block_count = count_sum;
    }
    return abi.OK;
}
pub const ArenaCheckpointEx = extern struct { seq: u64 = 0, generation: u64 = 0, head: ?*anyopaque = null, head_used: usize = 0, bytes_used: usize = 0, bytes_reserved: usize = 0, block_count: usize = 0 };
export fn if_arena_clear(a_in: ?*abi.Arena) callconv(.c) void {
    const a = arenaImpl(a_in) orelse return;
    var b = a.head;
    var keep: ?*ArenaBlock = null;
    while (b) |blk| {
        const next = blk.next;
        if (keep == null and blk.cap <= 256 * 1024) {
            blk.used = 0;
            blk.next = null;
            keep = blk;
        } else {
            a.bytes_reserved = abi.satSub(a.bytes_reserved, blk.cap);
            a.block_count = abi.satSub(a.block_count, 1);
            if (a.mem != null) a.accounted = abi.satSub(a.accounted, @sizeOf(ArenaBlock) + blk.cap);
            arenaRawFree(a, @ptrCast(blk));
        }
        b = next;
    }
    a.head = keep;
    a.bytes_used = 0;
    a.cp_head = null;
    a.cp_depth = 0;
    a.cp_generation +%= 1;
    if (a.cp_generation == 0) a.cp_generation = 1;
}
fn arenaBlockProtected(a: *ArenaImpl, blk: *ArenaBlock) bool {
    if (a.cp_depth == 0) return false;
    const entries = a.cp_entries orelse return false;
    if (blk.seq < entries[0].seq) return true;
    var d: usize = 0;
    while (d < a.cp_depth) : (d += 1) {
        if (entries[d].head == blk) return true;
    }
    return false;
}
fn arenaShrinkTo(a: *ArenaImpl, max_reserved: usize) usize {
    var freed: usize = 0;
    var prev: ?*ArenaBlock = null;
    var b = a.head;
    while (b) |blk| {
        const next = blk.next;
        if (blk.used == 0 and a.bytes_reserved > max_reserved and !arenaBlockProtected(a, blk)) {
            if (prev) |pv| pv.next = next else a.head = next;
            freed += blk.cap;
            a.bytes_reserved = abi.satSub(a.bytes_reserved, blk.cap);
            a.block_count = abi.satSub(a.block_count, 1);
            if (a.cp_entries) |entries| {
                var d: usize = 0;
                while (d < a.cp_depth) : (d += 1) {
                    if (blk.seq < entries[d].seq) {
                        entries[d].reserved = abi.satSub(entries[d].reserved, blk.cap);
                        entries[d].blocks = abi.satSub(entries[d].blocks, 1);
                    }
                }
            }
            if (a.mem != null) a.accounted = abi.satSub(a.accounted, @sizeOf(ArenaBlock) + blk.cap);
            arenaRawFree(a, @ptrCast(blk));
        } else {
            prev = blk;
        }
        b = next;
    }
    return freed;
}
export fn if_arena_alloc(a_in: ?*abi.Arena, size_in: usize, align_in: usize) callconv(.c) ?*anyopaque {
    const a = arenaImpl(a_in) orelse return null;
    var alignment = align_in;
    if (alignment == 0) alignment = 16;
    if ((alignment & (alignment - 1)) != 0 or alignment > 65536) {
        a.failed_count += 1;
        return null;
    }
    var size = size_in;
    if (size == 0) size = 1;
    if (size > abi.max_alloc) {
        a.failed_count += 1;
        return null;
    }
    if (size > max_usize - alignment) {
        a.failed_count += 1;
        return null;
    }
    if (arenaShouldInject(a)) {
        a.failed_count += 1;
        return null;
    }
    {
        var scan = a.head;
        var scanned: usize = 0;
        while (scan) |b| : (scan = b.next) {
            scanned += 1;
            if (scanned > 32) break;
            if (a.cp_depth > 0 and a.cp_entries != null) {
                const latest = a.cp_entries.?[a.cp_depth - 1];
                if (b.seq < latest.seq and b != latest.head) continue;
            }
            const cur = @intFromPtr(b.data) + b.used;
            const aligned = (cur + alignment - 1) & ~(alignment - 1);
            const off = b.used + (aligned - cur);
            if (off <= b.cap and size <= b.cap - off) {
                const delta = (off - b.used) + size;
                if (a.limit != 0 and delta > a.limit -| a.bytes_used) continue;
                a.bytes_used = abi.satAdd(a.bytes_used, delta);
                b.used = off + size;
                a.alloc_count += 1;
                return @ptrCast(b.data + off);
            }
        }
    }
    if (a.limit != 0 and size > a.limit) {
        a.failed_count += 1;
        return null;
    }
    var cap = a.block_size;
    if (a.bytes_reserved > cap) cap = @min(@max(a.bytes_reserved / 2, cap), 1024 * 1024);
    const need = size + alignment;
    if (cap < need) cap = need;
    if (a.limit != 0) {
        if (a.bytes_reserved >= a.limit or cap > a.limit - a.bytes_reserved) {
            if (a.bytes_reserved < a.limit and need <= a.limit - a.bytes_reserved) {
                cap = need;
            } else {
                a.failed_count += 1;
                return null;
            }
        }
    }
    const raw_blk = arenaRawAlloc(a, @sizeOf(ArenaBlock) + cap) orelse {
        a.failed_count += 1;
        return null;
    };
    const nb: *ArenaBlock = @ptrCast(@alignCast(raw_blk));
    nb.data = @as([*]u8, @ptrCast(raw_blk)) + @sizeOf(ArenaBlock);
    nb.cap = cap;
    nb.used = 0;
    nb.seq = a.next_seq;
    a.next_seq += 1;
    if (a.next_seq == 0) a.next_seq = 1;
    nb.next = a.head;
    a.head = nb;
    a.bytes_reserved = abi.satAdd(a.bytes_reserved, cap);
    a.block_count += 1;
    if (a.mem != null) a.accounted = abi.satAdd(a.accounted, @sizeOf(ArenaBlock) + cap);
    const base = @intFromPtr(nb.data);
    const aligned = (base + alignment - 1) & ~(alignment - 1);
    const off = aligned - base;
    nb.used = off + size;
    a.bytes_used = abi.satAdd(a.bytes_used, off + size);
    a.alloc_count += 1;
    return @ptrCast(nb.data + off);
}

export fn if_arena_alloc_zero(a: ?*abi.Arena, size: usize, alignment: usize) callconv(.c) ?*anyopaque {
    const p = if_arena_alloc(a, size, alignment) orelse return null;
    _ = c.memset(p, 0, if (size != 0) size else 1);
    return p;
}

export fn if_arena_strndup(a: ?*abi.Arena, s: ?[*]const u8, n: usize) callconv(.c) ?[*:0]u8 {
    const src = s orelse return null;
    if (a == null) return null;
    if (n == max_usize) return null;
    const raw = if_arena_alloc(a, n + 1, 1) orelse return null;
    const p: [*]u8 = @ptrCast(raw);
    _ = c.memcpy(p, src, n);
    p[n] = 0;
    return @ptrCast(p);
}

export fn if_arena_strdup(a: ?*abi.Arena, s: ?[*:0]const u8) callconv(.c) ?[*:0]u8 {
    const src = s orelse return null;
    const n = abi.boundedLen(src, abi.max_cstr_scan) orelse return null;
    return if_arena_strndup(a, src, n);
}

export fn if_arena_bytes_used(a: ?*const abi.Arena) callconv(.c) usize {
    const impl = arenaImplConst(a) orelse return 0;
    return impl.bytes_used;
}

export fn if_arena_bytes_reserved(a: ?*const abi.Arena) callconv(.c) usize {
    const impl = arenaImplConst(a) orelse return 0;
    return impl.bytes_reserved;
}

export fn if_arena_bytes_unused(a: ?*const abi.Arena) callconv(.c) usize {
    const impl = arenaImplConst(a) orelse return 0;
    return if (impl.bytes_reserved >= impl.bytes_used) impl.bytes_reserved - impl.bytes_used else 0;
}

export fn if_arena_impl_bytes(a: ?*const abi.Arena) callconv(.c) usize {
    if (a == null) return 0;
    return @sizeOf(ArenaImpl);
}

export fn if_arena_block_overhead_bytes(a: ?*const abi.Arena) callconv(.c) usize {
    const impl = arenaImplConst(a) orelse return 0;
    return impl.block_count * @sizeOf(ArenaBlock);
}

export fn if_arena_overhead_bytes(a: ?*const abi.Arena) callconv(.c) usize {
    const impl = arenaImplConst(a) orelse return 0;
    return @sizeOf(ArenaImpl) + impl.block_count * @sizeOf(ArenaBlock);
}

export fn if_arena_accounted_bytes(a: ?*const abi.Arena) callconv(.c) usize {
    const impl = arenaImplConst(a) orelse return 0;
    return impl.accounted;
}

export fn if_arena_is_accounted(a: ?*const abi.Arena) callconv(.c) bool {
    const impl = arenaImplConst(a) orelse return false;
    return impl.mem != null;
}

export fn if_arena_mem(a: ?*const abi.Arena) callconv(.c) ?*anyopaque {
    const impl = arenaImplConst(a) orelse return null;
    return impl.mem;
}

export fn if_arena_block_count(a: ?*const abi.Arena) callconv(.c) usize {
    const impl = arenaImplConst(a) orelse return 0;
    return impl.block_count;
}

export fn if_arena_alloc_count(a: ?*const abi.Arena) callconv(.c) usize {
    const impl = arenaImplConst(a) orelse return 0;
    return impl.alloc_count;
}

export fn if_arena_failed_count(a: ?*const abi.Arena) callconv(.c) usize {
    const impl = arenaImplConst(a) orelse return 0;
    return impl.failed_count;
}

export fn if_arena_injected_count(a: ?*const abi.Arena) callconv(.c) usize {
    const impl = arenaImplConst(a) orelse return 0;
    return impl.injected_count;
}

export fn if_arena_set_fail_at(a_in: ?*abi.Arena, n: usize) callconv(.c) void {
    const a = arenaImpl(a_in) orelse return;
    a.fail_at = n;
}

export fn if_arena_set_fail_every(a_in: ?*abi.Arena, n: usize) callconv(.c) void {
    const a = arenaImpl(a_in) orelse return;
    a.fail_every = n;
    a.alloc_seq = 0;
}

export fn if_arena_set_fail_permille(a_in: ?*abi.Arena, permille: u32, seed: u64) callconv(.c) void {
    const a = arenaImpl(a_in) orelse return;
    a.fail_permille = if (permille > 1000) 1000 else permille;
    if (seed != 0) a.rng = seed;
}

export fn if_sv(s: ?[*:0]const u8) callconv(.c) abi.StrView {
    if (s) |p| {
        const n = abi.boundedLen(p, abi.max_cstr_scan) orelse return .{ .data = "", .len = 0 };
        return .{ .data = p, .len = n };
    }
    return .{ .data = "", .len = 0 };
}

export fn if_sv_n(s: ?[*]const u8, n: usize) callconv(.c) abi.StrView {
    if (n > abi.max_alloc) return .{ .data = "", .len = 0 };
    if (s) |p| return .{ .data = p, .len = n };
    return .{ .data = "", .len = 0 };
}

export fn if_sv_eq(a: abi.StrView, b: abi.StrView) callconv(.c) bool {
    if (!abi.svValid(a) or !abi.svValid(b)) return false;
    if (a.len != b.len) return false;
    if (a.len == 0) return true;
    const ad = a.data orelse return false;
    const bd = b.data orelse return false;
    return c.memcmp(ad, bd, a.len) == 0;
}

export fn if_sv_eq_cstr(a: abi.StrView, b: ?[*:0]const u8) callconv(.c) bool {
    const bp = b orelse return false;
    const n = abi.boundedLen(bp, abi.max_cstr_scan) orelse return false;
    return if_sv_eq(a, .{ .data = bp, .len = n });
}

export fn if_sv_eq_ci(a: abi.StrView, b: ?[*:0]const u8) callconv(.c) bool {
    const bp = b orelse return false;
    if (!abi.svValid(a)) return false;
    const n = abi.boundedLen(bp, abi.max_cstr_scan) orelse return false;
    if (a.len != n) return false;
    if (n == 0) return true;
    const ad = a.data orelse return false;
    for (0..n) |i| {
        if (lowerByte(ad[i]) != lowerByte(bp[i])) return false;
    }
    return true;
}

export fn if_sv_trim(a_in: abi.StrView) callconv(.c) abi.StrView {
    var a = a_in;
    if (!abi.svValid(a)) return .{ .data = "", .len = 0 };
    const data = a.data orelse {
        a.data = "";
        a.len = 0;
        return a;
    };
    var start: usize = 0;
    var end: usize = a.len;
    while (start < end and isSpace(data[start])) start += 1;
    while (end > start and isSpace(data[end - 1])) end -= 1;
    a.data = data + start;
    a.len = end - start;
    return a;
}

export fn if_buf_init(b: ?*abi.Buf) callconv(.c) void {
    const buf = b orelse return;
    buf.data = null;
    buf.len = 0;
    buf.cap = 0;
    buf.limit = 0;
}

export fn if_buf_free(b: ?*abi.Buf) callconv(.c) void {
    const buf = b orelse return;
    if (buf.data) |d| {
        if (bufOwnerMem(@ptrCast(d))) |m| {
            if_mem_free(m, @ptrCast(d));
        } else {
            c.free(@ptrCast(d));
        }
    }
    buf.data = null;
    buf.len = 0;
    buf.cap = 0;
}

export fn if_buf_free_ex(b: ?*abi.Buf, mem: ?*anyopaque) callconv(.c) void {
    const buf = b orelse return;
    if (buf.data) |d| {
        if (mem) |m| {
            if_mem_free(m, @ptrCast(d));
        } else {
            c.free(@ptrCast(d));
        }
    }
    buf.data = null;
    buf.len = 0;
    buf.cap = 0;
}

var buf_limit: usize = 512 * 1024 * 1024;
fn bufEffectiveLimit(buf: *const abi.Buf) usize {
    const global = abi.atomicLoadUsize(&buf_limit);
    if (buf.limit == 0) return global;
    if (global == 0) return buf.limit;
    return @min(global, buf.limit);
}
export fn if_buf_shrink_ex(b: ?*abi.Buf, mem: ?*anyopaque, category: c_int, tab: u32, origin: u32) callconv(.c) usize {
    const buf = b orelse return 0;
    if (buf.data == null or buf.len >= buf.cap or buf.cap <= buf.len + 1) return 0;
    const want = buf.len + 1;
    const before = buf.cap;
    const old: ?*anyopaque = @ptrCast(buf.data.?);
    const eff_mem = mem orelse bufOwnerMem(old);
    const p = if (eff_mem) |m| if_mem_realloc_ex(m, old, want, 16, category, tab, origin) orelse return 0 else c.realloc(old, want) orelse return 0;
    buf.data = @ptrCast(p);
    buf.cap = want;
    buf.data.?[buf.len] = 0;
    return before - want;
}

fn bufReserve(b: ?*abi.Buf, extra: usize) c_int {
    return bufReserveEx(b, null, 0, 0, 0, extra);
}

fn bufReserveEx(b: ?*abi.Buf, mem: ?*anyopaque, category: c_int, tab: u32, origin: u32, extra: usize) c_int {
    const buf = b orelse return abi.ERR_INVALID;
    if (buf.len > buf.cap) return abi.ERR_INVALID;
    if (buf.cap > abi.max_alloc or buf.len > abi.max_alloc) return abi.ERR_INVALID;
    if (buf.cap != 0 and buf.data == null) return abi.ERR_INVALID;
    if (buf.len > max_usize - 1) return abi.ERR_OOM;
    if (extra > max_usize - buf.len - 1) return abi.ERR_OOM;
    const need = buf.len + extra + 1;
    const limit = bufEffectiveLimit(buf);
    if (limit != 0 and need > limit) return abi.ERR_OOM;
    if (need > abi.max_alloc) return abi.ERR_OOM;
    if (need <= buf.cap) return abi.OK;
    var cap: usize = if (buf.cap != 0) buf.cap else 64;
    while (cap < need) {
        if (cap > 16 * 1024 * 1024) {
            cap = need + need / 4;
            break;
        }
        if (cap > max_usize / 2) {
            cap = need;
            break;
        }
        cap *= 2;
    }
    if (limit != 0 and cap > limit) cap = limit;
    if (cap > abi.max_alloc) cap = abi.max_alloc;
    if (cap < need) cap = need;
    const old: ?*anyopaque = if (buf.data) |d| @ptrCast(d) else null;
    const eff_mem = mem orelse bufOwnerMem(old);
    const p = if (eff_mem) |m| if_mem_realloc_ex(m, old, cap, 16, category, tab, origin) orelse return abi.ERR_OOM else c.realloc(old, cap) orelse return abi.ERR_OOM;
    buf.data = @ptrCast(p);
    buf.cap = cap;
    return abi.OK;
}

const BufCtx = struct {
    mem: ?*anyopaque = null,
    category: c_int = 0,
    tab: u32 = 0,
    origin: u32 = 0,
};

fn bufCtxOfArena(arena: ?*abi.Arena) BufCtx {
    if (arenaImpl(arena)) |a| {
        return .{ .mem = a.mem, .category = a.category, .tab = a.tab, .origin = a.origin };
    }
    return .{};
}

fn bufRollback(b: ?*abi.Buf, saved_len: usize) void {
    const buf = b orelse return;
    if (buf.data) |d| {
        buf.len = saved_len;
        d[saved_len] = 0;
    } else {
        buf.len = 0;
    }
}

fn ctxAppend(ctx: BufCtx, b: ?*abi.Buf, data: ?*const anyopaque, n: usize) c_int {
    return bufAppendImpl(b, ctx.mem, ctx.category, ctx.tab, ctx.origin, data, n);
}

fn ctxAppendStr(ctx: BufCtx, b: ?*abi.Buf, str: ?[*:0]const u8) c_int {
    const sp = str orelse return abi.ERR_INVALID;
    const n = abi.boundedLen(sp, abi.max_cstr_scan) orelse return abi.ERR_INVALID;
    return ctxAppend(ctx, b, @ptrCast(sp), n);
}

fn ctxAppendChar(ctx: BufCtx, b: ?*abi.Buf, ch: u8) c_int {
    var tmp = ch;
    return ctxAppend(ctx, b, @ptrCast(&tmp), 1);
}

fn bufAppendImpl(b: ?*abi.Buf, mem: ?*anyopaque, category: c_int, tab: u32, origin: u32, data: ?*const anyopaque, n: usize) c_int {
    const buf = b orelse return abi.ERR_INVALID;
    if (data == null and n > 0) return abi.ERR_INVALID;
    var self_off: ?usize = null;
    if (buf.data) |d| {
        if (data) |src| {
            const base_addr = @intFromPtr(d);
            const src_addr = @intFromPtr(src);
            if (src_addr >= base_addr and src_addr - base_addr <= buf.cap and n <= buf.cap - (src_addr - base_addr)) self_off = src_addr - base_addr;
        }
    }
    const rc = bufReserveEx(buf, mem, category, tab, origin, n);
    if (rc != abi.OK) return rc;
    const dst = buf.data orelse return abi.ERR_OOM;
    if (n > 0) {
        const src: ?*const anyopaque = if (self_off) |off| @ptrCast(dst + off) else data;
        _ = c.memmove(dst + buf.len, src, n);
    }
    buf.len += n;
    dst[buf.len] = 0;
    return abi.OK;
}

export fn if_buf_append(b: ?*abi.Buf, data: ?*const anyopaque, n: usize) callconv(.c) c_int {
    return bufAppendImpl(b, null, 0, 0, 0, data, n);
}

export fn if_buf_append_ex(b: ?*abi.Buf, mem: ?*anyopaque, category: c_int, tab: u32, origin: u32, data: ?*const anyopaque, n: usize) callconv(.c) c_int {
    return bufAppendImpl(b, mem, category, tab, origin, data, n);
}

export fn if_buf_append_str_ex(b: ?*abi.Buf, mem: ?*anyopaque, category: c_int, tab: u32, origin: u32, str: ?[*:0]const u8) callconv(.c) c_int {
    const sp = str orelse return abi.ERR_INVALID;
    const n = abi.boundedLen(sp, abi.max_cstr_scan) orelse return abi.ERR_INVALID;
    return if_buf_append_ex(b, mem, category, tab, origin, @ptrCast(sp), n);
}

export fn if_buf_append_char_ex(b: ?*abi.Buf, mem: ?*anyopaque, category: c_int, tab: u32, origin: u32, ch: u8) callconv(.c) c_int {
    var tmp = ch;
    return if_buf_append_ex(b, mem, category, tab, origin, @ptrCast(&tmp), 1);
}

export fn if_buf_reserve(b: ?*abi.Buf, extra: usize) callconv(.c) c_int {
    return bufReserveEx(b, null, 0, 0, 0, extra);
}

export fn if_buf_reserve_ex(b: ?*abi.Buf, mem: ?*anyopaque, category: c_int, tab: u32, origin: u32, extra: usize) callconv(.c) c_int {
    return bufReserveEx(b, mem, category, tab, origin, extra);
}

export fn if_buf_append_sv_ex(b: ?*abi.Buf, mem: ?*anyopaque, category: c_int, tab: u32, origin: u32, s: abi.StrView) callconv(.c) c_int {
    if (!abi.svValid(s)) return abi.ERR_INVALID;
    const data: ?*const anyopaque = if (s.data) |d| @ptrCast(d) else null;
    return if_buf_append_ex(b, mem, category, tab, origin, data, s.len);
}

export fn if_buf_append_str(b: ?*abi.Buf, s: ?[*:0]const u8) callconv(.c) c_int {
    const sp = s orelse return abi.ERR_INVALID;
    const n = abi.boundedLen(sp, abi.max_cstr_scan) orelse return abi.ERR_INVALID;
    return if_buf_append(b, @ptrCast(sp), n);
}

export fn if_buf_append_sv(b: ?*abi.Buf, s: abi.StrView) callconv(.c) c_int {
    if (!abi.svValid(s)) return abi.ERR_INVALID;
    const data: ?*const anyopaque = if (s.data) |d| @ptrCast(d) else null;
    return if_buf_append(b, data, s.len);
}

export fn if_buf_append_char(b: ?*abi.Buf, ch: u8) callconv(.c) c_int {
    var tmp = ch;
    return if_buf_append(b, @ptrCast(&tmp), 1);
}

const appendf_trampoline = (builtin.cpu.arch == .aarch64 and switch (builtin.os.tag) {
    .driverkit, .ios, .maccatalyst, .macos, .tvos, .visionos, .watchos, .windows => false,
    else => true,
}) or (builtin.cpu.arch == .x86_64 and (builtin.os.tag == .windows or builtin.os.tag == .uefi));

const VaListAarch64 = extern struct {
    __stack: ?*anyopaque,
    __gr_top: ?*anyopaque,
    __vr_top: ?*anyopaque,
    __gr_offs: c_int,
    __vr_offs: c_int,
};

fn appendfFmtHasPtrArg(fmtp: [*:0]const u8) bool {
    var i: usize = 0;
    while (fmtp[i] != 0) : (i += 1) {
        if (fmtp[i] != '%') continue;
        i += 1;
        if (fmtp[i] == '%') continue;
        if (fmtp[i] == 0) return true;
        while (fmtp[i] != 0 and !((fmtp[i] >= 'a' and fmtp[i] <= 'z') or (fmtp[i] >= 'A' and fmtp[i] <= 'Z') or fmtp[i] == '%')) i += 1;
        const conv = fmtp[i];
        if (conv == 0) return true;
        if (conv == 's' or conv == 'p' or conv == 'n') return true;
        if (conv == 'l' or conv == 'h' or conv == 'j' or conv == 'z' or conv == 't' or conv == 'L' or conv == 'q') {
            var j = i + 1;
            while (fmtp[j] == 'l' or fmtp[j] == 'h') j += 1;
            const c2 = fmtp[j];
            if (c2 == 's' or c2 == 'p' or c2 == 'n' or c2 == 0) return true;
            i = j;
        }
    }
    return false;
}
fn appendfRun(buf: *abi.Buf, ctx: BufCtx, fmtp: [*:0]const u8, comptime Pass: type, first: Pass, second: Pass) c_int {
    const FnType = *const fn (?[*]u8, usize, [*:0]const u8, Pass) callconv(.c) c_int;
    const vsnprintf = @extern(FnType, .{ .name = "vsnprintf" });
    const need_signed = vsnprintf(null, 0, fmtp, first);
    if (need_signed < 0) return abi.ERR_INVALID;
    const need: usize = @intCast(need_signed);
    if (need > abi.max_alloc) return abi.ERR_OOM;
    const direct_limit = bufEffectiveLimit(buf);
    if (direct_limit != 0 and (buf.len >= direct_limit or need > direct_limit - buf.len - 1)) return abi.ERR_OOM;
    if (buf.len <= buf.cap and buf.data != null and need < buf.cap - buf.len and (direct_limit == 0 or buf.len + need + 1 <= direct_limit)) {
        const data = buf.data.?;
        const base_addr = @intFromPtr(data);
        const fmt_addr = @intFromPtr(fmtp);
        const fmt_in_buf = fmt_addr >= base_addr and fmt_addr - base_addr < buf.cap;
        if (!fmt_in_buf and !appendfFmtHasPtrArg(fmtp)) {
            const dst = data + buf.len;
            const written = vsnprintf(dst, need + 1, fmtp, second);
            if (written < 0 or @as(usize, @intCast(written)) != need) {
                dst[0] = 0;
                return abi.ERR_INVALID;
            }
            buf.len += need;
            dst[need] = 0;
            return abi.OK;
        }
    }
    if (need <= 512) {
        var tmp: [513]u8 = undefined;
        const written = vsnprintf(&tmp, need + 1, fmtp, second);
        if (written < 0 or @as(usize, @intCast(written)) != need) return abi.ERR_INVALID;
        return bufAppendImpl(buf, ctx.mem, ctx.category, ctx.tab, ctx.origin, @ptrCast(&tmp), need);
    }
    var tmp_buf: abi.Buf = .{ .data = null, .len = 0, .cap = 0, .limit = if (direct_limit != 0) direct_limit else 0 };
    defer if_buf_free_ex(&tmp_buf, ctx.mem);
    const rc = bufReserveEx(&tmp_buf, ctx.mem, ctx.category, ctx.tab, ctx.origin, need);
    if (rc != abi.OK) return rc;
    const dst = tmp_buf.data orelse return abi.ERR_OOM;
    const written = vsnprintf(dst, need + 1, fmtp, second);
    if (written < 0 or @as(usize, @intCast(written)) != need) return abi.ERR_INVALID;
    return bufAppendImpl(buf, ctx.mem, ctx.category, ctx.tab, ctx.origin, @ptrCast(dst), need);
}

fn appendfVaCtx(b: ?*abi.Buf, ctx: BufCtx, fmt: ?[*:0]const u8, ap: ?*anyopaque) c_int {
    const buf = b orelse return abi.ERR_INVALID;
    const fmtp = fmt orelse return abi.ERR_INVALID;
    if (comptime builtin.cpu.arch == .aarch64) {
        const src: *VaListAarch64 = @ptrCast(@alignCast(ap orelse return abi.ERR_INVALID));
        var first = src.*;
        var second = src.*;
        return appendfRun(buf, ctx, fmtp, *VaListAarch64, &first, &second);
    } else {
        return appendfRun(buf, ctx, fmtp, ?*anyopaque, ap, ap);
    }
}

fn appendfVa(b: ?*abi.Buf, fmt: ?[*:0]const u8, ap: ?*anyopaque) callconv(.c) c_int {
    return appendfVaCtx(b, .{}, fmt, ap);
}

fn appendfVaEx(b: ?*abi.Buf, mem: ?*anyopaque, category: c_int, tab: u32, origin: u32, fmt: ?[*:0]const u8, ap: ?*anyopaque) callconv(.c) c_int {
    return appendfVaCtx(b, .{ .mem = mem, .category = category, .tab = tab, .origin = origin }, fmt, ap);
}

fn appendfImplCtx(b: ?*abi.Buf, ctx: BufCtx, fmt: ?[*:0]const u8, ap: anytype) c_int {
    const buf = b orelse return abi.ERR_INVALID;
    const fmtp = fmt orelse return abi.ERR_INVALID;
    var ap2 = @cVaCopy(ap);
    defer @cVaEnd(&ap2);
    if (comptime builtin.cpu.arch == .arm or builtin.cpu.arch == .armeb or builtin.cpu.arch == .thumb or builtin.cpu.arch == .thumbeb) {
        return appendfRun(buf, ctx, fmtp, ?*anyopaque, ap.__ap, ap2.__ap);
    }
    const Ap = @TypeOf(ap.*);
    const ap_is_ptr = comptime switch (@typeInfo(Ap)) {
        .pointer => true,
        else => false,
    };
    if (comptime ap_is_ptr) {
        return appendfRun(buf, ctx, fmtp, Ap, ap.*, ap2);
    } else {
        return appendfRun(buf, ctx, fmtp, *Ap, ap, &ap2);
    }
}

fn appendfImpl(b: ?*abi.Buf, fmt: ?[*:0]const u8, ...) callconv(.c) c_int {
    var ap = @cVaStart();
    defer @cVaEnd(&ap);
    return appendfImplCtx(b, .{}, fmt, &ap);
}

fn appendfImplEx(b: ?*abi.Buf, mem: ?*anyopaque, category: c_int, tab: u32, origin: u32, fmt: ?[*:0]const u8, ...) callconv(.c) c_int {
    var ap = @cVaStart();
    defer @cVaEnd(&ap);
    return appendfImplCtx(b, .{ .mem = mem, .category = category, .tab = tab, .origin = origin }, fmt, &ap);
}

fn appendfNaked() callconv(.naked) c_int {
    if (comptime builtin.cpu.arch == .aarch64) {
        asm volatile (
            \\ stp x29, x30, [sp, #-240]!
            \\ mov x29, sp
            \\ stp x2, x3, [sp, #16]
            \\ stp x4, x5, [sp, #32]
            \\ stp x6, x7, [sp, #48]
            \\ stp q0, q1, [sp, #64]
            \\ stp q2, q3, [sp, #96]
            \\ stp q4, q5, [sp, #128]
            \\ stp q6, q7, [sp, #160]
            \\ add x2, sp, #240
            \\ add x3, sp, #64
            \\ add x4, sp, #192
            \\ mov w5, #-48
            \\ mov w6, #-128
            \\ stp x2, x3, [sp, #192]
            \\ str x4, [sp, #208]
            \\ str w5, [sp, #216]
            \\ str w6, [sp, #220]
            \\ add x2, sp, #192
            \\ bl if_buf_appendf_va
            \\ ldp x29, x30, [sp], #240
            \\ ret
        );
    } else {
        asm volatile (
            \\ movq %r8, 24(%rsp)
            \\ movq %r9, 32(%rsp)
            \\ subq $40, %rsp
            \\ leaq 64(%rsp), %r8
            \\ callq if_buf_appendf_va
            \\ addq $40, %rsp
            \\ retq
        );
    }
}

fn appendfNakedEx() callconv(.naked) c_int {
    if (comptime builtin.cpu.arch == .aarch64) {
        asm volatile (
            \\ stp x29, x30, [sp, #-192]!
            \\ mov x29, sp
            \\ stp x6, x7, [sp, #16]
            \\ stp q0, q1, [sp, #32]
            \\ stp q2, q3, [sp, #64]
            \\ stp q4, q5, [sp, #96]
            \\ stp q6, q7, [sp, #128]
            \\ add x9, sp, #192
            \\ add x10, sp, #32
            \\ add x11, sp, #160
            \\ stp x9, x10, [sp, #160]
            \\ str x11, [sp, #176]
            \\ mov w9, #-16
            \\ mov w10, #-128
            \\ stp w9, w10, [sp, #184]
            \\ add x6, sp, #160
            \\ bl if_buf_appendf_va_ex
            \\ ldp x29, x30, [sp], #192
            \\ ret
        );
    } else {
        asm volatile (
            \\ subq $72, %rsp
            \\ movq 112(%rsp), %rax
            \\ movq %rax, 32(%rsp)
            \\ movq 120(%rsp), %rax
            \\ movq %rax, 40(%rsp)
            \\ leaq 128(%rsp), %rax
            \\ movq %rax, 48(%rsp)
            \\ callq if_buf_appendf_va_ex
            \\ addq $72, %rsp
            \\ retq
        );
    }
}

extern fn if_buf_appendf(b: ?*abi.Buf, fmt: ?[*:0]const u8, ...) callconv(.c) c_int;
extern fn if_buf_appendf_ex(b: ?*abi.Buf, mem: ?*anyopaque, category: c_int, tab: u32, origin: u32, fmt: ?[*:0]const u8, ...) callconv(.c) c_int;

comptime {
    if (appendf_trampoline) {
        @export(&appendfVa, .{ .name = "if_buf_appendf_va", .visibility = .hidden });
        @export(&appendfNaked, .{ .name = "if_buf_appendf" });
        @export(&appendfVaEx, .{ .name = "if_buf_appendf_va_ex", .visibility = .hidden });
        @export(&appendfNakedEx, .{ .name = "if_buf_appendf_ex" });
    } else {
        @export(&appendfImpl, .{ .name = "if_buf_appendf" });
        @export(&appendfImplEx, .{ .name = "if_buf_appendf_ex" });
    }
}

export fn if_buf_cstr(b: ?*abi.Buf) callconv(.c) [*:0]const u8 {
    return if_buf_cstr_ex(b, null, 0, 0, 0);
}

export fn if_buf_cstr_ex(b: ?*abi.Buf, mem: ?*anyopaque, category: c_int, tab: u32, origin: u32) callconv(.c) [*:0]const u8 {
    const buf = b orelse return "";
    if (buf.data == null) {
        if (bufReserveEx(buf, mem, category, tab, origin, 0) != abi.OK) return "";
        const dst = buf.data orelse return "";
        dst[0] = 0;
        buf.len = 0;
        return @ptrCast(dst);
    }
    if (buf.len > buf.cap) return "";
    if (buf.len >= buf.cap) {
        if (bufReserveEx(buf, mem, category, tab, origin, 0) != abi.OK) return "";
    }
    const dst = buf.data orelse return "";
    dst[buf.len] = 0;
    return @ptrCast(dst);
}

const HashEntry = struct {
    key: ?[*:0]u8 = null,
    value: ?*anyopaque = null,
    meta: u64 = 0,
};
fn entryState(e: *const HashEntry) u64 {
    return e.meta & 3;
}
fn entrySetState(e: *HashEntry, state: u64) void {
    e.meta = (e.meta & ~@as(u64, 3)) | (state & 3);
}
fn entryKeyLen(e: *const HashEntry) u32 {
    return @intCast((e.meta >> 2) & 0x3fffffff);
}
fn entryHash(e: *const HashEntry) u32 {
    return @truncate(e.meta >> 32);
}
fn entrySetMeta(e: *HashEntry, hash: u32, key_len: usize, state: u64) void {
    e.meta = (@as(u64, hash) << 32) | (@as(u64, @intCast(key_len)) << 2) | (state & 3);
}
const HashKeyBlock = struct {
    next: ?*HashKeyBlock = null,
    used: usize = 0,
    cap: usize = 0,
    live: usize = 0,
};
const HashImpl = struct {
    entries: ?[*]HashEntry,
    cap: usize,
    size: usize,
    tombstones: usize,
    key_bytes: usize = 0,
    stamp_acc: u64 = 0,
    mem: ?*anyopaque = null,
    category: c_int = 0,
    tab: u32 = 0,
    origin: u32 = 0,
    seed: u64 = 0,
    generation: u64 = 0,
    limit: usize = 0,
    byte_limit: usize = 0,
    key_blocks: ?*HashKeyBlock = null,
    key_free: [7]?*anyopaque = .{ null, null, null, null, null, null, null },
    key_slab_bytes: usize = 0,
    slab_trim_at: usize = 0,
    parent: ?*HashImpl = null,
    parent_skip: ?*const fn ([*:0]const u8, ?*anyopaque, ?*anyopaque) callconv(.c) bool = null,
    parent_skip_ud: ?*anyopaque = null,
    key_owner: ?*HashImpl = null,
    refs: usize = 1,
};
var hash_seed_counter: usize = 0;

fn hashRawAlloc(h: *HashImpl, size: usize) ?*anyopaque {
    if (h.mem) |m| return if_mem_alloc_ex(m, size, 16, h.category, h.tab, h.origin);
    return c.malloc(size);
}

fn hashRawAllocZero(h: *HashImpl, count: usize, size: usize) ?*anyopaque {
    if (size != 0 and count > max_usize / size) return null;
    const total = count * size;
    const raw = hashRawAlloc(h, if (total == 0) 1 else total) orelse return null;
    _ = c.memset(raw, 0, total);
    return raw;
}

fn hashRawFree(h: *HashImpl, ptr: ?*anyopaque) void {
    if (ptr == null) return;
    if (h.mem) |m| {
        if_mem_free(m, ptr);
    } else {
        c.free(ptr);
    }
}

fn hashImpl(h: ?*abi.Hash) ?*HashImpl {
    const p = h orelse return null;
    return @ptrCast(@alignCast(p));
}
fn hashImplConst(h: ?*const abi.Hash) ?*const HashImpl {
    const p = h orelse return null;
    return @ptrCast(@alignCast(p));
}

fn hashRetain(h: ?*HashImpl) void {
    if (h) |hh| hh.refs += 1;
}
fn hashParentVisible(h: *const HashImpl, key: [*:0]const u8, value: ?*anyopaque) bool {
    if (h.parent_skip) |skip| return !skip(key, value, h.parent_skip_ud);
    return true;
}
fn hashSeedFor(h: *HashImpl) u64 {
    const n = abi.atomicAddUsize(&hash_seed_counter, 1);
    var seed = @as(u64, @intCast(n)) *% 0x9e3779b97f4a7c15;
    seed ^= @intFromPtr(h);
    seed ^= @bitCast(abi.nowNs());
    seed ^= seed >> 33;
    seed *%= 0xff51afd7ed558ccd;
    seed ^= seed >> 33;
    return seed;
}
fn hashKeyLen(h: *const HashImpl, key: []const u8) u64 {
    return abi.hashBytes(h.seed, key);
}
fn hashStampOf(hash: u32, value: ?*anyopaque) u64 {
    var e: u64 = @as(u64, hash) *% 0x9e3779b97f4a7c15;
    e ^= @intFromPtr(value);
    e *%= 0xbf58476d1ce4e5b9;
    e ^= e >> 29;
    return e;
}
fn hashKeyClass(total: usize) ?usize {
    var class: usize = 16;
    var idx: usize = 0;
    while (idx < 7) : (idx += 1) {
        if (total <= class) return idx;
        class *= 2;
    }
    return null;
}
fn hashKeyClassSize(idx: usize) usize {
    return @as(usize, 16) << @intCast(idx);
}
fn hashKeyBlockCap(h: *const HashImpl, slot_size: usize) usize {
    var cap: usize = @max(512, slot_size);
    while (cap < 64 * 1024 and cap <= h.key_slab_bytes) cap *= 2;
    return cap;
}
fn dupKeyLen(h: *HashImpl, key: []const u8) ?[*:0]u8 {
    const total = key.len + 1 + @sizeOf(usize);
    if (hashKeyClass(total)) |idx| {
        const slot_size = hashKeyClassSize(idx);
        var slot: [*]u8 = undefined;
        if (h.key_free[idx]) |free_slot| {
            slot = @ptrCast(free_slot);
            const next_ptr: *?*anyopaque = @ptrCast(@alignCast(slot + @sizeOf(usize)));
            h.key_free[idx] = next_ptr.*;
            const block: *HashKeyBlock = @ptrCast(@alignCast(@as(*?*anyopaque, @ptrCast(@alignCast(slot))).* orelse return null));
            block.live += 1;
        } else {
            var block = h.key_blocks;
            var chosen: ?*HashKeyBlock = null;
            var scanned: usize = 0;
            while (block) |blk| : (block = blk.next) {
                scanned += 1;
                if (scanned > 32) break;
                if (slot_size <= blk.cap - blk.used) {
                    chosen = blk;
                    break;
                }
            }
            if (chosen == null) {
                const cap: usize = hashKeyBlockCap(h, slot_size);
                const raw = hashRawAlloc(h, @sizeOf(HashKeyBlock) + 8 + cap) orelse return null;
                const blk: *HashKeyBlock = @ptrCast(@alignCast(raw));
                blk.* = .{ .next = h.key_blocks, .used = 0, .cap = cap, .live = 0 };
                h.key_blocks = blk;
                h.key_slab_bytes = abi.satAdd(h.key_slab_bytes, @sizeOf(HashKeyBlock) + 8 + cap);
                chosen = blk;
            }
            const blk = chosen.?;
            const data: [*]u8 = @as([*]u8, @ptrCast(blk)) + @sizeOf(HashKeyBlock) + 8;
            slot = data + blk.used;
            blk.used += slot_size;
            blk.live += 1;
            @as(*?*anyopaque, @ptrCast(@alignCast(slot))).* = @ptrCast(blk);
        }
        const p = slot + @sizeOf(usize);
        if (key.len > 0) _ = c.memcpy(p, key.ptr, key.len);
        p[key.len] = 0;
        return @ptrCast(p);
    }
    const raw = hashRawAlloc(h, key.len + 1) orelse return null;
    const p: [*]u8 = @ptrCast(raw);
    if (key.len > 0) _ = c.memcpy(p, key.ptr, key.len);
    p[key.len] = 0;
    return @ptrCast(p);
}
fn hashFreeKey(h: *HashImpl, key: [*:0]u8, key_len: usize) void {
    const total = key_len + 1 + @sizeOf(usize);
    if (hashKeyClass(total)) |idx| {
        const slot: [*]u8 = @as([*]u8, @ptrCast(key)) - @sizeOf(usize);
        const block_ptr = @as(*?*anyopaque, @ptrCast(@alignCast(slot))).* orelse return;
        const block: *HashKeyBlock = @ptrCast(@alignCast(block_ptr));
        if (block.live > 0) block.live -= 1;
        const next_ptr: *?*anyopaque = @ptrCast(@alignCast(slot + @sizeOf(usize)));
        next_ptr.* = h.key_free[idx];
        h.key_free[idx] = @ptrCast(slot);
        return;
    }
    hashRawFree(h, @ptrCast(key));
}
fn hashFreeKeyStorage(h: *HashImpl) void {
    var block = h.key_blocks;
    while (block) |blk| {
        const next = blk.next;
        hashRawFree(h, @ptrCast(blk));
        block = next;
    }
    h.key_blocks = null;
    h.key_free = .{ null, null, null, null, null, null, null };
    h.key_slab_bytes = 0;
}
fn hashKeySlice(key: ?[*:0]const u8) ?[]const u8 {
    const kp = key orelse return null;
    const n = abi.boundedLen(kp, 1024 * 1024) orelse return null;
    return kp[0..n];
}

export fn if_hash_new(initial_capacity: usize) callconv(.c) ?*abi.Hash {
    return if_hash_new_ex(initial_capacity, null, 0, 0, 0);
}

export fn if_hash_new_ex(initial_capacity: usize, mem: ?*anyopaque, category: c_int, tab: u32, origin: u32) callconv(.c) ?*abi.Hash {
    const raw = if (mem) |m| if_mem_alloc_ex(m, @sizeOf(HashImpl), 16, category, tab, origin) orelse return null else c.malloc(@sizeOf(HashImpl)) orelse return null;
    const h: *HashImpl = @ptrCast(@alignCast(raw));
    h.* = .{ .entries = null, .cap = 0, .size = 0, .tombstones = 0, .mem = mem, .category = category, .tab = tab, .origin = origin, .limit = 8388608, .byte_limit = 1024 * 1024 * 1024 };
    h.seed = hashSeedFor(h);
    var cap: usize = 16;
    const want_cap = @min(initial_capacity, 1024 * 1024);
    while (cap < want_cap) {
        if (cap > max_usize / 2) break;
        cap *= 2;
    }
    const entries_raw = hashRawAllocZero(h, cap, @sizeOf(HashEntry)) orelse {
        hashRawFree(h, raw);
        return null;
    };
    h.entries = @ptrCast(@alignCast(entries_raw));
    h.cap = cap;
    return @ptrCast(h);
}

export fn if_hash_is_accounted(h_in: ?*const abi.Hash) callconv(.c) bool {
    const h = hashImplConst(h_in) orelse return false;
    return h.mem != null;
}

export fn if_hash_capacity_bytes(h_in: ?*const abi.Hash) callconv(.c) usize {
    const h = hashImplConst(h_in) orelse return 0;
    const entries_bytes = abi.checkedMul(h.cap, @sizeOf(HashEntry)) orelse return max_usize;
    return abi.satAdd(abi.satAdd(@sizeOf(HashImpl), entries_bytes), abi.satAdd(h.key_bytes, h.key_slab_bytes));
}


export fn if_hash_destroy(h_in: ?*abi.Hash) callconv(.c) void {
    const h = hashImpl(h_in) orelse return;
    if (h.refs > 1) {
        h.refs -= 1;
        return;
    }
    if (h.parent) |par| if_hash_destroy(@ptrCast(par));
    if (h.key_owner) |ko| if_hash_destroy(@ptrCast(ko));
    if (h.entries) |entries| {
        for (0..h.cap) |i| {
            if (entryState(&entries[i]) == 1) {
                if (entries[i].key) |k| {
                    if (entryKeyLen(&entries[i]) + 1 + @sizeOf(usize) > 1024) hashRawFree(h, @ptrCast(k));
                }
            }
        }
        hashRawFree(h, @ptrCast(entries));
    }
    hashFreeKeyStorage(h);
    hashRawFree(h, @ptrCast(h));
}

export fn if_hash_clear(h_in: ?*abi.Hash) callconv(.c) void {
    const h = hashImpl(h_in) orelse return;
    if (h.entries) |entries| {
        for (0..h.cap) |i| {
            if (entryState(&entries[i]) == 1) {
                if (entries[i].key) |k| {
                    if (entryKeyLen(&entries[i]) + 1 + @sizeOf(usize) > 1024) hashRawFree(h, @ptrCast(k));
                }
            }
            entries[i] = .{};
        }
    }
    hashFreeKeyStorage(h);
    if (h.parent) |par| {
        h.parent = null;
        h.parent_skip = null;
        h.parent_skip_ud = null;
        if_hash_destroy(@ptrCast(par));
    }
    h.size = 0;
    h.tombstones = 0;
    h.key_bytes = 0;
    h.stamp_acc = 0;
    h.generation +%= 1;
    if (h.cap > 65536) _ = hashRehash(h, 1024);
}

fn hashFindSlot(h: *const HashImpl, key: []const u8, hash: u64, for_insert: bool) ?*HashEntry {
    if (h.cap == 0) return null;
    const entries = h.entries orelse return null;
    const mask = h.cap - 1;
    const idx: usize = @intCast(hash & @as(u64, @intCast(mask)));
    var first_tomb: ?*HashEntry = null;
    for (0..h.cap) |i| {
        const e = &entries[(idx + i) & mask];
        if (entryState(e) == 0) {
            if (for_insert) {
                if (first_tomb) |t| return t;
            }
            return e;
        }
        if (entryState(e) == 2) {
            if (first_tomb == null) first_tomb = e;
            continue;
        }
        if (entryHash(e) == @as(u32, @truncate(hash)) and entryKeyLen(e) == key.len) {
            if (e.key) |k| {
                if (key.len == 0 or c.memcmp(k, key.ptr, key.len) == 0) return e;
            }
        }
    }
    return first_tomb;
}

fn hashRehash(h: *HashImpl, new_cap: usize) c_int {
    if (new_cap == 0 or (new_cap & (new_cap - 1)) != 0) return abi.ERR_INVALID;
    if (h.entries) |old_entries| {
        var live: usize = 0;
        for (0..h.cap) |i| {
            if (entryState(&old_entries[i]) == 1 or entryState(&old_entries[i]) == 3) live += 1;
        }
        if (live > new_cap) return abi.ERR_INVALID;
    }
    const old = h.entries;
    const old_cap = h.cap;
    const fresh_raw = hashRawAllocZero(h, new_cap, @sizeOf(HashEntry)) orelse return abi.ERR_OOM;
    h.entries = @ptrCast(@alignCast(fresh_raw));
    h.cap = new_cap;
    h.tombstones = 0;
    if (old) |old_entries| {
        for (0..old_cap) |i| {
            const oe = old_entries[i];
            if (entryState(&oe) == 1 or entryState(&oe) == 3) {
                if (oe.key) |k| {
                    if (hashFindSlot(h, k[0..entryKeyLen(&oe)], entryHash(&oe), true)) |slot| {
                        if (entryState(slot) == 1 or entryState(slot) == 3) {
                            h.size = abi.satSub(h.size, 1);
                        } else {
                            slot.* = oe;
                        }
                    } else {
                        h.size = abi.satSub(h.size, 1);
                    }
                } else {
                    h.size = abi.satSub(h.size, 1);
                }
            }
        }
        hashRawFree(h, @ptrCast(old_entries));
    }
    h.generation +%= 1;
    return abi.OK;
}

fn hashMaybeGrow(h: *HashImpl) c_int {
    if (abi.satAdd(abi.satAdd(h.size, h.tombstones), 1) *| 10 > h.cap *| 7) {
        var new_cap = h.cap;
        if (abi.satAdd(h.size, 1) *| 10 > h.cap *| 7) {
            if (h.cap > max_usize / 2) return abi.ERR_OOM;
            new_cap = h.cap * 2;
            if (h.byte_limit != 0) {
                const projected = abi.satAdd(if_hash_capacity_bytes(@ptrCast(h)), (new_cap - h.cap) *| @sizeOf(HashEntry));
                if (projected > h.byte_limit) {
                    if (h.tombstones == 0) return abi.ERR_OOM;
                    new_cap = h.cap;
                }
            }
        }
        return hashRehash(h, new_cap);
    }
    return abi.OK;
}

fn hashKeySlabCost(h: *const HashImpl, key_len: usize) usize {
    const total = key_len + 1 + @sizeOf(usize);
    const idx = hashKeyClass(total) orelse return 0;
    if (h.key_free[idx] != null) return 0;
    const slot_size = hashKeyClassSize(idx);
    var block = h.key_blocks;
    var scanned: usize = 0;
    while (block) |blk| : (block = blk.next) {
        scanned += 1;
        if (scanned > 32) break;
        if (slot_size <= blk.cap - blk.used) return 0;
    }
    return @sizeOf(HashKeyBlock) + 8 + hashKeyBlockCap(h, slot_size);
}
fn hashSetImpl(h: *HashImpl, key: []const u8, key_ptr: [*:0]const u8, value: ?*anyopaque, owned: bool) c_int {
    const hash = hashKeyLen(h, key);
    if (hashFindSlot(h, key, hash, false)) |existing| {
        if (entryState(existing) == 1 or entryState(existing) == 3) {
            h.stamp_acc = h.stamp_acc -% hashStampOf(entryHash(existing), existing.value) +% hashStampOf(entryHash(existing), value);
            existing.value = value;
            h.generation +%= 1;
            return abi.OK;
        }
    }
    if (h.limit != 0 and h.size >= h.limit) return abi.ERR_OOM;
    if (h.byte_limit != 0 and owned) {
        const projected = abi.satAdd(abi.satAdd(if_hash_capacity_bytes(@ptrCast(h)), key.len + 1), hashKeySlabCost(h, key.len));
        if (projected > h.byte_limit) return abi.ERR_OOM;
    } else if (h.byte_limit != 0 and if_hash_capacity_bytes(@ptrCast(h)) > h.byte_limit) {
        return abi.ERR_OOM;
    }
    var copy: ?[*:0]u8 = null;
    if (owned) {
        copy = dupKeyLen(h, key) orelse return abi.ERR_OOM;
    }
    const rc = hashMaybeGrow(h);
    if (rc != abi.OK) {
        if (copy) |cp| hashFreeKey(h, cp, key.len);
        return rc;
    }
    const slot = hashFindSlot(h, key, hash, true) orelse {
        if (copy) |cp| hashFreeKey(h, cp, key.len);
        return abi.ERR_OOM;
    };
    if (entryState(slot) == 2) h.tombstones -= 1;
    slot.key = if (owned) copy else @constCast(key_ptr);
    slot.value = value;
    entrySetMeta(slot, @truncate(hash), key.len, if (owned) 1 else 3);
    h.size += 1;
    if (owned) h.key_bytes = abi.satAdd(h.key_bytes, key.len + 1);
    h.stamp_acc +%= hashStampOf(@truncate(hash), value);
    h.generation +%= 1;
    return abi.OK;
}

export fn if_hash_set(h_in: ?*abi.Hash, key: ?[*:0]const u8, value: ?*anyopaque) callconv(.c) c_int {
    const h = hashImpl(h_in) orelse return abi.ERR_INVALID;
    const kp = key orelse return abi.ERR_INVALID;
    const slice = hashKeySlice(kp) orelse return abi.ERR_INVALID;
    return hashSetImpl(h, slice, kp, value, true);
}

export fn if_hash_set_refkey(h_in: ?*abi.Hash, key: ?[*:0]const u8, value: ?*anyopaque) callconv(.c) c_int {
    const h = hashImpl(h_in) orelse return abi.ERR_INVALID;
    const kp = key orelse return abi.ERR_INVALID;
    const slice = hashKeySlice(kp) orelse return abi.ERR_INVALID;
    return hashSetImpl(h, slice, kp, value, false);
}

fn hashGetSlice(h: *const HashImpl, slice: []const u8, key_ptr: [*:0]const u8) ?*anyopaque {
    if (hashFindSlot(h, slice, hashKeyLen(h, slice), false)) |e| {
        if (entryState(e) == 1 or entryState(e) == 3) return e.value;
    }
    const par = h.parent orelse return null;
    const v = hashGetSlice(par, slice, key_ptr) orelse return null;
    if (!hashParentVisible(h, key_ptr, v)) return null;
    return v;
}
fn hashHasSlice(h: *const HashImpl, slice: []const u8, key_ptr: [*:0]const u8) bool {
    if (hashFindSlot(h, slice, hashKeyLen(h, slice), false)) |e| {
        if (entryState(e) == 1 or entryState(e) == 3) return e.value != null;
    }
    const par = h.parent orelse return false;
    if (!hashHasSlice(par, slice, key_ptr)) return false;
    const v = hashGetSlice(par, slice, key_ptr);
    return hashParentVisible(h, key_ptr, v);
}
export fn if_hash_get(h_in: ?*const abi.Hash, key: ?[*:0]const u8) callconv(.c) ?*anyopaque {
    const h = hashImplConst(h_in) orelse return null;
    const kp = key orelse return null;
    const slice = hashKeySlice(key) orelse return null;
    return hashGetSlice(h, slice, kp);
}

export fn if_hash_has(h_in: ?*const abi.Hash, key: ?[*:0]const u8) callconv(.c) bool {
    const h = hashImplConst(h_in) orelse return false;
    const kp = key orelse return false;
    const slice = hashKeySlice(key) orelse return false;
    return hashHasSlice(h, slice, kp);
}

export fn if_hash_remove(h_in: ?*abi.Hash, key: ?[*:0]const u8) callconv(.c) c_int {
    const h = hashImpl(h_in) orelse return abi.ERR_INVALID;
    const kp = key orelse return abi.ERR_INVALID;
    const slice = hashKeySlice(key) orelse return abi.ERR_INVALID;
    const e = hashFindSlot(h, slice, hashKeyLen(h, slice), false) orelse return abi.ERR_NOT_FOUND;
    if (entryState(e) != 1 and entryState(e) != 3) {
        if (h.parent != null and hashHasSlice(h, slice, kp)) {
            return hashSetImpl(h, slice, kp, null, false);
        }
        return abi.ERR_NOT_FOUND;
    }
    if (h.parent != null and hashHasSlice(h.parent.?, slice, kp) and hashParentVisible(h, kp, hashGetSlice(h.parent.?, slice, kp))) {
        h.stamp_acc = h.stamp_acc -% hashStampOf(entryHash(e), e.value) +% hashStampOf(entryHash(e), null);
        e.value = null;
        h.generation +%= 1;
        return abi.OK;
    }
    h.stamp_acc -%= hashStampOf(entryHash(e), e.value);
    if (entryState(e) == 1) {
        const kb = @as(usize, entryKeyLen(e)) + 1;
        h.key_bytes = if (h.key_bytes >= kb) h.key_bytes - kb else 0;
        if (e.key) |k| hashFreeKey(h, k, entryKeyLen(e));
    }
    e.key = null;
    e.value = null;
    entrySetMeta(e, 0, 0, 2);
    h.size -= 1;
    h.tombstones += 1;
    h.generation +%= 1;
    if (h.size == 0) {
        hashFreeKeyStorage(h);
        h.slab_trim_at = 0;
    } else if (h.key_slab_bytes > 1024 * 1024 and h.key_slab_bytes >= h.slab_trim_at and
        h.key_slab_bytes > abi.satMul(abi.satAdd(h.key_bytes, 64 * 1024), 8))
    {
        _ = if_hash_trim(h_in);
        h.slab_trim_at = abi.satMul(h.key_slab_bytes, 2);
        if (h.slab_trim_at <= h.key_slab_bytes) h.slab_trim_at = abi.satAdd(h.key_slab_bytes, 1024 * 1024);
    }
    if (h.cap > 64 and h.size * 8 < h.cap) _ = hashRehash(h, h.cap / 2);
    return abi.OK;
}

fn hashCompactKeys(h: *HashImpl) usize {
    if (h.key_slab_bytes <= 256 * 1024) return 0;
    if (h.key_slab_bytes <= abi.satMul(abi.satAdd(h.key_bytes, 64 * 1024), 4)) return 0;
    const entries = h.entries orelse return 0;
    const map_raw = hashRawAlloc(h, abi.satMul(h.cap, @sizeOf(?[*:0]u8))) orelse return 0;
    const map: [*]?[*:0]u8 = @ptrCast(@alignCast(map_raw));
    for (0..h.cap) |i| map[i] = null;
    var fresh_blocks: ?*HashKeyBlock = null;
    var fresh_bytes: usize = 0;
    var ok = true;
    for (0..h.cap) |i| {
        if (!ok) break;
        if (entryState(&entries[i]) != 1) continue;
        const klen = entryKeyLen(&entries[i]);
        if (klen + 1 + @sizeOf(usize) > 1024) continue;
        const old_key = entries[i].key orelse continue;
        const total = klen + 1 + @sizeOf(usize);
        const idx = hashKeyClass(total) orelse continue;
        const slot_size = hashKeyClassSize(idx);
        var chosen: ?*HashKeyBlock = null;
        var blk = fresh_blocks;
        while (blk) |b| : (blk = b.next) {
            if (slot_size <= b.cap - b.used) {
                chosen = b;
                break;
            }
        }
        if (chosen == null) {
            const cap: usize = @max(64 * 1024, slot_size);
            const raw = hashRawAlloc(h, @sizeOf(HashKeyBlock) + 8 + cap) orelse {
                ok = false;
                break;
            };
            const nb: *HashKeyBlock = @ptrCast(@alignCast(raw));
            nb.* = .{ .next = fresh_blocks, .used = 0, .cap = cap, .live = 0 };
            fresh_blocks = nb;
            fresh_bytes = abi.satAdd(fresh_bytes, @sizeOf(HashKeyBlock) + 8 + cap);
            chosen = nb;
        }
        const b = chosen.?;
        const data: [*]u8 = @as([*]u8, @ptrCast(b)) + @sizeOf(HashKeyBlock) + 8;
        const slot = data + b.used;
        b.used += slot_size;
        b.live += 1;
        @as(*?*anyopaque, @ptrCast(@alignCast(slot))).* = @ptrCast(b);
        const p = slot + @sizeOf(usize);
        if (klen > 0) _ = c.memcpy(p, old_key, klen);
        p[klen] = 0;
        map[i] = @ptrCast(p);
    }
    if (!ok) {
        var blk = fresh_blocks;
        while (blk) |b| {
            const next = b.next;
            hashRawFree(h, @ptrCast(b));
            blk = next;
        }
        hashRawFree(h, map_raw);
        return 0;
    }
    for (0..h.cap) |i| {
        if (map[i]) |nk| entries[i].key = nk;
    }
    const before = h.key_slab_bytes;
    hashFreeKeyStorage(h);
    h.key_blocks = fresh_blocks;
    h.key_slab_bytes = fresh_bytes;
    hashRawFree(h, map_raw);
    return abi.satSub(before, fresh_bytes);
}
export fn if_hash_trim(h_in: ?*abi.Hash) callconv(.c) usize {
    const h = hashImpl(h_in) orelse return 0;
    var slab_freed: usize = 0;
    slab_freed += hashCompactKeys(h);
    {
        var kept_free: [7]?*anyopaque = .{ null, null, null, null, null, null, null };
        for (0..7) |fi| {
            var cur = h.key_free[fi];
            while (cur) |slot_ptr| {
                const slot: [*]u8 = @ptrCast(slot_ptr);
                const next_ptr: *?*anyopaque = @ptrCast(@alignCast(slot + @sizeOf(usize)));
                const next = next_ptr.*;
                const block_ptr = @as(*?*anyopaque, @ptrCast(@alignCast(slot))).*;
                var keep = false;
                if (block_ptr) |bp| {
                    const block: *HashKeyBlock = @ptrCast(@alignCast(bp));
                    if (block.live > 0) keep = true;
                }
                if (keep) {
                    next_ptr.* = kept_free[fi];
                    kept_free[fi] = slot_ptr;
                }
                cur = next;
            }
        }
        h.key_free = kept_free;
        var prev: ?*HashKeyBlock = null;
        var block = h.key_blocks;
        while (block) |blk| {
            const next = blk.next;
            if (blk.live == 0) {
                if (prev) |pv| pv.next = next else h.key_blocks = next;
                const bytes = @sizeOf(HashKeyBlock) + 8 + blk.cap;
                slab_freed += bytes;
                h.key_slab_bytes = if (h.key_slab_bytes >= bytes) h.key_slab_bytes - bytes else 0;
                hashRawFree(h, @ptrCast(blk));
            } else {
                prev = blk;
            }
            block = next;
        }
    }
    if (h.cap <= 16) return slab_freed;
    var want: usize = 16;
    while (abi.satMul(want, 7) < abi.satMul(abi.satAdd(h.size, 1), 10)) {
        if (want > max_usize / 2) return slab_freed;
        want *= 2;
    }
    if (want >= h.cap) return slab_freed;
    const before = h.cap;
    if (hashRehash(h, want) != abi.OK) return slab_freed;
    return slab_freed + (before - h.cap) * @sizeOf(HashEntry);
}

export fn if_hash_size(h_in: ?*const abi.Hash) callconv(.c) usize {
    const h = hashImplConst(h_in) orelse return 0;
    var total = h.size;
    var cur = h.parent;
    var guard: usize = 0;
    while (cur) |par| : (guard += 1) {
        if (guard > 4096) break;
        total = abi.satAdd(total, par.size);
        cur = par.parent;
    }
    return total;
}

export fn if_hash_stamp(h_in: ?*const abi.Hash) callconv(.c) u64 {
    const h = hashImplConst(h_in) orelse return 0;
    var acc: u64 = 0x9e3779b97f4a7c15 ^ @as(u64, @intCast(h.size)) ^ h.stamp_acc;
    var cur = h.parent;
    var guard: usize = 0;
    while (cur) |par| : (guard += 1) {
        if (guard > 4096) break;
        acc ^= @as(u64, @intCast(par.size)) ^ par.stamp_acc;
        acc *%= 0xbf58476d1ce4e5b9;
        acc ^= acc >> 29;
        cur = par.parent;
    }
    return acc;
}

const HashForeachCtx = struct {
    child: *const HashImpl,
    callback: *const fn (?[*:0]const u8, ?*anyopaque, ?*anyopaque) callconv(.c) void,
    ud: ?*anyopaque,
};
fn hashForeachParentCb(key: ?[*:0]const u8, value: ?*anyopaque, ud: ?*anyopaque) callconv(.c) void {
    const raw = ud orelse return;
    const ctx: *HashForeachCtx = @ptrCast(@alignCast(raw));
    const kp = key orelse return;
    if (!hashParentVisible(ctx.child, kp, value)) return;
    const slice = hashKeySlice(kp) orelse return;
    if (hashFindSlot(ctx.child, slice, hashKeyLen(ctx.child, slice), false)) |e| {
        if (entryState(e) == 1 or entryState(e) == 3) return;
    }
    ctx.callback(key, value, ctx.ud);
}
export fn if_hash_foreach(h_in: ?*const abi.Hash, iter_fn: ?*const fn (?[*:0]const u8, ?*anyopaque, ?*anyopaque) callconv(.c) void, ud: ?*anyopaque) callconv(.c) void {
    const h = hashImplConst(h_in) orelse return;
    const callback = iter_fn orelse return;
    const gen = h.generation;
    if (h.entries) |entries| {
        const cap = h.cap;
        var i: usize = 0;
        while (i < cap) : (i += 1) {
            if (h.generation != gen or h.entries != entries or h.cap != cap) return;
            if (entryState(&entries[i]) == 1 or entryState(&entries[i]) == 3) {
                const key: ?[*:0]const u8 = if (entries[i].key) |k| k else null;
                callback(key, entries[i].value, ud);
            }
        }
    }
    if (h.parent) |par| {
        var ctx = HashForeachCtx{ .child = h, .callback = callback, .ud = ud };
        if_hash_foreach(@ptrCast(par), hashForeachParentCb, &ctx);
    }
}
export fn if_hash_clone_filtered(src_in: ?*const abi.Hash, skip_fn: ?*const fn ([*:0]const u8, ?*anyopaque, ?*anyopaque) callconv(.c) bool, ud: ?*anyopaque) callconv(.c) ?*abi.Hash {
    const src = hashImplConst(src_in) orelse return null;
    const raw = if (src.mem) |m| if_mem_alloc_ex(m, @sizeOf(HashImpl), 16, src.category, src.tab, src.origin) orelse return null else c.malloc(@sizeOf(HashImpl)) orelse return null;
    const h: *HashImpl = @ptrCast(@alignCast(raw));
    h.* = .{ .entries = null, .cap = 16, .size = 0, .tombstones = 0, .mem = src.mem, .category = src.category, .tab = src.tab, .origin = src.origin, .key_bytes = 0, .stamp_acc = 0, .seed = src.seed, .limit = src.limit, .byte_limit = src.byte_limit };
    const entries_raw = hashRawAllocZero(h, h.cap, @sizeOf(HashEntry)) orelse {
        hashRawFree(h, raw);
        return null;
    };
    h.entries = @ptrCast(@alignCast(entries_raw));
    const src_mut: *HashImpl = @constCast(src);
    const same_skip = skip_fn == src.parent_skip and ud == src.parent_skip_ud;
    if (same_skip and src.parent != null and src.size <= 96) {
        h.parent = src.parent;
        h.parent_skip = src.parent_skip;
        h.parent_skip_ud = src.parent_skip_ud;
        hashRetain(h.parent);
        h.key_owner = src_mut;
        hashRetain(h.key_owner);
        if (src.entries) |src_entries| {
            for (0..src.cap) |i| {
                const e = &src_entries[i];
                if (entryState(e) != 1 and entryState(e) != 3) continue;
                const k = e.key orelse continue;
                if (skip_fn) |skip| {
                    if (skip(@ptrCast(k), e.value, ud)) continue;
                }
                const slice = hashKeySlice(@ptrCast(k)) orelse continue;
                _ = hashSetImpl(h, slice, @ptrCast(k), e.value, false);
            }
        }
        return @ptrCast(h);
    }
    h.parent = src_mut;
    h.parent_skip = skip_fn;
    h.parent_skip_ud = ud;
    hashRetain(h.parent);
    return @ptrCast(h);
}

fn isCont(ch: u8) bool {
    return (ch & 0xC0) == 0x80;
}

export fn if_utf8_decode(s: ?[*]const u8, len: usize, out_cp: ?*u32) callconv(.c) usize {
    if (out_cp) |o| o.* = 0xFFFD;
    const sp = s orelse return 0;
    if (len == 0) return 0;
    const c0 = sp[0];
    if (c0 < 0x80) {
        if (out_cp) |o| o.* = c0;
        return 1;
    }
    if (c0 >= 0xC2 and c0 <= 0xDF) {
        if (len < 2 or !isCont(sp[1])) return 1;
        if (out_cp) |o| o.* = (@as(u32, c0 & 0x1F) << 6) | @as(u32, sp[1] & 0x3F);
        return 2;
    }
    if (c0 >= 0xE0 and c0 <= 0xEF) {
        if (len < 3) return 1;
        const c1 = sp[1];
        const c2 = sp[2];
        if (!isCont(c1) or !isCont(c2)) return 1;
        if (c0 == 0xE0 and c1 < 0xA0) return 1;
        if (c0 == 0xED and c1 > 0x9F) return 1;
        if (out_cp) |o| o.* = (@as(u32, c0 & 0x0F) << 12) | (@as(u32, c1 & 0x3F) << 6) | @as(u32, c2 & 0x3F);
        return 3;
    }
    if (c0 >= 0xF0 and c0 <= 0xF4) {
        if (len < 4) return 1;
        const c1 = sp[1];
        const c2 = sp[2];
        const c3 = sp[3];
        if (!isCont(c1) or !isCont(c2) or !isCont(c3)) return 1;
        if (c0 == 0xF0 and c1 < 0x90) return 1;
        if (c0 == 0xF4 and c1 > 0x8F) return 1;
        if (out_cp) |o| o.* = (@as(u32, c0 & 0x07) << 18) | (@as(u32, c1 & 0x3F) << 12) | (@as(u32, c2 & 0x3F) << 6) | @as(u32, c3 & 0x3F);
        return 4;
    }
    return 1;
}

export fn if_utf8_encode(cp_in: u32, out: ?[*]u8) callconv(.c) usize {
    const o = out orelse return 0;
    var cp = cp_in;
    if (cp > 0x10FFFF or (cp >= 0xD800 and cp <= 0xDFFF)) cp = 0xFFFD;
    if (cp < 0x80) {
        o[0] = @intCast(cp);
        return 1;
    }
    if (cp < 0x800) {
        o[0] = @intCast(0xC0 | (cp >> 6));
        o[1] = @intCast(0x80 | (cp & 0x3F));
        return 2;
    }
    if (cp < 0x10000) {
        o[0] = @intCast(0xE0 | (cp >> 12));
        o[1] = @intCast(0x80 | ((cp >> 6) & 0x3F));
        o[2] = @intCast(0x80 | (cp & 0x3F));
        return 3;
    }
    o[0] = @intCast(0xF0 | (cp >> 18));
    o[1] = @intCast(0x80 | ((cp >> 12) & 0x3F));
    o[2] = @intCast(0x80 | ((cp >> 6) & 0x3F));
    o[3] = @intCast(0x80 | (cp & 0x3F));
    return 4;
}

export fn if_utf8_count(s: ?[*]const u8, len: usize) callconv(.c) usize {
    const sp = s orelse return 0;
    var i: usize = 0;
    var count: usize = 0;
    while (i < len) {
        const n = if_utf8_decode(sp + i, len - i, null);
        if (n == 0) break;
        i += n;
        count += 1;
    }
    return count;
}

export fn if_utf8_valid(s: ?[*]const u8, len: usize) callconv(.c) bool {
    const sp = s orelse return len == 0;
    var i: usize = 0;
    while (i < len) {
        var cp: u32 = 0;
        const n = if_utf8_decode(sp + i, len - i, &cp);
        if (n == 0) return false;
        if (cp == 0xFFFD) {
            const genuine = n == 3 and sp[i] == 0xEF and sp[i + 1] == 0xBF and sp[i + 2] == 0xBD;
            if (!genuine) return false;
        }
        i += n;
    }
    return true;
}

const json_null: c_int = 0;
const json_bool: c_int = 1;
const json_num: c_int = 2;
const json_str: c_int = 3;
const json_array: c_int = 4;
const json_object: c_int = 5;

const JsonParser = struct {
    arena: ?*abi.Arena,
    text: [*]const u8,
    len: usize,
    pos: usize,
    err: ?[*]u8,
    errcap: usize,
    depth: i32,
    nodes_left: usize = 8 * 1024 * 1024,
};

fn jsonFail(p: *JsonParser, msg: [*:0]const u8) c_int {
    if (p.err) |e| {
        if (p.errcap > 0) _ = c.snprintf(e, p.errcap, "%s at offset %zu", msg, p.pos);
    }
    return abi.ERR_PARSE;
}

fn jsonSkipWs(p: *JsonParser) void {
    while (p.pos < p.len) {
        const ch = p.text[p.pos];
        if (ch == ' ' or ch == '\t' or ch == '\n' or ch == '\r') {
            p.pos += 1;
        } else break;
    }
}

fn jsonNew(p: *JsonParser, json_type: c_int) ?*abi.Json {
    if (p.nodes_left == 0) return null;
    p.nodes_left -= 1;
    const raw = if_arena_alloc_zero(p.arena, @sizeOf(abi.Json), @alignOf(abi.Json)) orelse return null;
    const v: *abi.Json = @ptrCast(@alignCast(raw));
    v.type = json_type;
    return v;
}

fn jsonHex4(p: *JsonParser, out: *u32) c_int {
    if (p.len - p.pos < 4) return jsonFail(p, "bad unicode escape");
    var v: u32 = 0;
    for (0..4) |_| {
        const ch = p.text[p.pos];
        p.pos += 1;
        v <<= 4;
        if (ch >= '0' and ch <= '9') {
            v |= @as(u32, ch - '0');
        } else if (ch >= 'a' and ch <= 'f') {
            v |= @as(u32, ch - 'a' + 10);
        } else if (ch >= 'A' and ch <= 'F') {
            v |= @as(u32, ch - 'A' + 10);
        } else return jsonFail(p, "bad unicode escape");
    }
    out.* = v;
    return abi.OK;
}

fn jsonParseStringRaw(p: *JsonParser, out: *?[*:0]u8) c_int {
    if (p.pos >= p.len or p.text[p.pos] != '"') return jsonFail(p, "expected string");
    {
        var scan = p.pos + 1;
        var has_escape = false;
        while (scan < p.len) : (scan += 1) {
            const ch = p.text[scan];
            if (ch == '"') break;
            if (ch == '\\') {
                has_escape = true;
                break;
            }
            if (ch < 0x20) return jsonFail(p, "control character in string");
        }
        if (!has_escape) {
            if (scan >= p.len) return jsonFail(p, "unterminated string");
            out.* = if_arena_strndup(p.arena, p.text + p.pos + 1, scan - p.pos - 1);
            if (out.* == null) return abi.ERR_OOM;
            p.pos = scan + 1;
            return abi.OK;
        }
    }
    p.pos += 1;
    var b: abi.Buf = .{ .data = null, .len = 0, .cap = 0 };
    if_buf_init(&b);
    defer if_buf_free_ex(&b, if_arena_mem(p.arena));
    var rc: c_int = abi.OK;
    while (true) {
        if (p.pos >= p.len) {
            rc = jsonFail(p, "unterminated string");
            break;
        }
        const ch = p.text[p.pos];
        p.pos += 1;
        if (ch == '"') break;
        if (ch < 0x20) {
            rc = jsonFail(p, "control character in string");
            break;
        }
        if (ch != '\\') {
            const run_start = p.pos - 1;
            while (p.pos < p.len) {
                const rc_ch = p.text[p.pos];
                if (rc_ch == '"' or rc_ch == '\\' or rc_ch < 0x20) break;
                p.pos += 1;
            }
            rc = jsonBufAppend(p, &b, @ptrCast(p.text + run_start), p.pos - run_start);
            if (rc != abi.OK) break;
            continue;
        }
        if (p.pos >= p.len) {
            rc = jsonFail(p, "unterminated escape");
            break;
        }
        const e = p.text[p.pos];
        p.pos += 1;
        var simple: u8 = 0;
        switch (e) {
            '"' => simple = '"',
            '\\' => simple = '\\',
            '/' => simple = '/',
            'b' => simple = 0x08,
            'f' => simple = 0x0C,
            'n' => simple = '\n',
            'r' => simple = '\r',
            't' => simple = '\t',
            'u' => {
                var cp: u32 = 0;
                rc = jsonHex4(p, &cp);
                if (rc == abi.OK) {
                    if (cp >= 0xD800 and cp <= 0xDBFF) {
                        if (p.len - p.pos >= 6 and p.text[p.pos] == '\\' and p.text[p.pos + 1] == 'u') {
                            const saved = p.pos;
                            p.pos += 2;
                            var lo: u32 = 0;
                            rc = jsonHex4(p, &lo);
                            if (rc == abi.OK) {
                                if (lo >= 0xDC00 and lo <= 0xDFFF) {
                                    cp = 0x10000 + ((cp - 0xD800) << 10) + (lo - 0xDC00);
                                } else {
                                    p.pos = saved;
                                    cp = 0xFFFD;
                                }
                            }
                        } else {
                            cp = 0xFFFD;
                        }
                    } else if (cp >= 0xDC00 and cp <= 0xDFFF) {
                        cp = 0xFFFD;
                    }
                }
                if (rc == abi.OK) {
                    var enc: [4]u8 = undefined;
                    const n = if_utf8_encode(cp, &enc);
                    rc = jsonBufAppend(p, &b, @ptrCast(&enc), n);
                }
            },
            else => rc = jsonFail(p, "bad escape"),
        }
        if (rc != abi.OK) break;
        if (simple != 0) {
            rc = jsonBufAppendChar(p, &b, simple);
            if (rc != abi.OK) break;
        }
    }
    if (rc == abi.OK) {
        const src: [*]const u8 = if (b.data) |d| d else "";
        out.* = if_arena_strndup(p.arena, src, b.len);
        if (out.* == null) rc = abi.ERR_OOM;
    }
    return rc;
}

fn jsonTempRealloc(p: *JsonParser, old: ?*anyopaque, size: usize) ?*anyopaque {
    if (arenaImpl(p.arena)) |a| {
        if (a.mem) |m| return if_mem_realloc_ex(m, old, size, 16, a.category, a.tab, a.origin);
    }
    return c.realloc(old, size);
}

fn jsonTempFree(p: *JsonParser, ptr: ?*anyopaque) void {
    if (ptr == null) return;
    if (arenaImpl(p.arena)) |a| {
        if (a.mem) |m| {
            if_mem_free(m, ptr);
            return;
        }
    }
    c.free(ptr);
}

fn jsonBufAppend(p: *JsonParser, b: *abi.Buf, data: ?*const anyopaque, n: usize) c_int {
    if (arenaImpl(p.arena)) |a| {
        if (a.mem != null) return if_buf_append_ex(b, a.mem, a.category, a.tab, a.origin, data, n);
    }
    return if_buf_append(b, data, n);
}

fn jsonBufAppendChar(p: *JsonParser, b: *abi.Buf, ch: u8) c_int {
    var tmp = ch;
    return jsonBufAppend(p, b, @ptrCast(&tmp), 1);
}

fn growItems(p: *JsonParser, items: ?[*]*abi.Json, cap: usize) ?[*]*abi.Json {
    if (cap > (max_usize / @sizeOf(*abi.Json)) / 2) return null;
    const ncap: usize = if (cap != 0) cap * 2 else 8;
    const old: ?*anyopaque = if (items) |it| @ptrCast(it) else null;
    const raw = jsonTempRealloc(p, old, ncap * @sizeOf(*abi.Json)) orelse return null;
    return @ptrCast(@alignCast(raw));
}

fn growKeys(p: *JsonParser, keys: ?[*]?[*:0]const u8, cap: usize) ?[*]?[*:0]const u8 {
    if (cap > (max_usize / @sizeOf(?[*:0]const u8)) / 2) return null;
    const ncap: usize = if (cap != 0) cap * 2 else 8;
    const old: ?*anyopaque = if (keys) |k| @ptrCast(k) else null;
    const raw = jsonTempRealloc(p, old, ncap * @sizeOf(?[*:0]const u8)) orelse return null;
    return @ptrCast(@alignCast(raw));
}

fn jsonParseArray(p: *JsonParser, out: *?*abi.Json) c_int {
    p.pos += 1;
    var items: ?[*]*abi.Json = null;
    var len: usize = 0;
    var cap: usize = 0;
    defer jsonTempFree(p, if (items) |it| @ptrCast(it) else null);
    var rc: c_int = abi.OK;
    jsonSkipWs(p);
    if (p.pos < p.len and p.text[p.pos] == ']') {
        p.pos += 1;
    } else {
        while (true) {
            var item: ?*abi.Json = null;
            rc = jsonParseValue(p, &item);
            if (rc != abi.OK) break;
            if (len == cap) {
                const grown = growItems(p, items, cap) orelse {
                    rc = abi.ERR_OOM;
                    break;
                };
                items = grown;
                cap = if (cap != 0) cap * 2 else 8;
            }
            items.?[len] = item orelse {
                rc = abi.ERR_PARSE;
                break;
            };
            len += 1;
            jsonSkipWs(p);
            if (p.pos >= p.len) {
                rc = jsonFail(p, "unterminated array");
                break;
            }
            if (p.text[p.pos] == ',') {
                p.pos += 1;
                continue;
            }
            if (p.text[p.pos] == ']') {
                p.pos += 1;
                break;
            }
            rc = jsonFail(p, "expected comma or closing bracket");
            break;
        }
    }
    if (rc == abi.OK) {
        const v = jsonNew(p, json_array) orelse return abi.ERR_OOM;
        v.len = len;
        if (len > 0) {
            if (len > max_usize / @sizeOf(*abi.Json)) return abi.ERR_OOM;
            const raw = if_arena_alloc(p.arena, len * @sizeOf(*abi.Json), @alignOf(*abi.Json)) orelse return abi.ERR_OOM;
            v.items = @ptrCast(@alignCast(raw));
            _ = c.memcpy(@ptrCast(v.items.?), @ptrCast(items.?), len * @sizeOf(*abi.Json));
        }
        out.* = v;
    }
    return rc;
}

fn jsonParseObject(p: *JsonParser, out: *?*abi.Json) c_int {
    p.pos += 1;
    var items: ?[*]*abi.Json = null;
    var keys: ?[*]?[*:0]const u8 = null;
    var len: usize = 0;
    var cap: usize = 0;
    defer jsonTempFree(p, if (items) |it| @ptrCast(it) else null);
    defer jsonTempFree(p, if (keys) |k| @ptrCast(k) else null);
    var rc: c_int = abi.OK;
    jsonSkipWs(p);
    if (p.pos < p.len and p.text[p.pos] == '}') {
        p.pos += 1;
    } else {
        while (true) {
            jsonSkipWs(p);
            var key: ?[*:0]u8 = null;
            rc = jsonParseStringRaw(p, &key);
            if (rc != abi.OK) break;
            jsonSkipWs(p);
            if (p.pos >= p.len or p.text[p.pos] != ':') {
                rc = jsonFail(p, "expected colon");
                break;
            }
            p.pos += 1;
            var item: ?*abi.Json = null;
            rc = jsonParseValue(p, &item);
            if (rc != abi.OK) break;
            if (len == cap) {
                const grown_items = growItems(p, items, cap) orelse {
                    rc = abi.ERR_OOM;
                    break;
                };
                items = grown_items;
                const grown_keys = growKeys(p, keys, cap) orelse {
                    rc = abi.ERR_OOM;
                    break;
                };
                keys = grown_keys;
                cap = if (cap != 0) cap * 2 else 8;
            }
            keys.?[len] = if (key) |k| k else null;
            items.?[len] = item orelse {
                rc = abi.ERR_PARSE;
                break;
            };
            len += 1;
            jsonSkipWs(p);
            if (p.pos >= p.len) {
                rc = jsonFail(p, "unterminated object");
                break;
            }
            if (p.text[p.pos] == ',') {
                p.pos += 1;
                continue;
            }
            if (p.text[p.pos] == '}') {
                p.pos += 1;
                break;
            }
            rc = jsonFail(p, "expected comma or closing brace");
            break;
        }
    }
    if (rc == abi.OK) {
        const v = jsonNew(p, json_object) orelse return abi.ERR_OOM;
        v.len = len;
        if (len > 0) {
            if (len > max_usize / @sizeOf(*abi.Json)) return abi.ERR_OOM;
            const raw_items = if_arena_alloc(p.arena, len * @sizeOf(*abi.Json), @alignOf(*abi.Json)) orelse return abi.ERR_OOM;
            const raw_keys = if_arena_alloc(p.arena, len * @sizeOf(?[*:0]const u8), @alignOf(?[*:0]const u8)) orelse return abi.ERR_OOM;
            v.items = @ptrCast(@alignCast(raw_items));
            v.keys = @ptrCast(@alignCast(raw_keys));
            _ = c.memcpy(@ptrCast(v.items.?), @ptrCast(items.?), len * @sizeOf(*abi.Json));
            _ = c.memcpy(@ptrCast(v.keys.?), @ptrCast(keys.?), len * @sizeOf(?[*:0]const u8));
        }
        out.* = v;
    }
    return rc;
}

fn jsonParseNumber(p: *JsonParser, out: *?*abi.Json) c_int {
    const start = p.pos;
    if (p.pos < p.len and p.text[p.pos] == '-') p.pos += 1;
    if (p.pos >= p.len) return jsonFail(p, "bad number");
    if (p.text[p.pos] == '0') {
        p.pos += 1;
    } else if (p.text[p.pos] >= '1' and p.text[p.pos] <= '9') {
        while (p.pos < p.len and isDigit(p.text[p.pos])) p.pos += 1;
    } else return jsonFail(p, "bad number");
    if (p.pos < p.len and p.text[p.pos] == '.') {
        p.pos += 1;
        if (p.pos >= p.len or !isDigit(p.text[p.pos])) return jsonFail(p, "bad number");
        while (p.pos < p.len and isDigit(p.text[p.pos])) p.pos += 1;
    }
    if (p.pos < p.len and (p.text[p.pos] == 'e' or p.text[p.pos] == 'E')) {
        p.pos += 1;
        if (p.pos < p.len and (p.text[p.pos] == '+' or p.text[p.pos] == '-')) p.pos += 1;
        if (p.pos >= p.len or !isDigit(p.text[p.pos])) return jsonFail(p, "bad number");
        while (p.pos < p.len and isDigit(p.text[p.pos])) p.pos += 1;
    }
    const tok_len = p.pos - start;
    var stack_buf: [64]u8 = undefined;
    const copy: [*:0]const u8 = if (tok_len < stack_buf.len) blk: {
        _ = c.memcpy(&stack_buf, p.text + start, tok_len);
        stack_buf[tok_len] = 0;
        break :blk @ptrCast(&stack_buf);
    } else if_arena_strndup(p.arena, p.text + start, tok_len) orelse return abi.ERR_OOM;
    const v = jsonNew(p, json_num) orelse return abi.ERR_OOM;
    v.number = c.strtod(copy, null);
    out.* = v;
    return abi.OK;
}

fn jsonParseLiteral(p: *JsonParser, word: [*:0]const u8, json_type: c_int, boolean: bool, out: *?*abi.Json) c_int {
    const n = c.strlen(word);
    if (n > p.len - p.pos or c.memcmp(p.text + p.pos, word, n) != 0) return jsonFail(p, "bad literal");
    p.pos += n;
    const v = jsonNew(p, json_type) orelse return abi.ERR_OOM;
    v.boolean = boolean;
    out.* = v;
    return abi.OK;
}

fn jsonParseValue(p: *JsonParser, out: *?*abi.Json) c_int {
    jsonSkipWs(p);
    if (p.pos >= p.len) return jsonFail(p, "unexpected end");
    p.depth += 1;
    if (p.depth > 128) {
        p.depth -= 1;
        return jsonFail(p, "nesting too deep");
    }
    defer p.depth -= 1;
    const ch = p.text[p.pos];
    if (ch == '{') return jsonParseObject(p, out);
    if (ch == '[') return jsonParseArray(p, out);
    if (ch == '"') {
        var s: ?[*:0]u8 = null;
        const rc = jsonParseStringRaw(p, &s);
        if (rc != abi.OK) return rc;
        const v = jsonNew(p, json_str) orelse return abi.ERR_OOM;
        v.string = if (s) |sp| sp else null;
        out.* = v;
        return abi.OK;
    }
    if (ch == 't') return jsonParseLiteral(p, "true", json_bool, true, out);
    if (ch == 'f') return jsonParseLiteral(p, "false", json_bool, false, out);
    if (ch == 'n') return jsonParseLiteral(p, "null", json_null, false, out);
    if (ch == '-' or isDigit(ch)) return jsonParseNumber(p, out);
    return jsonFail(p, "unexpected character");
}

export fn if_json_parse(arena: ?*abi.Arena, text: ?[*]const u8, len: usize, out: ?*?*abi.Json, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    return if_json_parse_budget(arena, text, len, out, err, errcap, 8 * 1024 * 1024);
}
export fn if_json_parse_budget(arena: ?*abi.Arena, text: ?[*]const u8, len: usize, out: ?*?*abi.Json, err: ?[*]u8, errcap: usize, max_nodes: usize) callconv(.c) c_int {
    if (err) |e| {
        if (errcap > 0) e[0] = 0;
    }
    const outp = out orelse {
        if (err) |e| {
            if (errcap > 0) _ = c.snprintf(e, errcap, "invalid argument");
        }
        return abi.ERR_INVALID;
    };
    const textp = text orelse {
        if (err) |e| {
            if (errcap > 0) _ = c.snprintf(e, errcap, "invalid argument");
        }
        return abi.ERR_INVALID;
    };
    if (arena == null) {
        if (err) |e| {
            if (errcap > 0) _ = c.snprintf(e, errcap, "invalid argument");
        }
        return abi.ERR_INVALID;
    }
    outp.* = null;
    if (len > 512 * 1024 * 1024) return abi.ERR_INVALID;
    var p = JsonParser{
        .arena = arena,
        .text = textp,
        .len = len,
        .pos = 0,
        .err = err,
        .errcap = errcap,
        .depth = 0,
        .nodes_left = max_nodes,
    };
    const rc = jsonParseValue(&p, outp);
    if (rc != abi.OK) return rc;
    jsonSkipWs(&p);
    if (p.pos != p.len) {
        outp.* = null;
        return jsonFail(&p, "trailing characters");
    }
    return abi.OK;
}

export fn if_json_get(obj: ?*const abi.Json, key: ?[*:0]const u8) callconv(.c) ?*const abi.Json {
    const o = obj orelse return null;
    const kp = key orelse return null;
    if (o.type != json_object) return null;
    if (o.len > 8 * 1024 * 1024) return null;
    const klen = abi.boundedLen(kp, 1024 * 1024) orelse return null;
    const keys = o.keys orelse return null;
    const items = o.items orelse return null;
    var i = o.len;
    while (i > 0) {
        i -= 1;
        if (keys[i]) |k| {
            const stored_len = abi.boundedLen(k, 1024 * 1024) orelse continue;
            if (stored_len == klen and (klen == 0 or c.memcmp(k, kp, klen) == 0)) return items[i];
        }
    }
    return null;
}

const JsonIndexEntry = struct {
    key: ?[*:0]const u8 = null,
    value: ?*const abi.Json = null,
    hash: u32 = 0,
    used: bool = false,
};
const JsonIndex = struct {
    entries: ?[*]JsonIndexEntry = null,
    cap: usize = 0,
    seed: u64 = 0,
};
fn jsonIndexSeed(ptr: *anyopaque) u64 {
    const n = abi.atomicAddUsize(&hash_seed_counter, 1);
    var seed = @as(u64, @intCast(n)) *% 0x9e3779b97f4a7c15;
    seed ^= @intFromPtr(ptr);
    seed ^= @bitCast(abi.nowNs());
    seed ^= seed >> 33;
    seed *%= 0xff51afd7ed558ccd;
    seed ^= seed >> 33;
    return seed;
}
export fn if_json_get_str(obj: ?*const abi.Json, key: ?[*:0]const u8, fallback: ?[*:0]const u8) callconv(.c) ?[*:0]const u8 {
    const v = if_json_get(obj, key) orelse return fallback;
    if (v.type != json_str) return fallback;
    return v.string orelse fallback;
}

export fn if_json_get_num(obj: ?*const abi.Json, key: ?[*:0]const u8, fallback: f64) callconv(.c) f64 {
    const v = if_json_get(obj, key) orelse return fallback;
    if (v.type != json_num) return fallback;
    return v.number;
}

fn jsonStringifyString(ctx: BufCtx, s_in: ?[*:0]const u8, out: ?*abi.Buf) c_int {
    var rc = ctxAppendChar(ctx, out, '"');
    if (rc != abi.OK) return rc;
    const text = if (s_in) |sp| (abi.sliceZOrNull(sp) orelse return abi.ERR_INVALID) else "";
    var i: usize = 0;
    while (i < text.len) {
        const run_start = i;
        while (i < text.len) {
            const rc_ch = text[i];
            if (rc_ch == '"' or rc_ch == '\\' or rc_ch < 0x20) break;
            i += 1;
        }
        if (i > run_start) {
            rc = ctxAppend(ctx, out, @ptrCast(text.ptr + run_start), i - run_start);
            if (rc != abi.OK) return rc;
            continue;
        }
        const ch = text[i];
        i += 1;
        var esc: ?[*:0]const u8 = null;
        switch (ch) {
            '"' => esc = "\\\"",
            '\\' => esc = "\\\\",
            0x08 => esc = "\\b",
            0x0C => esc = "\\f",
            '\n' => esc = "\\n",
            '\r' => esc = "\\r",
            '\t' => esc = "\\t",
            else => {},
        }
        if (esc) |e| {
            rc = ctxAppendStr(ctx, out, e);
        } else if (ch < 0x20) {
            rc = if_buf_appendf_ex(out, ctx.mem, ctx.category, ctx.tab, ctx.origin, "\\u%04x", @as(c_uint, ch));
        } else {
            rc = ctxAppendChar(ctx, out, ch);
        }
        if (rc != abi.OK) return rc;
    }
    return ctxAppendChar(ctx, out, '"');
}

fn jsonStringifyRec(ctx: BufCtx, v_in: ?*const abi.Json, out: ?*abi.Buf, depth: i32, budget: *usize) c_int {
    const v = v_in orelse return abi.ERR_INVALID;
    if (out == null) return abi.ERR_INVALID;
    if (depth > 128) return abi.ERR_INVALID;
    if (budget.* == 0) return abi.ERR_INVALID;
    budget.* -= 1;
    switch (v.type) {
        json_null => return ctxAppendStr(ctx, out, "null"),
        json_bool => return ctxAppendStr(ctx, out, if (v.boolean) "true" else "false"),
        json_num => {
            const bits: u64 = @bitCast(v.number);
            const exponent = (bits >> 52) & 0x7FF;
            if (exponent == 0x7FF) return abi.ERR_INVALID;
            const abs_val = if (v.number < 0) -v.number else v.number;
            if (abs_val < 1e15) {
                const iv: i64 = @intFromFloat(v.number);
                if (@as(f64, @floatFromInt(iv)) == v.number) {
                    if (iv == 0 and (bits >> 63) != 0) return ctxAppendStr(ctx, out, "-0");
                    return if_buf_appendf_ex(out, ctx.mem, ctx.category, ctx.tab, ctx.origin, "%lld", iv);
                }
            }
            var buf: [64]u8 = undefined;
            var prec: c_int = 15;
            while (prec <= 17) {
                _ = c.snprintf(&buf, buf.len, "%.*g", prec, v.number);
                if (c.strtod(@ptrCast(&buf), null) == v.number) break;
                prec += 1;
            }
            return ctxAppendStr(ctx, out, @ptrCast(&buf));
        },
        json_str => return jsonStringifyString(ctx, v.string, out),
        json_array => {
            var rc = ctxAppendChar(ctx, out, '[');
            if (rc != abi.OK) return rc;
            if (v.len > 0 and v.items == null) return abi.ERR_INVALID;
            for (0..v.len) |i| {
                if (i > 0) {
                    rc = ctxAppendChar(ctx, out, ',');
                    if (rc != abi.OK) return rc;
                }
                rc = jsonStringifyRec(ctx, v.items.?[i], out, depth + 1, budget);
                if (rc != abi.OK) return rc;
            }
            return ctxAppendChar(ctx, out, ']');
        },
        json_object => {
            var rc = ctxAppendChar(ctx, out, '{');
            if (rc != abi.OK) return rc;
            if (v.len > 0 and (v.items == null or v.keys == null)) return abi.ERR_INVALID;
            for (0..v.len) |i| {
                if (i > 0) {
                    rc = ctxAppendChar(ctx, out, ',');
                    if (rc != abi.OK) return rc;
                }
                rc = jsonStringifyString(ctx, v.keys.?[i], out);
                if (rc != abi.OK) return rc;
                rc = ctxAppendChar(ctx, out, ':');
                if (rc != abi.OK) return rc;
                rc = jsonStringifyRec(ctx, v.items.?[i], out, depth + 1, budget);
                if (rc != abi.OK) return rc;
            }
            return ctxAppendChar(ctx, out, '}');
        },
        else => return abi.ERR_INVALID,
    }
}

export fn if_json_stringify(v: ?*const abi.Json, out: ?*abi.Buf) callconv(.c) c_int {
    return if_json_stringify_ex(v, out, null, 0, 0, 0);
}

export fn if_json_stringify_ex(v: ?*const abi.Json, out: ?*abi.Buf, mem: ?*anyopaque, category: c_int, tab: u32, origin: u32) callconv(.c) c_int {
    const saved_len: usize = if (out) |o| o.len else 0;
    var budget: usize = 16 * 1024 * 1024;
    const rc = jsonStringifyRec(.{ .mem = mem, .category = category, .tab = tab, .origin = origin }, v, out, 0, &budget);
    if (rc != abi.OK) bufRollback(out, saved_len);
    return rc;
}

export fn if_url_default_port(scheme: ?[*:0]const u8) callconv(.c) c_int {
    const sp = scheme orelse return -1;
    const s = if_sv(sp);
    if (if_sv_eq_ci(s, "http") or if_sv_eq_ci(s, "ws")) return 80;
    if (if_sv_eq_ci(s, "https") or if_sv_eq_ci(s, "wss")) return 443;
    if (if_sv_eq_ci(s, "ftp")) return 21;
    return -1;
}

fn schemeIsSpecial(scheme: ?[*:0]const u8) bool {
    if (scheme == null) return false;
    return if_url_default_port(scheme) >= 0;
}

fn dupRange(arena: ?*abi.Arena, s: []const u8) ?[*:0]u8 {
    return if_arena_strndup(arena, s.ptr, s.len);
}

fn dupLower(arena: ?*abi.Arena, s: []const u8) ?[*:0]u8 {
    const p = dupRange(arena, s) orelse return null;
    for (0..s.len) |i| p[i] = lowerByte(p[i]);
    return p;
}

fn isSchemeChar(ch: u8, first: bool) bool {
    if (isAlpha(ch)) return true;
    if (first) return false;
    return isDigit(ch) or ch == '+' or ch == '-' or ch == '.';
}


fn urlIsSpecialScheme(scheme: []const u8) bool {
    return abi.eqCiSlice(scheme, "http") or abi.eqCiSlice(scheme, "https") or abi.eqCiSlice(scheme, "ws") or abi.eqCiSlice(scheme, "wss") or abi.eqCiSlice(scheme, "ftp") or abi.eqCiSlice(scheme, "file");
}
const UrlEncCtx = enum { path, query, fragment, userinfo };
fn urlNeedsEncode(ctx: UrlEncCtx, ch: u8) bool {
    if (ch <= 0x20 or ch >= 0x7f) return true;
    return switch (ctx) {
        .path => ch == '"' or ch == '<' or ch == '>' or ch == '`' or ch == '^' or ch == '{' or ch == '}',
        .query => ch == '"' or ch == '<' or ch == '>' or ch == '#',
        .fragment => ch == '"' or ch == '<' or ch == '>' or ch == '`',
        .userinfo => ch == '"' or ch == '<' or ch == '>' or ch == '`' or ch == '/' or ch == ':' or ch == ';' or ch == '=' or ch == '@' or ch == '[' or ch == '\\' or ch == ']' or ch == '^' or ch == '|',
    };
}
fn dupEncoded(arena: ?*abi.Arena, text: []const u8, ctx: UrlEncCtx) ?[*:0]u8 {
    var need: usize = 0;
    for (text) |ch| need += if (urlNeedsEncode(ctx, ch)) 3 else 1;
    if (need == text.len) return dupRange(arena, text);
    const raw = if_arena_alloc(arena, need + 1, 1) orelse return null;
    const out: [*]u8 = @ptrCast(raw);
    const hex = "0123456789ABCDEF";
    var w: usize = 0;
    for (text) |ch| {
        if (urlNeedsEncode(ctx, ch)) {
            out[w] = '%';
            out[w + 1] = hex[ch >> 4];
            out[w + 2] = hex[ch & 15];
            w += 3;
        } else {
            out[w] = ch;
            w += 1;
        }
    }
    out[w] = 0;
    return @ptrCast(out);
}
fn hostForbidden(ch: u8) bool {
    return ch <= 0x20 or ch == 0x7f or ch == '#' or ch == '/' or ch == ':' or ch == '<' or ch == '>' or ch == '?' or ch == '@' or ch == '[' or ch == '\\' or ch == ']' or ch == '^' or ch == '|';
}
fn parseIpv4Part(text: []const u8) ?u64 {
    if (text.len == 0) return null;
    var radix: u64 = 10;
    var digits = text;
    if (text.len >= 2 and text[0] == '0' and (text[1] == 'x' or text[1] == 'X')) {
        radix = 16;
        digits = text[2..];
        if (digits.len == 0) return 0;
    } else if (text.len >= 2 and text[0] == '0') {
        radix = 8;
        digits = text[1..];
        if (digits.len == 0) return 0;
    }
    var v: u64 = 0;
    for (digits) |ch| {
        const d: u64 = if (ch >= '0' and ch <= '9') ch - '0' else if (ch >= 'a' and ch <= 'f') ch - 'a' + 10 else if (ch >= 'A' and ch <= 'F') ch - 'A' + 10 else return null;
        if (d >= radix) return null;
        v = v * radix + d;
        if (v > 0xffffffff) return null;
    }
    return v;
}
fn hostLooksIpv4(host: []const u8) bool {
    var parts: usize = 0;
    var i: usize = 0;
    while (true) {
        var j = i;
        while (j < host.len and host[j] != '.') j += 1;
        const part = host[i..j];
        if (part.len == 0) {
            if (j != host.len) return false;
        } else if (parseIpv4Part(part) == null) return false;
        parts += 1;
        if (j >= host.len) break;
        i = j + 1;
        if (i > host.len) break;
    }
    return parts >= 1 and parts <= 5;
}
fn canonicalIpv4(arena: ?*abi.Arena, host: []const u8) ?[*:0]u8 {
    var vals: [4]u64 = .{ 0, 0, 0, 0 };
    var n: usize = 0;
    var i: usize = 0;
    while (true) {
        var j = i;
        while (j < host.len and host[j] != '.') j += 1;
        const part = host[i..j];
        if (part.len == 0) {
            if (j != host.len) return null;
        } else {
            if (n >= 4) return null;
            vals[n] = parseIpv4Part(part) orelse return null;
            n += 1;
        }
        if (j >= host.len) break;
        i = j + 1;
    }
    if (n == 0) return null;
    for (0..n - 1) |k| {
        if (vals[k] > 255) return null;
    }
    const last_max: u64 = @as(u64, 1) << @intCast(8 * (5 - n));
    if (vals[n - 1] >= last_max) return null;
    var addr: u32 = @intCast(vals[n - 1]);
    for (0..n - 1) |k| {
        addr += @as(u32, @intCast(vals[k])) << @intCast(24 - 8 * k);
    }
    var buf: [16]u8 = undefined;
    const written = c.snprintf(&buf, buf.len, "%u.%u.%u.%u", (addr >> 24) & 255, (addr >> 16) & 255, (addr >> 8) & 255, addr & 255);
    if (written <= 0) return null;
    return dupRange(arena, buf[0..@intCast(written)]);
}
fn parseIpv6(text: []const u8, groups: *[8]u16) bool {
    for (0..8) |i| groups[i] = 0;
    if (text.len == 0) return false;
    var pos: usize = 0;
    var idx: usize = 0;
    var compress: ?usize = null;
    if (text[0] == ':') {
        if (text.len < 2 or text[1] != ':') return false;
        pos = 2;
        compress = 0;
        if (pos == text.len) return true;
    }
    while (pos < text.len) {
        if (idx >= 8) return false;
        var value: u32 = 0;
        var digits: usize = 0;
        const start = pos;
        while (pos < text.len and hexDigitValue(text[pos]) != null) : (pos += 1) {
            value = value * 16 + hexDigitValue(text[pos]).?;
            digits += 1;
            if (digits > 4) return false;
        }
        if (digits == 0) return false;
        if (pos < text.len and text[pos] == '.') {
            if (idx > 6) return false;
            var rest = text[start..];
            var parts: [4]u32 = .{ 0, 0, 0, 0 };
            var pn: usize = 0;
            while (true) {
                var j: usize = 0;
                while (j < rest.len and rest[j] != '.') j += 1;
                const part = rest[0..j];
                if (part.len == 0 or part.len > 3 or pn >= 4) return false;
                var v: u32 = 0;
                for (part) |ch| {
                    if (!isDigit(ch)) return false;
                    v = v * 10 + (ch - '0');
                }
                if (v > 255) return false;
                parts[pn] = v;
                pn += 1;
                if (j >= rest.len) break;
                rest = rest[j + 1 ..];
            }
            if (pn != 4) return false;
            groups[idx] = @intCast((parts[0] << 8) | parts[1]);
            groups[idx + 1] = @intCast((parts[2] << 8) | parts[3]);
            idx += 2;
            pos = text.len;
            break;
        }
        groups[idx] = @intCast(value);
        idx += 1;
        if (pos >= text.len) break;
        if (text[pos] != ':') return false;
        if (pos + 1 < text.len and text[pos + 1] == ':') {
            if (compress != null) return false;
            compress = idx;
            pos += 2;
            if (pos == text.len) break;
        } else {
            pos += 1;
            if (pos == text.len) return false;
        }
    }
    if (compress) |cpos| {
        if (idx >= 8) return false;
        const tail = idx - cpos;
        var k: usize = 0;
        while (k < tail) : (k += 1) {
            groups[8 - tail + k] = groups[cpos + k];
        }
        var z = cpos;
        while (z < 8 - tail) : (z += 1) groups[z] = 0;
    } else if (idx != 8) return false;
    return true;
}
fn canonicalIpv6(arena: ?*abi.Arena, text: []const u8) ?[*:0]u8 {
    var groups: [8]u16 = undefined;
    if (!parseIpv6(text, &groups)) return null;
    var best_start: ?usize = null;
    var best_len: usize = 0;
    var i: usize = 0;
    while (i < 8) {
        if (groups[i] == 0) {
            var j = i;
            while (j < 8 and groups[j] == 0) j += 1;
            if (j - i > best_len) {
                best_len = j - i;
                best_start = i;
            }
            i = j;
        } else i += 1;
    }
    if (best_len < 2) best_start = null;
    var buf: [48]u8 = undefined;
    var w: usize = 0;
    i = 0;
    while (i < 8) {
        if (best_start != null and i == best_start.?) {
            if (w == 0 or buf[w - 1] != ':') {
                buf[w] = ':';
                w += 1;
            }
            buf[w] = ':';
            w += 1;
            i += best_len;
            if (i >= 8) break;
            continue;
        }
        if (w > 0 and buf[w - 1] != ':') {
            buf[w] = ':';
            w += 1;
        }
        const written = c.snprintf(@ptrCast(&buf[w]), buf.len - w, "%x", @as(c_uint, groups[i]));
        if (written <= 0) return null;
        w += @intCast(written);
        i += 1;
    }
    if (w == 0) {
        buf[0] = ':';
        buf[1] = ':';
        w = 2;
    }
    return dupRange(arena, buf[0..w]);
}
fn validUtf8(text: []const u8) bool {
    var i: usize = 0;
    while (i < text.len) {
        const b0 = text[i];
        if (b0 < 0x80) {
            if (b0 < 0x20 or b0 == 0x7f) return false;
            i += 1;
            continue;
        }
        var cp: u32 = 0;
        var extra: usize = 0;
        if (b0 >= 0xc2 and b0 <= 0xdf) {
            cp = b0 & 0x1f;
            extra = 1;
        } else if (b0 >= 0xe0 and b0 <= 0xef) {
            cp = b0 & 0x0f;
            extra = 2;
        } else if (b0 >= 0xf0 and b0 <= 0xf4) {
            cp = b0 & 0x07;
            extra = 3;
        } else return false;
        if (i + extra >= text.len) return false;
        var j: usize = 1;
        while (j <= extra) : (j += 1) {
            const bx = text[i + j];
            if (bx < 0x80 or bx > 0xbf) return false;
            cp = (cp << 6) | (bx & 0x3f);
        }
        if (extra == 2 and cp < 0x800) return false;
        if (extra == 3 and cp < 0x10000) return false;
        if (cp > 0x10ffff or (cp >= 0xd800 and cp <= 0xdfff)) return false;
        if (cp < 0x20 or (cp >= 0x7f and cp <= 0x9f)) return false;
        i += extra + 1;
    }
    return true;
}
fn idnaDisallowedCp(cp: u32) bool {
    if (cp < 0xa0 or cp == 0xad or cp == 0x34f or cp == 0x61c or cp == 0x115f or cp == 0x1160) return true;
    if (cp == 0x17b4 or cp == 0x17b5 or (cp >= 0x180b and cp <= 0x180e) or cp == 0x200b or cp == 0x200e or cp == 0x200f) return true;
    if (cp >= 0x202a and cp <= 0x202e) return true;
    if (cp >= 0x2060 and cp <= 0x2064) return true;
    if (cp >= 0x2066 and cp <= 0x206f) return true;
    if (cp == 0x3164 or cp == 0xfeff or cp == 0xffa0) return true;
    if (cp >= 0xfdd0 and cp <= 0xfdef) return true;
    if (cp >= 0xfff0 and cp <= 0xfffd) return true;
    if (cp >= 0xe000 and cp <= 0xf8ff) return true;
    if (cp >= 0x1bca0 and cp <= 0x1bcaf) return true;
    if (cp >= 0x1d173 and cp <= 0x1d182) return true;
    if (cp == 0xe0001 or (cp >= 0xe0020 and cp <= 0xe007f)) return true;
    if (cp >= 0xf0000 and cp <= 0xffffd) return true;
    if (cp >= 0x100000 and cp <= 0x10fffd) return true;
    if ((cp & 0xfffe) == 0xfffe) return true;
    if (cp >= 0x2190 and cp <= 0x2bff) return true;
    if (cp >= 0x1f000) return true;
    if (cp >= 0xfe00 and cp <= 0xfe0f) return true;
    if (cp >= 0x2000 and cp <= 0x200a) return true;
    if (cp >= 0x2010 and cp <= 0x2027 and cp != 0x2019) return true;
    if (cp >= 0x2030 and cp <= 0x205e) return true;
    if (cp >= 0x3000 and cp <= 0x3004) return true;
    if (cp >= 0x3008 and cp <= 0x3029) return true;
    if (cp >= 0x3030 and cp <= 0x303f and cp != 0x3031 and cp != 0x3032 and cp != 0x3033 and cp != 0x3034 and cp != 0x3035) return true;
    if (cp == 0x00a0 or cp == 0x00a1 or cp == 0x00a6 or cp == 0x00a9 or cp == 0x00ab or cp == 0x00ae or cp == 0x00b0 or cp == 0x00b1 or cp == 0x00b6 or cp == 0x00bb or cp == 0x00bf) return true;
    return false;
}
fn idnaIgnoredCp(cp: u32) bool {
    return cp == 0x00ad or cp == 0x034f or (cp >= 0x180b and cp <= 0x180d) or cp == 0x200b or cp == 0x2060 or cp == 0xfeff;
}
fn idnaViramaCp(cp: u32) bool {
    return cp == 0x094d or cp == 0x09cd or cp == 0x0a4d or cp == 0x0acd or cp == 0x0b4d or cp == 0x0bcd or cp == 0x0c4d or cp == 0x0ccd or cp == 0x0d4d or cp == 0x0dca or cp == 0x17d1 or cp == 0x17d3 or cp == 0x1b45 or cp == 0xa98b or cp == 0xa9c0 or cp == 0xeb48 or cp == 0xeb49;
}
fn idnaCombiningCp(cp: u32) bool {
    if (cp >= 0x300 and cp <= 0x36f) return true;
    if (cp >= 0x483 and cp <= 0x489) return true;
    if (cp >= 0x591 and cp <= 0x5bd) return true;
    if (cp == 0x5bf or (cp >= 0x5c1 and cp <= 0x5c2) or (cp >= 0x5c4 and cp <= 0x5c7)) return true;
    if (cp >= 0x610 and cp <= 0x61a) return true;
    if (cp >= 0x64b and cp <= 0x65f) return true;
    if (cp == 0x670 or (cp >= 0x6d6 and cp <= 0x6dc) or (cp >= 0x6df and cp <= 0x6e4)) return true;
    if (cp >= 0x6e7 and cp <= 0x6e8) return true;
    if (cp >= 0x6ea and cp <= 0x6ed) return true;
    if (cp >= 0x711 and cp <= 0x71a) return true;
    if (cp >= 0x74d and cp <= 0x7b1) return true;
    if (cp >= 0x7eb and cp <= 0x7f3) return true;
    if (cp >= 0x816 and cp <= 0x819) return true;
    if (cp >= 0x81b and cp <= 0x823) return true;
    if (cp >= 0x825 and cp <= 0x827) return true;
    if (cp >= 0x829 and cp <= 0x82d) return true;
    if (cp >= 0x859 and cp <= 0x85b) return true;
    if (cp >= 0x8d4 and cp <= 0x902) return true;
    if (cp == 0x93a or cp == 0x93c or (cp >= 0x941 and cp <= 0x948) or (cp >= 0x94d and cp <= 0x94d)) return true;
    if (cp >= 0x951 and cp <= 0x957) return true;
    if (cp >= 0x962 and cp <= 0x963) return true;
    if (cp >= 0x1ab0 and cp <= 0x1aff) return true;
    if (cp >= 0x1dc0 and cp <= 0x1dff) return true;
    if (cp == 0x93b or (cp >= 0x93e and cp <= 0x940) or (cp >= 0x949 and cp <= 0x94c) or (cp >= 0x94e and cp <= 0x94f)) return true;
    if ((cp >= 0x981 and cp <= 0x983) or cp == 0x9bc or (cp >= 0x9be and cp <= 0x9c4) or (cp >= 0x9c7 and cp <= 0x9c8) or (cp >= 0x9cb and cp <= 0x9cd) or cp == 0x9d7) return true;
    if ((cp >= 0xa01 and cp <= 0xa03) or cp == 0xa3c or (cp >= 0xa3e and cp <= 0xa42) or (cp >= 0xa47 and cp <= 0xa48) or (cp >= 0xa4b and cp <= 0xa4d) or cp == 0xa51 or (cp >= 0xa70 and cp <= 0xa71) or cp == 0xa75) return true;
    if ((cp >= 0xa81 and cp <= 0xa83) or cp == 0xabc or (cp >= 0xabe and cp <= 0xac5) or (cp >= 0xac7 and cp <= 0xac9) or (cp >= 0xacb and cp <= 0xacd) or (cp >= 0xae2 and cp <= 0xae3)) return true;
    if ((cp >= 0xb01 and cp <= 0xb03) or cp == 0xb3c or (cp >= 0xb3e and cp <= 0xb44) or (cp >= 0xb47 and cp <= 0xb48) or (cp >= 0xb4b and cp <= 0xb4d) or (cp >= 0xb55 and cp <= 0xb57) or (cp >= 0xb62 and cp <= 0xb63)) return true;
    if ((cp >= 0xbc6 and cp <= 0xbc8) or (cp >= 0xbca and cp <= 0xbcd) or cp == 0xbd7) return true;
    if ((cp >= 0xc3e and cp <= 0xc44) or (cp >= 0xc46 and cp <= 0xc48) or (cp >= 0xc4a and cp <= 0xc4d) or (cp >= 0xc55 and cp <= 0xc56)) return true;
    if ((cp >= 0xcc6 and cp <= 0xcc8) or (cp >= 0xcca and cp <= 0xccd) or (cp >= 0xcd5 and cp <= 0xcd6)) return true;
    if ((cp >= 0xd3e and cp <= 0xd44) or (cp >= 0xd46 and cp <= 0xd48) or (cp >= 0xd4a and cp <= 0xd4d) or cp == 0xd57) return true;
    if ((cp >= 0xdcf and cp <= 0xdd4) or cp == 0xdd6 or (cp >= 0xdd8 and cp <= 0xddf) or (cp >= 0xdf2 and cp <= 0xdf3)) return true;
    if ((cp >= 0xeb1 and cp <= 0xeb9) or (cp >= 0xebb and cp <= 0xebc) or (cp >= 0xec8 and cp <= 0xecd)) return true;
    if ((cp >= 0xf71 and cp <= 0xf7e) or (cp >= 0xf80 and cp <= 0xf84) or (cp >= 0xf86 and cp <= 0xf87) or (cp >= 0xf8d and cp <= 0xf97) or (cp >= 0xf99 and cp <= 0xfb7) or cp == 0xfb9) return true;
    if ((cp >= 0x102b and cp <= 0x103e) or (cp >= 0x1056 and cp <= 0x1059) or (cp >= 0x105e and cp <= 0x1060) or (cp >= 0x1062 and cp <= 0x1064) or (cp >= 0x1067 and cp <= 0x106d) or cp == 0x1071 or (cp >= 0x1075 and cp <= 0x1082) or (cp >= 0x1085 and cp <= 0x1086) or cp == 0x108d or cp == 0x109d) return true;
    if (cp >= 0x20d0 and cp <= 0x20ff) return true;
    if (cp >= 0xfe00 and cp <= 0xfe0f) return true;
    if (cp >= 0xfe20 and cp <= 0xfe2f) return true;
    return false;
}
fn punyDigit(ch: u8) ?u32 {
    if (ch >= 'a' and ch <= 'z') return ch - 'a';
    if (ch >= 'A' and ch <= 'Z') return ch - 'A';
    if (ch >= '0' and ch <= '9') return ch - '0' + 26;
    return null;
}
fn decodePunycodeLabel(label: []const u8, out: *[64]u32) ?usize {
    const body = label[4..];
    if (body.len < 2 or body.len > 59) return null;
    var last_delim: ?usize = null;
    for (body, 0..) |ch, i| {
        if (ch == '-') last_delim = i;
    }
    var out_len: usize = 0;
    var pos: usize = 0;
    if (last_delim) |d| {
        if (d == 0 or d + 1 >= body.len) return null;
        for (body[0..d]) |ch| {
            if (!isAlpha(ch) and !isDigit(ch) and ch != '-' and ch != '_') return null;
            if (out_len >= out.len) return null;
            out[out_len] = lowerByte(ch);
            out_len += 1;
        }
        pos = d + 1;
    }
    var n: u64 = 128;
    var idx: u64 = 0;
    var bias: u64 = 72;
    var saw_non_ascii = false;
    while (pos < body.len) {
        const old_idx = idx;
        var w: u64 = 1;
        var k: u64 = 36;
        while (true) {
            if (pos >= body.len) return null;
            const digit = punyDigit(body[pos]) orelse return null;
            pos += 1;
            if (digit > (0xffffffff - idx) / w) return null;
            idx += digit * w;
            const t: u64 = if (k <= bias) 1 else if (k >= bias + 26) 26 else k - bias;
            if (digit < t) break;
            if (w > 0xffffffff / (36 - t)) return null;
            w *= 36 - t;
            k += 36;
            if (k > 36 * 64) return null;
        }
        const out_plus: u64 = out_len + 1;
        const delta = idx - old_idx;
        bias = blk: {
            var d2 = if (old_idx == 0) delta / 700 else delta / 2;
            d2 += d2 / out_plus;
            var kk: u64 = 0;
            while (d2 > 455) {
                d2 /= 35;
                kk += 36;
            }
            break :blk kk + (36 * d2) / (d2 + 38);
        };
        if (delta / out_plus > 0x10ffff) return null;
        n += delta / out_plus;
        if (n > 0x10ffff or (n >= 0xd800 and n <= 0xdfff) or n < 0x80) return null;
        if (idnaDisallowedCp(@intCast(n))) return null;
        idx = delta % out_plus;
        if (out_len >= out.len) return null;
        var shift = out_len;
        while (shift > idx) : (shift -= 1) out[shift] = out[shift - 1];
        out[@intCast(idx)] = @intCast(n);
        out_len += 1;
        idx += 1;
        saw_non_ascii = true;
    }
    if (!saw_non_ascii or out_len == 0) return null;
    if (out[0] == '-' or out[out_len - 1] == '-') return null;
    if (idnaCombiningCp(out[0])) return null;
    return out_len;
}
fn validPunycodeLabel(label: []const u8) bool {
    var cps: [64]u32 = undefined;
    return decodePunycodeLabel(label, &cps) != null;
}
fn canonicalPunycodeLabel(label: []const u8) bool {
    var cps: [64]u32 = undefined;
    const ncp = decodePunycodeLabel(label, &cps) orelse return false;
    var utf8: [256]u8 = undefined;
    var w: usize = 0;
    for (cps[0..ncp]) |cp| {
        if (cp < 0x80) {
            utf8[w] = @intCast(cp);
            w += 1;
        } else if (cp < 0x800) {
            utf8[w] = @intCast(0xc0 | (cp >> 6));
            utf8[w + 1] = @intCast(0x80 | (cp & 0x3f));
            w += 2;
        } else if (cp < 0x10000) {
            utf8[w] = @intCast(0xe0 | (cp >> 12));
            utf8[w + 1] = @intCast(0x80 | ((cp >> 6) & 0x3f));
            utf8[w + 2] = @intCast(0x80 | (cp & 0x3f));
            w += 3;
        } else {
            utf8[w] = @intCast(0xf0 | (cp >> 18));
            utf8[w + 1] = @intCast(0x80 | ((cp >> 12) & 0x3f));
            utf8[w + 2] = @intCast(0x80 | ((cp >> 6) & 0x3f));
            utf8[w + 3] = @intCast(0x80 | (cp & 0x3f));
            w += 4;
        }
    }
    var enc: [64]u8 = undefined;
    var enc_len: usize = 0;
    if (encodeDomainLabel(utf8[0..w], &enc, &enc_len) != .ok) return false;
    if (enc_len != label.len) return false;
    for (enc[0..enc_len], 0..) |ch, i| {
        if (ch != lowerByte(label[i])) return false;
    }
    return true;
}
fn validateDomainLabels(host: []const u8) bool {
    if (host.len == 0 or host.len > 254) return false;
    var body = host;
    if (body[body.len - 1] == '.') body = body[0 .. body.len - 1];
    if (body.len == 0 or body.len > 253) return false;
    var start: usize = 0;
    while (true) {
        var end = start;
        while (end < body.len and body[end] != '.') end += 1;
        const label = body[start..end];
        if (label.len == 0 or label.len > 63) return false;
        if (label[0] == '-' or label[label.len - 1] == '-') return false;
        for (label) |ch| {
            if (!isAlpha(ch) and !isDigit(ch) and ch != '-' and ch != '_' and ch < 0x80) return false;
        }
        if (label.len >= 4 and lowerByte(label[0]) == 'x' and lowerByte(label[1]) == 'n' and label[2] == '-' and label[3] == '-') {
            if (label.len < 6) return false;
            for (label[4..]) |ch| {
                if (!isAlpha(ch) and !isDigit(ch) and ch != '-') return false;
            }
            if (label[label.len - 1] == '-') return false;
            if (!canonicalPunycodeLabel(label)) return false;
        }
        if (end >= body.len) break;
        start = end + 1;
    }
    return true;
}
fn validateAsciiDomainLabels(host: []const u8) bool {
    for (host) |ch| {
        if (ch >= 0x80) return false;
        if (ch >= 'A' and ch <= 'Z') return false;
    }
    return validateDomainLabels(host);
}
fn hostHasXnLabel(host: []const u8) bool {
    var start: usize = 0;
    while (start < host.len) {
        var end = start;
        while (end < host.len and host[end] != '.') end += 1;
        const label = host[start..end];
        if (label.len >= 4 and lowerByte(label[0]) == 'x' and lowerByte(label[1]) == 'n' and label[2] == '-' and label[3] == '-') return true;
        if (end >= host.len) break;
        start = end + 1;
    }
    return false;
}
fn opaquePctForbidden(byte: u8) bool {
    return byte <= 0x20 or byte == 0x7f or byte == '%' or byte == '"' or byte == '#' or byte == '/' or byte == ':' or byte == '<' or byte == '>' or byte == '?' or byte == '@' or byte == '[' or byte == '\\' or byte == ']' or byte == '^' or byte == '`' or byte == '{' or byte == '|' or byte == '}';
}
fn dupOpaqueHost(arena: ?*abi.Arena, host: []const u8) ?[*:0]u8 {
    var need: usize = 0;
    var hi: usize = 0;
    while (hi < host.len) {
        const ch = host[hi];
        if (ch == '%' and hi + 2 < host.len and hexDigitValue(host[hi + 1]) != null and hexDigitValue(host[hi + 2]) != null) {
            const byte: u8 = (hexDigitValue(host[hi + 1]).? << 4) | hexDigitValue(host[hi + 2]).?;
            need += if (opaquePctForbidden(byte)) 5 else 3;
            hi += 3;
        } else {
            need += if (ch == '%' or ch >= 0x7f or ch == '"' or ch == '`' or ch == '{' or ch == '}') 3 else 1;
            hi += 1;
        }
    }
    const raw = if_arena_alloc(arena, need + 1, 1) orelse return null;
    const out: [*]u8 = @ptrCast(raw);
    const hex = "0123456789ABCDEF";
    var w: usize = 0;
    var ri: usize = 0;
    while (ri < host.len) : (ri += 1) {
        const ch = host[ri];
        if (ch == '%' and ri + 2 < host.len and hexDigitValue(host[ri + 1]) != null and hexDigitValue(host[ri + 2]) != null) {
            const byte: u8 = (hexDigitValue(host[ri + 1]).? << 4) | hexDigitValue(host[ri + 2]).?;
            if (opaquePctForbidden(byte)) {
                out[w] = '%';
                out[w + 1] = '2';
                out[w + 2] = '5';
                out[w + 3] = hex[hexDigitValue(host[ri + 1]).?];
                out[w + 4] = hex[hexDigitValue(host[ri + 2]).?];
                w += 5;
            } else {
                out[w] = '%';
                out[w + 1] = hex[hexDigitValue(host[ri + 1]).?];
                out[w + 2] = hex[hexDigitValue(host[ri + 2]).?];
                w += 3;
            }
            ri += 2;
        } else if (ch == '%' or ch >= 0x7f or ch == '"' or ch == '`' or ch == '{' or ch == '}') {
            out[w] = '%';
            out[w + 1] = hex[ch >> 4];
            out[w + 2] = hex[ch & 15];
            w += 3;
        } else {
            out[w] = lowerByte(ch);
            w += 1;
        }
    }
    out[w] = 0;
    return @ptrCast(out);
}

fn foldCp(cp: u32) u32 {
    if (cp >= 'A' and cp <= 'Z') return cp + 32;
    if (cp >= 0xff21 and cp <= 0xff3a) return cp - 0xff21 + 'a';
    if (cp >= 0xff41 and cp <= 0xff5a) return cp - 0xff41 + 'a';
    if (cp >= 0xff10 and cp <= 0xff19) return cp - 0xff10 + '0';
    if (cp >= 0xc0 and cp <= 0xde and cp != 0xd7) return cp + 32;
    if (cp >= 0x391 and cp <= 0x3a1) return cp + 32;
    if (cp >= 0x3a3 and cp <= 0x3ab) return cp + 32;
    if (cp >= 0x410 and cp <= 0x42f) return cp + 32;
    if (cp >= 0x400 and cp <= 0x40f) return cp + 0x50;
    if (cp >= 0x100 and cp <= 0x12e and cp % 2 == 0) return cp + 1;
    if (cp >= 0x132 and cp <= 0x137 and cp % 2 == 0) return cp + 1;
    if (cp >= 0x139 and cp <= 0x148 and cp % 2 == 1) return cp + 1;
    if (cp >= 0x14a and cp <= 0x176 and cp % 2 == 0) return cp + 1;
    if (cp == 0x178) return 0xff;
    if (cp >= 0x179 and cp <= 0x17d and cp % 2 == 1) return cp + 1;
    if (cp == 0x17f) return 's';
    if (cp >= 0x1a0 and cp <= 0x1a5 and cp % 2 == 0) return cp + 1;
    if (cp >= 0x1af and cp <= 0x1b0 and cp % 2 == 1) return cp + 1;
    if (cp >= 0x1b3 and cp <= 0x1b6 and cp % 2 == 1) return cp + 1;
    if (cp >= 0x1c4 and cp <= 0x1cc) return cp + (3 - (cp - 0x1c4) % 3) - 1;
    if (cp >= 0x1de and cp <= 0x1ef and cp % 2 == 0) return cp + 1;
    if (cp == 0x1e9e) return 0xdf;
    if (cp >= 0x386 and cp <= 0x38a) {
        const greek = [_]u32{ 0x3ac, 0, 0x3ad, 0x3ae, 0x3af, 0 };
        const mapped = greek[cp - 0x386];
        if (mapped != 0) return mapped;
    }
    if (cp == 0x38c) return 0x3cc;
    if (cp >= 0x38e and cp <= 0x38f) return cp + 0x3f;
    if (cp >= 0x460 and cp <= 0x481 and cp % 2 == 0) return cp + 1;
    if (cp >= 0x48a and cp <= 0x4bf and cp % 2 == 0) return cp + 1;
    if (cp >= 0x4c1 and cp <= 0x4ce and cp % 2 == 1) return cp + 1;
    if (cp >= 0x212a) {
        if (cp == 0x212a) return 'k';
        if (cp == 0x212b) return 0xe5;
    }
    if (cp >= 0x531 and cp <= 0x556) return cp + 0x30;
    if (cp >= 0x13a0 and cp <= 0x13f4) return cp - 0x13a0 + 0xab70;
    if (cp >= 0x10400 and cp <= 0x10427) return cp + 0x28;
    if (cp >= 0x104b0 and cp <= 0x104d3) return cp + 0x28;
    if (cp >= 0x1e00 and cp <= 0x1e94 and cp % 2 == 0) return cp + 1;
    if (cp >= 0x1ea0 and cp <= 0x1ef8 and cp % 2 == 0) return cp + 1;
    if (cp >= 0x4d0 and cp <= 0x4fe and cp % 2 == 0) return cp + 1;
    if (cp >= 0x1f08 and cp <= 0x1f0f) return cp - 8;
    if (cp >= 0x1f18 and cp <= 0x1f1d) return cp - 8;
    if (cp >= 0x1f28 and cp <= 0x1f2f) return cp - 8;
    if (cp >= 0x1f38 and cp <= 0x1f3f) return cp - 8;
    if (cp >= 0x1f48 and cp <= 0x1f4d) return cp - 8;
    if (cp >= 0x1f68 and cp <= 0x1f6f) return cp - 8;
    if (cp >= 0x1f88 and cp <= 0x1f8f) return cp - 8;
    if (cp >= 0x1f98 and cp <= 0x1f9f) return cp - 8;
    if (cp >= 0x1fa8 and cp <= 0x1faf) return cp - 8;
    if (cp == 0x1fbc) return 0x1fb3;
    if (cp == 0x1fcc) return 0x1fc3;
    if (cp == 0x1ffc) return 0x1ff3;
    if (cp >= 0xa640 and cp <= 0xa66c and cp % 2 == 0) return cp + 1;
    if (cp >= 0xa680 and cp <= 0xa69a and cp % 2 == 0) return cp + 1;
    if (cp >= 0x2c60 and cp <= 0x2c76 and cp % 2 == 0) return cp + 1;
    if (cp >= 0x1c90 and cp <= 0x1cba) return cp - 0xbc0;
    if (cp >= 0x118a0 and cp <= 0x118bf) return cp + 0x20;
    if (cp >= 0x16e40 and cp <= 0x16e5f) return cp + 0x20;
    if (cp >= 0x1e900 and cp <= 0x1e921) return cp + 0x22;
    if (cp >= 0x10c80 and cp <= 0x10cb2) return cp + 0x40;
    return cp;
}
fn composeLatin(base_cp: u32, mark: u32) u32 {
    const lower = foldCp(base_cp);
    const up: u32 = if (base_cp >= 'A' and base_cp <= 'Z') 32 else 0;
    const composed: u32 = switch (lower) {
        'a' => switch (mark) {
            0x300 => 0xe0,
            0x301 => 0xe1,
            0x302 => 0xe2,
            0x303 => 0xe3,
            0x308 => 0xe4,
            0x30a => 0xe5,
            else => 0,
        },
        'e' => switch (mark) {
            0x300 => 0xe8,
            0x301 => 0xe9,
            0x302 => 0xea,
            0x308 => 0xeb,
            else => 0,
        },
        'i' => switch (mark) {
            0x300 => 0xec,
            0x301 => 0xed,
            0x302 => 0xee,
            0x308 => 0xef,
            else => 0,
        },
        'o' => switch (mark) {
            0x300 => 0xf2,
            0x301 => 0xf3,
            0x302 => 0xf4,
            0x303 => 0xf5,
            0x308 => 0xf6,
            else => 0,
        },
        'u' => switch (mark) {
            0x300 => 0xf9,
            0x301 => 0xfa,
            0x302 => 0xfb,
            0x308 => 0xfc,
            else => 0,
        },
        'y' => switch (mark) {
            0x301 => 0xfd,
            0x308 => 0xff,
            else => 0,
        },
        'n' => if (mark == 0x303) 0xf1 else 0,
        'c' => if (mark == 0x327) 0xe7 else 0,
        else => 0,
    };
    if (composed == 0) return 0;
    if (up != 0) {
        if (composed == 0xff) return 0x178;
        return composed - 32;
    }
    return composed;
}
fn punyAdapt(delta_in: u64, numpoints: u64, first: bool) u64 {
    var delta = if (first) delta_in / 700 else delta_in / 2;
    delta += delta / numpoints;
    var k: u64 = 0;
    while (delta > 455) {
        delta /= 35;
        k += 36;
    }
    return k + (36 * delta) / (delta + 38);
}
const PunyEncodeResult = enum { ok, passthrough, invalid };
fn appendFoldedCp(cps: *[64]u32, ncp: *usize, cp: u32) bool {
    if (cp >= 0x300 and cp <= 0x327 and ncp.* > 0) {
        const composed = composeLatin(cps[ncp.* - 1], cp);
        if (composed != 0) {
            cps[ncp.* - 1] = composed;
            return true;
        }
    }
    if (ncp.* >= cps.len) return false;
    cps[ncp.*] = foldCp(cp);
    ncp.* += 1;
    return true;
}
fn idnaRtlCp(cp: u32) bool {
    if (cp >= 0x590 and cp <= 0x5ff) return true;
    if (cp >= 0x600 and cp <= 0x6ff) return true;
    if (cp >= 0x700 and cp <= 0x74f) return true;
    if (cp >= 0x750 and cp <= 0x77f) return true;
    if (cp >= 0x780 and cp <= 0x7bf) return true;
    if (cp >= 0x7c0 and cp <= 0x7ff) return true;
    if (cp >= 0x800 and cp <= 0x83f) return true;
    if (cp >= 0x840 and cp <= 0x85f) return true;
    if (cp >= 0x8a0 and cp <= 0x8ff) return true;
    if (cp >= 0xfb1d and cp <= 0xfdff) return true;
    if (cp >= 0xfe70 and cp <= 0xfeff) return true;
    if (cp >= 0x10800 and cp <= 0x10fff) return true;
    if (cp >= 0x1e800 and cp <= 0x1efff) return true;
    return false;
}
fn idnaDigitCp(cp: u32) bool {
    if (cp >= '0' and cp <= '9') return true;
    if (cp >= 0x660 and cp <= 0x669) return true;
    if (cp >= 0x6f0 and cp <= 0x6f9) return true;
    if (cp >= 0x7c0 and cp <= 0x7c9) return true;
    if (cp >= 0x966 and cp <= 0x96f) return true;
    if (cp >= 0x9e6 and cp <= 0x9ef) return true;
    if (cp >= 0xa66 and cp <= 0xa6f) return true;
    if (cp >= 0xae6 and cp <= 0xaef) return true;
    if (cp >= 0xb66 and cp <= 0xb6f) return true;
    if (cp >= 0xbe6 and cp <= 0xbef) return true;
    if (cp >= 0xc66 and cp <= 0xc6f) return true;
    if (cp >= 0xce6 and cp <= 0xcef) return true;
    if (cp >= 0xd66 and cp <= 0xd6f) return true;
    if (cp >= 0xde6 and cp <= 0xdef) return true;
    if (cp >= 0xe50 and cp <= 0xe59) return true;
    if (cp >= 0xed0 and cp <= 0xed9) return true;
    if (cp >= 0xf20 and cp <= 0xf29) return true;
    if (cp >= 0x1040 and cp <= 0x1049) return true;
    if (cp >= 0x1090 and cp <= 0x1099) return true;
    if (cp >= 0x17e0 and cp <= 0x17e9) return true;
    if (cp >= 0x1810 and cp <= 0x1819) return true;
    if (cp >= 0x1946 and cp <= 0x194f) return true;
    if (cp >= 0x19d0 and cp <= 0x19d9) return true;
    if (cp >= 0x1a80 and cp <= 0x1a89) return true;
    if (cp >= 0x1a90 and cp <= 0x1a99) return true;
    if (cp >= 0x1b50 and cp <= 0x1b59) return true;
    if (cp >= 0x1bb0 and cp <= 0x1bb9) return true;
    if (cp >= 0x1c40 and cp <= 0x1c49) return true;
    if (cp >= 0x1c50 and cp <= 0x1c59) return true;
    if (cp >= 0xa620 and cp <= 0xa629) return true;
    if (cp >= 0xa8d0 and cp <= 0xa8d9) return true;
    if (cp >= 0xa900 and cp <= 0xa909) return true;
    if (cp >= 0xa9d0 and cp <= 0xa9d9) return true;
    if (cp >= 0xa9f0 and cp <= 0xa9f9) return true;
    if (cp >= 0xaa50 and cp <= 0xaa59) return true;
    if (cp >= 0xabf0 and cp <= 0xabf9) return true;
    if (cp >= 0xff10 and cp <= 0xff19) return true;
    if (cp >= 0x104a0 and cp <= 0x104a9) return true;
    if (cp >= 0x10d30 and cp <= 0x10d39) return true;
    if (cp >= 0x11066 and cp <= 0x1106f) return true;
    if (cp >= 0x110f0 and cp <= 0x110f9) return true;
    if (cp >= 0x11136 and cp <= 0x1113f) return true;
    if (cp >= 0x111d0 and cp <= 0x111d9) return true;
    if (cp >= 0x112f0 and cp <= 0x112f9) return true;
    if (cp >= 0x11450 and cp <= 0x11459) return true;
    if (cp >= 0x114d0 and cp <= 0x114d9) return true;
    if (cp >= 0x11650 and cp <= 0x11659) return true;
    if (cp >= 0x116c0 and cp <= 0x116c9) return true;
    if (cp >= 0x11730 and cp <= 0x11739) return true;
    if (cp >= 0x118e0 and cp <= 0x118e9) return true;
    if (cp >= 0x11950 and cp <= 0x11959) return true;
    if (cp >= 0x11c50 and cp <= 0x11c59) return true;
    if (cp >= 0x11d50 and cp <= 0x11d59) return true;
    if (cp >= 0x11da0 and cp <= 0x11da9) return true;
    if (cp >= 0x11f50 and cp <= 0x11f59) return true;
    if (cp >= 0x16a60 and cp <= 0x16a69) return true;
    if (cp >= 0x16ac0 and cp <= 0x16ac9) return true;
    if (cp >= 0x16b50 and cp <= 0x16b59) return true;
    if (cp >= 0x1d7ce and cp <= 0x1d7ff) return true;
    if (cp >= 0x1e140 and cp <= 0x1e149) return true;
    if (cp >= 0x1e2f0 and cp <= 0x1e2f9) return true;
    return false;
}
fn idnaLtrLetterCp(cp: u32) bool {
    if (cp >= 'a' and cp <= 'z') return true;
    if (cp < 0x80) return false;
    if (idnaRtlCp(cp)) return false;
    if (idnaCombiningCp(cp)) return false;
    if (idnaDigitCp(cp)) return false;
    if (cp >= 0x2000 and cp <= 0x2fff) return false;
    if (cp >= 0x3000 and cp <= 0x303f) return false;
    if (cp >= 0xfe00 and cp <= 0xfe6f) return false;
    if (cp >= 0x1f000) return false;
    return true;
}
fn idnaBidiJoinerOk(cps: []const u32) bool {
    var has_rtl = false;
    var has_ltr = false;
    var has_en = false;
    var has_an = false;
    for (cps, 0..) |cp, i| {
        if (cp == 0x200c or cp == 0x200d) {
            if (i == 0 or i + 1 >= cps.len) return false;
            const prev = cps[i - 1];
            const next = cps[i + 1];
            if (prev < 0x80) return false;
            if (next < 0x80 and !(next >= '0' and next <= '9' and idnaRtlCp(prev) and !idnaDigitCp(prev))) return false;
            if (idnaCombiningCp(next)) return false;
            if (prev == 0x200c or prev == 0x200d or next == 0x200c or next == 0x200d) return false;
            continue;
        }
        if (cp >= 0x660 and cp <= 0x669) {
            has_an = true;
        } else if (idnaDigitCp(cp)) {
            has_en = true;
        } else if (idnaRtlCp(cp) and !idnaCombiningCp(cp)) {
            has_rtl = true;
        } else if (idnaLtrLetterCp(cp)) {
            has_ltr = true;
        }
    }
    if (has_rtl and has_ltr) return false;
    if (has_rtl and has_en and has_an) return false;
    if (has_rtl and cps.len > 0 and idnaDigitCp(cps[0])) return false;
    return true;
}
fn encodeDomainLabel(label: []const u8, out: []u8, out_len: *usize) PunyEncodeResult {
    var cps: [64]u32 = undefined;
    var ncp: usize = 0;
    var i: usize = 0;
    while (i < label.len) {
        const b0 = label[i];
        var cp: u32 = b0;
        var adv: usize = 1;
        if (b0 >= 0x80) {
            if (b0 >= 0xc2 and b0 <= 0xdf) {
                if (i + 1 >= label.len) return .invalid;
                if (label[i + 1] < 0x80 or label[i + 1] > 0xbf) return .invalid;
                cp = (@as(u32, b0 & 0x1f) << 6) | (label[i + 1] & 0x3f);
                adv = 2;
            } else if (b0 >= 0xe0 and b0 <= 0xef) {
                if (i + 2 >= label.len) return .invalid;
                if (label[i + 1] < 0x80 or label[i + 1] > 0xbf) return .invalid;
                if (label[i + 2] < 0x80 or label[i + 2] > 0xbf) return .invalid;
                cp = (@as(u32, b0 & 0x0f) << 12) | (@as(u32, label[i + 1] & 0x3f) << 6) | (label[i + 2] & 0x3f);
                if (cp < 0x800 or (cp >= 0xd800 and cp <= 0xdfff)) return .invalid;
                adv = 3;
            } else if (b0 >= 0xf0 and b0 <= 0xf4) {
                if (i + 3 >= label.len) return .invalid;
                if (label[i + 1] < 0x80 or label[i + 1] > 0xbf) return .invalid;
                if (label[i + 2] < 0x80 or label[i + 2] > 0xbf) return .invalid;
                if (label[i + 3] < 0x80 or label[i + 3] > 0xbf) return .invalid;
                cp = (@as(u32, b0 & 0x07) << 18) | (@as(u32, label[i + 1] & 0x3f) << 12) | (@as(u32, label[i + 2] & 0x3f) << 6) | (label[i + 3] & 0x3f);
                if (cp < 0x10000 or cp > 0x10ffff) return .invalid;
                adv = 4;
            } else return .invalid;
        }
        i += adv;
        if (cp == 0x130) {
            if (!appendFoldedCp(&cps, &ncp, 'i')) return .invalid;
            if (!appendFoldedCp(&cps, &ncp, 0x307)) return .invalid;
            continue;
        }
        if (cp >= 0xfb00 and cp <= 0xfb06) {
            const lig = [_][]const u8{ "ff", "fi", "fl", "ffi", "ffl", "st", "st" };
            for (lig[cp - 0xfb00]) |ch| {
                if (!appendFoldedCp(&cps, &ncp, ch)) return .invalid;
            }
            continue;
        }
        if (idnaIgnoredCp(cp)) continue;
        if (!appendFoldedCp(&cps, &ncp, cp)) return .invalid;
    }
    if (ncp == 0) return .invalid;
    var has_non_ascii = false;
    var basic_count: usize = 0;
    var has_punct = false;
    for (cps[0..ncp]) |cp| {
        if (cp < 0x80) {
            const ch: u8 = @intCast(cp);
            if (isAlpha(ch) or isDigit(ch) or ch == '-' or ch == '_') {
                basic_count += 1;
            } else {
                has_punct = true;
            }
        } else {
            has_non_ascii = true;
            if (idnaDisallowedCp(cp)) return .invalid;
        }
    }
    if (has_punct) {
        if (has_non_ascii) return .invalid;
        return .passthrough;
    }
    if (cps[0] == '-' or cps[ncp - 1] == '-') return .invalid;
    if (ncp >= 4 and cps[2] == '-' and cps[3] == '-' and !(cps[0] == 'x' and cps[1] == 'n')) return .invalid;
    if (has_non_ascii) {
        for (cps[0..ncp], 0..) |cp, ci| {
            if (cp == '_') return .invalid;
            if (cp == 0x200d and (ci == 0 or !idnaViramaCp(cps[ci - 1]))) return .invalid;
            if (cp == 0x00b7 and (ci == 0 or ci + 1 >= ncp or cps[ci - 1] != 'l' or cps[ci + 1] != 'l')) return .invalid;
            if (cp == 0x0375 and (ci + 1 >= ncp or cps[ci + 1] < 0x370 or cps[ci + 1] > 0x3ff)) return .invalid;
            if ((cp == 0x05f3 or cp == 0x05f4) and (ci == 0 or cps[ci - 1] < 0x590 or cps[ci - 1] > 0x5ff)) return .invalid;
            if (cp == 0x30fb) {
                var has_japanese = false;
                for (cps[0..ncp]) |other| {
                    if ((other >= 0x3040 and other <= 0x30ff) or (other >= 0x4e00 and other <= 0x9fff) or (other >= 0x3400 and other <= 0x4dbf)) has_japanese = true;
                }
                if (!has_japanese) return .invalid;
            }
        }
        var has_an = false;
        var has_ext_an = false;
        for (cps[0..ncp]) |cp| {
            if (cp >= 0x660 and cp <= 0x669) has_an = true;
            if (cp >= 0x6f0 and cp <= 0x6f9) has_ext_an = true;
        }
        if (has_an and has_ext_an) return .invalid;
    }
    if (idnaCombiningCp(cps[0])) return .invalid;
    if (has_non_ascii and !idnaBidiJoinerOk(cps[0..ncp])) return .invalid;
    if (!has_non_ascii) {
        if (ncp > out.len) return .invalid;
        for (cps[0..ncp], 0..) |cp, j| out[j] = @intCast(cp);
        out_len.* = ncp;
        return .ok;
    }
    if (out.len < 63) return .invalid;
    var w: usize = 0;
    for ("xn--") |ch| {
        out[w] = ch;
        w += 1;
    }
    for (cps[0..ncp]) |cp| {
        if (cp < 0x80) {
            if (w >= 63) return .invalid;
            out[w] = @intCast(cp);
            w += 1;
        }
    }
    if (basic_count > 0) {
        if (w >= 63) return .invalid;
        out[w] = '-';
        w += 1;
    }
    var n: u64 = 128;
    var delta: u64 = 0;
    var bias: u64 = 72;
    var handled: usize = basic_count;
    while (handled < ncp) {
        var m: u64 = 0x110000;
        for (cps[0..ncp]) |cp| {
            if (cp >= n and cp < m) m = cp;
        }
        if (m == 0x110000) return .invalid;
        const inc = (m - n) * @as(u64, @intCast(handled + 1));
        if (inc > 0x7fffffff - delta) return .invalid;
        delta += inc;
        n = m;
        for (cps[0..ncp]) |cp| {
            if (cp < n) {
                delta += 1;
                if (delta > 0x7fffffff) return .invalid;
            } else if (cp == n) {
                var q = delta;
                var k: u64 = 36;
                while (true) {
                    const t: u64 = if (k <= bias) 1 else if (k >= bias + 26) 26 else k - bias;
                    if (q < t) break;
                    if (w >= 63) return .invalid;
                    const digit: u8 = @intCast(t + (q - t) % (36 - t));
                    out[w] = if (digit < 26) 'a' + digit else '0' + digit - 26;
                    w += 1;
                    q = (q - t) / (36 - t);
                    k += 36;
                }
                if (w >= 63) return .invalid;
                const digit: u8 = @intCast(q);
                out[w] = if (digit < 26) 'a' + digit else '0' + digit - 26;
                w += 1;
                bias = punyAdapt(delta, @intCast(handled + 1), handled == basic_count);
                delta = 0;
                handled += 1;
            }
        }
        delta += 1;
        n += 1;
    }
    out_len.* = w;
    return .ok;
}
fn encodeDomainHost(arena: ?*abi.Arena, host: []const u8) ?[*:0]u8 {
    var body = host;
    var trailing_dot = false;
    if (body.len > 0 and body[body.len - 1] == '.') {
        trailing_dot = true;
        body = body[0 .. body.len - 1];
    }
    const raw = if_arena_alloc(arena, 255, 1) orelse return null;
    const out: [*]u8 = @ptrCast(raw);
    var w: usize = 0;
    var start: usize = 0;
    while (true) {
        var end = start;
        while (end < body.len and body[end] != '.') end += 1;
        const label = body[start..end];
        var label_buf: [64]u8 = undefined;
        var label_len: usize = 0;
        switch (encodeDomainLabel(label, &label_buf, &label_len)) {
            .passthrough => {
                if (label.len > label_buf.len) return null;
                for (label, 0..) |ch, j| {
                    if (ch >= 0x80) return null;
                    label_buf[j] = lowerByte(ch);
                }
                label_len = label.len;
            },
            .invalid => return null,
            .ok => {},
        }
        if (w > 0) {
            if (w >= 253) return null;
            out[w] = '.';
            w += 1;
        }
        if (label_len > 253 - w) return null;
        _ = c.memcpy(out + w, &label_buf, label_len);
        w += label_len;
        if (end >= body.len) break;
        start = end + 1;
    }
    if (trailing_dot) {
        if (w >= 254) return null;
        out[w] = '.';
        w += 1;
    }
    out[w] = 0;
    if (!validateAsciiDomainLabels(out[0..w])) return null;
    return @ptrCast(out);
}
fn canonicalHost(arena: ?*abi.Arena, host: []const u8, special: bool) ?[*:0]u8 {
    if (special) {
        if (host.len == 0) return null;
        const raw = if_arena_alloc(arena, host.len + 1, 1) orelse return null;
        const decoded_buf: [*]u8 = @ptrCast(raw);
        var w: usize = 0;
        var i: usize = 0;
        while (i < host.len) {
            var ch = host[i];
            if (ch == '%') {
                if (i + 2 >= host.len) return null;
                const hi = hexDigitValue(host[i + 1]) orelse return null;
                const lo = hexDigitValue(host[i + 2]) orelse return null;
                ch = (hi << 4) | lo;
                if (ch == '%') return null;
                i += 3;
            } else {
                i += 1;
            }
            if (hostForbidden(ch)) return null;
            decoded_buf[w] = lowerByte(ch);
            w += 1;
        }
        decoded_buf[w] = 0;
        {
            var r: usize = 0;
            var w2: usize = 0;
            while (r < w) {
                if (r + 2 < w and ((decoded_buf[r] == 0xe3 and decoded_buf[r + 1] == 0x80 and decoded_buf[r + 2] == 0x82) or (decoded_buf[r] == 0xef and decoded_buf[r + 1] == 0xbc and decoded_buf[r + 2] == 0x8e) or (decoded_buf[r] == 0xef and decoded_buf[r + 1] == 0xbd and decoded_buf[r + 2] == 0xa1))) {
                    decoded_buf[w2] = '.';
                    w2 += 1;
                    r += 3;
                } else {
                    decoded_buf[w2] = decoded_buf[r];
                    w2 += 1;
                    r += 1;
                }
            }
            w = w2;
            decoded_buf[w] = 0;
        }
        const decoded = decoded_buf[0..w];
        if (hostLooksIpv4(decoded)) return canonicalIpv4(arena, decoded);
        if (!validateDomainLabels(decoded)) return null;
        var has_non_ascii = false;
        for (decoded) |ch| {
            if (ch >= 0x80) has_non_ascii = true;
        }
        if (has_non_ascii and !validUtf8(decoded)) return null;
        if (has_non_ascii or hostHasXnLabel(decoded)) {
            if (idna_to_ascii_fn) |f| {
                if (@intFromPtr(f) != 0) {
                    var out_buf: abi.Buf = .{ .data = null, .len = 0, .cap = 0 };
                    defer c.free(@ptrCast(out_buf.data));
                    if (f(@ptrCast(decoded_buf), &out_buf) != abi.OK) return null;
                    const od = out_buf.data orelse return null;
                    if (out_buf.len == 0) return null;
                    for (od[0..out_buf.len]) |*ch| ch.* = lowerByte(ch.*);
                    if (!validateAsciiDomainLabels(od[0..out_buf.len])) return null;
                    return dupRange(arena, od[0..out_buf.len]);
                }
            }
            if (has_non_ascii) {
                return encodeDomainHost(arena, decoded);
            }
        }
        return @ptrCast(decoded_buf);
    }
    return dupOpaqueHost(arena, host);
}

export fn if_url_parse(arena: ?*abi.Arena, input: ?[*:0]const u8, out: ?*abi.Url) callconv(.c) c_int {
    if (arena == null) return abi.ERR_INVALID;
    const inputp = input orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    o.* = .{
        .scheme = null,
        .username = null,
        .password = null,
        .host = null,
        .port = -1,
        .path = null,
        .query = null,
        .fragment = null,
        .has_authority = false,
    };
    const total = abi.boundedLen(inputp, 8 * 1024 * 1024) orelse return abi.ERR_INVALID;
    const raw = if_arena_alloc(arena, total + 1, 1) orelse return abi.ERR_OOM;
    const clean: [*]u8 = @ptrCast(raw);
    var clen: usize = 0;
    for (inputp[0..total]) |ch| {
        if (ch == '\t' or ch == '\n' or ch == '\r') continue;
        clean[clen] = ch;
        clen += 1;
    }
    var start: usize = 0;
    while (start < clen and clean[start] <= 0x20) start += 1;
    var end: usize = clen;
    while (end > start and clean[end - 1] <= 0x20) end -= 1;
    const s = clean[start..end];
    const n = s.len;
    var cur: usize = 0;
    var scheme_end: ?usize = null;
    if (cur < n and isSchemeChar(s[cur], true)) {
        var p = cur + 1;
        while (p < n and isSchemeChar(s[p], false)) p += 1;
        if (p < n and s[p] == ':') scheme_end = p;
    }
    var special = false;
    var is_file = false;
    if (scheme_end) |se| {
        special = urlIsSpecialScheme(s[cur..se]);
        is_file = abi.eqCiSlice(s[cur..se], "file");
        o.scheme = dupLower(arena, s[cur..se]) orelse return abi.ERR_OOM;
        cur = se + 1;
    }
    var frag: ?usize = null;
    for (cur..n) |i| {
        if (s[i] == '#') {
            frag = i;
            break;
        }
    }
    const main_end = if (frag) |f| f else n;
    var query: ?usize = null;
    for (cur..main_end) |i| {
        if (s[i] == '?') {
            query = i;
            break;
        }
    }
    const path_end = if (query) |q| q else main_end;
    if (special) {
        for (cur..path_end) |i| {
            if (s[i] == '\\') s[i] = '/';
        }
    }
    if (frag) |f| {
        o.fragment = dupEncoded(arena, s[f + 1 .. n], .fragment) orelse return abi.ERR_OOM;
    }
    if (query) |q| {
        o.query = dupEncoded(arena, s[q + 1 .. main_end], .query) orelse return abi.ERR_OOM;
    }
    const has_slashes = cur + 1 < path_end and s[cur] == '/' and s[cur + 1] == '/';
    if (has_slashes or (special and scheme_end != null)) {
        o.has_authority = true;
        var auth_start = cur;
        if (special and scheme_end != null) {
            if (is_file and has_slashes) {
                auth_start = cur + 2;
            } else {
                while (auth_start < path_end and s[auth_start] == '/') auth_start += 1;
            }
            if (is_file and !has_slashes) {
                o.host = dupRange(arena, "") orelse return abi.ERR_OOM;
                const rest = s[cur..path_end];
                if (rest.len == 0 or rest[0] != '/') {
                    const joined = if_arena_alloc(arena, rest.len + 2, 1) orelse return abi.ERR_OOM;
                    const jp: [*]u8 = @ptrCast(joined);
                    jp[0] = '/';
                    _ = c.memcpy(jp + 1, rest.ptr, rest.len);
                    jp[rest.len + 1] = 0;
                    o.path = @ptrCast(jp);
                } else {
                    o.path = dupEncoded(arena, rest, .path) orelse return abi.ERR_OOM;
                }
                return abi.OK;
            }
        } else {
            auth_start = cur + 2;
        }
        var auth_end = auth_start;
        while (auth_end < path_end and s[auth_end] != '/') auth_end += 1;
        var host_start = auth_start;
        var at: ?usize = null;
        for (auth_start..auth_end) |i| {
            if (s[i] == '@') at = i;
        }
        if (at) |at_pos| {
            var colon: ?usize = null;
            for (auth_start..at_pos) |i| {
                if (s[i] == ':') {
                    colon = i;
                    break;
                }
            }
            if (colon) |colon_pos| {
                o.username = dupEncoded(arena, s[auth_start..colon_pos], .userinfo) orelse return abi.ERR_OOM;
                o.password = dupEncoded(arena, s[colon_pos + 1 .. at_pos], .userinfo) orelse return abi.ERR_OOM;
            } else {
                o.username = dupEncoded(arena, s[auth_start..at_pos], .userinfo) orelse return abi.ERR_OOM;
            }
            host_start = at_pos + 1;
        }
        var port_colon: ?usize = null;
        var file_drive: ?u8 = null;
        if (host_start < auth_end and s[host_start] == '[') {
            var close: ?usize = null;
            for (host_start..auth_end) |i| {
                if (s[i] == ']') {
                    close = i;
                    break;
                }
            }
            const close_pos = close orelse return abi.ERR_PARSE;
            o.host = canonicalIpv6(arena, s[host_start + 1 .. close_pos]) orelse return abi.ERR_PARSE;
            if (close_pos + 1 < auth_end) {
                if (s[close_pos + 1] != ':') return abi.ERR_PARSE;
                port_colon = close_pos + 1;
            }
        } else {
            for (host_start..auth_end) |i| {
                if (s[i] == ':') {
                    port_colon = i;
                    break;
                }
            }
            const host_end = if (port_colon) |pc| pc else auth_end;
            const host_slice = s[host_start..host_end];
            if (is_file and (host_slice.len == 0 or abi.eqCiSlice(host_slice, "localhost"))) {
                o.host = dupRange(arena, "") orelse return abi.ERR_OOM;
            } else if (is_file and host_slice.len == 1 and isAlpha(host_slice[0]) and port_colon != null) {
                file_drive = lowerByte(host_slice[0]);
                o.host = dupRange(arena, "") orelse return abi.ERR_OOM;
            } else if (special) {
                o.host = canonicalHost(arena, host_slice, true) orelse return abi.ERR_PARSE;
            } else {
                for (host_slice) |ch| {
                    if (hostForbidden(ch)) return abi.ERR_PARSE;
                }
                o.host = canonicalHost(arena, host_slice, false) orelse return abi.ERR_OOM;
            }
        }
        if (port_colon) |pc| {
            const ps = pc + 1;
            if (ps < auth_end) {
                if (is_file) return abi.ERR_PARSE;
                var port: i64 = 0;
                for (ps..auth_end) |i| {
                    if (!isDigit(s[i])) return abi.ERR_PARSE;
                    port = port * 10 + @as(i64, s[i] - '0');
                    if (port > 65535) return abi.ERR_PARSE;
                }
                o.port = @intCast(port);
            }
        }
        if (file_drive) |drive| {
            const rest = s[auth_end..path_end];
            const joined_raw = if_arena_alloc(arena, rest.len + 4, 1) orelse return abi.ERR_OOM;
            const joined: [*]u8 = @ptrCast(joined_raw);
            joined[0] = '/';
            joined[1] = drive;
            joined[2] = ':';
            _ = c.memcpy(joined + 3, rest.ptr, rest.len);
            joined[rest.len + 3] = 0;
            o.path = dupEncoded(arena, joined[0 .. rest.len + 3], .path) orelse return abi.ERR_OOM;
        } else {
            o.path = dupEncoded(arena, s[auth_end..path_end], .path) orelse return abi.ERR_OOM;
        }
    } else {
        o.path = dupEncoded(arena, s[cur..path_end], .path) orelse return abi.ERR_OOM;
    }
    return abi.OK;
}

fn urlPartValid(text: []const u8, comptime kind: enum { scheme, userinfo, host, path, query, fragment }) bool {
    if (kind == .scheme) {
        if (text.len == 0) return false;
        const first = text[0];
        if (!((first >= 'a' and first <= 'z') or (first >= 'A' and first <= 'Z'))) return false;
    }
    for (text) |ch| {
        if (ch <= 0x20 or ch == 0x7f) return false;
        switch (kind) {
            .scheme => if (!((ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z') or (ch >= '0' and ch <= '9') or ch == '+' or ch == '-' or ch == '.')) return false,
            .userinfo => if (ch == '/' or ch == '?' or ch == '#' or ch == '@' or ch == '[' or ch == ']' or ch == '\\') return false,
            .host => if (ch == '/' or ch == '?' or ch == '#' or ch == '@' or ch == '[' or ch == ']' or ch == '\\') return false,
            .path => if (ch == '?' or ch == '#') return false,
            .query => if (ch == '#') return false,
            .fragment => {},
        }
    }
    return true;
}
fn appendHost(ctx: BufCtx, out: ?*abi.Buf, host_in: ?[*:0]const u8) c_int {
    const host = host_in orelse return abi.OK;
    const host_len = abi.boundedLen(host, 8 * 1024 * 1024) orelse return abi.ERR_INVALID;
    if (!urlPartValid(host[0..host_len], .host)) return abi.ERR_INVALID;
    var ipv6 = false;
    for (host[0..host_len]) |ch| {
        if (ch == ':') ipv6 = true;
    }
    var rc: c_int = abi.OK;
    if (ipv6) rc = ctxAppendChar(ctx, out, '[');
    if (rc == abi.OK) rc = ctxAppendStr(ctx, out, host);
    if (rc == abi.OK and ipv6) rc = ctxAppendChar(ctx, out, ']');
    return rc;
}

export fn if_url_serialize(u_in: ?*const abi.Url, out: ?*abi.Buf) callconv(.c) c_int {
    return if_url_serialize_ex(u_in, out, null, 0, 0, 0);
}

export fn if_url_serialize_ex(u_in: ?*const abi.Url, out: ?*abi.Buf, mem: ?*anyopaque, category: c_int, tab: u32, origin: u32) callconv(.c) c_int {
    const ctx = BufCtx{ .mem = mem, .category = category, .tab = tab, .origin = origin };
    const saved_len: usize = if (out) |o| o.len else 0;
    const rc = urlSerializeCtx(ctx, u_in, out);
    if (rc != abi.OK) bufRollback(out, saved_len);
    return rc;
}

fn urlSerializeCtx(ctx: BufCtx, u_in: ?*const abi.Url, out: ?*abi.Buf) c_int {
    const u = u_in orelse return abi.ERR_INVALID;
    if (out == null) return abi.ERR_INVALID;
    if (u.port > 65535) return abi.ERR_INVALID;
    if (!u.has_authority and (u.username != null or u.password != null or u.port >= 0)) return abi.ERR_INVALID;
    if (u.password != null and u.username == null) return abi.ERR_INVALID;
    if (u.has_authority) {
        const host_empty = if (u.host) |h| h[0] == 0 else true;
        const user_nonempty = if (u.username) |name| name[0] != 0 else false;
        if (host_empty and (u.scheme == null or schemeIsSpecial(u.scheme) or user_nonempty or u.password != null or u.port >= 0)) return abi.ERR_INVALID;
    }
    if (u.scheme) |scheme| {
        const scheme_len = abi.boundedLen(scheme, 256) orelse return abi.ERR_INVALID;
        if (!urlPartValid(scheme[0..scheme_len], .scheme)) return abi.ERR_INVALID;
    }
    if (u.username) |username| {
        const user_len = abi.boundedLen(username, 8 * 1024 * 1024) orelse return abi.ERR_INVALID;
        if (!urlPartValid(username[0..user_len], .userinfo)) return abi.ERR_INVALID;
        for (username[0..user_len]) |ch| if (ch == ':') return abi.ERR_INVALID;
    }
    if (u.password) |password| {
        const pass_len = abi.boundedLen(password, 8 * 1024 * 1024) orelse return abi.ERR_INVALID;
        if (!urlPartValid(password[0..pass_len], .userinfo)) return abi.ERR_INVALID;
    }
    if (u.path) |path_text| {
        const path_len = abi.boundedLen(path_text, 64 * 1024 * 1024) orelse return abi.ERR_INVALID;
        if (!urlPartValid(path_text[0..path_len], .path)) return abi.ERR_INVALID;
    }
    if (u.query) |query_text| {
        const query_len = abi.boundedLen(query_text, 64 * 1024 * 1024) orelse return abi.ERR_INVALID;
        if (!urlPartValid(query_text[0..query_len], .query)) return abi.ERR_INVALID;
    }
    if (u.fragment) |fragment_text| {
        const fragment_len = abi.boundedLen(fragment_text, 64 * 1024 * 1024) orelse return abi.ERR_INVALID;
        if (!urlPartValid(fragment_text[0..fragment_len], .fragment)) return abi.ERR_INVALID;
    }
    var rc: c_int = abi.OK;
    if (u.scheme) |scheme| {
        rc = ctxAppendStr(ctx, out, scheme);
        if (rc == abi.OK) rc = ctxAppendChar(ctx, out, ':');
        if (rc != abi.OK) return rc;
    }
    if (u.has_authority) {
        rc = ctxAppendStr(ctx, out, "/");
        if (rc == abi.OK) rc = ctxAppendChar(ctx, out, '/');
        if (rc != abi.OK) return rc;
        if (u.username) |username| {
            const empty_user = username[0] == 0 and (u.password == null or u.password.?[0] == 0);
            if (!empty_user) {
            rc = ctxAppendStr(ctx, out, username);
            if (rc == abi.OK) {
                if (u.password) |password| {
                    rc = ctxAppendChar(ctx, out, ':');
                    if (rc == abi.OK) rc = ctxAppendStr(ctx, out, password);
                }
            }
            if (rc == abi.OK) rc = ctxAppendChar(ctx, out, '@');
            if (rc != abi.OK) return rc;
            }
        }
        rc = appendHost(ctx, out, u.host);
        if (rc != abi.OK) return rc;
        if (u.port >= 0 and u.port != if_url_default_port(u.scheme)) {
            rc = if_buf_appendf_ex(out, ctx.mem, ctx.category, ctx.tab, ctx.origin, ":%d", u.port);
            if (rc != abi.OK) return rc;
        }
    }
    var path: [*:0]const u8 = if (u.path) |p| p else "";
    if (u.has_authority and path[0] == 0) path = "/";
    rc = ctxAppendStr(ctx, out, path);
    if (rc != abi.OK) return rc;
    if (u.query) |query| {
        rc = ctxAppendChar(ctx, out, '?');
        if (rc == abi.OK) rc = ctxAppendStr(ctx, out, query);
        if (rc != abi.OK) return rc;
    }
    if (u.fragment) |fragment| {
        rc = ctxAppendChar(ctx, out, '#');
        if (rc == abi.OK) rc = ctxAppendStr(ctx, out, fragment);
        if (rc != abi.OK) return rc;
    }
    return abi.OK;
}

fn startsWithLit(rest: []const u8, lit: []const u8) bool {
    if (rest.len < lit.len) return false;
    return c.memcmp(rest.ptr, lit.ptr, lit.len) == 0;
}

fn bufPopSegment(out: *abi.Buf) void {
    if (out.len == 0) return;
    const data = out.data orelse return;
    var cut = out.len;
    while (cut > 0 and data[cut - 1] != '/') cut -= 1;
    if (cut > 0) cut -= 1;
    out.len = cut;
    data[out.len] = 0;
}


fn isDotSegment(seg: []const u8) bool {
    return abi.eqCiSlice(seg, ".") or abi.eqCiSlice(seg, "%2e");
}
fn isDotDotSegment(seg: []const u8) bool {
    return abi.eqCiSlice(seg, "..") or abi.eqCiSlice(seg, ".%2e") or abi.eqCiSlice(seg, "%2e.") or abi.eqCiSlice(seg, "%2e%2e");
}
fn removeDotSegments(arena: ?*abi.Arena, path: ?[*:0]const u8) ?[*:0]u8 {
    const ctx = bufCtxOfArena(arena);
    var out_buf: abi.Buf = .{ .data = null, .len = 0, .cap = 0 };
    if_buf_init(&out_buf);
    defer if_buf_free_ex(&out_buf, ctx.mem);
    const path_str: [*:0]const u8 = if (path) |p| p else "";
    const text = path_str[0..c.strlen(path_str)];
    if (text.len == 0) return dupRange(arena, "");
    const absolute = text[0] == '/';
    var pos: usize = if (absolute) 1 else 0;
    var trailing_slash = false;
    while (true) {
        var seg_end = pos;
        while (seg_end < text.len and text[seg_end] != '/') seg_end += 1;
        const seg = text[pos..seg_end];
        const last = seg_end >= text.len;
        if (isDotDotSegment(seg)) {
            bufPopSegment(&out_buf);
            trailing_slash = true;
        } else if (isDotSegment(seg)) {
            trailing_slash = true;
        } else if (seg.len == 0) {
            trailing_slash = true;
        } else {
            if (absolute or out_buf.len > 0) {
                if (ctxAppendChar(ctx, &out_buf, '/') != abi.OK) return null;
            }
            if (ctxAppend(ctx, &out_buf, @ptrCast(seg.ptr), seg.len) != abi.OK) return null;
            trailing_slash = false;
        }
        if (last) break;
        pos = seg_end + 1;
        if (pos > text.len) break;
        if (pos == text.len) {
            trailing_slash = true;
            break;
        }
    }
    if (absolute and out_buf.len == 0) {
        if (ctxAppendChar(ctx, &out_buf, '/') != abi.OK) return null;
    } else if (trailing_slash and out_buf.len > 0) {
        const d = out_buf.data orelse return null;
        if (d[out_buf.len - 1] != '/') {
            if (ctxAppendChar(ctx, &out_buf, '/') != abi.OK) return null;
        }
    }
    const result_slice: []const u8 = if (out_buf.data) |d| d[0..out_buf.len] else "";
    return dupRange(arena, result_slice);
}

fn mergePaths(arena: ?*abi.Arena, base: *const abi.Url, rel_path: ?[*:0]const u8) ?[*:0]u8 {
    const ctx = bufCtxOfArena(arena);
    var b: abi.Buf = .{ .data = null, .len = 0, .cap = 0 };
    if_buf_init(&b);
    defer if_buf_free_ex(&b, ctx.mem);
    const base_path: [*:0]const u8 = if (base.path) |p| p else "";
    if (base.has_authority and base_path[0] == 0) {
        if (ctxAppendChar(ctx, &b, '/') != abi.OK) return null;
    } else {
        const n = c.strlen(base_path);
        var slash: ?usize = null;
        var i = n;
        while (i > 0) {
            i -= 1;
            if (base_path[i] == '/') {
                slash = i;
                break;
            }
        }
        if (slash) |slash_pos| {
            if (ctxAppend(ctx, &b, @ptrCast(base_path), slash_pos + 1) != abi.OK) return null;
        }
    }
    const rel_str: [*:0]const u8 = if (rel_path) |p| p else "";
    if (ctxAppendStr(ctx, &b, rel_str) != abi.OK) return null;
    const result_slice: []const u8 = if (b.data) |d| d[0..b.len] else "";
    return dupRange(arena, result_slice);
}

export fn if_url_resolve(arena: ?*abi.Arena, base: ?[*:0]const u8, rel: ?[*:0]const u8, out: ?*?[*:0]u8) callconv(.c) c_int {
    if (arena == null or base == null or rel == null) return abi.ERR_INVALID;
    const outp = out orelse return abi.ERR_INVALID;
    outp.* = null;
    var b: abi.Url = undefined;
    var r: abi.Url = undefined;
    var t: abi.Url = .{
        .scheme = null,
        .username = null,
        .password = null,
        .host = null,
        .port = -1,
        .path = null,
        .query = null,
        .fragment = null,
        .has_authority = false,
    };
    var rc = if_url_parse(arena, base, &b);
    if (rc != abi.OK) return rc;
    if (b.scheme == null) return abi.ERR_PARSE;
    rc = if_url_parse(arena, rel, &r);
    if (rc != abi.OK) return rc;
    t.fragment = r.fragment;
    if (r.scheme != null) {
        t = r;
        t.path = removeDotSegments(arena, r.path) orelse return abi.ERR_OOM;
    } else {
        t.scheme = b.scheme;
        if (r.has_authority) {
            t.has_authority = true;
            t.username = r.username;
            t.password = r.password;
            t.host = r.host;
            t.port = r.port;
            t.path = removeDotSegments(arena, r.path) orelse return abi.ERR_OOM;
            t.query = r.query;
        } else {
            t.has_authority = b.has_authority;
            t.username = b.username;
            t.password = b.password;
            t.host = b.host;
            t.port = b.port;
            const rel_path: [*:0]const u8 = if (r.path) |p| p else "";
            if (rel_path[0] == 0) {
                t.path = b.path;
                t.query = if (r.query) |q| q else b.query;
            } else if (rel_path[0] == '/') {
                t.path = removeDotSegments(arena, rel_path) orelse return abi.ERR_OOM;
                t.query = r.query;
            } else {
                const merged = mergePaths(arena, &b, rel_path) orelse return abi.ERR_OOM;
                t.path = removeDotSegments(arena, merged) orelse return abi.ERR_OOM;
                t.query = r.query;
            }
        }
    }
    const ctx = bufCtxOfArena(arena);
    var buf: abi.Buf = .{ .data = null, .len = 0, .cap = 0 };
    if_buf_init(&buf);
    defer if_buf_free_ex(&buf, ctx.mem);
    rc = if_url_serialize_ex(&t, &buf, ctx.mem, ctx.category, ctx.tab, ctx.origin);
    if (rc == abi.OK) {
        const slice: []const u8 = if (buf.data) |d| d[0..buf.len] else "";
        outp.* = dupRange(arena, slice);
        if (outp.* == null) rc = abi.ERR_OOM;
    }
    return rc;
}

export fn if_url_origin(arena: ?*abi.Arena, url: ?[*:0]const u8, out_origin: ?*?[*:0]u8) callconv(.c) c_int {
    if (arena == null or url == null) return abi.ERR_INVALID;
    const outp = out_origin orelse return abi.ERR_INVALID;
    outp.* = null;
    var u: abi.Url = undefined;
    var rc = if_url_parse(arena, url, &u);
    if (rc != abi.OK) return rc;
    const host_ok = if (u.host) |h| h[0] != 0 else false;
    if (!schemeIsSpecial(u.scheme) or !u.has_authority or !host_ok) {
        outp.* = if_arena_strdup(arena, "null");
        return if (outp.* != null) abi.OK else abi.ERR_OOM;
    }
    const port = if (u.port >= 0) u.port else if_url_default_port(u.scheme);
    const ctx = bufCtxOfArena(arena);
    var b: abi.Buf = .{ .data = null, .len = 0, .cap = 0 };
    if_buf_init(&b);
    defer if_buf_free_ex(&b, ctx.mem);
    rc = ctxAppendStr(ctx, &b, u.scheme);
    if (rc == abi.OK) rc = ctxAppendChar(ctx, &b, ':');
    if (rc == abi.OK) rc = ctxAppendChar(ctx, &b, '/');
    if (rc == abi.OK) rc = ctxAppendChar(ctx, &b, '/');
    if (rc == abi.OK) rc = appendHost(ctx, &b, u.host);
    if (rc == abi.OK and port != if_url_default_port(u.scheme)) rc = if_buf_appendf_ex(&b, ctx.mem, ctx.category, ctx.tab, ctx.origin, ":%d", port);
    if (rc == abi.OK) {
        const slice: []const u8 = if (b.data) |d| d[0..b.len] else "";
        outp.* = dupRange(arena, slice);
        if (outp.* == null) rc = abi.ERR_OOM;
    }
    return rc;
}

export fn if_url_same_origin(a: ?[*:0]const u8, b: ?[*:0]const u8) callconv(.c) bool {
    return if_url_same_origin_ex(a, b, null, 0, 0, 0);
}

export fn if_url_same_origin_ex(a: ?[*:0]const u8, b: ?[*:0]const u8, mem: ?*anyopaque, category: c_int, tab: u32, origin: u32) callconv(.c) bool {
    if (a == null or b == null) return false;
    const arena = if_arena_new_ex(4096, mem, category, tab, origin) orelse return false;
    defer if_arena_destroy(arena);
    var ua: abi.Url = undefined;
    var ub: abi.Url = undefined;
    if (if_url_parse(arena, a, &ua) != abi.OK) return false;
    if (if_url_parse(arena, b, &ub) != abi.OK) return false;
    if (!schemeIsSpecial(ua.scheme)) return false;
    const scheme_a = ua.scheme orelse return false;
    const scheme_b = ub.scheme orelse return false;
    if (c.strcmp(scheme_a, scheme_b) != 0) return false;
    const host_a = ua.host orelse return false;
    const host_b = ub.host orelse return false;
    if (host_a[0] == 0) return false;
    if (c.strcmp(host_a, host_b) != 0) return false;
    const pa = if (ua.port >= 0) ua.port else if_url_default_port(ua.scheme);
    const pb = if (ub.port >= 0) ub.port else if_url_default_port(ub.scheme);
    return pa == pb;
}
extern fn if_random_bytes(out: ?[*]u8, len: usize) c_int;
fn baseBufAppend(ctx: BufCtx, out: *abi.Buf, data: [*]const u8, n: usize) bool {
    return ctxAppend(ctx, out, data, n) == abi.OK;
}

fn bufInputAliases(out: *abi.Buf, input: ?[*]const u8, len: usize) bool {
    if (len == 0) return false;
    const data = out.data orelse return false;
    const src = input orelse return false;
    const base_addr = @intFromPtr(data);
    const src_addr = @intFromPtr(src);
    const buf_end = base_addr + out.len;
    const src_end = src_addr + len;
    if (buf_end < base_addr or src_end < src_addr) return true;
    return src_addr < buf_end and base_addr < src_end;
}
fn ctxReserve(ctx: BufCtx, out: *abi.Buf, extra: usize) bool {
    return bufReserveEx(out, ctx.mem, ctx.category, ctx.tab, ctx.origin, extra) == abi.OK;
}

fn percentEncodeCtx(ctx: BufCtx, input: ?[*]const u8, len: usize, component: bool, out: ?*abi.Buf) c_int {
    const o = out orelse return abi.ERR_INVALID;
    if (input == null and len != 0) return abi.ERR_INVALID;
    if (bufInputAliases(o, input, len)) {
        var tmp: abi.Buf = .{ .data = null, .len = 0, .cap = 0 };
        if_buf_init(&tmp);
        defer if_buf_free_ex(&tmp, ctx.mem);
        if (ctxAppend(ctx, &tmp, @ptrCast(input), len) != abi.OK) return abi.ERR_OOM;
        return percentEncodeCtx(ctx, tmp.data, tmp.len, component, out);
    }
    const data: []const u8 = if (input) |ptr| ptr[0..len] else "";
    var need: usize = 0;
    for (data) |ch| {
        const unreserved = (ch >= 'A' and ch <= 'Z') or (ch >= 'a' and ch <= 'z') or (ch >= '0' and ch <= '9') or ch == '-' or ch == '_' or ch == '.' or ch == '~';
        const sub_delim = ch == '!' or ch == '$' or ch == '&' or ch == '\'' or ch == '(' or ch == ')' or ch == '*' or ch == '+' or ch == ',' or ch == ';' or ch == '=';
        const keep = unreserved or (!component and (sub_delim or ch == ':' or ch == '@' or ch == '/' or ch == '?' or ch == '#' or ch == '[' or ch == ']'));
        need = abi.satAdd(need, if (keep) 1 else 3);
    }
    if (!ctxReserve(ctx, o, need)) return abi.ERR_OOM;
    const dst = o.data orelse return abi.ERR_OOM;
    const hex = "0123456789ABCDEF";
    var w = o.len;
    for (data) |ch| {
        const unreserved = (ch >= 'A' and ch <= 'Z') or (ch >= 'a' and ch <= 'z') or (ch >= '0' and ch <= '9') or ch == '-' or ch == '_' or ch == '.' or ch == '~';
        const sub_delim = ch == '!' or ch == '$' or ch == '&' or ch == '\'' or ch == '(' or ch == ')' or ch == '*' or ch == '+' or ch == ',' or ch == ';' or ch == '=';
        if (unreserved or (!component and (sub_delim or ch == ':' or ch == '@' or ch == '/' or ch == '?' or ch == '#' or ch == '[' or ch == ']'))) {
            dst[w] = ch;
            w += 1;
        } else {
            dst[w] = '%';
            dst[w + 1] = hex[ch >> 4];
            dst[w + 2] = hex[ch & 15];
            w += 3;
        }
    }
    o.len = w;
    dst[w] = 0;
    return abi.OK;
}

export fn if_percent_encode(input: ?[*]const u8, len: usize, component: bool, out: ?*abi.Buf) callconv(.c) c_int {
    return percentEncodeCtx(.{}, input, len, component, out);
}

export fn if_percent_encode_ex(input: ?[*]const u8, len: usize, component: bool, out: ?*abi.Buf, mem: ?*anyopaque, category: c_int, tab: u32, origin: u32) callconv(.c) c_int {
    return percentEncodeCtx(.{ .mem = mem, .category = category, .tab = tab, .origin = origin }, input, len, component, out);
}

fn hexDigitValue(ch: u8) ?u8 {
    if (ch >= '0' and ch <= '9') return ch - '0';
    if (ch >= 'a' and ch <= 'f') return ch - 'a' + 10;
    if (ch >= 'A' and ch <= 'F') return ch - 'A' + 10;
    return null;
}

fn percentDecodeCtx(ctx: BufCtx, input: ?[*]const u8, len: usize, plus_as_space: bool, out: ?*abi.Buf) c_int {
    const o = out orelse return abi.ERR_INVALID;
    if (input == null and len != 0) return abi.ERR_INVALID;
    if (bufInputAliases(o, input, len)) {
        var tmp: abi.Buf = .{ .data = null, .len = 0, .cap = 0 };
        if_buf_init(&tmp);
        defer if_buf_free_ex(&tmp, ctx.mem);
        if (ctxAppend(ctx, &tmp, @ptrCast(input), len) != abi.OK) return abi.ERR_OOM;
        return percentDecodeCtx(ctx, tmp.data, tmp.len, plus_as_space, out);
    }
    const data: []const u8 = if (input) |ptr| ptr[0..len] else "";
    if (!ctxReserve(ctx, o, data.len)) return abi.ERR_OOM;
    const dst = o.data orelse return abi.ERR_OOM;
    var w = o.len;
    var i: usize = 0;
    while (i < data.len) : (i += 1) {
        if (data[i] == '%' and i + 2 < data.len) {
            const hi = hexDigitValue(data[i + 1]);
            const lo = hexDigitValue(data[i + 2]);
            if (hi != null and lo != null) {
                dst[w] = (hi.? << 4) | lo.?;
                w += 1;
                i += 2;
                continue;
            }
        }
        dst[w] = if (plus_as_space and data[i] == '+') ' ' else data[i];
        w += 1;
    }
    o.len = w;
    dst[w] = 0;
    return abi.OK;
}

export fn if_percent_decode(input: ?[*]const u8, len: usize, plus_as_space: bool, out: ?*abi.Buf) callconv(.c) c_int {
    return percentDecodeCtx(.{}, input, len, plus_as_space, out);
}

export fn if_percent_decode_ex(input: ?[*]const u8, len: usize, plus_as_space: bool, out: ?*abi.Buf, mem: ?*anyopaque, category: c_int, tab: u32, origin: u32) callconv(.c) c_int {
    return percentDecodeCtx(.{ .mem = mem, .category = category, .tab = tab, .origin = origin }, input, len, plus_as_space, out);
}

fn base64EncodeCtx(ctx: BufCtx, input: ?[*]const u8, len: usize, url_safe: bool, padding: bool, out: ?*abi.Buf) c_int {
    const o = out orelse return abi.ERR_INVALID;
    if (input == null and len != 0) return abi.ERR_INVALID;
    if (bufInputAliases(o, input, len)) {
        var tmp: abi.Buf = .{ .data = null, .len = 0, .cap = 0 };
        if_buf_init(&tmp);
        defer if_buf_free_ex(&tmp, ctx.mem);
        if (ctxAppend(ctx, &tmp, @ptrCast(input), len) != abi.OK) return abi.ERR_OOM;
        return base64EncodeCtx(ctx, tmp.data, tmp.len, url_safe, padding, out);
    }
    const data: []const u8 = if (input) |ptr| ptr[0..len] else "";
    const groups = (data.len + 2) / 3;
    const need = abi.checkedMul(groups, 4) orelse return abi.ERR_OOM;
    if (!ctxReserve(ctx, o, need)) return abi.ERR_OOM;
    const dst = o.data orelse return abi.ERR_OOM;
    const alphabet: []const u8 = if (url_safe) "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_" else "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    var w = o.len;
    var i: usize = 0;
    while (i < data.len) : (i += 3) {
        const rem = data.len - i;
        const v: u32 = (@as(u32, data[i]) << 16) | (if (rem > 1) @as(u32, data[i + 1]) << 8 else 0) | (if (rem > 2) @as(u32, data[i + 2]) else 0);
        dst[w] = alphabet[(v >> 18) & 63];
        dst[w + 1] = alphabet[(v >> 12) & 63];
        const emit: usize = if (padding) 4 else if (rem == 1) 2 else if (rem == 2) 3 else 4;
        if (emit > 2) dst[w + 2] = if (rem > 1) alphabet[(v >> 6) & 63] else '=';
        if (emit > 3) dst[w + 3] = if (rem > 2) alphabet[v & 63] else '=';
        w += emit;
    }
    o.len = w;
    dst[w] = 0;
    return abi.OK;
}

export fn if_base64_encode(input: ?[*]const u8, len: usize, url_safe: bool, padding: bool, out: ?*abi.Buf) callconv(.c) c_int {
    return base64EncodeCtx(.{}, input, len, url_safe, padding, out);
}

export fn if_base64_encode_ex(input: ?[*]const u8, len: usize, url_safe: bool, padding: bool, out: ?*abi.Buf, mem: ?*anyopaque, category: c_int, tab: u32, origin: u32) callconv(.c) c_int {
    return base64EncodeCtx(.{ .mem = mem, .category = category, .tab = tab, .origin = origin }, input, len, url_safe, padding, out);
}

fn base64DecodeCtx(ctx: BufCtx, input: ?[*]const u8, len: usize, out: ?*abi.Buf) c_int {
    const o = out orelse return abi.ERR_INVALID;
    if (input == null and len != 0) return abi.ERR_INVALID;
    if (bufInputAliases(o, input, len)) {
        var tmp: abi.Buf = .{ .data = null, .len = 0, .cap = 0 };
        if_buf_init(&tmp);
        defer if_buf_free_ex(&tmp, ctx.mem);
        if (ctxAppend(ctx, &tmp, @ptrCast(input), len) != abi.OK) return abi.ERR_OOM;
        return base64DecodeCtx(ctx, tmp.data, tmp.len, out);
    }
    const saved_len = o.len;
    const data: []const u8 = if (input) |ptr| ptr[0..len] else "";
    if (!ctxReserve(ctx, o, data.len / 4 * 3 + 3)) return abi.ERR_OOM;
    const dst = o.data orelse return abi.ERR_OOM;
    var w = o.len;
    var vals: [4]u8 = undefined;
    var n: usize = 0;
    for (data) |ch| {
        if (ch == '=' or ch == ' ' or ch == '\n' or ch == '\r' or ch == '\t') continue;
        const value: ?u8 = if (ch >= 'A' and ch <= 'Z') ch - 'A' else if (ch >= 'a' and ch <= 'z') ch - 'a' + 26 else if (ch >= '0' and ch <= '9') ch - '0' + 52 else if (ch == '+' or ch == '-') 62 else if (ch == '/' or ch == '_') 63 else null;
        vals[n] = value orelse {
            bufRollback(o, saved_len);
            return abi.ERR_PARSE;
        };
        n += 1;
        if (n == 4) {
            dst[w] = (vals[0] << 2) | (vals[1] >> 4);
            dst[w + 1] = (vals[1] << 4) | (vals[2] >> 2);
            dst[w + 2] = (vals[2] << 6) | vals[3];
            w += 3;
            n = 0;
        }
    }
    if (n == 2) {
        dst[w] = (vals[0] << 2) | (vals[1] >> 4);
        w += 1;
    } else if (n == 3) {
        dst[w] = (vals[0] << 2) | (vals[1] >> 4);
        dst[w + 1] = (vals[1] << 4) | (vals[2] >> 2);
        w += 2;
    } else if (n == 1) {
        bufRollback(o, saved_len);
        return abi.ERR_PARSE;
    }
    o.len = w;
    dst[w] = 0;
    return abi.OK;
}

export fn if_base64_decode(input: ?[*]const u8, len: usize, out: ?*abi.Buf) callconv(.c) c_int {
    return base64DecodeCtx(.{}, input, len, out);
}

export fn if_base64_decode_ex(input: ?[*]const u8, len: usize, out: ?*abi.Buf, mem: ?*anyopaque, category: c_int, tab: u32, origin: u32) callconv(.c) c_int {
    return base64DecodeCtx(.{ .mem = mem, .category = category, .tab = tab, .origin = origin }, input, len, out);
}

const crc32_table: [256]u32 = blk: {
    @setEvalBranchQuota(10000);
    var t: [256]u32 = undefined;
    for (0..256) |i| {
        var crc: u32 = @intCast(i);
        for (0..8) |_| {
            crc = if (crc & 1 != 0) (crc >> 1) ^ 0xEDB88320 else crc >> 1;
        }
        t[i] = crc;
    }
    break :blk t;
};
export fn if_crc32(input: ?[*]const u8, len: usize, initial: u32) callconv(.c) u32 {
    const data: []const u8 = if (input) |p| p[0..len] else "";
    var crc: u32 = initial ^ 0xFFFFFFFF;
    for (data) |ch| {
        crc = crc32_table[(crc ^ ch) & 0xFF] ^ (crc >> 8);
    }
    return crc ^ 0xFFFFFFFF;
}
export fn if_uuid_generate(out: ?[*]u8, out_cap: usize) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    if (out_cap < 37) return abi.ERR_INVALID;
    _ = c.memset(o, 0, 37);
    var bytes: [16]u8 = undefined;
    if (if_random_bytes(&bytes, 16) != abi.OK) return abi.ERR_IO;
    bytes[6] = (bytes[6] & 0x0F) | 0x40;
    bytes[8] = (bytes[8] & 0x3F) | 0x80;
    const hex = "0123456789abcdef";
    var pos: usize = 0;
    for (bytes, 0..) |byte, i| {
        if (i == 4 or i == 6 or i == 8 or i == 10) {
            o[pos] = '-';
            pos += 1;
        }
        o[pos] = hex[byte >> 4];
        o[pos + 1] = hex[byte & 15];
        pos += 2;
    }
    o[pos] = 0;
    return abi.OK;
}
export fn if_uuid_parse(text: ?[*:0]const u8, out_bytes: ?[*]u8) callconv(.c) c_int {
    const input = text orelse return abi.ERR_INVALID;
    const o = out_bytes orelse return abi.ERR_INVALID;
    const slice = abi.sliceZCap(input, 64) orelse return abi.ERR_PARSE;
    if (slice.len != 36) return abi.ERR_PARSE;
    if (slice[8] != '-' or slice[13] != '-' or slice[18] != '-' or slice[23] != '-') return abi.ERR_PARSE;
    var parsed: [16]u8 = @splat(0);
    var byte_index: usize = 0;
    var i: usize = 0;
    while (i < slice.len) {
        if (slice[i] == '-') {
            i += 1;
            continue;
        }
        const hi = hexDigitValue(slice[i]) orelse return abi.ERR_PARSE;
        const lo = hexDigitValue(slice[i + 1]) orelse return abi.ERR_PARSE;
        parsed[byte_index] = (hi << 4) | lo;
        byte_index += 1;
        i += 2;
    }
    if (byte_index != 16) return abi.ERR_PARSE;
    _ = c.memcpy(o, &parsed, 16);
    return abi.OK;
}
fn semverPart(text: []const u8, index: usize) i64 {
    var pos: usize = 0;
    var part: usize = 0;
    while (pos < text.len) {
        var end = pos;
        while (end < text.len and text[end] != '.' and text[end] != '-' and text[end] != '+') end += 1;
        if (part == index) {
            var value: i64 = 0;
            var i = pos;
            while (i < end and text[i] >= '0' and text[i] <= '9') : (i += 1) {
                const digit: i64 = text[i] - '0';
                if (value > @divTrunc(9223372036854775807 - digit, 10)) {
                    value = 9223372036854775807;
                } else {
                    value = value * 10 + digit;
                }
            }
            return value;
        }
        part += 1;
        if (end >= text.len or text[end] != '.') break;
        pos = end + 1;
    }
    return 0;
}
fn semverPrerelease(text: []const u8) []const u8 {
    var i: usize = 0;
    while (i < text.len) : (i += 1) {
        if (text[i] == '-') {
            var end = i + 1;
            while (end < text.len and text[end] != '+') end += 1;
            return text[i + 1 .. end];
        }
        if (text[i] == '+') break;
    }
    return "";
}
fn semverIdentNumeric(ident: []const u8) bool {
    if (ident.len == 0) return false;
    for (ident) |ch| {
        if (!isDigit(ch)) return false;
    }
    return true;
}
fn semverCompareIdent(a: []const u8, b: []const u8) c_int {
    const a_num = semverIdentNumeric(a);
    const b_num = semverIdentNumeric(b);
    if (a_num and b_num) {
        var x = a;
        var y = b;
        while (x.len > 1 and x[0] == '0') x = x[1..];
        while (y.len > 1 and y[0] == '0') y = y[1..];
        if (x.len != y.len) return if (x.len < y.len) -1 else 1;
        const cmp = c.memcmp(x.ptr, y.ptr, x.len);
        if (cmp < 0) return -1;
        if (cmp > 0) return 1;
        return 0;
    }
    if (a_num) return -1;
    if (b_num) return 1;
    const min_len = @min(a.len, b.len);
    if (min_len > 0) {
        const cmp = c.memcmp(a.ptr, b.ptr, min_len);
        if (cmp < 0) return -1;
        if (cmp > 0) return 1;
    }
    if (a.len < b.len) return -1;
    if (a.len > b.len) return 1;
    return 0;
}
fn semverCompareSlice(a_text: []const u8, b_text: []const u8) c_int {
    var i: usize = 0;
    while (i < 3) : (i += 1) {
        const av = semverPart(a_text, i);
        const bv = semverPart(b_text, i);
        if (av < bv) return -1;
        if (av > bv) return 1;
    }
    const a_pre = semverPrerelease(a_text);
    const b_pre = semverPrerelease(b_text);
    if (a_pre.len == 0 and b_pre.len == 0) return 0;
    if (a_pre.len == 0) return 1;
    if (b_pre.len == 0) return -1;
    var a_pos: usize = 0;
    var b_pos: usize = 0;
    while (true) {
        var a_end = a_pos;
        while (a_end < a_pre.len and a_pre[a_end] != '.') a_end += 1;
        var b_end = b_pos;
        while (b_end < b_pre.len and b_pre[b_end] != '.') b_end += 1;
        const cmp = semverCompareIdent(a_pre[a_pos..a_end], b_pre[b_pos..b_end]);
        if (cmp != 0) return cmp;
        const a_done = a_end >= a_pre.len;
        const b_done = b_end >= b_pre.len;
        if (a_done and b_done) return 0;
        if (a_done) return -1;
        if (b_done) return 1;
        a_pos = a_end + 1;
        b_pos = b_end + 1;
    }
}
export fn if_semver_compare(a: ?[*:0]const u8, b: ?[*:0]const u8) callconv(.c) c_int {
    const a_text = if (a) |p| abi.sliceZCap(p, 4096) else null;
    const b_text = if (b) |p| abi.sliceZCap(p, 4096) else null;
    if (a_text == null and b_text == null) return 0;
    if (a_text == null) return -1;
    if (b_text == null) return 1;
    return semverCompareSlice(a_text.?, b_text.?);
}
fn semverSatisfiesOne(version_text: []const u8, range_text: []const u8) bool {
    if (range_text.len == 0 or (range_text.len == 1 and range_text[0] == '*')) return true;
    if (range_text[0] == '^') {
        const base = range_text[1..];
        if (base.len == 0) return false;
        if (semverCompareSlice(version_text, base) < 0) return false;
        const major = semverPart(base, 0);
        if (major > 0) return semverPart(version_text, 0) == major;
        const minor = semverPart(base, 1);
        if (minor > 0) return semverPart(version_text, 0) == 0 and semverPart(version_text, 1) == minor;
        return semverPart(version_text, 0) == 0 and semverPart(version_text, 1) == 0 and semverPart(version_text, 2) == semverPart(base, 2);
    }
    if (range_text[0] == '~') {
        const base = range_text[1..];
        if (base.len == 0) return false;
        if (semverPart(version_text, 0) != semverPart(base, 0)) return false;
        if (semverPart(version_text, 1) != semverPart(base, 1)) return false;
        return semverCompareSlice(version_text, base) >= 0;
    }
    if (range_text.len >= 2 and range_text[0] == '>' and range_text[1] == '=') {
        return semverCompareSlice(version_text, range_text[2..]) >= 0;
    }
    if (range_text.len >= 2 and range_text[0] == '<' and range_text[1] == '=') {
        return semverCompareSlice(version_text, range_text[2..]) <= 0;
    }
    if (range_text[0] == '>') {
        return semverCompareSlice(version_text, range_text[1..]) > 0;
    }
    if (range_text[0] == '<') {
        return semverCompareSlice(version_text, range_text[1..]) < 0;
    }
    if (range_text[0] == '=') {
        return semverCompareSlice(version_text, range_text[1..]) == 0;
    }
    return semverCompareSlice(version_text, range_text) == 0;
}
export fn if_semver_satisfies(version: ?[*:0]const u8, range: ?[*:0]const u8) callconv(.c) bool {
    const range_text = abi.sliceZCap(range orelse return false, 4096) orelse return false;
    const version_text = abi.sliceZCap(version orelse return false, 4096) orelse return false;
    var pos: usize = 0;
    var any = false;
    while (pos < range_text.len) {
        while (pos < range_text.len and (range_text[pos] == ' ' or range_text[pos] == '\t')) pos += 1;
        if (pos >= range_text.len) break;
        const start = pos;
        while (pos < range_text.len and range_text[pos] != ' ' and range_text[pos] != '\t') pos += 1;
        any = true;
        if (!semverSatisfiesOne(version_text, range_text[start..pos])) return false;
    }
    return any;
}
