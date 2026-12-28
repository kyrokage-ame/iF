// ifcm: provides=api requires=abi
const std = @import("std");
const abi = @import("abi");
var g_jit: std.atomic.Value(bool) = .init(true);
var g_memory_limit_mb: std.atomic.Value(u32) = .init(512);
var g_tor: std.atomic.Value(bool) = .init(false);
var g_cache_hits: std.atomic.Value(u64) = .init(0);
var g_cache_misses: std.atomic.Value(u64) = .init(0);
var g_selected_parts: std.atomic.Value(u32) = .init(0);
var g_cache_limit_mb: std.atomic.Value(u32) = .init(64);
var g_initialized: std.atomic.Value(bool) = .init(false);
const part_names = [_][*:0]const u8{ "abi", "illca", "fin", "template", "api" };
// Registered names are retained (copied) so duplicates are
// rejected and the count is the number of distinct parts, not
// the number of calls. Fixed storage: no allocator in the ABI.
const max_registered_parts = 64;
var g_registered_names: [max_registered_parts][128]u8 = @splat(@splat(0));
var g_registered_lens: [max_registered_parts]u8 = @splat(0);
var g_registered_count: usize = 0;
// One lock for every state transition: deinit resets settings,
// selection, cache counters and registrations as one step, and
// no setter/getter can observe a half-reset state.
var g_state_lock: std.atomic.Value(bool) = .init(false);
// Recursive: a hook running under the lock may call back into
// this part's own getters/setters, and a plain spinlock would
// deadlock that thread against itself. Only the owner thread
// touches the depth; the owner id is cleared before the lock is
// released, so seeing our own id means we already hold it.
var g_state_owner: std.atomic.Value(u64) = .init(0);
// Validity is separate from the id: 0 is a real thread id
// on some platforms, and a 0 sentinel would make a
// recursive call from that thread spin against itself.
var g_state_owner_valid: std.atomic.Value(bool) = .init(false);
var g_state_depth: usize = 0;

fn lockState() void {
    const me: u64 = @intCast(std.Thread.getCurrentId());
    if (g_state_owner_valid.load(.seq_cst) and
        g_state_owner.load(.seq_cst) == me) {
        // A wrapped depth would read as "not held" on unlock and
        // release the lock under a live critical section.
        if (g_state_depth == std.math.maxInt(usize))
            @panic("iF state lock reentered too deeply");
        g_state_depth += 1;
        return;
    }
    // Yield while waiting: a bare spin burns a core for the
    // whole critical section of another thread.
    while (g_state_lock.swap(true, .seq_cst)) std.Thread.yield() catch {};
    g_state_owner.store(me, .seq_cst);
    g_state_owner_valid.store(true, .seq_cst);
    g_state_depth = 1;
}
fn unlockState() void {
    if (g_state_depth == 0) @panic("iF state lock unlocked while not held");
    g_state_depth -= 1;
    if (g_state_depth == 0) {
        g_state_owner_valid.store(false, .seq_cst);
        g_state_owner.store(0, .seq_cst);
        g_state_lock.store(false, .seq_cst);
    }
}

// Counters saturate instead of wrapping back to small values.
fn saturatingInc64(counter: *std.atomic.Value(u64)) void {
    var current = counter.load(.seq_cst);
    while (current != std.math.maxInt(u64)) {
        if (counter.cmpxchgWeak(current, current + 1, .seq_cst, .seq_cst)) |actual| {
            current = actual;
        } else return;
    }
}

