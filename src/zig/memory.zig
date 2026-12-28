const abi = @import("abi.zig");
const c = abi.c;

pub const CAT_COUNT: usize = 8;
pub const STAGE_COUNT: usize = 6;
pub const CAT_GENERIC: c_int = 0;
pub const CAT_DOM: c_int = 1;
pub const CAT_JS: c_int = 2;
pub const CAT_CSS: c_int = 3;
pub const CAT_LAYOUT: c_int = 4;
pub const CAT_IMAGE: c_int = 5;
pub const CAT_CACHE: c_int = 6;
pub const CAT_CODE: c_int = 7;
pub const DEGRADE_DROP_CACHES: c_int = 0;
pub const DEGRADE_IMAGE_DOWNSCALE: c_int = 1;
pub const DEGRADE_FREEZE_BACKGROUND: c_int = 2;
pub const DEGRADE_GC: c_int = 3;
pub const DEGRADE_CODE_CACHE_EVICT: c_int = 4;
pub const DEGRADE_EMERGENCY: c_int = 5;
const MAGIC: u32 = 0x414d454d;
const KIND_HEAP: u32 = 0;
const KIND_RESERVE: u32 = 1;

pub const DegradeFn = *const fn (?*anyopaque, c_int, usize) callconv(.c) usize;

const Header = struct {
    base: ?*anyopaque = null,
    size: usize = 0,
    tab: u32 = 0,
    origin: u32 = 0,
    meta: u64 = 0,
};
fn headerMeta(category: u32, kind: u32) u64 {
    return @as(u64, MAGIC) | (@as(u64, category & 0xff) << 32) | (@as(u64, kind & 0xff) << 40);
}
fn headerMagicOk(h: *const Header) bool {
    return @as(u32, @truncate(h.meta)) == MAGIC;
}
fn headerCategory(h: *const Header) u32 {
    return @intCast((h.meta >> 32) & 0xff);
}
fn headerKind(h: *const Header) u32 {
    return @intCast((h.meta >> 40) & 0xff);
}
fn headerSetMeta(h: *Header, category: u32, kind: u32) void {
    h.meta = headerMeta(category, kind);
}

pub const MAX_EXTRA_DEGRADE: usize = 32;

const DegradeSlot = struct {
    stage: i32 = -1,
    id: u32 = 0,
    fn_ptr: ?DegradeFn = null,
    ud: ?*anyopaque = null,
};

const Entry = struct {
    id: u32 = 0,
    budget: usize = 0,
    used: usize = 0,
    peak: usize = 0,
    count: usize = 0,
};

const Mem = struct {
    global_budget: usize = 0,
    used: usize = 0,
    peak: usize = 0,
    live_count: usize = 0,
    alloc_count: usize = 0,
    free_count: usize = 0,
    failed_count: usize = 0,
    invalid_free_count: usize = 0,
    cat_budget: [CAT_COUNT]usize = .{ 0, 0, 0, 0, 0, 0, 0, 0 },
    cat_used: [CAT_COUNT]usize = .{ 0, 0, 0, 0, 0, 0, 0, 0 },
    cat_peak: [CAT_COUNT]usize = .{ 0, 0, 0, 0, 0, 0, 0, 0 },
    cat_count: [CAT_COUNT]usize = .{ 0, 0, 0, 0, 0, 0, 0, 0 },
    tabs: ?[*]Entry = null,
    tab_len: usize = 0,
    tab_cap: usize = 0,
    origins: ?[*]Entry = null,
    origin_len: usize = 0,
    origin_cap: usize = 0,
    degrade_fn: [STAGE_COUNT]?DegradeFn = .{ null, null, null, null, null, null },
    degrade_ud: [STAGE_COUNT]?*anyopaque = .{ null, null, null, null, null, null },
    degrade_calls: [STAGE_COUNT]usize = .{ 0, 0, 0, 0, 0, 0 },
    degrade_extra: [MAX_EXTRA_DEGRADE]DegradeSlot = @splat(.{}),
    next_degrade_id: u32 = 1,
    degrade_runs: usize = 0,
    in_degrade: bool = false,
    pressure_floor: u32 = 0,
    fail_at: usize = 0,
    fail_every: usize = 0,
    alloc_seq: usize = 0,
    fail_permille: u32 = 0,
    rng: u64 = 0x9e3779b97f4a7c15,
    injected_count: usize = 0,
    reserve: ?[*]u8 = null,
    reserve_cap: usize = 0,
    reserve_used: usize = 0,
    reserve_live: usize = 0,
    reserve_alloc_count: usize = 0,
    reserve_fallback: bool = false,
    reserve_free: ?*Header = null,
    ref_count: usize = 1,
    dying: bool = false,
    global_detached: bool = false,
    reg_next: ?*Mem = null,
    reg_prev: ?*Mem = null,
    reg_seq: u64 = 0,
    live_set: ?[*]?*Header = null,
    live_set_cap: usize = 0,
    live_set_len: usize = 0,
    live_tombstones: usize = 0,
    header_overhead: usize = 0,
    lock: abi.SpinLock = .{},
    lock_owner: usize = 0,
    lock_depth: usize = 0,
    threadsafe: bool = false,
    tab_cache_id: [64]u32 = @splat(0),
    tab_cache_idx: [64]usize = @splat(0),
    origin_cache_id: [64]u32 = @splat(0),
    origin_cache_idx: [64]usize = @splat(0),
};

var mem_registry_head: ?*Mem = null;
var mem_registry_tail: ?*Mem = null;
var mem_registry_seq: u64 = 0;
var mem_registry_count: usize = 0;
var mem_registry_peak_used: usize = 0;
var mem_global_used: usize = 0;
var mem_owner_cache: ?*Mem = null;
var mem_lock: abi.SpinLock = .{};
var mem_seed_counter: usize = 0;

fn memRegistryAdd(mem: *Mem) bool {
    mem_lock.lock();
    defer mem_lock.unlock();
    if (mem_registry_count >= 65536) return false;
    mem_registry_seq += 1;
    if (mem_registry_seq == 0) mem_registry_seq = 1;
    mem.reg_seq = mem_registry_seq;
    mem.reg_next = null;
    mem.reg_prev = mem_registry_tail;
    if (mem_registry_tail) |t| t.reg_next = mem else mem_registry_head = mem;
    mem_registry_tail = mem;
    mem_registry_count += 1;
    return true;
}
fn memRegistryRemove(mem: *Mem) void {
    mem_lock.lock();
    defer mem_lock.unlock();
    if (mem.reg_seq == 0) return;
    mem.reg_seq = 0;
    if (mem.reg_prev) |pr| {
        pr.reg_next = mem.reg_next;
    } else if (mem_registry_head == mem) {
        mem_registry_head = mem.reg_next;
    }
    if (mem.reg_next) |nx| nx.reg_prev = mem.reg_prev else if (mem_registry_tail == mem) mem_registry_tail = mem.reg_prev;
    mem.reg_next = null;
    mem.reg_prev = null;
    if (mem_registry_count > 0) mem_registry_count -= 1;
}
fn memTeardown(mem: *Mem) void {
    if (mem.live_set) |set| {
        var i: usize = 0;
        while (i < mem.live_set_cap) : (i += 1) {
            const h = set[i] orelse continue;
            if (h == liveTombstone()) continue;
            if (headerKind(h) == KIND_HEAP) c.free(h.base);
        }
    }
    c.free(@ptrCast(mem.live_set));
    c.free(@ptrCast(mem.tabs));
    c.free(@ptrCast(mem.origins));
    c.free(@ptrCast(mem.reserve));
    c.free(@ptrCast(mem));
}
fn memRetain(mem: *Mem) bool {
    if (@atomicLoad(bool, &mem.dying, .acquire)) return false;
    const prev = abi.atomicAddUsize(&mem.ref_count, 1);
    if (prev >= (@as(usize, 1) << 60)) {
        _ = abi.atomicSubUsize(&mem.ref_count, 1);
        return false;
    }
    if (@atomicLoad(bool, &mem.dying, .acquire)) {
        memRelease(mem);
        return false;
    }
    return true;
}
fn memRelease(mem: *Mem) void {
    const prev = abi.atomicSubUsize(&mem.ref_count, 1);
    if (prev == 0) {
        _ = abi.atomicAddUsize(&mem.ref_count, 1);
        return;
    }
    if (prev == 1) memTeardown(mem);
}
export fn if_mem_release(p: ?*anyopaque) callconv(.c) void {
    const mem = memOf(p) orelse return;
    memRelease(mem);
}
fn memSnapshotAll(out_count: *usize) ?[*]?*Mem {
    out_count.* = 0;
    var cap: usize = 16;
    while (true) {
        mem_lock.lock();
        const count = mem_registry_count;
        mem_lock.unlock();
        if (count > cap) cap = @min(count, 65536);
        const raw = c.malloc(cap * @sizeOf(?*Mem)) orelse return null;
        const arr: [*]?*Mem = @ptrCast(@alignCast(raw));
        var n: usize = 0;
        var overflow = false;
        mem_lock.lock();
        var cur = mem_registry_head;
        while (cur) |m| : (cur = m.reg_next) {
            if (n >= cap) {
                overflow = true;
                break;
            }
            if (!memRetain(m)) continue;
            arr[n] = m;
            n += 1;
        }
        mem_lock.unlock();
        if (!overflow or cap >= 65536) {
            out_count.* = n;
            return arr;
        }
        var i: usize = 0;
        while (i < n) : (i += 1) {
            if (arr[i]) |m| memRelease(m);
        }
        c.free(raw);
        cap = @min(cap * 2, 65536);
    }
}
fn memSnapshotRelease(arr: ?[*]?*Mem, n: usize) void {
    const a = arr orelse return;
    var i: usize = 0;
    while (i < n) : (i += 1) {
        if (a[i]) |m| memRelease(m);
    }
    c.free(@ptrCast(a));
}
fn memRegistryTotalUsed() usize {
    mem_lock.lock();
    defer mem_lock.unlock();
    if (mem_global_used > mem_registry_peak_used) mem_registry_peak_used = mem_global_used;
    return mem_global_used;
}
fn memGlobalAdd(size: usize) void {
    mem_lock.lock();
    defer mem_lock.unlock();
    mem_global_used = abi.satAdd(mem_global_used, size);
    if (mem_global_used > mem_registry_peak_used) mem_registry_peak_used = mem_global_used;
}
fn memGlobalSub(size: usize) void {
    mem_lock.lock();
    defer mem_lock.unlock();
    mem_global_used = satSub(mem_global_used, size);
}

fn memOf(p: ?*anyopaque) ?*Mem {
    const q = p orelse return null;
    return @ptrCast(@alignCast(q));
}

fn memThreadsafe(mem: *const Mem) bool {
    return @atomicLoad(bool, &mem.threadsafe, .acquire);
}
fn memLock(mem: *Mem) void {
    if (!memThreadsafe(mem)) return;
    const tid = abi.threadId();
    if (abi.atomicLoadUsize(&mem.lock_owner) == tid and mem.lock_depth != 0) {
        if (mem.lock_depth != ~@as(usize, 0)) mem.lock_depth += 1;
        return;
    }
    mem.lock.lock();
    abi.atomicStoreUsize(&mem.lock_owner, tid);
    mem.lock_depth = 1;
}
fn memUnlock(mem: *Mem) void {
    if (!memThreadsafe(mem)) return;
    if (abi.atomicLoadUsize(&mem.lock_owner) != abi.threadId()) return;
    if (mem.lock_depth == 0) return;
    mem.lock_depth -= 1;
    if (mem.lock_depth == 0) {
        abi.atomicStoreUsize(&mem.lock_owner, 0);
        mem.lock.unlock();
    }
}
fn satSub(a: usize, b: usize) usize {
    return if (a >= b) a - b else 0;
}

fn alignUp(v: usize, alignment: usize) ?usize {
    const mask = alignment - 1;
    if (v > ~@as(usize, 0) - mask) return null;
    return (v + mask) & ~mask;
}

fn validAlign(alignment: usize) bool {
    return alignment != 0 and alignment <= 65536 and (alignment & (alignment - 1)) == 0;
}

fn entryFind(list: ?[*]Entry, len: usize, id: u32) ?*Entry {
    const arr = list orelse return null;
    var i: usize = 0;
    while (i < len) : (i += 1) {
        if (arr[i].id == id) return &arr[i];
    }
    return null;
}

const MAX_ENTRIES: usize = 8192;

fn entryFindCached(mem: *Mem, is_tab: bool, id: u32) ?*Entry {
    if (id == 0) return null;
    const list = if (is_tab) mem.tabs else mem.origins;
    const len = if (is_tab) mem.tab_len else mem.origin_len;
    const arr = list orelse return null;
    const slot: usize = @intCast((id *% 2654435761) >> 26);
    const cache_id = if (is_tab) mem.tab_cache_id[slot] else mem.origin_cache_id[slot];
    const cache_idx = if (is_tab) mem.tab_cache_idx[slot] else mem.origin_cache_idx[slot];
    if (cache_id == id and cache_idx < len and arr[cache_idx].id == id) return &arr[cache_idx];
    var i: usize = 0;
    while (i < len) : (i += 1) {
        if (arr[i].id == id) {
            if (is_tab) {
                mem.tab_cache_id[slot] = id;
                mem.tab_cache_idx[slot] = i;
            } else {
                mem.origin_cache_id[slot] = id;
                mem.origin_cache_idx[slot] = i;
            }
            return &arr[i];
        }
    }
    return null;
}

fn entryPruneList(list: ?[*]Entry, len: *usize) usize {
    const arr = list orelse return 0;
    var write: usize = 0;
    var removed: usize = 0;
    var i: usize = 0;
    while (i < len.*) : (i += 1) {
        if (arr[i].used == 0 and arr[i].count == 0 and arr[i].budget == 0) {
            removed += 1;
        } else {
            arr[write] = arr[i];
            write += 1;
        }
    }
    len.* = write;
    return removed;
}

export fn if_mem_prune_entries(p: ?*anyopaque) callconv(.c) usize {
    const mem = memOf(p) orelse return 0;
    memLock(mem);
    defer memUnlock(mem);
    const removed = entryPruneList(mem.tabs, &mem.tab_len) + entryPruneList(mem.origins, &mem.origin_len);
    mem.tab_cache_id = @splat(0);
    mem.origin_cache_id = @splat(0);
    return removed;
}

fn entryEnsure(list: *?[*]Entry, len: *usize, cap: *usize, id: u32) ?*Entry {
    if (entryFind(list.*, len.*, id)) |e| return e;
    if (len.* >= MAX_ENTRIES) {
        _ = entryPruneList(list.*, len);
        if (len.* >= MAX_ENTRIES) return null;
    }
    if (len.* == cap.*) {
        const new_cap: usize = if (cap.* == 0) 8 else cap.* * 2;
        if (new_cap < cap.*) return null;
        if (new_cap > ~@as(usize, 0) / @sizeOf(Entry)) return null;
        const raw = c.realloc(@ptrCast(list.*), new_cap * @sizeOf(Entry)) orelse return null;
        list.* = @ptrCast(@alignCast(raw));
        cap.* = new_cap;
    }
    const arr = list.* orelse return null;
    arr[len.*] = .{ .id = id };
    len.* += 1;
    return &arr[len.* - 1];
}

fn entryEnsureCached(mem: *Mem, is_tab: bool, id: u32) ?*Entry {
    if (entryFindCached(mem, is_tab, id)) |e| return e;
    const e = if (is_tab) entryEnsure(&mem.tabs, &mem.tab_len, &mem.tab_cap, id) else entryEnsure(&mem.origins, &mem.origin_len, &mem.origin_cap, id);
    const entry = e orelse return null;
    const arr = (if (is_tab) mem.tabs else mem.origins) orelse return entry;
    const idx = (@intFromPtr(entry) - @intFromPtr(arr)) / @sizeOf(Entry);
    const slot: usize = @intCast((id *% 2654435761) >> 26);
    if (is_tab) {
        mem.tab_cache_id[slot] = id;
        mem.tab_cache_idx[slot] = idx;
    } else {
        mem.origin_cache_id[slot] = id;
        mem.origin_cache_idx[slot] = idx;
    }
    return entry;
}

fn fitsBudget(used: usize, budget: usize, size: usize) bool {
    if (budget == 0) return true;
    if (used >= budget) return size == 0;
    return size <= budget - used;
}

fn fitsAll(mem: *Mem, size: usize, category: u32, tab: u32, origin: u32) bool {
    if (!fitsBudget(mem.used, mem.global_budget, size)) return false;
    if (category < CAT_COUNT and !fitsBudget(mem.cat_used[category], mem.cat_budget[category], size)) return false;
    if (tab != 0) {
        if (entryFindCached(mem, true, tab)) |e| {
            if (!fitsBudget(e.used, e.budget, size)) return false;
        }
    }
    if (origin != 0) {
        if (entryFindCached(mem, false, origin)) |e| {
            if (!fitsBudget(e.used, e.budget, size)) return false;
        }
    }
    return true;
}

fn runLadder(mem: *Mem, size: usize, category: u32, tab: u32, origin: u32, max_stage: usize) usize {
    return runLadderMode(mem, size, category, tab, origin, max_stage, false);
}

fn ladderSatisfied(mem: *Mem, before: usize, size: usize, category: u32, tab: u32, origin: u32, force: bool) bool {
    if (size == 0) return false;
    if (force) return satSub(before, mem.used) >= size;
    return fitsAll(mem, size, category, tab, origin);
}

