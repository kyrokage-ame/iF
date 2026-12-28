const abi = @import("abi.zig");
const c = abi.c;

pub const FinalizerFn = *const fn (?*anyopaque, i64) callconv(.c) void;

pub const KIND_LEAF: u32 = 0;
pub const KIND_OBJECT: u32 = 1;
pub const KIND_ARRAY: u32 = 2;
pub const KIND_STRING: u32 = 3;
pub const KIND_ENV: u32 = 4;
pub const KIND_HOST: u32 = 5;
pub const KIND_FUNCTION: u32 = 6;
pub const KIND_PROMISE: u32 = 7;
pub const MAX_SLOTS: u32 = 65536;

extern fn if_mem_alloc_ex(mem: ?*anyopaque, size: usize, alignment: usize, category: c_int, tab: u32, origin: u32) ?*anyopaque;
extern fn if_mem_realloc_ex(mem: ?*anyopaque, ptr: ?*anyopaque, new_size: usize, alignment: usize, category: c_int, tab: u32, origin: u32) ?*anyopaque;
extern fn if_mem_free(mem: ?*anyopaque, ptr: ?*anyopaque) void;

const Obj = struct {
    link: union { forward: ?*Obj, next_old: ?*Obj } = .{ .forward = null },
    payload: i64 = 0,
    slot_count: u32 = 0,
    fin_index: u32 = 0xffffffff,
    kind: u8 = 0,
    age: u8 = 0,
    marked: bool = false,
    in_old: bool = false,
    in_remembered: bool = false,
    in_old_refs: bool = false,
};

const Weak = struct {
    heap: ?*Heap = null,
    target: ?*Obj = null,
    next_dead: ?*Weak = null,
    dead: bool = false,
    index: usize = 0,
};

const FinEntry = struct {
    obj: ?*Obj = null,
    fn_ptr: ?FinalizerFn = null,
    ud: ?*anyopaque = null,
};

const RootSetEntry = struct {
    slot: ?*?*Obj = null,
    index: usize = 0,
};
const Heap = struct {
    from: ?[*]u8 = null,
    to: ?[*]u8 = null,
    young_cap: usize = 0,
    young_used: usize = 0,
    young_count: usize = 0,
    promotion_age: u32 = 2,
    old_head: ?*Obj = null,
    old_count: usize = 0,
    old_bytes: usize = 0,
    roots: ?[*]*?*Obj = null,
    root_len: usize = 0,
    root_cap: usize = 0,
    root_set: ?[*]RootSetEntry = null,
    root_set_cap: usize = 0,
    root_set_tomb: usize = 0,
    old_refs: ?[*]*Obj = null,
    old_ref_len: usize = 0,
    old_ref_cap: usize = 0,
    collect_old_refs: bool = false,
    remembered: ?[*]*Obj = null,
    rem_len: usize = 0,
    rem_cap: usize = 0,
    weaks: ?[*]*Weak = null,
    weak_len: usize = 0,
    weak_cap: usize = 0,
    weak_young_len: usize = 0,
    finalizers: ?[*]FinEntry = null,
    fin_len: usize = 0,
    fin_cap: usize = 0,
    fin_young_len: usize = 0,
    promoted_scratch: ?[*]*Obj = null,
    promoted_scratch_cap: usize = 0,
    from_bitmap: ?[*]u8 = null,
    to_bitmap: ?[*]u8 = null,
    bitmap_cap_bytes: usize = 0,
    bitmap_broken: bool = false,
    old_set: ?[*]?*Obj = null,
    old_set_cap: usize = 0,
    old_set_len: usize = 0,
    old_set_tomb: usize = 0,
    old_set_broken: bool = false,
    broken_mark_fast: bool = false,
    old_addr_min: usize = 0,
    old_addr_end: usize = 0,
    broken_cache: [2048]?*Obj = undefined,
    broken_cache_active: bool = false,
    broken_cache_incomplete: bool = false,
    mark_stack: ?[*]*Obj = null,
    mark_len: usize = 0,
    mark_cap: usize = 0,
    marking: bool = false,
    in_gc: bool = false,
    mark_overflow: bool = false,
    overflow_active: bool = false,
    overflow_phase: u8 = 0,
    overflow_idx: usize = 0,
    overflow_old: ?*Obj = null,
    mark_resume_obj: ?*Obj = null,
    mark_resume_idx: usize = 0,
    alloc_count: usize = 0,
    failed_count: usize = 0,
    minor_count: usize = 0,
    major_count: usize = 0,
    copied_count: usize = 0,
    promoted_count: usize = 0,
    reclaimed_young_count: usize = 0,
    swept_count: usize = 0,
    finalized_count: usize = 0,
    weak_cleared_count: usize = 0,
    mark_steps: usize = 0,
    swept_bytes: usize = 0,
    reclaimed_young_bytes: usize = 0,
    mem: ?*anyopaque = null,
    mem_category: c_int = 2,
    mem_tab: u32 = 0,
    mem_origin: u32 = 0,
    limit: usize = 0,
    old_threshold: usize = 0,
    major_trigger: usize = 0,
    fail_at: usize = 0,
    fail_every: usize = 0,
    alloc_seq: usize = 0,
    fail_permille: u32 = 0,
    rng: u64 = 0x9e3779b97f4a7c15,
    injected_count: usize = 0,
    destroy_pending: bool = false,
    weak_dead_head: ?*Weak = null,
    rem_scan_all: bool = false,
    sweeping: bool = false,
    alloc_depth: usize = 0,
    bitmap_retry_seq: usize = 0,
    old_set_retry_seq: usize = 0,
    young_gen: u64 = 1,
    scan_hint_base: usize = 0,
    scan_hint_gen: u64 = 0,
    scan_hint_off: usize = 0,
};

fn heapOf(p: ?*anyopaque) ?*Heap {
    const q = p orelse return null;
    return @ptrCast(@alignCast(q));
}

fn objOf(p: ?*anyopaque) ?*Obj {
    const q = p orelse return null;
    return @ptrCast(@alignCast(q));
}

fn satSub(a: usize, b: usize) usize {
    return if (a >= b) a - b else 0;
}

fn shouldInjectGc(heap: *Heap) bool {
    heap.alloc_seq += 1;
    if (heap.fail_at != 0) {
        heap.fail_at -= 1;
        if (heap.fail_at == 0) {
            heap.injected_count += 1;
            return true;
        }
    }
    if (heap.fail_every != 0 and heap.alloc_seq % heap.fail_every == 0) {
        heap.injected_count += 1;
        return true;
    }
    if (heap.fail_permille != 0) {
        var x = heap.rng;
        x ^= x >> 12;
        x ^= x << 25;
        x ^= x >> 27;
        heap.rng = x;
        const r = (x *% 0x2545f4914f6cdd1d) >> 32;
        if (r % 1000 < heap.fail_permille) {
            heap.injected_count += 1;
            return true;
        }
    }
    return false;
}

fn heapAlloc(heap: *Heap, size: usize) ?*anyopaque {
    if (shouldInjectGc(heap)) return null;
    heap.alloc_depth += 1;
    defer heap.alloc_depth -= 1;
    if (heap.mem) |m| return if_mem_alloc_ex(m, size, 16, heap.mem_category, heap.mem_tab, heap.mem_origin);
    return c.malloc(size);
}

fn heapRealloc(heap: *Heap, ptr: ?*anyopaque, size: usize) ?*anyopaque {
    if (shouldInjectGc(heap)) return null;
    heap.alloc_depth += 1;
    defer heap.alloc_depth -= 1;
    if (heap.mem) |m| return if_mem_realloc_ex(m, ptr, size, 16, heap.mem_category, heap.mem_tab, heap.mem_origin);
    return c.realloc(ptr, size);
}

fn heapShrink(heap: *Heap, ptr: ?*anyopaque, size: usize) ?*anyopaque {
    if (heap.mem) |m| return if_mem_realloc_ex(m, ptr, size, 16, heap.mem_category, heap.mem_tab, heap.mem_origin);
    return c.realloc(ptr, size);
}

fn heapFree(heap: *Heap, ptr: ?*anyopaque) void {
    if (ptr == null) return;
    if (heap.mem) |m| {
        if_mem_free(m, ptr);
    } else {
        c.free(ptr);
    }
}

fn auxBytes(heap: *Heap) usize {
    var total: usize = @sizeOf(Heap);
    total = abi.satAdd(total, heap.root_cap *| @sizeOf(*?*Obj));
    total = abi.satAdd(total, heap.root_set_cap *| @sizeOf(RootSetEntry));
    total = abi.satAdd(total, heap.old_ref_cap *| @sizeOf(*Obj));
    total = abi.satAdd(total, heap.rem_cap *| @sizeOf(*Obj));
    total = abi.satAdd(total, heap.weak_cap *| @sizeOf(*Weak));
    total = abi.satAdd(total, heap.weak_len *| @sizeOf(Weak));
    total = abi.satAdd(total, heap.fin_cap *| @sizeOf(FinEntry));
    total = abi.satAdd(total, heap.mark_cap *| @sizeOf(*Obj));
    total = abi.satAdd(total, heap.promoted_scratch_cap *| @sizeOf(*Obj));
    total = abi.satAdd(total, heap.bitmap_cap_bytes *| 2);
    total = abi.satAdd(total, heap.old_set_cap *| @sizeOf(?*Obj));
    return total;
}

fn heapBytes(heap: *Heap) usize {
    return abi.satAdd(abi.satAdd(heap.young_cap *| 2, heap.old_bytes), auxBytes(heap));
}

fn objSize(slot_count: u32) ?usize {
    const slots: usize = slot_count;
    if (slots > (~@as(usize, 0) - @sizeOf(Obj)) / @sizeOf(?*Obj)) return null;
    const raw = @sizeOf(Obj) + slots * @sizeOf(?*Obj);
    return (raw + 7) & ~@as(usize, 7);
}

fn slotsOf(obj: *Obj) [*]?*Obj {
    const addr = @intFromPtr(obj) + @sizeOf(Obj);
    return @ptrFromInt(addr);
}

fn youngAddr(heap: *Heap, addr: usize) bool {
    const base = heap.from orelse return false;
    const start = @intFromPtr(base);
    return addr >= start and addr - start < heap.young_cap;
}
fn isYoung(heap: *Heap, obj: *Obj) bool {
    if (!youngAddr(heap, @intFromPtr(obj))) return false;
    return !obj.in_old;
}

fn growPtrArray(heap: *Heap, comptime T: type, list: *?[*]T, cap: *usize, need: usize) bool {
    if (cap.* >= need) return true;
    if (need > 16 * 1024 * 1024) return false;
    var new_cap: usize = if (cap.* == 0) 16 else cap.* * 2;
    while (new_cap < need) {
        if (new_cap > ~@as(usize, 0) / 2) return false;
        new_cap *= 2;
    }
    if (new_cap > ~@as(usize, 0) / @sizeOf(T)) return false;
    if (heap.limit != 0 and abi.satAdd(heapBytes(heap), (new_cap - cap.*) *| @sizeOf(T)) > heap.limit and abi.satAdd(heap.old_bytes, heap.young_cap *| 2) > heap.limit / 2) {
        // Aux growth is refused only when the heap is already over half its
        // limit, so marking/remembered sets can still grow to finish a cycle.
        if (new_cap * @sizeOf(T) > heap.limit / 4) return false;
    }
    const raw = heapRealloc(heap, @ptrCast(list.*), new_cap * @sizeOf(T)) orelse return false;
    list.* = @ptrCast(@alignCast(raw));
    cap.* = new_cap;
    return true;
}

