// iF part template (iF v0.1a1). Copy this file, rename it and its
// exports (if_template_* -> your own names), then select it in iFCM
// (combo --files your_part.zig, or add it to a chunk) to build it
// into the iF core. A part is plain Zig with C-ABI exports.
// No external libraries. illca = rendering/DOM/CSS side,
// Fin = JS/Wasm side; a part may provide either or both.
//
// Lifecycle: if_template_init() once at core start (idempotent),
// if_template_deinit() once at shutdown (idempotent). Deinit
// resets settings and last_error to their load-time defaults
// (init_count is history and is kept), so a later init starts
// from known state. Settings (jit / memory limit / tor / cache
// limit) may be changed before or after init and are read back
// with the matching getters.
// if_template_eval / if_template_render are the hooks a real part
// implements; this template returns abi.ERR_NOT_IMPLEMENTED so a
// missing implementation fails loudly instead of pretending.
// The ifcm declaration below must list every named module this
// part imports (@import("name"), not paths): iFCM wires exactly
// those modules into the build, for abi and any other provider.
// PartInfo values must come from abi.makePartInfo so the size
// field always matches the library layout.
// Start a new part with `ifcm template new --name mypart mypart.zig`:
// it renames provides and every if_template_* export for you, so the
// copy cannot collide with this template's symbols in an archive.
// Keep export names unique across every part you select together;
// iFCM rejects duplicate exports before building. Declare every
// named import in requires (auto-discovery and combo wiring read
// it), and keep helper files as path imports inside this part
// instead of selecting them as separate parts.
// ifcm: provides=template requires=abi

const std = @import("std");
const abi = @import("abi");

var g_initialized: std.atomic.Value(bool) = .init(false);
var g_init_count: std.atomic.Value(u32) = .init(0);
var g_jit: std.atomic.Value(bool) = .init(true);
var g_memory_limit_mb: std.atomic.Value(u32) = .init(512);
var g_cache_limit_mb: std.atomic.Value(u32) = .init(64);
var g_tor: std.atomic.Value(bool) = .init(false);
var g_last_error: std.atomic.Value(c_int) = .init(abi.OK);
// One lock for every state transition, so deinit's reset and
// the hooks' initialized/last_error pair are never half-seen.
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

// Counters saturate instead of wrapping: a wrapped init count
// would read as "never initialized" after 2^32 cycles.
fn saturatingInc(counter: *std.atomic.Value(u32)) void {
    var current = counter.load(.seq_cst);
    while (current != std.math.maxInt(u32)) {
        if (counter.cmpxchgWeak(current, current + 1, .seq_cst, .seq_cst)) |actual| {
            current = actual;
        } else return;
    }
}