fn runLadderMode(mem: *Mem, size: usize, category: u32, tab: u32, origin: u32, max_stage: usize, force: bool) usize {
    if (mem.in_degrade) return 0;
    const before = mem.used;
    const extra_snapshot = mem.degrade_extra;
    mem.in_degrade = true;
    mem.degrade_runs += 1;
    var stage: usize = 0;
    while (stage < STAGE_COUNT and stage <= max_stage) : (stage += 1) {
        if (ladderSatisfied(mem, before, size, category, tab, origin, force)) break;
        if (mem.degrade_fn[stage]) |fn_ptr| {
            mem.degrade_calls[stage] += 1;
            _ = fn_ptr(mem.degrade_ud[stage], @intCast(stage), size);
        }
        for (extra_snapshot) |slot| {
            if (slot.stage != @as(i32, @intCast(stage))) continue;
            if (ladderSatisfied(mem, before, size, category, tab, origin, force)) break;
            var still_registered = false;
            for (mem.degrade_extra) |live| {
                if (live.id == slot.id and live.stage == slot.stage and live.fn_ptr == slot.fn_ptr and live.ud == slot.ud) still_registered = true;
            }
            if (!still_registered) continue;
            if (slot.fn_ptr) |fn_ptr| {
                mem.degrade_calls[stage] += 1;
                _ = fn_ptr(slot.ud, @intCast(stage), size);
            }
        }
    }
    mem.in_degrade = false;
    return satSub(before, mem.used);
}

fn pressureLevel(mem: *Mem) u32 {
    var level = pressureFor(mem.used, mem.global_budget);
    if (mem.pressure_floor > level) level = mem.pressure_floor;
    return level;
}

fn pressureFor(used: usize, budget: usize) u32 {
    if (budget == 0) return 0;
    const u: u128 = used;
    const b: u128 = budget;
    if (u * 100 >= b * 95) return 3;
    if (u * 100 >= b * 85) return 2;
    if (u * 100 >= b * 70) return 1;
    return 0;
}

fn shouldInjectFail(mem: *Mem) bool {
    mem.alloc_seq += 1;
    if (mem.fail_at != 0) {
        mem.fail_at -= 1;
        if (mem.fail_at == 0) {
            mem.injected_count += 1;
            return true;
        }
    }
    if (mem.fail_every != 0 and mem.alloc_seq % mem.fail_every == 0) {
        mem.injected_count += 1;
        return true;
    }
    if (mem.fail_permille != 0) {
        var x = mem.rng;
        x ^= x >> 12;
        x ^= x << 25;
        x ^= x >> 27;
        mem.rng = x;
        const r = (x *% 0x2545f4914f6cdd1d) >> 32;
        if (r % 1000 < mem.fail_permille) {
            mem.injected_count += 1;
            return true;
        }
    }
    return false;
}

fn accountAdd(mem: *Mem, size: usize, category: u32, tab: u32, origin: u32) void {
    mem.used += size;
    if (!mem.global_detached) memGlobalAdd(size);
    if (mem.used > mem.peak) mem.peak = mem.used;
    if (mem_registry_count == 1 and mem.used > mem_registry_peak_used) mem_registry_peak_used = mem.used;
    mem.live_count += 1;
    mem.alloc_count += 1;
    if (category < CAT_COUNT) {
        mem.cat_used[category] += size;
        if (mem.cat_used[category] > mem.cat_peak[category]) mem.cat_peak[category] = mem.cat_used[category];
        mem.cat_count[category] += 1;
    }
    if (tab != 0) {
        if (entryFindCached(mem, true, tab)) |e| {
            e.used += size;
            if (e.used > e.peak) e.peak = e.used;
            e.count += 1;
        }
    }
    if (origin != 0) {
        if (entryFindCached(mem, false, origin)) |e| {
            e.used += size;
            if (e.used > e.peak) e.peak = e.used;
            e.count += 1;
        }
    }
}

fn accountSub(mem: *Mem, size: usize, category: u32, tab: u32, origin: u32) void {
    mem.used = satSub(mem.used, size);
    if (!mem.global_detached) memGlobalSub(size);
    mem.live_count = satSub(mem.live_count, 1);
    mem.free_count += 1;
    if (category < CAT_COUNT) {
        mem.cat_used[category] = satSub(mem.cat_used[category], size);
        mem.cat_count[category] = satSub(mem.cat_count[category], 1);
    }
    if (tab != 0) {
        if (entryFindCached(mem, true, tab)) |e| {
            e.used = satSub(e.used, size);
            e.count = satSub(e.count, 1);
        }
    }
    if (origin != 0) {
        if (entryFindCached(mem, false, origin)) |e| {
            e.used = satSub(e.used, size);
            e.count = satSub(e.count, 1);
        }
    }
}

fn liveTombstone() *Header {
    return @ptrFromInt(16);
}

fn liveHash(h: *Header) usize {
    var x: usize = @intFromPtr(h) >> 4;
    x ^= x >> 16;
    x *%= 2654435761;
    x ^= x >> 13;
    return x;
}

fn liveSetEnsure(mem: *Mem) bool {
    if (mem.live_set_cap != 0 and (mem.live_set_len + mem.live_tombstones + 1) * 10 < mem.live_set_cap * 7) return true;
    const new_cap: usize = if (mem.live_set_cap == 0) 64 else mem.live_set_cap * 2;
    if (new_cap < mem.live_set_cap) return false;
    if (new_cap > ~@as(usize, 0) / @sizeOf(?*Header)) return false;
    const raw = c.calloc(new_cap, @sizeOf(?*Header)) orelse {
        return mem.live_set_cap != 0 and mem.live_set_len + mem.live_tombstones + 1 < mem.live_set_cap;
    };
    const fresh: [*]?*Header = @ptrCast(@alignCast(raw));
    if (mem.live_set) |old| {
        var i: usize = 0;
        while (i < mem.live_set_cap) : (i += 1) {
            if (old[i]) |h| {
                if (h != liveTombstone()) {
                    var idx: usize = liveHash(h) & (new_cap - 1);
                    while (fresh[idx] != null) idx = (idx + 1) & (new_cap - 1);
                    fresh[idx] = h;
                }
            }
        }
        c.free(@ptrCast(old));
    }
    mem.live_set = fresh;
    mem.live_set_cap = new_cap;
    mem.live_tombstones = 0;
    return true;
}

fn liveSetInsert(mem: *Mem, h: *Header) bool {
    const set = mem.live_set orelse return false;
    if (mem.live_set_cap == 0) return false;
    var idx: usize = liveHash(h) & (mem.live_set_cap - 1);
    var probes: usize = 0;
    while (probes < mem.live_set_cap) : (probes += 1) {
        if (set[idx] == null or set[idx] == liveTombstone()) {
            if (set[idx] == liveTombstone()) mem.live_tombstones = satSub(mem.live_tombstones, 1);
            set[idx] = h;
            mem.live_set_len += 1;
            return true;
        }
        idx = (idx + 1) & (mem.live_set_cap - 1);
    }
    return false;
}

fn liveSetFind(mem: *Mem, h: *Header) ?*Header {
    const set = mem.live_set orelse return null;
    if (mem.live_set_cap == 0) return null;
    var idx: usize = liveHash(h) & (mem.live_set_cap - 1);
    var probes: usize = 0;
    while (probes < mem.live_set_cap) : (probes += 1) {
        const cur = set[idx] orelse return null;
        if (cur == h) return cur;
        idx = (idx + 1) & (mem.live_set_cap - 1);
    }
    return null;
}

fn liveSetRemove(mem: *Mem, h: *Header) void {
    const set = mem.live_set orelse return;
    if (mem.live_set_cap == 0) return;
    var idx: usize = liveHash(h) & (mem.live_set_cap - 1);
    var probes: usize = 0;
    while (probes < mem.live_set_cap) : (probes += 1) {
        const cur = set[idx] orelse return;
        if (cur == h) {
            set[idx] = liveTombstone();
            mem.live_set_len = satSub(mem.live_set_len, 1);
            mem.live_tombstones += 1;
            return;
        }
        idx = (idx + 1) & (mem.live_set_cap - 1);
    }
}

fn liveSetResize(mem: *Mem, new_cap: usize) bool {
    if (new_cap < 64 or (new_cap & (new_cap - 1)) != 0) return false;
    if (new_cap > ~@as(usize, 0) / @sizeOf(?*Header)) return false;
    const raw = c.calloc(new_cap, @sizeOf(?*Header)) orelse return false;
    const fresh: [*]?*Header = @ptrCast(@alignCast(raw));
    if (mem.live_set) |old| {
        var i: usize = 0;
        while (i < mem.live_set_cap) : (i += 1) {
            if (old[i]) |h| {
                if (h != liveTombstone()) {
                    var idx: usize = liveHash(h) & (new_cap - 1);
                    while (fresh[idx] != null) idx = (idx + 1) & (new_cap - 1);
                    fresh[idx] = h;
                }
            }
        }
        c.free(@ptrCast(old));
    }
    mem.live_set = fresh;
    mem.live_set_cap = new_cap;
    mem.live_tombstones = 0;
    return true;
}

fn liveSetMaybeShrink(mem: *Mem) void {
    if (mem.live_set_cap > 256 and (mem.live_set_len + mem.live_tombstones) * 8 < mem.live_set_cap) {
        _ = liveSetResize(mem, mem.live_set_cap / 2);
    } else if (mem.live_set_cap >= 64 and mem.live_tombstones > mem.live_set_len and mem.live_tombstones > 64) {
        _ = liveSetResize(mem, mem.live_set_cap);
    }
}


fn reserveAllocRaw(mem: *Mem, size: usize, alignment: usize, category: u32, tab: u32, origin: u32) ?*anyopaque {
    if (!liveSetEnsure(mem)) return null;
    const base = mem.reserve orelse return null;
    const eff_align = if (alignment < @alignOf(Header)) @alignOf(Header) else alignment;
    {
        var prev: ?*Header = null;
        var cur = mem.reserve_free;
        var scanned: usize = 0;
        while (cur) |free_h| {
            scanned += 1;
            if (scanned > 128) break;
            const next: ?*Header = if (free_h.base) |bp| @ptrCast(@alignCast(bp)) else null;
            const block_begin = @intFromPtr(free_h);
            const block_end = block_begin + @sizeOf(Header) + free_h.size;
            const aligned = alignUp(block_begin + @sizeOf(Header), eff_align) orelse block_end;
            if (aligned <= block_end and size <= block_end - aligned) {
                if (prev) |pv| pv.base = @ptrCast(next) else mem.reserve_free = next;
                const ptr: [*]u8 = @ptrFromInt(aligned);
                const h: *Header = @ptrCast(@alignCast(ptr - @sizeOf(Header)));
                const tail_begin = aligned + size;
                h.* = .{ .base = null, .size = size, .tab = tab, .origin = origin, .meta = headerMeta(category, KIND_RESERVE) };
                if (!liveSetInsert(mem, h)) {
                    h.base = @ptrCast(mem.reserve_free);
                    h.meta = 0;
                    h.size = block_end - (@intFromPtr(h) + @sizeOf(Header));
                    mem.reserve_free = h;
                    return null;
                }
                if (block_end > tail_begin + @sizeOf(Header) + 16) {
                    const tail_addr = alignUp(tail_begin, @alignOf(Header)) orelse block_end;
                    if (tail_addr + @sizeOf(Header) + 16 <= block_end) {
                        const tail_h: *Header = @ptrFromInt(tail_addr);
                        tail_h.* = .{ .base = @ptrCast(mem.reserve_free), .size = block_end - (tail_addr + @sizeOf(Header)), .tab = 0, .origin = 0, .meta = 0 };
                        mem.reserve_free = tail_h;
                    }
                }
                mem.reserve_live += 1;
                mem.reserve_alloc_count += 1;
                accountAdd(mem, size, category, tab, origin);
                return @ptrCast(ptr);
            }
            prev = free_h;
            cur = next;
        }
    }
    if (mem.reserve_used > ~@as(usize, 0) - @sizeOf(Header)) return null;
    const start = alignUp(mem.reserve_used + @sizeOf(Header), eff_align) orelse return null;
    if (start > mem.reserve_cap or size > mem.reserve_cap - start) return null;
    const ptr = base + start;
    const h: *Header = @ptrCast(@alignCast(ptr - @sizeOf(Header)));
    h.* = .{
        .base = null,
        .size = size,
        .tab = tab,
        .origin = origin,
        .meta = headerMeta(category, KIND_RESERVE),
    };
    if (!liveSetInsert(mem, h)) return null;
    mem.reserve_used = start + size;
    mem.reserve_live += 1;
    mem.reserve_alloc_count += 1;
    accountAdd(mem, size, category, tab, origin);
    return @ptrCast(ptr);
}

fn allocImpl(mem: *Mem, size_in: usize, alignment_in: usize, category_in: u32, tab: u32, origin: u32) ?*anyopaque {
    return allocImplMode(mem, size_in, alignment_in, category_in, tab, origin, false);
}

fn allocImplMode(mem: *Mem, size_in: usize, alignment_in: usize, category_in: u32, tab: u32, origin: u32, skip_inject: bool) ?*anyopaque {
    return allocImplCredit(mem, size_in, alignment_in, category_in, tab, origin, skip_inject, 0);
}

fn allocImplCredit(mem: *Mem, size_in: usize, alignment_in: usize, category_in: u32, tab: u32, origin: u32, skip_inject: bool, credit: usize) ?*anyopaque {
    memLock(mem);
    defer memUnlock(mem);
    return allocImplCreditInner(mem, size_in, alignment_in, category_in, tab, origin, skip_inject, credit);
}
fn allocImplCreditInner(mem: *Mem, size_in: usize, alignment_in: usize, category_in: u32, tab: u32, origin: u32, skip_inject: bool, credit: usize) ?*anyopaque {
    if (@atomicLoad(bool, &mem.dying, .acquire)) {
        mem.failed_count += 1;
        return null;
    }
    const size: usize = if (size_in == 0) 1 else size_in;
    const alignment: usize = if (alignment_in == 0) 16 else alignment_in;
    const category: u32 = if (category_in < CAT_COUNT) category_in else 0;
    if (!validAlign(alignment) or size > abi.max_alloc) {
        mem.failed_count += 1;
        return null;
    }
    if (!skip_inject and shouldInjectFail(mem)) {
        mem.failed_count += 1;
        return null;
    }
    if (tab != 0 and entryEnsureCached(mem, true, tab) == null) {
        mem.failed_count += 1;
        return null;
    }
    if (origin != 0 and entryEnsureCached(mem, false, origin) == null) {
        mem.failed_count += 1;
        return null;
    }
    const charge: usize = if (credit >= size) 0 else size - credit;
    var ladder_ran = false;
    if (!fitsAll(mem, charge, category, tab, origin) and !mem.in_degrade) {
        _ = runLadder(mem, charge, category, tab, origin, STAGE_COUNT - 1);
        ladder_ran = true;
    }
    if (!fitsAll(mem, charge, category, tab, origin)) {
        if (mem.reserve_fallback) {
            if (reserveAllocRaw(mem, size, alignment, category, tab, origin)) |p| return p;
        }
        mem.failed_count += 1;
        return null;
    }
    const eff_align = if (alignment < @alignOf(Header)) @alignOf(Header) else alignment;
    if (size > ~@as(usize, 0) - @sizeOf(Header) - eff_align) {
        mem.failed_count += 1;
        return null;
    }
    if (!liveSetEnsure(mem)) {
        mem.failed_count += 1;
        return null;
    }
    const total = size + @sizeOf(Header) + eff_align;
    var raw = c.malloc(total);
    if (raw == null and !ladder_ran and !mem.in_degrade) {
        _ = runLadder(mem, charge, category, tab, origin, STAGE_COUNT - 1);
        ladder_ran = true;
        if (fitsAll(mem, charge, category, tab, origin)) raw = c.malloc(total);
    }
    const base_ptr = raw orelse {
        if (mem.reserve_fallback) {
            if (reserveAllocRaw(mem, size, alignment, category, tab, origin)) |p| return p;
        }
        mem.failed_count += 1;
        return null;
    };
    const base_addr = @intFromPtr(base_ptr);
    const aligned_addr = alignUp(base_addr + @sizeOf(Header), eff_align) orelse {
        c.free(base_ptr);
        mem.failed_count += 1;
        return null;
    };
    const ptr: [*]u8 = @ptrFromInt(aligned_addr);
    const h: *Header = @ptrCast(@alignCast(ptr - @sizeOf(Header)));
    h.* = .{
        .base = base_ptr,
        .size = size,
        .tab = tab,
        .origin = origin,
        .meta = headerMeta(category, KIND_HEAP),
    };
    if (!liveSetInsert(mem, h)) {
        c.free(base_ptr);
        mem.failed_count += 1;
        return null;
    }
    mem.header_overhead += (@intFromPtr(h) + @sizeOf(Header)) - base_addr;
    accountAdd(mem, size, category, tab, origin);
    return @ptrCast(ptr);
}

fn headerOf(ptr: *anyopaque) ?*Header {
    const addr = @intFromPtr(ptr);
    if (addr < @sizeOf(Header)) return null;
    if ((addr & (@alignOf(Header) - 1)) != 0) return null;
    const bytes: [*]u8 = @ptrCast(ptr);
    return @ptrCast(@alignCast(bytes - @sizeOf(Header)));
}

fn headerLookup(mem: *Mem, ptr: *anyopaque) ?*Header {
    const cand = headerOf(ptr) orelse return null;
    return liveSetFind(mem, cand);
}

fn freeImpl(mem: *Mem, ptr: ?*anyopaque) void {
    memLock(mem);
    defer memUnlock(mem);
    freeImplInner(mem, ptr);
}
fn freeImplInner(mem: *Mem, ptr: ?*anyopaque) void {
    const p = ptr orelse return;
    const h = headerLookup(mem, p) orelse {
        mem.invalid_free_count += 1;
        return;
    };
    if (!headerMagicOk(h)) {
        mem.invalid_free_count += 1;
        return;
    }
    liveSetRemove(mem, h);
    const base = h.base;
    const kind = headerKind(h);
    const category = headerCategory(h);
    const hsize = h.size;
    const htab = h.tab;
    const horigin = h.origin;
    h.meta = 0;
    if (kind == KIND_HEAP) {
        if (base) |bp| {
            const oh = (@intFromPtr(h) + @sizeOf(Header)) - @intFromPtr(bp);
            mem.header_overhead = satSub(mem.header_overhead, oh);
        }
    }
    accountSub(mem, hsize, category, htab, horigin);
    if (kind == KIND_RESERVE) {
        mem.reserve_live = satSub(mem.reserve_live, 1);
        if (mem.reserve_live == 0) {
            mem.reserve_used = 0;
            mem.reserve_free = null;
        } else {
            h.base = @ptrCast(mem.reserve_free);
            h.size = hsize;
            h.tab = 0;
            h.origin = 0;
            mem.reserve_free = h;
        }
    } else {
        c.free(base);
    }
    liveSetMaybeShrink(mem);
}