fn rememberAdd(heap: *Heap, obj: *Obj) bool {
    if (obj.in_remembered) return true;
    if (!growPtrArray(heap, *Obj, &heap.remembered, &heap.rem_cap, heap.rem_len + 1)) {
        heap.rem_scan_all = true;
        return false;
    }
    const arr = heap.remembered orelse {
        heap.rem_scan_all = true;
        return false;
    };
    arr[heap.rem_len] = obj;
    heap.rem_len += 1;
    obj.in_remembered = true;
    return true;
}

fn bitmapBytes(cap: usize) usize {
    return (cap / 64) + 1;
}
fn bitmapAlloc(heap: *Heap, cap: usize) ?[*]u8 {
    const bytes = bitmapBytes(cap);
    const raw = heapAlloc(heap, bytes) orelse return null;
    _ = c.memset(raw, 0, bytes);
    return @ptrCast(raw);
}
fn bitmapSet(bitmap: ?[*]u8, offset: usize) void {
    const bm = bitmap orelse return;
    const bit = offset / 8;
    bm[bit / 8] |= @as(u8, 1) << @intCast(bit % 8);
}
fn bitmapTest(bitmap: [*]u8, offset: usize) bool {
    const bit = offset / 8;
    return (bitmap[bit / 8] >> @intCast(bit % 8)) & 1 != 0;
}
fn oldSetHash(obj: *Obj) usize {
    var x: usize = @intFromPtr(obj) >> 3;
    x ^= x >> 16;
    x *%= 2654435761;
    x ^= x >> 13;
    return x;
}
fn oldSetContains(heap: *Heap, obj: *Obj) bool {
    const set = heap.old_set orelse return false;
    if (heap.old_set_cap == 0) return false;
    var idx = oldSetHash(obj) & (heap.old_set_cap - 1);
    var probes: usize = 0;
    while (probes < heap.old_set_cap) : (probes += 1) {
        const cur = set[idx] orelse return false;
        if (cur == obj) return true;
        idx = (idx + 1) & (heap.old_set_cap - 1);
    }
    return false;
}
fn oldSetRebuild(heap: *Heap, new_cap: usize) bool {
    if (new_cap == 0) return false;
    const bytes = abi.checkedMul(new_cap, @sizeOf(?*Obj)) orelse return false;
    const raw = heapAlloc(heap, bytes) orelse return false;
    _ = c.memset(raw, 0, bytes);
    const fresh: [*]?*Obj = @ptrCast(@alignCast(raw));
    var count: usize = 0;
    var cur = heap.old_head;
    while (cur) |o| : (cur = o.link.next_old) {
        var idx = oldSetHash(o) & (new_cap - 1);
        var probes: usize = 0;
        while (probes < new_cap and fresh[idx] != null) : (probes += 1) {
            idx = (idx + 1) & (new_cap - 1);
        }
        if (probes >= new_cap) {
            heapFree(heap, raw);
            return false;
        }
        fresh[idx] = o;
        count += 1;
    }
    heapFree(heap, @ptrCast(heap.old_set));
    heap.old_set = fresh;
    heap.old_set_cap = new_cap;
    heap.old_set_len = count;
    heap.old_set_tomb = 0;
    heap.old_set_broken = false;
    return true;
}
fn oldSetWant(count: usize) usize {
    var want: usize = 64;
    while (count >= want - want / 4) {
        if (want >= (1 << 30)) break;
        want *= 2;
    }
    return want;
}
fn oldSetRecover(heap: *Heap) void {
    if (!heap.old_set_broken or heap.in_gc or heap.marking or heap.sweeping) return;
    if (heap.alloc_seq < heap.old_set_retry_seq) return;
    heap.old_set_retry_seq = abi.satAdd(heap.alloc_seq, 1024);
    _ = oldSetRebuild(heap, oldSetWant(heap.old_count));
}
fn oldSetInsert(heap: *Heap, obj: *Obj) void {
    if (heap.old_set_broken) {
        oldSetRecover(heap);
        if (heap.old_set_broken) return;
        if (oldSetContains(heap, obj)) return;
    }
    if (heap.old_set_cap == 0 or abi.satAdd(heap.old_set_len, heap.old_set_tomb) >= heap.old_set_cap - heap.old_set_cap / 4) {
        const want: usize = if (heap.old_set_cap == 0) 64 else if (heap.old_set_len < heap.old_set_cap - heap.old_set_cap / 4) heap.old_set_cap else abi.satAdd(heap.old_set_cap, heap.old_set_cap);
        if (!oldSetRebuild(heap, want)) {
            if (heap.old_set_cap == 0 or abi.satAdd(heap.old_set_len, heap.old_set_tomb) + 1 >= heap.old_set_cap) {
                heap.old_set_broken = true;
                return;
            }
        } else if (oldSetContains(heap, obj)) {
            return;
        }
    }
    const set = heap.old_set orelse {
        heap.old_set_broken = true;
        return;
    };
    var idx = oldSetHash(obj) & (heap.old_set_cap - 1);
    var probes: usize = 0;
    while (probes < heap.old_set_cap) : (probes += 1) {
        const cur = set[idx];
        if (cur == obj) return;
        if (cur == null or cur == @as(?*Obj, @ptrFromInt(8))) {
            if (cur != null) heap.old_set_tomb = satSub(heap.old_set_tomb, 1);
            set[idx] = obj;
            heap.old_set_len += 1;
            return;
        }
        idx = (idx + 1) & (heap.old_set_cap - 1);
    }
    heap.old_set_broken = true;
}
fn oldSetRemove(heap: *Heap, obj: *Obj) void {
    const set = heap.old_set orelse return;
    if (heap.old_set_cap == 0) return;
    var idx = oldSetHash(obj) & (heap.old_set_cap - 1);
    var probes: usize = 0;
    while (probes < heap.old_set_cap) : (probes += 1) {
        const cur = set[idx] orelse return;
        if (cur == obj) {
            set[idx] = @ptrFromInt(8);
            heap.old_set_len = satSub(heap.old_set_len, 1);
            heap.old_set_tomb += 1;
            return;
        }
        idx = (idx + 1) & (heap.old_set_cap - 1);
    }
}
fn rootSetHash(slot: *?*Obj) usize {
    var x: usize = @intFromPtr(slot) >> 3;
    x ^= x >> 16;
    x *%= 2654435761;
    x ^= x >> 13;
    return x;
}
fn rootSetFind(heap: *Heap, slot: *?*Obj) ?usize {
    const set = heap.root_set orelse return null;
    if (heap.root_set_cap == 0) return null;
    var idx = rootSetHash(slot) & (heap.root_set_cap - 1);
    var probes: usize = 0;
    while (probes < heap.root_set_cap) : (probes += 1) {
        const cur = set[idx].slot orelse return null;
        if (cur == slot) return set[idx].index;
        idx = (idx + 1) & (heap.root_set_cap - 1);
    }
    return null;
}
fn rootSetContains(heap: *Heap, slot: *?*Obj) bool {
    return rootSetFind(heap, slot) != null;
}
fn rootSetRebuild(heap: *Heap, new_cap: usize) bool {
    if (new_cap != 0 and heap.root_len >= new_cap) return false;
    if (new_cap == 0) {
        heapFree(heap, @ptrCast(heap.root_set));
        heap.root_set = null;
        heap.root_set_cap = 0;
        heap.root_set_tomb = 0;
        return true;
    }
    const bytes = abi.checkedMul(new_cap, @sizeOf(RootSetEntry)) orelse return false;
    const raw = heapAlloc(heap, bytes) orelse return false;
    _ = c.memset(raw, 0, bytes);
    const fresh: [*]RootSetEntry = @ptrCast(@alignCast(raw));
    if (heap.roots) |roots| {
        var i: usize = 0;
        while (i < heap.root_len) : (i += 1) {
            var idx = rootSetHash(roots[i]) & (new_cap - 1);
            var probes: usize = 0;
            while (fresh[idx].slot != null) : (probes += 1) {
                if (probes >= new_cap) {
                    heapFree(heap, raw);
                    return false;
                }
                idx = (idx + 1) & (new_cap - 1);
            }
            fresh[idx] = .{ .slot = roots[i], .index = i };
        }
    }
    heapFree(heap, @ptrCast(heap.root_set));
    heap.root_set = fresh;
    heap.root_set_cap = new_cap;
    heap.root_set_tomb = 0;
    return true;
}
fn rootSetGrow(heap: *Heap) bool {
    const new_cap: usize = if (heap.root_set_cap == 0) 64 else heap.root_set_cap * 2;
    if (new_cap < heap.root_set_cap) return false;
    return rootSetRebuild(heap, new_cap);
}
fn rootSetInsert(heap: *Heap, slot: *?*Obj, index: usize) bool {
    if (heap.root_set_cap == 0 or (heap.root_len + heap.root_set_tomb + 1) * 10 >= heap.root_set_cap * 7) {
        if (!rootSetGrow(heap)) return heap.root_set_cap != 0 and heap.root_len + heap.root_set_tomb + 1 < heap.root_set_cap;
    }
    const set = heap.root_set orelse return false;
    var idx = rootSetHash(slot) & (heap.root_set_cap - 1);
    var probes: usize = 0;
    while (probes < heap.root_set_cap) : (probes += 1) {
        if (set[idx].slot == null or set[idx].slot == @as(?*?*Obj, @ptrFromInt(8))) {
            if (set[idx].slot != null) heap.root_set_tomb = satSub(heap.root_set_tomb, 1);
            set[idx] = .{ .slot = slot, .index = index };
            return true;
        }
        idx = (idx + 1) & (heap.root_set_cap - 1);
    }
    return false;
}
fn rootSetRemove(heap: *Heap, slot: *?*Obj) void {
    const set = heap.root_set orelse return;
    if (heap.root_set_cap == 0) return;
    var idx = rootSetHash(slot) & (heap.root_set_cap - 1);
    var probes: usize = 0;
    while (probes < heap.root_set_cap) : (probes += 1) {
        const cur = set[idx].slot orelse return;
        if (cur == slot) {
            set[idx] = .{ .slot = @ptrFromInt(8), .index = 0 };
            heap.root_set_tomb += 1;
            return;
        }
        idx = (idx + 1) & (heap.root_set_cap - 1);
    }
}
fn rootSetUpdateIndex(heap: *Heap, slot: *?*Obj, index: usize) void {
    const set = heap.root_set orelse return;
    if (heap.root_set_cap == 0) return;
    var idx = rootSetHash(slot) & (heap.root_set_cap - 1);
    var probes: usize = 0;
    while (probes < heap.root_set_cap) : (probes += 1) {
        const cur = set[idx].slot orelse return;
        if (cur == slot) {
            set[idx].index = index;
            return;
        }
        idx = (idx + 1) & (heap.root_set_cap - 1);
    }
}
fn youngScanContains(heap: *Heap, base: [*]u8, used: usize, addr: usize) bool {
    const start = @intFromPtr(base);
    if (addr < start or addr - start >= used) return false;
    var off: usize = 0;
    if (heap.scan_hint_base == start and heap.scan_hint_gen == heap.young_gen and heap.scan_hint_off < used and start + heap.scan_hint_off <= addr) {
        off = heap.scan_hint_off;
    }
    while (off < used) {
        if (start + off == addr) {
            heap.scan_hint_base = start;
            heap.scan_hint_gen = heap.young_gen;
            heap.scan_hint_off = off;
            return true;
        }
        if (start + off > addr) return false;
        if (used - off < @sizeOf(Obj)) return false;
        const cur: *Obj = @ptrFromInt(start + off);
        if (cur.slot_count > MAX_SLOTS) return false;
        const size = objSize(cur.slot_count) orelse return false;
        if (size == 0 or size > used - off) return false;
        off += size;
    }
    return false;
}
fn oldRangeNote(heap: *Heap, obj: *Obj, size: usize) void {
    const addr = @intFromPtr(obj);
    if (heap.old_addr_min == 0 or addr < heap.old_addr_min) heap.old_addr_min = addr;
    const end = abi.satAdd(addr, size);
    if (end > heap.old_addr_end) heap.old_addr_end = end;
}
fn oldRangeRecompute(heap: *Heap) void {
    heap.old_addr_min = 0;
    heap.old_addr_end = 0;
    var cur = heap.old_head;
    while (cur) |obj| : (cur = obj.link.next_old) {
        const size = objSize(obj.slot_count) orelse @sizeOf(Obj);
        oldRangeNote(heap, obj, size);
    }
}
fn brokenCacheClear(heap: *Heap) void {
    for (&heap.broken_cache) |*slot| slot.* = null;
    heap.broken_cache_active = false;
    heap.broken_cache_incomplete = false;
}
fn brokenCacheInsert(heap: *Heap, obj: *Obj) void {
    if (!heap.broken_cache_active) return;
    var idx = oldSetHash(obj) & (heap.broken_cache.len - 1);
    var probes: usize = 0;
    while (probes < 64) : (probes += 1) {
        const cur = heap.broken_cache[idx];
        if (cur == obj) return;
        if (cur == null) {
            heap.broken_cache[idx] = obj;
            return;
        }
        idx = (idx + 1) & (heap.broken_cache.len - 1);
    }
    heap.broken_cache_incomplete = true;
}
fn brokenCacheContains(heap: *Heap, obj: *Obj) bool {
    var idx = oldSetHash(obj) & (heap.broken_cache.len - 1);
    var probes: usize = 0;
    while (probes < 64) : (probes += 1) {
        const cur = heap.broken_cache[idx] orelse return false;
        if (cur == obj) return true;
        idx = (idx + 1) & (heap.broken_cache.len - 1);
    }
    return false;
}
fn brokenCacheRebuild(heap: *Heap) void {
    brokenCacheClear(heap);
    if (!heap.broken_mark_fast) return;
    heap.broken_cache_active = true;
    var cur = heap.old_head;
    while (cur) |obj| : (cur = obj.link.next_old) {
        brokenCacheInsert(heap, obj);
    }
    if (heap.from) |base| {
        var off: usize = 0;
        while (off < heap.young_used) {
            if (heap.young_used - off < @sizeOf(Obj)) {
                heap.broken_cache_incomplete = true;
                break;
            }
            const obj: *Obj = @ptrCast(@alignCast(base + off));
            if (obj.slot_count > MAX_SLOTS) {
                heap.broken_cache_incomplete = true;
                break;
            }
            const size = objSize(obj.slot_count) orelse {
                heap.broken_cache_incomplete = true;
                break;
            };
            if (size == 0 or size > heap.young_used - off) {
                heap.broken_cache_incomplete = true;
                break;
            }
            brokenCacheInsert(heap, obj);
            off += size;
        }
    } else if (heap.young_used != 0) {
        heap.broken_cache_incomplete = true;
    }
}
fn validObjInner(heap: *Heap, obj: *Obj, strict: bool) bool {
    const addr = @intFromPtr(obj);
    if (addr % @alignOf(Obj) != 0) return false;
    if (!strict and heap.marking and heap.broken_mark_fast and heap.broken_cache_active) {
        if (brokenCacheContains(heap, obj)) return true;
        if (!heap.broken_cache_incomplete) return false;
    }
    if (youngAddr(heap, addr)) {
        const base = heap.from orelse return false;
        const start = @intFromPtr(base);
        const offset = addr - start;
        if (offset >= heap.young_used or offset % 8 != 0) return false;
        if (heap.bitmap_broken and !heap.in_gc and !heap.marking and !heap.sweeping) {
            if (heap.alloc_seq >= heap.bitmap_retry_seq) {
                heap.bitmap_retry_seq = abi.satAdd(heap.alloc_seq, 1024);
                bitmapRecover(heap);
            }
        }
        if (!heap.bitmap_broken) {
            if (heap.from_bitmap) |bm| {
                if (!bitmapTest(bm, offset)) return false;
                return !obj.in_old;
            }
        }
        if (!youngScanContains(heap, base, heap.young_used, addr)) return false;
        return !obj.in_old;
    }
    if (heap.old_set_broken) oldSetRecover(heap);
    if (!heap.old_set_broken and heap.old_set != null) return oldSetContains(heap, obj);
    if (heap.old_count == 0) return false;
    var cur = heap.old_head;
    while (cur) |o| : (cur = o.link.next_old) {
        if (o == obj) return true;
    }
    return false;
}
fn validObj(heap: *Heap, obj: *Obj) bool {
    return validObjInner(heap, obj, false);
}
fn validObjStrict(heap: *Heap, obj: *Obj) bool {
    return validObjInner(heap, obj, true);
}