export fn if_template_answer() callconv(.c) c_int {
    return 42;
}
export fn if_template_name() callconv(.c) [*:0]const u8 {
    return "template";
}
export fn if_template_version() callconv(.c) [*:0]const u8 {
    return "v0.1a1";
}
export fn if_template_version_code() callconv(.c) u32 {
    return abi.version;
}
export fn if_template_info() callconv(.c) abi.PartInfo {
    return abi.makePartInfo("template");
}
export fn if_template_init() callconv(.c) c_int {
    lockState();
    defer unlockState();
    if (g_initialized.swap(true, .seq_cst)) return abi.OK;
    saturatingInc(&g_init_count);
    g_last_error.store(abi.OK, .seq_cst);
    return abi.OK;
}
export fn if_template_deinit() callconv(.c) void {
    lockState();
    defer unlockState();
    g_initialized.store(false, .seq_cst);
    g_jit.store(true, .seq_cst);
    g_memory_limit_mb.store(512, .seq_cst);
    g_cache_limit_mb.store(64, .seq_cst);
    g_tor.store(false, .seq_cst);
    g_last_error.store(abi.OK, .seq_cst);
}
export fn if_template_is_initialized() callconv(.c) c_int {
    lockState();
    defer unlockState();
    return if (g_initialized.load(.seq_cst)) 1 else 0;
}
export fn if_template_init_count() callconv(.c) u32 {
    return g_init_count.load(.seq_cst);
}
export fn if_template_last_error() callconv(.c) c_int {
    lockState();
    defer unlockState();
    return g_last_error.load(.seq_cst);
}
export fn if_template_set_jit(on: c_int) callconv(.c) void {
    lockState();
    defer unlockState();
    g_jit.store(on != 0, .seq_cst);
}
export fn if_template_get_jit() callconv(.c) c_int {
    lockState();
    defer unlockState();
    return if (g_jit.load(.seq_cst)) 1 else 0;
}
export fn if_template_set_memory_limit_mb(mb: u32) callconv(.c) void {
    // 0 would read as both "unlimited" and "no memory"; clamp to a
    // 16MB floor so the getter always reports an effective limit.
    lockState();
    defer unlockState();
    g_memory_limit_mb.store(@min(@max(mb, 16), 1048576), .seq_cst);
}
export fn if_template_get_memory_limit_mb() callconv(.c) u32 {
    lockState();
    defer unlockState();
    return g_memory_limit_mb.load(.seq_cst);
}
export fn if_template_set_cache_limit_mb(mb: u32) callconv(.c) void {
    lockState();
    defer unlockState();
    g_cache_limit_mb.store(@min(@max(mb, 1), 1048576), .seq_cst);
}
export fn if_template_get_cache_limit_mb() callconv(.c) u32 {
    lockState();
    defer unlockState();
    return g_cache_limit_mb.load(.seq_cst);
}
export fn if_template_set_tor(on: c_int) callconv(.c) void {
    lockState();
    defer unlockState();
    g_tor.store(on != 0, .seq_cst);
}
export fn if_template_get_tor() callconv(.c) c_int {
    lockState();
    defer unlockState();
    return if (g_tor.load(.seq_cst)) 1 else 0;
}
export fn if_template_capabilities() callconv(.c) u32 {
    // This template implements neither hook yet; report no capability
    // instead of claiming eval/render/tor/jit it does not provide.
    return 0;
}
// Fin hook: evaluate script text. A real part replaces this body.
// NULL script is ERR_INVALID, never a dereference.
export fn if_template_eval(script: ?[*:0]const u8) callconv(.c) c_int {
    lockState();
    defer unlockState();
    if (script == null) {
        g_last_error.store(abi.ERR_INVALID, .seq_cst);
        return abi.ERR_INVALID;
    }
    if (!g_initialized.load(.seq_cst)) {
        g_last_error.store(abi.ERR_NOT_INITIALIZED, .seq_cst);
        return abi.ERR_NOT_INITIALIZED;
    }
    g_last_error.store(abi.ERR_NOT_IMPLEMENTED, .seq_cst);
    return abi.ERR_NOT_IMPLEMENTED;
}
// illca hook: render url into a width x height frame.
export fn if_template_render(url: ?[*:0]const u8, width: u32, height: u32) callconv(.c) c_int {
    lockState();
    defer unlockState();
    if (url == null or url.?[0] == 0 or width == 0 or height == 0 or width > 16384 or height > 16384 or @as(u64, width) * height > 268435456) {
        g_last_error.store(abi.ERR_INVALID, .seq_cst);
        return abi.ERR_INVALID;
    }
    if (!g_initialized.load(.seq_cst)) {
        g_last_error.store(abi.ERR_NOT_INITIALIZED, .seq_cst);
        return abi.ERR_NOT_INITIALIZED;
    }
    g_last_error.store(abi.ERR_NOT_IMPLEMENTED, .seq_cst);
    return abi.ERR_NOT_IMPLEMENTED;
}

// Buffer-out convention for parts that return text: the caller owns
// `out`; the part writes at most out_len bytes including the NUL and
// returns the byte count it needed (excluding NUL), so a too-small
// buffer is detectable (return >= out_len) and retryable. NULL out
// with out_len 0 is a pure size query. Negative = abi error code.
// Copy `text` into the caller's buffer under the convention above.
// Returns the needed byte count (excluding NUL); a return value
// >= out_len means the text was truncated and the caller retries
// with a bigger buffer. The buffer is always NUL-terminated when
// out_len > 0.
fn writeTextOut(text: []const u8, out: ?[*]u8, out_len: usize) c_int {
    if (out) |buf| {
        if (out_len > 0) {
            const n = @min(text.len, out_len - 1);
            @memcpy(buf[0..n], text[0..n]);
            buf[n] = 0;
        }
    }
    return @intCast(@min(text.len, 2147483647));
}

export fn if_template_eval_into(script: ?[*:0]const u8, out: ?[*]u8, out_len: usize) callconv(.c) c_int {
    lockState();
    defer unlockState();
    // Every error path leaves a valid caller buffer defined as
    // the empty string, never stale bytes from a previous call.
    if (out != null and out_len > 0) _ = writeTextOut("", out, out_len);
    if (script == null or (out == null and out_len != 0)) {
        g_last_error.store(abi.ERR_INVALID, .seq_cst);
        return abi.ERR_INVALID;
    }
    if (!g_initialized.load(.seq_cst)) {
        g_last_error.store(abi.ERR_NOT_INITIALIZED, .seq_cst);
        return abi.ERR_NOT_INITIALIZED;
    }
    // A real part evaluates here and returns writeTextOut(result,
    // out, out_len). The template has no evaluator, so it says so
    // instead of returning empty text that looks like a result;
    // the caller buffer is still defined (empty string) so it
    // never holds stale bytes from a previous call.
    _ = writeTextOut("", out, out_len);
    g_last_error.store(abi.ERR_NOT_IMPLEMENTED, .seq_cst);
    return abi.ERR_NOT_IMPLEMENTED;
}