export fn if_mem_new(global_budget: usize, reserve_bytes: usize) callconv(.c) ?*anyopaque {
    if (reserve_bytes > abi.max_alloc) return null;
    const raw = c.malloc(@sizeOf(Mem)) orelse return null;
    const mem: *Mem = @ptrCast(@alignCast(raw));
    mem.* = .{};
    mem.global_budget = global_budget;
    if (reserve_bytes != 0) {
        if (c.malloc(reserve_bytes)) |r| {
            mem.reserve = @ptrCast(r);
            mem.reserve_cap = reserve_bytes;
        } else {
            c.free(raw);
            return null;
        }
    }
    if (!memRegistryAdd(mem)) {
        c.free(@ptrCast(mem.reserve));
        c.free(raw);
        return null;
    }
    return @ptrCast(mem);
}

export fn if_mem_destroy_ex(p: ?*anyopaque, out_leaked: ?*usize) callconv(.c) c_int {
    const mem = memOf(p) orelse return abi.ERR_INVALID;
    if (mem.in_degrade) return abi.ERR_INVALID;
    memLock(mem);
    const already = @atomicRmw(bool, &mem.dying, .Xchg, true, .acq_rel);
    if (already) {
        memUnlock(mem);
        return abi.ERR_INVALID;
    }
    const captured_used = mem.used;
    mem.global_detached = true;
    var leaked: usize = 0;
    if (mem.live_set) |set| {
        var i: usize = 0;
        while (i < mem.live_set_cap) : (i += 1) {
            const h = set[i] orelse continue;
            if (h == liveTombstone()) continue;
            leaked = abi.satAdd(leaked, h.size);
        }
    }
    memUnlock(mem);
    mem_lock.lock();
    if (mem_owner_cache == mem) mem_owner_cache = null;
    mem_lock.unlock();
    _ = memRegistryTotalUsed();
    memGlobalSub(captured_used);
    ssoUnregisterMem(@ptrCast(mem));
    memRegistryRemove(mem);
    if (out_leaked) |o| o.* = leaked;
    memRelease(mem);
    return abi.OK;
}
export fn if_mem_destroy(p: ?*anyopaque) callconv(.c) usize {
    const mem = memOf(p) orelse return 0;
    const used_before = mem.used;
    var leaked: usize = 0;
    if (if_mem_destroy_ex(p, &leaked) != abi.OK) return used_before;
    return leaked;
}

export fn if_mem_alloc(p: ?*anyopaque, size: usize, alignment: usize, category: c_int) callconv(.c) ?*anyopaque {
    const mem = memOf(p) orelse return null;
    const cat: u32 = if (category < 0) 0 else @intCast(category);
    return allocImpl(mem, size, alignment, cat, 0, 0);
}

export fn if_mem_alloc_ex(p: ?*anyopaque, size: usize, alignment: usize, category: c_int, tab: u32, origin: u32) callconv(.c) ?*anyopaque {
    const mem = memOf(p) orelse return null;
    const cat: u32 = if (category < 0) 0 else @intCast(category);
    return allocImpl(mem, size, alignment, cat, tab, origin);
}

export fn if_mem_alloc_zero(p: ?*anyopaque, size: usize, alignment: usize, category: c_int) callconv(.c) ?*anyopaque {
    const mem = memOf(p) orelse return null;
    const cat: u32 = if (category < 0) 0 else @intCast(category);
    const ptr = allocImpl(mem, size, alignment, cat, 0, 0) orelse return null;
    _ = c.memset(ptr, 0, if (size == 0) 1 else size);
    return ptr;
}

export fn if_mem_free(p: ?*anyopaque, ptr: ?*anyopaque) callconv(.c) void {
    const mem = memOf(p) orelse return;
    freeImpl(mem, ptr);
}

export fn if_mem_owner_of(ptr: ?*anyopaque) callconv(.c) ?*anyopaque {
    const q = ptr orelse return null;
    var found_mem: ?*Mem = null;
    mem_lock.lock();
    const cached = mem_owner_cache;
    const cached_ok = if (cached) |m| memRetain(m) else false;
    mem_lock.unlock();
    if (cached_ok) {
        const m = cached.?;
        memLock(m);
        const found = if (!@atomicLoad(bool, &m.dying, .acquire)) (if (headerLookup(m, q)) |h| headerMagicOk(h) else false) else false;
        memUnlock(m);
        memRelease(m);
        if (found) return @ptrCast(m);
    }
    var snap_count: usize = 0;
    const snap = memSnapshotAll(&snap_count);
    if (snap) |arr| {
        var i: usize = 0;
        while (i < snap_count) : (i += 1) {
            const m = arr[i] orelse continue;
            if (found_mem == null and m != cached and !@atomicLoad(bool, &m.dying, .acquire)) {
                memLock(m);
                const found = if (!@atomicLoad(bool, &m.dying, .acquire)) (if (headerLookup(m, q)) |h| headerMagicOk(h) else false) else false;
                memUnlock(m);
                if (found and found_mem == null and memRetain(m)) found_mem = m;
            }
        }
        memSnapshotRelease(arr, snap_count);
    }
    if (found_mem) |m| {
        mem_lock.lock();
        if (!@atomicLoad(bool, &m.dying, .acquire)) mem_owner_cache = m;
        mem_lock.unlock();
        memRelease(m);
        return @ptrCast(m);
    }
    return null;
}
export fn if_mem_realloc(p: ?*anyopaque, ptr: ?*anyopaque, new_size: usize) callconv(.c) ?*anyopaque {
    return if_mem_realloc_ex(p, ptr, new_size, 16, 0, 0, 0);
}

export fn if_mem_strdup(p: ?*anyopaque, s: ?[*:0]const u8, category: c_int) callconv(.c) ?[*:0]u8 {
    const mem = memOf(p) orelse return null;
    const str = s orelse return null;
    const n = abi.boundedLen(str, abi.max_cstr_scan) orelse return null;
    const cat: u32 = if (category < 0) 0 else @intCast(category);
    const ptr = allocImpl(mem, n + 1, 1, cat, 0, 0) orelse return null;
    const out: [*]u8 = @ptrCast(ptr);
    _ = c.memcpy(out, str, n + 1);
    return @ptrCast(out);
}

export fn if_mem_set_global_budget(p: ?*anyopaque, budget: usize) callconv(.c) void {
    const mem = memOf(p) orelse return;
    mem.global_budget = budget;
}

export fn if_mem_set_category_budget(p: ?*anyopaque, category: c_int, budget: usize) callconv(.c) c_int {
    const mem = memOf(p) orelse return abi.ERR_INVALID;
    if (category < 0 or category >= CAT_COUNT) return abi.ERR_INVALID;
    mem.cat_budget[@intCast(category)] = budget;
    return abi.OK;
}

export fn if_mem_set_tab_budget(p: ?*anyopaque, tab: u32, budget: usize) callconv(.c) c_int {
    const mem = memOf(p) orelse return abi.ERR_INVALID;
    if (tab == 0) return abi.ERR_INVALID;
    const e = entryEnsureCached(mem, true, tab) orelse return abi.ERR_OOM;
    e.budget = budget;
    return abi.OK;
}

export fn if_mem_set_origin_budget(p: ?*anyopaque, origin: u32, budget: usize) callconv(.c) c_int {
    const mem = memOf(p) orelse return abi.ERR_INVALID;
    if (origin == 0) return abi.ERR_INVALID;
    const e = entryEnsureCached(mem, false, origin) orelse return abi.ERR_OOM;
    e.budget = budget;
    return abi.OK;
}

export fn if_mem_used(p: ?*anyopaque) callconv(.c) usize {
    const mem = memOf(p) orelse return 0;
    return mem.used;
}

export fn if_mem_peak(p: ?*anyopaque) callconv(.c) usize {
    const mem = memOf(p) orelse return 0;
    return mem.peak;
}

fn resetEntryPeaks(list: ?[*]Entry, len: usize) void {
    const arr = list orelse return;
    var i: usize = 0;
    while (i < len) : (i += 1) arr[i].peak = arr[i].used;
}

export fn if_mem_reset_peak(p: ?*anyopaque) callconv(.c) void {
    const mem = memOf(p) orelse return;
    mem.peak = mem.used;
    var i: usize = 0;
    while (i < CAT_COUNT) : (i += 1) mem.cat_peak[i] = mem.cat_used[i];
    resetEntryPeaks(mem.tabs, mem.tab_len);
    resetEntryPeaks(mem.origins, mem.origin_len);
}

export fn if_mem_live_count(p: ?*anyopaque) callconv(.c) usize {
    const mem = memOf(p) orelse return 0;
    return mem.live_count;
}

export fn if_mem_alloc_count(p: ?*anyopaque) callconv(.c) usize {
    const mem = memOf(p) orelse return 0;
    return mem.alloc_count;
}

export fn if_mem_free_count(p: ?*anyopaque) callconv(.c) usize {
    const mem = memOf(p) orelse return 0;
    return mem.free_count;
}

export fn if_mem_failed_count(p: ?*anyopaque) callconv(.c) usize {
    const mem = memOf(p) orelse return 0;
    return mem.failed_count;
}

export fn if_mem_invalid_free_count(p: ?*anyopaque) callconv(.c) usize {
    const mem = memOf(p) orelse return 0;
    return mem.invalid_free_count;
}

export fn if_mem_category_used(p: ?*anyopaque, category: c_int) callconv(.c) usize {
    const mem = memOf(p) orelse return 0;
    if (category < 0 or category >= CAT_COUNT) return 0;
    return mem.cat_used[@intCast(category)];
}

export fn if_mem_category_peak(p: ?*anyopaque, category: c_int) callconv(.c) usize {
    const mem = memOf(p) orelse return 0;
    if (category < 0 or category >= CAT_COUNT) return 0;
    return mem.cat_peak[@intCast(category)];
}

export fn if_mem_category_count(p: ?*anyopaque, category: c_int) callconv(.c) usize {
    const mem = memOf(p) orelse return 0;
    if (category < 0 or category >= CAT_COUNT) return 0;
    return mem.cat_count[@intCast(category)];
}

export fn if_mem_tab_used(p: ?*anyopaque, tab: u32) callconv(.c) usize {
    const mem = memOf(p) orelse return 0;
    const e = entryFind(mem.tabs, mem.tab_len, tab) orelse return 0;
    return e.used;
}

export fn if_mem_tab_peak(p: ?*anyopaque, tab: u32) callconv(.c) usize {
    const mem = memOf(p) orelse return 0;
    const e = entryFind(mem.tabs, mem.tab_len, tab) orelse return 0;
    return e.peak;
}

export fn if_mem_origin_used(p: ?*anyopaque, origin: u32) callconv(.c) usize {
    const mem = memOf(p) orelse return 0;
    const e = entryFind(mem.origins, mem.origin_len, origin) orelse return 0;
    return e.used;
}

export fn if_mem_origin_peak(p: ?*anyopaque, origin: u32) callconv(.c) usize {
    const mem = memOf(p) orelse return 0;
    const e = entryFind(mem.origins, mem.origin_len, origin) orelse return 0;
    return e.peak;
}

export fn if_mem_pressure(p: ?*anyopaque) callconv(.c) c_int {
    const mem = memOf(p) orelse return 0;
    return @intCast(pressureLevel(mem));
}

pub const IllcaMemStats = extern struct {
    used: usize = 0,
    peak: usize = 0,
    budget: usize = 0,
    live_count: usize = 0,
    alloc_count: usize = 0,
    free_count: usize = 0,
    failed_count: usize = 0,
    reserve_used: usize = 0,
    reserve_capacity: usize = 0,
    instance_count: usize = 0,
    category_used: [CAT_COUNT]usize = .{ 0, 0, 0, 0, 0, 0, 0, 0 },
    category_peak: [CAT_COUNT]usize = .{ 0, 0, 0, 0, 0, 0, 0, 0 },
    category_budget: [CAT_COUNT]usize = .{ 0, 0, 0, 0, 0, 0, 0, 0 },
};

fn memFillStats(mem: *Mem, out: *IllcaMemStats) void {
    out.used = abi.satAdd(out.used, mem.used);
    out.peak = abi.satAdd(out.peak, mem.peak);
    out.budget = abi.satAdd(out.budget, mem.global_budget);
    out.live_count = abi.satAdd(out.live_count, mem.live_count);
    out.alloc_count = abi.satAdd(out.alloc_count, mem.alloc_count);
    out.free_count = abi.satAdd(out.free_count, mem.free_count);
    out.failed_count = abi.satAdd(out.failed_count, mem.failed_count);
    out.reserve_used = abi.satAdd(out.reserve_used, mem.reserve_used);
    out.reserve_capacity = abi.satAdd(out.reserve_capacity, mem.reserve_cap);
    var i: usize = 0;
    while (i < CAT_COUNT) : (i += 1) {
        out.category_used[i] = abi.satAdd(out.category_used[i], mem.cat_used[i]);
        out.category_peak[i] = abi.satAdd(out.category_peak[i], mem.cat_peak[i]);
        out.category_budget[i] = abi.satAdd(out.category_budget[i], mem.cat_budget[i]);
    }
}

export fn if_mem_budget(p: ?*anyopaque) callconv(.c) usize {
    const mem = memOf(p) orelse return 0;
    return mem.global_budget;
}

export fn if_mem_stats(p: ?*anyopaque, out: ?*IllcaMemStats) callconv(.c) c_int {
    const mem = memOf(p) orelse return -1;
    const o = out orelse return -1;
    if (!memRetain(mem)) return -1;
    defer memRelease(mem);
    o.* = .{};
    memLock(mem);
    memFillStats(mem, o);
    memUnlock(mem);
    o.instance_count = 1;
    return 0;
}

export fn if_mem_global_stats(out: ?*IllcaMemStats) callconv(.c) c_int {
    const o = out orelse return -1;
    o.* = .{};
    var snap_count: usize = 0;
    const snap = memSnapshotAll(&snap_count);
    if (snap) |arr| {
        var i: usize = 0;
        while (i < snap_count) : (i += 1) {
            const m = arr[i] orelse continue;
            memLock(m);
            memFillStats(m, o);
            memUnlock(m);
        }
        memSnapshotRelease(arr, snap_count);
    }
    o.instance_count = snap_count;
    mem_lock.lock();
    if (o.used > mem_registry_peak_used) mem_registry_peak_used = o.used;
    if (mem_registry_peak_used > o.peak) o.peak = mem_registry_peak_used;
    mem_lock.unlock();
    return 0;
}

export fn if_mem_global_used() callconv(.c) usize {
    return memRegistryTotalUsed();
}

export fn if_mem_global_peak() callconv(.c) usize {
    _ = memRegistryTotalUsed();
    mem_lock.lock();
    defer mem_lock.unlock();
    return mem_registry_peak_used;
}

export fn if_mem_global_reset_peak() callconv(.c) void {
    const total = memRegistryTotalUsed();
    mem_lock.lock();
    mem_registry_peak_used = total;
    mem_lock.unlock();
    var snap_count: usize = 0;
    const snap = memSnapshotAll(&snap_count);
    if (snap) |arr| {
        var idx: usize = 0;
        while (idx < snap_count) : (idx += 1) {
            const m = arr[idx] orelse continue;
            memLock(m);
            m.peak = m.used;
            var i: usize = 0;
            while (i < CAT_COUNT) : (i += 1) m.cat_peak[i] = m.cat_used[i];
            resetEntryPeaks(m.tabs, m.tab_len);
            resetEntryPeaks(m.origins, m.origin_len);
            memUnlock(m);
        }
        memSnapshotRelease(arr, snap_count);
    }
}

export fn if_mem_set_degrade(p: ?*anyopaque, stage: c_int, fn_ptr: ?DegradeFn, ud: ?*anyopaque) callconv(.c) c_int {
    const mem = memOf(p) orelse return abi.ERR_INVALID;
    if (stage < 0 or stage >= STAGE_COUNT) return abi.ERR_INVALID;
    mem.degrade_fn[@intCast(stage)] = fn_ptr;
    mem.degrade_ud[@intCast(stage)] = ud;
    return abi.OK;
}

fn addDegradeSlot(mem: *Mem, stage: c_int, fn_ptr: DegradeFn, ud: ?*anyopaque, id: u32) bool {
    for (&mem.degrade_extra) |*slot| {
        if (slot.stage < 0) {
            slot.* = .{ .stage = stage, .id = id, .fn_ptr = fn_ptr, .ud = ud };
            return true;
        }
    }
    return false;
}

fn allocDegradeId(mem: *Mem) u32 {
    const id = mem.next_degrade_id;
    mem.next_degrade_id += 1;
    if (mem.next_degrade_id == 0) mem.next_degrade_id = 1;
    return id;
}

export fn if_mem_add_degrade(p: ?*anyopaque, stage: c_int, fn_ptr: ?DegradeFn, ud: ?*anyopaque) callconv(.c) u32 {
    const mem = memOf(p) orelse return 0;
    if (stage < 0 or stage >= STAGE_COUNT) return 0;
    const cb = fn_ptr orelse return 0;
    const id = allocDegradeId(mem);
    if (!addDegradeSlot(mem, stage, cb, ud, id)) return 0;
    return id;
}