fn oldAlloc(heap: *Heap, kind: u32, slot_count: u32, payload: i64) ?*Obj {
    const size = objSize(slot_count) orelse return null;
    const raw = heapAlloc(heap, size) orelse return null;
    _ = c.memset(raw, 0, size);
    const obj: *Obj = @ptrCast(@alignCast(raw));
    obj.* = .{
        .kind = @intCast(kind),
        .slot_count = slot_count,
        .payload = payload,
        .in_old = true,
        .marked = heap.sweeping,
        .link = .{ .next_old = heap.old_head },
    };
    heap.old_head = obj;
    heap.old_count += 1;
    heap.old_bytes += size;
    oldRangeNote(heap, obj, size);
    oldSetInsert(heap, obj);
    brokenCacheInsert(heap, obj);
    if (heap.marking) pushMark(heap, obj);
    return obj;
}

const MinorCtx = struct {
    heap: *Heap,
    to_used: usize = 0,
    promoted: ?[*]*Obj = null,
    promoted_len: usize = 0,
    promoted_scan: usize = 0,
    promoted_cap: usize = 0,
    promote_enabled: bool = false,
    copied: usize = 0,
    promoted_count: usize = 0,
    copied_bytes: usize = 0,
    promoted_bytes: usize = 0,
};

fn promoteObj(ctx: *MinorCtx, obj: *Obj, size: usize, new_age: u32) ?*Obj {
    const heap = ctx.heap;
    const raw = heapAlloc(heap, size) orelse return null;
    _ = c.memcpy(raw, @ptrCast(obj), size);
    const dest: *Obj = @ptrCast(@alignCast(raw));
    const was_marked = obj.marked;
    dest.in_old = true;
    dest.marked = false;
    dest.in_remembered = false;
    dest.in_old_refs = false;
    dest.age = if (new_age > 255) 255 else @intCast(new_age);
    dest.link = .{ .next_old = heap.old_head };
    heap.old_head = dest;
    heap.old_count += 1;
    heap.old_bytes += size;
    oldRangeNote(heap, dest, size);
    oldSetInsert(heap, dest);
    brokenCacheInsert(heap, dest);
    obj.link = .{ .forward = dest };
    if (ctx.promoted) |arr| {
        if (ctx.promoted_len >= ctx.promoted_cap) {
            const keep = ctx.promoted_len - ctx.promoted_scan;
            if (keep != 0) _ = c.memmove(@ptrCast(arr), @ptrCast(arr + ctx.promoted_scan), keep * @sizeOf(*Obj));
            ctx.promoted_len = keep;
            ctx.promoted_scan = 0;
        }
        if (ctx.promoted_len < ctx.promoted_cap) {
            arr[ctx.promoted_len] = dest;
            ctx.promoted_len += 1;
        } else {
            scanSlotsForward(ctx, dest);
        }
    } else {
        scanSlotsForward(ctx, dest);
    }
    if (heap.marking and was_marked) pushMark(heap, dest);
    ctx.promoted_count += 1;
    ctx.promoted_bytes += size;
    return dest;
}

fn forwardObj(ctx: *MinorCtx, obj_in: ?*Obj) ?*Obj {
    const obj = obj_in orelse return null;
    const heap = ctx.heap;
    if (heap.to) |to| {
        const addr = @intFromPtr(obj);
        const start = @intFromPtr(to);
        if (addr >= start and addr - start < ctx.to_used and (addr - start) % 8 == 0) {
            if (!heap.bitmap_broken) {
                if (heap.to_bitmap) |bm| {
                    if (bitmapTest(bm, addr - start) and !obj.in_old) return obj;
                    return null;
                }
            }
            if (!youngScanContains(heap, to, ctx.to_used, addr)) return null;
            if (!obj.in_old) return obj;
            return null;
        }
    }
    if (!validObj(heap, obj)) return null;
    if (obj.in_old) return obj;
    if (!isYoung(heap, obj)) return null;
    if (obj.link.forward) |f| return f;
    const size = objSize(obj.slot_count) orelse return obj;
    const new_age: u32 = @as(u32, obj.age) + 1;
    if (ctx.promote_enabled and new_age >= heap.promotion_age and (heap.limit == 0 or abi.satAdd(heapBytes(heap), size) <= heap.limit)) {
        if (promoteObj(ctx, obj, size, new_age)) |dest| return dest;
    }
    const to = heap.to orelse return promoteObj(ctx, obj, size, new_age) orelse obj;
    if (ctx.to_used + size > heap.young_cap) {
        return promoteObj(ctx, obj, size, new_age) orelse obj;
    }
    const dest_bytes = to + ctx.to_used;
    _ = c.memcpy(dest_bytes, @ptrCast(obj), size);
    const dest: *Obj = @ptrCast(@alignCast(dest_bytes));
    dest.link = .{ .forward = null };
    dest.marked = heap.marking and obj.marked;
    dest.in_old = false;
    dest.in_remembered = false;
    dest.in_old_refs = false;
    dest.age = if (new_age > 255) 255 else @intCast(new_age);
    if (!heap.bitmap_broken) bitmapSet(heap.to_bitmap, ctx.to_used);
    brokenCacheInsert(heap, dest);
    ctx.to_used += size;
    obj.link = .{ .forward = dest };
    ctx.copied += 1;
    ctx.copied_bytes += size;
    return dest;
}