export fn if_version() callconv(.c) u32 {
    return abi.version;
}
export fn if_part_count() callconv(.c) u32 {
    return part_names.len;
}
export fn if_select_parts(mask: u32) callconv(.c) u32 {
    const selected = mask & ((@as(u32, 1) << @intCast(part_names.len)) - 1);
    lockState();
    defer unlockState();
    g_selected_parts.store(selected, .seq_cst);
    return selected;
}
export fn if_selected_parts() callconv(.c) u32 {
    lockState();
    defer unlockState();
    return g_selected_parts.load(.seq_cst);
}
export fn if_template_register(name: ?[*:0]const u8) callconv(.c) c_int {
    const n = name orelse return abi.ERR_INVALID;
    var len: usize = 0;
    while (n[len] != 0) : (len += 1) {
        if (len >= 127 or n[len] < 0x20 or n[len] == 0x7f) return abi.ERR_INVALID;
    }
    if (len == 0) return abi.ERR_INVALID;
    // Built-in part names are taken: registering "abi" as a
    // new part would make the registry and if_part_name
    // disagree about what that name refers to.
    for (part_names) |builtin| {
        if (std.mem.eql(u8, std.mem.span(builtin), n[0..len]))
            return abi.ERR_INVALID;
    }
    lockState();
    defer unlockState();
    for (0..g_registered_count) |i| {
        if (g_registered_lens[i] == len and
            std.mem.eql(u8, g_registered_names[i][0..len], n[0..len]))
            return abi.ERR_INVALID;
    }
    if (g_registered_count >= max_registered_parts)
        return abi.ERR_OUT_OF_MEMORY;
    @memcpy(g_registered_names[g_registered_count][0..len], n[0..len]);
    g_registered_names[g_registered_count][len] = 0;
    g_registered_lens[g_registered_count] = @intCast(len);
    g_registered_count += 1;
    return abi.OK;
}
export fn if_cache_record(hit: c_int) callconv(.c) void {
    lockState();
    defer unlockState();
    if (hit != 0) saturatingInc64(&g_cache_hits) else saturatingInc64(&g_cache_misses);
}
export fn if_cache_hits() callconv(.c) u64 {
    lockState();
    defer unlockState();
    return g_cache_hits.load(.seq_cst);
}
export fn if_cache_misses() callconv(.c) u64 {
    lockState();
    defer unlockState();
    return g_cache_misses.load(.seq_cst);
}
export fn if_set_jit(on: c_int) callconv(.c) void {
    lockState();
    defer unlockState();
    g_jit.store(on != 0, .seq_cst);
}
export fn if_get_jit() callconv(.c) c_int {
    lockState();
    defer unlockState();
    return if (g_jit.load(.seq_cst)) 1 else 0;
}
export fn if_set_memory_limit_mb(mb: u32) callconv(.c) void {
    // Same floors as the template part: 0 must not read as both
    // "unlimited" and "no memory".
    lockState();
    defer unlockState();
    g_memory_limit_mb.store(@min(@max(mb, 16), 1048576), .seq_cst);
}
export fn if_get_memory_limit_mb() callconv(.c) u32 {
    lockState();
    defer unlockState();
    return g_memory_limit_mb.load(.seq_cst);
}
export fn if_set_tor(on: c_int) callconv(.c) void {
    lockState();
    defer unlockState();
    g_tor.store(on != 0, .seq_cst);
}
export fn if_get_tor() callconv(.c) c_int {
    lockState();
    defer unlockState();
    return if (g_tor.load(.seq_cst)) 1 else 0;
}

export fn if_version_string() callconv(.c) [*:0]const u8 {
    return abi.version_string;
}
export fn if_error_string(code: c_int) callconv(.c) [*:0]const u8 {
    return switch (code) {
        abi.OK => "ok",
        abi.ERR_INVALID => "invalid argument",
        abi.ERR_NOT_INITIALIZED => "not initialized",
        abi.ERR_NOT_IMPLEMENTED => "not implemented",
        abi.ERR_OUT_OF_MEMORY => "out of memory",
        abi.ERR_NETWORK => "network error",
        abi.ERR_TIMEOUT => "timeout",
        abi.ERR_CANCELLED => "cancelled",
        abi.ERR_UNSUPPORTED => "unsupported",
        else => "unknown error",
    };
}
export fn if_init() callconv(.c) c_int {
    lockState();
    defer unlockState();
    g_initialized.store(true, .seq_cst);
    return abi.OK;
}
// Deinit is a full reset to the load-time state: settings back
// to defaults, selection/cache counters/registrations cleared.
// A later init therefore starts from known state, and settings
// changed before that init apply on top of the defaults.
export fn if_deinit() callconv(.c) void {
    lockState();
    defer unlockState();
    g_initialized.store(false, .seq_cst);
    g_jit.store(true, .seq_cst);
    g_memory_limit_mb.store(512, .seq_cst);
    g_cache_limit_mb.store(64, .seq_cst);
    g_tor.store(false, .seq_cst);
    g_selected_parts.store(0, .seq_cst);
    g_cache_hits.store(0, .seq_cst);
    g_cache_misses.store(0, .seq_cst);
    g_registered_count = 0;
    g_registered_lens = @splat(0);
    g_registered_names = @splat(@splat(0));
}
export fn if_is_initialized() callconv(.c) c_int {
    lockState();
    defer unlockState();
    return if (g_initialized.load(.seq_cst)) 1 else 0;
}
export fn if_part_name(index: u32) callconv(.c) ?[*:0]const u8 {
    if (index >= part_names.len) return null;
    return part_names[index];
}
export fn if_registered_part_count() callconv(.c) u32 {
    lockState();
    defer unlockState();
    return @intCast(g_registered_count);
}
export fn if_set_cache_limit_mb(mb: u32) callconv(.c) void {
    lockState();
    defer unlockState();
    g_cache_limit_mb.store(@min(@max(mb, 1), 1048576), .seq_cst);
}
export fn if_get_cache_limit_mb() callconv(.c) u32 {
    lockState();
    defer unlockState();
    return g_cache_limit_mb.load(.seq_cst);
}
export fn if_part_info_size() callconv(.c) u32 {
    return abi.part_info_size;
}