export fn if_mem_remove_degrade(p: ?*anyopaque, id: u32) callconv(.c) bool {
    const mem = memOf(p) orelse return false;
    if (id == 0) return false;
    var removed = false;
    for (&mem.degrade_extra) |*slot| {
        if (slot.id == id and slot.stage >= 0) {
            slot.* = .{};
            removed = true;
        }
    }
    return removed;
}

export fn if_mem_degrade_handler_count(p: ?*anyopaque, stage: c_int) callconv(.c) usize {
    const mem = memOf(p) orelse return 0;
    if (stage < 0 or stage >= STAGE_COUNT) return 0;
    var count: usize = if (mem.degrade_fn[@intCast(stage)] != null) 1 else 0;
    for (mem.degrade_extra) |slot| {
        if (slot.stage == stage) count += 1;
    }
    return count;
}

export fn if_mem_clear_degrade(p: ?*anyopaque, stage: c_int) callconv(.c) usize {
    const mem = memOf(p) orelse return 0;
    if (stage < 0 or stage >= STAGE_COUNT) return 0;
    var removed: usize = 0;
    if (mem.degrade_fn[@intCast(stage)] != null) {
        mem.degrade_fn[@intCast(stage)] = null;
        mem.degrade_ud[@intCast(stage)] = null;
        removed += 1;
    }
    for (&mem.degrade_extra) |*slot| {
        if (slot.stage == stage) {
            slot.* = .{};
            removed += 1;
        }
    }
    return removed;
}

fn registerDegradePair(mem: *Mem, stage: c_int, also_emergency: bool, fn_ptr: DegradeFn, ud: ?*anyopaque) u32 {
    const id = allocDegradeId(mem);
    if (!addDegradeSlot(mem, stage, fn_ptr, ud, id)) return 0;
    if (also_emergency and stage != DEGRADE_EMERGENCY) {
        if (!addDegradeSlot(mem, DEGRADE_EMERGENCY, fn_ptr, ud, id)) {
            _ = if_mem_remove_degrade(@ptrCast(mem), id);
            return 0;
        }
    }
    return id;
}

export fn if_mem_register_cache_evictor(p: ?*anyopaque, fn_ptr: ?DegradeFn, ud: ?*anyopaque) callconv(.c) u32 {
    const mem = memOf(p) orelse return 0;
    const cb = fn_ptr orelse return 0;
    return registerDegradePair(mem, DEGRADE_DROP_CACHES, true, cb, ud);
}

export fn if_mem_register_image_downscale(p: ?*anyopaque, fn_ptr: ?DegradeFn, ud: ?*anyopaque) callconv(.c) u32 {
    const mem = memOf(p) orelse return 0;
    const cb = fn_ptr orelse return 0;
    return registerDegradePair(mem, DEGRADE_IMAGE_DOWNSCALE, false, cb, ud);
}

export fn if_mem_register_background_freeze(p: ?*anyopaque, fn_ptr: ?DegradeFn, ud: ?*anyopaque) callconv(.c) u32 {
    const mem = memOf(p) orelse return 0;
    const cb = fn_ptr orelse return 0;
    return registerDegradePair(mem, DEGRADE_FREEZE_BACKGROUND, false, cb, ud);
}

export fn if_mem_register_code_cache_evictor(p: ?*anyopaque, fn_ptr: ?DegradeFn, ud: ?*anyopaque) callconv(.c) u32 {
    const mem = memOf(p) orelse return 0;
    const cb = fn_ptr orelse return 0;
    return registerDegradePair(mem, DEGRADE_CODE_CACHE_EVICT, true, cb, ud);
}

extern fn if_gc_degrade_cb(ud: ?*anyopaque, stage: c_int, needed: usize) usize;

export fn if_mem_register_gc(p: ?*anyopaque, gc: ?*anyopaque) callconv(.c) u32 {
    const mem = memOf(p) orelse return 0;
    if (gc == null) return 0;
    return registerDegradePair(mem, DEGRADE_GC, true, if_gc_degrade_cb, gc);
}

export fn if_mem_degrade_calls(p: ?*anyopaque, stage: c_int) callconv(.c) usize {
    const mem = memOf(p) orelse return 0;
    if (stage < 0 or stage >= STAGE_COUNT) return 0;
    return mem.degrade_calls[@intCast(stage)];
}

export fn if_mem_degrade_runs(p: ?*anyopaque) callconv(.c) usize {
    const mem = memOf(p) orelse return 0;
    return mem.degrade_runs;
}

export fn if_mem_relieve(p: ?*anyopaque, needed: usize) callconv(.c) usize {
    const mem = memOf(p) orelse return 0;
    memLock(mem);
    defer memUnlock(mem);
    return runLadderMode(mem, needed, 0, 0, 0, STAGE_COUNT - 1, needed != 0);
}

export fn if_mem_category_pressure(p: ?*anyopaque, category: c_int) callconv(.c) c_int {
    const mem = memOf(p) orelse return 0;
    if (category < 0 or category >= CAT_COUNT) return 0;
    return @intCast(pressureFor(mem.cat_used[@intCast(category)], mem.cat_budget[@intCast(category)]));
}

export fn if_mem_tab_pressure(p: ?*anyopaque, tab: u32) callconv(.c) c_int {
    const mem = memOf(p) orelse return 0;
    const e = entryFind(mem.tabs, mem.tab_len, tab) orelse return 0;
    return @intCast(pressureFor(e.used, e.budget));
}

export fn if_mem_origin_pressure(p: ?*anyopaque, origin: u32) callconv(.c) c_int {
    const mem = memOf(p) orelse return 0;
    const e = entryFind(mem.origins, mem.origin_len, origin) orelse return 0;
    return @intCast(pressureFor(e.used, e.budget));
}

export fn if_mem_alloc_zero_ex(p: ?*anyopaque, size: usize, alignment: usize, category: c_int, tab: u32, origin: u32) callconv(.c) ?*anyopaque {
    const mem = memOf(p) orelse return null;
    const cat: u32 = if (category < 0) 0 else @intCast(category);
    const ptr = allocImpl(mem, size, alignment, cat, tab, origin) orelse return null;
    _ = c.memset(ptr, 0, if (size == 0) 1 else size);
    return ptr;
}

fn memTransferLocked(mem: *Mem, h: *Header, new_cat: u32, tab: u32, origin: u32) bool {
    if (headerCategory(h) == new_cat and h.tab == tab and h.origin == origin) return true;
    if (tab != 0 and entryEnsureCached(mem, true, tab) == null) return false;
    if (origin != 0 and entryEnsureCached(mem, false, origin) == null) return false;
    const size = h.size;
    if (headerCategory(h) < CAT_COUNT) {
        mem.cat_used[headerCategory(h)] = satSub(mem.cat_used[headerCategory(h)], size);
        mem.cat_count[headerCategory(h)] = satSub(mem.cat_count[headerCategory(h)], 1);
    }
    if (h.tab != 0) {
        if (entryFindCached(mem, true, h.tab)) |e| {
            e.used = satSub(e.used, size);
            e.count = satSub(e.count, 1);
        }
    }
    if (h.origin != 0) {
        if (entryFindCached(mem, false, h.origin)) |e| {
            e.used = satSub(e.used, size);
            e.count = satSub(e.count, 1);
        }
    }
    headerSetMeta(h, new_cat, headerKind(h));
    h.tab = tab;
    h.origin = origin;
    mem.cat_used[new_cat] += size;
    if (mem.cat_used[new_cat] > mem.cat_peak[new_cat]) mem.cat_peak[new_cat] = mem.cat_used[new_cat];
    mem.cat_count[new_cat] += 1;
    if (tab != 0) {
        if (entryFindCached(mem, true, tab)) |e| {
            e.used += size;
            if (e.used > e.peak) e.peak = e.used;
            e.count += 1;
        }
    }
    if (origin != 0) {
        if (entryFindCached(mem, false, origin)) |e| {
            e.used += size;
            if (e.used > e.peak) e.peak = e.used;
            e.count += 1;
        }
    }
    return true;
}
export fn if_mem_realloc_ex(p: ?*anyopaque, ptr: ?*anyopaque, new_size: usize, alignment: usize, category: c_int, tab: u32, origin: u32) callconv(.c) ?*anyopaque {
    const mem = memOf(p) orelse return null;
    memLock(mem);
    defer memUnlock(mem);
    const cat: u32 = if (category < 0) 0 else @intCast(category);
    const old = ptr orelse return allocImpl(mem, new_size, alignment, cat, tab, origin);
    const h = headerLookup(mem, old) orelse {
        mem.invalid_free_count += 1;
        return null;
    };
    if (!headerMagicOk(h)) {
        mem.invalid_free_count += 1;
        return null;
    }
    if (new_size == 0) {
        freeImpl(mem, old);
        return null;
    }
    const eff_align = if (alignment == 0) 16 else alignment;
    if (!validAlign(eff_align)) {
        mem.failed_count += 1;
        return null;
    }
    const prev_cat = headerCategory(h);
    const prev_tab = h.tab;
    const prev_origin = h.origin;
    var transferred = false;
    if (category != 0 or tab != 0 or origin != 0) {
        const want_cat: u32 = if (category < 0 or category >= CAT_COUNT) 0 else @intCast(category);
        if (!memTransferLocked(mem, h, want_cat, tab, origin)) {
            mem.failed_count += 1;
            return null;
        }
        transferred = true;
    }
    if (new_size <= h.size and (@intFromPtr(old) & (eff_align - 1)) == 0) {
        if (new_size < h.size) {
            const delta = h.size - new_size;
            mem.used = satSub(mem.used, delta);
            if (!mem.global_detached) memGlobalSub(delta);
            if (headerCategory(h) < CAT_COUNT) mem.cat_used[headerCategory(h)] = satSub(mem.cat_used[headerCategory(h)], delta);
            if (h.tab != 0) {
                if (entryFindCached(mem, true, h.tab)) |e| e.used = satSub(e.used, delta);
            }
            if (h.origin != 0) {
                if (entryFindCached(mem, false, h.origin)) |e| e.used = satSub(e.used, delta);
            }
            h.size = new_size;
        }
        return old;
    }
    if (shouldInjectFail(mem)) {
        if (transferred) _ = memTransferLocked(mem, h, prev_cat, prev_tab, prev_origin);
        mem.failed_count += 1;
        return null;
    }
    const old_size = h.size;
    const hcat = headerCategory(h);
    const htab = h.tab;
    const horigin = h.origin;
    if (headerKind(h) == KIND_HEAP and eff_align <= 16 and new_size >= old_size and new_size <= ~@as(usize, 0) - @sizeOf(Header) - 16) {
        const delta = new_size - old_size;
        if (!fitsAll(mem, delta, hcat, htab, horigin) and !mem.in_degrade) {
            _ = runLadder(mem, delta, hcat, htab, horigin, STAGE_COUNT - 1);
        }
        if (headerLookup(mem, old) != h or !headerMagicOk(h)) return null;
        if (fitsAll(mem, delta, hcat, htab, horigin) and liveSetEnsure(mem)) {
            const old_base = h.base;
            const total = new_size + @sizeOf(Header) + 16;
            if (c.realloc(old_base, total)) |new_base| {
                const aligned_addr = alignUp(@intFromPtr(new_base) + @sizeOf(Header), eff_align) orelse @intFromPtr(new_base) + @sizeOf(Header) + 16;
                const new_ptr: [*]u8 = @ptrFromInt(aligned_addr);
                const old_offset = @intFromPtr(old) - @intFromPtr(old_base);
                const old_data: [*]u8 = @ptrCast(@alignCast(@as([*]u8, @ptrCast(new_base)) + old_offset));
                if (new_ptr != old_data) _ = c.memmove(new_ptr, old_data, old_size);
                const nh: *Header = @ptrCast(@alignCast(new_ptr - @sizeOf(Header)));
                liveSetRemove(mem, h);
                mem.header_overhead = satSub(mem.header_overhead, (@intFromPtr(h) + @sizeOf(Header)) - @intFromPtr(old_base));
                mem.header_overhead += (@intFromPtr(nh) + @sizeOf(Header)) - @intFromPtr(new_base);
                nh.* = .{
                    .base = new_base,
                    .size = new_size,
                    .tab = htab,
                    .origin = horigin,
                    .meta = headerMeta(hcat, KIND_HEAP),
                };
                if (!liveSetInsert(mem, nh)) {
                    _ = liveSetEnsure(mem);
                    if (!liveSetInsert(mem, nh)) {
                        _ = liveSetResize(mem, mem.live_set_cap * 2);
                        _ = liveSetInsert(mem, nh);
                    }
                }
                mem.alloc_count += 1;
                mem.free_count += 1;
                mem.used += delta;
                if (!mem.global_detached) memGlobalAdd(delta);
                if (mem.used > mem.peak) mem.peak = mem.used;
                if (hcat < CAT_COUNT) {
                    mem.cat_used[hcat] += delta;
                    if (mem.cat_used[hcat] > mem.cat_peak[hcat]) mem.cat_peak[hcat] = mem.cat_used[hcat];
                }
                if (htab != 0) {
                    if (entryFindCached(mem, true, htab)) |e| {
                        e.used += delta;
                        if (e.used > e.peak) e.peak = e.used;
                    }
                }
                if (horigin != 0) {
                    if (entryFindCached(mem, false, horigin)) |e| {
                        e.used += delta;
                        if (e.used > e.peak) e.peak = e.used;
                    }
                }
                return @ptrCast(new_ptr);
            }
        }
    }
    const fresh = allocImplCredit(mem, new_size, eff_align, hcat, htab, horigin, true, old_size) orelse {
        if (transferred and headerLookup(mem, old) == h and headerMagicOk(h)) {
            _ = memTransferLocked(mem, h, prev_cat, prev_tab, prev_origin);
        }
        return null;
    };
    if (headerLookup(mem, old) != h) return fresh;
    _ = c.memcpy(fresh, old, if (old_size < new_size) old_size else new_size);
    freeImpl(mem, old);
    return fresh;
}

export fn if_mem_strdup_ex(p: ?*anyopaque, s: ?[*:0]const u8, category: c_int, tab: u32, origin: u32) callconv(.c) ?[*:0]u8 {
    const mem = memOf(p) orelse return null;
    const str = s orelse return null;
    const n = abi.boundedLen(str, abi.max_cstr_scan) orelse return null;
    const cat: u32 = if (category < 0) 0 else @intCast(category);
    const ptr = allocImpl(mem, n + 1, 1, cat, tab, origin) orelse return null;
    const out: [*]u8 = @ptrCast(ptr);
    _ = c.memcpy(out, str, n + 1);
    return @ptrCast(out);
}

export fn if_mem_strndup_ex(p: ?*anyopaque, s: ?[*]const u8, len: usize, category: c_int, tab: u32, origin: u32) callconv(.c) ?[*:0]u8 {
    const mem = memOf(p) orelse return null;
    const str = s orelse return null;
    if (len == ~@as(usize, 0)) return null;
    const cat: u32 = if (category < 0) 0 else @intCast(category);
    const ptr = allocImpl(mem, len + 1, 1, cat, tab, origin) orelse return null;
    const out: [*]u8 = @ptrCast(ptr);
    if (len != 0) _ = c.memcpy(out, str, len);
    out[len] = 0;
    return @ptrCast(out);
}

export fn if_mem_signal_pressure(p: ?*anyopaque, level: c_int) callconv(.c) usize {
    const mem = memOf(p) orelse return 0;
    memLock(mem);
    defer memUnlock(mem);
    var lv: u32 = 0;
    if (level > 0) lv = @intCast(level);
    if (lv > 3) lv = 3;
    mem.pressure_floor = lv;
    if (lv == 0) return 0;
    const max_stage: usize = switch (lv) {
        1 => 1,
        2 => 3,
        else => STAGE_COUNT - 1,
    };
    return runLadder(mem, 0, 0, 0, 0, max_stage);
}

export fn if_mem_set_fail_at(p: ?*anyopaque, n: usize) callconv(.c) void {
    const mem = memOf(p) orelse return;
    mem.fail_at = n;
}

export fn if_mem_set_fail_every(p: ?*anyopaque, n: usize) callconv(.c) void {
    const mem = memOf(p) orelse return;
    mem.fail_every = n;
    mem.alloc_seq = 0;
}

export fn if_mem_set_fail_permille(p: ?*anyopaque, permille: u32, seed: u64) callconv(.c) void {
    const mem = memOf(p) orelse return;
    mem.fail_permille = if (permille > 1000) 1000 else permille;
    if (seed != 0) mem.rng = seed;
}

export fn if_mem_injected_count(p: ?*anyopaque) callconv(.c) usize {
    const mem = memOf(p) orelse return 0;
    return mem.injected_count;
}

export fn if_mem_reserve_alloc(p: ?*anyopaque, size_in: usize, alignment_in: usize) callconv(.c) ?*anyopaque {
    const mem = memOf(p) orelse return null;
    memLock(mem);
    defer memUnlock(mem);
    const size: usize = if (size_in == 0) 1 else size_in;
    const alignment: usize = if (alignment_in == 0) 16 else alignment_in;
    if (!validAlign(alignment)) return null;
    if (shouldInjectFail(mem)) {
        mem.failed_count += 1;
        return null;
    }
    return reserveAllocRaw(mem, size, alignment, 0, 0, 0);
}

export fn if_mem_overhead_bytes(p: ?*anyopaque) callconv(.c) usize {
    const mem = memOf(p) orelse return 0;
    var total: usize = @sizeOf(Mem) + mem.reserve_cap + mem.header_overhead;
    total += mem.tab_cap * @sizeOf(Entry);
    total += mem.origin_cap * @sizeOf(Entry);
    total += mem.live_set_cap * @sizeOf(?*Header);
    return total;
}

export fn if_mem_sso_registry_bytes() callconv(.c) usize {
    return abi.satAdd(sso_mem_registry_cap *| (@sizeOf(?*anyopaque) + @sizeOf(u16)), sso_index_cap *| @sizeOf(u32));
}