fn scanSlotsForward(ctx: *MinorCtx, obj: *Obj) void {
    const slots = slotsOf(obj);
    var i: usize = 0;
    while (i < obj.slot_count) : (i += 1) {
        slots[i] = forwardObj(ctx, slots[i]);
        if (ctx.heap.collect_old_refs) {
            if (slots[i]) |child| {
                if (child.in_old and !child.marked and !child.in_old_refs) {
                    if (growPtrArray(ctx.heap, *Obj, &ctx.heap.old_refs, &ctx.heap.old_ref_cap, ctx.heap.old_ref_len + 1)) {
                        if (ctx.heap.old_refs) |arr| {
                            arr[ctx.heap.old_ref_len] = child;
                            ctx.heap.old_ref_len += 1;
                            child.in_old_refs = true;
                        }
                    } else {
                        ctx.heap.mark_overflow = true;
                    }
                }
            }
        }
    }
}


fn weakSwap(heap: *Heap, i: usize, j: usize) void {
    if (i == j) return;
    const arr = heap.weaks orelse return;
    const tmp = arr[i];
    arr[i] = arr[j];
    arr[j] = tmp;
    arr[i].index = i;
    arr[j].index = j;
}
fn weakIsYoung(heap: *Heap, weak: *Weak) bool {
    const target = weak.target orelse return false;
    return isYoung(heap, target);
}
fn weakReposition(heap: *Heap, weak: *Weak) void {
    if (weak.index >= heap.weak_len) return;
    if (weakIsYoung(heap, weak)) {
        if (weak.index >= heap.weak_young_len) {
            weakSwap(heap, weak.index, heap.weak_young_len);
            heap.weak_young_len += 1;
        }
    } else if (weak.index < heap.weak_young_len) {
        heap.weak_young_len -= 1;
        weakSwap(heap, weak.index, heap.weak_young_len);
    }
}
fn finSwap(heap: *Heap, i: usize, j: usize) void {
    if (i == j) return;
    const arr = heap.finalizers orelse return;
    const tmp = arr[i];
    arr[i] = arr[j];
    arr[j] = tmp;
    if (arr[i].obj) |o| o.fin_index = @intCast(i);
    if (arr[j].obj) |o| o.fin_index = @intCast(j);
}
fn finIsYoung(heap: *Heap, idx: usize) bool {
    const arr = heap.finalizers orelse return false;
    const target = arr[idx].obj orelse return false;
    return isYoung(heap, target);
}
fn finRemoveAt(heap: *Heap, idx_in: usize) void {
    var idx = idx_in;
    if (idx >= heap.fin_len) return;
    if (idx < heap.fin_young_len) {
        heap.fin_young_len -= 1;
        finSwap(heap, idx, heap.fin_young_len);
        idx = heap.fin_young_len;
    }
    heap.fin_len -= 1;
    finSwap(heap, idx, heap.fin_len);
}

fn bitmapRecover(heap: *Heap) void {
    if (!heap.bitmap_broken or heap.marking or heap.sweeping) return;
    const cap = heap.young_cap;
    if (cap == 0) return;
    const new_from = bitmapAlloc(heap, cap) orelse return;
    const new_to = bitmapAlloc(heap, cap) orelse {
        heapFree(heap, @ptrCast(new_from));
        return;
    };
    if (heap.from) |base| {
        var off: usize = 0;
        while (off < heap.young_used) {
            if (heap.young_used - off < @sizeOf(Obj)) {
                heapFree(heap, @ptrCast(new_from));
                heapFree(heap, @ptrCast(new_to));
                return;
            }
            const cur: *Obj = @ptrCast(@alignCast(base + off));
            if (cur.slot_count > MAX_SLOTS or cur.in_old) {
                heapFree(heap, @ptrCast(new_from));
                heapFree(heap, @ptrCast(new_to));
                return;
            }
            const size = objSize(cur.slot_count) orelse {
                heapFree(heap, @ptrCast(new_from));
                heapFree(heap, @ptrCast(new_to));
                return;
            };
            if (size == 0 or size > heap.young_used - off) {
                heapFree(heap, @ptrCast(new_from));
                heapFree(heap, @ptrCast(new_to));
                return;
            }
            bitmapSet(new_from, off);
            off += size;
        }
    } else if (heap.young_used != 0) {
        heapFree(heap, @ptrCast(new_from));
        heapFree(heap, @ptrCast(new_to));
        return;
    }
    heapFree(heap, @ptrCast(heap.from_bitmap));
    heapFree(heap, @ptrCast(heap.to_bitmap));
    heap.from_bitmap = new_from;
    heap.to_bitmap = new_to;
    heap.bitmap_cap_bytes = bitmapBytes(cap);
    heap.bitmap_broken = false;
}
fn minorCollect(heap: *Heap) void {
    heap.minor_count += 1;
    if (heap.young_used == 0) {
        if (!heap.bitmap_broken) {
            if (heap.from_bitmap) |bm| _ = c.memset(bm, 0, heap.bitmap_cap_bytes);
        } else {
            bitmapRecover(heap);
        }
        if (heap.old_set_broken) {
            _ = oldSetRebuild(heap, oldSetWant(heap.old_count));
        }
        if (heap.marking and heap.broken_mark_fast) {
            heap.broken_mark_fast = heap.bitmap_broken or heap.old_set_broken;
            brokenCacheRebuild(heap);
        }
        return;
    }
    if (!heap.bitmap_broken) {
        if (heap.to_bitmap) |bm| _ = c.memset(bm, 0, heap.bitmap_cap_bytes);
    }
    heap.in_gc = true;
    defer heap.in_gc = false;
    const old_young_count = heap.young_count;
    const old_young_used = heap.young_used;
    var ctx = MinorCtx{ .heap = heap };
    ctx.promote_enabled = true;
    if (heap.young_count != 0) {
        const want_scratch = @min(heap.young_count, 8192);
        if (growPtrArray(heap, *Obj, &heap.promoted_scratch, &heap.promoted_scratch_cap, want_scratch)) {
            ctx.promoted = heap.promoted_scratch;
            ctx.promoted_cap = heap.promoted_scratch_cap;
        }
        _ = growPtrArray(heap, *Obj, &heap.remembered, &heap.rem_cap, heap.rem_len + @min(heap.young_count, 8192));
    }
    if (heap.rem_scan_all) {
        const saved_collect = heap.collect_old_refs;
        heap.collect_old_refs = false;
        var scan_old = heap.old_head;
        while (scan_old) |old_obj| {
            const next_old = old_obj.link.next_old;
            scanSlotsForward(&ctx, old_obj);
            scan_old = next_old;
        }
        heap.collect_old_refs = saved_collect;
    }
    if (heap.roots) |roots| {
        var i: usize = 0;
        while (i < heap.root_len) : (i += 1) {
            roots[i].* = forwardObj(&ctx, roots[i].*);
        }
    }
    if (heap.remembered) |rem| {
        const saved_collect = heap.collect_old_refs;
        heap.collect_old_refs = false;
        var i: usize = 0;
        while (i < heap.rem_len) : (i += 1) {
            scanSlotsForward(&ctx, rem[i]);
        }
        heap.collect_old_refs = saved_collect;
    }
    var scan_offset: usize = 0;
    while (true) {
        var progressed = false;
        while (scan_offset < ctx.to_used) {
            const to = heap.to orelse break;
            const obj: *Obj = @ptrCast(@alignCast(to + scan_offset));
            const size = objSize(obj.slot_count) orelse break;
            scan_offset += size;
            scanSlotsForward(&ctx, obj);
            progressed = true;
        }
        while (ctx.promoted_scan < ctx.promoted_len) {
            const arr = ctx.promoted orelse break;
            const obj = arr[ctx.promoted_scan];
            ctx.promoted_scan += 1;
            scanSlotsForward(&ctx, obj);
            progressed = true;
        }
        if (!progressed) break;
        if (scan_offset >= ctx.to_used and ctx.promoted_scan >= ctx.promoted_len) break;
    }
    if (heap.weaks) |weaks| {
        var i: usize = 0;
        while (i < heap.weak_young_len) {
            const weak = weaks[i];
            const target = weak.target orelse {
                heap.weak_young_len -= 1;
                weakSwap(heap, i, heap.weak_young_len);
                continue;
            };
            if (!isYoung(heap, target)) {
                heap.weak_young_len -= 1;
                weakSwap(heap, i, heap.weak_young_len);
                continue;
            }
            if (target.link.forward) |f| {
                weak.target = f;
                if (f.in_old) {
                    heap.weak_young_len -= 1;
                    weakSwap(heap, i, heap.weak_young_len);
                    continue;
                }
                i += 1;
            } else {
                weak.target = null;
                heap.weak_cleared_count += 1;
                heap.weak_young_len -= 1;
                weakSwap(heap, i, heap.weak_young_len);
            }
        }
    }
    var fi: usize = 0;
    while (fi < heap.fin_young_len) {
        const entries = heap.finalizers orelse break;
        const entry = entries[fi];
        const target = entry.obj orelse {
            heap.fin_young_len -= 1;
            finSwap(heap, fi, heap.fin_young_len);
            continue;
        };
        if (!isYoung(heap, target)) {
            heap.fin_young_len -= 1;
            finSwap(heap, fi, heap.fin_young_len);
            continue;
        }
        if (target.link.forward) |f| {
            entries[fi].obj = f;
            f.fin_index = @intCast(fi);
            if (f.in_old) {
                heap.fin_young_len -= 1;
                finSwap(heap, fi, heap.fin_young_len);
                continue;
            }
            fi += 1;
        } else {
            const fn_ptr = entry.fn_ptr;
            const ud = entry.ud;
            const payload = target.payload;
            finRemoveAt(heap, fi);
            target.fin_index = 0xffffffff;
            heap.finalized_count += 1;
            if (fn_ptr) |cb| cb(ud, payload);
        }
    }
    var write: usize = 0;
    if (heap.remembered) |rem| {
        var i: usize = 0;
        while (i < heap.rem_len) : (i += 1) {
            const obj = rem[i];
            obj.in_remembered = false;
            var has_young = false;
            const slots = slotsOf(obj);
            var j: usize = 0;
            while (j < obj.slot_count) : (j += 1) {
                if (slots[j]) |child| {
                    if (!child.in_old) {
                        has_young = true;
                        break;
                    }
                }
            }
            if (has_young) {
                rem[write] = obj;
                write += 1;
                obj.in_remembered = true;
            }
        }
    }
    heap.rem_len = write;
    if (ctx.promoted) |arr| {
        var i: usize = 0;
        while (i < ctx.promoted_len) : (i += 1) {
            const obj = arr[i];
            var has_young = false;
            const slots = slotsOf(obj);
            var j: usize = 0;
            while (j < obj.slot_count) : (j += 1) {
                if (slots[j]) |child| {
                    if (!child.in_old) {
                        has_young = true;
                        break;
                    }
                }
            }
            if (has_young and !obj.in_remembered) {
                _ = rememberAdd(heap, obj);
            }
        }
    }
    if (heap.rem_scan_all) {
        var rebuilt = true;
        var scan_old = heap.old_head;
        while (scan_old) |old_obj| {
            const next_old = old_obj.link.next_old;
            if (!old_obj.in_remembered) {
                var has_young = false;
                const slots = slotsOf(old_obj);
                var j: usize = 0;
                while (j < old_obj.slot_count) : (j += 1) {
                    if (slots[j]) |child| {
                        if (!child.in_old) {
                            has_young = true;
                            break;
                        }
                    }
                }
                if (has_young and !rememberAdd(heap, old_obj)) rebuilt = false;
            }
            scan_old = next_old;
        }
        if (rebuilt) heap.rem_scan_all = false;
    }
    if (heap.rem_cap > 4096 and heap.rem_cap > heap.rem_len *| 4) {
        const want: usize = @max(heap.rem_len, 1024);
        if (heapShrink(heap, @ptrCast(heap.remembered), want * @sizeOf(*Obj))) |raw| {
            heap.remembered = @ptrCast(@alignCast(raw));
            heap.rem_cap = want;
        }
    }
    if (heap.marking) {
        if (heap.mark_stack) |stack| {
            var mw: usize = 0;
            var mi: usize = 0;
            while (mi < heap.mark_len) : (mi += 1) {
                const entry = stack[mi];
                if (entry.in_old) {
                    stack[mw] = entry;
                    mw += 1;
                } else if (isYoung(heap, entry)) {
                    if (entry.link.forward) |f| {
                        stack[mw] = f;
                        mw += 1;
                    } else {
                        heap.mark_overflow = true;
                    }
                } else {
                    heap.mark_overflow = true;
                }
            }
            heap.mark_len = mw;
        }
        if (heap.mark_resume_obj) |ro| {
            if (!ro.in_old and isYoung(heap, ro)) {
                heap.mark_resume_obj = ro.link.forward;
                if (heap.mark_resume_obj == null) {
                    heap.mark_resume_idx = 0;
                    heap.mark_overflow = true;
                }
            } else if (!ro.in_old) {
                heap.mark_resume_obj = null;
                heap.mark_resume_idx = 0;
                heap.mark_overflow = true;
            }
        }
        if (heap.overflow_active) {
            heap.overflow_phase = 0;
            heap.overflow_idx = 0;
            heap.overflow_old = null;
        }
    }
    processWeakDead(heap);
    const tmp = heap.from;
    heap.from = heap.to;
    heap.to = tmp;
    heap.young_gen +%= 1;
    if (heap.young_gen == 0) heap.young_gen = 1;
    const tmp_bm = heap.from_bitmap;
    heap.from_bitmap = heap.to_bitmap;
    heap.to_bitmap = tmp_bm;
    heap.young_used = ctx.to_used;
    heap.young_count = ctx.copied;
    heap.copied_count += ctx.copied;
    heap.promoted_count += ctx.promoted_count;
    heap.reclaimed_young_count += satSub(old_young_count, ctx.copied + ctx.promoted_count);
    heap.reclaimed_young_bytes += satSub(old_young_used, ctx.copied_bytes + ctx.promoted_bytes);
    bitmapRecover(heap);
    if (heap.marking and heap.broken_mark_fast) {
        heap.broken_mark_fast = heap.bitmap_broken or heap.old_set_broken;
        brokenCacheRebuild(heap);
    }
}

fn weakRemoveAt(heap: *Heap, weak: *Weak) void {
    const arr = heap.weaks orelse return;
    if (weak.index >= heap.weak_len or arr[weak.index] != weak) return;
    var idx = weak.index;
    if (idx < heap.weak_young_len) {
        heap.weak_young_len -= 1;
        weakSwap(heap, idx, heap.weak_young_len);
        idx = heap.weak_young_len;
    }
    heap.weak_len -= 1;
    weakSwap(heap, idx, heap.weak_len);
}

fn processWeakDead(heap: *Heap) void {
    var cur = heap.weak_dead_head;
    heap.weak_dead_head = null;
    while (cur) |weak| {
        const next = weak.next_dead;
        weakRemoveAt(heap, weak);
        heapFree(heap, @ptrCast(weak));
        cur = next;
    }
}

fn pushMark(heap: *Heap, obj_in: ?*Obj) void {
    const obj = obj_in orelse return;
    if (!validObj(heap, obj)) {
        if (heap.marking) heap.mark_overflow = true;
        return;
    }
    if (obj.marked) return;
    if (!growPtrArray(heap, *Obj, &heap.mark_stack, &heap.mark_cap, heap.mark_len + 1)) {
        obj.marked = true;
        heap.mark_overflow = true;
        return;
    }
    const arr = heap.mark_stack orelse {
        obj.marked = true;
        heap.mark_overflow = true;
        return;
    };
    obj.marked = true;
    arr[heap.mark_len] = obj;
    heap.mark_len += 1;
}

fn sweepOld(heap: *Heap) void {
    heap.in_gc = true;
    heap.sweeping = true;
    defer {
        heap.sweeping = false;
        heap.in_gc = false;
    }
    if (heap.weaks) |weaks| {
        var i: usize = heap.weak_young_len;
        while (i < heap.weak_len) : (i += 1) {
            const weak = weaks[i];
            if (weak.target) |target| {
                if (target.in_old and !target.marked) {
                    weak.target = null;
                    heap.weak_cleared_count += 1;
                }
            }
        }
    }
    var fi: usize = heap.fin_young_len;
    while (fi < heap.fin_len) {
        const entries = heap.finalizers orelse break;
        const entry = entries[fi];
        const target = entry.obj orelse {
            fi += 1;
            continue;
        };
        if (target.in_old and !target.marked) {
            const fn_ptr = entry.fn_ptr;
            const ud = entry.ud;
            const payload = target.payload;
            finRemoveAt(heap, fi);
            target.fin_index = 0xffffffff;
            heap.finalized_count += 1;
            if (fn_ptr) |cb| cb(ud, payload);
        } else {
            fi += 1;
        }
    }
    var prev: ?*Obj = null;
    var cur = heap.old_head;
    while (cur) |obj| {
        const next = obj.link.next_old;
        if (obj.marked) {
            obj.marked = false;
            prev = obj;
        } else {
            if (prev) |p| {
                p.link.next_old = next;
            } else {
                heap.old_head = next;
            }
            const size = objSize(obj.slot_count) orelse @sizeOf(Obj);
            heap.old_count = satSub(heap.old_count, 1);
            heap.old_bytes = satSub(heap.old_bytes, size);
            heap.swept_count += 1;
            heap.swept_bytes += size;
            oldSetRemove(heap, obj);
            heapFree(heap, @ptrCast(obj));
        }
        cur = next;
    }
    processWeakDead(heap);
    var write: usize = 0;
    if (heap.remembered) |rem| {
        var ri: usize = 0;
        while (ri < heap.rem_len) : (ri += 1) {
            const obj = rem[ri];
            if (!obj.in_old) {
                obj.in_remembered = false;
                continue;
            }
            var has_young = false;
            const slots = slotsOf(obj);
            var j: usize = 0;
            while (j < obj.slot_count) : (j += 1) {
                if (slots[j]) |child| {
                    if (!child.in_old) {
                        has_young = true;
                        break;
                    }
                }
            }
            if (has_young) {
                rem[write] = obj;
                write += 1;
                obj.in_remembered = true;
            } else {
                obj.in_remembered = false;
            }
        }
    }
    heap.rem_len = write;
    if (heap.old_set_broken) {
        _ = oldSetRebuild(heap, oldSetWant(heap.old_count));
    }
    if (heap.marking and heap.broken_mark_fast) {
        heap.broken_mark_fast = heap.bitmap_broken or heap.old_set_broken;
        brokenCacheRebuild(heap);
    }
    if (heap.old_threshold != 0) {
        heap.major_trigger = abi.satAdd(heap.old_bytes *| 2, heap.young_cap);
        if (heap.major_trigger < heap.old_threshold) heap.major_trigger = heap.old_threshold;
    }
}

fn majorBegin(heap: *Heap) c_int {
    if (heap.marking) return abi.OK;
    heap.old_ref_len = 0;
    heap.collect_old_refs = true;
    minorCollect(heap);
    heap.collect_old_refs = false;
    if (heap.from) |young_base| {
        var young_off: usize = 0;
        while (young_off < heap.young_used) {
            if (heap.young_used - young_off < @sizeOf(Obj)) break;
            const young_obj: *Obj = @ptrCast(@alignCast(young_base + young_off));
            const young_size = objSize(young_obj.slot_count) orelse break;
            if (young_size == 0 or young_size > heap.young_used - young_off) break;
            young_obj.marked = false;
            young_off += young_size;
        }
    }
    if (heap.bitmap_broken) bitmapRecover(heap);
    if (heap.old_set_broken) {
        heap.old_set_retry_seq = 0;
        oldSetRecover(heap);
    }
    heap.broken_mark_fast = heap.bitmap_broken or heap.old_set_broken;
    if (heap.old_set_broken) oldRangeRecompute(heap);
    brokenCacheRebuild(heap);
    heap.marking = true;
    heap.mark_len = 0;
    heap.mark_overflow = false;
    heap.overflow_active = false;
    heap.overflow_phase = 0;
    heap.overflow_idx = 0;
    heap.overflow_old = null;
    heap.mark_resume_obj = null;
    heap.mark_resume_idx = 0;
    heap.major_count += 1;
    if (heap.roots) |roots| {
        var i: usize = 0;
        while (i < heap.root_len) : (i += 1) {
            pushMark(heap, roots[i].*);
        }
    }
    if (heap.old_refs) |refs| {
        var i: usize = 0;
        while (i < heap.old_ref_len) : (i += 1) {
            refs[i].in_old_refs = false;
            pushMark(heap, refs[i]);
        }
    }
    heap.old_ref_len = 0;
    return abi.OK;
}