export fn if_mem_category_budget(p: ?*anyopaque, category: c_int) callconv(.c) usize {
    const mem = memOf(p) orelse return 0;
    if (category < 0 or category >= CAT_COUNT) return 0;
    return mem.cat_budget[@intCast(category)];
}

export fn if_mem_tab_budget(p: ?*anyopaque, tab: u32) callconv(.c) usize {
    const mem = memOf(p) orelse return 0;
    const e = entryFind(mem.tabs, mem.tab_len, tab) orelse return 0;
    return e.budget;
}

export fn if_mem_origin_budget(p: ?*anyopaque, origin: u32) callconv(.c) usize {
    const mem = memOf(p) orelse return 0;
    const e = entryFind(mem.origins, mem.origin_len, origin) orelse return 0;
    return e.budget;
}

export fn if_mem_reserve_used(p: ?*anyopaque) callconv(.c) usize {
    const mem = memOf(p) orelse return 0;
    return mem.reserve_used;
}

export fn if_mem_reserve_capacity(p: ?*anyopaque) callconv(.c) usize {
    const mem = memOf(p) orelse return 0;
    return mem.reserve_cap;
}

export fn if_mem_reserve_live(p: ?*anyopaque) callconv(.c) usize {
    const mem = memOf(p) orelse return 0;
    return mem.reserve_live;
}

export fn if_mem_set_reserve_fallback(p: ?*anyopaque, enabled: bool) callconv(.c) void {
    const mem = memOf(p) orelse return;
    mem.reserve_fallback = enabled;
}

export fn if_mem_reserve_reset(p: ?*anyopaque) callconv(.c) c_int {
    const mem = memOf(p) orelse return abi.ERR_INVALID;
    if (mem.reserve_live != 0) return abi.ERR_INVALID;
    mem.reserve_used = 0;
    mem.reserve_free = null;
    return abi.OK;
}

fn cacheAlloc(mem: ?*anyopaque, category: c_int, tab: u32, origin: u32, size: usize, alignment: usize) ?*anyopaque {
    if (mem) |m| return if_mem_alloc_ex(m, size, alignment, category, tab, origin);
    return c.malloc(size);
}
fn cacheAllocZero(mem: ?*anyopaque, category: c_int, tab: u32, origin: u32, size: usize, alignment: usize) ?*anyopaque {
    if (mem) |m| return if_mem_alloc_zero_ex(m, size, alignment, category, tab, origin);
    const raw = c.malloc(size) orelse return null;
    _ = c.memset(raw, 0, size);
    return raw;
}
fn cacheFree(mem: ?*anyopaque, ptr: ?*anyopaque) void {
    if (ptr == null) return;
    if (mem) |m| {
        if_mem_free(m, ptr);
    } else {
        c.free(ptr);
    }
}
fn cacheRealloc(mem: ?*anyopaque, category: c_int, tab: u32, origin: u32, ptr: ?*anyopaque, size: usize) ?*anyopaque {
    if (mem) |m| return if_mem_realloc_ex(m, ptr, size, 16, category, tab, origin);
    return c.realloc(ptr, size);
}

const Pool = struct {
    mem: ?*anyopaque = null,
    category: c_int = CAT_CACHE,
    tab: u32 = 0,
    origin: u32 = 0,
    elem_size: usize = 0,
    stride: usize = 0,
    cap: usize = 0,
    data_cap: usize = 0,
    gen_cap: usize = 0,
    alive_cap: usize = 0,
    free_cap: usize = 0,
    count: usize = 0,
    data: ?[*]u8 = null,
    generations: ?[*]u32 = null,
    alive: ?[*]u8 = null,
    free_stack: ?[*]u32 = null,
    free_len: usize = 0,
    next_fresh: usize = 0,
    gen_start: u32 = 1,
    gen_exhausted: bool = false,
};

const POOL_MAX_CAP: usize = 0xfffff;

fn poolOf(p: ?*anyopaque) ?*Pool {
    const q = p orelse return null;
    return @ptrCast(@alignCast(q));
}

fn poolGrow(pool: *Pool) bool {
    if (pool.gen_exhausted) return false;
    if (pool.cap >= POOL_MAX_CAP) return false;
    var new_cap: usize = if (pool.cap == 0) 16 else pool.cap * 2;
    if (new_cap > POOL_MAX_CAP) new_cap = POOL_MAX_CAP;
    if (new_cap <= pool.cap) return false;
    if (pool.stride != 0 and new_cap > ~@as(usize, 0) / pool.stride) return false;
    const data_raw = cacheRealloc(pool.mem, pool.category, pool.tab, pool.origin, @ptrCast(pool.data), new_cap * pool.stride) orelse return false;
    pool.data = @ptrCast(data_raw);
    pool.data_cap = new_cap;
    const gen_raw = cacheRealloc(pool.mem, pool.category, pool.tab, pool.origin, @ptrCast(pool.generations), new_cap * @sizeOf(u32)) orelse return false;
    pool.generations = @ptrCast(@alignCast(gen_raw));
    pool.gen_cap = new_cap;
    const alive_raw = cacheRealloc(pool.mem, pool.category, pool.tab, pool.origin, @ptrCast(pool.alive), new_cap) orelse return false;
    pool.alive = @ptrCast(alive_raw);
    pool.alive_cap = new_cap;
    const free_raw = cacheRealloc(pool.mem, pool.category, pool.tab, pool.origin, @ptrCast(pool.free_stack), new_cap * @sizeOf(u32)) orelse return false;
    pool.free_stack = @ptrCast(@alignCast(free_raw));
    pool.free_cap = new_cap;
    const gens = pool.generations orelse return false;
    const alive = pool.alive orelse return false;
    var i = pool.cap;
    while (i < new_cap) : (i += 1) {
        gens[i] = pool.gen_start;
        alive[i] = 0;
    }
    pool.cap = new_cap;
    return true;
}

fn poolDecode(pool: *Pool, handle: u32) ?usize {
    if (handle == 0) return null;
    const idx_plus = handle & 0xfffff;
    if (idx_plus == 0) return null;
    const idx: usize = idx_plus - 1;
    if (idx >= pool.cap) return null;
    const gen = handle >> 20;
    const gens = pool.generations orelse return null;
    const alive = pool.alive orelse return null;
    if (alive[idx] != 1) return null;
    if (gens[idx] != gen) return null;
    return idx;
}

export fn if_pool_new(elem_size: usize) callconv(.c) ?*anyopaque {
    return if_pool_new_ex(elem_size, null, CAT_CACHE, 0, 0);
}

export fn if_pool_new_ex(elem_size: usize, mem: ?*anyopaque, category: c_int, tab: u32, origin: u32) callconv(.c) ?*anyopaque {
    return if_pool_new_aligned(elem_size, 16, mem, category, tab, origin);
}
export fn if_pool_new_aligned(elem_size: usize, alignment: usize, mem: ?*anyopaque, category: c_int, tab: u32, origin: u32) callconv(.c) ?*anyopaque {
    if (elem_size == 0 or elem_size > abi.max_alloc) return null;
    const align_eff: usize = if (alignment == 0) 16 else alignment;
    if (!validAlign(align_eff)) return null;
    const stride = alignUp(elem_size, align_eff) orelse return null;
    const raw = cacheAlloc(mem, category, tab, origin, @sizeOf(Pool), 16) orelse return null;
    const pool: *Pool = @ptrCast(@alignCast(raw));
    pool.* = .{ .mem = mem, .category = category, .tab = tab, .origin = origin, .elem_size = elem_size, .stride = stride };
    return @ptrCast(pool);
}

export fn if_pool_destroy(p: ?*anyopaque) callconv(.c) void {
    const pool = poolOf(p) orelse return;
    const mem = pool.mem;
    cacheFree(mem, @ptrCast(pool.data));
    cacheFree(mem, @ptrCast(pool.generations));
    cacheFree(mem, @ptrCast(pool.alive));
    cacheFree(mem, @ptrCast(pool.free_stack));
    cacheFree(mem, @ptrCast(pool));
}

export fn if_pool_bytes(p: ?*anyopaque) callconv(.c) usize {
    const pool = poolOf(p) orelse return 0;
    var total: usize = @sizeOf(Pool);
    total = abi.satAdd(total, pool.data_cap *| pool.stride);
    total = abi.satAdd(total, pool.gen_cap *| @sizeOf(u32));
    total = abi.satAdd(total, pool.alive_cap);
    total = abi.satAdd(total, pool.free_cap *| @sizeOf(u32));
    return total;
}

export fn if_pool_trim(p: ?*anyopaque) callconv(.c) usize {
    const pool = poolOf(p) orelse return 0;
    if (pool.cap == 0) return 0;
    const before = if_pool_bytes(p);
    if (pool.count == 0) {
        cacheFree(pool.mem, @ptrCast(pool.data));
        cacheFree(pool.mem, @ptrCast(pool.generations));
        cacheFree(pool.mem, @ptrCast(pool.alive));
        cacheFree(pool.mem, @ptrCast(pool.free_stack));
        pool.data = null;
        pool.generations = null;
        pool.alive = null;
        pool.free_stack = null;
        pool.cap = 0;
        pool.data_cap = 0;
        pool.gen_cap = 0;
        pool.alive_cap = 0;
        pool.free_cap = 0;
        pool.free_len = 0;
        pool.next_fresh = 0;
        pool.gen_start += 1;
        if (pool.gen_start > 0xfff) {
            pool.gen_start = 0xfff;
            pool.gen_exhausted = true;
        }
        return satSub(before, if_pool_bytes(p));
    }
    var highest: usize = 0;
    if (pool.alive) |alive_arr| {
        var hi = pool.cap;
        while (hi > 0) {
            hi -= 1;
            if (alive_arr[hi] == 1) {
                highest = hi + 1;
                break;
            }
        }
    }
    var want: usize = 16;
    while (want < highest) want *= 2;
    if (want >= pool.cap) return 0;
    if (pool.free_stack) |stack| {
        var fw: usize = 0;
        var fr: usize = 0;
        while (fr < pool.free_len) : (fr += 1) {
            if (stack[fr] < want) {
                stack[fw] = stack[fr];
                fw += 1;
            }
        }
        pool.free_len = fw;
    }
    if (pool.next_fresh > want) pool.next_fresh = want;
    pool.gen_start += 1;
    if (pool.gen_start > 0xfff) {
        pool.gen_start = 0xfff;
        pool.gen_exhausted = true;
    }
    if (cacheRealloc(pool.mem, pool.category, pool.tab, pool.origin, @ptrCast(pool.data), want * pool.stride)) |raw| {
        pool.data = @ptrCast(raw);
        pool.data_cap = want;
    } else return 0;
    if (cacheRealloc(pool.mem, pool.category, pool.tab, pool.origin, @ptrCast(pool.generations), want * @sizeOf(u32))) |raw| {
        pool.generations = @ptrCast(@alignCast(raw));
        pool.gen_cap = want;
    }
    if (cacheRealloc(pool.mem, pool.category, pool.tab, pool.origin, @ptrCast(pool.alive), want)) |raw| {
        pool.alive = @ptrCast(raw);
        pool.alive_cap = want;
    }
    if (cacheRealloc(pool.mem, pool.category, pool.tab, pool.origin, @ptrCast(pool.free_stack), want * @sizeOf(u32))) |raw| {
        pool.free_stack = @ptrCast(@alignCast(raw));
        pool.free_cap = want;
    }
    pool.cap = @min(@min(pool.data_cap, pool.gen_cap), @min(pool.alive_cap, pool.free_cap));
    return satSub(before, if_pool_bytes(p));
}

export fn if_pool_degrade_cb(ud: ?*anyopaque, stage: c_int, needed: usize) callconv(.c) usize {
    _ = stage;
    _ = needed;
    return if_pool_trim(ud);
}

export fn if_pool_alloc(p: ?*anyopaque) callconv(.c) u32 {
    const pool = poolOf(p) orelse return 0;
    if (pool.free_len != 0 and (pool.free_stack == null or pool.alive == null or pool.generations == null or pool.data == null)) return 0;
    var idx: ?usize = null;
    while (pool.free_len != 0) {
        pool.free_len -= 1;
        const stack = pool.free_stack orelse return 0;
        const cand: usize = stack[pool.free_len];
        const alive0 = pool.alive orelse return 0;
        if (cand < pool.cap and alive0[cand] == 0) {
            idx = cand;
            break;
        }
    }
    if (idx == null) {
        if (pool.next_fresh >= pool.cap) {
            if (!poolGrow(pool)) {
                if (pool.count != 0) return 0;
                _ = if_pool_trim(p);
                if (pool.next_fresh >= pool.cap and !poolGrow(pool)) return 0;
            }
        }
        while (pool.next_fresh < pool.cap) {
            const cand = pool.next_fresh;
            pool.next_fresh += 1;
            const alive_c = pool.alive orelse return 0;
            if (alive_c[cand] == 0) {
                idx = cand;
                break;
            }
        }
        if (idx == null) {
            if (!poolGrow(pool)) return 0;
            idx = pool.next_fresh;
            pool.next_fresh += 1;
        }
    }
    const slot = idx.?;
    const alive = pool.alive orelse return 0;
    const gens = pool.generations orelse return 0;
    const data = pool.data orelse return 0;
    if (slot >= pool.cap or alive[slot] != 0) return 0;
    const idx2 = slot;
    alive[idx2] = 1;
    pool.count += 1;
    _ = c.memset(data + idx2 * pool.stride, 0, pool.elem_size);
    return (gens[idx2] << 20) | @as(u32, @intCast(idx2 + 1));
}

export fn if_pool_get(p: ?*anyopaque, handle: u32) callconv(.c) ?*anyopaque {
    const pool = poolOf(p) orelse return null;
    const idx = poolDecode(pool, handle) orelse return null;
    const data = pool.data orelse return null;
    return @ptrCast(data + idx * pool.stride);
}

export fn if_pool_free(p: ?*anyopaque, handle: u32) callconv(.c) bool {
    const pool = poolOf(p) orelse return false;
    const idx = poolDecode(pool, handle) orelse return false;
    const alive = pool.alive orelse return false;
    const gens = pool.generations orelse return false;
    const stack = pool.free_stack orelse return false;
    const gen = gens[idx] + 1;
    if (gen > 0xfff or gen == 0) {
        alive[idx] = 2;
        gens[idx] = 0;
    } else {
        alive[idx] = 0;
        gens[idx] = gen;
        if (pool.free_len < pool.cap) {
            stack[pool.free_len] = @intCast(idx);
            pool.free_len += 1;
        }
    }
    pool.count = satSub(pool.count, 1);
    if (pool.count == 0 and pool.cap >= 4096) _ = if_pool_trim(p);
    return true;
}

export fn if_pool_count(p: ?*anyopaque) callconv(.c) usize {
    const pool = poolOf(p) orelse return 0;
    return pool.count;
}

export fn if_pool_capacity(p: ?*anyopaque) callconv(.c) usize {
    const pool = poolOf(p) orelse return 0;
    return pool.cap;
}

export fn if_pool_elem_size(p: ?*anyopaque) callconv(.c) usize {
    const pool = poolOf(p) orelse return 0;
    return pool.elem_size;
}

pub const PoolIterFn = *const fn (u32, ?*anyopaque, ?*anyopaque) callconv(.c) void;

export fn if_pool_foreach(p: ?*anyopaque, fn_ptr: ?PoolIterFn, ud: ?*anyopaque) callconv(.c) void {
    const pool = poolOf(p) orelse return;
    const cb = fn_ptr orelse return;
    const limit = pool.next_fresh;
    const cap0 = pool.cap;
    const data0 = pool.data;
    const alive0 = pool.alive;
    const gens0 = pool.generations;
    var i: usize = 0;
    while (i < limit and i < pool.cap) : (i += 1) {
        if (pool.cap != cap0 or pool.data != data0 or pool.alive != alive0 or pool.generations != gens0) return;
        const alive = pool.alive orelse return;
        const gens = pool.generations orelse return;
        const data = pool.data orelse return;
        if (alive[i] == 1) {
            const handle = (gens[i] << 20) | @as(u32, @intCast(i + 1));
            cb(handle, @ptrCast(data + i * pool.stride), ud);
        }
    }
}

fn hashBytes(data: [*]const u8, len: usize) u32 {
    return hashBytesSeed(0, data, len);
}
fn hashBytesSeed(seed: u64, data: [*]const u8, len: usize) u32 {
    const h64 = abi.hashBytes(seed, data[0..len]);
    var h: u32 = @truncate(h64 ^ (h64 >> 32));
    if (h == 0) h = 1;
    return h;
}
fn cacheSeedFor(ptr: *anyopaque) u64 {
    const n = abi.atomicAddUsize(&mem_seed_counter, 1);
    var seed = @as(u64, @intCast(n)) *% 0x9e3779b97f4a7c15;
    seed ^= @intFromPtr(ptr);
    seed ^= @bitCast(abi.nowNs());
    seed ^= seed >> 33;
    seed *%= 0xff51afd7ed558ccd;
    seed ^= seed >> 33;
    return seed;
}

const InternEntry = struct {
    hash: u32 = 0,
    len: u32 = 0,
    id: u32 = 0,
    str: ?[*]u8 = null,
};

const InternBlock = struct {
    next: ?*InternBlock = null,
    cap: usize = 0,
    used: usize = 0,
};
const Intern = struct {
    mem: ?*anyopaque = null,
    category: c_int = CAT_CACHE,
    tab: u32 = 0,
    origin: u32 = 0,
    entries: ?[*]InternEntry = null,
    cap: usize = 0,
    count: usize = 0,
    bytes: usize = 0,
    next_id: u32 = 1,
    limit_bytes: usize = 64 * 1024 * 1024,
    limit_count: usize = 1024 * 1024,
    seed: u64 = 0,
    blocks: ?*InternBlock = null,
    block_bytes: usize = 0,
};

fn internOf(p: ?*anyopaque) ?*Intern {
    const q = p orelse return null;
    return @ptrCast(@alignCast(q));
}