fn majorStep(heap: *Heap, budget: usize) bool {
    if (!heap.marking) return true;
    var processed: usize = 0;
    while (true) {
        while (heap.mark_len != 0) {
            if (budget != 0 and processed >= budget) return false;
            const arr = heap.mark_stack orelse {
                heap.mark_len = 0;
                heap.mark_overflow = true;
                break;
            };
            heap.mark_len -= 1;
            const obj = arr[heap.mark_len];
            processed += 1;
            heap.mark_steps += 1;
            var i: usize = 0;
            if (heap.mark_resume_obj == obj) {
                i = heap.mark_resume_idx;
                heap.mark_resume_obj = null;
                heap.mark_resume_idx = 0;
            }
            const slots = slotsOf(obj);
            while (i < obj.slot_count) : (i += 1) {
                pushMark(heap, slots[i]);
                if (i % 32 == 31) {
                    processed += 1;
                    if (budget != 0 and processed >= budget and i + 1 < obj.slot_count) {
                        if (heap.mark_len < heap.mark_cap) {
                            const fresh = heap.mark_stack orelse {
                                heap.mark_overflow = true;
                                return false;
                            };
                            fresh[heap.mark_len] = obj;
                            heap.mark_len += 1;
                            heap.mark_resume_obj = obj;
                            heap.mark_resume_idx = i + 1;
                        } else {
                            heap.mark_overflow = true;
                        }
                        return false;
                    }
                }
            }
        }
        if (heap.mark_overflow and !heap.overflow_active) {
            heap.mark_overflow = false;
            heap.overflow_active = true;
            heap.overflow_phase = 0;
            heap.overflow_idx = 0;
            heap.overflow_old = null;
        }
        if (!heap.overflow_active) break;
        if (budget != 0 and processed >= budget) return false;
        if (heap.overflow_phase == 0) {
            if (heap.roots) |roots| {
                while (heap.overflow_idx < heap.root_len) {
                    if (budget != 0 and processed >= budget) return false;
                    pushMark(heap, roots[heap.overflow_idx].*);
                    heap.overflow_idx += 1;
                    processed += 1;
                }
            }
            heap.overflow_phase = 1;
            heap.overflow_idx = 0;
            continue;
        }
        if (heap.overflow_phase == 1) {
            const from = heap.from orelse {
                if (heap.young_used != 0) {
                    var retain = heap.old_head;
                    while (retain) |robj| {
                        robj.marked = true;
                        retain = robj.link.next_old;
                    }
                    heap.overflow_phase = 2;
                    heap.overflow_old = null;
                    continue;
                }
                heap.overflow_phase = 2;
                heap.overflow_old = heap.old_head;
                continue;
            };
            while (heap.overflow_idx < heap.young_used) {
                if (budget != 0 and processed >= budget) return false;
                if (heap.young_used - heap.overflow_idx < @sizeOf(Obj)) {
                    var retain = heap.old_head;
                    while (retain) |robj| {
                        robj.marked = true;
                        retain = robj.link.next_old;
                    }
                    heap.overflow_idx = heap.young_used;
                    heap.overflow_phase = 2;
                    heap.overflow_old = null;
                    break;
                }
                const yobj: *Obj = @ptrCast(@alignCast(from + heap.overflow_idx));
                const ysize = objSize(yobj.slot_count) orelse 0;
                if (ysize == 0 or ysize > heap.young_used - heap.overflow_idx) {
                    var retain = heap.old_head;
                    while (retain) |robj| {
                        robj.marked = true;
                        retain = robj.link.next_old;
                    }
                    heap.overflow_idx = heap.young_used;
                    heap.overflow_phase = 2;
                    heap.overflow_old = null;
                    break;
                }
                heap.overflow_idx += ysize;
                processed += 1 + yobj.slot_count / 32;
                if (yobj.marked and !yobj.in_old) {
                    const yslots = slotsOf(yobj);
                    var yi: usize = 0;
                    while (yi < yobj.slot_count) : (yi += 1) pushMark(heap, yslots[yi]);
                }
                if (heap.mark_len != 0) break;
            }
            if (heap.mark_len != 0) continue;
            if (heap.overflow_phase == 1) {
                heap.overflow_phase = 2;
                heap.overflow_old = heap.old_head;
            }
            continue;
        }
        var cur = heap.overflow_old;
        while (cur) |obj| {
            if (budget != 0 and processed >= budget) {
                heap.overflow_old = obj;
                return false;
            }
            const next = obj.link.next_old;
            processed += 1 + obj.slot_count / 32;
            if (obj.marked) {
                const slots = slotsOf(obj);
                var i: usize = 0;
                while (i < obj.slot_count) : (i += 1) {
                    pushMark(heap, slots[i]);
                }
            }
            cur = next;
            heap.overflow_old = cur;
            if (heap.mark_len != 0) break;
        }
        if (heap.mark_len != 0) continue;
        if (heap.overflow_old != null) continue;
        heap.overflow_active = false;
        if (!heap.mark_overflow and heap.mark_len == 0) break;
    }
    heap.marking = false;
    heap.broken_mark_fast = false;
    brokenCacheClear(heap);
    heap.overflow_active = false;
    heap.mark_resume_obj = null;
    heap.mark_resume_idx = 0;
    sweepOld(heap);
    return true;
}

fn destroyImpl(heap: *Heap) void {
    const mem = heap.mem;
    var cur = heap.old_head;
    while (cur) |obj| {
        const next = obj.link.next_old;
        heapFree(heap, @ptrCast(obj));
        cur = next;
    }
    if (heap.weaks) |weaks| {
        var i: usize = 0;
        while (i < heap.weak_len) : (i += 1) {
            if (!weaks[i].dead) heapFree(heap, @ptrCast(weaks[i]));
        }
    }
    var dead = heap.weak_dead_head;
    while (dead) |weak| {
        const next = weak.next_dead;
        heapFree(heap, @ptrCast(weak));
        dead = next;
    }
    heapFree(heap, @ptrCast(heap.from));
    heapFree(heap, @ptrCast(heap.to));
    heapFree(heap, @ptrCast(heap.roots));
    heapFree(heap, @ptrCast(heap.root_set));
    heapFree(heap, @ptrCast(heap.old_refs));
    heapFree(heap, @ptrCast(heap.remembered));
    heapFree(heap, @ptrCast(heap.weaks));
    heapFree(heap, @ptrCast(heap.finalizers));
    heapFree(heap, @ptrCast(heap.mark_stack));
    heapFree(heap, @ptrCast(heap.promoted_scratch));
    heapFree(heap, @ptrCast(heap.from_bitmap));
    heapFree(heap, @ptrCast(heap.to_bitmap));
    heapFree(heap, @ptrCast(heap.old_set));
    if (mem) |m| {
        if_mem_free(m, @ptrCast(heap));
    } else {
        c.free(@ptrCast(heap));
    }
}

fn maybeDestroy(heap: *Heap) bool {
    if (!heap.destroy_pending or heap.in_gc or heap.marking) return false;
    destroyImpl(heap);
    return true;
}

fn trimAux(heap: *Heap) usize {
    const before = heapBytes(heap);
    if (heap.root_cap > heap.root_len) {
        if (heap.root_len == 0) {
            heapFree(heap, @ptrCast(heap.roots));
            heap.roots = null;
            heap.root_cap = 0;
            heapFree(heap, @ptrCast(heap.root_set));
            heap.root_set = null;
            heap.root_set_cap = 0;
            heap.root_set_tomb = 0;
        } else if (heapShrink(heap, @ptrCast(heap.roots), heap.root_len * @sizeOf(*?*Obj))) |raw| {
            heap.roots = @ptrCast(@alignCast(raw));
            heap.root_cap = heap.root_len;
        }
    }
    if (heap.old_ref_cap > 0 and heap.old_ref_len == 0) {
        heapFree(heap, @ptrCast(heap.old_refs));
        heap.old_refs = null;
        heap.old_ref_cap = 0;
    }
    if (heap.mark_cap > heap.mark_len) {
        if (heap.mark_len == 0) {
            heapFree(heap, @ptrCast(heap.mark_stack));
            heap.mark_stack = null;
            heap.mark_cap = 0;
        } else if (heapShrink(heap, @ptrCast(heap.mark_stack), heap.mark_len * @sizeOf(*Obj))) |raw| {
            heap.mark_stack = @ptrCast(@alignCast(raw));
            heap.mark_cap = heap.mark_len;
        }
    }
    if (heap.promoted_scratch_cap > 0) {
        heapFree(heap, @ptrCast(heap.promoted_scratch));
        heap.promoted_scratch = null;
        heap.promoted_scratch_cap = 0;
    }
    if (heap.rem_cap > heap.rem_len) {
        if (heap.rem_len == 0) {
            heapFree(heap, @ptrCast(heap.remembered));
            heap.remembered = null;
            heap.rem_cap = 0;
        } else if (heapShrink(heap, @ptrCast(heap.remembered), heap.rem_len * @sizeOf(*Obj))) |raw| {
            heap.remembered = @ptrCast(@alignCast(raw));
            heap.rem_cap = heap.rem_len;
        }
    }
    if (heap.fin_cap > heap.fin_len) {
        if (heap.fin_len == 0) {
            heapFree(heap, @ptrCast(heap.finalizers));
            heap.finalizers = null;
            heap.fin_cap = 0;
        } else if (heapShrink(heap, @ptrCast(heap.finalizers), heap.fin_len * @sizeOf(FinEntry))) |raw| {
            heap.finalizers = @ptrCast(@alignCast(raw));
            heap.fin_cap = heap.fin_len;
        }
    }
    if (heap.weak_cap > heap.weak_len) {
        if (heap.weak_len == 0) {
            heapFree(heap, @ptrCast(heap.weaks));
            heap.weaks = null;
            heap.weak_cap = 0;
        } else if (heapShrink(heap, @ptrCast(heap.weaks), heap.weak_len * @sizeOf(*Weak))) |raw| {
            heap.weaks = @ptrCast(@alignCast(raw));
            heap.weak_cap = heap.weak_len;
        }
    }
    if (heap.root_len == 0) {
        heapFree(heap, @ptrCast(heap.root_set));
        heap.root_set = null;
        heap.root_set_cap = 0;
        heap.root_set_tomb = 0;
    } else {
        var want: usize = 64;
        while (want * 7 < (heap.root_len + 1) * 10) want *= 2;
        if (want < heap.root_set_cap) _ = rootSetRebuild(heap, want);
    }
    if (heap.old_set_broken) {
        _ = oldSetRebuild(heap, oldSetWant(heap.old_count));
    } else if (heap.old_set_cap > 64) {
        const want = oldSetWant(heap.old_set_len);
        if (want < heap.old_set_cap) _ = oldSetRebuild(heap, want);
    }
    if (heap.young_used == 0 and heap.young_cap > 1024 * 1024) {
        const new_cap: usize = 1024 * 1024;
        if (heapAlloc(heap, new_cap)) |new_from| {
            if (heapAlloc(heap, new_cap)) |new_to| {
                heapFree(heap, @ptrCast(heap.from));
                heapFree(heap, @ptrCast(heap.to));
                heap.from = @ptrCast(new_from);
                heap.to = @ptrCast(new_to);
                heap.young_cap = new_cap;
                const new_bm_from = bitmapAlloc(heap, new_cap);
                const new_bm_to = bitmapAlloc(heap, new_cap);
                heapFree(heap, @ptrCast(heap.from_bitmap));
                heapFree(heap, @ptrCast(heap.to_bitmap));
                heap.from_bitmap = new_bm_from;
                heap.to_bitmap = new_bm_to;
                heap.bitmap_cap_bytes = bitmapBytes(new_cap);
                heap.bitmap_broken = new_bm_from == null or new_bm_to == null;
            } else {
                heapFree(heap, new_from);
            }
        }
    }
    bitmapRecover(heap);
    return satSub(before, heapBytes(heap));
}

export fn if_gc_new(young_bytes: usize) callconv(.c) ?*anyopaque {
    return if_gc_new_ex(young_bytes, null, 2, 0, 0);
}

export fn if_gc_new_ex(young_bytes: usize, mem: ?*anyopaque, category: c_int, tab: u32, origin: u32) callconv(.c) ?*anyopaque {
    var cap = young_bytes;
    if (cap < 4096) cap = 4096;
    if (cap > 1024 * 1024 * 1024) return null;
    cap = (cap + 7) & ~@as(usize, 7);
    const raw = if (mem) |m| if_mem_alloc_ex(m, @sizeOf(Heap), 16, category, tab, origin) orelse return null else c.malloc(@sizeOf(Heap)) orelse return null;
    const heap: *Heap = @ptrCast(@alignCast(raw));
    heap.* = .{ .mem = mem, .mem_category = category, .mem_tab = tab, .mem_origin = origin };
    const from_raw = heapAlloc(heap, cap) orelse {
        destroyImpl(heap);
        return null;
    };
    const to_raw = heapAlloc(heap, cap) orelse {
        heap.from = @ptrCast(from_raw);
        heap.young_cap = cap;
        destroyImpl(heap);
        return null;
    };
    heap.from = @ptrCast(from_raw);
    heap.to = @ptrCast(to_raw);
    heap.young_cap = cap;
    heap.from_bitmap = bitmapAlloc(heap, cap);
    heap.to_bitmap = bitmapAlloc(heap, cap);
    heap.bitmap_cap_bytes = bitmapBytes(cap);
    heap.bitmap_broken = heap.from_bitmap == null or heap.to_bitmap == null;
    return @ptrCast(heap);
}

export fn if_gc_destroy(p: ?*anyopaque) callconv(.c) void {
    const heap = heapOf(p) orelse return;
    if (heap.in_gc or heap.marking) {
        heap.destroy_pending = true;
        return;
    }
    destroyImpl(heap);
}





fn allocYoung(heap: *Heap, kind: u32, slot_count: u32, payload: i64, size: usize) ?*Obj {
    const base = heap.from orelse return null;
    const bytes = base + heap.young_used;
    _ = c.memset(bytes, 0, size);
    const obj: *Obj = @ptrCast(@alignCast(bytes));
    obj.* = .{ .kind = @intCast(kind), .slot_count = slot_count, .payload = payload };
    if (!heap.bitmap_broken) bitmapSet(heap.from_bitmap, heap.young_used);
    heap.young_used += size;
    heap.young_count += 1;
    brokenCacheInsert(heap, obj);
    return obj;
}

fn allocOldChecked(heap: *Heap, kind: u32, slot_count: u32, payload: i64, size: usize) ?*Obj {
    if (heap.limit != 0 and abi.satAdd(heapBytes(heap), size) > heap.limit) return null;
    return oldAlloc(heap, kind, slot_count, payload);
}

export fn if_gc_alloc(p: ?*anyopaque, kind: u32, slot_count: u32, payload: i64) callconv(.c) ?*anyopaque {
    const heap = heapOf(p) orelse return null;
    if (kind > 255) {
        heap.failed_count += 1;
        return null;
    }
    if (slot_count > MAX_SLOTS) {
        heap.failed_count += 1;
        return null;
    }
    const size = objSize(slot_count) orelse {
        heap.failed_count += 1;
        return null;
    };
    heap.alloc_count += 1;
    if (shouldInjectGc(heap)) {
        heap.failed_count += 1;
        return null;
    }
    if (heap.in_gc) {
        if (oldAlloc(heap, kind, slot_count, payload)) |obj| return @ptrCast(obj);
        heap.failed_count += 1;
        return null;
    }
    if (heap.marking) {
        _ = majorStep(heap, 64);
        if (maybeDestroy(heap)) return null;
    } else if (heap.old_threshold != 0 and heap.major_trigger != 0 and heap.old_bytes >= heap.major_trigger) {
        _ = majorBegin(heap);
        if (maybeDestroy(heap)) return null;
    }
    if (size <= heap.young_cap) {
        if (heap.young_used + size > heap.young_cap) {
            if (heap.marking) {
                if (allocOldChecked(heap, kind, slot_count, payload, size)) |obj| return @ptrCast(obj);
                _ = majorStep(heap, 0);
                if (maybeDestroy(heap)) return null;
            }
            minorCollect(heap);
            if (maybeDestroy(heap)) return null;
        }
        if (heap.young_used + size <= heap.young_cap) {
            if (allocYoung(heap, kind, slot_count, payload, size)) |obj| return @ptrCast(obj);
            heap.failed_count += 1;
            return null;
        }
    }
    if (allocOldChecked(heap, kind, slot_count, payload, size)) |obj| return @ptrCast(obj);
    if (!heap.marking) {
        minorCollect(heap);
        if (maybeDestroy(heap)) return null;
        if (size <= heap.young_cap and heap.young_used + size <= heap.young_cap) {
            if (allocYoung(heap, kind, slot_count, payload, size)) |obj| return @ptrCast(obj);
        }
        _ = majorBegin(heap);
        _ = majorStep(heap, 0);
        if (maybeDestroy(heap)) return null;
        if (allocOldChecked(heap, kind, slot_count, payload, size)) |obj| return @ptrCast(obj);
        if (size <= heap.young_cap and heap.young_used + size <= heap.young_cap) {
            if (allocYoung(heap, kind, slot_count, payload, size)) |obj| return @ptrCast(obj);
        }
    } else {
        _ = majorStep(heap, 0);
        if (maybeDestroy(heap)) return null;
        minorCollect(heap);
        if (maybeDestroy(heap)) return null;
        if (allocOldChecked(heap, kind, slot_count, payload, size)) |obj| return @ptrCast(obj);
    }
    heap.failed_count += 1;
    return null;
}

export fn if_gc_alloc_leaf(p: ?*anyopaque, payload: i64) callconv(.c) ?*anyopaque {
    return if_gc_alloc(p, 0, 0, payload);
}

export fn if_gc_root_add(p: ?*anyopaque, slot: ?**anyopaque) callconv(.c) c_int {
    const heap = heapOf(p) orelse return abi.ERR_INVALID;
    if (heap.in_gc) return abi.ERR_INVALID;
    const s = slot orelse return abi.ERR_INVALID;
    const obj_slot: *?*Obj = @ptrCast(@alignCast(s));
    if (obj_slot.*) |obj| {
        if (!validObjStrict(heap, obj)) return abi.ERR_INVALID;
    }
    if (rootSetContains(heap, obj_slot)) return abi.OK;
    if (heap.root_len >= 1024 * 1024) return abi.ERR_OOM;
    if (!growPtrArray(heap, *?*Obj, &heap.roots, &heap.root_cap, heap.root_len + 1)) return abi.ERR_OOM;
    const roots = heap.roots orelse return abi.ERR_OOM;
    if (!rootSetInsert(heap, obj_slot, heap.root_len)) return abi.ERR_OOM;
    roots[heap.root_len] = obj_slot;
    heap.root_len += 1;
    if (heap.marking) pushMark(heap, obj_slot.*);
    return abi.OK;
}

export fn if_gc_root_remove(p: ?*anyopaque, slot: ?**anyopaque) callconv(.c) bool {
    const heap = heapOf(p) orelse return false;
    if (heap.in_gc) return false;
    const s = slot orelse return false;
    const obj_slot: *?*Obj = @ptrCast(@alignCast(s));
    const idx = rootSetFind(heap, obj_slot) orelse return false;
    const roots = heap.roots orelse return false;
    if (idx >= heap.root_len or roots[idx] != obj_slot) return false;
    if (heap.marking) pushMark(heap, obj_slot.*);
    rootSetRemove(heap, obj_slot);
    heap.root_len -= 1;
    if (idx != heap.root_len) {
        roots[idx] = roots[heap.root_len];
        rootSetUpdateIndex(heap, roots[idx], idx);
    }
    return true;
}


export fn if_gc_root_count(p: ?*anyopaque) callconv(.c) usize {
    const heap = heapOf(p) orelse return 0;
    return heap.root_len;
}

export fn if_gc_set_slot(p: ?*anyopaque, obj_in: ?*anyopaque, index: u32, value_in: ?*anyopaque) callconv(.c) c_int {
    const heap = heapOf(p) orelse return abi.ERR_INVALID;
    if (heap.in_gc) return abi.ERR_INVALID;
    const obj = objOf(obj_in) orelse return abi.ERR_INVALID;
    if (!validObjStrict(heap, obj)) return abi.ERR_INVALID;
    if (index >= obj.slot_count) return abi.ERR_INVALID;
    const value = objOf(value_in);
    if (value) |v| {
        if (!validObjStrict(heap, v)) return abi.ERR_INVALID;
    }
    if (obj.in_old) {
        if (value) |v| {
            if (!v.in_old and !rememberAdd(heap, obj)) return abi.ERR_OOM;
        }
    }
    const overwritten = slotsOf(obj)[index];
    if (heap.marking) pushMark(heap, overwritten);
    slotsOf(obj)[index] = value;
    if (heap.marking) pushMark(heap, value);
    return abi.OK;
}

export fn if_gc_get_slot(p: ?*anyopaque, obj_in: ?*anyopaque, index: u32) callconv(.c) ?*anyopaque {
    const heap = heapOf(p) orelse return null;
    const obj = objOf(obj_in) orelse return null;
    if (!validObjStrict(heap, obj)) return null;
    if (index >= obj.slot_count) return null;
    const child = slotsOf(obj)[index] orelse return null;
    if (!validObjStrict(heap, child)) return null;
    return @ptrCast(child);
}



export fn if_gc_payload(obj_in: ?*anyopaque) callconv(.c) i64 {
    const obj = objOf(obj_in) orelse return 0;
    return obj.payload;
}

export fn if_gc_set_payload(obj_in: ?*anyopaque, payload: i64) callconv(.c) void {
    const obj = objOf(obj_in) orelse return;
    obj.payload = payload;
}

export fn if_gc_kind(obj_in: ?*anyopaque) callconv(.c) u32 {
    const obj = objOf(obj_in) orelse return 0;
    return obj.kind;
}

export fn if_gc_slot_count(obj_in: ?*anyopaque) callconv(.c) u32 {
    const obj = objOf(obj_in) orelse return 0;
    return obj.slot_count;
}

export fn if_gc_generation(obj_in: ?*anyopaque) callconv(.c) c_int {
    const obj = objOf(obj_in) orelse return -1;
    return if (obj.in_old) 1 else 0;
}

export fn if_gc_age(obj_in: ?*anyopaque) callconv(.c) u32 {
    const obj = objOf(obj_in) orelse return 0;
    return obj.age;
}

export fn if_gc_set_promotion_age(p: ?*anyopaque, age: u32) callconv(.c) void {
    const heap = heapOf(p) orelse return;
    heap.promotion_age = @min(age, 255);
}

export fn if_gc_collect_minor(p: ?*anyopaque) callconv(.c) c_int {
    const heap = heapOf(p) orelse return abi.ERR_INVALID;
    if (heap.marking or heap.in_gc) return abi.ERR_INVALID;
    minorCollect(heap);
    _ = maybeDestroy(heap);
    return abi.OK;
}

export fn if_gc_collect_major(p: ?*anyopaque) callconv(.c) c_int {
    const heap = heapOf(p) orelse return abi.ERR_INVALID;
    if (heap.in_gc) return abi.ERR_INVALID;
    const begin_rc = majorBegin(heap);
    if (begin_rc != abi.OK) return begin_rc;
    if (!majorStep(heap, 0)) return abi.ERR_IO;
    _ = maybeDestroy(heap);
    return abi.OK;
}

export fn if_gc_major_begin(p: ?*anyopaque) callconv(.c) c_int {
    const heap = heapOf(p) orelse return abi.ERR_INVALID;
    if (heap.in_gc) return abi.ERR_INVALID;
    return majorBegin(heap);
}

export fn if_gc_major_step(p: ?*anyopaque, budget: usize) callconv(.c) bool {
    const heap = heapOf(p) orelse return false;
    if (heap.in_gc) return false;
    const done = majorStep(heap, budget);
    if (done) _ = maybeDestroy(heap);
    return done;
}

export fn if_gc_is_marking(p: ?*anyopaque) callconv(.c) bool {
    const heap = heapOf(p) orelse return false;
    return heap.marking;
}