fn internFind(intern: *Intern, data: [*]const u8, len: usize, hash: u32) ?*InternEntry {
    const entries = intern.entries orelse return null;
    if (intern.cap == 0) return null;
    var idx: usize = hash & (intern.cap - 1);
    var probes: usize = 0;
    while (probes < intern.cap) : (probes += 1) {
        const e = &entries[idx];
        const s = e.str orelse return null;
        if (e.hash == hash and e.len == len and (len == 0 or c.memcmp(s, data, len) == 0)) return e;
        idx = (idx + 1) & (intern.cap - 1);
    }
    return null;
}

fn internGrow(intern: *Intern) bool {
    const new_cap: usize = if (intern.cap == 0) 64 else intern.cap * 2;
    if (new_cap < intern.cap) return false;
    if (new_cap > ~@as(usize, 0) / @sizeOf(InternEntry)) return false;
    const raw = cacheAllocZero(intern.mem, intern.category, intern.tab, intern.origin, new_cap * @sizeOf(InternEntry), 16) orelse return false;
    const fresh: [*]InternEntry = @ptrCast(@alignCast(raw));
    if (intern.entries) |old| {
        var i: usize = 0;
        while (i < intern.cap) : (i += 1) {
            if (old[i].str != null) {
                var idx: usize = old[i].hash & (new_cap - 1);
                while (fresh[idx].str != null) idx = (idx + 1) & (new_cap - 1);
                fresh[idx] = old[i];
            }
        }
        cacheFree(intern.mem, @ptrCast(old));
    }
    intern.entries = fresh;
    intern.cap = new_cap;
    return true;
}

fn internAllocString(intern: *Intern, len: usize) ?[*]u8 {
    const need = len + 1;
    if (intern.blocks) |blk| {
        if (blk.cap - blk.used >= need) {
            const out: [*]u8 = @as([*]u8, @ptrCast(blk)) + @sizeOf(InternBlock) + blk.used;
            blk.used += need;
            return out;
        }
    }
    const cap: usize = @max(64 * 1024, need);
    const raw = cacheAlloc(intern.mem, intern.category, intern.tab, intern.origin, @sizeOf(InternBlock) + cap, 16) orelse return null;
    const blk: *InternBlock = @ptrCast(@alignCast(raw));
    blk.* = .{ .next = intern.blocks, .cap = cap, .used = need };
    intern.blocks = blk;
    intern.block_bytes += @sizeOf(InternBlock) + cap;
    return @as([*]u8, @ptrCast(blk)) + @sizeOf(InternBlock);
}
fn internFreeBlocks(intern: *Intern) void {
    var cur = intern.blocks;
    while (cur) |blk| {
        const next = blk.next;
        cacheFree(intern.mem, @ptrCast(blk));
        cur = next;
    }
    intern.blocks = null;
    intern.block_bytes = 0;
}
fn internImpl(intern: *Intern, data: [*]const u8, len: usize, out_id: ?*u32) ?[*:0]const u8 {
    if (len > 0xffffffff) return null;
    const hash = hashBytesSeed(intern.seed, data, len);
    if (internFind(intern, data, len, hash)) |e| {
        if (out_id) |o| o.* = e.id;
        const s = e.str orelse return null;
        return @ptrCast(s);
    }
    if (intern.next_id == 0) return null;
    if (intern.limit_count != 0 and intern.count >= intern.limit_count) return null;
    if (intern.limit_bytes != 0) {
        var projected = abi.satAdd(if_intern_capacity_bytes(@ptrCast(intern)), len + 1);
        if (intern.cap == 0 or (intern.count + 1) * 10 >= intern.cap * 7) {
            const new_cap: usize = if (intern.cap == 0) 64 else intern.cap * 2;
            projected = abi.satAdd(projected, (new_cap - intern.cap) *| @sizeOf(InternEntry));
        }
        const block_room = if (intern.blocks) |blk| blk.cap - blk.used else 0;
        if (block_room < len + 1) projected = abi.satAdd(projected, @sizeOf(InternBlock) + @max(64 * 1024, len + 1));
        if (projected > intern.limit_bytes) return null;
    }
    if (intern.cap == 0 or (intern.count + 1) * 10 >= intern.cap * 7) {
        if (!internGrow(intern)) {
            if (intern.cap == 0 or intern.count >= intern.cap) return null;
        }
    }
    const entries = intern.entries orelse return null;
    const copy = internAllocString(intern, len) orelse return null;
    if (len != 0) _ = c.memcpy(copy, data, len);
    copy[len] = 0;
    var idx: usize = hash & (intern.cap - 1);
    var probes: usize = 0;
    while (entries[idx].str != null) {
        idx = (idx + 1) & (intern.cap - 1);
        probes += 1;
        if (probes >= intern.cap) return null;
    }
    const id = intern.next_id;
    intern.next_id = if (id == 0xffffffff) 0 else id + 1;
    entries[idx] = .{ .hash = hash, .len = @intCast(len), .id = id, .str = copy };
    intern.count += 1;
    intern.bytes += len + 1;
    if (out_id) |o| o.* = id;
    return @ptrCast(copy);
}

export fn if_intern_new() callconv(.c) ?*anyopaque {
    return if_intern_new_ex(null, CAT_CACHE, 0, 0);
}

export fn if_intern_new_ex(mem: ?*anyopaque, category: c_int, tab: u32, origin: u32) callconv(.c) ?*anyopaque {
    const raw = cacheAlloc(mem, category, tab, origin, @sizeOf(Intern), 16) orelse return null;
    const intern: *Intern = @ptrCast(@alignCast(raw));
    intern.* = .{ .mem = mem, .category = category, .tab = tab, .origin = origin };
    intern.seed = cacheSeedFor(@ptrCast(intern));
    return @ptrCast(intern);
}

export fn if_intern_destroy(p: ?*anyopaque) callconv(.c) void {
    const intern = internOf(p) orelse return;
    const mem = intern.mem;
    internFreeBlocks(intern);
    if (intern.entries) |entries| cacheFree(mem, @ptrCast(entries));
    cacheFree(mem, @ptrCast(intern));
}

export fn if_intern_capacity_bytes(p: ?*anyopaque) callconv(.c) usize {
    const intern = internOf(p) orelse return 0;
    return abi.satAdd(abi.satAdd(intern.cap *| @sizeOf(InternEntry), intern.block_bytes), @sizeOf(Intern));
}

export fn if_intern_clear(p: ?*anyopaque) callconv(.c) usize {
    const intern = internOf(p) orelse return 0;
    const before = if_intern_capacity_bytes(p);
    internFreeBlocks(intern);
    if (intern.entries) |entries| cacheFree(intern.mem, @ptrCast(entries));
    intern.entries = null;
    intern.cap = 0;
    intern.count = 0;
    intern.bytes = 0;
    return satSub(before, if_intern_capacity_bytes(p));
}

export fn if_intern_degrade_cb(ud: ?*anyopaque, stage: c_int, needed: usize) callconv(.c) usize {
    _ = stage;
    _ = needed;
    return if_intern_trim(ud);
}

export fn if_intern_n(p: ?*anyopaque, data: ?[*]const u8, len: usize) callconv(.c) ?[*:0]const u8 {
    const intern = internOf(p) orelse return null;
    const d = data orelse {
        if (len != 0) return null;
        return internImpl(intern, "", 0, null);
    };
    return internImpl(intern, d, len, null);
}

export fn if_intern(p: ?*anyopaque, s: ?[*:0]const u8) callconv(.c) ?[*:0]const u8 {
    const intern = internOf(p) orelse return null;
    const str = s orelse return null;
    const n = abi.boundedLen(str, abi.max_cstr_scan) orelse return null;
    return internImpl(intern, str, n, null);
}

export fn if_intern_with_id(p: ?*anyopaque, data: ?[*]const u8, len: usize, out_id: ?*u32) callconv(.c) ?[*:0]const u8 {
    const intern = internOf(p) orelse return null;
    const d = data orelse {
        if (len != 0) return null;
        return internImpl(intern, "", 0, out_id);
    };
    return internImpl(intern, d, len, out_id);
}

export fn if_intern_lookup_n(p: ?*anyopaque, data: ?[*]const u8, len: usize) callconv(.c) ?[*:0]const u8 {
    const intern = internOf(p) orelse return null;
    const d = data orelse return null;
    if (len > 0xffffffff) return null;
    const e = internFind(intern, d, len, hashBytesSeed(intern.seed, d, len)) orelse return null;
    const s = e.str orelse return null;
    return @ptrCast(s);
}

export fn if_intern_id_of_n(p: ?*anyopaque, data: ?[*]const u8, len: usize) callconv(.c) u32 {
    const intern = internOf(p) orelse return 0;
    const d = data orelse return 0;
    if (len > 0xffffffff) return 0;
    const e = internFind(intern, d, len, hashBytesSeed(intern.seed, d, len)) orelse return 0;
    return e.id;
}

export fn if_intern_trim(p: ?*anyopaque) callconv(.c) usize {
    const intern = internOf(p) orelse return 0;
    if (intern.cap <= 64) return 0;
    var want: usize = 64;
    while (want * 7 < (intern.count + 1) * 10) want *= 2;
    if (want >= intern.cap) return 0;
    const before = intern.cap;
    const raw = cacheAllocZero(intern.mem, intern.category, intern.tab, intern.origin, want * @sizeOf(InternEntry), 16) orelse return 0;
    const fresh: [*]InternEntry = @ptrCast(@alignCast(raw));
    if (intern.entries) |old| {
        var i: usize = 0;
        while (i < intern.cap) : (i += 1) {
            if (old[i].str != null) {
                var idx: usize = old[i].hash & (want - 1);
                while (fresh[idx].str != null) idx = (idx + 1) & (want - 1);
                fresh[idx] = old[i];
            }
        }
        cacheFree(intern.mem, @ptrCast(old));
    }
    intern.entries = fresh;
    intern.cap = want;
    return (before - want) * @sizeOf(InternEntry);
}
export fn if_intern_count(p: ?*anyopaque) callconv(.c) usize {
    const intern = internOf(p) orelse return 0;
    return intern.count;
}

export fn if_intern_bytes(p: ?*anyopaque) callconv(.c) usize {
    const intern = internOf(p) orelse return 0;
    return intern.bytes;
}

const StyleEntry = struct {
    hash: u32 = 0,
    len: u32 = 0,
    refcount: u32 = 0,
    state: u8 = 0,
    data: ?[*]u8 = null,
};

const StyleCache = struct {
    mem: ?*anyopaque = null,
    category: c_int = CAT_CSS,
    tab: u32 = 0,
    origin: u32 = 0,
    entries: ?[*]StyleEntry = null,
    cap: usize = 0,
    count: usize = 0,
    tombstones: usize = 0,
    orphans: usize = 0,
    hits: usize = 0,
    misses: usize = 0,
    bytes_saved: usize = 0,
    bytes: usize = 0,
    limit_bytes: usize = 64 * 1024 * 1024,
    limit_count: usize = 262144,
    seed: u64 = 0,
};

const STYLE_HEADER: usize = 16;

fn styleOf(p: ?*anyopaque) ?*StyleCache {
    const q = p orelse return null;
    return @ptrCast(@alignCast(q));
}

fn styleFind(cache: *StyleCache, data: [*]const u8, len: usize, hash: u32) ?*StyleEntry {
    const entries = cache.entries orelse return null;
    if (cache.cap == 0) return null;
    var idx: usize = hash & (cache.cap - 1);
    var probes: usize = 0;
    while (probes < cache.cap) : (probes += 1) {
        const e = &entries[idx];
        if (e.state == 0) return null;
        if (e.state == 1 and e.hash == hash and e.len == len) {
            const stored = e.data orelse return null;
            if (len == 0 or c.memcmp(stored + STYLE_HEADER, data, len) == 0) return e;
        }
        idx = (idx + 1) & (cache.cap - 1);
    }
    return null;
}

fn styleGrow(cache: *StyleCache) bool {
    const new_cap: usize = if (cache.cap == 0) 64 else cache.cap * 2;
    if (new_cap < cache.cap) return false;
    if (new_cap > ~@as(usize, 0) / @sizeOf(StyleEntry)) return false;
    const raw = cacheAllocZero(cache.mem, cache.category, cache.tab, cache.origin, new_cap * @sizeOf(StyleEntry), 16) orelse return false;
    const fresh: [*]StyleEntry = @ptrCast(@alignCast(raw));
    if (cache.entries) |old| {
        var i: usize = 0;
        while (i < cache.cap) : (i += 1) {
            if (old[i].state == 1 or old[i].state == 3) {
                var idx: usize = old[i].hash & (new_cap - 1);
                while (fresh[idx].state == 1 or fresh[idx].state == 3) idx = (idx + 1) & (new_cap - 1);
                fresh[idx] = old[i];
            }
        }
        cacheFree(cache.mem, @ptrCast(old));
    }
    cache.entries = fresh;
    cache.cap = new_cap;
    cache.tombstones = 0;
    return true;
}

export fn if_style_cache_new() callconv(.c) ?*anyopaque {
    return if_style_cache_new_ex(null, CAT_CSS, 0, 0);
}

export fn if_style_cache_new_ex(mem: ?*anyopaque, category: c_int, tab: u32, origin: u32) callconv(.c) ?*anyopaque {
    const raw = cacheAlloc(mem, category, tab, origin, @sizeOf(StyleCache), 16) orelse return null;
    const cache: *StyleCache = @ptrCast(@alignCast(raw));
    cache.* = .{ .mem = mem, .category = category, .tab = tab, .origin = origin };
    cache.seed = cacheSeedFor(@ptrCast(cache));
    return @ptrCast(cache);
}

export fn if_style_cache_destroy(p: ?*anyopaque) callconv(.c) void {
    const cache = styleOf(p) orelse return;
    const mem = cache.mem;
    if (cache.entries) |entries| {
        var i: usize = 0;
        while (i < cache.cap) : (i += 1) {
            if (entries[i].state == 1 or entries[i].state == 3) cacheFree(mem, @ptrCast(entries[i].data));
        }
        cacheFree(mem, @ptrCast(entries));
    }
    cacheFree(mem, @ptrCast(cache));
}

export fn if_style_intern(p: ?*anyopaque, data: ?[*]const u8, len: usize) callconv(.c) ?*const anyopaque {
    const cache = styleOf(p) orelse return null;
    if (len > 0xffffffff) return null;
    const src: [*]const u8 = data orelse {
        if (len != 0) return null;
        return if_style_intern(p, "", 0);
    };
    const hash = hashBytesSeed(cache.seed, src, len);
    if (styleFind(cache, src, len, hash)) |e| {
        if (e.refcount == 0xffffffff) return null;
        const stored = e.data orelse return null;
        e.refcount += 1;
        cache.hits = abi.satAdd(cache.hits, 1);
        cache.bytes_saved = abi.satAdd(cache.bytes_saved, len);
        return @ptrCast(stored + STYLE_HEADER);
    }
    if (len > ~@as(usize, 0) - STYLE_HEADER) return null;
    if (cache.limit_count != 0 and cache.count + cache.orphans >= cache.limit_count) return null;
    if (cache.limit_bytes != 0) {
        var projected = abi.satAdd(if_style_cache_capacity_bytes(@ptrCast(cache)), len + STYLE_HEADER);
        if (cache.cap == 0 or (cache.count + cache.tombstones + cache.orphans + 1) * 10 >= cache.cap * 7) {
            const new_cap: usize = if (cache.cap == 0) 64 else cache.cap * 2;
            projected = abi.satAdd(projected, (new_cap - cache.cap) *| @sizeOf(StyleEntry));
        }
        if (projected > cache.limit_bytes) return null;
    }
    const raw = cacheAlloc(cache.mem, cache.category, cache.tab, cache.origin, len + STYLE_HEADER, 16) orelse return null;
    const stored: [*]u8 = @ptrCast(raw);
    _ = c.memset(stored, 0, STYLE_HEADER);
    var hash64: u64 = hash;
    var len32: u32 = @intCast(len);
    _ = c.memcpy(stored, &hash64, 8);
    _ = c.memcpy(stored + 8, &len32, 4);
    if (len != 0) _ = c.memcpy(stored + STYLE_HEADER, src, len);
    if (cache.cap == 0 or (cache.count + cache.tombstones + cache.orphans + 1) * 10 >= cache.cap * 7) {
        if (!styleGrow(cache)) {
            if (cache.cap == 0 or cache.count + cache.tombstones + cache.orphans >= cache.cap) {
                cacheFree(cache.mem, raw);
                return null;
            }
        }
    }
    const entries = cache.entries orelse {
        cacheFree(cache.mem, raw);
        return null;
    };
    var idx: usize = hash & (cache.cap - 1);
    var first_tomb: ?usize = null;
    var probes: usize = 0;
    while (entries[idx].state != 0) {
        if (entries[idx].state == 2 and first_tomb == null) first_tomb = idx;
        idx = (idx + 1) & (cache.cap - 1);
        probes += 1;
        if (probes >= cache.cap) {
            if (first_tomb == null) {
                cacheFree(cache.mem, raw);
                return null;
            }
            break;
        }
    }
    if (first_tomb) |t| {
        idx = t;
        cache.tombstones = satSub(cache.tombstones, 1);
    }
    entries[idx] = .{ .hash = hash, .len = @intCast(len), .refcount = 1, .state = 1, .data = stored };
    cache.count += 1;
    cache.bytes = abi.satAdd(cache.bytes, len + STYLE_HEADER);
    cache.misses = abi.satAdd(cache.misses, 1);
    return @ptrCast(stored + STYLE_HEADER);
}