export fn if_gc_weak_new(p: ?*anyopaque, target_in: ?*anyopaque) callconv(.c) ?*anyopaque {
    const heap = heapOf(p) orelse return null;
    if (heap.in_gc) return null;
    if (heap.weak_len >= 1024 * 1024) return null;
    if (objOf(target_in)) |target| {
        if (!validObjStrict(heap, target)) return null;
    }
    const raw = heapAlloc(heap, @sizeOf(Weak)) orelse return null;
    const weak: *Weak = @ptrCast(@alignCast(raw));
    weak.* = .{ .heap = heap, .target = objOf(target_in) };
    if (!growPtrArray(heap, *Weak, &heap.weaks, &heap.weak_cap, heap.weak_len + 1)) {
        heapFree(heap, raw);
        return null;
    }
    const arr = heap.weaks orelse {
        heapFree(heap, raw);
        return null;
    };
    weak.index = heap.weak_len;
    arr[heap.weak_len] = weak;
    heap.weak_len += 1;
    weakReposition(heap, weak);
    return @ptrCast(weak);
}

export fn if_gc_weak_get(weak_in: ?*anyopaque) callconv(.c) ?*anyopaque {
    const q = weak_in orelse return null;
    const weak: *Weak = @ptrCast(@alignCast(q));
    if (weak.dead) return null;
    const target = weak.target orelse return null;
    if (weak.heap) |heap| {
        if (!validObjStrict(heap, target)) {
            weak.target = null;
            weakReposition(heap, weak);
            return null;
        }
    } else return null;
    return @ptrCast(target);
}

export fn if_gc_weak_set(weak_in: ?*anyopaque, target_in: ?*anyopaque) callconv(.c) void {
    const q = weak_in orelse return;
    const weak: *Weak = @ptrCast(@alignCast(q));
    if (weak.dead) return;
    if (weak.heap) |heap| {
        if (heap.in_gc) return;
        if (objOf(target_in)) |target| {
            if (!validObjStrict(heap, target)) {
                weak.target = null;
                weakReposition(heap, weak);
                return;
            }
        }
        weak.target = objOf(target_in);
        weakReposition(heap, weak);
        return;
    }
    weak.target = null;
}

export fn if_gc_weak_free(weak_in: ?*anyopaque) callconv(.c) void {
    const q = weak_in orelse return;
    const weak: *Weak = @ptrCast(@alignCast(q));
    if (weak.dead) return;
    weak.dead = true;
    weak.target = null;
    if (weak.heap) |heap| {
        if (heap.in_gc) {
            weak.next_dead = heap.weak_dead_head;
            heap.weak_dead_head = weak;
            return;
        }
        weakRemoveAt(heap, weak);
        heapFree(heap, @ptrCast(weak));
    } else {
        c.free(@ptrCast(weak));
    }
}

export fn if_gc_set_finalizer(p: ?*anyopaque, obj_in: ?*anyopaque, fn_ptr: ?FinalizerFn, ud: ?*anyopaque) callconv(.c) c_int {
    const heap = heapOf(p) orelse return abi.ERR_INVALID;
    if (heap.in_gc) return abi.ERR_INVALID;
    const obj = objOf(obj_in) orelse return abi.ERR_INVALID;
    if (!validObjStrict(heap, obj)) return abi.ERR_INVALID;
    if (obj.fin_index != 0xffffffff and obj.fin_index < heap.fin_len) {
        const entries = heap.finalizers orelse return abi.ERR_OOM;
        const idx: usize = obj.fin_index;
        if (entries[idx].obj == obj) {
            if (fn_ptr == null) {
                finRemoveAt(heap, idx);
                obj.fin_index = 0xffffffff;
            } else {
                entries[idx].fn_ptr = fn_ptr;
                entries[idx].ud = ud;
            }
            return abi.OK;
        }
        obj.fin_index = 0xffffffff;
    }
    if (fn_ptr == null) return abi.OK;
    if (heap.fin_len >= 1024 * 1024) return abi.ERR_OOM;
    if (!growPtrArray(heap, FinEntry, &heap.finalizers, &heap.fin_cap, heap.fin_len + 1)) return abi.ERR_OOM;
    const entries = heap.finalizers orelse return abi.ERR_OOM;
    entries[heap.fin_len] = .{ .obj = obj, .fn_ptr = fn_ptr, .ud = ud };
    obj.fin_index = @intCast(heap.fin_len);
    heap.fin_len += 1;
    if (isYoung(heap, obj)) {
        finSwap(heap, heap.fin_len - 1, heap.fin_young_len);
        heap.fin_young_len += 1;
    }
    return abi.OK;
}


pub const GcStats = extern struct {
    alloc_count: usize,
    failed_count: usize,
    minor_count: usize,
    major_count: usize,
    copied_count: usize,
    promoted_count: usize,
    reclaimed_young_count: usize,
    swept_count: usize,
    finalized_count: usize,
    weak_cleared_count: usize,
    mark_steps: usize,
    young_used: usize,
    young_capacity: usize,
    young_count: usize,
    old_count: usize,
    old_bytes: usize,
    root_count: usize,
    remembered_count: usize,
};

export fn if_gc_stats(p: ?*anyopaque, out: ?*GcStats) callconv(.c) c_int {
    const heap = heapOf(p) orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    o.* = .{
        .alloc_count = heap.alloc_count,
        .failed_count = heap.failed_count,
        .minor_count = heap.minor_count,
        .major_count = heap.major_count,
        .copied_count = heap.copied_count,
        .promoted_count = heap.promoted_count,
        .reclaimed_young_count = heap.reclaimed_young_count,
        .swept_count = heap.swept_count,
        .finalized_count = heap.finalized_count,
        .weak_cleared_count = heap.weak_cleared_count,
        .mark_steps = heap.mark_steps,
        .young_used = heap.young_used,
        .young_capacity = heap.young_cap,
        .young_count = heap.young_count,
        .old_count = heap.old_count,
        .old_bytes = heap.old_bytes,
        .root_count = heap.root_len,
        .remembered_count = heap.rem_len,
    };
    return abi.OK;
}

export fn if_gc_young_used(p: ?*anyopaque) callconv(.c) usize {
    const heap = heapOf(p) orelse return 0;
    return heap.young_used;
}

export fn if_gc_young_capacity(p: ?*anyopaque) callconv(.c) usize {
    const heap = heapOf(p) orelse return 0;
    return heap.young_cap;
}

export fn if_gc_old_count(p: ?*anyopaque) callconv(.c) usize {
    const heap = heapOf(p) orelse return 0;
    return heap.old_count;
}

export fn if_gc_old_bytes(p: ?*anyopaque) callconv(.c) usize {
    const heap = heapOf(p) orelse return 0;
    return heap.old_bytes;
}

export fn if_gc_remembered_count(p: ?*anyopaque) callconv(.c) usize {
    const heap = heapOf(p) orelse return 0;
    return heap.rem_len;
}

pub const GcStats2 = extern struct {
    swept_bytes: usize,
    reclaimed_young_bytes: usize,
    heap_bytes: usize,
    aux_bytes: usize,
    limit: usize,
    injected_count: usize,
    weak_count: usize,
    finalizer_count: usize,
    marking: bool,
    destroy_pending: bool,
};

export fn if_gc_stats2(p: ?*anyopaque, out: ?*GcStats2) callconv(.c) c_int {
    const heap = heapOf(p) orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    o.* = .{
        .swept_bytes = heap.swept_bytes,
        .reclaimed_young_bytes = heap.reclaimed_young_bytes,
        .heap_bytes = heapBytes(heap),
        .aux_bytes = auxBytes(heap),
        .limit = heap.limit,
        .injected_count = heap.injected_count,
        .weak_count = heap.weak_len,
        .finalizer_count = heap.fin_len,
        .marking = heap.marking,
        .destroy_pending = heap.destroy_pending,
    };
    return abi.OK;
}

export fn if_gc_heap_bytes(p: ?*anyopaque) callconv(.c) usize {
    const heap = heapOf(p) orelse return 0;
    return heapBytes(heap);
}

export fn if_gc_set_limit(p: ?*anyopaque, limit: usize) callconv(.c) void {
    const heap = heapOf(p) orelse return;
    heap.limit = limit;
}

export fn if_gc_limit(p: ?*anyopaque) callconv(.c) usize {
    const heap = heapOf(p) orelse return 0;
    return heap.limit;
}

export fn if_gc_set_old_threshold(p: ?*anyopaque, threshold: usize) callconv(.c) void {
    const heap = heapOf(p) orelse return;
    heap.old_threshold = threshold;
    heap.major_trigger = threshold;
}

export fn if_gc_relieve(p: ?*anyopaque, level: c_int) callconv(.c) usize {
    const heap = heapOf(p) orelse return 0;
    if (heap.in_gc or heap.alloc_depth != 0 or level <= 0) return 0;
    const before = heapBytes(heap);
    if (level == 1) {
        if (!heap.marking) minorCollect(heap);
    } else if (level == 2) {
        _ = majorBegin(heap);
        _ = majorStep(heap, 4096);
    } else {
        const saved_age = heap.promotion_age;
        heap.promotion_age = 1;
        _ = majorBegin(heap);
        _ = majorStep(heap, 0);
        heap.promotion_age = saved_age;
        if (!heap.marking and !heap.in_gc) _ = trimAux(heap);
    }
    const shrunk = satSub(before, heapBytes(heap));
    _ = maybeDestroy(heap);
    return shrunk;
}

export fn if_gc_degrade_cb(ud: ?*anyopaque, stage: c_int, needed: usize) callconv(.c) usize {
    _ = needed;
    const heap = heapOf(ud) orelse return 0;
    if (stage < 3) return if_gc_relieve(ud, 1);
    if (stage == 3) return if_gc_relieve(ud, 2);
    _ = heap;
    return if_gc_relieve(ud, 3);
}

export fn if_gc_set_fail_at(p: ?*anyopaque, n: usize) callconv(.c) void {
    const heap = heapOf(p) orelse return;
    heap.fail_at = n;
}

export fn if_gc_set_fail_every(p: ?*anyopaque, n: usize) callconv(.c) void {
    const heap = heapOf(p) orelse return;
    heap.fail_every = n;
    heap.alloc_seq = 0;
}

export fn if_gc_set_fail_permille(p: ?*anyopaque, permille: u32, seed: u64) callconv(.c) void {
    const heap = heapOf(p) orelse return;
    heap.fail_permille = if (permille > 1000) 1000 else permille;
    if (seed != 0) heap.rng = seed;
}

export fn if_gc_injected_count(p: ?*anyopaque) callconv(.c) usize {
    const heap = heapOf(p) orelse return 0;
    return heap.injected_count;
}

export fn if_gc_accounted_bytes(p: ?*anyopaque) callconv(.c) usize {
    const heap = heapOf(p) orelse return 0;
    return heapBytes(heap);
}

export fn if_gc_is_accounted(p: ?*anyopaque) callconv(.c) bool {
    const heap = heapOf(p) orelse return false;
    return heap.mem != null;
}

export fn if_gc_weak_count(p: ?*anyopaque) callconv(.c) usize {
    const heap = heapOf(p) orelse return 0;
    return heap.weak_len;
}

export fn if_gc_finalizer_count(p: ?*anyopaque) callconv(.c) usize {
    const heap = heapOf(p) orelse return 0;
    return heap.fin_len;
}