fn styleEntryForPtr(cache: *StyleCache, ptr: *const anyopaque) ?*StyleEntry {
    const bytes: [*]const u8 = @ptrCast(ptr);
    if (@intFromPtr(ptr) < STYLE_HEADER) return null;
    const entries = cache.entries orelse return null;
    if (cache.cap == 0) return null;
    var hash64: u64 = 0;
    _ = c.memcpy(&hash64, bytes - STYLE_HEADER, 8);
    const hash: u32 = @truncate(hash64);
    var idx: usize = hash & (cache.cap - 1);
    var probes: usize = 0;
    while (probes < cache.cap) : (probes += 1) {
        const e = &entries[idx];
        if (e.state == 0) return null;
        if ((e.state == 1 or e.state == 3) and e.hash == hash) {
            if (e.data) |stored| {
                if (stored + STYLE_HEADER == bytes) return e;
            }
        }
        idx = (idx + 1) & (cache.cap - 1);
    }
    return null;
}

export fn if_style_retain(p: ?*anyopaque, ptr: ?*const anyopaque) callconv(.c) ?*const anyopaque {
    const cache = styleOf(p) orelse return null;
    const q = ptr orelse return null;
    const e = styleEntryForPtr(cache, q) orelse return null;
    if (e.refcount == 0xffffffff) return null;
    e.refcount += 1;
    return q;
}

export fn if_style_release(p: ?*anyopaque, ptr: ?*const anyopaque) callconv(.c) bool {
    const cache = styleOf(p) orelse return false;
    const q = ptr orelse return false;
    const e = styleEntryForPtr(cache, q) orelse return false;
    if (e.refcount == 0) return false;
    e.refcount -= 1;
    if (e.refcount == 0) {
        const was_orphan = e.state == 3;
        cache.bytes = satSub(cache.bytes, @as(usize, e.len) + STYLE_HEADER);
        cacheFree(cache.mem, @ptrCast(e.data));
        e.data = null;
        e.state = 2;
        if (was_orphan) {
            cache.orphans = satSub(cache.orphans, 1);
        } else {
            cache.count = satSub(cache.count, 1);
        }
        cache.tombstones += 1;
        if (cache.count == 0 and cache.orphans == 0) {
            if (cache.entries) |entries| cacheFree(cache.mem, @ptrCast(entries));
            cache.entries = null;
            cache.cap = 0;
            cache.tombstones = 0;
        }
    }
    return true;
}

export fn if_style_refcount(p: ?*anyopaque, ptr: ?*const anyopaque) callconv(.c) u32 {
    const cache = styleOf(p) orelse return 0;
    const q = ptr orelse return 0;
    const e = styleEntryForPtr(cache, q) orelse return 0;
    return e.refcount;
}

export fn if_style_cache_count(p: ?*anyopaque) callconv(.c) usize {
    const cache = styleOf(p) orelse return 0;
    return cache.count;
}

export fn if_style_cache_hits(p: ?*anyopaque) callconv(.c) usize {
    const cache = styleOf(p) orelse return 0;
    return cache.hits;
}

export fn if_style_cache_misses(p: ?*anyopaque) callconv(.c) usize {
    const cache = styleOf(p) orelse return 0;
    return cache.misses;
}

export fn if_style_cache_bytes_saved(p: ?*anyopaque) callconv(.c) usize {
    const cache = styleOf(p) orelse return 0;
    return cache.bytes_saved;
}

export fn if_style_cache_capacity_bytes(p: ?*anyopaque) callconv(.c) usize {
    const cache = styleOf(p) orelse return 0;
    return abi.satAdd(abi.satAdd(@sizeOf(StyleCache), cache.cap *| @sizeOf(StyleEntry)), cache.bytes);
}


export fn if_style_cache_clear(p: ?*anyopaque) callconv(.c) usize {
    const cache = styleOf(p) orelse return 0;
    const before = if_style_cache_capacity_bytes(p);
    if (cache.entries) |entries| {
        var i: usize = 0;
        while (i < cache.cap) : (i += 1) {
            if (entries[i].state == 1) {
                entries[i].state = 3;
                cache.orphans += 1;
            }
        }
    }
    cache.count = 0;
    if (cache.orphans == 0) {
        if (cache.entries) |entries| cacheFree(cache.mem, @ptrCast(entries));
        cache.entries = null;
        cache.cap = 0;
        cache.tombstones = 0;
    }
    return satSub(before, if_style_cache_capacity_bytes(p));
}

export fn if_style_cache_trim(p: ?*anyopaque) callconv(.c) usize {
    const cache = styleOf(p) orelse return 0;
    if (cache.cap <= 64) return 0;
    var want: usize = 64;
    while (abi.satMul(want, 7) < abi.satMul(abi.satAdd(abi.satAdd(cache.count, cache.orphans), 1), 10)) {
        if (want > ~@as(usize, 0) / 2) return 0;
        want *= 2;
    }
    if (want >= cache.cap) return 0;
    const before = cache.cap;
    const raw = cacheAllocZero(cache.mem, cache.category, cache.tab, cache.origin, want * @sizeOf(StyleEntry), 16) orelse return 0;
    const fresh: [*]StyleEntry = @ptrCast(@alignCast(raw));
    if (cache.entries) |old| {
        var i: usize = 0;
        while (i < cache.cap) : (i += 1) {
            if (old[i].state == 1 or old[i].state == 3) {
                var idx: usize = old[i].hash & (want - 1);
                while (fresh[idx].state == 1 or fresh[idx].state == 3) idx = (idx + 1) & (want - 1);
                fresh[idx] = old[i];
            }
        }
        cacheFree(cache.mem, @ptrCast(old));
    }
    cache.entries = fresh;
    cache.cap = want;
    cache.tombstones = 0;
    return (before - want) * @sizeOf(StyleEntry);
}
export fn if_style_cache_degrade_cb(ud: ?*anyopaque, stage: c_int, needed: usize) callconv(.c) usize {
    _ = stage;
    _ = needed;
    return if_style_cache_trim(ud);
}

pub const Sso = extern struct {
    tag: u8,
    data: [23]u8,
};

const SSO_SMALL_CAP: usize = 22;

fn ssoHeapPtr(s: *const Sso) ?[*]u8 {
    var v: u64 = 0;
    _ = c.memcpy(&v, &s.data[7], 8);
    if (v == 0 or v > ~@as(usize, 0)) return null;
    return @ptrFromInt(@as(usize, @intCast(v)));
}

fn ssoHeapLen(s: *const Sso) usize {
    var v: u64 = 0;
    _ = c.memcpy(&v, &s.data[15], 8);
    if (v > ~@as(usize, 0)) return ~@as(usize, 0);
    return @intCast(v);
}
fn ssoIsHeapTag(tag: u8) bool {
    return tag == 1 or tag == 2 or tag == 3 or tag == 4;
}
fn ssoIsAccountedTag(tag: u8) bool {
    return tag == 2 or tag == 4;
}
fn ssoCapFor(len: usize) usize {
    var cap: usize = 64;
    while (cap < len) {
        const next = cap + cap / 2;
        if (next <= cap) return len;
        cap = next;
    }
    return cap;
}
fn ssoHeapCap(s: *const Sso) usize {
    if (s.tag == 3 or s.tag == 4) return ssoCapFor(ssoHeapLen(s));
    return ssoHeapLen(s);
}

var sso_mem_registry: ?[*]?*anyopaque = null;
var sso_mem_registry_gen: ?[*]u16 = null;
var sso_mem_registry_len: usize = 0;
var sso_mem_registry_cap: usize = 0;
var sso_last_mem: ?*anyopaque = null;
var sso_last_packed: u64 = 0;
var sso_index: ?[*]u32 = null;
var sso_index_cap: usize = 0;
fn ssoIndexHash(mem: *anyopaque) usize {
    var x: usize = @intFromPtr(mem) >> 4;
    x ^= x >> 16;
    x *%= 2654435761;
    x ^= x >> 13;
    return x;
}
fn ssoIndexRebuild() bool {
    var want: usize = 16;
    while (want < (sso_mem_registry_len + 1) * 2) {
        if (want > 131072) break;
        want *= 2;
    }
    if (sso_index != null and sso_index_cap >= want) {
        const idx = sso_index.?;
        for (0..sso_index_cap) |i| idx[i] = 0;
    } else {
        const raw = c.realloc(@ptrCast(sso_index), want * @sizeOf(u32)) orelse return false;
        sso_index = @ptrCast(@alignCast(raw));
        sso_index_cap = want;
        for (0..want) |i| sso_index.?[i] = 0;
    }
    const idx = sso_index orelse return false;
    const arr = sso_mem_registry orelse return true;
    var i: usize = 0;
    while (i < sso_mem_registry_len) : (i += 1) {
        const mem = arr[i] orelse continue;
        var pos = ssoIndexHash(mem) & (sso_index_cap - 1);
        var probes: usize = 0;
        while (probes < sso_index_cap and idx[pos] != 0) : (probes += 1) {
            pos = (pos + 1) & (sso_index_cap - 1);
        }
        if (probes >= sso_index_cap) return false;
        idx[pos] = @intCast(i + 1);
    }
    return true;
}
fn ssoIndexFind(mem: *anyopaque) ?usize {
    const idx = sso_index orelse return null;
    if (sso_index_cap == 0) return null;
    const arr = sso_mem_registry orelse return null;
    var pos = ssoIndexHash(mem) & (sso_index_cap - 1);
    var probes: usize = 0;
    while (probes < sso_index_cap) : (probes += 1) {
        const v = idx[pos];
        if (v == 0) return null;
        if (v != 0xffffffff and v - 1 < sso_mem_registry_len and arr[v - 1] == mem) return v - 1;
        pos = (pos + 1) & (sso_index_cap - 1);
    }
    return null;
}
fn ssoIndexPut(mem: *anyopaque, slot: usize) void {
    if (sso_index == null or sso_index_cap < (sso_mem_registry_len + 1) * 2) {
        if (!ssoIndexRebuild()) return;
        return;
    }
    const idx = sso_index orelse return;
    var pos = ssoIndexHash(mem) & (sso_index_cap - 1);
    var probes: usize = 0;
    var first_tomb: ?usize = null;
    while (probes < sso_index_cap) : (probes += 1) {
        const v = idx[pos];
        if (v == 0) {
            idx[first_tomb orelse pos] = @intCast(slot + 1);
            return;
        }
        if (v == 0xffffffff and first_tomb == null) first_tomb = pos;
        pos = (pos + 1) & (sso_index_cap - 1);
    }
    _ = ssoIndexRebuild();
}
fn ssoIndexRemove(mem: *anyopaque) void {
    const idx = sso_index orelse return;
    if (sso_index_cap == 0) return;
    const arr = sso_mem_registry orelse return;
    var pos = ssoIndexHash(mem) & (sso_index_cap - 1);
    var probes: usize = 0;
    while (probes < sso_index_cap) : (probes += 1) {
        const v = idx[pos];
        if (v == 0) return;
        if (v != 0xffffffff and v - 1 < sso_mem_registry_len and arr[v - 1] == mem) {
            idx[pos] = 0xffffffff;
            return;
        }
        pos = (pos + 1) & (sso_index_cap - 1);
    }
}

fn ssoRegisterMem(mem: *anyopaque) ?u64 {
    mem_lock.lock();
    defer mem_lock.unlock();
    if (sso_last_mem == mem and sso_last_packed != 0) {
        const slot: usize = @intCast(@as(u32, @truncate(sso_last_packed)) - 1);
        if (sso_mem_registry) |arr| {
            if (slot < sso_mem_registry_len and arr[slot] == mem) return sso_last_packed;
        }
        sso_last_mem = null;
        sso_last_packed = 0;
    }
    if (ssoIndexFind(mem)) |slot| {
        const packed_id = @as(u64, @intCast(slot + 1)) | (@as(u64, if (sso_mem_registry_gen) |g| g[slot] else 1) << 32);
        sso_last_mem = mem;
        sso_last_packed = packed_id;
        return packed_id;
    }
    var free_slot: ?usize = null;
    if (sso_mem_registry) |arr| {
        var i: usize = 0;
        while (i < sso_mem_registry_len) : (i += 1) {
            if (arr[i] == mem) {
                const packed_id = @as(u64, @intCast(i + 1)) | (@as(u64, if (sso_mem_registry_gen) |g| g[i] else 1) << 32);
                sso_last_mem = mem;
                sso_last_packed = packed_id;
                return packed_id;
            }
            if (arr[i] == null and free_slot == null) {
                if (sso_mem_registry_gen) |g| {
                    if (g[i] != 0) free_slot = i;
                } else free_slot = i;
            }
        }
    }
    if (free_slot) |slot| {
        const arr = sso_mem_registry orelse return null;
        arr[slot] = mem;
        ssoIndexPut(mem, slot);
        const packed_id = @as(u64, @intCast(slot + 1)) | (@as(u64, if (sso_mem_registry_gen) |g| g[slot] else 1) << 32);
        sso_last_mem = mem;
        sso_last_packed = packed_id;
        return packed_id;
    }
    if (sso_mem_registry_len >= 65536) return null;
    if (sso_mem_registry_len == sso_mem_registry_cap) {
        const new_cap: usize = if (sso_mem_registry_cap == 0) 8 else sso_mem_registry_cap * 2;
        if (new_cap < sso_mem_registry_cap) return null;
        if (new_cap > ~@as(usize, 0) / @sizeOf(?*anyopaque)) return null;
        const gen_raw = c.realloc(@ptrCast(sso_mem_registry_gen), new_cap * @sizeOf(u16)) orelse return null;
        const raw = c.realloc(@ptrCast(sso_mem_registry), new_cap * @sizeOf(?*anyopaque)) orelse {
            sso_mem_registry_gen = @ptrCast(@alignCast(gen_raw));
            return null;
        };
        sso_mem_registry = @ptrCast(@alignCast(raw));
        sso_mem_registry_gen = @ptrCast(@alignCast(gen_raw));
        var gi = sso_mem_registry_cap;
        while (gi < new_cap) : (gi += 1) sso_mem_registry_gen.?[gi] = 1;
        sso_mem_registry_cap = new_cap;
    }
    const arr = sso_mem_registry orelse return null;
    if (sso_mem_registry_len >= 0xfffffffe) return null;
    arr[sso_mem_registry_len] = mem;
    sso_mem_registry_len += 1;
    ssoIndexPut(mem, sso_mem_registry_len - 1);
    const packed_id = @as(u64, @intCast(sso_mem_registry_len)) | (@as(u64, if (sso_mem_registry_gen) |g| g[sso_mem_registry_len - 1] else 1) << 32);
    sso_last_mem = mem;
    sso_last_packed = packed_id;
    return packed_id;
}

fn ssoUnregisterMem(mem: *anyopaque) void {
    mem_lock.lock();
    defer mem_lock.unlock();
    if (sso_last_mem == mem) {
        sso_last_mem = null;
        sso_last_packed = 0;
    }
    if (sso_mem_registry) |arr| {
        var i: usize = 0;
        while (i < sso_mem_registry_len) : (i += 1) {
            if (arr[i] == mem) {
                ssoIndexRemove(mem);
                arr[i] = null;
                if (sso_mem_registry_gen) |g| {
                    if (g[i] >= 0xfffe) {
                        g[i] = 0;
                    } else {
                        g[i] += 1;
                    }
                }
            }
        }
        while (sso_mem_registry_len > 0 and arr[sso_mem_registry_len - 1] == null) {
            if (sso_mem_registry_gen) |g| {
                if (g[sso_mem_registry_len - 1] == 0) break;
            }
            sso_mem_registry_len -= 1;
        }
        if (sso_mem_registry_cap > 64 and sso_mem_registry_len < sso_mem_registry_cap / 4) {
            const want_cap = sso_mem_registry_cap / 2;
            const new_arr_raw = c.malloc(want_cap * @sizeOf(?*anyopaque));
            const new_gen_raw = c.malloc(want_cap * @sizeOf(u16));
            if (new_arr_raw != null and new_gen_raw != null) {
                const new_arr: [*]?*anyopaque = @ptrCast(@alignCast(new_arr_raw.?));
                const new_gen: [*]u16 = @ptrCast(@alignCast(new_gen_raw.?));
                for (0..want_cap) |gi| {
                    new_arr[gi] = if (gi < sso_mem_registry_len) arr[gi] else null;
                    new_gen[gi] = if (sso_mem_registry_gen) |g| g[gi] else 1;
                }
                c.free(@ptrCast(sso_mem_registry));
                c.free(@ptrCast(sso_mem_registry_gen));
                sso_mem_registry = new_arr;
                sso_mem_registry_gen = new_gen;
                sso_mem_registry_cap = want_cap;
            } else {
                c.free(new_arr_raw);
                c.free(new_gen_raw);
            }
            _ = ssoIndexRebuild();
        }
    }
}

fn ssoIsSmallTag(tag: u8) bool {
    if (tag == 0) return true;
    if ((tag & 0xc0) != 0x80) return false;
    return (tag & 0x3f) <= SSO_SMALL_CAP;
}

fn ssoSmallLen(s: *const Sso) usize {
    if ((s.tag & 0x80) != 0) {
        const n = s.tag & 0x3f;
        if (n > SSO_SMALL_CAP) return 0;
        return n;
    }
    var n: usize = 0;
    while (n < 23 and s.data[n] != 0) n += 1;
    return n;
}

fn ssoMemById(id: u32) ?*anyopaque {
    return ssoMemByPacked(id, 0);
}
fn ssoMemByPacked(id: u32, gen: u16) ?*anyopaque {
    if (id == 0) return null;
    mem_lock.lock();
    defer mem_lock.unlock();
    const arr = sso_mem_registry orelse return null;
    if (id > sso_mem_registry_len) return null;
    if (gen != 0) {
        const gens = sso_mem_registry_gen orelse return null;
        if (gens[id - 1] != gen) return null;
    }
    const found = arr[id - 1] orelse return null;
    const mem = memOf(found) orelse return null;
    const prev = abi.atomicAddUsize(&mem.ref_count, 1);
    if (prev >= (@as(usize, 1) << 60)) {
        _ = abi.atomicSubUsize(&mem.ref_count, 1);
        return null;
    }
    return found;
}
fn ssoMemGen(s: *const Sso) u16 {
    var v: u16 = 0;
    _ = c.memcpy(&v, &s.data[5], 2);
    return v;
}

fn ssoMemId(s: *const Sso) u32 {
    var v: u32 = 0;
    _ = c.memcpy(&v, &s.data[0], 4);
    return v;
}

fn ssoSetHeap(s: *Sso, ptr: [*]u8, len: usize) void {
    s.tag = 1;
    _ = c.memset(&s.data[0], 0, 23);
    var v: u64 = @intFromPtr(ptr);
    var n: u64 = len;
    _ = c.memcpy(&s.data[7], &v, 8);
    _ = c.memcpy(&s.data[15], &n, 8);
}

fn ssoSetHeapAccounted(s: *Sso, ptr: [*]u8, len: usize, mem_id: u64, category: c_int) void {
    s.tag = 2;
    _ = c.memset(&s.data[0], 0, 23);
    var id: u32 = @truncate(mem_id);
    _ = c.memcpy(&s.data[0], &id, 4);
    s.data[4] = if (category < 0 or category > 255) 0 else @intCast(category);
    var gen: u16 = @truncate(mem_id >> 32);
    _ = c.memcpy(&s.data[5], &gen, 2);
    var v: u64 = @intFromPtr(ptr);
    var n: u64 = len;
    _ = c.memcpy(&s.data[7], &v, 8);
    _ = c.memcpy(&s.data[15], &n, 8);
}

fn ssoSetHeapCap(s: *Sso, ptr: [*]u8, len: usize, mem_id: u64, category: c_int, accounted: bool) void {
    s.tag = if (accounted) 4 else 3;
    _ = c.memset(&s.data[0], 0, 23);
    var id: u32 = @truncate(mem_id);
    _ = c.memcpy(&s.data[0], &id, 4);
    s.data[4] = if (category < 0 or category > 255) 0 else @intCast(category);
    var gen: u16 = @truncate(mem_id >> 32);
    _ = c.memcpy(&s.data[5], &gen, 2);
    var v: u64 = @intFromPtr(ptr);
    var n: u64 = len;
    _ = c.memcpy(&s.data[7], &v, 8);
    _ = c.memcpy(&s.data[15], &n, 8);
}
fn ssoSetSmall(s: *Sso, data: [*]const u8, len: usize) void {
    s.tag = 0x80 | @as(u8, @intCast(len));
    _ = c.memset(&s.data[0], 0, 23);
    if (len != 0) _ = c.memcpy(&s.data[0], data, len);
    s.data[len] = 0;
}

export fn if_sso_init(s: ?*Sso) callconv(.c) void {
    const str = s orelse return;
    str.tag = 0;
    _ = c.memset(&str.data[0], 0, 23);
}

export fn if_sso_free(s: ?*Sso) callconv(.c) void {
    const str = s orelse return;
    if (str.tag == 1 or str.tag == 3) {
        if (ssoHeapPtr(str)) |ptr| c.free(@ptrCast(ptr));
    } else if (str.tag == 2 or str.tag == 4) {
        if (ssoHeapPtr(str)) |ptr| {
            if (ssoMemByPacked(ssoMemId(str), ssoMemGen(str))) |m| {
                if_mem_free(m, @ptrCast(ptr));
                if_mem_release(m);
            }
        }
    }
    if_sso_init(str);
}

export fn if_sso_free_ex(s: ?*Sso, mem: ?*anyopaque) callconv(.c) void {
    _ = mem;
    if_sso_free(s);
}

export fn if_sso_len(s: ?*const Sso) callconv(.c) usize {
    const str = s orelse return 0;
    if (ssoIsHeapTag(str.tag)) return ssoHeapLen(str);
    if (!ssoIsSmallTag(str.tag)) return 0;
    return ssoSmallLen(str);
}

export fn if_sso_is_small(s: ?*const Sso) callconv(.c) bool {
    const str = s orelse return false;
    return ssoIsSmallTag(str.tag);
}

export fn if_sso_is_accounted(s: ?*const Sso) callconv(.c) bool {
    const str = s orelse return false;
    return ssoIsAccountedTag(str.tag);
}

export fn if_sso_accounted_bytes(s: ?*const Sso) callconv(.c) usize {
    const str = s orelse return 0;
    if (ssoIsAccountedTag(str.tag)) return ssoHeapCap(str) + 1;
    return 0;
}

export fn if_sso_heap_bytes(s: ?*const Sso) callconv(.c) usize {
    const str = s orelse return 0;
    if (ssoIsHeapTag(str.tag)) return ssoHeapCap(str) + 1;
    return 0;
}

export fn if_sso_inline_bytes() callconv(.c) usize {
    return @sizeOf(Sso);
}

export fn if_sso_small_capacity() callconv(.c) usize {
    return SSO_SMALL_CAP;
}

export fn if_sso_small_payload_bytes(s: ?*const Sso) callconv(.c) usize {
    const str = s orelse return 0;
    if (!ssoIsSmallTag(str.tag)) return 0;
    return ssoSmallLen(str) + 1;
}

export fn if_sso_cstr(s: ?*const Sso) callconv(.c) [*:0]const u8 {
    const str = s orelse return "";
    if (ssoIsHeapTag(str.tag)) {
        const ptr = ssoHeapPtr(str) orelse return "";
        return @ptrCast(ptr);
    }
    if (!ssoIsSmallTag(str.tag)) return "";
    return @ptrCast(&str.data[0]);
}

fn ssoCredit(str: *const Sso, mem: *anyopaque) usize {
    if (!ssoIsAccountedTag(str.tag)) return 0;
    const owner = ssoMemByPacked(ssoMemId(str), ssoMemGen(str)) orelse return 0;
    const same = owner == mem;
    if_mem_release(owner);
    if (!same) return 0;
    return ssoHeapCap(str) + 1;
}

fn ssoSetImpl(s: ?*Sso, data: ?[*]const u8, len: usize, mem: ?*anyopaque, category: c_int, tab: u32, origin: u32) c_int {
    const str = s orelse return abi.ERR_INVALID;
    const src: [*]const u8 = data orelse {
        if (len != 0) return abi.ERR_INVALID;
        if_sso_free(str);
        return abi.OK;
    };
    if (len <= SSO_SMALL_CAP) {
        var tmp: [SSO_SMALL_CAP]u8 = undefined;
        if (len != 0) _ = c.memcpy(&tmp[0], src, len);
        if_sso_free(str);
        ssoSetSmall(str, @ptrCast(&tmp), len);
        return abi.OK;
    }
    if (len == ~@as(usize, 0)) return abi.ERR_OOM;
    if (mem) |m| {
        const mem_id = ssoRegisterMem(m) orelse return abi.ERR_OOM;
        const cat: u32 = if (category < 0) 0 else @intCast(category);
        const raw = allocImplCredit(@ptrCast(@alignCast(m)), len + 1, 1, cat, tab, origin, false, ssoCredit(str, m)) orelse return abi.ERR_OOM;
        const copy: [*]u8 = @ptrCast(raw);
        _ = c.memcpy(copy, src, len);
        copy[len] = 0;
        if_sso_free(str);
        ssoSetHeapAccounted(str, copy, len, mem_id, category);
        return abi.OK;
    }
    const raw = c.malloc(len + 1) orelse return abi.ERR_OOM;
    const copy: [*]u8 = @ptrCast(raw);
    _ = c.memcpy(copy, src, len);
    copy[len] = 0;
    if_sso_free(str);
    ssoSetHeap(str, copy, len);
    return abi.OK;
}

export fn if_sso_set(s: ?*Sso, data: ?[*]const u8, len: usize) callconv(.c) c_int {
    return ssoSetImpl(s, data, len, null, 0, 0, 0);
}

export fn if_sso_set_ex(s: ?*Sso, mem: ?*anyopaque, category: c_int, tab: u32, origin: u32, data: ?[*]const u8, len: usize) callconv(.c) c_int {
    if (mem == null) return abi.ERR_INVALID;
    return ssoSetImpl(s, data, len, mem, category, tab, origin);
}

export fn if_sso_set_cstr(s: ?*Sso, data: ?[*:0]const u8) callconv(.c) c_int {
    const str = data orelse return abi.ERR_INVALID;
    const n = abi.boundedLen(str, abi.max_cstr_scan) orelse return abi.ERR_INVALID;
    return if_sso_set(s, str, n);
}

export fn if_sso_set_cstr_ex(s: ?*Sso, mem: ?*anyopaque, category: c_int, tab: u32, origin: u32, data: ?[*:0]const u8) callconv(.c) c_int {
    const str = data orelse return abi.ERR_INVALID;
    const n = abi.boundedLen(str, abi.max_cstr_scan) orelse return abi.ERR_INVALID;
    return if_sso_set_ex(s, mem, category, tab, origin, str, n);
}

fn ssoAppendImpl(s: ?*Sso, data: ?[*]const u8, len: usize, mem: ?*anyopaque, category: c_int, tab: u32, origin: u32) c_int {
    const str = s orelse return abi.ERR_INVALID;
    const src: [*]const u8 = data orelse {
        if (len != 0) return abi.ERR_INVALID;
        return abi.OK;
    };
    const old_len = if_sso_len(str);
    if (len > ~@as(usize, 0) - old_len - 1) return abi.ERR_OOM;
    const new_len = old_len + len;
    if (ssoIsSmallTag(str.tag) and new_len <= SSO_SMALL_CAP) {
        var tmp: [SSO_SMALL_CAP]u8 = undefined;
        if (old_len != 0) _ = c.memcpy(&tmp[0], &str.data[0], old_len);
        if (len != 0) _ = c.memcpy(&tmp[old_len], src, len);
        ssoSetSmall(str, @ptrCast(&tmp), new_len);
        return abi.OK;
    }
    var same_owner = false;
    if (str.tag == 4 and mem != null) {
        if (ssoMemByPacked(ssoMemId(str), ssoMemGen(str))) |owner| {
            same_owner = owner == mem.?;
            if_mem_release(owner);
        }
    }
    if ((str.tag == 3 and mem == null) or same_owner) {
        if (new_len <= ssoHeapCap(str)) {
            const ptr = ssoHeapPtr(str) orelse return abi.ERR_INVALID;
            if (len != 0) _ = c.memmove(ptr + old_len, src, len);
            ptr[new_len] = 0;
            var n: u64 = new_len;
            _ = c.memcpy(&str.data[15], &n, 8);
            return abi.OK;
        }
    }
    const alloc_cap = ssoCapFor(new_len);
    if (mem) |m| {
        const mem_id = ssoRegisterMem(m) orelse return abi.ERR_OOM;
        const cat: u32 = if (category < 0) 0 else @intCast(category);
        const raw = allocImplCredit(@ptrCast(@alignCast(m)), alloc_cap + 1, 1, cat, tab, origin, false, ssoCredit(str, m)) orelse return abi.ERR_OOM;
        const copy: [*]u8 = @ptrCast(raw);
        const old_ptr = if_sso_cstr(str);
        if (old_len != 0) _ = c.memmove(copy, old_ptr, old_len);
        if (len != 0) _ = c.memmove(copy + old_len, src, len);
        copy[new_len] = 0;
        if_sso_free(str);
        ssoSetHeapCap(str, copy, new_len, mem_id, category, true);
        return abi.OK;
    }
    const raw = c.malloc(alloc_cap + 1) orelse return abi.ERR_OOM;
    const copy: [*]u8 = @ptrCast(raw);
    const old_ptr = if_sso_cstr(str);
    if (old_len != 0) _ = c.memmove(copy, old_ptr, old_len);
    if (len != 0) _ = c.memmove(copy + old_len, src, len);
    copy[new_len] = 0;
    if_sso_free(str);
    ssoSetHeapCap(str, copy, new_len, 0, 0, false);
    return abi.OK;
}

export fn if_sso_append(s: ?*Sso, data: ?[*]const u8, len: usize) callconv(.c) c_int {
    return ssoAppendImpl(s, data, len, null, 0, 0, 0);
}

export fn if_sso_append_ex(s: ?*Sso, mem: ?*anyopaque, category: c_int, tab: u32, origin: u32, data: ?[*]const u8, len: usize) callconv(.c) c_int {
    if (mem == null) return abi.ERR_INVALID;
    return ssoAppendImpl(s, data, len, mem, category, tab, origin);
}

export fn if_sso_eq(a: ?*const Sso, b: ?*const Sso) callconv(.c) bool {
    const x = a orelse return false;
    const y = b orelse return false;
    const lx = if_sso_len(x);
    const ly = if_sso_len(y);
    if (lx != ly) return false;
    if (lx == 0) return true;
    return c.memcmp(if_sso_cstr(x), if_sso_cstr(y), lx) == 0;
}

export fn if_sso_eq_cstr(a: ?*const Sso, b: ?[*:0]const u8) callconv(.c) bool {
    const x = a orelse return false;
    const y = b orelse return false;
    const n = abi.boundedLen(y, abi.max_cstr_scan) orelse return false;
    if (if_sso_len(x) != n) return false;
    if (n == 0) return true;
    return c.memcmp(if_sso_cstr(x), y, n) == 0;
}

export fn if_sso_hash(a: ?*const Sso) callconv(.c) u32 {
    const x = a orelse return 0;
    return hashBytes(if_sso_cstr(x), if_sso_len(x));
}

export fn if_sso_copy(dst: ?*Sso, src: ?*const Sso) callconv(.c) c_int {
    const src_str = src orelse return abi.ERR_INVALID;
    return if_sso_set(dst, if_sso_cstr(src_str), if_sso_len(src_str));
}

export fn if_sso_copy_ex(dst: ?*Sso, mem: ?*anyopaque, category: c_int, tab: u32, origin: u32, src: ?*const Sso) callconv(.c) c_int {
    const src_str = src orelse return abi.ERR_INVALID;
    return if_sso_set_ex(dst, mem, category, tab, origin, if_sso_cstr(src_str), if_sso_len(src_str));
}

const VALUE_TAG_BASE: u64 = 0x7ffc000000000000;
const VALUE_CANON_NAN: u64 = 0x7ff8000000000000;

fn valueTagged(tag: u64, payload: u32) u64 {
    return VALUE_TAG_BASE | (tag << 32) | payload;
}

fn valueIsDoubleBits(v: u64) bool {
    return (v & VALUE_TAG_BASE) != VALUE_TAG_BASE;
}

export fn if_value_from_double(d: f64) callconv(.c) u64 {
    const bits: u64 = @bitCast(d);
    const exp = bits & 0x7ff0000000000000;
    const mant = bits & 0x000fffffffffffff;
    if (exp == 0x7ff0000000000000 and mant != 0) return VALUE_CANON_NAN;
    return bits;
}

export fn if_value_to_double(v: u64) callconv(.c) f64 {
    return @bitCast(v);
}

export fn if_value_is_double(v: u64) callconv(.c) bool {
    return valueIsDoubleBits(v);
}

export fn if_value_tag(v: u64) callconv(.c) c_int {
    if (valueIsDoubleBits(v)) return 0;
    const tag: u64 = (v >> 32) & 0xffff;
    if (tag == 0 or tag > 7) return -1;
    return @intCast(tag);
}

export fn if_value_from_int32(n: i32) callconv(.c) u64 {
    return valueTagged(1, @bitCast(n));
}

export fn if_value_to_int32(v: u64, out: ?*i32) callconv(.c) bool {
    if (if_value_tag(v) != 1) return false;
    if (out) |o| o.* = @bitCast(@as(u32, @intCast(v & 0xffffffff)));
    return true;
}

export fn if_value_from_bool(b: bool) callconv(.c) u64 {
    return valueTagged(2, if (b) 1 else 0);
}

export fn if_value_to_bool(v: u64, out: ?*bool) callconv(.c) bool {
    if (if_value_tag(v) != 2) return false;
    if (out) |o| o.* = (v & 0xffffffff) != 0;
    return true;
}

export fn if_value_null() callconv(.c) u64 {
    return valueTagged(3, 0);
}

export fn if_value_undefined() callconv(.c) u64 {
    return valueTagged(4, 0);
}

export fn if_value_from_object_handle(h: u32) callconv(.c) u64 {
    return valueTagged(5, h);
}

export fn if_value_object_handle(v: u64) callconv(.c) u32 {
    if (if_value_tag(v) != 5) return 0;
    return @intCast(v & 0xffffffff);
}

export fn if_value_from_string_id(id: u32) callconv(.c) u64 {
    return valueTagged(6, id);
}

export fn if_value_string_id(v: u64) callconv(.c) u32 {
    if (if_value_tag(v) != 6) return 0;
    return @intCast(v & 0xffffffff);
}

export fn if_value_from_symbol_id(id: u32) callconv(.c) u64 {
    return valueTagged(7, id);
}

export fn if_value_symbol_id(v: u64) callconv(.c) u32 {
    if (if_value_tag(v) != 7) return 0;
    return @intCast(v & 0xffffffff);
}

export fn if_value_is_truthy(v: u64) callconv(.c) bool {
    const tag = if_value_tag(v);
    switch (tag) {
        0 => {
            const d = if_value_to_double(v);
            return d != 0 and d == d;
        },
        1 => return (v & 0xffffffff) != 0,
        2 => return (v & 0xffffffff) != 0,
        3, 4 => return false,
        5, 6, 7 => return true,
        else => return false,
    }
}

export fn if_value_equals(a: u64, b: u64) callconv(.c) bool {
    const ta = if_value_tag(a);
    const tb = if_value_tag(b);
    if (ta == 0 and tb == 0) {
        const da = if_value_to_double(a);
        const db = if_value_to_double(b);
        if (da != da and db != db) return true;
        return da == db;
    }
    if (ta == 1 and tb == 0) {
        var n: i32 = 0;
        _ = if_value_to_int32(a, &n);
        return @as(f64, @floatFromInt(n)) == if_value_to_double(b);
    }
    if (ta == 0 and tb == 1) return if_value_equals(b, a);
    return a == b;
}
