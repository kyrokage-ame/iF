const std = @import("std");
const c = struct {
    const FILE = opaque {};
    extern "c" var stdout: *FILE;
    extern "c" var stdin: *FILE;
    extern "c" fn fputs(s: [*:0]const u8, f: *FILE) c_int;
    extern "c" fn fflush(f: *FILE) c_int;
    extern "c" fn fopen(path: [*:0]const u8, mode: [*:0]const u8) ?*FILE;
    extern "c" fn fclose(f: *FILE) c_int;
    extern "c" fn fseek(f: *FILE, off: c_long, whence: c_int) c_int;
    extern "c" fn ftell(f: *FILE) c_long;
    extern "c" fn fread(ptr: *anyopaque, size: usize, n: usize, f: *FILE) usize;
    extern "c" fn ferror(f: *FILE) c_int;
    extern "c" fn fwrite(ptr: *const anyopaque, size: usize, n: usize, f: *FILE) usize;
    extern "c" fn fgets(buf: [*]u8, n: c_int, f: *FILE) ?[*]u8;
    extern "c" fn system(cmd: [*:0]const u8) c_int;
    extern "c" fn fork() c_int;
    extern "c" fn waitpid(pid: c_int, status: *c_int, opts: c_int) c_int;
    extern "c" fn getrusage(who: c_int, ru: *anyopaque) c_int;
    extern "c" fn wait4(pid: c_int, status: *c_int, opts: c_int, ru: *Rusage) c_int;
    const Rusage = extern struct { utime_sec: c_long, utime_usec: c_long, stime_sec: c_long, stime_usec: c_long, maxrss: c_long, rest: [14]c_long };
    extern "c" fn _exit(code: c_int) noreturn;
    extern "c" fn stat(path: [*:0]const u8, buf: *Stat) c_int;
    extern "c" fn clock_gettime(clk: c_int, ts: *Timespec) c_int;
    extern "c" fn getenv(name: [*:0]const u8) ?[*:0]const u8;
    extern "c" var environ: [*:null]const ?[*:0]const u8;
    extern "c" fn popen(cmd: [*:0]const u8, mode: [*:0]const u8) ?*FILE;
    extern "c" fn pclose(f: *FILE) c_int;
    extern "c" fn getpid() c_int;
    extern "c" fn kill(pid: c_int, sig: c_int) c_int;
    extern "c" fn setsid() c_int;
    extern "c" fn nanosleep(req: *const Timespec, rem: ?*Timespec) c_int;
    extern "c" fn rename(old: [*:0]const u8, new: [*:0]const u8) c_int;
    extern "c" fn pipe(fds: *[2]c_int) c_int;
    extern "c" fn dup2(oldfd: c_int, newfd: c_int) c_int;
    extern "c" fn close(fd: c_int) c_int;
    extern "c" fn read(fd: c_int, buf: *anyopaque, n: usize) isize;
    extern "c" fn execl(path: [*:0]const u8, arg0: [*:0]const u8, arg1: [*:0]const u8, arg2: [*:0]const u8, arg3: ?[*:0]const u8) c_int;
    extern "c" fn poll(fds: *PollFd, nfds: c_ulong, timeout_ms: c_int) c_int;
    const PollFd = extern struct { fd: c_int, events: c_short, revents: c_short };
    extern "c" fn unlink(path: [*:0]const u8) c_int;
    extern "c" fn open(path: [*:0]const u8, flags: c_int, mode: c_int) c_int;
    extern "c" fn fdopen(fd: c_int, mode: [*:0]const u8) ?*FILE;
    extern "c" fn fileno(f: *FILE) c_int;
    extern "c" fn fstat(fd: c_int, buf: *Stat) c_int;
    extern "c" fn fsync(fd: c_int) c_int;
    extern "c" fn fchmod(fd: c_int, mode: c_int) c_int;
    const SEEK_END = 2;
    const SEEK_SET = 0;
    const CLOCK_MONOTONIC = 1;
    const Timespec = extern struct { tv_sec: c_long, tv_nsec: c_long };
    const Stat = extern struct { bytes: [144]u8 align(8) };
};
const CHUNKS = [_][]const u8{ "chunk00", "chunk01", "chunk02", "chunk03", "chunk04", "chunk05", "chunk06", "chunk07", "chunk08", "chunk09", "chunk10", "chunk11", "chunk12", "chunk13" };
const OSES = [_][]const u8{ "linux", "windows", "macos", "android", "ios" };
const DISTROS = [_][]const u8{ "generic", "debian", "ubuntu", "fedora", "arch", "alpine", "opensuse", "void", "gentoo", "nixos" };
const ARCHES = [_][]const u8{ "x86_64", "aarch64", "x86", "arm", "riscv64", "loongarch64" };
const PACKAGES = [_][]const u8{ "none", "appimage", "deb", "rpm", "arch", "alpine", "tar.gz" };

var g_alloc: std.mem.Allocator = undefined;
var g_root: []const u8 = ".";
var g_src: []const u8 = "";
var g_strip: bool = false;
var g_zig: []const u8 = "zig";
var g_jobs: usize = 4;
var g_hits: std.atomic.Value(usize) = .init(0);
var g_misses: std.atomic.Value(usize) = .init(0);
var g_adopted: std.atomic.Value(usize) = .init(0);
var g_failed: std.atomic.Value(usize) = .init(0);
// Set when a path/import list could not be built completely;
// cache lookups must fail closed instead of hashing a
// truncated dependency set into a stale hit.
var g_alloc_failed: std.atomic.Value(usize) = .init(0);
var g_dep_missing: std.atomic.Value(usize) = .init(0);
var g_sched_lock: std.atomic.Value(bool) = .init(false);
var g_mem_budget_kb: u64 = 0;
var g_mem_reserved_kb: u64 = 0;
var g_running: usize = 0;
var g_peak_running: usize = 0;
var g_root_explicit: bool = false;
var g_combo_target: []const u8 = "";
var g_zig_version: []const u8 = "";
var g_source_date_epoch: ?i64 = null;
var g_package_epoch_ms: std.atomic.Value(i64) = .init(-1);
var g_cmd_timeout_ms: i64 = 0;
var g_print_lock: std.atomic.Value(bool) = .init(false);
var g_print_failed: std.atomic.Value(bool) = .init(false);
var g_gui_eof: bool = false;
var g_find_timeout_ms: i64 = 120_000;
var g_write_lock: std.atomic.Value(bool) = .init(false);
var g_memo_lock: std.atomic.Value(bool) = .init(false);
var g_version_lock: std.atomic.Value(bool) = .init(false);
// Bulk packaging stages into a sibling directory under dist and
// only moves files into dist once every format succeeded.
var g_dist_override: []const u8 = "";

fn lockSpin(lock: *std.atomic.Value(bool)) void {
    while (lock.swap(true, .seq_cst)) std.Thread.yield() catch {};
}
fn unlockSpin(lock: *std.atomic.Value(bool)) void {
    lock.store(false, .seq_cst);
}

// The arena behind g_alloc is not thread-safe, but `build` compiles
// chunks on several threads that all allocate (paths, hashes, file
// contents). Serialize every allocator operation so parallel jobs
// cannot corrupt the arena. Allocations are never freed (process
// lifetime), exactly as with the bare arena.
const LockedAllocator = struct {
    child: std.mem.Allocator,
    lock: std.atomic.Value(bool) = .init(false),
    fn acquire(self: *LockedAllocator) void {
        while (self.lock.swap(true, .seq_cst)) std.Thread.yield() catch {};
    }
    fn release(self: *LockedAllocator) void {
        self.lock.store(false, .seq_cst);
    }
    fn allocFn(ctx: *anyopaque, len: usize, alignment: std.mem.Alignment, ret_addr: usize) ?[*]u8 {
        const self: *LockedAllocator = @ptrCast(@alignCast(ctx));
        self.acquire();
        defer self.release();
        return self.child.vtable.alloc(self.child.ptr, len, alignment, ret_addr);
    }
    fn resizeFn(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, new_len: usize, ret_addr: usize) bool {
        const self: *LockedAllocator = @ptrCast(@alignCast(ctx));
        self.acquire();
        defer self.release();
        return self.child.vtable.resize(self.child.ptr, memory, alignment, new_len, ret_addr);
    }
    fn remapFn(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, new_len: usize, ret_addr: usize) ?[*]u8 {
        const self: *LockedAllocator = @ptrCast(@alignCast(ctx));
        self.acquire();
        defer self.release();
        return self.child.vtable.remap(self.child.ptr, memory, alignment, new_len, ret_addr);
    }
    fn freeFn(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, ret_addr: usize) void {
        const self: *LockedAllocator = @ptrCast(@alignCast(ctx));
        self.acquire();
        defer self.release();
        self.child.vtable.free(self.child.ptr, memory, alignment, ret_addr);
    }
    const vtable = std.mem.Allocator.VTable{
        .alloc = allocFn,
        .resize = resizeFn,
        .remap = remapFn,
        .free = freeFn,
    };
    fn allocator(self: *LockedAllocator) std.mem.Allocator {
        return .{ .ptr = self, .vtable = &vtable };
    }
};
var g_locked_alloc: LockedAllocator = undefined;

fn print(comptime fmt: []const u8, args: anytype) void {
    // Parallel chunk builds print concurrently; keep each message whole.
    while (g_print_lock.swap(true, .seq_cst)) std.Thread.yield() catch {};
    defer g_print_lock.store(false, .seq_cst);
    var buf: [8192]u8 = undefined;
    if (std.fmt.bufPrintSentinel(&buf, fmt, args, 0)) |str| {
        for (str) |*ch| {
            if ((ch.* < 0x20 and ch.* != '\n' and ch.* != '\t') or ch.* == 0x7f) ch.* = '?';
        }
        if (c.fputs(str.ptr, c.stdout) < 0) g_print_failed.store(true, .seq_cst);
    } else |_| {
        const big = std.fmt.allocPrintSentinel(g_alloc, fmt, args, 0) catch {
            _ = c.fputs("[ifcm] a long message was dropped: out of memory\n", c.stdout);
            g_print_failed.store(true, .seq_cst);
            return;
        };
        for (big) |*ch| {
            if ((ch.* < 0x20 and ch.* != '\n' and ch.* != '\t') or ch.* == 0x7f) ch.* = '?';
        }
        if (c.fputs(big.ptr, c.stdout) < 0) g_print_failed.store(true, .seq_cst);
    }
    if (c.fflush(c.stdout) != 0) g_print_failed.store(true, .seq_cst);
}

fn clockMs(clk: c_int) ?i64 {
    var ts: c.Timespec = .{ .tv_sec = 0, .tv_nsec = 0 };
    if (c.clock_gettime(clk, &ts) != 0) return null;
    return @as(i64, ts.tv_sec) * 1000 + @divTrunc(@as(i64, ts.tv_nsec), 1_000_000);
}

fn nowMs() i64 {
    const os_tag = @import("builtin").os.tag;
    const monotonic: c_int = switch (os_tag) {
        .macos, .ios, .tvos, .watchos, .visionos => 6,
        .freebsd, .dragonfly => 4,
        .netbsd, .openbsd => 3,
        else => c.CLOCK_MONOTONIC,
    };
    return clockMs(monotonic) orelse clockMs(0) orelse 0;
}

// Wall-clock epoch milliseconds for package metadata timestamps.
// nowMs is monotonic uptime; using it as an epoch stamped every
// package with 1970 + uptime. SOURCE_DATE_EPOCH, when set, pins
// every stamp in the run (reproducible packages); without it the
// first wall-clock reading is cached so one package cannot carry
// two different build dates across a second boundary.
fn epochMs() i64 {
    if (g_source_date_epoch) |sde| return sde * 1000;
    const cached = g_package_epoch_ms.load(.seq_cst);
    if (cached >= 0) return cached;
    const now = clockMs(0) orelse 0;
    _ = g_package_epoch_ms.cmpxchgStrong(-1, now, .seq_cst, .seq_cst);
    return g_package_epoch_ms.load(.seq_cst);
}

// A malformed SOURCE_DATE_EPOCH must fail, not silently fall back
// to wall time: the caller asked for reproducible stamps and a
// quiet fallback would ship non-reproducible bytes as pinned.
// Canonical seconds only, capped at the i32 range the rpm header
// can carry exactly (a larger value would clamp there and differ
// between formats).
fn parseSourceDateEpoch() bool {
    const raw = c.getenv("SOURCE_DATE_EPOCH") orelse return true;
    const text = std.mem.span(raw);
    var value: u64 = 0;
    var ok = text.len >= 1 and text.len <= 10 and
        (text.len == 1 or text[0] != '0');
    for (text) |ch| {
        if (!std.ascii.isDigit(ch)) {
            ok = false;
        } else {
            value = value * 10 + (ch - '0');
        }
    }
    if (value > 2147483647) ok = false;
    if (!ok) {
        print("invalid SOURCE_DATE_EPOCH: {s} (canonical seconds, 0..2147483647)\n", .{text});
        return false;
    }
    g_source_date_epoch = @intCast(value);
    return true;
}

// Presence is not consent: IFCM_ADOPT_OBJECTS=0 / =false / empty
// must not enable the opt-in they name. Only "=1" enables, as the
// usage text already spells it.
fn envFlagEnabled(name: [*:0]const u8) bool {
    const raw = c.getenv(name) orelse return false;
    return std.mem.eql(u8, std.mem.span(raw), "1");
}

const max_read_bytes: usize = 512 * 1024 * 1024;

fn readFileLimit(path: []const u8, limit: usize) ?[]u8 {
    const f = openRegularFile(path) orelse return null;
    defer _ = c.fclose(f);
    const before = statFromFd(c.fileno(f));
    if (before) |info| {
        if (info.size > limit) return null;
    }
    if (c.fseek(f, 0, c.SEEK_END) != 0) return null;
    const end = c.ftell(f);
    if (end < 0) return null;
    const len: usize = @intCast(end);
    if (len > limit) return null;
    if (before) |info| {
        if (info.size != len) return null;
    }
    if (c.fseek(f, 0, c.SEEK_SET) != 0) return null;
    const buf = g_alloc.alloc(u8, len) catch return null;
    if (len > 0 and c.fread(buf.ptr, 1, len, f) != len) return null;
    // The file must not have grown between ftell and fread: a
    // silently truncated read would hash/parse as a shorter file.
    var extra: [1]u8 = undefined;
    if (c.fread(&extra, 1, 1, f) != 0) return null;
    if (c.ferror(f) != 0) return null;
    // Same-size rewrite during the read mixes two versions into
    // one buffer; the descriptor's stamp must be unchanged.
    if (before) |info| {
        const after = statFromFd(c.fileno(f)) orelse return null;
        if (after.size != info.size or after.mtime_ns != info.mtime_ns or
            after.dev != info.dev or after.ino != info.ino) return null;
    }
    return buf;
}

fn readFile(path: []const u8) ?[]u8 {
    return readFileLimit(path, max_read_bytes);
}

fn writeFile(path: []const u8, data: []const u8) bool {
    if (path.len == 0 or std.mem.indexOfScalar(u8, path, 0) != null) return false;
    var pbuf: [4096]u8 = undefined;
    const pz = std.fmt.bufPrintSentinel(&pbuf, "{s}", .{path}, 0) catch return false;
    const f = c.fopen(pz.ptr, "wb") orelse return false;
    const wrote = data.len == 0 or c.fwrite(data.ptr, 1, data.len, f) == data.len;
    const closed = c.fclose(f) == 0;
    return wrote and closed;
}

// Write via a sibling temp file + rename, so a crash mid-write never
// leaves a truncated file at the real path (a truncated cache
// manifest or binding would otherwise look like a finished output).
var g_tmp_counter: std.atomic.Value(usize) = .init(0);

// Exclusive-create write for platforms without the Linux/
// Darwin open flags below: fopen "wbx" fails if the temp
// name already exists (planted symlink included) instead of
// following it. null = name taken, retry with the next seq.
fn writeFileExclusive(path: []const u8, data: []const u8) ?bool {
    var pbuf: [4096]u8 = undefined;
    const pz = std.fmt.bufPrintSentinel(&pbuf, "{s}", .{path}, 0) catch return false;
    const f = c.fopen(pz.ptr, "wbx") orelse
        return if (fileExists(path)) null else false;
    const wrote = data.len == 0 or c.fwrite(data.ptr, 1, data.len, f) == data.len;
    const closed = c.fclose(f) == 0;
    return wrote and closed;
}

fn writeFileAtomic(path: []const u8, data: []const u8) bool {
    if (path.len == 0 or std.mem.indexOfScalar(u8, path, 0) != null) return false;
    // Exclusive-create the temp file: a predictable temp name
    // opened with fopen("wb") would follow a planted symlink and
    // overwrite its target before the rename.
    var attempt: usize = 0;
    while (attempt < 32) : (attempt += 1) {
        const seq = g_tmp_counter.fetchAdd(1, .seq_cst);
        const tmp = std.fmt.allocPrint(g_alloc, "{s}.tmp-{d}-{d}", .{ path, c.getpid(), seq }) catch return false;
        var tbuf: [4096]u8 = undefined;
        const tz = std.fmt.bufPrintSentinel(&tbuf, "{s}", .{tmp}, 0) catch return false;
        var wrote = false;
        const os_tag = @import("builtin").os.tag;
        const is_linux = os_tag == .linux;
        const is_darwin = switch (os_tag) {
            .macos, .ios, .tvos, .watchos, .visionos => true,
            else => false,
        };
        if (is_linux or is_darwin) {
            // Darwin flag values differ; the fopen("wb") fallback
            // followed a planted temp symlink and never fsynced.
            const o_wronly: c_int = 0o1;
            const o_creat: c_int = if (is_linux) 0o100 else 0x0200;
            const o_excl: c_int = if (is_linux) 0o200 else 0x0800;
            const o_cloexec: c_int = if (is_linux) 0o2000000 else 0x01000000;
            const fd = c.open(tz.ptr, o_wronly | o_creat | o_excl | o_cloexec, 0o600);
            if (fd >= 0) {
                // Rename must not silently drop the executable bit
                // (or tighten a shared package to 0600): keep the
                // replaced file's mode, else plain 0644.
                const want_mode: c_int = if (statInfo(path)) |info|
                    @intCast(info.mode & 0o777)
                else
                    0o644;
                if (c.fchmod(fd, want_mode) != 0) {
                    _ = c.close(fd);
                    _ = c.unlink(tz.ptr);
                    return false;
                }
            }
            if (fd < 0) continue;
            const f = c.fdopen(fd, "wb") orelse {
                _ = c.close(fd);
                _ = c.unlink(tz.ptr);
                return false;
            };
            wrote = data.len == 0 or c.fwrite(data.ptr, 1, data.len, f) == data.len;
            if (wrote and c.fflush(f) != 0) wrote = false;
            if (wrote and c.fsync(c.fileno(f)) != 0) wrote = false;
            if (c.fclose(f) != 0) wrote = false;
        } else {
            wrote = writeFileExclusive(tmp, data) orelse continue;
        }
        if (!wrote) {
            _ = c.unlink(tz.ptr);
            return false;
        }
        var pbuf: [4096]u8 = undefined;
        const pz = std.fmt.bufPrintSentinel(&pbuf, "{s}", .{path}, 0) catch {
            _ = c.unlink(tz.ptr);
            return false;
        };
        if (c.rename(tz.ptr, pz.ptr) != 0) {
            _ = c.unlink(tz.ptr);
            return false;
        }
        if (is_linux or is_darwin) {
            // The rename itself must survive a crash, not just
            // the file bytes: fsync the parent directory too, or
            // a power loss can resurrect the previous file (or
            // none) at a path this call reported as written.
            const slash = std.mem.lastIndexOfScalar(u8, path, '/');
            const dir = if (slash) |at|
                (if (at == 0) "/" else path[0..at])
            else
                ".";
            var dbuf: [4096]u8 = undefined;
            const dz = std.fmt.bufPrintSentinel(&dbuf, "{s}", .{dir}, 0) catch return false;
            const dfd = c.open(dz.ptr, 0, 0);
            if (dfd < 0) return false;
            const synced = c.fsync(dfd) == 0;
            _ = c.close(dfd);
            if (!synced) return false;
        }
        return true;
    }
    return false;
}

fn fileExists(path: []const u8) bool {
    var pbuf: [4096]u8 = undefined;
    const pz = std.fmt.bufPrintSentinel(&pbuf, "{s}", .{path}, 0) catch return false;
    var st: c.Stat = undefined;
    return c.stat(pz.ptr, &st) == 0;
}

fn mtime(path: []const u8) i64 {
    var pbuf: [4096]u8 = undefined;
    const pz = std.fmt.bufPrintSentinel(&pbuf, "{s}", .{path}, 0) catch return 0;
    var st: c.Stat = undefined;
    if (c.stat(pz.ptr, &st) != 0) return 0;
    if (@import("builtin").os.tag != .linux) return 0;
    return @intCast(std.mem.readInt(c_long, st.bytes[88..96], .little));
}

const StatInfo = struct { size: u64, mtime_ns: i128, dev: u64, ino: u64, mode: u32 = 0 };

// Linux struct stat layout (x86_64/aarch64 generic): st_dev 0,
// st_ino 8, st_size 48, st_mtim 88 (sec) / 96 (nsec). On other
// systems return null so callers fall back to the safe path
// (rescan / rebuild) instead of trusting wrong offsets.
fn statInfo(path: []const u8) ?StatInfo {
    if (@import("builtin").os.tag != .linux) return null;
    var pbuf: [4096]u8 = undefined;
    const pz = std.fmt.bufPrintSentinel(&pbuf, "{s}", .{path}, 0) catch return null;
    var st: c.Stat = undefined;
    if (c.stat(pz.ptr, &st) != 0) return null;
    const sec: i128 = std.mem.readInt(i64, st.bytes[88..96], .little);
    const nsec: i128 = std.mem.readInt(i64, st.bytes[96..104], .little);
    return .{
        .size = std.mem.readInt(u64, st.bytes[48..56], .little),
        .mtime_ns = sec * 1_000_000_000 + nsec,
        .dev = std.mem.readInt(u64, st.bytes[0..8], .little),
        .ino = std.mem.readInt(u64, st.bytes[8..16], .little),
        .mode = std.mem.readInt(u32, st.bytes[24..28], .little),
    };
}

fn statFromFd(fd: c_int) ?StatInfo {
    if (@import("builtin").os.tag != .linux) return null;
    var st: c.Stat = undefined;
    if (c.fstat(fd, &st) != 0) return null;
    const sec: i128 = std.mem.readInt(i64, st.bytes[88..96], .little);
    const nsec: i128 = std.mem.readInt(i64, st.bytes[96..104], .little);
    return .{
        .size = std.mem.readInt(u64, st.bytes[48..56], .little),
        .mtime_ns = sec * 1_000_000_000 + nsec,
        .dev = std.mem.readInt(u64, st.bytes[0..8], .little),
        .ino = std.mem.readInt(u64, st.bytes[8..16], .little),
        .mode = std.mem.readInt(u32, st.bytes[24..28], .little),
    };
}

// Open a regular file without a stat/fopen race: on Linux the
// descriptor itself is checked with fstat, and O_NONBLOCK keeps a
// FIFO swapped in after any earlier stat from blocking the open.
// A path containing NUL is refused: the C string would silently
// truncate it to a different file.
fn openRegularFile(path: []const u8) ?*c.FILE {
    if (path.len == 0 or std.mem.indexOfScalar(u8, path, 0) != null) return null;
    var pbuf: [4096]u8 = undefined;
    const pz = std.fmt.bufPrintSentinel(&pbuf, "{s}", .{path}, 0) catch return null;
    if (@import("builtin").os.tag == .linux) {
        const o_nonblock: c_int = 0o4000;
        const o_cloexec: c_int = 0o2000000;
        const fd = c.open(pz.ptr, o_nonblock | o_cloexec, 0);
        if (fd < 0) return null;
        const info = statFromFd(fd) orelse {
            _ = c.close(fd);
            return null;
        };
        if (info.mode & 0o170000 != 0o100000) {
            _ = c.close(fd);
            return null;
        }
        const f = c.fdopen(fd, "rb") orelse {
            _ = c.close(fd);
            return null;
        };
        return f;
    }
    if (statInfo(path)) |info| {
        if (info.mode & 0o170000 != 0o100000) return null;
    }
    return c.fopen(pz.ptr, "rb");
}

fn fileSize(path: []const u8) ?u64 {
    const info = statInfo(path) orelse return null;
    return info.size;
}

// True when both paths name the same file (hard link / symlink
// alias), which a lexical path comparison cannot see.
fn sameFile(a: []const u8, b: []const u8) bool {
    if (std.mem.eql(u8, normalizePath(a), normalizePath(b))) return true;
    const ia = statInfo(a) orelse return false;
    const ib = statInfo(b) orelse return false;
    return ia.dev == ib.dev and ia.ino == ib.ino and ia.ino != 0;
}

// Fail closed: an unquotable path or a failed test counts as a
// symlink, so callers refuse instead of writing through it.
fn isSymlinkPath(path: []const u8) bool {
    if (path.len == 0 or std.mem.indexOfScalar(u8, path, 0) != null) return true;
    const cmd = std.fmt.allocPrint(g_alloc, "test -L {s}", .{shellQuote(path)}) catch return true;
    return runCmd(cmd);
}

// Every component of a relative path, not just the last: a
// symlinked ancestor redirects writes below it exactly like a
// symlinked final component. (Absolute paths are the caller's
// explicit choice and may legitimately pass through /tmp-style
// links, so callers apply this to relative paths only.)
fn hasSymlinkComponent(path: []const u8) bool {
    if (path.len == 0 or std.mem.indexOfScalar(u8, path, 0) != null) return true;
    var i: usize = 1;
    while (i < path.len) : (i += 1) {
        if (path[i] == '/' and isSymlinkPath(path[0..i])) return true;
    }
    return isSymlinkPath(path);
}

// Components strictly below g_root: the root itself is the
// caller's choice, but a planted link inside it (root/iF ->
// elsewhere) must not redirect generated files out of the tree.
fn hasSymlinkBelowRoot(path: []const u8) bool {
    if (!std.mem.startsWith(u8, path, g_root)) return isSymlinkPath(path);
    const rest = path[g_root.len..];
    if (rest.len == 0 or rest[0] != '/') return isSymlinkPath(path);
    var i: usize = g_root.len + 1;
    while (i < path.len) : (i += 1) {
        if (path[i] == '/' and isSymlinkPath(path[0..i])) return true;
    }
    return isSymlinkPath(path);
}

// Environment that can change what the compiler emits or which
// tools run: part of every cache key, unset distinguished from
// empty. PATH also decides which zig a bare name resolves to.
// PATH is left out: the toolchain is identified by the resolved zig
// binary's content hash (zigVersion), and keying on PATH would drop
// every object whenever an unrelated directory joins PATH.
const cache_env_names = [_][*:0]const u8{
    "HOME", "TMPDIR", "CC", "CXX", "AR", "RANLIB",
    "CPATH", "C_INCLUDE_PATH", "CPLUS_INCLUDE_PATH", "LIBRARY_PATH",
    "SDKROOT", "MACOSX_DEPLOYMENT_TARGET", "IPHONEOS_DEPLOYMENT_TARGET",
    "ANDROID_NDK_HOME", "ANDROID_HOME", "SOURCE_DATE_EPOCH",
    "ZIG_SYSTEM_LINKER_HACK", "ZIG_GLOBAL_CACHE_DIR", "ZIG_LOCAL_CACHE_DIR",
    // Flags and tool selectors a wrapper or the host toolchain
    // honours even when zig itself ignores them: changing any of
    // these can change emitted bytes, so a cache hit across the
    // change would reuse objects built under other conditions.
    "CFLAGS", "CXXFLAGS", "CPPFLAGS", "LDFLAGS", "LD", "AS", "NM",
    "STRIP", "OBJCOPY", "OBJDUMP", "READELF", "PKG_CONFIG",
    "PKG_CONFIG_PATH", "PKG_CONFIG_LIBDIR", "CMAKE_PREFIX_PATH",
    "LD_LIBRARY_PATH", "DYLD_LIBRARY_PATH",
    "DYLD_FALLBACK_LIBRARY_PATH", "LANG", "LC_ALL", "TZ",
    "ZERO_AR_DATE", "CCACHE_DIR", "SCCACHE_DIR", "RUSTFLAGS",
    "GOFLAGS", "JAVA_HOME", "ANDROID_SDK_ROOT", "NDK_HOME",
    "DEVELOPER_DIR", "TOOLCHAINS",
    // iFCM's own switches change what is built or adopted.
    "IFCM_ZIG", "ZIG", "IFCM_ADOPT_OBJECTS", "IFCM_NO_INDEX",
    "IFCM_INDEX_DIR", "IFCM_SIGNING_POLICY",
    // More selectors a wrapper/host toolchain honours: archive and
    // resource tools, MSVC include/lib paths, deployment targets
    // for the other Apple platforms, NDK roots, pkg-config sysroot,
    // make flags, compression defaults baked into package bytes,
    // ccache/sccache switches, and identity strings some tools
    // embed (USER/LOGNAME/HOSTNAME, BUILD_PATH_PREFIX_MAP).
    "ARFLAGS", "WINDRES", "DLLTOOL", "RC", "INCLUDE", "LIB",
    "LIBPATH", "VCINSTALLDIR", "WindowsSdkDir",
    "TVOS_DEPLOYMENT_TARGET", "WATCHOS_DEPLOYMENT_TARGET",
    "XROS_DEPLOYMENT_TARGET", "IPHONESIMULATOR_DEPLOYMENT_TARGET",
    "ANDROID_NDK_ROOT", "NDK_ROOT", "PKG_CONFIG_SYSROOT_DIR",
    "CMAKE_TOOLCHAIN_FILE", "MAKEFLAGS", "GNUMAKEFLAGS", "LDLIBS",
    "LIBS", "ARCHFLAGS", "GZIP", "XZ_DEFAULTS", "ZSTD_CLEVEL",
    "CCACHE_DISABLE", "SCCACHE_CACHE_SIZE", "RUSTC", "CARGO_HOME",
    "GOCACHE", "JAVA_TOOL_OPTIONS", "PYTHONHASHSEED", "LC_CTYPE",
    "LANGUAGE", "DESTDIR", "PREFIX", "USER", "LOGNAME", "HOSTNAME",
    "BUILD_PATH_PREFIX_MAP",
    // Loader injection and wrapper-script options change what
    // the tools themselves do, not just what they are told.
    "LD_PRELOAD", "DYLD_INSERT_LIBRARIES", "LD_AUDIT",
    "GCC_EXEC_PREFIX", "COMPILER_PATH", "PYTHONPATH",
    "PERL5OPT", "RUBYOPT", "NODE_OPTIONS", "_JAVA_OPTIONS",
    "JDK_JAVA_OPTIONS", "CROSS_COMPILE", "SYSROOT",
    "WASI_SDK_PATH", "EMSDK", "PLATFORM_NAME", "ARCHS",
    // Loader behaviour and build-identity stamps that change
    // emitted or packaged bytes under the same sources.
    "DYLD_FORCE_FLAT_NAMESPACE", "LD_BIND_NOW",
    "LD_DYNAMIC_WEAK", "GLIBC_TUNABLES", "CCACHE_PREFIX",
    "CCACHE_BASEDIR", "TZDIR", "KBUILD_BUILD_TIMESTAMP",
    "DEB_BUILD_OPTIONS", "FAKEROOTKEY",
    // Toolchain roots/selectors the wrappers and host tools
    // honour: a different zig lib dir, rustup toolchain, Go
    // root, JDK or NDK root emits different bytes from the
    // same sources, so a hit across the change is stale.
    "ZIG_LIB_DIR", "RUSTUP_HOME", "RUSTUP_TOOLCHAIN",
    "CARGO_TARGET_DIR", "GOPATH", "GOROOT", "ANDROID_NDK",
    "NDK", "JDK_HOME", "GRADLE_OPTS", "MAVEN_OPTS",
    "DOTNET_ROOT", "NUGET_PACKAGES", "LLVM_CONFIG",
    "CLANG_RESOURCE_DIR", "GCC_INSTALL_PREFIX",
};

fn hashCacheEnv(hasher: *std.crypto.hash.sha2.Sha256) void {
    for (cache_env_names) |name| {
        hashField(hasher, "env-name:", std.mem.span(name));
        if (c.getenv(name)) |value| {
            hashField(hasher, "env-value:", std.mem.span(value));
        } else {
            hashField(hasher, "env-unset:", "");
        }
    }
}

// The file a bare zig name actually resolves to through PATH
// (first executable regular file wins, empty entry = cwd), so
// its content hash can join the toolchain identity. A name with
// a slash is already a path.
fn resolvedZigPath() ?[]const u8 {
    if (std.mem.indexOfScalar(u8, g_zig, '/') != null) return g_zig;
    const path_env = c.getenv("PATH") orelse return null;
    var it = std.mem.splitScalar(u8, std.mem.span(path_env), ':');
    while (it.next()) |dir| {
        const cand = std.fmt.allocPrint(g_alloc, "{s}/{s}", .{
            if (dir.len == 0) "." else dir, g_zig,
        }) catch return null;
        if (statInfo(cand)) |info| {
            if (info.mode & 0o170000 == 0o100000 and info.mode & 0o111 != 0)
                return cand;
        } else if (@import("builtin").os.tag != .linux and fileExists(cand)) {
            return cand;
        }
    }
    return null;
}

fn sleepMs(ms: i64) void {
    var req = c.Timespec{ .tv_sec = @intCast(@divTrunc(ms, 1000)), .tv_nsec = @intCast(@mod(ms, 1000) * 1_000_000) };
    _ = c.nanosleep(&req, null);
}

fn shellQuote(s: []const u8) []const u8 {
    var out: std.ArrayList(u8) = .empty;
    out.ensureTotalCapacity(g_alloc, s.len * 4 + 2) catch {
        _ = g_alloc_failed.fetchAdd(1, .seq_cst);
        return "''";
    };
    out.appendAssumeCapacity('\'');
    for (s) |ch| {
        if (ch == '\'') out.appendSliceAssumeCapacity("'\\''") else out.appendAssumeCapacity(ch);
    }
    out.appendAssumeCapacity('\'');
    return out.items;
}

// Escape a value embedded in a double-quoted shell string inside
// a generated file (rpm spec / PKGBUILD / APKBUILD).
fn shellDoubleQuoteEscape(s: []const u8) []const u8 {
    var out: std.ArrayList(u8) = .empty;
    if (std.mem.indexOfAny(u8, s, "\n\r") != null) {
        // A newline inside a double-quoted value in a generated
        // script ends the quoted string; there is no escape for it
        // in this context, so fail closed instead of emitting it.
        _ = g_alloc_failed.fetchAdd(1, .seq_cst);
        return "";
    }
    out.ensureTotalCapacity(g_alloc, s.len * 2) catch {
        _ = g_alloc_failed.fetchAdd(1, .seq_cst);
        return "";
    };
    for (s) |ch| {
        if (ch == '"' or ch == '$' or ch == '`' or ch == '\\') out.appendAssumeCapacity('\\');
        out.appendAssumeCapacity(ch);
    }
    return out.items;
}

// Lexically resolve "." and ".." so the same file reached through
// different relative paths is one cache/dependency node, and an
// import cycle through ".." cannot recurse forever.
fn normalizePath(path: []const u8) []const u8 {
    const absolute = std.mem.startsWith(u8, path, "/");
    var parts: std.ArrayList([]const u8) = .empty;
    var failed = false;
    var it = std.mem.splitScalar(u8, path, '/');
    while (it.next()) |seg| {
        if (seg.len == 0 or std.mem.eql(u8, seg, ".")) continue;
        if (std.mem.eql(u8, seg, "..")) {
            if (parts.items.len > 0 and !std.mem.eql(u8, parts.items[parts.items.len - 1], "..")) {
                _ = parts.pop();
            } else if (!absolute) parts.append(g_alloc, seg) catch { failed = true; };
            continue;
        }
        parts.append(g_alloc, seg) catch { failed = true; };
    }
    var out: std.ArrayList(u8) = .empty;
    if (absolute) out.append(g_alloc, '/') catch { failed = true; };
    for (parts.items, 0..) |seg, i| {
        if (i > 0) out.append(g_alloc, '/') catch { failed = true; };
        out.appendSlice(g_alloc, seg) catch { failed = true; };
    }
    if (failed) {
        _ = g_alloc_failed.fetchAdd(1, .seq_cst);
        return path;
    }
    if (out.items.len == 0) return if (absolute) "/" else ".";
    return out.items;
}

const ShellResult = struct { status: c_int, timed_out: bool = false };

// Run a shell command, optionally with a wall-clock timeout
// (IFCM_CMD_TIMEOUT_MS). The child gets its own session so the
// whole process group (shell + command + grandchildren that did
// not setsid themselves) can be killed on timeout instead of
// hanging iFCM forever.
fn runShell(cmd: []const u8) ShellResult {
    if (std.mem.indexOfScalar(u8, cmd, 0) != null) return .{ .status = -1 };
    const z = std.fmt.allocPrintSentinel(g_alloc, "{s}", .{cmd}, 0) catch return .{ .status = -1 };
    if (g_cmd_timeout_ms <= 0) return .{ .status = c.system(z.ptr) };
    const pid = c.fork();
    if (pid < 0) return .{ .status = -1 };
    if (pid == 0) {
        _ = c.setsid();
        const st = c.system(z.ptr);
        c._exit(@intCast(exitCodeOf(st)));
    }
    const deadline = nowMs() + g_cmd_timeout_ms;
    var wait_errors: usize = 0;
    while (true) {
        var status: c_int = 0;
        const done = c.waitpid(pid, &status, 1); // WNOHANG
        if (done == pid) {
            // Child exit code already encodes signal deaths as
            // 128+signal via exitCodeOf in the child.
            return .{ .status = status };
        }
        if (done < 0) {
            // EINTR and friends: retry briefly instead of
            // abandoning a still-running child.
            wait_errors += 1;
            if (wait_errors > 1000) {
                // Giving up must still stop the child: an orphaned
                // build writing outputs after iFCM reported
                // failure is a tamper/stop leak.
                _ = c.kill(-pid, 9);
                _ = c.kill(pid, 9);
                var status2: c_int = 0;
                _ = c.waitpid(pid, &status2, 0);
                return .{ .status = -1 };
            }
            sleepMs(1);
            continue;
        }
        if (nowMs() >= deadline) {
            _ = c.kill(-pid, 9);
            _ = c.kill(pid, 9);
            var status2: c_int = 0;
            _ = c.waitpid(pid, &status2, 0);
            print("[timeout] command killed after {d}ms: {s}\n", .{ g_cmd_timeout_ms, cmd[0..@min(cmd.len, 160)] });
            return .{ .status = -1, .timed_out = true };
        }
        sleepMs(5);
    }
}

fn runCmd(cmd: []const u8) bool {
    const r = runShell(cmd);
    return !r.timed_out and r.status == 0;
}

// The toolchain identity that goes into every cache key: the zig
// version string (queried once), falling back to the binary's
// size+mtime when `zig version` cannot run, so upgrading zig at
// the same path never reuses objects built by the old compiler.
fn captureCommand(cmd: []const u8, max: usize) ?[]u8 {
    const z = std.fmt.allocPrintSentinel(g_alloc, "{s}", .{cmd}, 0) catch return null;
    const f = c.popen(z.ptr, "r") orelse return null;
    const buf = g_alloc.alloc(u8, max) catch {
        _ = c.pclose(f);
        return null;
    };
    var total: usize = 0;
    var over = false;
    while (true) {
        if (total == buf.len) {
            var extra: [1]u8 = undefined;
            if (c.fread(&extra, 1, 1, f) != 0) over = true;
            break;
        }
        const n = c.fread(buf[total..].ptr, 1, buf.len - total, f);
        if (n == 0) break;
        total += n;
    }
    const read_ok = c.ferror(f) == 0;
    const ok = c.pclose(f) == 0;
    if (!ok or !read_ok or over or total == 0) return null;
    return buf[0..total];
}

fn zigEnvIdentity() []const u8 {
    const cmd = std.fmt.allocPrint(g_alloc, "{s} env", .{shellQuote(g_zig)}) catch
        return "env-unavailable";
    const data = captureCommand(cmd, 65536) orelse return "env-unavailable";
    const digest = sha256Hex(data);
    // Extract "zig_exe": "<path>" without a JSON parser. An escaped
    // path is not guessed at: it hashes as unhashable, which still
    // differs from every successfully hashed identity.
    const key = std.mem.indexOf(u8, data, "\"zig_exe\"") orelse
        return std.fmt.allocPrint(g_alloc, "env-sha256={s}:exe-unhashable", .{digest}) catch "env-unavailable";
    const colon = std.mem.indexOfScalarPos(u8, data, key, ':') orelse
        return std.fmt.allocPrint(g_alloc, "env-sha256={s}:exe-unhashable", .{digest}) catch "env-unavailable";
    const open = std.mem.indexOfScalarPos(u8, data, colon, '"') orelse
        return std.fmt.allocPrint(g_alloc, "env-sha256={s}:exe-unhashable", .{digest}) catch "env-unavailable";
    const close = std.mem.indexOfScalarPos(u8, data, open + 1, '"') orelse
        return std.fmt.allocPrint(g_alloc, "env-sha256={s}:exe-unhashable", .{digest}) catch "env-unavailable";
    const exe = data[open + 1 .. close];
    if (exe.len == 0 or std.mem.indexOfScalar(u8, exe, '\\') != null)
        return std.fmt.allocPrint(g_alloc, "env-sha256={s}:exe-unhashable", .{digest}) catch "env-unavailable";
    if (fileSha256Hex(exe)) |exe_digest| {
        return std.fmt.allocPrint(g_alloc, "env-sha256={s}:exe-sha256={s}", .{ digest, exe_digest }) catch "env-unavailable";
    }
    return std.fmt.allocPrint(g_alloc, "env-sha256={s}:exe-unhashable", .{digest}) catch "env-unavailable";
}

fn zigVersion() []const u8 {
    if (g_zig_version.len > 0) return g_zig_version;
    lockSpin(&g_version_lock);
    defer unlockSpin(&g_version_lock);
    if (g_zig_version.len > 0) return g_zig_version;
    var found: []const u8 = "";
    const failed_before = g_alloc_failed.load(.seq_cst);
    const cmd = std.fmt.allocPrint(g_alloc, "{s} version", .{shellQuote(g_zig)}) catch "";
    if (cmd.len > 0 and g_alloc_failed.load(.seq_cst) == failed_before) {
        if (std.fmt.allocPrintSentinel(g_alloc, "{s}", .{cmd}, 0)) |z| {
            if (c.popen(z.ptr, "r")) |f| {
                var buf: [512]u8 = undefined;
                var total: usize = 0;
                var over = false;
                while (true) {
                    if (total == buf.len) {
                        var extra: [1]u8 = undefined;
                        if (c.fread(&extra, 1, 1, f) != 0) over = true;
                        break;
                    }
                    const n = c.fread(buf[total..].ptr, 1, buf.len - total, f);
                    if (n == 0) break;
                    total += n;
                }
                const read_ok = c.ferror(f) == 0;
                const ok = c.pclose(f) == 0;
                if (ok and read_ok and !over and total > 0 and buf[total - 1] == '\n') {
                    const line = std.mem.trim(u8, buf[0..total], " \t\r\n");
                    var valid = line.len > 0 and line.len <= 64 and
                        std.mem.indexOfAny(u8, line, " \t\r\n") == null;
                    for (line) |ch| {
                        if (!std.ascii.isAlphanumeric(ch) and ch != '.' and ch != '-' and ch != '+' and ch != '_') valid = false;
                    }
                    // A fake toolchain (true/echo/wrapper) can exit 0
                    // printing any word; a zig version is numeric
                    // MAJOR.MINOR..., so require that shape before
                    // trusting the identity in cache keys.
                    if (valid) {
                        const dot = std.mem.indexOfScalar(u8, line, '.') orelse line.len;
                        if (dot == 0 or dot + 1 >= line.len) valid = false;
                        for (line[0..dot]) |ch| if (!std.ascii.isDigit(ch)) {
                            valid = false;
                        };
                        if (dot + 1 < line.len and !std.ascii.isDigit(line[dot + 1])) valid = false;
                    }
                    if (valid) {
                        found = g_alloc.dupe(u8, line) catch "";
                        if (resolvedZigPath()) |resolved| {
                            if (fileSha256Hex(resolved)) |digest| {
                                found = std.fmt.allocPrint(g_alloc, "{s}:path={s}:sha256={s}", .{ line, resolved, digest }) catch found;
                            } else {
                                found = std.fmt.allocPrint(g_alloc, "{s}:path={s}:unhashable", .{ line, resolved }) catch found;
                            }
                        } else {
                            found = std.fmt.allocPrint(g_alloc, "{s}:unresolved", .{line}) catch found;
                        }
                    }
                }
            }
        } else |_| {}
    }
    if (found.len == 0) {
        // Identity by content, not size+mtime: a same-size,
        // same-mtime toolchain swap must not reuse cached objects.
        if (resolvedZigPath()) |resolved| {
            if (fileSha256Hex(resolved)) |digest| {
                found = std.fmt.allocPrint(g_alloc, "unknown:path={s}:sha256={s}", .{ resolved, digest }) catch "unknown";
            } else if (statInfo(resolved)) |info| {
                found = std.fmt.allocPrint(g_alloc, "unknown:path={s}:size={d},mtime_ns={d}", .{ resolved, info.size, info.mtime_ns }) catch "unknown";
            } else {
                found = "unknown";
                print("[cache] warning: could not query zig version; cache keys use an unknown toolchain identity\n", .{});
            }
        } else if (statInfo(g_zig)) |info| {
            found = std.fmt.allocPrint(g_alloc, "unknown:size={d},mtime_ns={d}", .{ info.size, info.mtime_ns }) catch "unknown";
        } else {
            found = "unknown";
            print("[cache] warning: could not query zig version; cache keys use an unknown toolchain identity\n", .{});
        }
    }
    found = std.fmt.allocPrint(g_alloc, "{s}:{s}", .{ found, zigEnvIdentity() }) catch found;
    g_zig_version = found;
    return found;
}

fn hostTarget() []const u8 {
    const b = @import("builtin");
    return std.fmt.allocPrint(g_alloc, "{s}-{s}-{s}", .{ @tagName(b.cpu.arch), @tagName(b.os.tag), @tagName(b.abi) }) catch "host";
}

// Streaming SHA-256 of a regular file, without retaining it in
// the arena (objects/packages can be hundreds of MB).
fn fileSha256Hex(path: []const u8) ?[]const u8 {
    const f = openRegularFile(path) orelse return null;
    defer _ = c.fclose(f);
    const before = statFromFd(c.fileno(f));
    var h = std.crypto.hash.sha2.Sha256.init(.{});
    var chunk: [65536]u8 = undefined;
    var total: u64 = 0;
    while (true) {
        const n = c.fread(&chunk, 1, chunk.len, f);
        if (n > 0) {
            h.update(chunk[0..n]);
            total += n;
        }
        if (n < chunk.len) break;
    }
    // A short read from an I/O error is not EOF: hashing the
    // prefix would record a digest of a file that never existed.
    if (c.ferror(f) != 0) return null;
    if (before) |info| {
        if (total != info.size) return null;
        const after = statFromFd(c.fileno(f)) orelse return null;
        if (after.size != info.size or after.mtime_ns != info.mtime_ns or
            after.dev != info.dev or after.ino != info.ino) return null;
    }
    var d: [32]u8 = undefined;
    h.final(&d);
    const hex = std.fmt.bytesToHex(d, .lower);
    return g_alloc.dupe(u8, &hex) catch null;
}

// Cache manifest v2: "<input-hex> <object-size> <object-sha256>".
// The object hash catches same-size corruption/truncation that a
// size check cannot; v1 manifests simply miss and rebuild.
fn isLowerHex(text: []const u8) bool {
    for (text) |ch| {
        if (!std.ascii.isDigit(ch) and (ch < 'a' or ch > 'f')) return false;
    }
    return text.len > 0;
}

fn manifestMatches(manifest: []const u8, obj: []const u8, hex: []const u8) bool {
    // Exact v2 shape "<64hex> <size> <64hex>\n": tokenizing would
    // also accept tabs, CR, extra blank lines and leading zeros,
    // none of which writeManifest ever emits.
    const old = readFileLimit(manifest, 4096) orelse return false;
    if (hex.len != 64 or !isLowerHex(hex)) return false;
    if (old.len < 64 + 1 + 1 + 1 + 64 + 1 or old[old.len - 1] != '\n') return false;
    const body = old[0 .. old.len - 1];
    if (std.mem.indexOfAny(u8, body, "\t\r\n") != null) return false;
    var it = std.mem.splitScalar(u8, body, ' ');
    const old_hex = it.next() orelse return false;
    if (!std.mem.eql(u8, old_hex, hex)) return false;
    const size_text = it.next() orelse return false;
    if (size_text.len == 0 or (size_text.len > 1 and size_text[0] == '0')) return false;
    for (size_text) |ch| if (!std.ascii.isDigit(ch)) return false;
    const recorded = std.fmt.parseInt(u64, size_text, 10) catch return false;
    const recorded_hash = it.next() orelse return false;
    if (it.next() != null or recorded_hash.len != 64 or !isLowerHex(recorded_hash)) return false;
    const actual = fileSize(obj) orelse return false;
    if (recorded != actual or actual == 0) return false;
    const actual_hash = fileSha256Hex(obj) orelse return false;
    return std.mem.eql(u8, recorded_hash, actual_hash);
}

fn writeManifest(manifest: []const u8, obj: []const u8, hex: []const u8) bool {
    if (hex.len != 64 or !isLowerHex(hex)) return false;
    const size = fileSize(obj) orelse 0;
    if (size == 0) return false;
    const obj_hash = fileSha256Hex(obj) orelse return false;
    if (obj_hash.len != 64) return false;
    if (fileSize(obj) != size) return false;
    const body = std.fmt.allocPrint(g_alloc, "{s} {d} {s}\n", .{ hex, size, obj_hash }) catch return false;
    lockSpin(&g_write_lock);
    defer unlockSpin(&g_write_lock);
    return writeFileAtomic(manifest, body);
}


const ImportRef = struct { embed: bool, rel: []const u8, c_include: bool = false };

// Scan for @import("...") / @embedFile("...") outside comments and
// string/char literals, so a literal containing @import("x") is not
// treated as a dependency or a module requirement.
// A \\ multiline-string line starts a literal when it is at line
// start or follows an operator/keyword that expects an expression;
// a bare \\ elsewhere is not valid Zig outside a literal anyway.
fn multilineStringAt(data: []const u8, at: usize, line_start: bool) bool {
    if (line_start) return true;
    var j = at;
    while (j > 0 and (data[j - 1] == ' ' or data[j - 1] == '\t' or data[j - 1] == '\r')) j -= 1;
    if (j == 0) return true;
    if (std.mem.indexOfScalar(u8, "=([{,:>+-*/%!&|^~?", data[j - 1]) != null) return true;
    const words = [_][]const u8{ "return", "else", "try", "catch", "if", "while", "for", "orelse", "await" };
    for (words) |word| {
        if (j >= word.len and std.mem.eql(u8, data[j - word.len .. j], word)) {
            if (j == word.len or !(std.ascii.isAlphanumeric(data[j - word.len - 1]) or data[j - word.len - 1] == '_')) return true;
        }
    }
    return false;
}

fn scanImports(data: []const u8) std.ArrayList(ImportRef) {
    var out: std.ArrayList(ImportRef) = .empty;
    var i: usize = 0;
    var line_start = true;
    while (i < data.len) {
        const ch = data[i];
        if (ch == '\n') { line_start = true; i += 1; continue; }
        if (line_start and (ch == ' ' or ch == '\t' or ch == '\r')) { i += 1; continue; }
        if (ch == '\\' and i + 1 < data.len and data[i + 1] == '\\' and
            multilineStringAt(data, i, line_start))
        {
            while (i < data.len and data[i] != '\n') i += 1;
            continue;
        }
        line_start = false;
        if (ch == '/' and i + 1 < data.len and data[i + 1] == '/') {
            while (i < data.len and data[i] != '\n') i += 1;
            continue;
        }
        if (ch == '"' or ch == '\'') {
            const quote = ch;
            i += 1;
            while (i < data.len and data[i] != quote and data[i] != '\n') {
                if (data[i] == '\\') i += 1;
                if (i < data.len) i += 1;
            }
            if (i < data.len and data[i] == quote) i += 1;
            continue;
        }
        // @import / @embedFile with any whitespace before '(' and
        // the string; escapes in the path are decoded so the
        // dependency node is the real file, not the raw spelling.
        const needles = [_]struct { text: []const u8, embed: bool, c_include: bool = false }{
            .{ .text = "@import", .embed = false },
            .{ .text = "@embedFile", .embed = true },
            // A C header is a file dependency like an embed: when
            // it sits next to the source its content is hashed;
            // a system header at least contributes its name.
            .{ .text = "@cInclude", .embed = true, .c_include = true },
        };
        var matched = false;
        for (needles) |nd| {
            if (!std.mem.startsWith(u8, data[i..], nd.text)) continue;
            var j = i + nd.text.len;
            if (j < data.len and (std.ascii.isAlphanumeric(data[j]) or data[j] == '_')) continue;
            // Whitespace and // comments may sit between the
            // builtin, '(' and the string; missing that form
            // would drop a real dependency from the cache key.
            const skipWsComments = struct {
                fn f(data_: []const u8, at: usize) usize {
                    var k = at;
                    while (k < data_.len) {
                        if (data_[k] == ' ' or data_[k] == '\t' or data_[k] == '\r' or data_[k] == '\n') {
                            k += 1;
                        } else if (data_[k] == '/' and k + 1 < data_.len and data_[k + 1] == '/') {
                            while (k < data_.len and data_[k] != '\n') k += 1;
                        } else break;
                    }
                    return k;
                }
            }.f;
            j = skipWsComments(data, j);
            if (j >= data.len or data[j] != '(') continue;
            j = skipWsComments(data, j + 1);
            if (j >= data.len or data[j] != '"') continue;
            j += 1;
            var rel: std.ArrayList(u8) = .empty;
            var closed = false;
            while (j < data.len and data[j] != '\n') {
                if (data[j] == '"') { closed = true; j += 1; break; }
                if (data[j] == '\\' and j + 1 < data.len) {
                    const esc = data[j + 1];
                    if (esc == 'x') {
                        if (j + 3 >= data.len) {
                            _ = g_alloc_failed.fetchAdd(1, .seq_cst);
                            j = data.len;
                            break;
                        }
                        const v = std.fmt.parseInt(u8, data[j + 2 .. j + 4], 16) catch {
                            _ = g_alloc_failed.fetchAdd(1, .seq_cst);
                            j += 4;
                            continue;
                        };
                        rel.append(g_alloc, v) catch { _ = g_alloc_failed.fetchAdd(1, .seq_cst); };
                        j += 4;
                        continue;
                    }
                    if (esc == 'u') {
                        if (j + 2 >= data.len or data[j + 2] != '{') {
                            _ = g_alloc_failed.fetchAdd(1, .seq_cst);
                            j += 2;
                            continue;
                        }
                        const close = std.mem.indexOfScalarPos(u8, data, j + 3, '}') orelse {
                            _ = g_alloc_failed.fetchAdd(1, .seq_cst);
                            j = data.len;
                            break;
                        };
                        const digits = data[j + 3 .. close];
                        const cp = if (digits.len == 0 or digits.len > 6)
                            null
                        else
                            std.fmt.parseInt(u21, digits, 16) catch null;
                        if (cp == null or cp.? > 0x10FFFF or (cp.? >= 0xD800 and cp.? <= 0xDFFF)) {
                            _ = g_alloc_failed.fetchAdd(1, .seq_cst);
                            j = close + 1;
                            continue;
                        }
                        var ubuf: [4]u8 = undefined;
                        const ulen = std.unicode.utf8Encode(cp.?, &ubuf) catch {
                            _ = g_alloc_failed.fetchAdd(1, .seq_cst);
                            j = close + 1;
                            continue;
                        };
                        rel.appendSlice(g_alloc, ubuf[0..ulen]) catch { _ = g_alloc_failed.fetchAdd(1, .seq_cst); };
                        j = close + 1;
                        continue;
                    }
                    const decoded: ?u8 = switch (esc) {
                        'n' => '\n',
                        'r' => '\r',
                        't' => '\t',
                        '\\' => '\\',
                        '"' => '"',
                        '\'' => '\'',
                        else => null,
                    };
                    if (decoded) |byte| {
                        rel.append(g_alloc, byte) catch { _ = g_alloc_failed.fetchAdd(1, .seq_cst); };
                    } else {
                        // An escape Zig would reject must not be
                        // decoded into a plausible different path.
                        _ = g_alloc_failed.fetchAdd(1, .seq_cst);
                    }
                    j += 2;
                    continue;
                }
                rel.append(g_alloc, data[j]) catch { _ = g_alloc_failed.fetchAdd(1, .seq_cst); };
                j += 1;
            }
            if (closed and rel.items.len > 0 and std.mem.indexOfScalar(u8, rel.items, 0) == null) {
                out.append(g_alloc, .{ .embed = nd.embed, .rel = rel.items, .c_include = nd.c_include }) catch { _ = g_alloc_failed.fetchAdd(1, .seq_cst); };
            } else if (closed) {
                // Empty or NUL-bearing path: the C-string file
                // calls would open a truncated different file.
                _ = g_alloc_failed.fetchAdd(1, .seq_cst);
            }
            i = j;
            matched = true;
            break;
        }
        if (!matched) i += 1;
    }
    return out;
}

// Length-framed cache-key field: plain concatenation lets
// ("ab","c") and ("a","bc") collide into one key.
fn hashField(hasher: *std.crypto.hash.sha2.Sha256, tag: []const u8, bytes: []const u8) void {
    hasher.update(tag);
    var len_bytes: [8]u8 = undefined;
    std.mem.writeInt(u64, &len_bytes, bytes.len, .little);
    hasher.update(&len_bytes);
    hasher.update(bytes);
}

fn hashDeps(raw_path: []const u8, hasher: *std.crypto.hash.sha2.Sha256, visited: *std.StringHashMap(void), total: *usize) void {
    var stack: std.ArrayList([]const u8) = .empty;
    var queued = std.StringHashMap(void).init(g_alloc);
    stack.append(g_alloc, raw_path) catch {
        _ = g_alloc_failed.fetchAdd(1, .seq_cst);
        return;
    };
    queued.put(g_alloc.dupe(u8, normalizePath(raw_path)) catch {
        _ = g_alloc_failed.fetchAdd(1, .seq_cst);
        return;
    }, {}) catch {
        _ = g_alloc_failed.fetchAdd(1, .seq_cst);
        return;
    };
    while (stack.pop()) |raw| {
        const path = normalizePath(raw);
        if (visited.contains(path)) continue;
        visited.put(g_alloc.dupe(u8, path) catch {
            _ = g_alloc_failed.fetchAdd(1, .seq_cst);
            continue;
        }, {}) catch {
            // Skipping the content silently would hash a smaller
            // dependency set into a stale cache hit.
            _ = g_alloc_failed.fetchAdd(1, .seq_cst);
            continue;
        };
        const info = statInfo(path);
        const over_budget = total.* > 2 * 1024 * 1024 * 1024 or
            (info != null and info.?.size > 512 * 1024 * 1024);
        if (over_budget) {
            // Bound retained bytes, not content sensitivity: a
            // same-size rewrite past the budget must still change
            // the key, so stream-hash instead of hashing the path.
            // A .zig source at most 64MB is still read below so its
            // imports are scanned; past that the scan cannot be
            // complete and fails closed.
            const is_zig = std.mem.endsWith(u8, path, ".zig");
            if (is_zig and info != null and info.?.size > 64 * 1024 * 1024) {
                hashField(hasher, "over-budget-path:", path);
                print("[dep] source over 64MB, dependency scan incomplete: {s}\n", .{path});
                _ = g_alloc_failed.fetchAdd(1, .seq_cst);
                continue;
            }
            if (!is_zig) {
                hashField(hasher, "over-budget-path:", path);
                if (fileSha256Hex(path)) |digest| {
                    hashField(hasher, "over-budget-sha256:", digest);
                } else {
                    hashField(hasher, "over-budget-unhashable:", path);
                    _ = g_alloc_failed.fetchAdd(1, .seq_cst);
                }
                continue;
            }
        }
        const data = readFile(path) orelse {
            // Missing, or unreadable as a regular file: stream-
            // hash when possible so same-size rewrites count; a
            // genuinely missing dependency fails the scan closed
            // instead of keying on its name alone.
            hashField(hasher, "missing-or-oversize-path:", path);
            if (fileSha256Hex(path)) |digest| {
                hashField(hasher, "missing-or-oversize-sha256:", digest);
            } else {
                print("[dep] missing or unreadable dependency file: {s}\n", .{path});
                _ = g_dep_missing.fetchAdd(1, .seq_cst);
                _ = g_alloc_failed.fetchAdd(1, .seq_cst);
            }
            continue;
        };
        total.* +|= data.len;
        hashField(hasher, "dep-path:", path);
        hashField(hasher, "dep-data:", data);
        const dir = std.fs.path.dirname(path) orelse ".";
        for (scanImports(data).items) |imp| {
            const rel = imp.rel;
            if (std.mem.eql(u8, rel, "std") or std.mem.eql(u8, rel, "builtin") or std.mem.eql(u8, rel, "root")) continue;
            if (imp.c_include) {
                // Beside the source: content-hashed like any dep.
                // Elsewhere (system include path): the name is in
                // the key, and a missing local file is not an
                // error the compiler would not also resolve.
                const dep = std.fs.path.join(g_alloc, &.{ dir, rel }) catch {
                    _ = g_alloc_failed.fetchAdd(1, .seq_cst);
                    continue;
                };
                if (!queueDepCandidate(dep, visited, &queued, &stack)) {
                    hashField(hasher, "c-include:", rel);
                }
            } else if (imp.embed or std.mem.endsWith(u8, rel, ".zig") or std.mem.indexOfScalar(u8, rel, '/') != null) {
                const dep = std.fs.path.join(g_alloc, &.{ dir, rel }) catch {
                    _ = g_alloc_failed.fetchAdd(1, .seq_cst);
                    continue;
                };
                const dep_key = normalizePath(dep);
                if (!visited.contains(dep_key) and !queued.contains(dep_key)) {
                    queued.put(g_alloc.dupe(u8, dep_key) catch {
                        _ = g_alloc_failed.fetchAdd(1, .seq_cst);
                        continue;
                    }, {}) catch {
                        _ = g_alloc_failed.fetchAdd(1, .seq_cst);
                        continue;
                    };
                    stack.append(g_alloc, dep) catch { _ = g_alloc_failed.fetchAdd(1, .seq_cst); };
                }
            } else {
                // Named module: hash the conventional locations so
                // editing the provider invalidates importers. The
                // combo path additionally hashes the actual selected
                // provider files, which is the authoritative input.
                // A directory named like the candidate is not a
                // provider and must not stop the search.
                var hashed = false;
                const cand_a = std.fmt.allocPrint(g_alloc, "{s}/{s}.zig", .{ dir, rel }) catch "";
                if (cand_a.len == 0) _ = g_alloc_failed.fetchAdd(1, .seq_cst);
                if (cand_a.len > 0 and queueDepCandidate(cand_a, visited, &queued, &stack)) {
                    hashed = true;
                } else {
                    const cand_b = std.fmt.allocPrint(g_alloc, "{s}/../{s}.zig", .{ dir, rel }) catch "";
                    if (cand_b.len == 0) _ = g_alloc_failed.fetchAdd(1, .seq_cst);
                    if (cand_b.len > 0) hashed = queueDepCandidate(cand_b, visited, &queued, &stack);
                }
                if (!hashed) {
                    const cand = std.fmt.allocPrint(g_alloc, "{s}/iF/{s}.zig", .{ g_root, rel }) catch {
                        _ = g_alloc_failed.fetchAdd(1, .seq_cst);
                        continue;
                    };
                    hashed = queueDepCandidate(cand, visited, &queued, &stack);
                }
                if (!hashed) {
                    hashField(hasher, "module:", rel);
                }
            }
        }
    }
}

// Queue a named-module candidate when it is a regular file.
// Returns true when the candidate exists as a regular file (even
// if already visited/queued), false when it does not.
fn queueDepCandidate(cand: []const u8, visited: *std.StringHashMap(void), queued: *std.StringHashMap(void), stack: *std.ArrayList([]const u8)) bool {
    const key = normalizePath(cand);
    if (statInfo(key)) |info| {
        if (info.mode & 0o170000 != 0o100000) return false;
    } else if (@import("builtin").os.tag == .linux) {
        return false;
    } else if (!fileExists(key)) {
        return false;
    }
    if (!visited.contains(key) and !queued.contains(key)) {
        queued.put(g_alloc.dupe(u8, key) catch {
            _ = g_alloc_failed.fetchAdd(1, .seq_cst);
            return true;
        }, {}) catch {
            _ = g_alloc_failed.fetchAdd(1, .seq_cst);
            return true;
        };
        stack.append(g_alloc, cand) catch { _ = g_alloc_failed.fetchAdd(1, .seq_cst); };
    }
    return true;
}

const ChunkJob = struct {
    name: []const u8,
    target: []const u8,
    optimize: []const u8,
};

const CacheKey = struct {
    hex: [64]u8,
    total: usize,
    visited: std.StringHashMap(void),
};

fn chunkCacheKey(job: ChunkJob, src: []const u8) ?CacheKey {
    var hasher = std.crypto.hash.sha2.Sha256.init(.{});
    hashField(&hasher, "version:", "ifcm-cache-v8");
    hashField(&hasher, "src:", src);
    hashField(&hasher, "zig:", g_zig);
    hashField(&hasher, "zig-version:", zigVersion());
    hashCacheEnv(&hasher);
    hashField(&hasher, "target:", job.target);
    hashField(&hasher, "optimize:", job.optimize);
    hashField(&hasher, "link:", "-lc");
    var visited = std.StringHashMap(void).init(g_alloc);
    var total: usize = 0;
    const failed_before = g_alloc_failed.load(.seq_cst);
    hashDeps(src, &hasher, &visited, &total);
    if (g_alloc_failed.load(.seq_cst) != failed_before) return null;
    var digest: [32]u8 = undefined;
    hasher.final(&digest);
    return .{
        .hex = std.fmt.bytesToHex(digest, .lower),
        .total = total,
        .visited = visited,
    };
}

const MeasuredRun = struct { ok: bool = false, rss_kb: u64 = 0 };

// Like runShell, but reaps the shell with wait4 so the peak RSS of
// the command tree (Linux folds waited-for descendants into the
// child's ru_maxrss) is known per job even when jobs run in parallel.
fn runShellMeasured(cmd: []const u8) MeasuredRun {
    if (std.mem.indexOfScalar(u8, cmd, 0) != null) return .{};
    const z = std.fmt.allocPrintSentinel(g_alloc, "{s}", .{cmd}, 0) catch return .{};
    const own_session = g_cmd_timeout_ms > 0;
    const pid = c.fork();
    if (pid < 0) return .{};
    if (pid == 0) {
        if (own_session) _ = c.setsid();
        _ = c.execl("/bin/sh", "sh", "-c", z.ptr, null);
        c._exit(127);
    }
    const deadline = if (own_session) nowMs() + g_cmd_timeout_ms else 0;
    var wait_errors: usize = 0;
    while (true) {
        var status: c_int = 0;
        var ru = std.mem.zeroes(c.Rusage);
        const done = c.wait4(pid, &status, if (own_session) 1 else 0, &ru);
        if (done == pid) {
            const raw: u64 = if (ru.maxrss > 0) @intCast(ru.maxrss) else 0;
            const kb = switch (@import("builtin").os.tag) {
                .macos, .ios, .tvos, .watchos, .visionos => raw / 1024,
                else => raw,
            };
            return .{ .ok = status == 0, .rss_kb = kb };
        }
        if (done < 0) {
            wait_errors += 1;
            if (wait_errors > 1000) {
                if (own_session) _ = c.kill(-pid, 9);
                _ = c.kill(pid, 9);
                _ = c.wait4(pid, &status, 0, &ru);
                return .{};
            }
            sleepMs(1);
            continue;
        }
        if (own_session and nowMs() >= deadline) {
            _ = c.kill(-pid, 9);
            _ = c.kill(pid, 9);
            _ = c.wait4(pid, &status, 0, &ru);
            print("[timeout] command killed after {d}ms: {s}\n", .{ g_cmd_timeout_ms, cmd[0..@min(cmd.len, 160)] });
            return .{};
        }
        sleepMs(20);
    }
}

fn parseMemInfoKb(text: []const u8, key: []const u8) ?u64 {
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |line| {
        if (!std.mem.startsWith(u8, line, key)) continue;
        const rest = std.mem.trim(u8, line[key.len..], " \t");
        const end = std.mem.indexOfAny(u8, rest, " \t") orelse rest.len;
        return std.fmt.parseInt(u64, rest[0..end], 10) catch null;
    }
    return null;
}

fn memAvailableKb() ?u64 {
    if (@import("builtin").os.tag != .linux) return null;
    const fd = c.open("/proc/meminfo", 0, 0);
    if (fd < 0) return null;
    defer _ = c.close(fd);
    var buf: [16384]u8 = undefined;
    var len: usize = 0;
    while (len < buf.len) {
        const n = c.read(fd, buf[len..].ptr, buf.len - len);
        if (n <= 0) break;
        len += @intCast(n);
    }
    return parseMemInfoKb(buf[0..len], "MemAvailable:");
}

// Memory budget for concurrent compiles: IFCM_MEM_BUDGET_MB when
// set, else 85% of MemAvailable at start, else unbounded (jobs
// alone limit concurrency on systems without /proc/meminfo).
fn setupMemBudget() bool {
    if (c.getenv("IFCM_MEM_BUDGET_MB")) |v| {
        const mb = parseCanonicalUsize(std.mem.span(v)) orelse {
            print("invalid IFCM_MEM_BUDGET_MB: {s} (megabytes, 0 = unbounded)\n", .{std.mem.span(v)});
            return false;
        };
        g_mem_budget_kb = @as(u64, mb) * 1024;
        return true;
    }
    if (memAvailableKb()) |avail| {
        g_mem_budget_kb = avail / 100 * 85;
    } else {
        g_mem_budget_kb = 0;
    }
    return true;
}

// First-build estimate when no measured peak exists yet; replaced
// by the recorded peak (+10%) after each successful compile.
// A flat 1536MB estimate is 2-3x the measured peaks (460-845MB)
// and, against an 85%-of-MemAvailable budget, admits only one
// chunk at a time on an 8GB host: jobs>1 silently ran serial.
// Scale with the dependency-closure size instead; the fit is
// within ~90MB of the five recorded peaks.
fn estimateChunkRssKb(total_bytes: usize) u64 {
    return 384 * 1024 + @as(u64, @intCast(total_bytes / 8));
}

const ChunkTask = struct {
    name: []const u8,
    src: []const u8,
    obj: []const u8,
    manifest: []const u8,
    stats: []const u8,
    target: []const u8,
    optimize: []const u8,
    hex: [64]u8,
    total: usize,
    est_kb: u64,
    prev_ms: u64,
    running: bool = false,
    started: bool = false,
    ok: bool = false,
    rss_kb: u64 = 0,
    ms: u64 = 0,
};

// "<peak rss kb> <wall ms>\n" from the last successful compile.
fn readChunkStats(path: []const u8) ?struct { rss_kb: u64, ms: u64 } {
    const data = readFileLimit(path, 256) orelse return null;
    var it = std.mem.tokenizeAny(u8, data, " \n");
    const rss = std.fmt.parseInt(u64, it.next() orelse return null, 10) catch return null;
    const ms = std.fmt.parseInt(u64, it.next() orelse return null, 10) catch return null;
    if (rss == 0) return null;
    return .{ .rss_kb = rss, .ms = ms };
}

// Heaviest first, then backfill: a worker takes the first pending
// task whose estimate fits the remaining budget; when nothing runs,
// the next task starts regardless so an over-budget chunk still builds.
fn pickChunkTask(tasks: []ChunkTask) ?*ChunkTask {
    var announced = false;
    while (true) {
        lockSpin(&g_sched_lock);
        var pending = false;
        for (tasks) |*t| {
            if (t.started) continue;
            pending = true;
            if (g_running == 0 or g_mem_budget_kb == 0 or g_mem_reserved_kb + t.est_kb <= g_mem_budget_kb) {
                t.started = true;
                t.running = true;
                g_running += 1;
                if (g_running > g_peak_running) g_peak_running = g_running;
                g_mem_reserved_kb += t.est_kb;
                unlockSpin(&g_sched_lock);
                return t;
            }
        }
        const reserved = g_mem_reserved_kb;
        unlockSpin(&g_sched_lock);
        if (!pending) return null;
        if (!announced) {
            announced = true;
            print("[mem] waiting: {d} MB of {d} MB budget reserved by running compiles\n", .{ reserved / 1024, g_mem_budget_kb / 1024 });
        }
        sleepMs(50);
    }
}

fn compileChunkTask(t: *ChunkTask) void {
    print("[build] {s} ({d} bytes of sources, est {d} MB)\n", .{ t.name, t.total, t.est_kb / 1024 });
    const t0 = nowMs();
    const target_arg = if (t.target.len > 0) std.fmt.allocPrint(g_alloc, " -target {s}", .{t.target}) catch return else "";
    // Build to a temp object and rename, so a killed compiler never
    // leaves a partial object at the cached path.
    const tmp_obj = std.fmt.allocPrint(g_alloc, "{s}.tmp-{d}", .{ t.obj, c.getpid() }) catch return;
    const cmd = std.fmt.allocPrint(g_alloc, "rm -f {s} && {s} build-obj {s} -O{s} -lc -j1{s} --cache-dir {s} -femit-bin={s} && test ! -L {s} && mv -f {s} {s}", .{ shellQuote(tmp_obj), shellQuote(g_zig), shellQuote(t.src), t.optimize, target_arg, shellQuote(zigCacheDir()), shellQuote(tmp_obj), shellQuote(tmp_obj), shellQuote(tmp_obj), shellQuote(t.obj) }) catch return;
    const r = runShellMeasured(cmd);
    t.ms = @intCast(@max(0, nowMs() - t0));
    t.rss_kb = r.rss_kb;
    if (!r.ok) {
        print("[fail] {s} after {d}ms\n", .{ t.name, t.ms });
        return;
    }
    t.ok = true;
    if (r.rss_kb > 0) {
        const body = std.fmt.allocPrint(g_alloc, "{d} {d}\n", .{ r.rss_kb, t.ms }) catch "";
        if (body.len == 0 or !writeFileAtomic(t.stats, body)) print("[cache] warning: could not record stats for {s}\n", .{t.name});
    }
    print("[done] {s} in {d}ms, peak RSS {d} MB\n", .{ t.name, t.ms, r.rss_kb / 1024 });
}

fn chunkWorker(tasks: []ChunkTask) void {
    while (pickChunkTask(tasks)) |t| {
        compileChunkTask(t);
        lockSpin(&g_sched_lock);
        t.running = false;
        g_running -= 1;
        g_mem_reserved_kb -= t.est_kb;
        unlockSpin(&g_sched_lock);
    }
}

fn zigCacheDir() []const u8 {
    return std.fmt.allocPrint(g_alloc, "{s}/objs/.ifcm-cache/zig", .{g_root}) catch "";
}

fn sourceDirHas(dir: []const u8, names: []const []const u8) bool {
    for (names) |n| {
        const p = std.fmt.allocPrint(g_alloc, "{s}/{s}.zig", .{ dir, n }) catch return false;
        if (!fileExists(p)) return false;
    }
    return true;
}

// --src when given; otherwise the first of ROOT, ROOT/src/zig that
// holds every selected chunk and whole.zig. With no --root and no
// match under ".", the parent tree is tried too (running from iF/).
fn resolveSourceDir(names: []const []const u8) bool {
    var want: std.ArrayList([]const u8) = .empty;
    want.appendSlice(g_alloc, names) catch return false;
    want.append(g_alloc, "whole") catch return false;
    if (g_src.len > 0) {
        if (sourceDirHas(g_src, want.items)) return true;
        print("build: --src {s} does not hold", .{g_src});
        for (want.items) |n| {
            const p = std.fmt.allocPrint(g_alloc, "{s}/{s}.zig", .{ g_src, n }) catch "";
            if (!fileExists(p)) print(" {s}.zig", .{n});
        }
        print("\n", .{});
        return false;
    }
    const roots: []const []const u8 = if (g_root_explicit) &.{g_root} else &.{ g_root, ".." };
    for (roots) |root| {
        for ([_][]const u8{ "", "/src/zig" }) |sub| {
            const dir = std.fmt.allocPrint(g_alloc, "{s}{s}", .{ root, sub }) catch return false;
            if (sourceDirHas(dir, want.items)) {
                if (!std.mem.eql(u8, root, g_root)) g_root = root;
                g_src = dir;
                return true;
            }
        }
    }
    print("build: chunk sources not found under {s} or {s}/src/zig (looked for {s}.zig and whole.zig); pass --src DIR or --root DIR\n", .{ g_root, g_root, names[0] });
    return false;
}

fn defaultOutName(o: Opts) []const u8 {
    return std.fmt.allocPrint(g_alloc, "iFTester-v0.1a1-{s}-{s}{s}", .{ o.os, o.arch, if (std.mem.eql(u8, o.os, "windows")) ".exe" else "" }) catch "";
}

fn distPath() []const u8 {
    return std.fmt.allocPrint(g_alloc, "{s}/dist", .{g_root}) catch "";
}

const Opts = struct {
    os: []const u8 = "linux",
    distro: []const u8 = "generic",
    arch: []const u8 = "x86_64",
    libc: []const u8 = "glibc",
    package: []const u8 = "none",
    packages: std.ArrayList([]const u8) = .empty,
    optimize: []const u8 = "ReleaseFast",
    out: []const u8 = "",
    parts: std.ArrayList([]const u8) = .empty,
    all: bool = false,
    link: bool = true,
    strip: bool = false,
};

fn targetTriple(o: Opts) []const u8 {
    // Always explicit: an empty target means "host", so on an aarch64
    // host a linux/x86_64 request would silently produce aarch64
    // objects labelled x86_64 (and the reverse).
    const abi = if (std.mem.eql(u8, o.libc, "musl")) "musl" else "gnu";
    const arm_abi = if (std.mem.eql(u8, o.libc, "musl")) "musleabihf" else "gnueabihf";
    if (std.mem.eql(u8, o.os, "linux")) {
        if (std.mem.eql(u8, o.arch, "arm")) return std.fmt.allocPrint(g_alloc, "arm-linux-{s}", .{arm_abi}) catch "";
        return std.fmt.allocPrint(g_alloc, "{s}-linux-{s}", .{ o.arch, abi }) catch "";
    }
    if (std.mem.eql(u8, o.os, "windows")) return std.fmt.allocPrint(g_alloc, "{s}-windows-gnu", .{o.arch}) catch "";
    if (std.mem.eql(u8, o.os, "macos")) return std.fmt.allocPrint(g_alloc, "{s}-macos-none", .{o.arch}) catch "";
    if (std.mem.eql(u8, o.os, "android")) {
        if (std.mem.eql(u8, o.arch, "arm")) return "arm-linux-androideabi";
        return std.fmt.allocPrint(g_alloc, "{s}-linux-android", .{o.arch}) catch "";
    }
    if (std.mem.eql(u8, o.os, "ios")) return std.fmt.allocPrint(g_alloc, "{s}-ios-none", .{o.arch}) catch "";
    return "";
}

// A repeated scalar option silently overwriting the first value
// makes the recorded command a lie about what was built; refuse.
fn seenOption(seen: *std.ArrayList([]const u8), a: []const u8) bool {
    if (inList(seen.items, a)) return true;
    seen.append(g_alloc, a) catch return true;
    return false;
}

fn inList(list: []const []const u8, v: []const u8) bool {
    for (list) |x| if (std.mem.eql(u8, x, v)) return true;
    return false;
}

// Reject typos and impossible combinations instead of silently
// building for the host or packaging a foreign binary.
fn validateOpts(o: Opts) bool {
    if (!inList(&OSES, o.os)) { print("unknown os: {s}\n", .{o.os}); return false; }
    if (!inList(&ARCHES, o.arch)) { print("unknown arch: {s} (use aarch64, not arm64)\n", .{o.arch}); return false; }
    if (!inList(&DISTROS, o.distro)) { print("unknown distro: {s}\n", .{o.distro}); return false; }
    if (!inList(&PACKAGES, o.package)) { print("unknown package: {s}\n", .{o.package}); return false; }
    if (!std.mem.eql(u8, o.libc, "glibc") and !std.mem.eql(u8, o.libc, "musl")) { print("unknown libc: {s}\n", .{o.libc}); return false; }
    if (std.mem.eql(u8, o.os, "ios") and !std.mem.eql(u8, o.arch, "aarch64")) { print("ios device builds are aarch64 only\n", .{}); return false; }
    if (std.mem.eql(u8, o.os, "macos") and !inList(&[_][]const u8{ "x86_64", "aarch64" }, o.arch)) { print("macos arch must be x86_64 or aarch64\n", .{}); return false; }
    if (std.mem.eql(u8, o.os, "windows") and !inList(&[_][]const u8{ "x86_64", "x86", "aarch64" }, o.arch)) { print("windows arch must be x86_64, x86 or aarch64\n", .{}); return false; }
    if (std.mem.eql(u8, o.os, "android") and !inList(&[_][]const u8{ "x86_64", "x86", "aarch64", "arm" }, o.arch)) { print("android arch must be x86_64, x86, aarch64 or arm\n", .{}); return false; }
    if (!std.mem.eql(u8, o.package, "none") and !std.mem.eql(u8, o.package, "tar.gz") and !std.mem.eql(u8, o.os, "linux")) {
        print("package {s} is linux-only, os is {s}\n", .{ o.package, o.os });
        return false;
    }
    if (!inList(&[_][]const u8{ "Debug", "ReleaseSafe", "ReleaseFast", "ReleaseSmall" }, o.optimize)) { print("unknown optimize: {s}\n", .{o.optimize}); return false; }
    if (o.out.len == 0 or o.out.len > 255 or o.out[0] == '-' or std.mem.eql(u8, o.out, ".") or std.mem.eql(u8, o.out, "..")) { print("invalid --out name: {s}\n", .{o.out}); return false; }
    for (o.out) |ch| {
        if (ch < 0x21 or ch == 0x7f or std.mem.indexOfScalar(u8, "/\\'\" ;&|<>$`", ch) != null) { print("invalid --out name: {s}\n", .{o.out}); return false; }
    }
    if (std.mem.indexOfAny(u8, g_root, "\n\r") != null) { print("root path contains a newline; package file formats cannot represent it\n", .{}); return false; }
    if (!std.mem.eql(u8, o.package, "none") and !std.mem.eql(u8, o.package, "tar.gz") and !inList(&[_][]const u8{ "x86_64", "aarch64" }, o.arch)) {
        print("package {s} supports x86_64/aarch64 only in this release, arch is {s}\n", .{ o.package, o.arch });
        return false;
    }
    const distro_ok = if (std.mem.eql(u8, o.package, "deb"))
        inList(&[_][]const u8{ "generic", "debian", "ubuntu" }, o.distro)
    else if (std.mem.eql(u8, o.package, "rpm"))
        inList(&[_][]const u8{ "generic", "fedora", "opensuse" }, o.distro)
    else if (std.mem.eql(u8, o.package, "arch"))
        inList(&[_][]const u8{ "generic", "arch" }, o.distro)
    else if (std.mem.eql(u8, o.package, "alpine"))
        inList(&[_][]const u8{ "generic", "alpine" }, o.distro)
    else
        true;
    if (!distro_ok) print("warning: package {s} with distro {s} is a mismatched label; the package format follows --package\n", .{ o.package, o.distro });
    if (std.mem.eql(u8, o.package, "alpine") and !std.mem.eql(u8, o.libc, "musl")) print("warning: alpine packages normally link musl; libc is {s}\n", .{o.libc});
    return true;
}

fn linkCacheKey(whole: []const u8, target: []const u8, optimize: []const u8, names: []const []const u8, hexes: []const [64]u8) ?[64]u8 {
    var hasher = std.crypto.hash.sha2.Sha256.init(.{});
    hashField(&hasher, "version:", "ifcm-link-v1");
    hashField(&hasher, "zig:", g_zig);
    hashField(&hasher, "zig-version:", zigVersion());
    hashCacheEnv(&hasher);
    hashField(&hasher, "target:", target);
    hashField(&hasher, "optimize:", optimize);
    hashField(&hasher, "strip:", if (g_strip) "1" else "0");
    for (names, hexes) |n, h| {
        hashField(&hasher, "part:", n);
        hashField(&hasher, "part-key:", &h);
    }
    var visited = std.StringHashMap(void).init(g_alloc);
    var total: usize = 0;
    const failed_before = g_alloc_failed.load(.seq_cst);
    hashDeps(whole, &hasher, &visited, &total);
    if (g_alloc_failed.load(.seq_cst) != failed_before) return null;
    var digest: [32]u8 = undefined;
    hasher.final(&digest);
    return std.fmt.bytesToHex(digest, .lower);
}

// Non-ELF outputs (PE, Mach-O) pass; an ELF whose e_machine
// differs from the requested arch is refused, so a foreign
// binary cannot ship under an x86_64/aarch64 name.
fn elfMachineOk(head: []const u8, arch: []const u8) bool {
    if (head.len < 4 or !std.mem.eql(u8, head[0..4], "\x7fELF")) return true;
    if (head.len < 20) return false;
    const want: u16 = if (std.mem.eql(u8, arch, "x86_64")) 62 else if (std.mem.eql(u8, arch, "aarch64")) 183 else if (std.mem.eql(u8, arch, "x86")) 3 else if (std.mem.eql(u8, arch, "arm")) 40 else if (std.mem.eql(u8, arch, "riscv64")) 243 else if (std.mem.eql(u8, arch, "loongarch64")) 258 else return true;
    const machine: u16 = if (head[5] == 1) std.mem.readInt(u16, head[18..20], .little) else if (head[5] == 2) std.mem.readInt(u16, head[18..20], .big) else return false;
    return machine == want;
}

// Same check for a finished file, keyed by a target triple
// ("aarch64-linux-gnu") instead of a bare arch. An empty target
// means the host arch. Non-ELF outputs (PE, Mach-O) pass, as in
// elfMachineOk; an ELF for another arch is a mislabelled build.
fn elfFileOkForTarget(path: []const u8, target: []const u8) bool {
    const arch = if (target.len == 0)
        @tagName(@import("builtin").cpu.arch)
    else if (std.mem.indexOfScalar(u8, target, '-')) |dash|
        target[0..dash]
    else
        target;
    const f = openRegularFile(path) orelse return false;
    defer _ = c.fclose(f);
    var head: [20]u8 = undefined;
    return elfMachineOk(head[0..c.fread(&head, 1, head.len, f)], arch);
}

// Memory gate for combo compiles, sharing the chunk scheduler's
// budget accounting: combo parts can be whole modules, so jobs
// alone (up to 32) must not decide how many compilers run at
// once. One compile always starts, even over budget.
fn acquireComboSlot(est_kb: u64) void {
    var announced = false;
    while (true) {
        lockSpin(&g_sched_lock);
        if (g_running == 0 or g_mem_budget_kb == 0 or g_mem_reserved_kb + est_kb <= g_mem_budget_kb) {
            g_running += 1;
            if (g_running > g_peak_running) g_peak_running = g_running;
            g_mem_reserved_kb += est_kb;
            unlockSpin(&g_sched_lock);
            return;
        }
        const reserved = g_mem_reserved_kb;
        unlockSpin(&g_sched_lock);
        if (!announced) {
            announced = true;
            print("[mem] waiting: {d} MB of {d} MB budget reserved by running compiles\n", .{ reserved / 1024, g_mem_budget_kb / 1024 });
        }
        sleepMs(50);
    }
}

fn releaseComboSlot(est_kb: u64) void {
    lockSpin(&g_sched_lock);
    g_running -= 1;
    g_mem_reserved_kb -= est_kb;
    unlockSpin(&g_sched_lock);
}

fn doBuild(o_in: Opts) u8 {
    var o = o_in;
    if (o.out.len == 0) o.out = defaultOutName(o);
    if (!validateOpts(o)) return 2;
    if (o.packages.items.len > 0 and !std.mem.eql(u8, o.package, "none")) {
        print("build: --package and --packages together are ambiguous; use one\n", .{});
        return 2;
    }
    if (o.all and o.parts.items.len > 0) {
        print("build: --all and --parts together are ambiguous; use one\n", .{});
        return 2;
    }
    if (o.packages.items.len > 0) {
        for (o.packages.items) |pkg| {
            if (!signingPolicyAllowsUnsigned(pkg)) return 2;
        }
    } else if (!signingPolicyAllowsUnsigned(o.package)) return 2;
    if (o.packages.items.len > PACKAGES.len) {
        print("build: --packages must name 1..{d} formats\n", .{PACKAGES.len});
        return 2;
    }
    for (o.packages.items, 0..) |pkg, pi| {
        for (o.packages.items[0..pi]) |prev| {
            if (std.mem.eql(u8, prev, pkg)) {
                print("build: duplicate package in --packages: {s}\n", .{pkg});
                return 2;
            }
        }
        var one = o;
        one.package = pkg;
        one.packages = .empty;
        if (!validateOpts(one)) return 2;
    }
    if (o.packages.items.len > 1 and inList(o.packages.items, "appimage")) {
        print("build: appimage generation is held for the final release step; refusing a bulk list that would write earlier packages first\n", .{});
        return 2;
    }
    const t0 = nowMs();
    g_strip = o.strip;
    if (g_jobs == 0 or g_jobs > 256) { print("jobs must be 1..256\n", .{}); return 2; }
    var names: std.ArrayList([]const u8) = .empty;
    if (o.all) {
        for (CHUNKS) |ch| names.append(g_alloc, ch) catch return 1;
    } else {
        for (o.parts.items) |p| {
            if (!inList(&CHUNKS, p)) {
                print("unknown part: {s}\n", .{p});
                return 2;
            }
            // A duplicated part would race itself on the same .o/.hash.
            if (!inList(names.items, p)) names.append(g_alloc, p) catch return 1;
        }
    }
    if (names.items.len == 0) {
        print("nothing selected. Use --all or --parts chunk00,chunk01,...\n", .{});
        return 2;
    }
    if (!resolveSourceDir(names.items)) return 1;
    const target = targetTriple(o);
    if (target.len == 0) {
        print("build: could not form target triple (out of memory); refusing a host build under a foreign label\n", .{});
        return 1;
    }
    const tdir = std.fmt.allocPrint(g_alloc, "{s}-{s}", .{ target, o.optimize }) catch return 1;
    const obj_rel = std.fmt.allocPrint(g_alloc, "objs/{s}", .{tdir}) catch return 1;
    const meta_rel = std.fmt.allocPrint(g_alloc, "objs/.ifcm-cache/{s}", .{tdir}) catch return 1;
    for ([_][]const u8{ "objs", "objs/.ifcm-cache", obj_rel, meta_rel, "objs/.ifcm-cache/zig", "dist" }) |rel| {
        const dir = std.fmt.allocPrint(g_alloc, "{s}/{s}", .{ g_root, rel }) catch return 1;
        if (hasSymlinkBelowRoot(dir)) {
            print("build: refused: {s} is a symlink; outputs would land outside the root\n", .{dir});
            return 1;
        }
    }
    const obj_dir = std.fmt.allocPrint(g_alloc, "{s}/{s}", .{ g_root, obj_rel }) catch return 1;
    const meta_dir = std.fmt.allocPrint(g_alloc, "{s}/{s}", .{ g_root, meta_rel }) catch return 1;
    if (!runCmd(std.fmt.allocPrint(g_alloc, "mkdir -p {s} {s} {s} {s}", .{ shellQuote(obj_dir), shellQuote(meta_dir), shellQuote(zigCacheDir()), shellQuote(distPath()) }) catch return 1)) { print("cannot create objs/dist under {s}\n", .{g_root}); return 1; }
    if (!setupMemBudget()) return 2;
    _ = zigVersion();
    print("ifcm build: os={s} distro={s} arch={s} libc={s} target={s} parts={d} jobs={d} src={s}\n", .{ o.os, o.distro, o.arch, o.libc, target, names.items.len, g_jobs, g_src });
    var tasks: std.ArrayList(ChunkTask) = .empty;
    var all_hex: std.ArrayList([64]u8) = .empty;
    const scan_t0 = nowMs();
    for (names.items) |name| {
        const src = std.fmt.allocPrint(g_alloc, "{s}/{s}.zig", .{ g_src, name }) catch return 1;
        const job = ChunkJob{ .name = name, .target = target, .optimize = o.optimize };
        const missing_before = g_dep_missing.load(.seq_cst);
        const key = chunkCacheKey(job, src) orelse {
            _ = g_failed.fetchAdd(1, .seq_cst);
            const missing = g_dep_missing.load(.seq_cst) - missing_before;
            if (missing > 0) {
                print("[build FAIL] {s}: dependency scan incomplete: {d} missing or unreadable file(s), listed above\n", .{ name, missing });
            } else {
                print("[build FAIL] {s}: dependency scan incomplete (allocation failure or over-size source)\n", .{name});
            }
            continue;
        };
        all_hex.append(g_alloc, key.hex) catch return 1;
        const obj = std.fmt.allocPrint(g_alloc, "{s}/{s}.o", .{ obj_dir, name }) catch return 1;
        const manifest = std.fmt.allocPrint(g_alloc, "{s}/{s}.hash", .{ meta_dir, name }) catch return 1;
        if (fileExists(obj) and manifestMatches(manifest, obj, &key.hex)) {
            _ = g_hits.fetchAdd(1, .seq_cst);
            print("[cache hit] {s} ({d} bytes of sources)\n", .{ name, key.total });
            continue;
        }
        _ = g_misses.fetchAdd(1, .seq_cst);
        const stats_path = std.fmt.allocPrint(g_alloc, "{s}/{s}.stats", .{ meta_dir, name }) catch return 1;
        const stats = readChunkStats(stats_path);
        tasks.append(g_alloc, .{
            .name = name,
            .src = src,
            .obj = obj,
            .manifest = manifest,
            .stats = stats_path,
            .target = target,
            .optimize = o.optimize,
            .hex = key.hex,
            .total = key.total,
            .est_kb = if (stats) |s| s.rss_kb + s.rss_kb / 10 else estimateChunkRssKb(key.total),
            .prev_ms = if (stats) |s| s.ms else 0,
        }) catch return 1;
    }
    print("[scan] {d} chunk key(s) in {d}ms (serial)\n", .{ names.items.len, nowMs() - scan_t0 });
    if (g_failed.load(.seq_cst) > 0) {
        print("build failed: {d} chunk(s) could not be scanned; nothing compiled\n", .{g_failed.load(.seq_cst)});
        return 1;
    }
    const byCost = struct {
        fn lt(_: void, a: ChunkTask, b: ChunkTask) bool {
            if (a.prev_ms != b.prev_ms) return a.prev_ms > b.prev_ms;
            return a.total > b.total;
        }
    }.lt;
    std.mem.sort(ChunkTask, tasks.items, {}, byCost);
    if (tasks.items.len > 0) {
        const njobs = @min(g_jobs, tasks.items.len);
        if (g_mem_budget_kb > 0) {
            print("[mem] budget {d} MB for concurrent compiles, {d} worker(s)\n", .{ g_mem_budget_kb / 1024, njobs });
        } else {
            print("[mem] budget unbounded (no MemAvailable), {d} worker(s)\n", .{njobs});
        }
        const ct0 = nowMs();
        if (njobs <= 1) {
            chunkWorker(tasks.items);
        } else {
            var threads: std.ArrayList(std.Thread) = .empty;
            for (0..njobs) |_| {
                const spawned = std.Thread.spawn(.{}, chunkWorker, .{tasks.items}) catch continue;
                threads.append(g_alloc, spawned) catch spawned.join();
            }
            // No thread could start: run inline rather than linking
            // whatever stale objects happen to be present.
            if (threads.items.len == 0) chunkWorker(tasks.items);
            for (threads.items) |t| t.join();
        }
        print("[compile] {d} chunk(s) in {d}ms, peak concurrent {d}\n", .{ tasks.items.len, nowMs() - ct0, g_peak_running });
        const recheck_t0 = nowMs();
        for (tasks.items) |*t| {
            if (!t.ok) {
                _ = g_failed.fetchAdd(1, .seq_cst);
                continue;
            }
            // Sources swapped mid-compile must not be cached under
            // the pre-compile key: recompute and drop the object.
            const recheck = chunkCacheKey(.{ .name = t.name, .target = t.target, .optimize = t.optimize }, t.src);
            if (recheck == null or !std.mem.eql(u8, &recheck.?.hex, &t.hex)) {
                unlinkPath(t.obj);
                _ = g_failed.fetchAdd(1, .seq_cst);
                print("[fail] {s}: sources changed during the build; object dropped\n", .{t.name});
                continue;
            }
            if (!writeManifest(t.manifest, t.obj, &t.hex)) print("[cache] warning: could not record manifest for {s}\n", .{t.name});
        }
        print("[recheck] {d} chunk key(s) in {d}ms (serial)\n", .{ tasks.items.len, nowMs() - recheck_t0 });
    }
    if (g_failed.load(.seq_cst) > 0) {
        print("build failed: {d} chunk(s)\n", .{g_failed.load(.seq_cst)});
        return 1;
    }
    if (o.link) {
        var objs: std.ArrayList(u8) = .empty;
        // Link exactly the selected parts; linking every chunk would
        // pull stale objects of unselected parts into the binary.
        for (names.items) |ch| {
            objs.appendSlice(g_alloc, " ") catch return 1;
            objs.appendSlice(g_alloc, shellQuote(std.fmt.allocPrint(g_alloc, "{s}/{s}.o", .{ obj_dir, ch }) catch return 1)) catch return 1;
        }
        const target_arg = std.fmt.allocPrint(g_alloc, " -target {s}", .{target}) catch return 1;
        const whole = std.fmt.allocPrint(g_alloc, "{s}/whole.zig", .{g_src}) catch return 1;
        const out_path = std.fmt.allocPrint(g_alloc, "{s}/{s}", .{ distPath(), o.out }) catch return 1;
        const tmp_out = std.fmt.allocPrint(g_alloc, "{s}.tmp-{d}", .{ out_path, c.getpid() }) catch return 1;
        if (isSymlinkPath(out_path)) {
            print("link refused: {s} is a symlink\n", .{out_path});
            return 1;
        }
        const link_key = linkCacheKey(whole, target, o.optimize, names.items, all_hex.items) orelse {
            print("link failed: dependency scan of {s} incomplete\n", .{whole});
            return 1;
        };
        const link_manifest = std.fmt.allocPrint(g_alloc, "{s}/link-{s}.hash", .{ meta_dir, o.out }) catch return 1;
        if (fileExists(out_path) and manifestMatches(link_manifest, out_path, &link_key)) {
            print("[cache hit] link {s}\n", .{out_path});
        } else {
            // Emit to a temp and rename only a verified non-empty
            // regular file: a toolchain exiting 0 without writing
            // must not leave a stale binary looking freshly linked.
            const cmd = std.fmt.allocPrint(g_alloc, "rm -f {s} && {s} build-exe {s}{s} -O{s} -lc -j1{s}{s} --cache-dir {s} -femit-bin={s} && test -f {s} && test -s {s} && test ! -L {s} && test ! -L {s} && mv -f {s} {s}", .{ shellQuote(tmp_out), shellQuote(g_zig), shellQuote(whole), objs.items, o.optimize, target_arg, if (g_strip) " -fstrip" else "", shellQuote(zigCacheDir()), shellQuote(tmp_out), shellQuote(tmp_out), shellQuote(tmp_out), shellQuote(tmp_out), shellQuote(out_path), shellQuote(tmp_out), shellQuote(out_path) }) catch return 1;
            const lt0 = nowMs();
            const r = runShellMeasured(cmd);
            if (!r.ok) {
                print("link failed\n", .{});
                return 1;
            }
            if (!writeManifest(link_manifest, out_path, &link_key)) print("[cache] warning: could not record link manifest\n", .{});
            print("[link] {s} in {d}ms, peak RSS {d} MB\n", .{ out_path, nowMs() - lt0, r.rss_kb / 1024 });
        }
        const elf_ok = blk: {
            const f = openRegularFile(out_path) orelse break :blk false;
            defer _ = c.fclose(f);
            var head: [20]u8 = undefined;
            break :blk elfMachineOk(head[0..c.fread(&head, 1, head.len, f)], o.arch);
        };
        if (!elf_ok) {
            print("link refused: {s} is not an ELF for arch {s} (e_machine mismatch or unreadable); output dropped\n", .{ out_path, o.arch });
            unlinkPath(out_path);
            return 1;
        }
    }
    var package_list: std.ArrayList([]const u8) = .empty;
    if (o.packages.items.len > 0) {
        for (o.packages.items) |pkg| package_list.append(g_alloc, pkg) catch return 1;
    } else if (!std.mem.eql(u8, o.package, "none")) {
        package_list.append(g_alloc, o.package) catch return 1;
    }
    if (package_list.items.len > PACKAGES.len) {
        print("[package] refused: {d} packages exceeds bulk cap {d}\n", .{ package_list.items.len, PACKAGES.len });
        return 1;
    }
    var effective: std.ArrayList([]const u8) = .empty;
    for (package_list.items, 0..) |pkg, pi| {
        for (package_list.items[0..pi]) |prev| {
            if (std.mem.eql(u8, prev, pkg)) {
                print("[package] refused: duplicate package in bulk list: {s}\n", .{pkg});
                return 1;
            }
        }
        if (std.mem.eql(u8, pkg, "none")) continue;
        if (!o.link) {
            print("[package] refused: --no-link would package a stale binary\n", .{});
            return 1;
        }
        var one = o;
        one.package = pkg;
        one.packages = .empty;
        if (!validateOpts(one)) return 2;
        effective.append(g_alloc, pkg) catch return 1;
    }
    if (effective.items.len > 1) {
        // Atomic bulk: stage every format, move into dist only
        // when all succeeded; a late failure leaves the previous
        // dist contents untouched instead of a partial set.
        const dist = std.fmt.allocPrint(g_alloc, "{s}/dist", .{g_root}) catch return 1;
        if (hasSymlinkBelowRoot(dist)) {
            print("[package] refused: {s} is a symlink\n", .{dist});
            return 1;
        }
        const stage = std.fmt.allocPrint(g_alloc, "{s}/.ifcm-stage-{d}-{d}", .{ dist, c.getpid(), g_tmp_counter.fetchAdd(1, .seq_cst) }) catch return 1;
        if (!runCmd(std.fmt.allocPrint(g_alloc, "mkdir {s}", .{shellQuote(stage)}) catch return 1)) {
            print("[package] refused: cannot create staging dir {s}\n", .{stage});
            return 1;
        }
        g_dist_override = stage;
        var staged_ok = true;
        for (effective.items) |pkg| {
            var one = o;
            one.package = pkg;
            one.packages = .empty;
            if (!doPackage(one)) {
                staged_ok = false;
                break;
            }
        }
        g_dist_override = "";
        if (!staged_ok) {
            _ = runCmd(std.fmt.allocPrint(g_alloc, "rm -rf {s}", .{shellQuote(stage)}) catch "");
            print("[package] bulk failed; no package was moved into {s}\n", .{dist});
            return 1;
        }
        const move_cmd = std.fmt.allocPrint(g_alloc, "for f in {s}/*; do [ -f \"$f\" ] && [ ! -L \"$f\" ] || continue; b=${{f##*/}}; if [ -L {s}/\"$b\" ] || [ -d {s}/\"$b\" ] || {{ [ -e {s}/\"$b\" ] && [ ! -f {s}/\"$b\" ]; }}; then exit 1; fi; done && for f in {s}/*; do [ -f \"$f\" ] && [ ! -L \"$f\" ] || continue; mv -f \"$f\" {s}/ || exit 1; done", .{ shellQuote(stage), shellQuote(dist), shellQuote(dist), shellQuote(dist), shellQuote(dist), shellQuote(stage), shellQuote(dist) }) catch return 1;
        if (!runCmd(move_cmd)) {
            print("[package] moving staged packages into {s} failed; staging kept at {s}\n", .{ dist, stage });
            return 1;
        }
        _ = runCmd(std.fmt.allocPrint(g_alloc, "rm -rf {s}", .{shellQuote(stage)}) catch "");
    } else if (effective.items.len == 1) {
        var one = o;
        one.package = effective.items[0];
        one.packages = .empty;
        if (!doPackage(one)) return 1;
    }
    const hits = g_hits.load(.seq_cst);
    const misses = g_misses.load(.seq_cst);
    const total = hits + misses;
    const rate: f64 = if (total > 0) @as(f64, @floatFromInt(hits)) * 100.0 / @as(f64, @floatFromInt(total)) else 0;
    print("cache: hits={d} (adopted={d}) misses={d} hit-rate={d:.1}%  total {d}ms\n", .{ hits, g_adopted.load(.seq_cst), misses, rate, nowMs() - t0 });
    return 0;
}

// --- Self-written package formats (tar/gzip/ar from the format
// specifications; no external code). gzip/zlib payloads use the
// self-written deflate compressor below (stored-block fallback,
// round-trip verified). Structural verification re-parses what
// was written before success is reported.
const Xattr = struct { name: []const u8, value: []const u8 };
const TarEntry = struct {
    name: []const u8,
    mode: u32,
    data: []const u8,
    dir: bool = false,
    // Only the SquashFS writer can state these; tar/ar/cpio
    // refuse entries carrying them instead of dropping them.
    xattrs: []const Xattr = &.{},
};

// Canonical xattr set: user./trusted./security. prefixed names,
// sorted, unique, bounded. Returns the sorted copy or null.
fn canonicalXattrs(xattrs: []const Xattr) ?[]Xattr {
    if (xattrs.len > 1024) return null;
    const out = g_alloc.dupe(Xattr, xattrs) catch return null;
    var total: usize = 0;
    for (out) |xa| {
        if (xa.name.len == 0 or xa.name.len > 255 or xa.value.len > 1024 * 1024) return null;
        // One set is read back as a single metadata extent; an
        // unbounded set (1024 x 1MB values) would build an image
        // the verifier itself refuses to read.
        total += xa.name.len + xa.value.len + 8;
        if (total > 16 * 1024 * 1024) return null;
        const prefixes = [_][]const u8{ "user.", "trusted.", "security." };
        var suffix: []const u8 = "";
        for (prefixes) |prefix| {
            if (std.mem.startsWith(u8, xa.name, prefix)) suffix = xa.name[prefix.len..];
        }
        if (suffix.len == 0) return null;
        if (suffix[0] == '.' or suffix[suffix.len - 1] == '.' or
            std.mem.indexOf(u8, suffix, "..") != null) return null;
        for (xa.name) |ch| {
            if (ch < 0x21 or ch == 0x7f or ch == '/' or ch == '=' or ch == '\\') return null;
        }
    }
    std.sort.block(Xattr, out, {}, struct {
        fn lt(_: void, a: Xattr, b: Xattr) bool {
            return std.mem.order(u8, a.name, b.name) == .lt;
        }
    }.lt);
    if (out.len > 1) {
        for (out[1..], 0..) |xa, i| {
            if (std.mem.eql(u8, xa.name, out[i].name)) return null;
        }
    }
    return out;
}

fn xattrSetKey(set: []const Xattr) ?[]const u8 {
    var key: std.ArrayList(u8) = .empty;
    for (set) |xa| {
        var len_bytes: [8]u8 = undefined;
        std.mem.writeInt(u64, &len_bytes, xa.name.len, .little);
        key.appendSlice(g_alloc, &len_bytes) catch return null;
        key.appendSlice(g_alloc, xa.name) catch return null;
        std.mem.writeInt(u64, &len_bytes, xa.value.len, .little);
        key.appendSlice(g_alloc, &len_bytes) catch return null;
        key.appendSlice(g_alloc, xa.value) catch return null;
    }
    return key.items;
}

fn xattrSetsEqual(a: []const Xattr, b: []const Xattr) bool {
    if (a.len != b.len) return false;
    for (a, b) |x, y| {
        if (!std.mem.eql(u8, x.name, y.name) or !std.mem.eql(u8, x.value, y.value)) return false;
    }
    return true;
}

fn tarOctal(field: []u8, value: u64) bool {
    // Refuse values that do not fit instead of silently wrapping
    // the octal field (a wrapped size/mode corrupts the archive).
    var limit: u64 = 1;
    for (0..field.len - 1) |_| limit *= 8;
    if (value >= limit) return false;
    @memset(field, '0');
    var v = value;
    var i: usize = field.len - 1;
    field[i] = 0;
    while (i > 0) {
        i -= 1;
        field[i] = '0' + @as(u8, @intCast(v % 8));
        v /= 8;
    }
    return true;
}

fn tarNameOk(name: []const u8, dir: bool) bool {
    if (name.len == 0 or name.len > 100 or name[0] == '/') return false;
    if (std.mem.eql(u8, name, ".")) return false;
    for (name) |ch| if (ch < 0x20 or ch == 0x7f or ch == '\\') return false;
    if (dir and !std.mem.endsWith(u8, name, "/")) return false;
    if (!dir and std.mem.endsWith(u8, name, "/")) return false;
    var it = std.mem.splitScalar(u8, name, '/');
    var seg_index: usize = 0;
    while (it.next()) |seg| : (seg_index += 1) {
        if (std.mem.eql(u8, seg, "..")) return false;
        // "." is only the leading "./" of deb-style archives;
        // empty segments ("a//b", trailing slash on a file) and
        // interior "." change what an extractor writes.
        if (std.mem.eql(u8, seg, ".") and seg_index != 0) return false;
        if (seg.len == 0 and !(dir and seg_index > 0 and it.peek() == null)) return false;
    }
    return true;
}

// Canonical extraction path: "./a/b" and "a/b/" name the same
// target, so duplicate/conflict checks must compare this form,
// not the raw spelling.
fn tarCanonical(name: []const u8) []const u8 {
    var out = name;
    if (std.mem.startsWith(u8, out, "./")) out = out[2..];
    if (out.len > 1 and std.mem.endsWith(u8, out, "/")) out = out[0 .. out.len - 1];
    return out;
}

fn tarPathConflict(prev_name: []const u8, prev_dir: bool, name: []const u8, dir: bool) bool {
    const a = tarCanonical(prev_name);
    const b = tarCanonical(name);
    if (std.mem.eql(u8, a, b)) return true;
    // A file cannot also be a parent directory of another entry.
    if (!prev_dir and b.len > a.len and std.mem.startsWith(u8, b, a) and b[a.len] == '/') return true;
    if (!dir and a.len > b.len and std.mem.startsWith(u8, a, b) and a[b.len] == '/') return true;
    return false;
}

fn tarArchive(entries: []const TarEntry) ?[]u8 {
    for (entries) |entry| if (entry.xattrs.len > 0) return null;
    var out: std.ArrayList(u8) = .empty;
    const tar_mtime: u64 = @intCast(@max(0, @divTrunc(epochMs(), 1000)));
    for (entries, 0..) |entry, ei| {
        if (!tarNameOk(entry.name, entry.dir)) return null;
        if (entry.mode & ~@as(u32, 0o7777) != 0) return null;
        if (entry.dir and entry.data.len != 0) return null;
        for (entries[0..ei]) |prev| {
            if (tarPathConflict(prev.name, prev.dir, entry.name, entry.dir)) return null;
        }
        var header: [512]u8 = @splat(0);
        @memcpy(header[0..entry.name.len], entry.name);
        if (!tarOctal(header[100..108], entry.mode)) return null;
        if (!tarOctal(header[108..116], 0)) return null;
        if (!tarOctal(header[116..124], 0)) return null;
        if (!tarOctal(header[124..136], if (entry.dir) 0 else entry.data.len)) return null;
        if (!tarOctal(header[136..148], tar_mtime)) return null;
        @memset(header[148..156], ' ');
        header[156] = if (entry.dir) '5' else '0';
        @memcpy(header[257..263], "ustar\x00");
        @memcpy(header[263..265], "00");
        @memcpy(header[265..269], "root");
        @memcpy(header[297..301], "root");
        if (!tarOctal(header[329..337], 0)) return null;
        if (!tarOctal(header[337..345], 0)) return null;
        var sum: u32 = 0;
        for (header) |b| sum += b;
        // Checksum field: 6 octal digits, NUL, space.
        var v = sum;
        var i: usize = 6;
        while (i > 0) {
            i -= 1;
            header[148 + i] = '0' + @as(u8, @intCast(v % 8));
            v /= 8;
        }
        header[154] = 0;
        header[155] = ' ';
        out.appendSlice(g_alloc, &header) catch return null;
        if (!entry.dir) {
            out.appendSlice(g_alloc, entry.data) catch return null;
            const pad = (512 - (entry.data.len % 512)) % 512;
            out.appendNTimes(g_alloc, 0, pad) catch return null;
        }
    }
    out.appendNTimes(g_alloc, 0, 1024) catch return null;
    return out.items;
}

fn gzipStored(data: []const u8) ?[]u8 {
    var out: std.ArrayList(u8) = .empty;
    out.appendSlice(g_alloc, &[_]u8{ 0x1f, 0x8b, 8, 0, 0, 0, 0, 0, 0, 255 }) catch return null;
    var pos: usize = 0;
    while (true) {
        const chunk_len = @min(data.len - pos, 65535);
        const last = pos + chunk_len >= data.len;
        out.append(g_alloc, if (last) 1 else 0) catch return null;
        var len_bytes: [4]u8 = undefined;
        std.mem.writeInt(u16, len_bytes[0..2], @intCast(chunk_len), .little);
        std.mem.writeInt(u16, len_bytes[2..4], ~@as(u16, @intCast(chunk_len)), .little);
        out.appendSlice(g_alloc, &len_bytes) catch return null;
        out.appendSlice(g_alloc, data[pos .. pos + chunk_len]) catch return null;
        pos += chunk_len;
        if (last) break;
    }
    var crc = std.hash.Crc32.init();
    crc.update(data);
    var tail: [8]u8 = undefined;
    std.mem.writeInt(u32, tail[0..4], crc.final(), .little);
    std.mem.writeInt(u32, tail[4..8], @truncate(data.len), .little);
    out.appendSlice(g_alloc, &tail) catch return null;
    return out.items;
}


// Self-written deflate compressor (RFC 1951) and inflater.
// The compressor tokenizes once (LZ77 hash chains, lazy matching,
// cost-aware acceptance of short far matches), then emits both a
// fixed-Huffman and a dynamic-Huffman block and keeps the smaller;
// callers still compare against stored blocks. Every compressed
// stream iFCM emits is inflated back and compared byte for byte
// before use, so a compressor bug can only cost size, never
// correctness. The inflater accepts stored/fixed/dynamic blocks,
// rejects oversubscribed/incomplete codes (except the single-code
// case RFC 1951 permits), reserved block types, and any trailing
// garbage after the final block.
const deflate_len_base = [29]u16{ 3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258 };
const deflate_len_extra = [29]u5{ 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0 };
const deflate_dist_base = [30]u16{ 1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577 };
const deflate_dist_extra = [30]u5{ 0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13 };

const BitWriter = struct {
    out: std.ArrayList(u8) = .empty,
    acc: u32 = 0,
    nbits: u5 = 0,
    ok: bool = true,
    fn bits(self: *BitWriter, value: u32, count: u5) void {
        if (!self.ok or count == 0) return;
        self.acc |= value << self.nbits;
        self.nbits += count;
        while (self.nbits >= 8) {
            self.out.append(g_alloc, @truncate(self.acc)) catch { self.ok = false; return; };
            self.acc >>= 8;
            self.nbits -= 8;
        }
    }
    // Huffman codes are written most-significant bit first.
    fn huff(self: *BitWriter, code: u32, count: u5) void {
        var rev: u32 = 0;
        var i: u5 = 0;
        while (i < count) : (i += 1) {
            rev = (rev << 1) | ((code >> i) & 1);
        }
        self.bits(rev, count);
    }
    fn finish(self: *BitWriter) ?[]u8 {
        if (!self.ok) return null;
        if (self.nbits > 0) {
            self.out.append(g_alloc, @truncate(self.acc)) catch return null;
            self.acc = 0;
            self.nbits = 0;
        }
        return self.out.items;
    }
};

fn deflateHash(data: []const u8, at: usize) usize {
    const v = (@as(u32, data[at]) << 16) ^ (@as(u32, data[at + 1]) << 8) ^ data[at + 2];
    return @intCast((v *% 0x9E3779B1) >> 17);
}

const DeflateToken = struct { sym: u16, len: u16 = 0, dist: u16 = 0 };

fn deflateTokenize(data: []const u8) ?[]DeflateToken {
    var tokens: std.ArrayList(DeflateToken) = .empty;
    if (data.len < 3) {
        for (data) |b| tokens.append(g_alloc, .{ .sym = b }) catch return null;
        return tokens.items;
    }
    const head = g_alloc.alloc(i64, 1 << 15) catch return null;
    @memset(head, -1);
    // Ring of previous positions per window slot; a stale link can
    // only shorten the chain (candidates must strictly decrease,
    // and the try cap bounds any stale-link cycle).
    const prev = g_alloc.alloc(i64, 32768) catch return null;
    @memset(prev, -1);
    const Finder = struct {
        data: []const u8,
        head: []i64,
        prev: []i64,
        fn matchAt(self: @This(), pos: usize) struct { len: usize, dist: usize } {
            var best_len: usize = 0;
            var best_dist: usize = 0;
            if (pos + 3 > self.data.len) return .{ .len = 0, .dist = 0 };
            const h = deflateHash(self.data, pos);
            var cand = self.head[h];
            var tries: usize = 0;
            const max_len = @min(self.data.len - pos, 258);
            while (cand >= 0 and tries < 64) : (tries += 1) {
                const cand_pos: usize = @intCast(cand);
                if (cand_pos >= pos or pos - cand_pos > 32768) {
                    cand = self.prev[cand_pos & 32767];
                    continue;
                }
                var len: usize = 0;
                while (len < max_len and self.data[cand_pos + len] == self.data[pos + len]) len += 1;
                if (len >= 3 and len > best_len) {
                    best_len = len;
                    best_dist = pos - cand_pos;
                    if (len >= max_len) break;
                }
                cand = self.prev[cand_pos & 32767];
            }
            // A 3-byte match at a far distance costs about as many
            // bits as three literals once distance extra bits are
            // counted; only keep it when the distance is cheap.
            if (best_len == 3 and best_dist > 1024) return .{ .len = 0, .dist = 0 };
            return .{ .len = best_len, .dist = best_dist };
        }
        fn insert(self: @This(), pos: usize) void {
            if (pos + 3 > self.data.len) return;
            const h = deflateHash(self.data, pos);
            self.prev[pos & 32767] = self.head[h];
            self.head[h] = @intCast(pos);
        }
    };
    const finder = Finder{ .data = data, .head = head, .prev = prev };
    var pos: usize = 0;
    while (pos < data.len) {
        var m = finder.matchAt(pos);
        var inserted_pos = false;
        // Lazy matching: if the next position starts a longer
        // match, emit one literal and take that match instead.
        if (m.len >= 3 and m.len < 258 and pos + 1 < data.len) {
            finder.insert(pos);
            inserted_pos = true;
            const next = finder.matchAt(pos + 1);
            if (next.len > m.len) {
                tokens.append(g_alloc, .{ .sym = data[pos] }) catch return null;
                pos += 1;
                m = next;
                inserted_pos = false;
            }
        }
        if (m.len >= 3) {
            var code: usize = 28;
            while (code > 0 and deflate_len_base[code] > m.len) code -= 1;
            tokens.append(g_alloc, .{ .sym = @intCast(257 + code), .len = @intCast(m.len), .dist = @intCast(m.dist) }) catch return null;
            // Re-inserting pos would make prev[pos] point at pos
            // itself and waste the whole chain budget on a cycle.
            var ins = if (inserted_pos) pos + 1 else pos;
            while (ins < pos + m.len) : (ins += 1) finder.insert(ins);
            pos += m.len;
        } else {
            tokens.append(g_alloc, .{ .sym = data[pos] }) catch return null;
            finder.insert(pos);
            pos += 1;
        }
    }
    return tokens.items;
}

// Length-limited Huffman code lengths for freq[] (0 = unused).
// Tree depths are clamped to max_bits and the Kraft excess is
// redistributed (the zlib gen_bitlen method), then the shortest
// lengths go to the most frequent symbols.
fn huffmanLengths(freq: []const u64, max_bits: u5, lengths: []u8) bool {
    if (freq.len > 288 or lengths.len < freq.len or max_bits == 0 or max_bits > 15) return false;
    @memset(lengths, 0);
    var used: usize = 0;
    var only: usize = 0;
    for (freq, 0..) |f, i| {
        if (f > 0) { used += 1; only = i; }
    }
    if (used == 0) return false;
    if (used == 1) {
        lengths[only] = 1;
        return true;
    }
    // Huffman tree over used symbols; n <= 288 so the O(n^2)
    // two-smallest scan is bounded and allocation-free.
    const max_nodes = 576;
    var node_freq: [max_nodes]u64 = undefined;
    var node_parent: [max_nodes]i32 = undefined;
    var node_symbol: [max_nodes]i32 = undefined;
    var active: [max_nodes]bool = undefined;
    var nnodes: usize = 0;
    for (freq, 0..) |f, i| {
        if (f == 0) continue;
        node_freq[nnodes] = f;
        node_parent[nnodes] = -1;
        node_symbol[nnodes] = @intCast(i);
        active[nnodes] = true;
        nnodes += 1;
    }
    var roots = used;
    while (roots > 1) {
        var a: ?usize = null;
        var b: ?usize = null;
        for (0..nnodes) |i| {
            if (!active[i]) continue;
            if (a == null or node_freq[i] < node_freq[a.?]) {
                b = a;
                a = i;
            } else if (b == null or node_freq[i] < node_freq[b.?]) {
                b = i;
            }
        }
        const ai = a orelse return false;
        const bi = b orelse return false;
        node_freq[nnodes] = node_freq[ai] +| node_freq[bi];
        node_parent[nnodes] = -1;
        node_symbol[nnodes] = -1;
        active[nnodes] = true;
        node_parent[ai] = @intCast(nnodes);
        node_parent[bi] = @intCast(nnodes);
        active[ai] = false;
        active[bi] = false;
        nnodes += 1;
        roots -= 1;
    }
    var bl_count: [16]usize = @splat(0);
    var depth_of: [288]u8 = @splat(0);
    for (0..nnodes) |i| {
        if (node_symbol[i] < 0) continue;
        var depth: usize = 0;
        var cur: i32 = @intCast(i);
        while (node_parent[@intCast(cur)] >= 0) {
            depth += 1;
            cur = node_parent[@intCast(cur)];
        }
        const clamped = @min(depth, @as(usize, max_bits));
        depth_of[@intCast(node_symbol[i])] = @intCast(clamped);
        bl_count[clamped] += 1;
    }
    var kraft: i64 = 0;
    for (1..@as(usize, max_bits) + 1) |len| {
        kraft += @as(i64, @intCast(bl_count[len])) << @intCast(max_bits - len);
    }
    var overflow = kraft - (@as(i64, 1) << max_bits);
    while (overflow > 0) {
        var bits: usize = max_bits - 1;
        while (bits > 0 and bl_count[bits] == 0) bits -= 1;
        if (bits == 0 or bl_count[max_bits] == 0) return false;
        bl_count[bits] -= 1;
        bl_count[bits + 1] += 2;
        bl_count[max_bits] -= 1;
        overflow -= 1;
    }
    // Assign shortest lengths to most frequent symbols.
    var order: [288]usize = undefined;
    var norder: usize = 0;
    for (freq, 0..) |f, i| {
        if (f > 0) { order[norder] = i; norder += 1; }
    }
    std.sort.block(usize, order[0..norder], freq, struct {
        fn lt(fr: []const u64, a: usize, b: usize) bool {
            if (fr[a] != fr[b]) return fr[a] > fr[b];
            return a < b;
        }
    }.lt);
    var at: usize = 0;
    for (1..@as(usize, max_bits) + 1) |len| {
        for (0..bl_count[len]) |_| {
            if (at >= norder) return false;
            lengths[order[at]] = @intCast(len);
            at += 1;
        }
    }
    return at == norder;
}

fn canonicalCodes(lengths: []const u8, codes: []u32) void {
    var bl_count: [16]u32 = @splat(0);
    for (lengths) |len| {
        if (len > 15) {
            @memset(codes, 0);
            return;
        }
        if (len > 0) bl_count[len] += 1;
    }
    var next_code: [16]u32 = @splat(0);
    var code: u32 = 0;
    for (1..16) |len| {
        code = (code + bl_count[len - 1]) << 1;
        next_code[len] = code;
    }
    for (lengths, 0..) |len, i| {
        if (len > 0) {
            codes[i] = next_code[len];
            next_code[len] += 1;
        } else {
            codes[i] = 0;
        }
    }
}

fn deflateEmitTokens(bw: *BitWriter, tokens: []const DeflateToken, lit_codes: []const u32, lit_lens: []const u8, dist_codes: []const u32, dist_lens: []const u8) void {
    for (tokens) |tok| {
        bw.huff(lit_codes[tok.sym], @intCast(lit_lens[tok.sym]));
        if (tok.sym >= 257) {
            const code = tok.sym - 257;
            if (deflate_len_extra[code] > 0) {
                bw.bits(tok.len - deflate_len_base[code], deflate_len_extra[code]);
            }
            var dcode: usize = 29;
            while (dcode > 0 and deflate_dist_base[dcode] > tok.dist) dcode -= 1;
            bw.huff(dist_codes[dcode], @intCast(dist_lens[dcode]));
            if (deflate_dist_extra[dcode] > 0) {
                bw.bits(tok.dist - deflate_dist_base[dcode], deflate_dist_extra[dcode]);
            }
        }
    }
    bw.huff(lit_codes[256], @intCast(lit_lens[256]));
}

fn deflateFixedFromTokens(tokens: []const DeflateToken) ?[]u8 {
    var lit_lens: [288]u8 = @splat(0);
    for (0..144) |i| lit_lens[i] = 8;
    for (144..256) |i| lit_lens[i] = 9;
    for (256..280) |i| lit_lens[i] = 7;
    for (280..288) |i| lit_lens[i] = 8;
    const dist_lens: [30]u8 = @splat(5);
    var lit_codes: [288]u32 = undefined;
    var dist_codes: [30]u32 = undefined;
    canonicalCodes(&lit_lens, &lit_codes);
    canonicalCodes(&dist_lens, &dist_codes);
    var bw = BitWriter{};
    bw.bits(1, 1);
    bw.bits(1, 2);
    deflateEmitTokens(&bw, tokens, &lit_codes, &lit_lens, &dist_codes, &dist_lens);
    return bw.finish();
}

fn deflateDynamicFromTokens(tokens: []const DeflateToken) ?[]u8 {
    var lit_freq: [288]u64 = @splat(0);
    var dist_freq: [30]u64 = @splat(0);
    for (tokens) |tok| {
        lit_freq[tok.sym] += 1;
        if (tok.sym >= 257) {
            var dcode: usize = 29;
            while (dcode > 0 and deflate_dist_base[dcode] > tok.dist) dcode -= 1;
            dist_freq[dcode] += 1;
        }
    }
    lit_freq[256] += 1;
    var lit_lens: [288]u8 = @splat(0);
    var dist_lens: [30]u8 = @splat(0);
    if (!huffmanLengths(&lit_freq, 15, &lit_lens)) return null;
    var lit_used: usize = 0;
    for (lit_freq) |f| if (f > 0) { lit_used += 1; };
    if (lit_used == 1) lit_lens[0] = 1; // dummy second code
    var dist_used: usize = 0;
    var dist_only: usize = 0;
    for (dist_freq, 0..) |f, i| {
        if (f > 0) { dist_used += 1; dist_only = i; }
    }
    if (dist_used == 0) {
        dist_lens[0] = 1;
        dist_lens[1] = 1;
    } else {
        if (!huffmanLengths(&dist_freq, 15, &dist_lens)) return null;
        if (dist_used == 1) dist_lens[if (dist_only == 0) 1 else 0] = 1;
    }
    var hlit: usize = 257;
    for (lit_lens, 0..) |len, i| {
        if (len > 0 and i + 1 > hlit) hlit = i + 1;
    }
    var hdist: usize = 1;
    for (dist_lens, 0..) |len, i| {
        if (len > 0 and i + 1 > hdist) hdist = i + 1;
    }
    // Run-length encode the code lengths (symbols 16/17/18).
    const Rle = struct { sym: u8, extra: u32 = 0, extra_bits: u5 = 0 };
    var rle: std.ArrayList(Rle) = .empty;
    var lengths_all: [318]u8 = undefined;
    @memcpy(lengths_all[0..hlit], lit_lens[0..hlit]);
    @memcpy(lengths_all[hlit .. hlit + hdist], dist_lens[0..hdist]);
    const total_lens = hlit + hdist;
    var at: usize = 0;
    while (at < total_lens) {
        const value = lengths_all[at];
        var run: usize = 1;
        while (at + run < total_lens and lengths_all[at + run] == value) run += 1;
        if (value == 0) {
            var left = run;
            while (left >= 11) {
                const take = @min(left, 138);
                rle.append(g_alloc, .{ .sym = 18, .extra = @intCast(take - 11), .extra_bits = 7 }) catch return null;
                left -= take;
            }
            if (left >= 3) {
                rle.append(g_alloc, .{ .sym = 17, .extra = @intCast(left - 3), .extra_bits = 3 }) catch return null;
                left = 0;
            }
            while (left > 0) : (left -= 1) rle.append(g_alloc, .{ .sym = 0 }) catch return null;
        } else {
            rle.append(g_alloc, .{ .sym = value }) catch return null;
            var left = run - 1;
            while (left >= 3) {
                const take = @min(left, 6);
                rle.append(g_alloc, .{ .sym = 16, .extra = @intCast(take - 3), .extra_bits = 2 }) catch return null;
                left -= take;
            }
            while (left > 0) : (left -= 1) rle.append(g_alloc, .{ .sym = value }) catch return null;
        }
        at += run;
    }
    var cl_freq: [19]u64 = @splat(0);
    for (rle.items) |item| cl_freq[item.sym] += 1;
    var cl_lens: [19]u8 = @splat(0);
    if (!huffmanLengths(&cl_freq, 7, &cl_lens)) return null;
    var cl_used: usize = 0;
    for (cl_freq) |f| if (f > 0) { cl_used += 1; };
    if (cl_used == 1) cl_lens[if (cl_lens[0] == 0) 0 else 1] = 1;
    const cl_order = [_]usize{ 16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15 };
    var hclen: usize = 4;
    for (cl_order, 0..) |sym, i| {
        if (cl_lens[sym] > 0 and i + 1 > hclen) hclen = i + 1;
    }
    var lit_codes: [288]u32 = undefined;
    var dist_codes: [30]u32 = undefined;
    var cl_codes: [19]u32 = undefined;
    canonicalCodes(&lit_lens, &lit_codes);
    canonicalCodes(&dist_lens, &dist_codes);
    canonicalCodes(&cl_lens, &cl_codes);
    var bw = BitWriter{};
    bw.bits(1, 1);
    bw.bits(2, 2);
    bw.bits(@intCast(hlit - 257), 5);
    bw.bits(@intCast(hdist - 1), 5);
    bw.bits(@intCast(hclen - 4), 4);
    for (cl_order[0..hclen]) |sym| bw.bits(cl_lens[sym], 3);
    for (rle.items) |item| {
        bw.huff(cl_codes[item.sym], @intCast(cl_lens[item.sym]));
        if (item.extra_bits > 0) bw.bits(item.extra, item.extra_bits);
    }
    deflateEmitTokens(&bw, tokens, &lit_codes, &lit_lens, &dist_codes, &dist_lens);
    return bw.finish();
}

fn deflateFixed(data: []const u8) ?[]u8 {
    if (data.len > 256 * 1024 * 1024) return null;
    const tokens = deflateTokenize(data) orelse return null;
    return deflateFixedFromTokens(tokens);
}

// Smaller of the fixed/dynamic encodings of one tokenization.
fn deflateBest(data: []const u8) ?[]u8 {
    if (data.len > 256 * 1024 * 1024) return null;
    const tokens = deflateTokenize(data) orelse return null;
    const fixed = deflateFixedFromTokens(tokens);
    const dynamic = deflateDynamicFromTokens(tokens);
    if (fixed != null and dynamic != null) {
        return if (dynamic.?.len < fixed.?.len) dynamic else fixed;
    }
    return dynamic orelse fixed;
}

const InflateReader = struct {
    data: []const u8,
    pos: usize = 0,
    acc: u32 = 0,
    nbits: u5 = 0,
    fn bits(self: *InflateReader, count: u5) ?u32 {
        while (self.nbits < count) {
            if (self.pos >= self.data.len) return null;
            self.acc |= @as(u32, self.data[self.pos]) << self.nbits;
            self.pos += 1;
            self.nbits += 8;
        }
        const mask: u32 = if (count == 0) 0 else (@as(u32, 1) << count) - 1;
        const v = self.acc & mask;
        self.acc >>= count;
        self.nbits -= count;
        return v;
    }
    fn alignByte(self: *InflateReader) void {
        const drop = self.nbits % 8;
        self.acc >>= drop;
        self.nbits -= drop;
    }
};

const InflateHuff = struct {
    counts: [16]u16 = @splat(0),
    symbols: [288]u16 = @splat(0),
    fn build(lengths: []const u8) ?InflateHuff {
        if (lengths.len > 288) return null;
        var huff = InflateHuff{};
        var total: usize = 0;
        for (lengths) |len| {
            if (len > 15) return null;
            if (len > 0) {
                huff.counts[len] += 1;
                total += 1;
            }
        }
        if (total == 0) return null;
        var left: i32 = 1;
        for (1..16) |len| {
            left <<= 1;
            left -= huff.counts[len];
            if (left < 0) return null; // oversubscribed
        }
        // Incomplete codes are refused except the single-code
        // case (one symbol, one bit) RFC 1951 permits.
        if (left > 0 and total != 1) return null;
        if (total == 1 and huff.counts[1] != 1) return null;
        var offsets: [16]usize = @splat(0);
        for (1..15) |len| offsets[len + 1] = offsets[len] + huff.counts[len];
        for (lengths, 0..) |len, sym| {
            if (len > 0) {
                huff.symbols[offsets[len]] = @intCast(sym);
                offsets[len] += 1;
            }
        }
        return huff;
    }
    fn decode(self: *const InflateHuff, br: *InflateReader) ?u16 {
        var code: i32 = 0;
        var first: i32 = 0;
        var index: i32 = 0;
        for (1..16) |len| {
            code |= @intCast(br.bits(1) orelse return null);
            const count: i32 = self.counts[len];
            if (code - first < count) {
                return self.symbols[@intCast(index + (code - first))];
            }
            index += count;
            first = (first + count) << 1;
            code <<= 1;
        }
        return null;
    }
};

const InflateResult = struct { out: []u8, consumed: usize };

fn inflateData(data: []const u8, max_out: usize) ?[]u8 {
    const result = inflateDataConsumed(data, max_out) orelse return null;
    if (result.consumed != data.len) return null;
    return result.out;
}

fn inflateDataConsumed(data: []const u8, max_out: usize) ?InflateResult {
    var br = InflateReader{ .data = data };
    var out: std.ArrayList(u8) = .empty;
    out.ensureTotalCapacity(g_alloc, @min(max_out, 1024 * 1024)) catch return null;
    while (true) {
        const bfinal = br.bits(1) orelse return null;
        const btype = br.bits(2) orelse return null;
        switch (btype) {
            0 => {
                br.alignByte();
                var header: [4]u8 = undefined;
                for (0..4) |i| header[i] = @intCast(br.bits(8) orelse return null);
                const len = std.mem.readInt(u16, header[0..2], .little);
                if (std.mem.readInt(u16, header[2..4], .little) != ~len) return null;
                if (out.items.len + len > max_out) return null;
                for (0..len) |_| {
                    out.append(g_alloc, @intCast(br.bits(8) orelse return null)) catch return null;
                }
            },
            1, 2 => {
                var lit_huff: InflateHuff = undefined;
                var dist_huff: InflateHuff = undefined;
                if (btype == 1) {
                    var lit_lens: [288]u8 = @splat(0);
                    for (0..144) |i| lit_lens[i] = 8;
                    for (144..256) |i| lit_lens[i] = 9;
                    for (256..280) |i| lit_lens[i] = 7;
                    for (280..288) |i| lit_lens[i] = 8;
                    const dist_lens: [32]u8 = @splat(5);
                    lit_huff = InflateHuff.build(&lit_lens) orelse return null;
                    dist_huff = InflateHuff.build(&dist_lens) orelse return null;
                } else {
                    const hlit = (br.bits(5) orelse return null) + 257;
                    const hdist = (br.bits(5) orelse return null) + 1;
                    const hclen = (br.bits(4) orelse return null) + 4;
                    if (hlit > 288 or hdist > 30) return null;
                    const cl_order = [_]usize{ 16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15 };
                    var cl_lens: [19]u8 = @splat(0);
                    for (cl_order[0..hclen]) |sym| {
                        cl_lens[sym] = @intCast(br.bits(3) orelse return null);
                    }
                    const cl_huff = InflateHuff.build(&cl_lens) orelse return null;
                    var lengths: [318]u8 = @splat(0);
                    var idx: usize = 0;
                    while (idx < hlit + hdist) {
                        const sym = cl_huff.decode(&br) orelse return null;
                        if (sym < 16) {
                            lengths[idx] = @intCast(sym);
                            idx += 1;
                        } else if (sym == 16) {
                            if (idx == 0) return null;
                            const prev_len = lengths[idx - 1];
                            const repeat = 3 + (br.bits(2) orelse return null);
                            if (idx + repeat > hlit + hdist) return null;
                            for (0..repeat) |_| {
                                lengths[idx] = prev_len;
                                idx += 1;
                            }
                        } else if (sym == 17) {
                            const repeat = 3 + (br.bits(3) orelse return null);
                            if (idx + repeat > hlit + hdist) return null;
                            idx += repeat;
                        } else if (sym == 18) {
                            const repeat = 11 + (br.bits(7) orelse return null);
                            if (idx + repeat > hlit + hdist) return null;
                            idx += repeat;
                        } else return null;
                    }
                    if (lengths[256] == 0) return null;
                    lit_huff = InflateHuff.build(lengths[0..hlit]) orelse return null;
                    dist_huff = InflateHuff.build(lengths[hlit .. hlit + hdist]) orelse return null;
                }
                while (true) {
                    const sym = lit_huff.decode(&br) orelse return null;
                    if (sym < 256) {
                        if (out.items.len + 1 > max_out) return null;
                        out.append(g_alloc, @intCast(sym)) catch return null;
                    } else if (sym == 256) {
                        break;
                    } else {
                        const code = sym - 257;
                        if (code >= 29) return null;
                        var length: usize = deflate_len_base[code];
                        if (deflate_len_extra[code] > 0) {
                            length += br.bits(deflate_len_extra[code]) orelse return null;
                        }
                        const dcode = dist_huff.decode(&br) orelse return null;
                        if (dcode >= 30) return null;
                        var dist: usize = deflate_dist_base[dcode];
                        if (deflate_dist_extra[dcode] > 0) {
                            dist += br.bits(deflate_dist_extra[dcode]) orelse return null;
                        }
                        if (dist == 0 or dist > out.items.len) return null;
                        if (out.items.len + length > max_out) return null;
                        for (0..length) |_| {
                            const b = out.items[out.items.len - dist];
                            out.append(g_alloc, b) catch return null;
                        }
                    }
                }
            },
            else => return null, // reserved block type
        }
        if (bfinal == 1) break;
    }
    // No trailing garbage: the stream ends in the current byte,
    // and its padding bits are zero.
    if (br.nbits >= 8 or br.acc != 0) return null;
    return .{ .out = out.items, .consumed = br.pos };
}

fn adler32(data: []const u8) u32 {
    var a: u32 = 1;
    var b: u32 = 0;
    for (data) |byte| {
        a = (a + byte) % 65521;
        b = (b + a) % 65521;
    }
    return (b << 16) | a;
}

// Verify one zlib stream against its expected payload: header
// check bits, no preset dictionary, exact inflate, Adler-32.
fn zlibInflateChecked(stream: []const u8, max_out: usize) ?[]u8 {
    if (stream.len < 6) return null;
    if (stream[0] & 0x0F != 8) return null;
    // CINFO above 7 names a window larger than deflate allows.
    if (stream[0] >> 4 > 7) return null;
    if ((@as(u16, stream[0]) << 8 | stream[1]) % 31 != 0) return null;
    if (stream[1] & 0x20 != 0) return null;
    const back = inflateData(stream[2 .. stream.len - 4], max_out) orelse return null;
    if (std.mem.readInt(u32, stream[stream.len - 4 ..][0..4], .big) != adler32(back)) return null;
    return back;
}

fn verifyZlib(stream: []const u8, want: []const u8) bool {
    const back = zlibInflateChecked(stream, want.len) orelse return false;
    return std.mem.eql(u8, back, want);
}

// zlib stream (SquashFS gzip compression format), or null when it
// does not shrink / does not round-trip; caller stores raw then.
fn zlibData(data: []const u8) ?[]u8 {
    if (data.len < 64) return null;
    const deflated = deflateBest(data) orelse return null;
    var out: std.ArrayList(u8) = .empty;
    out.appendSlice(g_alloc, &[_]u8{ 0x78, 0x9C }) catch return null;
    out.appendSlice(g_alloc, deflated) catch return null;
    var tail: [4]u8 = undefined;
    std.mem.writeInt(u32, &tail, adler32(data), .big);
    out.appendSlice(g_alloc, &tail) catch return null;
    if (out.items.len >= data.len) return null;
    const back = inflateData(deflated, data.len) orelse return null;
    if (!std.mem.eql(u8, back, data)) return null;
    return out.items;
}

// gzip member: deflate when it shrinks and round-trips, stored
// blocks otherwise. Either way verifyGzip re-inflates it.
fn gzipData(data: []const u8) ?[]u8 {
    if (data.len >= 64) {
        if (deflateBest(data)) |deflated| {
            var out: std.ArrayList(u8) = .empty;
            out.appendSlice(g_alloc, &[_]u8{ 0x1f, 0x8b, 8, 0, 0, 0, 0, 0, 0, 255 }) catch return gzipStored(data);
            out.appendSlice(g_alloc, deflated) catch return gzipStored(data);
            var crc = std.hash.Crc32.init();
            crc.update(data);
            var tail: [8]u8 = undefined;
            std.mem.writeInt(u32, tail[0..4], crc.final(), .little);
            std.mem.writeInt(u32, tail[4..8], @truncate(data.len), .little);
            out.appendSlice(g_alloc, &tail) catch return gzipStored(data);
            const stored_len = 18 + data.len + 5 * ((data.len + 65535) / 65535);
            if (out.items.len < stored_len) {
                if (inflateData(deflated, data.len)) |back| {
                    if (std.mem.eql(u8, back, data)) return out.items;
                }
            }
        }
    }
    return gzipStored(data);
}

// Inflate and check one gzip member we produced. Returns payload.
fn verifyGzip(gz: []const u8) ?[]u8 {
    // Exactly the header iFCM writes: no flags, zero mtime, OS=255.
    if (gz.len < 18 or !std.mem.eql(u8, gz[0..10], &[_]u8{ 0x1f, 0x8b, 8, 0, 0, 0, 0, 0, 0, 255 })) return null;
    const isize_field = std.mem.readInt(u32, gz[gz.len - 4 ..][0..4], .little);
    // ISIZE is the exact payload bound: a longer payload (or one
    // wrapping past 4GB) fails instead of inflating unboundedly.
    if (isize_field > 640 * 1024 * 1024) return null;
    const payload = inflateData(gz[10 .. gz.len - 8], isize_field) orelse return null;
    if (payload.len != isize_field) return null;
    var crc = std.hash.Crc32.init();
    crc.update(payload);
    if (crc.final() != std.mem.readInt(u32, gz[gz.len - 8 ..][0..4], .little)) return null;
    return payload;
}

// Verify a gzip stream we produced (stored blocks only): header,
// block lengths, CRC32 and input size, then tar header checksums.
fn verifyGzipTar(gz: []const u8) bool {
    // One parser only: the weaker header walk this replaced did
    // not check names, modes, type flags, ustar prefix or the
    // exact end blocks that tarEntries checks.
    const tar = verifyGzip(gz) orelse return false;
    return tarEntries(tar) != null;
}

// Length of one gzip member at the start of `gz` (apk files are
// two concatenated members), with header/CRC/ISIZE verified.
fn gzipMemberLen(gz: []const u8) ?usize {
    if (gz.len < 18 or !std.mem.eql(u8, gz[0..10], &[_]u8{ 0x1f, 0x8b, 8, 0, 0, 0, 0, 0, 0, 255 })) return null;
    const result = inflateDataConsumed(gz[10..], 640 * 1024 * 1024) orelse return null;
    const total = 10 + result.consumed + 8;
    if (total > gz.len) return null;
    const isize_field = std.mem.readInt(u32, gz[total - 4 ..][0..4], .little);
    if (result.out.len != isize_field) return null;
    var crc = std.hash.Crc32.init();
    crc.update(result.out);
    if (crc.final() != std.mem.readInt(u32, gz[total - 8 ..][0..4], .little)) return null;
    return total;
}

fn tarFieldOctal(field: []const u8) ?u64 {
    const text = std.mem.trim(u8, field, " \x00");
    if (text.len == 0) return null;
    for (text) |ch| if (ch < '0' or ch > '7') return null;
    return std.fmt.parseInt(u64, text, 8) catch null;
}

const TarSeen = struct { name: []const u8, mode: u64, dir: bool, data: []const u8 };

// Parse a tar archive into its exact entry list: ustar headers,
// checksums, octal fields, type flags, zero end blocks and no
// trailing non-zero bytes. Callers compare the full list, so an
// extra/missing/renamed entry fails verification.
fn tarEntries(tar: []const u8) ?[]TarSeen {
    var out: std.ArrayList(TarSeen) = .empty;
    var at: usize = 0;
    while (at + 512 <= tar.len) {
        const header = tar[at .. at + 512];
        var all_zero = true;
        for (header) |b| if (b != 0) { all_zero = false; };
        if (all_zero) break;
        if (!std.mem.eql(u8, header[257..263], "ustar\x00")) return null;
        if (!std.mem.eql(u8, header[263..265], "00")) return null;
        var sum: u32 = 0;
        for (header, 0..) |b, bi| sum += if (bi >= 148 and bi < 156) ' ' else b;
        const recorded = tarFieldOctal(header[148..156]) orelse return null;
        if (sum != recorded) return null;
        const name_end = std.mem.indexOfScalar(u8, header[0..100], 0) orelse 100;
        const name = header[0..name_end];
        if (!tarNameOk(name, header[156] == '5')) return null;
        // ustar prefix would silently prepend a directory the
        // name check never saw; linkname/uname/gname/dev fields
        // and bytes after each NUL are part of the entry too.
        for (header[345..500]) |b| if (b != 0) return null;
        for (header[157..257]) |b| if (b != 0) return null;
        for (header[name_end..100]) |b| if (b != 0) return null;
        for ([_][2]usize{ .{ 265, 297 }, .{ 297, 329 } }) |range| {
            const field = header[range[0]..range[1]];
            const end = std.mem.indexOfScalar(u8, field, 0) orelse field.len;
            const who = field[0..end];
            if (who.len != 0 and !std.mem.eql(u8, who, "root")) return null;
            for (field[end..]) |b| if (b != 0) return null;
        }
        if (tarFieldOctal(header[329..337]) != 0) return null;
        if (tarFieldOctal(header[337..345]) != 0) return null;
        for (header[500..512]) |b| if (b != 0) return null;
        const mode = tarFieldOctal(header[100..108]) orelse return null;
        if (mode & ~@as(u64, 0o7777) != 0) return null;
        if (tarFieldOctal(header[108..116]) != 0) return null;
        if (tarFieldOctal(header[116..124]) != 0) return null;
        const size = tarFieldOctal(header[124..136]) orelse return null;
        if (tarFieldOctal(header[136..148]) == null) return null;
        const typeflag = header[156];
        if (typeflag != '0' and typeflag != '5' and typeflag != 0) return null;
        const dir = typeflag == '5';
        if (dir and size != 0) return null;
        const data_at = at + 512;
        if (size > tar.len or data_at + @as(usize, @intCast(size)) > tar.len) return null;
        const padded = ((@as(usize, @intCast(size)) + 511) / 512) * 512;
        if (data_at + padded > tar.len) return null;
        for (tar[data_at + @as(usize, @intCast(size)) .. data_at + padded]) |b| {
            if (b != 0) return null;
        }
        for (out.items) |prev| {
            if (tarPathConflict(prev.name, prev.dir, name, dir)) return null;
        }
        out.append(g_alloc, .{
            .name = g_alloc.dupe(u8, name) catch return null,
            .mode = mode,
            .dir = dir,
            .data = tar[data_at .. data_at + @as(usize, @intCast(size))],
        }) catch return null;
        at = data_at + padded;
        if (at > tar.len) return null;
    }
    if (out.items.len == 0 or tar.len - at < 1024) return null;
    for (tar[at..]) |b| if (b != 0) return null;
    return out.items;
}

fn tarExpect(entries: []const TarSeen, want: []const TarEntry) bool {
    if (entries.len != want.len) return false;
    for (want) |exp| if (exp.xattrs.len > 0) return false;
    for (entries, want) |got, exp| {
        if (!std.mem.eql(u8, got.name, exp.name)) return false;
        if (got.mode != exp.mode or got.dir != exp.dir) return false;
        if (!exp.dir and !std.mem.eql(u8, got.data, exp.data)) return false;
    }
    return true;
}

fn md5Hex(data: []const u8) []const u8 {
    var h = std.crypto.hash.Md5.init(.{});
    h.update(data);
    var d: [16]u8 = undefined;
    h.final(&d);
    const hex = std.fmt.bytesToHex(d, .lower);
    return g_alloc.dupe(u8, &hex) catch "";
}

// Parse an ar archive (deb container) into exact members.
fn arMembers(data: []const u8) ?[]TarSeen {
    if (!std.mem.startsWith(u8, data, "!<arch>\n")) return null;
    var out: std.ArrayList(TarSeen) = .empty;
    var long_names: []const u8 = "";
    var saw_symbol_table = false;
    var saw_long_names = false;
    var at: usize = 8;
    while (at < data.len) {
        if (at + 60 > data.len) return null;
        const header = data[at .. at + 60];
        if (!std.mem.eql(u8, header[58..60], "`\n")) return null;
        var name = std.mem.trimEnd(u8, header[0..16], " ");
        if (name.len > 1 and name[name.len - 1] == '/' and name[0] != '/') {
            name = name[0 .. name.len - 1];
        }
        if (name.len == 0) return null;
        const size_text = std.mem.trim(u8, header[48..58], " ");
        const size = std.fmt.parseInt(usize, size_text, 10) catch return null;
        const special_member = std.mem.eql(u8, name, "/") or std.mem.eql(u8, name, "//");
        const mode_text = std.mem.trim(u8, header[40..48], " ");
        if (mode_text.len == 0 and !special_member) return null;
        for (mode_text) |ch| if (ch < '0' or ch > '7') return null;
        const mode = if (mode_text.len == 0) 0 else std.fmt.parseInt(u64, mode_text, 8) catch return null;
        // File-type bits, when present, must say regular file;
        // masking them away would hide a directory/device mode.
        if (mode & 0o170000 != 0 and mode & 0o170000 != 0o100000) return null;
        if (mode & ~@as(u64, 0o170777) != 0) return null;
        for ([_][]const u8{ header[16..28], header[28..34], header[34..40] }) |field| {
            const text = std.mem.trim(u8, field, " ");
            if (text.len == 0) {
                // GNU special members leave these blank; a real
                // member must carry numeric uid/gid/mtime.
                if (!special_member) return null;
                continue;
            }
            for (text) |ch| if (!std.ascii.isDigit(ch)) return null;
            _ = std.fmt.parseInt(u64, text, 10) catch return null;
        }
        const size_digits = std.mem.trim(u8, header[48..58], " ");
        if (size_digits.len == 0) return null;
        for (size_digits) |ch| if (!std.ascii.isDigit(ch)) return null;
        const data_at = at + 60;
        if (size > data.len or data_at + size > data.len) return null;
        var member_data = data[data_at .. data_at + size];
        if (std.mem.eql(u8, name, "/") or std.mem.eql(u8, name, "//")) {
            // Each special member at most once, before any real
            // member that could use it, with checked padding.
            if (out.items.len > 0) return null;
            if (std.mem.eql(u8, name, "/")) {
                if (saw_symbol_table) return null;
                saw_symbol_table = true;
            } else {
                if (saw_long_names) return null;
                saw_long_names = true;
                // GNU string table: "/\n"-terminated entries, no
                // NUL/control bytes hiding a second table.
                if (member_data.len == 0 or member_data[member_data.len - 1] != '\n') return null;
                for (member_data) |ch| {
                    if ((ch < 0x20 and ch != '\n') or ch == 0x7f) return null;
                }
                long_names = member_data;
            }
            at = data_at + size;
            if (size % 2 == 1) {
                if (at >= data.len or data[at] != '\n') return null;
                at += 1;
            }
            continue;
        }
        if (name.len > 1 and name[0] == '/' and std.ascii.isDigit(name[1])) {
            const offset = std.fmt.parseInt(usize, name[1..], 10) catch return null;
            if (offset >= long_names.len) return null;
            // The offset must name an entry start, not a suffix
            // of a longer name another member uses.
            if (offset > 0 and long_names[offset - 1] != '\n') return null;
            const rest = long_names[offset..];
            const end = std.mem.indexOfAny(u8, rest, "/\n") orelse return null;
            name = rest[0..end];
        } else if (std.mem.startsWith(u8, name, "#1/")) {
            const name_len = std.fmt.parseInt(usize, name[3..], 10) catch return null;
            if (name_len > size) return null;
            name = member_data[0..name_len];
            member_data = member_data[name_len..];
        }
        if (name.len == 0 or name.len > 255) return null;
        if (std.mem.eql(u8, name, ".") or std.mem.eql(u8, name, "..")) return null;
        for (name) |ch| {
            if (ch < 0x21 or ch == 0x7f or ch == '/' or ch == '\\') return null;
        }
        for (out.items) |prev| if (std.mem.eql(u8, prev.name, name)) return null;
        out.append(g_alloc, .{
            .name = g_alloc.dupe(u8, name) catch return null,
            .mode = mode & 0o7777,
            .dir = false,
            .data = member_data,
        }) catch return null;
        at = data_at + size;
        if (size % 2 == 1) {
            if (at >= data.len or data[at] != '\n') return null;
            at += 1;
        }
    }
    if (at != data.len or out.items.len == 0) return null;
    return out.items;
}

// Like textField, but a duplicated key is a contract violation:
// first-match-wins would let a second Package:/arch= line hide.
fn textFieldUnique(text: []const u8, key: []const u8) ?[]const u8 {
    var found: ?[]const u8 = null;
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |line| {
        if (std.mem.startsWith(u8, line, key)) {
            if (found != null) return null;
            found = std.mem.trim(u8, line[key.len..], " \t\r");
        }
    }
    return found;
}

fn textField(text: []const u8, key: []const u8) ?[]const u8 {
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |line| {
        if (std.mem.startsWith(u8, line, key)) {
            return std.mem.trim(u8, line[key.len..], " \t\r");
        }
    }
    return null;
}

// Every line must be one allowed "Key<sep>value" field, exactly
// once, file ends with a newline, no blank/continuation lines:
// an extra field (Depends:, triggers=, ...) is package semantics
// the verifier never agreed to.
fn textFieldsWhitelist(text: []const u8, allowed: []const []const u8) bool {
    if (text.len == 0 or text[text.len - 1] != '\n') return false;
    if (std.mem.indexOfScalar(u8, text, '\r') != null) return false;
    var seen: [32]bool = @splat(false);
    if (allowed.len > seen.len) return false;
    var lines = std.mem.splitScalar(u8, text[0 .. text.len - 1], '\n');
    while (lines.next()) |line| {
        if (line.len == 0 or line[0] == ' ' or line[0] == '\t') return false;
        var matched = false;
        for (allowed, 0..) |key, ki| {
            if (std.mem.startsWith(u8, line, key)) {
                if (seen[ki]) return false;
                seen[ki] = true;
                matched = true;
                break;
            }
        }
        if (!matched) return false;
    }
    return true;
}

fn parseCanonicalUsize(text: []const u8) ?usize {
    if (text.len == 0 or (text.len > 1 and text[0] == '0')) return null;
    for (text) |ch| if (!std.ascii.isDigit(ch)) return null;
    return std.fmt.parseInt(usize, text, 10) catch null;
}

fn arArchive(members: []const TarEntry) ?[]u8 {
    for (members) |member| if (member.xattrs.len > 0) return null;
    var out: std.ArrayList(u8) = .empty;
    out.appendSlice(g_alloc, "!<arch>\n") catch return null;
    var seen_members = std.StringHashMap(void).init(g_alloc);
    for (members) |member| {
        if (member.name.len == 0 or member.name.len > 16) return null;
        if (std.mem.indexOfAny(u8, member.name, " /\\") != null) return null;
        for (member.name) |ch| if (ch < 0x20 or ch == 0x7f) return null;
        if (member.mode & ~@as(u32, 0o7777) != 0) return null;
        if (member.data.len > 9_999_999_999) return null;
        if (seen_members.contains(member.name)) return null;
        seen_members.put(member.name, {}) catch return null;
        var header: [60]u8 = @splat(' ');
        @memcpy(header[0..member.name.len], member.name);
        const fields = std.fmt.allocPrint(g_alloc, "{d:<12}{d:<6}{d:<6}{o:<8}{d:<10}`\n", .{ @max(0, @divTrunc(epochMs(), 1000)), 0, 0, 0o100000 | member.mode, member.data.len }) catch return null;
        if (fields.len != 44) return null;
        @memcpy(header[16..60], fields);
        out.appendSlice(g_alloc, &header) catch return null;
        out.appendSlice(g_alloc, member.data) catch return null;
        if (member.data.len % 2 == 1) out.append(g_alloc, '\n') catch return null;
    }
    return out.items;
}

fn sha256Hex(data: []const u8) []const u8 {
    var h = std.crypto.hash.sha2.Sha256.init(.{});
    h.update(data);
    var d: [32]u8 = undefined;
    h.final(&d);
    const hex = std.fmt.bytesToHex(d, .lower);
    return g_alloc.dupe(u8, &hex) catch "";
}

fn unlinkPath(path: []const u8) void {
    var pbuf: [4096]u8 = undefined;
    if (std.fmt.bufPrintSentinel(&pbuf, "{s}", .{path}, 0)) |pz| {
        _ = c.unlink(pz.ptr);
    } else |_| {}
}

fn writePackage(path: []const u8, data: []const u8) bool {
    if (data.len == 0 or data.len > 600 * 1024 * 1024) {
        print("[package] refused: package size {d} outside 1..629145600\n", .{data.len});
        return false;
    }
    // The post-write verification unlinks on mismatch; a path too
    // long for that buffer must be refused before writing, not
    // discovered with the unverified package already in place.
    if (path.len == 0 or path.len >= 4096 or
        std.mem.indexOfScalar(u8, path, 0) != null)
    {
        print("[package] refused: package path too long\n", .{});
        return false;
    }
    const parent = std.fs.path.dirname(path) orelse ".";
    if (hasSymlinkBelowRoot(parent)) {
        print("[package] refused: parent of {s} is a symlink\n", .{path});
        return false;
    }
    if (!writeFileAtomic(path, data)) {
        print("[package] writing {s} failed\n", .{path});
        return false;
    }
    const size = fileSize(path) orelse 0;
    var pbuf: [4096]u8 = undefined;
    const pz = std.fmt.bufPrintSentinel(&pbuf, "{s}", .{path}, 0) catch {
        unlinkPath(path);
        return false;
    };
    if (size != data.len or size == 0) {
        print("[package] {s} has wrong size after writing\n", .{path});
        _ = c.unlink(pz.ptr);
        return false;
    }
    const back_hash = fileSha256Hex(path) orelse {
        _ = c.unlink(pz.ptr);
        return false;
    };
    if (!std.mem.eql(u8, back_hash, sha256Hex(data))) {
        print("[package] {s} content differs after writing\n", .{path});
        _ = c.unlink(pz.ptr);
        return false;
    }
    print("[package] {s} ({d} bytes)\n", .{ path, size });
    return true;
}

// Minimal 64x64 RGB PNG (stored zlib) as the AppImage icon.
fn appIconPng() ?[]u8 {
    const w: usize = 64;
    const h: usize = 64;
    var raw: std.ArrayList(u8) = .empty;
    for (0..h) |_| {
        raw.append(g_alloc, 0) catch return null;
        for (0..w) |_| raw.appendSlice(g_alloc, &[_]u8{ 0x2a, 0x6f, 0xdb }) catch return null;
    }
    var zlib: std.ArrayList(u8) = .empty;
    zlib.appendSlice(g_alloc, &[_]u8{ 0x78, 0x01 }) catch return null;
    var pos: usize = 0;
    while (true) {
        const chunk_len = @min(raw.items.len - pos, 65535);
        const last = pos + chunk_len >= raw.items.len;
        zlib.append(g_alloc, if (last) 1 else 0) catch return null;
        var len_bytes: [4]u8 = undefined;
        std.mem.writeInt(u16, len_bytes[0..2], @intCast(chunk_len), .little);
        std.mem.writeInt(u16, len_bytes[2..4], ~@as(u16, @intCast(chunk_len)), .little);
        zlib.appendSlice(g_alloc, &len_bytes) catch return null;
        zlib.appendSlice(g_alloc, raw.items[pos .. pos + chunk_len]) catch return null;
        pos += chunk_len;
        if (last) break;
    }
    var adler: u32 = 1;
    var adler_b: u32 = 0;
    for (raw.items) |b| {
        adler = (adler + b) % 65521;
        adler_b = (adler_b + adler) % 65521;
    }
    var adler_bytes: [4]u8 = undefined;
    std.mem.writeInt(u32, &adler_bytes, (adler_b << 16) | adler, .big);
    zlib.appendSlice(g_alloc, &adler_bytes) catch return null;
    var out: std.ArrayList(u8) = .empty;
    out.appendSlice(g_alloc, &[_]u8{ 137, 80, 78, 71, 13, 10, 26, 10 }) catch return null;
    const chunks = [_]struct { kind: []const u8, body: []const u8 }{
        .{ .kind = "IHDR", .body = &[_]u8{ 0, 0, 0, 64, 0, 0, 0, 64, 8, 2, 0, 0, 0 } },
        .{ .kind = "IDAT", .body = zlib.items },
        .{ .kind = "IEND", .body = &.{} },
    };
    for (chunks) |chunk| {
        var len_bytes: [4]u8 = undefined;
        std.mem.writeInt(u32, &len_bytes, @intCast(chunk.body.len), .big);
        out.appendSlice(g_alloc, &len_bytes) catch return null;
        out.appendSlice(g_alloc, chunk.kind) catch return null;
        out.appendSlice(g_alloc, chunk.body) catch return null;
        var crc = std.hash.Crc32.init();
        crc.update(chunk.kind);
        crc.update(chunk.body);
        var crc_bytes: [4]u8 = undefined;
        std.mem.writeInt(u32, &crc_bytes, crc.final(), .big);
        out.appendSlice(g_alloc, &crc_bytes) catch return null;
    }
    return out.items;
}

const RpmTag = struct { tag: u32, typ: u32, data: []const u8, count: u32 };

fn rpmAlign(typ: u32) usize {
    return switch (typ) { 3 => 2, 4 => 4, 5 => 8, else => 1 };
}

fn rpmHeader(region_tag: u32, tags_in: []const RpmTag) ?[]u8 {
    const tags = g_alloc.dupe(RpmTag, tags_in) catch return null;
    std.sort.block(RpmTag, tags, {}, struct {
        fn lt(_: void, a: RpmTag, b: RpmTag) bool { return a.tag < b.tag; }
    }.lt);
    for (tags, 0..) |t, i| {
        if (i > 0 and tags[i - 1].tag == t.tag) return null;
        if (t.tag == region_tag) return null;
        const unit: usize = switch (t.typ) {
            0, 1, 2, 7 => 1,
            3 => 2,
            4 => 4,
            5 => 8,
            6, 8, 9 => 0,
            else => return null,
        };
        if (unit > 0) {
            if (t.data.len != unit * @as(usize, t.count)) return null;
        } else {
            // String / string-array / i18n: exactly count
            // NUL-terminated strings filling the data.
            if (t.count == 0 or t.data.len == 0 or t.data[t.data.len - 1] != 0) return null;
            var nuls: usize = 0;
            for (t.data) |b| if (b == 0) { nuls += 1; };
            if (nuls != t.count) return null;
        }
    }
    const nindex = tags.len + 1;
    var store: std.ArrayList(u8) = .empty;
    var offsets = g_alloc.alloc(usize, tags.len) catch return null;
    for (tags, 0..) |t, i| {
        const alignment = rpmAlign(t.typ);
        while (store.items.len % alignment != 0) store.append(g_alloc, 0) catch return null;
        offsets[i] = store.items.len;
        store.appendSlice(g_alloc, t.data) catch return null;
    }
    if (store.items.len + 16 > std.math.maxInt(u32)) return null;
    const trailer_offset = store.items.len;
    var trailer: [16]u8 = undefined;
    std.mem.writeInt(u32, trailer[0..4], region_tag, .big);
    std.mem.writeInt(u32, trailer[4..8], 7, .big);
    std.mem.writeInt(i32, trailer[8..12], -@as(i32, @intCast(nindex * 16)), .big);
    std.mem.writeInt(u32, trailer[12..16], 16, .big);
    store.appendSlice(g_alloc, &trailer) catch return null;
    var out: std.ArrayList(u8) = .empty;
    out.appendSlice(g_alloc, &[_]u8{ 0x8e, 0xad, 0xe8, 0x01, 0, 0, 0, 0 }) catch return null;
    var num: [4]u8 = undefined;
    std.mem.writeInt(u32, &num, @intCast(nindex), .big);
    out.appendSlice(g_alloc, &num) catch return null;
    std.mem.writeInt(u32, &num, @intCast(store.items.len), .big);
    out.appendSlice(g_alloc, &num) catch return null;
    const region_entry = [4]u32{ region_tag, 7, @intCast(trailer_offset), 16 };
    for (region_entry) |v| {
        std.mem.writeInt(u32, &num, v, .big);
        out.appendSlice(g_alloc, &num) catch return null;
    }
    for (tags, 0..) |t, i| {
        for ([_]u32{ t.tag, t.typ, @intCast(offsets[i]), t.count }) |v| {
            std.mem.writeInt(u32, &num, v, .big);
            out.appendSlice(g_alloc, &num) catch return null;
        }
    }
    out.appendSlice(g_alloc, store.items) catch return null;
    return out.items;
}

fn rpmStr(text: []const u8) ?[]u8 {
    var out: std.ArrayList(u8) = .empty;
    out.appendSlice(g_alloc, text) catch return null;
    out.append(g_alloc, 0) catch return null;
    return out.items;
}

fn rpmStrArray(items: []const []const u8) ?[]u8 {
    var out: std.ArrayList(u8) = .empty;
    for (items) |item| {
        out.appendSlice(g_alloc, item) catch return null;
        out.append(g_alloc, 0) catch return null;
    }
    return out.items;
}

fn rpmI32s(values: []const i32) ?[]u8 {
    var out: std.ArrayList(u8) = .empty;
    for (values) |v| {
        var b: [4]u8 = undefined;
        std.mem.writeInt(i32, &b, v, .big);
        out.appendSlice(g_alloc, &b) catch return null;
    }
    return out.items;
}

fn rpmI16s(values: []const i16) ?[]u8 {
    var out: std.ArrayList(u8) = .empty;
    for (values) |v| {
        var b: [2]u8 = undefined;
        std.mem.writeInt(i16, &b, v, .big);
        out.appendSlice(g_alloc, &b) catch return null;
    }
    return out.items;
}

fn cpioNewc(entries: []const TarEntry) ?[]u8 {
    for (entries) |entry| if (entry.xattrs.len > 0) return null;
    var out: std.ArrayList(u8) = .empty;
    const mtime_s: u64 = @intCast(@max(0, @divTrunc(epochMs(), 1000)));
    for (entries, 0..) |entry, idx| {
        const name = std.fmt.allocPrint(g_alloc, "./{s}", .{entry.name}) catch return null;
        const mode: u64 = (if (entry.dir) @as(u64, 0o40000) else @as(u64, 0o100000)) | entry.mode;
        const fields = [_]u64{ idx + 1, mode, 0, 0, if (entry.dir) 2 else 1, mtime_s, if (entry.dir) 0 else entry.data.len, 0, 0, 0, 0, name.len + 1, 0 };
        out.appendSlice(g_alloc, "070701") catch return null;
        for (fields) |v| {
            const text = std.fmt.allocPrint(g_alloc, "{x:0>8}", .{v}) catch return null;
            if (text.len != 8) return null;
            out.appendSlice(g_alloc, text) catch return null;
        }
        out.appendSlice(g_alloc, name) catch return null;
        out.append(g_alloc, 0) catch return null;
        while (out.items.len % 4 != 0) out.append(g_alloc, 0) catch return null;
        if (!entry.dir) {
            out.appendSlice(g_alloc, entry.data) catch return null;
            while (out.items.len % 4 != 0) out.append(g_alloc, 0) catch return null;
        }
    }
    const trailer_name = "TRAILER!!!";
    out.appendSlice(g_alloc, "070701") catch return null;
    const fields = [_]u64{ 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, trailer_name.len + 1, 0 };
    for (fields) |v| {
        const text = std.fmt.allocPrint(g_alloc, "{x:0>8}", .{v}) catch return null;
        out.appendSlice(g_alloc, text) catch return null;
    }
    out.appendSlice(g_alloc, trailer_name) catch return null;
    out.append(g_alloc, 0) catch return null;
    while (out.items.len % 4 != 0) out.append(g_alloc, 0) catch return null;
    return out.items;
}

fn rpmPackage(arch: []const u8, bin_data: []const u8) ?[]u8 {
    if (bin_data.len > std.math.maxInt(i32) - 1024 * 1024) return null;
    const entries = [_]TarEntry{
        .{ .name = "usr", .mode = 0o755, .data = "", .dir = true },
        .{ .name = "usr/bin", .mode = 0o755, .data = "", .dir = true },
        .{ .name = "usr/bin/iftester", .mode = 0o755, .data = bin_data },
    };
    const cpio = cpioNewc(&entries) orelse return null;
    const payload = gzipData(cpio) orelse return null;
    const build_time: i32 = @intCast(@min(@max(0, @divTrunc(epochMs(), 1000)), std.math.maxInt(i32)));
    const file_sha = sha256Hex(bin_data);
    const main_tags = [_]RpmTag{
        .{ .tag = 100, .typ = 8, .data = rpmStrArray(&.{"C"}) orelse return null, .count = 1 },
        .{ .tag = 1000, .typ = 6, .data = rpmStr("iftester") orelse return null, .count = 1 },
        .{ .tag = 1001, .typ = 6, .data = rpmStr("0.1a1") orelse return null, .count = 1 },
        .{ .tag = 1002, .typ = 6, .data = rpmStr("1") orelse return null, .count = 1 },
        .{ .tag = 1004, .typ = 9, .data = rpmStr("iFTester") orelse return null, .count = 1 },
        .{ .tag = 1005, .typ = 9, .data = rpmStr("iFTester") orelse return null, .count = 1 },
        .{ .tag = 1006, .typ = 4, .data = rpmI32s(&.{build_time}) orelse return null, .count = 1 },
        .{ .tag = 1007, .typ = 6, .data = rpmStr("iFCM") orelse return null, .count = 1 },
        .{ .tag = 1009, .typ = 4, .data = rpmI32s(&.{@intCast(bin_data.len)}) orelse return null, .count = 1 },
        .{ .tag = 1014, .typ = 6, .data = rpmStr("Unlicense") orelse return null, .count = 1 },
        .{ .tag = 1015, .typ = 6, .data = rpmStr("iFCM") orelse return null, .count = 1 },
        .{ .tag = 1016, .typ = 9, .data = rpmStr("Unspecified") orelse return null, .count = 1 },
        .{ .tag = 1021, .typ = 6, .data = rpmStr("linux") orelse return null, .count = 1 },
        .{ .tag = 1022, .typ = 6, .data = rpmStr(arch) orelse return null, .count = 1 },
        .{ .tag = 1028, .typ = 4, .data = rpmI32s(&.{ 0, 0, @intCast(bin_data.len) }) orelse return null, .count = 3 },
        .{ .tag = 1030, .typ = 3, .data = rpmI16s(&.{ @bitCast(@as(u16, 0o40755)), @bitCast(@as(u16, 0o40755)), @bitCast(@as(u16, 0o100755)) }) orelse return null, .count = 3 },
        .{ .tag = 1034, .typ = 4, .data = rpmI32s(&.{ build_time, build_time, build_time }) orelse return null, .count = 3 },
        .{ .tag = 1035, .typ = 8, .data = rpmStrArray(&.{ "", "", file_sha }) orelse return null, .count = 3 },
        .{ .tag = 1036, .typ = 8, .data = rpmStrArray(&.{ "", "", "" }) orelse return null, .count = 3 },
        .{ .tag = 1037, .typ = 4, .data = rpmI32s(&.{ 0, 0, 0 }) orelse return null, .count = 3 },
        .{ .tag = 1039, .typ = 8, .data = rpmStrArray(&.{ "root", "root", "root" }) orelse return null, .count = 3 },
        .{ .tag = 1040, .typ = 8, .data = rpmStrArray(&.{ "root", "root", "root" }) orelse return null, .count = 3 },
        .{ .tag = 1045, .typ = 4, .data = rpmI32s(&.{ -1, -1, -1 }) orelse return null, .count = 3 },
        .{ .tag = 1046, .typ = 4, .data = rpmI32s(&.{@intCast(cpio.len)}) orelse return null, .count = 1 },
        .{ .tag = 1047, .typ = 8, .data = rpmStrArray(&.{"iftester"}) orelse return null, .count = 1 },
        .{ .tag = 1112, .typ = 4, .data = rpmI32s(&.{8}) orelse return null, .count = 1 },
        .{ .tag = 1113, .typ = 8, .data = rpmStrArray(&.{"0.1a1-1"}) orelse return null, .count = 1 },
        .{ .tag = 1116, .typ = 4, .data = rpmI32s(&.{ 0, 1, 2 }) orelse return null, .count = 3 },
        .{ .tag = 1117, .typ = 8, .data = rpmStrArray(&.{ "usr", "bin", "iftester" }) orelse return null, .count = 3 },
        .{ .tag = 1118, .typ = 8, .data = rpmStrArray(&.{ "/", "/usr/", "/usr/bin/" }) orelse return null, .count = 3 },
        .{ .tag = 1124, .typ = 6, .data = rpmStr("cpio") orelse return null, .count = 1 },
        .{ .tag = 1125, .typ = 6, .data = rpmStr("gzip") orelse return null, .count = 1 },
        .{ .tag = 1126, .typ = 6, .data = rpmStr("9") orelse return null, .count = 1 },
        .{ .tag = 5011, .typ = 4, .data = rpmI32s(&.{8}) orelse return null, .count = 1 },
    };
    const header = rpmHeader(63, &main_tags) orelse return null;
    var sha1 = std.crypto.hash.Sha1.init(.{});
    sha1.update(header);
    var sha1_digest: [20]u8 = undefined;
    sha1.final(&sha1_digest);
    const sha1_hex = std.fmt.bytesToHex(sha1_digest, .lower);
    var sha256 = std.crypto.hash.sha2.Sha256.init(.{});
    sha256.update(header);
    var sha256_digest: [32]u8 = undefined;
    sha256.final(&sha256_digest);
    const sha256_hex = std.fmt.bytesToHex(sha256_digest, .lower);
    var md5 = std.crypto.hash.Md5.init(.{});
    md5.update(header);
    md5.update(payload);
    var md5_digest: [16]u8 = undefined;
    md5.final(&md5_digest);
    if (header.len + payload.len > std.math.maxInt(i32)) return null;
    const sig_size: i32 = @intCast(header.len + payload.len);
    const sig_tags = [_]RpmTag{
        .{ .tag = 269, .typ = 6, .data = rpmStr(&sha1_hex) orelse return null, .count = 1 },
        .{ .tag = 272, .typ = 6, .data = rpmStr(&sha256_hex) orelse return null, .count = 1 },
        .{ .tag = 1000, .typ = 4, .data = rpmI32s(&.{sig_size}) orelse return null, .count = 1 },
        .{ .tag = 1004, .typ = 7, .data = &md5_digest, .count = 16 },
        .{ .tag = 1007, .typ = 4, .data = rpmI32s(&.{@intCast(cpio.len)}) orelse return null, .count = 1 },
    };
    const sig = rpmHeader(62, &sig_tags) orelse return null;
    var out: std.ArrayList(u8) = .empty;
    var lead: [96]u8 = @splat(0);
    lead[0] = 0xED; lead[1] = 0xAB; lead[2] = 0xEE; lead[3] = 0xDB;
    lead[4] = 3; lead[5] = 0;
    std.mem.writeInt(u16, lead[6..8], 0, .big);
    std.mem.writeInt(u16, lead[8..10], 1, .big);
    const lead_name = "iftester-0.1a1-1";
    @memcpy(lead[10 .. 10 + lead_name.len], lead_name);
    std.mem.writeInt(u16, lead[76..78], 1, .big);
    std.mem.writeInt(u16, lead[78..80], 5, .big);
    out.appendSlice(g_alloc, &lead) catch return null;
    out.appendSlice(g_alloc, sig) catch return null;
    while (out.items.len % 8 != 0) out.append(g_alloc, 0) catch return null;
    out.appendSlice(g_alloc, header) catch return null;
    out.appendSlice(g_alloc, payload) catch return null;
    if (!verifyRpm(out.items, arch, bin_data)) return null;
    return out.items;
}

fn rpmFindTag(header: []const u8, want: u32) ?struct { typ: u32, off: usize, count: u32, store: usize } {
    if (header.len < 16) return null;
    if (!std.mem.eql(u8, header[0..8], &[_]u8{ 0x8e, 0xad, 0xe8, 0x01, 0, 0, 0, 0 })) return null;
    const nindex = std.mem.readInt(u32, header[8..12], .big);
    const hsize = std.mem.readInt(u32, header[12..16], .big);
    if (16 + @as(u64, nindex) * 16 + hsize != header.len) return null;
    const store = 16 + @as(usize, nindex) * 16;
    var prev: u32 = 0;
    for (0..nindex) |i| {
        const e = header[16 + i * 16 ..][0..16];
        const tag = std.mem.readInt(u32, e[0..4], .big);
        const typ = std.mem.readInt(u32, e[4..8], .big);
        const off_i = std.mem.readInt(i32, e[8..12], .big);
        const count = std.mem.readInt(u32, e[12..16], .big);
        if (i > 0 and tag <= prev) return null;
        prev = tag;
        if (off_i < 0 or @as(usize, @intCast(off_i)) > hsize) return null;
        if (tag == want) return .{ .typ = typ, .off = @intCast(off_i), .count = count, .store = store };
    }
    return null;
}

// Full structural check of one rpm header: magic, index/store
// sizes, region entry + trailer, strictly ascending tags, and
// every entry's type, alignment, extent and string termination
// inside the store. rpmFindTag alone only proves one tag exists.
fn rpmCheckHeader(header: []const u8, region_tag: u32) bool {
    if (header.len < 32) return false;
    if (!std.mem.eql(u8, header[0..8], &[_]u8{ 0x8e, 0xad, 0xe8, 0x01, 0, 0, 0, 0 })) return false;
    const nindex = std.mem.readInt(u32, header[8..12], .big);
    const hsize = std.mem.readInt(u32, header[12..16], .big);
    if (nindex == 0 or nindex > 10000) return false;
    if (16 + @as(u64, nindex) * 16 + hsize != header.len) return false;
    const store_at = 16 + @as(usize, nindex) * 16;
    const store = header[store_at..];
    var prev_tag: u32 = 0;
    var trailer_off: usize = 0;
    var prev_end: usize = 0;
    for (0..nindex) |i| {
        const e = header[16 + i * 16 ..][0..16];
        const tag = std.mem.readInt(u32, e[0..4], .big);
        const typ = std.mem.readInt(u32, e[4..8], .big);
        const off_i = std.mem.readInt(i32, e[8..12], .big);
        const count = std.mem.readInt(u32, e[12..16], .big);
        if (off_i < 0) return false;
        const off: usize = @intCast(off_i);
        if (i == 0) {
            if (tag != region_tag or typ != 7 or count != 16) return false;
            if (off + 16 > store.len) return false;
            const trailer = store[off..][0..16];
            if (std.mem.readInt(u32, trailer[0..4], .big) != region_tag) return false;
            if (std.mem.readInt(u32, trailer[4..8], .big) != 7) return false;
            if (std.mem.readInt(i32, trailer[8..12], .big) != -@as(i32, @intCast(nindex * 16))) return false;
            if (std.mem.readInt(u32, trailer[12..16], .big) != 16) return false;
            trailer_off = off;
            prev_tag = tag;
            continue;
        }
        if (tag <= prev_tag) return false;
        prev_tag = tag;
        if (count == 0) return false;
        const alignment = rpmAlign(typ);
        if (off % alignment != 0) return false;
        // Store layout is exactly the writer's: entries in tag
        // order, zero alignment padding, nothing unreferenced
        // before the region trailer.
        if (off < prev_end) return false;
        for (store[prev_end..off]) |b| if (b != 0) return false;
        const unit: usize = switch (typ) {
            0, 1, 2, 7 => 1,
            3 => 2,
            4 => 4,
            5 => 8,
            6, 8, 9 => 0,
            else => return false,
        };
        if (unit > 0) {
            if (off + unit * @as(usize, count) > store.len) return false;
            prev_end = off + unit * @as(usize, count);
        } else {
            if (off >= store.len) return false;
            var at = off;
            for (0..count) |_| {
                const end = std.mem.indexOfScalarPos(u8, store, at, 0) orelse return false;
                at = end + 1;
            }
            if (at > store.len) return false;
            prev_end = at;
        }
    }
    if (prev_end != trailer_off) return false;
    if (trailer_off + 16 != store.len) return false;
    return true;
}

fn rpmTagStringArray(header: []const u8, tag: u32, want: []const []const u8) bool {
    const found = rpmFindTag(header, tag) orelse return false;
    if (found.typ != 8 or found.count != want.len) return false;
    var at = found.store + found.off;
    for (want) |expected| {
        const end = std.mem.indexOfScalarPos(u8, header, at, 0) orelse return false;
        if (!std.mem.eql(u8, header[at..end], expected)) return false;
        at = end + 1;
    }
    return true;
}

fn rpmTagI32Array(header: []const u8, tag: u32, want: []const i32) bool {
    const found = rpmFindTag(header, tag) orelse return false;
    if (found.typ != 4 or found.count != want.len) return false;
    for (want, 0..) |expected, i| {
        const got = std.mem.readInt(i32, header[found.store + found.off + i * 4 ..][0..4], .big);
        if (got != expected) return false;
    }
    return true;
}

fn rpmTagString(header: []const u8, tag: u32) ?[]const u8 {
    const found = rpmFindTag(header, tag) orelse return null;
    if ((found.typ != 6 and found.typ != 9) or found.count != 1) return null;
    const data = header[found.store + found.off ..];
    const end = std.mem.indexOfScalar(u8, data, 0) orelse return null;
    return data[0..end];
}

fn rpmTagI16Array(header: []const u8, tag: u32, want: []const i16) bool {
    const found = rpmFindTag(header, tag) orelse return false;
    if (found.typ != 3 or found.count != want.len) return false;
    for (want, 0..) |expected, i| {
        const got = std.mem.readInt(i16, header[found.store + found.off + i * 2 ..][0..2], .big);
        if (got != expected) return false;
    }
    return true;
}

fn rpmTagI32(header: []const u8, tag: u32) ?i32 {
    const found = rpmFindTag(header, tag) orelse return null;
    if (found.typ != 4 or found.count != 1) return null;
    return std.mem.readInt(i32, header[found.store + found.off ..][0..4], .big);
}

fn verifyRpm(data: []const u8, arch: []const u8, bin_data: []const u8) bool {
    if (bin_data.len > std.math.maxInt(i32)) return false;
    if (data.len < 96 + 16 or !std.mem.eql(u8, data[0..4], &[_]u8{ 0xED, 0xAB, 0xEE, 0xDB })) return false;
    if (data[4] != 3 or data[5] != 0) return false;
    if (std.mem.readInt(u16, data[6..8], .big) != 0) return false; // type: binary
    if (std.mem.readInt(u16, data[8..10], .big) != 1) return false; // archnum
    if (!std.mem.startsWith(u8, data[10..76], "iftester-0.1a1-1\x00")) return false;
    if (std.mem.readInt(u16, data[76..78], .big) != 1) return false; // osnum: linux
    if (std.mem.readInt(u16, data[78..80], .big) != 5) return false; // signature type
    for (data[10 + "iftester-0.1a1-1".len + 1 .. 76]) |b| if (b != 0) return false;
    for (data[80..96]) |b| if (b != 0) return false;
    const sig = data[96..];
    if (sig.len < 16) return false;
    const sig_n = std.mem.readInt(u32, sig[8..12], .big);
    const sig_h = std.mem.readInt(u32, sig[12..16], .big);
    // Exact entry counts (region + writer tags): an extra tag is
    // package semantics this verifier never agreed to, and the
    // count check must precede length arithmetic on 32-bit usize.
    if (sig_n != 6) return false;
    const sig_len = 16 + @as(usize, sig_n) * 16 + sig_h;
    if (96 + sig_len > data.len) return false;
    const sig_header = sig[0..sig_len];
    if (!rpmCheckHeader(sig_header, 62)) return false;
    var pos = 96 + sig_len;
    while (pos % 8 != 0) {
        if (pos >= data.len or data[pos] != 0) return false;
        pos += 1;
    }
    const rest = data[pos..];
    if (rest.len < 16) return false;
    const hdr_n = std.mem.readInt(u32, rest[8..12], .big);
    const hdr_h = std.mem.readInt(u32, rest[12..16], .big);
    if (hdr_n != 35) return false;
    const hdr_len = 16 + @as(usize, hdr_n) * 16 + hdr_h;
    if (hdr_len > rest.len) return false;
    const header = rest[0..hdr_len];
    const payload = rest[hdr_len..];
    if (!rpmCheckHeader(header, 63)) return false;
    const size_tag = rpmFindTag(sig_header, 1000) orelse return false;
    const recorded_size = std.mem.readInt(i32, sig_header[size_tag.store + size_tag.off ..][0..4], .big);
    if (header.len + payload.len > std.math.maxInt(i32)) return false;
    if (recorded_size != @as(i32, @intCast(header.len + payload.len))) return false;
    const md5_tag = rpmFindTag(sig_header, 1004) orelse return false;
    if (md5_tag.typ != 7 or md5_tag.count != 16) return false;
    var md5 = std.crypto.hash.Md5.init(.{});
    md5.update(header);
    md5.update(payload);
    var md5_digest: [16]u8 = undefined;
    md5.final(&md5_digest);
    if (!std.mem.eql(u8, sig_header[md5_tag.store + md5_tag.off ..][0..16], &md5_digest)) return false;
    const sha256_tag = rpmFindTag(sig_header, 272) orelse return false;
    if (sha256_tag.typ != 6 or sha256_tag.count != 1) return false;
    var sha256 = std.crypto.hash.sha2.Sha256.init(.{});
    sha256.update(header);
    var sha256_digest: [32]u8 = undefined;
    sha256.final(&sha256_digest);
    const sha256_hex = std.fmt.bytesToHex(sha256_digest, .lower);
    if (!std.mem.eql(u8, rpmTagString(sig_header, 272) orelse return false, &sha256_hex)) return false;
    const digest_tag = rpmFindTag(header, 1035) orelse return false;
    const file_sha = sha256Hex(bin_data);
    const digest_store = header[digest_tag.store + digest_tag.off ..];
    if (digest_store.len < 2 + 65) return false;
    if (!std.mem.eql(u8, digest_store[2..66], file_sha)) return false;
    const sha1_found = rpmFindTag(sig_header, 269) orelse return false;
    if (sha1_found.typ != 6 or sha1_found.count != 1) return false;
    const sha1_tag = rpmTagString(sig_header, 269) orelse return false;
    var sha1 = std.crypto.hash.Sha1.init(.{});
    sha1.update(header);
    var sha1_digest: [20]u8 = undefined;
    sha1.final(&sha1_digest);
    const sha1_hex = std.fmt.bytesToHex(sha1_digest, .lower);
    if (!std.mem.eql(u8, sha1_tag, &sha1_hex)) return false;
    if (!std.mem.eql(u8, rpmTagString(header, 1000) orelse return false, "iftester")) return false;
    if (!std.mem.eql(u8, rpmTagString(header, 1001) orelse return false, "0.1a1")) return false;
    if (!std.mem.eql(u8, rpmTagString(header, 1002) orelse return false, "1")) return false;
    if (!std.mem.eql(u8, rpmTagString(header, 1021) orelse return false, "linux")) return false;
    if (!std.mem.eql(u8, rpmTagString(header, 1022) orelse return false, arch)) return false;
    if (!std.mem.eql(u8, rpmTagString(header, 1124) orelse return false, "cpio")) return false;
    if (!std.mem.eql(u8, rpmTagString(header, 1125) orelse return false, "gzip")) return false;
    if (!std.mem.eql(u8, rpmTagString(header, 1004) orelse return false, "iFTester")) return false;
    if (!std.mem.eql(u8, rpmTagString(header, 1014) orelse return false, "Unlicense")) return false;
    if (!std.mem.eql(u8, rpmTagString(header, 1126) orelse return false, "9")) return false;
    if (!rpmTagStringArray(header, 1047, &.{"iftester"})) return false;
    if (!rpmTagStringArray(header, 1113, &.{"0.1a1-1"})) return false;
    if (!rpmTagStringArray(header, 1117, &.{ "usr", "bin", "iftester" })) return false;
    if (!rpmTagStringArray(header, 1118, &.{ "/", "/usr/", "/usr/bin/" })) return false;
    if (!rpmTagStringArray(header, 1039, &.{ "root", "root", "root" })) return false;
    if (!rpmTagStringArray(header, 1040, &.{ "root", "root", "root" })) return false;
    if (!rpmTagI32Array(header, 1116, &.{ 0, 1, 2 })) return false;
    if (!rpmTagI32Array(header, 1028, &.{ 0, 0, @intCast(bin_data.len) })) return false;
    if (!rpmTagI32Array(header, 1045, &.{ -1, -1, -1 })) return false;
    if ((rpmTagI32(header, 1112) orelse return false) != 8) return false;
    if ((rpmTagI32(header, 5011) orelse return false) != 8) return false;
    if ((rpmTagI32(header, 1009) orelse return false) != @as(i32, @intCast(bin_data.len))) return false;
    if (!rpmTagStringArray(header, 100, &.{"C"})) return false;
    if (!std.mem.eql(u8, rpmTagString(header, 1005) orelse return false, "iFTester")) return false;
    if (!std.mem.eql(u8, rpmTagString(header, 1007) orelse return false, "iFCM")) return false;
    if (!std.mem.eql(u8, rpmTagString(header, 1015) orelse return false, "iFCM")) return false;
    if (!std.mem.eql(u8, rpmTagString(header, 1016) orelse return false, "Unspecified")) return false;
    if (!rpmTagI16Array(header, 1030, &.{
        @bitCast(@as(u16, 0o40755)),
        @bitCast(@as(u16, 0o40755)),
        @bitCast(@as(u16, 0o100755)),
    })) return false;
    if (!rpmTagStringArray(header, 1036, &.{ "", "", "" })) return false;
    if (!rpmTagI32Array(header, 1037, &.{ 0, 0, 0 })) return false;
    const build_time = rpmTagI32(header, 1006) orelse return false;
    if (build_time < 0) return false;
    if (!rpmTagI32Array(header, 1034, &.{ build_time, build_time, build_time })) return false;
    const cpio = verifyGzipCpio(payload, bin_data) orelse return false;
    if (cpio.len > std.math.maxInt(i32)) return false;
    if (cpio.mtime != @as(u64, @intCast(build_time))) return false;
    if ((rpmTagI32(sig_header, 1007) orelse return false) != @as(i32, @intCast(cpio.len))) return false;
    if ((rpmTagI32(header, 1046) orelse return false) != @as(i32, @intCast(cpio.len))) return false;
    return true;
}

// Returns the uncompressed cpio length on success. The entry
// sequence, modes, sizes and contents must match exactly what
// rpmPackage wrote: no duplicates, nothing after TRAILER!!!.
fn verifyGzipCpio(gz: []const u8, bin_data: []const u8) ?struct { len: usize, mtime: u64 } {
    const cpio = verifyGzip(gz) orelse return null;
    const Expected = struct { name: []const u8, mode: u64, size: usize };
    const expected = [_]Expected{
        .{ .name = "./usr", .mode = 0o40755, .size = 0 },
        .{ .name = "./usr/bin", .mode = 0o40755, .size = 0 },
        .{ .name = "./usr/bin/iftester", .mode = 0o100755, .size = bin_data.len },
        .{ .name = "TRAILER!!!", .mode = 0, .size = 0 },
    };
    var at: usize = 0;
    var cpio_mtime: ?u64 = null;
    for (expected, 0..) |want, idx| {
        if (at + 110 > cpio.len) return null;
        const hdr = cpio[at .. at + 110];
        if (!std.mem.eql(u8, hdr[0..6], "070701")) return null;
        var fields: [13]u64 = undefined;
        for (0..13) |fi| {
            const text = hdr[6 + fi * 8 ..][0..8];
            for (text) |ch| if (!std.ascii.isHex(ch)) return null;
            fields[fi] = std.fmt.parseInt(u64, text, 16) catch return null;
        }
        // ino, mode, uid, gid, nlink, mtime, filesize, devmajor,
        // devminor, rdevmajor, rdevminor, namesize, check
        if (fields[1] != want.mode) return null;
        if (fields[2] != 0 or fields[3] != 0) return null;
        if (fields[4] != @as(u64, if (idx < 2) 2 else 1)) return null;
        if (fields[6] != want.size) return null;
        if (fields[7] != 0 or fields[8] != 0 or fields[9] != 0 or fields[10] != 0) return null;
        if (fields[11] != want.name.len + 1 or fields[12] != 0) return null;
        if (idx < 3 and fields[0] != idx + 1) return null;
        if (idx == 3 and fields[0] != 0) return null;
        if (cpio_mtime) |seen_mtime| {
            if (idx < 3 and fields[5] != seen_mtime) return null;
        } else if (idx < 3) {
            cpio_mtime = fields[5];
        }
        const name_at = at + 110;
        if (name_at + want.name.len + 1 > cpio.len) return null;
        if (!std.mem.eql(u8, cpio[name_at .. name_at + want.name.len], want.name)) return null;
        if (cpio[name_at + want.name.len] != 0) return null;
        var data_at = name_at + want.name.len + 1;
        while (data_at % 4 != 0) {
            if (data_at >= cpio.len or cpio[data_at] != 0) return null;
            data_at += 1;
        }
        if (data_at + want.size > cpio.len) return null;
        if (idx == 2 and !std.mem.eql(u8, cpio[data_at .. data_at + want.size], bin_data)) return null;
        at = data_at + want.size;
        while (at % 4 != 0) {
            if (at >= cpio.len or cpio[at] != 0) return null;
            at += 1;
        }
    }
    if (at != cpio.len) return null;
    return .{ .len = cpio.len, .mtime = cpio_mtime orelse return null };
}

const SquashNode = struct {
    name: []const u8,
    path: []const u8,
    dir: bool,
    mode: u32,
    data: []const u8 = "",
    parent: ?usize = null,
    children: std.ArrayList(usize) = .empty,
    inode_number: u32 = 0,
    data_start: u64 = 0,
    block_sizes: std.ArrayList(u32) = .empty,
    dir_stream_off: usize = 0,
    dir_listing_len: usize = 0,
    inode_stream_off: usize = 0,
    explicit: bool = false,
    extended: bool = false,
    frag_index: u32 = 0xFFFF_FFFF,
    frag_offset: u32 = 0,
    xattrs: []const Xattr = &.{},
    xattr_index: u32 = 0xFFFF_FFFF,
    dir_groups: std.ArrayList(SquashDirGroup) = .empty,
};

const SquashDirGroup = struct { listing_off: usize, first_name: []const u8 };

const squash_flag_uncompressed_inodes: u16 = 0x0001;
const squash_flag_uncompressed_data: u16 = 0x0002;
const squash_flag_no_fragments: u16 = 0x0010;
const squash_flag_no_xattrs: u16 = 0x0200;
const squash_flag_uncompressed_ids: u16 = 0x0800;
const squash_flag_uncompressed_fragments: u16 = 0x0008;
const squash_flag_uncompressed_xattrs: u16 = 0x0100;
const squash_flag_check: u16 = 0x0004;
const squash_flag_no_duplicates: u16 = 0x0040;
const squash_flag_exportable: u16 = 0x0080;

// Fragment table: u64 pointers to metadata blocks of 16-byte
// entries {start_block u64, size u32 (bit 24 = stored), unused
// u32}; file inodes reference one by index (0xFFFFFFFF = none)
// plus a byte offset inside the fragment block. Xattr table:
// key/value metadata stream, then {kv_start u64, xattr_ids u32,
// unused u32} header and u64 pointers to metadata blocks of
// {ref u64, count u32, size u32} ids; extended inodes carry an
// xattr index (0xFFFFFFFF = none). Values are inline only in
// this writer/verifier pair (no out-of-line references).
const SquashFragmentEntry = extern struct {
    start_block: u64,
    size: u32,
    unused: u32,
};
const SquashXattrId = extern struct {
    ref: u64,
    count: u32,
    size: u32,
};
comptime {
    if (@sizeOf(SquashFragmentEntry) != 16) @compileError("fragment entry must be 16 bytes");
    if (@sizeOf(SquashXattrId) != 16) @compileError("xattr id must be 16 bytes");
}

// Metadata compression plan: block offsets for one metadata
// stream when blocks may be zlib-compressed (variable stored
// sizes), replacing the fixed 8194-byte stride squashMetaPos
// assumes. The writer iterates layout against this plan and
// squashMetaBlockAt below is the reader-side equivalent the
// verifier uses, so both sides agree on the mapping
// stream-offset -> (block offset, within).
const SquashMetaBlock = struct {
    stream_off: usize,
    block_off: usize,
    stored_len: usize,
    plain_len: usize,
    compressed: bool,
};
fn squashMetaPlan(stream: []const u8, compress: bool) ?[]SquashMetaBlock {
    var blocks: std.ArrayList(SquashMetaBlock) = .empty;
    var pos: usize = 0;
    var block_off: usize = 0;
    while (pos < stream.len or (stream.len == 0 and blocks.items.len == 0)) {
        const n = @min(stream.len - pos, 8192);
        var stored_len: usize = n;
        var compressed = false;
        if (compress and n > 0) {
            if (zlibData(stream[pos .. pos + n])) |packed_data| {
                stored_len = packed_data.len;
                compressed = true;
            }
        }
        blocks.append(g_alloc, .{
            .stream_off = pos,
            .block_off = block_off,
            .stored_len = stored_len,
            .plain_len = n,
            .compressed = compressed,
        }) catch return null;
        block_off += 2 + stored_len;
        pos += n;
        if (stream.len == 0) break;
    }
    return blocks.items;
}
fn squashMetaPlanRef(blocks: []const SquashMetaBlock, stream_off: usize) ?u64 {
    for (blocks) |block| {
        // The last block may be short: an offset past its plain
        // end is not a reference into this stream, compressed or
        // not. The empty stream's single zero block still
        // answers offset 0 (empty directory listing pointer).
        const span = @max(block.plain_len, 1);
        if (stream_off >= block.stream_off and stream_off - block.stream_off < span) {
            if (block.plain_len == 0 and stream_off != 0) return null;
            return (@as(u64, @intCast(block.block_off)) << 16) |
                @as(u64, @intCast(stream_off - block.stream_off));
        }
    }
    return null;
}

fn squashMetaPlansEqual(a: []const SquashMetaBlock, b: []const SquashMetaBlock) bool {
    if (a.len != b.len) return false;
    for (a, b) |x, y| {
        if (x.stream_off != y.stream_off or x.block_off != y.block_off or
            x.stored_len != y.stored_len or x.plain_len != y.plain_len or
            x.compressed != y.compressed) return false;
    }
    return true;
}

fn squashMetaPlanAnyCompressed(blocks: []const SquashMetaBlock) bool {
    for (blocks) |block| if (block.compressed) return true;
    return false;
}

// Emit one metadata stream exactly as its plan describes:
// compressed blocks are re-deflated and must reproduce the
// planned stored length, stored blocks carry the 0x8000 bit.
fn squashMetaEmit(stream: []const u8, blocks: []const SquashMetaBlock) ?[]u8 {
    var out: std.ArrayList(u8) = .empty;
    for (blocks) |block| {
        if (out.items.len != block.block_off) return null;
        if (block.stream_off + block.plain_len > stream.len) return null;
        const chunk = stream[block.stream_off .. block.stream_off + block.plain_len];
        var hdr: [2]u8 = undefined;
        if (block.compressed) {
            const packed_data = zlibData(chunk) orelse return null;
            if (packed_data.len != block.stored_len) return null;
            std.mem.writeInt(u16, &hdr, @intCast(packed_data.len), .little);
            out.appendSlice(g_alloc, &hdr) catch return null;
            out.appendSlice(g_alloc, packed_data) catch return null;
        } else {
            if (block.stored_len != block.plain_len) return null;
            std.mem.writeInt(u16, &hdr, @as(u16, @intCast(block.plain_len)) | 0x8000, .little);
            out.appendSlice(g_alloc, &hdr) catch return null;
            out.appendSlice(g_alloc, chunk) catch return null;
        }
    }
    const covered = if (blocks.len > 0)
        blocks[blocks.len - 1].stream_off + blocks[blocks.len - 1].plain_len
    else
        0;
    if (covered != stream.len) return null;
    return out.items;
}

fn squashMeta(stream: []const u8) ?[]u8 {
    const plan = squashMetaPlan(stream, false) orelse return null;
    return squashMetaEmit(stream, plan);
}

fn squashMetaPos(stream_off: usize) struct { block: u64, within: u16 } {
    return .{ .block = @intCast((stream_off / 8192) * (8192 + 2)), .within = @intCast(stream_off % 8192) };
}

fn squashRef(stream_off: usize) u64 {
    const pos = squashMetaPos(stream_off);
    return (pos.block << 16) | pos.within;
}

fn putLe(comptime T: type, out: *std.ArrayList(u8), value: T) bool {
    var b: [@sizeOf(T)]u8 = undefined;
    std.mem.writeInt(T, &b, value, .little);
    out.appendSlice(g_alloc, &b) catch return false;
    return true;
}

// Metadata reference under a compression plan; before the first
// plan exists (or past its end) the stored stride is used and
// the round is marked non-final through fallback_used.
fn squashRefFromPlan(plan: ?[]const SquashMetaBlock, stream_off: usize, fallback_used: *bool) u64 {
    if (plan) |blocks| {
        if (squashMetaPlanRef(blocks, stream_off)) |ref| return ref;
    }
    fallback_used.* = true;
    return squashRef(stream_off);
}

fn squashfsImage(entries: []const TarEntry) ?[]u8 {
    if (entries.len == 0 or entries.len > 100_000) return null;
    // u32 fields (data_start, directory start_block, listing
    // offsets) bound the image well below 4GB; refuse before
    // layout instead of truncating a cast mid-write.
    var total_data: u64 = 0;
    for (entries) |entry| total_data +|= entry.data.len;
    if (total_data > 1536 * 1024 * 1024) return null;
    var nodes: std.ArrayList(SquashNode) = .empty;
    var node_by_path = std.StringHashMap(usize).init(g_alloc);
    nodes.append(g_alloc, .{ .name = "", .path = "", .dir = true, .mode = 0o755, .explicit = true }) catch return null;
    node_by_path.put("", 0) catch return null;
    for (entries) |entry| {
        if (entry.name.len == 0 or entry.name[0] == '/' or entry.mode & ~@as(u32, 0o7777) != 0) return null;
        if (entry.dir and entry.data.len != 0) return null;
        if (std.mem.indexOfScalar(u8, entry.name, 0) != null) return null;
        const entry_xattrs = canonicalXattrs(entry.xattrs) orelse return null;
        var parent: usize = 0;
        var parts = std.mem.splitScalar(u8, entry.name, '/');
        var prefix: std.ArrayList(u8) = .empty;
        var collected: std.ArrayList([]const u8) = .empty;
        while (parts.next()) |part| {
            if (part.len == 0 or part.len > 255) return null;
            if (std.mem.eql(u8, part, ".") or std.mem.eql(u8, part, "..")) return null;
            collected.append(g_alloc, part) catch return null;
        }
        if (collected.items.len == 0 or collected.items.len > 64) return null;
        for (collected.items, 0..) |part, pi| {
            if (prefix.items.len > 0) prefix.append(g_alloc, '/') catch return null;
            prefix.appendSlice(g_alloc, part) catch return null;
            const is_last = pi + 1 == collected.items.len;
            const found = node_by_path.get(prefix.items);
            if (found) |child| {
                if (is_last) {
                    // Duplicate explicit entries and file/dir
                    // conflicts are refused, never last-wins.
                    if (nodes.items[child].explicit) return null;
                    if (!entry.dir and nodes.items[child].children.items.len > 0) return null;
                    nodes.items[child].dir = entry.dir;
                    nodes.items[child].mode = entry.mode;
                    nodes.items[child].data = entry.data;
                    nodes.items[child].xattrs = entry_xattrs;
                    nodes.items[child].explicit = true;
                } else if (!nodes.items[child].dir) {
                    return null;
                }
                parent = child;
            } else {
                if (nodes.items.len >= 1_000_000) return null;
                const idx = nodes.items.len;
                nodes.append(g_alloc, .{
                    .name = g_alloc.dupe(u8, part) catch return null,
                    .path = g_alloc.dupe(u8, prefix.items) catch return null,
                    .dir = if (is_last) entry.dir else true,
                    .mode = if (is_last) entry.mode else 0o755,
                    .data = if (is_last) entry.data else "",
                    .xattrs = if (is_last) entry_xattrs else &.{},
                    .parent = parent,
                    .explicit = is_last,
                }) catch return null;
                nodes.items[parent].children.append(g_alloc, idx) catch return null;
                node_by_path.put(g_alloc.dupe(u8, prefix.items) catch return null, idx) catch return null;
                parent = idx;
            }
        }
    }
    for (nodes.items, 0..) |*node, i| {
        node.inode_number = @intCast(i + 1);
        std.sort.block(usize, node.children.items, nodes.items, struct {
            fn lt(ns: []SquashNode, a: usize, b: usize) bool {
                return std.mem.order(u8, ns[a].name, ns[b].name) == .lt;
            }
        }.lt);
    }
    // Distinct xattr sets get one id each, in node order.
    var xattr_sets: std.ArrayList([]const Xattr) = .empty;
    var xattr_set_ids = std.StringHashMap(usize).init(g_alloc);
    var xattr_total: usize = 0;
    for (nodes.items) |*node| {
        if (node.xattrs.len == 0) continue;
        const key = xattrSetKey(node.xattrs) orelse return null;
        if (xattr_set_ids.get(key)) |si| {
            node.xattr_index = @intCast(si);
        } else {
            if (xattr_sets.items.len >= 1024 * 1024) return null;
            xattr_total += key.len;
            if (xattr_total > 256 * 1024 * 1024) return null;
            node.xattr_index = @intCast(xattr_sets.items.len);
            xattr_set_ids.put(key, xattr_sets.items.len) catch return null;
            xattr_sets.append(g_alloc, node.xattrs) catch return null;
        }
        if (node.dir) node.extended = true;
    }
    const block_size: usize = 131072;
    var data_section: std.ArrayList(u8) = .empty;
    const data_base: u64 = 96;
    // Full blocks first, in node order. Each file's tail (the
    // final partial block, or the whole file when smaller than a
    // block) is packed into shared fragment blocks afterwards:
    // the basic inode then lists only full blocks plus a fragment
    // index/offset. Fragment plain blocks are always block_size
    // bytes, zero-padded past the last tail.
    var any_data_compressed = false;
    var any_frag_compressed = false;
    for (nodes.items) |*node| {
        if (node.dir) continue;
        if (node.data.len > std.math.maxInt(u32)) return null;
        node.data_start = data_base + data_section.items.len;
        if (node.data_start > std.math.maxInt(u32)) return null;
        const full_len = (node.data.len / block_size) * block_size;
        var pos: usize = 0;
        while (pos < full_len) {
            const chunk = node.data[pos .. pos + block_size];
            if (zlibData(chunk)) |compressed| {
                any_data_compressed = true;
                node.block_sizes.append(g_alloc, @intCast(compressed.len)) catch return null;
                data_section.appendSlice(g_alloc, compressed) catch return null;
            } else {
                node.block_sizes.append(g_alloc, @as(u32, @intCast(block_size)) | 0x0100_0000) catch return null;
                data_section.appendSlice(g_alloc, chunk) catch return null;
            }
            pos += block_size;
        }
    }
    const FragEntry = struct { start_block: u64, size_field: u32 };
    var frag_entries: std.ArrayList(FragEntry) = .empty;
    {
        var frag_plain: std.ArrayList(u8) = .empty;
        for (nodes.items) |*node| {
            if (node.dir) continue;
            const full_len = (node.data.len / block_size) * block_size;
            const tail = node.data[full_len..];
            if (tail.len == 0) continue;
            if (frag_plain.items.len + tail.len > block_size) {
                const start_block = data_base + data_section.items.len;
                if (start_block > std.math.maxInt(u32)) return null;
                while (frag_plain.items.len < block_size) frag_plain.append(g_alloc, 0) catch return null;
                if (zlibData(frag_plain.items)) |compressed| {
                    any_frag_compressed = true;
                    frag_entries.append(g_alloc, .{ .start_block = start_block, .size_field = @intCast(compressed.len) }) catch return null;
                    data_section.appendSlice(g_alloc, compressed) catch return null;
                } else {
                    frag_entries.append(g_alloc, .{ .start_block = start_block, .size_field = @as(u32, @intCast(block_size)) | 0x0100_0000 }) catch return null;
                    data_section.appendSlice(g_alloc, frag_plain.items) catch return null;
                }
                frag_plain = .empty;
            }
            node.frag_index = @intCast(frag_entries.items.len);
            node.frag_offset = @intCast(frag_plain.items.len);
            frag_plain.appendSlice(g_alloc, tail) catch return null;
        }
        if (frag_plain.items.len > 0) {
            const start_block = data_base + data_section.items.len;
            if (start_block > std.math.maxInt(u32)) return null;
            while (frag_plain.items.len < block_size) frag_plain.append(g_alloc, 0) catch return null;
            if (zlibData(frag_plain.items)) |compressed| {
                any_frag_compressed = true;
                frag_entries.append(g_alloc, .{ .start_block = start_block, .size_field = @intCast(compressed.len) }) catch return null;
                data_section.appendSlice(g_alloc, compressed) catch return null;
            } else {
                frag_entries.append(g_alloc, .{ .start_block = start_block, .size_field = @as(u32, @intCast(block_size)) | 0x0100_0000 }) catch return null;
                data_section.appendSlice(g_alloc, frag_plain.items) catch return null;
            }
        }
    }
    if (frag_entries.items.len > std.math.maxInt(u32)) return null;
    const inode_table_start = data_base + data_section.items.len;
    // Layout iteration with compressed metadata: directory
    // listings reference inode metadata blocks, inode entries
    // reference directory metadata blocks, and compression makes
    // both block maps depend on the stream contents. Iterate
    // until streams, plans and extended flags are all stable and
    // no stored-stride fallback reference remains. If compressed
    // layout does not converge, retry stored; the flag then says
    // so. Extended is sticky within an attempt.
    const mtime_s: u32 = @intCast(@min(@max(0, @divTrunc(epochMs(), 1000)), std.math.maxInt(u32)));
    var compress_meta = true;
    var inode_plan: ?[]SquashMetaBlock = null;
    var dir_plan: ?[]SquashMetaBlock = null;
    var dir_stream: std.ArrayList(u8) = .empty;
    var inode_stream: std.ArrayList(u8) = .empty;
    var layout_stable = false;
    attempt: while (true) {
        var prev_dir_stream: []const u8 = "";
        var prev_inode_stream: []const u8 = "";
        var prev_extended: []bool = &.{};
        var seen_states: std.ArrayList(u64) = .empty;
        var layout_round: usize = 0;
        while (layout_round < 16) : (layout_round += 1) {
            var fallback_used = false;
            var inode_off: usize = 0;
            for (nodes.items) |*node| {
                node.inode_stream_off = inode_off;
                if (node.dir) {
                    inode_off += if (node.extended) blk: {
                        var size: usize = 40;
                        for (node.dir_groups.items) |group| size += 12 + group.first_name.len;
                        break :blk size;
                    } else 32;
                } else {
                    inode_off += (if (node.xattrs.len > 0) @as(usize, 56) else 32) +
                        4 * node.block_sizes.items.len;
                }
            }
            dir_stream = .empty;
            for (nodes.items) |*node| {
                if (!node.dir) continue;
                node.dir_stream_off = dir_stream.items.len;
                node.dir_groups = .empty;
                const start_len = dir_stream.items.len;
                var child_at: usize = 0;
                while (child_at < node.children.items.len) {
                    const first = nodes.items[node.children.items[child_at]];
                    const first_ref = squashRefFromPlan(inode_plan, first.inode_stream_off, &fallback_used);
                    const first_block = first_ref >> 16;
                    var group_end = child_at;
                    while (group_end < node.children.items.len and group_end - child_at < 256) {
                        const child = nodes.items[node.children.items[group_end]];
                        const child_ref = squashRefFromPlan(inode_plan, child.inode_stream_off, &fallback_used);
                        if ((child_ref >> 16) != first_block) break;
                        const delta = @as(i64, child.inode_number) - @as(i64, first.inode_number);
                        if (delta < -32768 or delta > 32767) break;
                        group_end += 1;
                    }
                    node.dir_groups.append(g_alloc, .{
                        .listing_off = dir_stream.items.len - start_len,
                        .first_name = first.name,
                    }) catch return null;
                    if (first_block > std.math.maxInt(u32)) return null;
                    if (!putLe(u32, &dir_stream, @intCast(group_end - child_at - 1))) return null;
                    if (!putLe(u32, &dir_stream, @intCast(first_block))) return null;
                    if (!putLe(u32, &dir_stream, first.inode_number)) return null;
                    for (node.children.items[child_at..group_end]) |child_idx| {
                        const child = nodes.items[child_idx];
                        const child_ref = squashRefFromPlan(inode_plan, child.inode_stream_off, &fallback_used);
                        if (!putLe(u16, &dir_stream, @intCast(child_ref & 0xFFFF))) return null;
                        if (!putLe(i16, &dir_stream, @intCast(@as(i64, child.inode_number) - @as(i64, first.inode_number)))) return null;
                        if (!putLe(u16, &dir_stream, if (child.dir) 1 else 2)) return null;
                        if (!putLe(u16, &dir_stream, @intCast(child.name.len - 1))) return null;
                        dir_stream.appendSlice(g_alloc, child.name) catch return null;
                    }
                    child_at = group_end;
                }
                node.dir_listing_len = dir_stream.items.len - start_len;
                if (node.dir_listing_len + 3 > 0xFFFF) node.extended = true;
            }
            const dir_plan_new = squashMetaPlan(dir_stream.items, compress_meta) orelse return null;
            inode_stream = .empty;
            for (nodes.items) |*node| {
                if (node.inode_stream_off != inode_stream.items.len) {
                    // Inode sizes changed under us (extended flag
                    // or group count): this round's offsets are
                    // stale, but the streams still feed the next
                    // round's plans. Pad/truncate is not an
                    // option; rebuild offsets next round by
                    // marking the round unstable.
                    fallback_used = true;
                    while (inode_stream.items.len < node.inode_stream_off) {
                        inode_stream.append(g_alloc, 0) catch return null;
                    }
                    if (inode_stream.items.len > node.inode_stream_off) {
                        inode_stream.items.len = node.inode_stream_off;
                    }
                }
                const inode_type: u16 = if (node.dir)
                    (if (node.extended) 8 else 1)
                else if (node.xattrs.len > 0)
                    9
                else
                    2;
                if (!putLe(u16, &inode_stream, inode_type)) return null;
                if (!putLe(u16, &inode_stream, @intCast(node.mode))) return null;
                if (!putLe(u16, &inode_stream, 0)) return null;
                if (!putLe(u16, &inode_stream, 0)) return null;
                if (!putLe(u32, &inode_stream, mtime_s)) return null;
                if (!putLe(u32, &inode_stream, node.inode_number)) return null;
                if (node.dir) {
                    var subdirs: u32 = 0;
                    for (node.children.items) |child| if (nodes.items[child].dir) { subdirs += 1; };
                    const dir_ref = squashRefFromPlan(dir_plan_new, if (node.dir_listing_len == 0) 0 else node.dir_stream_off, &fallback_used);
                    const parent_number = if (node.parent) |pi| nodes.items[pi].inode_number else 0;
                    if (node.extended) {
                        if (node.dir_groups.items.len > 0xFFFF) return null;
                        if (!putLe(u32, &inode_stream, 2 + subdirs)) return null;
                        if (!putLe(u32, &inode_stream, @intCast(node.dir_listing_len + 3))) return null;
                        if (!putLe(u32, &inode_stream, @intCast(dir_ref >> 16))) return null;
                        if (!putLe(u32, &inode_stream, parent_number)) return null;
                        if (!putLe(u16, &inode_stream, @intCast(node.dir_groups.items.len))) return null;
                        if (!putLe(u16, &inode_stream, @intCast(dir_ref & 0xFFFF))) return null;
                        if (!putLe(u32, &inode_stream, node.xattr_index)) return null;
                        for (node.dir_groups.items) |group| {
                            if (!putLe(u32, &inode_stream, @intCast(group.listing_off))) return null;
                            const group_ref = squashRefFromPlan(dir_plan_new, node.dir_stream_off + group.listing_off, &fallback_used);
                            if (!putLe(u32, &inode_stream, @intCast(group_ref >> 16))) return null;
                            if (!putLe(u32, &inode_stream, @intCast(group.first_name.len - 1))) return null;
                            inode_stream.appendSlice(g_alloc, group.first_name) catch return null;
                        }
                    } else {
                        if (!putLe(u32, &inode_stream, @intCast(dir_ref >> 16))) return null;
                        if (!putLe(u32, &inode_stream, 2 + subdirs)) return null;
                        if (!putLe(u16, &inode_stream, @intCast(node.dir_listing_len + 3))) return null;
                        if (!putLe(u16, &inode_stream, @intCast(dir_ref & 0xFFFF))) return null;
                        if (!putLe(u32, &inode_stream, parent_number)) return null;
                    }
                } else if (node.xattrs.len > 0) {
                    if (!putLe(u64, &inode_stream, node.data_start)) return null;
                    if (!putLe(u64, &inode_stream, node.data.len)) return null;
                    if (!putLe(u64, &inode_stream, 0)) return null; // sparse
                    if (!putLe(u32, &inode_stream, 1)) return null; // nlink
                    if (!putLe(u32, &inode_stream, node.frag_index)) return null;
                    if (!putLe(u32, &inode_stream, node.frag_offset)) return null;
                    if (!putLe(u32, &inode_stream, node.xattr_index)) return null;
                    for (node.block_sizes.items) |bs| {
                        if (!putLe(u32, &inode_stream, bs)) return null;
                    }
                } else {
                    if (!putLe(u32, &inode_stream, @intCast(node.data_start))) return null;
                    if (!putLe(u32, &inode_stream, node.frag_index)) return null;
                    if (!putLe(u32, &inode_stream, node.frag_offset)) return null;
                    if (!putLe(u32, &inode_stream, @intCast(node.data.len))) return null;
                    for (node.block_sizes.items) |bs| {
                        if (!putLe(u32, &inode_stream, bs)) return null;
                    }
                }
            }
            const inode_plan_new = squashMetaPlan(inode_stream.items, compress_meta) orelse return null;
            var extended_same = prev_extended.len == nodes.items.len;
            if (extended_same) {
                for (nodes.items, prev_extended) |node, was| {
                    if (node.extended != was) extended_same = false;
                }
            }
            const plans_same = inode_plan != null and dir_plan != null and
                squashMetaPlansEqual(inode_plan.?, inode_plan_new) and
                squashMetaPlansEqual(dir_plan.?, dir_plan_new);
            if (!fallback_used and extended_same and plans_same and layout_round > 0 and
                std.mem.eql(u8, dir_stream.items, prev_dir_stream) and
                std.mem.eql(u8, inode_stream.items, prev_inode_stream))
            {
                inode_plan = inode_plan_new;
                dir_plan = dir_plan_new;
                layout_stable = true;
                break :attempt;
            }
            {
                var hasher = std.hash.Wyhash.init(0);
                hasher.update(dir_stream.items);
                hasher.update(inode_stream.items);
                const state_hash = hasher.final();
                const repeated = for (seen_states.items) |seen| {
                    if (seen == state_hash) break true;
                } else false;
                const immediate = seen_states.items.len > 0 and
                    seen_states.items[seen_states.items.len - 1] == state_hash;
                if (repeated and !immediate) {
                    // A non-consecutive repeat cycles forever;
                    // fall through to the stored attempt. An
                    // immediate repeat is the convergence
                    // candidate the stable check judges next round.
                    break;
                }
                if (!immediate) {
                    seen_states.append(g_alloc, state_hash) catch return null;
                }
            }
            prev_dir_stream = g_alloc.dupe(u8, dir_stream.items) catch return null;
            prev_inode_stream = g_alloc.dupe(u8, inode_stream.items) catch return null;
            prev_extended = g_alloc.alloc(bool, nodes.items.len) catch return null;
            for (nodes.items, 0..) |node, ni| prev_extended[ni] = node.extended;
            inode_plan = inode_plan_new;
            dir_plan = dir_plan_new;
        }
        if (compress_meta) {
            compress_meta = false;
            inode_plan = null;
            dir_plan = null;
            for (nodes.items) |*node| {
                node.extended = node.dir and node.xattrs.len > 0;
                node.dir_groups = .empty;
            }
            continue :attempt;
        }
        return null;
    }
    if (!layout_stable) return null;
    const inode_meta = squashMetaEmit(inode_stream.items, inode_plan.?) orelse return null;
    const dir_meta = squashMetaEmit(dir_stream.items, dir_plan.?) orelse return null;
    const directory_table_start = inode_table_start + inode_meta.len;
    const fragment_table_start = directory_table_start + dir_meta.len;
    // Fragment table: u64 pointers to metadata blocks of 16-byte
    // entries. No fragments: the table start aliases the id table
    // and the no_fragments flag is set, as before.
    var frag_table: std.ArrayList(u8) = .empty;
    var frag_meta_compressed = false;
    if (frag_entries.items.len > 0) {
        var frag_stream: std.ArrayList(u8) = .empty;
        for (frag_entries.items) |entry| {
            if (!putLe(u64, &frag_stream, entry.start_block)) return null;
            if (!putLe(u32, &frag_stream, entry.size_field)) return null;
            if (!putLe(u32, &frag_stream, 0)) return null;
        }
        const frag_plan = squashMetaPlan(frag_stream.items, compress_meta) orelse return null;
        frag_meta_compressed = squashMetaPlanAnyCompressed(frag_plan);
        const frag_meta = squashMetaEmit(frag_stream.items, frag_plan) orelse return null;
        const meta_base = fragment_table_start + 8 * frag_plan.len;
        for (frag_plan) |block| {
            if (!putLe(u64, &frag_table, meta_base + block.block_off)) return null;
        }
        frag_table.appendSlice(g_alloc, frag_meta) catch return null;
    }
    const id_table_start = fragment_table_start + frag_table.items.len;
    const id_meta = squashMeta(&[_]u8{ 0, 0, 0, 0 }) orelse return null;
    // Xattr table after the id table: key/value metadata, then
    // the id header + pointer array + id metadata. Inline values
    // only; identical sets share one id (assigned above).
    var xattr_section: std.ArrayList(u8) = .empty;
    var xattr_meta_compressed = false;
    const xattr_kv_start = id_table_start + 8 + id_meta.len;
    var xattr_table_start: u64 = 0xFFFF_FFFF_FFFF_FFFF;
    if (xattr_sets.items.len > 0) {
        var kv_stream: std.ArrayList(u8) = .empty;
        const IdEntry = struct { stream_off: usize, count: u32, size: u32 };
        var id_entries: std.ArrayList(IdEntry) = .empty;
        for (xattr_sets.items) |set| {
            const set_start = kv_stream.items.len;
            for (set) |xa| {
                const prefixes = [_][]const u8{ "user.", "trusted.", "security." };
                var prefix_id: u16 = 0;
                var suffix: []const u8 = xa.name;
                for (prefixes, 0..) |prefix, pi| {
                    if (std.mem.startsWith(u8, xa.name, prefix)) {
                        prefix_id = @intCast(pi);
                        suffix = xa.name[prefix.len..];
                    }
                }
                if (!putLe(u16, &kv_stream, prefix_id)) return null;
                if (!putLe(u16, &kv_stream, @intCast(suffix.len))) return null;
                kv_stream.appendSlice(g_alloc, suffix) catch return null;
                if (!putLe(u32, &kv_stream, @intCast(xa.value.len))) return null;
                kv_stream.appendSlice(g_alloc, xa.value) catch return null;
            }
            id_entries.append(g_alloc, .{
                .stream_off = set_start,
                .count = @intCast(set.len),
                .size = @intCast(kv_stream.items.len - set_start),
            }) catch return null;
        }
        const kv_plan = squashMetaPlan(kv_stream.items, compress_meta) orelse return null;
        const kv_meta = squashMetaEmit(kv_stream.items, kv_plan) orelse return null;
        xattr_section.appendSlice(g_alloc, kv_meta) catch return null;
        xattr_table_start = xattr_kv_start + kv_meta.len;
        var id_stream: std.ArrayList(u8) = .empty;
        for (id_entries.items) |entry| {
            const ref = squashMetaPlanRef(kv_plan, entry.stream_off) orelse return null;
            if (!putLe(u64, &id_stream, ref)) return null;
            if (!putLe(u32, &id_stream, entry.count)) return null;
            if (!putLe(u32, &id_stream, entry.size)) return null;
        }
        const id_plan = squashMetaPlan(id_stream.items, compress_meta) orelse return null;
        const id_table_meta = squashMetaEmit(id_stream.items, id_plan) orelse return null;
        xattr_meta_compressed = squashMetaPlanAnyCompressed(kv_plan) or
            squashMetaPlanAnyCompressed(id_plan);
        if (!putLe(u64, &xattr_section, xattr_kv_start)) return null;
        if (!putLe(u32, &xattr_section, @intCast(id_entries.items.len))) return null;
        if (!putLe(u32, &xattr_section, 0)) return null;
        const ptr_base = xattr_table_start + 16 + 8 * id_plan.len;
        for (id_plan) |block| {
            if (!putLe(u64, &xattr_section, ptr_base + block.block_off)) return null;
        }
        xattr_section.appendSlice(g_alloc, id_table_meta) catch return null;
    }
    const bytes_used = xattr_kv_start + xattr_section.items.len;
    if (bytes_used > std.math.maxInt(u32)) return null;
    var out: std.ArrayList(u8) = .empty;
    out.appendNTimes(g_alloc, 0, 96) catch return null;
    const sb = out.items[0..96];
    std.mem.writeInt(u32, sb[0..4], 0x73717368, .little);
    std.mem.writeInt(u32, sb[4..8], @intCast(nodes.items.len), .little);
    std.mem.writeInt(u32, sb[8..12], mtime_s, .little);
    std.mem.writeInt(u32, sb[12..16], @intCast(block_size), .little);
    std.mem.writeInt(u32, sb[16..20], @intCast(frag_entries.items.len), .little);
    std.mem.writeInt(u16, sb[20..22], 1, .little);
    std.mem.writeInt(u16, sb[22..24], 17, .little);
    var sb_flags: u16 = squash_flag_uncompressed_ids;
    if (!squashMetaPlanAnyCompressed(inode_plan.?) and !squashMetaPlanAnyCompressed(dir_plan.?)) {
        sb_flags |= squash_flag_uncompressed_inodes;
    }
    if (!any_data_compressed) sb_flags |= squash_flag_uncompressed_data;
    if (frag_entries.items.len == 0) {
        sb_flags |= squash_flag_no_fragments;
    } else if (!any_frag_compressed and !frag_meta_compressed) {
        sb_flags |= squash_flag_uncompressed_fragments;
    }
    if (xattr_sets.items.len == 0) {
        sb_flags |= squash_flag_no_xattrs;
    } else if (!xattr_meta_compressed) {
        sb_flags |= squash_flag_uncompressed_xattrs;
    }
    std.mem.writeInt(u16, sb[24..26], sb_flags, .little);
    std.mem.writeInt(u16, sb[26..28], 1, .little);
    std.mem.writeInt(u16, sb[28..30], 4, .little);
    std.mem.writeInt(u16, sb[30..32], 0, .little);
    const root_ref = squashMetaPlanRef(inode_plan.?, nodes.items[0].inode_stream_off) orelse return null;
    std.mem.writeInt(u64, sb[32..40], root_ref, .little);
    std.mem.writeInt(u64, sb[40..48], bytes_used, .little);
    std.mem.writeInt(u64, sb[48..56], id_table_start, .little);
    std.mem.writeInt(u64, sb[56..64], xattr_table_start, .little);
    std.mem.writeInt(u64, sb[64..72], inode_table_start, .little);
    std.mem.writeInt(u64, sb[72..80], directory_table_start, .little);
    std.mem.writeInt(u64, sb[80..88], fragment_table_start, .little);
    std.mem.writeInt(u64, sb[88..96], 0xFFFF_FFFF_FFFF_FFFF, .little);
    out.appendSlice(g_alloc, data_section.items) catch return null;
    out.appendSlice(g_alloc, inode_meta) catch return null;
    out.appendSlice(g_alloc, dir_meta) catch return null;
    out.appendSlice(g_alloc, frag_table.items) catch return null;
    var id_ptr: [8]u8 = undefined;
    std.mem.writeInt(u64, &id_ptr, id_table_start + 8, .little);
    out.appendSlice(g_alloc, &id_ptr) catch return null;
    out.appendSlice(g_alloc, id_meta) catch return null;
    out.appendSlice(g_alloc, xattr_section.items) catch return null;
    while (out.items.len % 4096 != 0) out.append(g_alloc, 0) catch return null;
    if (!verifySquashfs(out.items, entries)) return null;
    return out.items;
}

// Read `out_len` metadata bytes starting at (block_rel, within)
// inside one table. Blocks may be stored (0x8000 bit) or zlib
// compressed; a compressed block must inflate to at most 8192
// bytes, and exactly 8192 when more output follows. Reads never
// cross the table end, so a crafted offset cannot borrow bytes
// from the next table.
fn squashReadMeta(image: []const u8, table_start: u64, table_end: u64, block_rel: u64, within: usize, out_len: usize) ?[]u8 {
    if (within >= 8192 or out_len > 16 * 1024 * 1024) return null;
    if (table_start > table_end or table_end > image.len) return null;
    if (block_rel > table_end - table_start) return null;
    var result: std.ArrayList(u8) = .empty;
    var block_at = table_start + block_rel;
    var skip = within;
    while (result.items.len < out_len) {
        if (block_at + 2 > table_end) return null;
        const hdr = std.mem.readInt(u16, image[@intCast(block_at)..][0..2], .little);
        const stored_len: usize = hdr & 0x7FFF;
        if (stored_len > 8192 + 64) return null;
        // A zero-length stored block is the empty-table marker
        // squashMeta emits; it carries no readable bytes, so the
        // skip check below still rejects any read from it.
        if (block_at + 2 + stored_len > table_end) return null;
        const stored = image[@intCast(block_at + 2) .. @intCast(block_at + 2 + stored_len)];
        var block: []const u8 = undefined;
        if (hdr & 0x8000 != 0) {
            if (stored_len > 8192) return null;
            if (stored_len == 0) return null;
            block = stored;
        } else {
            const back = zlibInflateChecked(stored, 8192) orelse return null;
            block = back;
        }
        if (skip >= block.len) return null;
        const take = @min(block.len - skip, out_len - result.items.len);
        result.appendSlice(g_alloc, block[skip .. skip + take]) catch return null;
        if (result.items.len < out_len and block.len != 8192) return null;
        skip = 0;
        block_at += 2 + stored_len;
    }
    return result.items;
}

// Stream offset of (block_rel, within): plain bytes in blocks
// before block_rel, plus within. Inverse of squashMetaBlockAt.
fn squashMetaStreamOffset(image: []const u8, table_start: u64, table_end: u64, block_rel: u64, within: usize) ?usize {
    if (table_start > table_end or table_end > image.len) return null;
    if (within >= 8192) return null;
    var block_at = table_start;
    var covered: usize = 0;
    while (block_at - table_start < block_rel) {
        if (block_at + 2 > table_end) return null;
        const hdr = std.mem.readInt(u16, image[@intCast(block_at)..][0..2], .little);
        const stored_len: usize = hdr & 0x7FFF;
        if (stored_len > 8192 + 64 or block_at + 2 + stored_len > table_end) return null;
        const plain_len: usize = if (hdr & 0x8000 != 0) stored_len else blk: {
            const stored = image[@intCast(block_at + 2) .. @intCast(block_at + 2 + stored_len)];
            const back = zlibInflateChecked(stored, 8192) orelse return null;
            break :blk back.len;
        };
        if (plain_len != 8192) return null;
        covered += plain_len;
        block_at += 2 + stored_len;
    }
    if (block_at - table_start != block_rel) return null;
    return covered + within;
}

// Physical block offset (relative to table start) of the
// metadata block holding stream byte `stream_off`, walking
// stored/compressed blocks. This is the compressed-metadata
// mapping; the old (stream_off/8192)*8194 stride is only its
// stored-only special case.
fn squashMetaBlockAt(image: []const u8, table_start: u64, table_end: u64, stream_off: usize) ?u64 {
    if (table_start > table_end or table_end > image.len) return null;
    var block_at = table_start;
    var covered: usize = 0;
    while (true) {
        if (block_at + 2 > table_end) return null;
        const hdr = std.mem.readInt(u16, image[@intCast(block_at)..][0..2], .little);
        const stored_len: usize = hdr & 0x7FFF;
        if (stored_len > 8192 + 64) return null;
        if (block_at + 2 + stored_len > table_end) return null;
        const plain_len: usize = if (hdr & 0x8000 != 0) stored_len else blk: {
            const stored = image[@intCast(block_at + 2) .. @intCast(block_at + 2 + stored_len)];
            const back = zlibInflateChecked(stored, 8192) orelse return null;
            break :blk back.len;
        };
        if (plain_len == 0) return null;
        if (stream_off < covered + plain_len) return block_at - table_start;
        covered += plain_len;
        block_at += 2 + stored_len;
    }
}

const SquashMetaExact = struct {
    any_compressed: bool,
    total_plain: usize,
    boundaries: []u64,
};

// Exact metadata walk: blocks fill [start,end) with no trailing
// bytes, every plain block is 8192 except a short final block
// (or the sole zero-length empty-stream marker), compressed
// blocks inflate with a matching Adler. This is what makes the
// uncompressed_* flags checkable in both directions.
fn squashMetaExact(image: []const u8, start: u64, end: u64) ?SquashMetaExact {
    if (start > end or end > image.len or start == end) return null;
    var boundaries: std.ArrayList(u64) = .empty;
    var at = start;
    var total_plain: usize = 0;
    var any_compressed = false;
    while (at < end) {
        if (at + 2 > end) return null;
        boundaries.append(g_alloc, at) catch return null;
        const hdr = std.mem.readInt(u16, image[@intCast(at)..][0..2], .little);
        const stored_len: usize = hdr & 0x7FFF;
        if (at + 2 + stored_len > end) return null;
        const is_last = at + 2 + stored_len == end;
        const plain_len: usize = if (hdr & 0x8000 != 0) blk: {
            if (stored_len > 8192) return null;
            break :blk stored_len;
        } else blk: {
            any_compressed = true;
            const stored = image[@intCast(at + 2) .. @intCast(at + 2 + stored_len)];
            const back = zlibInflateChecked(stored, 8192) orelse return null;
            break :blk back.len;
        };
        if (plain_len == 0) {
            // Only the empty stream: one zero block, whole range.
            if (!(start + 2 == end and hdr == 0x8000)) return null;
        } else if (!is_last and plain_len != 8192) return null;
        // The writer only compresses when the block shrinks; a
        // compressed block at or past its plain size is crafted.
        if (hdr & 0x8000 == 0 and stored_len >= plain_len) return null;
        total_plain += plain_len;
        at += 2 + stored_len;
    }
    if (at != end) return null;
    return .{ .any_compressed = any_compressed, .total_plain = total_plain, .boundaries = boundaries.items };
}

const SquashXattrTable = struct {
    kv_start: u64,
    sets: [][]const Xattr,
    any_compressed: bool,
};

// Parse the xattr table exactly as the writer emits it: kv
// metadata in [kv_start, xattr_table), header + pointer array +
// id metadata in [xattr_table, bytes_used), inline values only,
// sets tiling the kv stream in id order with no gaps, names
// sorted and unique inside each set.
fn squashParseXattrTable(image: []const u8, xattr_table: u64, region_start: u64, bytes_used: u64) ?SquashXattrTable {
    if (bytes_used > image.len or xattr_table < region_start or
        xattr_table > bytes_used or bytes_used - xattr_table < 16) return null;
    const kv_start = std.mem.readInt(u64, image[@intCast(xattr_table)..][0..8], .little);
    const ids = std.mem.readInt(u32, image[@intCast(xattr_table + 8)..][0..4], .little);
    const unused = std.mem.readInt(u32, image[@intCast(xattr_table + 12)..][0..4], .little);
    if (unused != 0 or ids == 0 or ids > 1024 * 1024) return null;
    if (kv_start < region_start or kv_start >= xattr_table) return null;
    const kv_exact = squashMetaExact(image, kv_start, xattr_table) orelse return null;
    const nptr = (@as(u64, ids) + 511) / 512;
    if (8 * nptr > bytes_used - xattr_table - 16) return null;
    const first_ptr = std.mem.readInt(u64, image[@intCast(xattr_table + 16)..][0..8], .little);
    if (first_ptr != xattr_table + 16 + 8 * nptr) return null;
    const id_exact = squashMetaExact(image, first_ptr, bytes_used) orelse return null;
    if (id_exact.total_plain != @as(usize, ids) * 16) return null;
    for (0..@intCast(nptr)) |pi| {
        const ptr = std.mem.readInt(u64, image[@intCast(xattr_table + 16 + 8 * pi)..][0..8], .little);
        var covered: usize = 0;
        var want_ptr: u64 = 0;
        for (id_exact.boundaries) |boundary| {
            if (covered == pi * 8192) {
                want_ptr = boundary;
                break;
            }
            covered += 8192;
        }
        if (want_ptr == 0 or ptr != want_ptr) return null;
    }
    const id_stream = squashReadMeta(image, first_ptr, bytes_used, 0, 0, @as(usize, ids) * 16) orelse return null;
    var sets: std.ArrayList([]const Xattr) = .empty;
    var kv_cursor: usize = 0;
    for (0..ids) |idi| {
        const entry_bytes = id_stream[idi * 16 .. idi * 16 + 16];
        const ref = std.mem.readInt(u64, entry_bytes[0..8], .little);
        const count = std.mem.readInt(u32, entry_bytes[8..12], .little);
        const size = std.mem.readInt(u32, entry_bytes[12..16], .little);
        if (count == 0 or count > 1024 or size == 0) return null;
        const stream_off = squashMetaStreamOffset(image, kv_start, xattr_table, ref >> 16, @intCast(ref & 0xFFFF)) orelse return null;
        if (stream_off != kv_cursor) return null;
        if (kv_cursor + size > kv_exact.total_plain) return null;
        const kv = squashReadMeta(image, kv_start, xattr_table, ref >> 16, @intCast(ref & 0xFFFF), size) orelse return null;
        var set: std.ArrayList(Xattr) = .empty;
        var at: usize = 0;
        var prev_name: []const u8 = "";
        for (0..count) |_| {
            if (at + 4 > kv.len) return null;
            const type_id = std.mem.readInt(u16, kv[at..][0..2], .little);
            const name_size: usize = std.mem.readInt(u16, kv[at + 2 ..][0..2], .little);
            at += 4;
            // Inline values only: the out-of-line flag (0x0100)
            // and unknown prefixes are refused, not followed.
            if (type_id > 2 or name_size == 0) return null;
            if (at + name_size + 4 > kv.len) return null;
            const suffix = kv[at .. at + name_size];
            at += name_size;
            const vsize: usize = std.mem.readInt(u32, kv[at..][0..4], .little);
            at += 4;
            if (vsize > 1024 * 1024 or at + vsize > kv.len) return null;
            const prefixes = [_][]const u8{ "user.", "trusted.", "security." };
            const full_name = std.fmt.allocPrint(g_alloc, "{s}{s}", .{ prefixes[type_id], suffix }) catch return null;
            if (full_name.len > 255) return null;
            for (full_name) |ch| {
                if (ch < 0x21 or ch == 0x7f or ch == '/' or ch == '=' or ch == '\\') return null;
            }
            if (suffix[0] == '.' or suffix[suffix.len - 1] == '.' or
                std.mem.indexOf(u8, suffix, "..") != null) return null;
            if (prev_name.len > 0 and std.mem.order(u8, prev_name, full_name) != .lt) return null;
            prev_name = full_name;
            set.append(g_alloc, .{
                .name = full_name,
                .value = g_alloc.dupe(u8, kv[at .. at + vsize]) catch return null,
            }) catch return null;
            at += vsize;
        }
        if (at != kv.len) return null;
        sets.append(g_alloc, set.items) catch return null;
        kv_cursor += size;
    }
    if (kv_cursor != kv_exact.total_plain) return null;
    // Identical sets share one id in the writer; duplicates here
    // mean the table was not produced by it.
    var seen_set_keys = std.StringHashMap(void).init(g_alloc);
    for (sets.items) |set| {
        if (canonicalXattrs(set) == null) return null;
        const key = xattrSetKey(set) orelse return null;
        if (seen_set_keys.contains(key)) return null;
        seen_set_keys.put(key, {}) catch return null;
    }
    return .{
        .kv_start = kv_start,
        .sets = sets.items,
        .any_compressed = kv_exact.any_compressed or id_exact.any_compressed,
    };
}

const SquashVerifyCtx = struct {
    image: []const u8,
    inode_table: u64,
    inode_table_end: u64,
    dir_table: u64,
    dir_table_end: u64,
    entries: []const TarEntry,
    seen: *std.StringHashMap(void),
    seen_refs: *std.AutoHashMap(u64, void),
    expected_dirs: *std.StringHashMap(void),
    expected_files: *std.StringHashMap([]const u8),
    expected_modes: *std.StringHashMap(u32),
    expected_xattrs: *std.StringHashMap([]const Xattr),
    xattr_sets: []const []const Xattr = &.{},
    xattr_used: *std.ArrayList(bool),
    inode_extents: *std.ArrayList([2]usize),
    listing_extents: *std.ArrayList([2]usize),
    seen_inode_numbers: *std.AutoHashMap(u32, void),
    any_data_compressed: *bool,
    mtime_s: u32,
    data_intervals: *std.ArrayList([2]usize),
    frag_plains: []const []const u8 = &.{},
    frag_used: *std.ArrayList([3]usize),
    seen_inode_offsets: *std.AutoHashMap(usize, void),
    seen_listing_offsets: *std.AutoHashMap(usize, void),
};

fn verifySquashfs(image: []const u8, entries: []const TarEntry) bool {
    if (image.len < 96 or image.len % 4096 != 0) return false;
    if (std.mem.readInt(u32, image[0..4], .little) != 0x73717368) return false;
    if (std.mem.readInt(u16, image[20..22], .little) != 1) return false; // gzip
    if (std.mem.readInt(u16, image[22..24], .little) != 17) return false; // block log
    const sb_flags = std.mem.readInt(u16, image[24..26], .little);
    // Only the flags this writer/verifier pair understands; data
    // blocks are deflated per-block, metadata may be either.
    const known_flags = squash_flag_uncompressed_inodes | squash_flag_uncompressed_data |
        squash_flag_no_fragments | squash_flag_no_xattrs | squash_flag_uncompressed_ids |
        squash_flag_uncompressed_fragments | squash_flag_uncompressed_xattrs;
    if (sb_flags & ~known_flags != 0) return false;
    if (sb_flags & squash_flag_uncompressed_ids == 0) return false;
    if (sb_flags & squash_flag_uncompressed_xattrs != 0 and sb_flags & squash_flag_no_xattrs != 0) return false;
    if (std.mem.readInt(u16, image[26..28], .little) != 1) return false; // one id
    if (std.mem.readInt(u16, image[28..30], .little) != 4) return false;
    if (std.mem.readInt(u16, image[30..32], .little) != 0) return false;
    if (std.mem.readInt(u32, image[12..16], .little) != 131072) return false;
    const frag_count = std.mem.readInt(u32, image[16..20], .little);
    if ((frag_count == 0) != (sb_flags & squash_flag_no_fragments != 0)) return false;
    if (frag_count > 1024 * 1024) return false;
    const bytes_used = std.mem.readInt(u64, image[40..48], .little);
    // The writer refuses images past u32; the verifier must too,
    // before any table offset arithmetic can overflow.
    if (bytes_used > image.len or bytes_used < 96 or
        bytes_used > std.math.maxInt(u32)) return false;
    for (image[@intCast(bytes_used)..]) |b| if (b != 0) return false;
    const id_table = std.mem.readInt(u64, image[48..56], .little);
    const xattr_table = std.mem.readInt(u64, image[56..64], .little);
    const inode_table = std.mem.readInt(u64, image[64..72], .little);
    const dir_table = std.mem.readInt(u64, image[72..80], .little);
    const fragment_table = std.mem.readInt(u64, image[80..88], .little);
    if (!(96 <= inode_table and inode_table <= dir_table and dir_table <= fragment_table and fragment_table <= id_table and id_table <= bytes_used and bytes_used - id_table >= 8)) return false;
    if (xattr_table != 0xFFFF_FFFF_FFFF_FFFF and xattr_table > bytes_used) return false;
    if ((frag_count == 0) != (fragment_table == id_table)) return false;
    if (std.mem.readInt(u64, image[88..96], .little) != 0xFFFF_FFFF_FFFF_FFFF) return false;
    // Xattr table present exactly when no_xattrs is clear; the
    // absent form is the -1 pointer with the flag set, and the
    // uncompressed_xattrs flag must agree with the metadata.
    const has_xattrs = xattr_table != 0xFFFF_FFFF_FFFF_FFFF;
    if (has_xattrs == (sb_flags & squash_flag_no_xattrs != 0)) return false;
    if (!has_xattrs and sb_flags & squash_flag_uncompressed_xattrs != 0) return false;
    var xattr_parsed: ?SquashXattrTable = null;
    if (has_xattrs) {
        xattr_parsed = squashParseXattrTable(image, xattr_table, id_table + 8 + 6, bytes_used) orelse return false;
        if ((sb_flags & squash_flag_uncompressed_xattrs != 0) == xattr_parsed.?.any_compressed) return false;
    }
    const id_end = if (xattr_parsed) |xp| xp.kv_start else bytes_used;
    // ID table: one pointer to a metadata block holding id 0.
    const id_ptr = std.mem.readInt(u64, image[@intCast(id_table)..][0..8], .little);
    if (id_ptr != id_table + 8) return false;
    const id_data = squashReadMeta(image, id_ptr, id_end, 0, 0, 4) orelse return false;
    if (!std.mem.eql(u8, id_data, &[_]u8{ 0, 0, 0, 0 })) return false;
    if (id_ptr + 2 + 4 != id_end) return false;
    // Expected tree: every entry plus implicit parent directories.
    // The walk must see exactly this set, no more and no less.
    var expected_dirs = std.StringHashMap(void).init(g_alloc);
    var expected_files = std.StringHashMap([]const u8).init(g_alloc);
    var expected_modes = std.StringHashMap(u32).init(g_alloc);
    expected_modes.put("", 0o755) catch return false;
    var expected_xattrs = std.StringHashMap([]const Xattr).init(g_alloc);
    expected_xattrs.put("", &.{}) catch return false;
    var explicit_dirs = std.StringHashMap(void).init(g_alloc);
    if (entries.len == 0 or entries.len > 100_000) return false;
    for (entries) |entry| {
        if (entry.dir and entry.data.len != 0) return false;
        if (entry.name.len == 0 or entry.name[0] == '/') return false;
        if (entry.mode & ~@as(u32, 0o7777) != 0) return false;
        if (std.mem.indexOfScalar(u8, entry.name, 0) != null) return false;
        const entry_xattrs = canonicalXattrs(entry.xattrs) orelse return false;
        var parts = std.mem.splitScalar(u8, entry.name, '/');
        var prefix: std.ArrayList(u8) = .empty;
        var collected: std.ArrayList([]const u8) = .empty;
        while (parts.next()) |part| collected.append(g_alloc, part) catch return false;
        if (collected.items.len == 0 or collected.items.len > 64) return false;
        for (collected.items, 0..) |part, pi| {
            if (part.len == 0 or part.len > 255 or std.mem.eql(u8, part, ".") or std.mem.eql(u8, part, "..")) return false;
            if (prefix.items.len > 0) prefix.append(g_alloc, '/') catch return false;
            prefix.appendSlice(g_alloc, part) catch return false;
            const is_last = pi + 1 == collected.items.len;
            const key = g_alloc.dupe(u8, prefix.items) catch return false;
            if (is_last and !entry.dir) {
                if (expected_dirs.contains(key) or expected_files.contains(key)) return false;
                expected_files.put(key, entry.data) catch return false;
                expected_modes.put(key, entry.mode) catch return false;
                expected_xattrs.put(key, entry_xattrs) catch return false;
            } else {
                if (expected_files.contains(key)) return false;
                expected_dirs.put(key, {}) catch return false;
                if (is_last) {
                    // A second explicit entry for one directory
                    // must not silently overwrite its mode.
                    if (explicit_dirs.contains(key)) return false;
                    explicit_dirs.put(key, {}) catch return false;
                    expected_modes.put(key, entry.mode) catch return false;
                    expected_xattrs.put(key, entry_xattrs) catch return false;
                } else if (!expected_modes.contains(key)) {
                    expected_modes.put(key, 0o755) catch return false;
                    expected_xattrs.put(key, &.{}) catch return false;
                }
            }
        }
    }
    const inode_count = std.mem.readInt(u32, image[4..8], .little);
    if (inode_count != 1 + expected_dirs.count() + expected_files.count()) return false;
    var seen = std.StringHashMap(void).init(g_alloc);
    var seen_refs = std.AutoHashMap(u64, void).init(g_alloc);
    var seen_inode_offsets = std.AutoHashMap(usize, void).init(g_alloc);
    var seen_listing_offsets = std.AutoHashMap(usize, void).init(g_alloc);
    var data_intervals: std.ArrayList([2]usize) = .empty;
    var frag_used: std.ArrayList([3]usize) = .empty;
    // Exact metadata walks and flag equivalence in both
    // directions: uncompressed_inodes is set exactly when no
    // inode/directory metadata block is compressed.
    const inode_exact = squashMetaExact(image, inode_table, dir_table) orelse return false;
    const dir_exact = squashMetaExact(image, dir_table, fragment_table) orelse return false;
    const meta_compressed = inode_exact.any_compressed or dir_exact.any_compressed;
    if ((sb_flags & squash_flag_uncompressed_inodes != 0) == meta_compressed) return false;
    // Fragment table: pointer array, then metadata blocks of
    // 16-byte entries; pointers must be the exact block
    // boundaries at every 512-entry step.
    var frag_plains: std.ArrayList([]const u8) = .empty;
    var any_frag_compressed = false;
    if (frag_count > 0) {
        const nptr = (@as(u64, frag_count) + 511) / 512;
        if (8 * nptr > id_table - fragment_table) return false;
        const first_ptr = std.mem.readInt(u64, image[@intCast(fragment_table)..][0..8], .little);
        if (first_ptr != fragment_table + 8 * nptr) return false;
        const frag_exact = squashMetaExact(image, first_ptr, id_table) orelse return false;
        if (frag_exact.any_compressed) any_frag_compressed = true;
        if (frag_exact.total_plain != @as(usize, frag_count) * 16) return false;
        for (0..@intCast(nptr)) |pi| {
            const ptr = std.mem.readInt(u64, image[@intCast(fragment_table + 8 * pi)..][0..8], .little);
            const want_block = pi * 512;
            // Block holding entry want_block: plain offset
            // want_block*16, i.e. metadata block want_block/512
            // only when blocks are full; walk boundaries by
            // plain coverage instead.
            var covered: usize = 0;
            var want_ptr: u64 = 0;
            for (frag_exact.boundaries) |boundary| {
                if (covered == want_block * 16) {
                    want_ptr = boundary;
                    break;
                }
                covered += 8192;
            }
            if (want_ptr == 0 or ptr != want_ptr) return false;
        }
        const frag_stream = squashReadMeta(image, first_ptr, id_table, 0, 0, @as(usize, frag_count) * 16) orelse return false;
        for (0..frag_count) |fi| {
            const entry_bytes = frag_stream[fi * 16 .. fi * 16 + 16];
            const start_block = std.mem.readInt(u64, entry_bytes[0..8], .little);
            const size_field = std.mem.readInt(u32, entry_bytes[8..12], .little);
            if (std.mem.readInt(u32, entry_bytes[12..16], .little) != 0) return false;
            const stored_len: usize = size_field & 0x00FF_FFFF;
            const not_compressed = size_field & 0x0100_0000 != 0;
            if (size_field & 0xFE00_0000 != 0 or stored_len == 0) return false;
            if (!not_compressed) any_frag_compressed = true;
            if (start_block < 96 or start_block > inode_table or
                stored_len > inode_table - start_block) return false;
            const stored = image[@intCast(start_block)..@intCast(start_block + stored_len)];
            const plain: []const u8 = if (not_compressed) blk: {
                if (stored_len != 131072) return false;
                break :blk stored;
            } else blk: {
                if (stored_len >= 131072) return false;
                const back = zlibInflateChecked(stored, 131072) orelse return false;
                if (back.len != 131072) return false;
                break :blk back;
            };
            frag_plains.append(g_alloc, plain) catch return false;
            data_intervals.append(g_alloc, .{ @intCast(start_block), @intCast(start_block + stored_len) }) catch return false;
        }
    } else if (sb_flags & squash_flag_uncompressed_fragments != 0) return false;
    if (frag_count > 0 and (sb_flags & squash_flag_uncompressed_fragments != 0) == any_frag_compressed) return false;
    var xattr_used: std.ArrayList(bool) = .empty;
    if (xattr_parsed) |xp| {
        for (xp.sets) |_| xattr_used.append(g_alloc, false) catch return false;
    }
    var inode_extents: std.ArrayList([2]usize) = .empty;
    var listing_extents: std.ArrayList([2]usize) = .empty;
    var seen_inode_numbers = std.AutoHashMap(u32, void).init(g_alloc);
    var any_data_compressed = false;
    var ctx = SquashVerifyCtx{
        .image = image,
        .inode_table = inode_table,
        .inode_table_end = dir_table,
        .dir_table = dir_table,
        .dir_table_end = fragment_table,
        .entries = entries,
        .seen = &seen,
        .seen_refs = &seen_refs,
        .expected_dirs = &expected_dirs,
        .expected_files = &expected_files,
        .expected_modes = &expected_modes,
        .expected_xattrs = &expected_xattrs,
        .xattr_sets = if (xattr_parsed) |xp| xp.sets else &.{},
        .xattr_used = &xattr_used,
        .inode_extents = &inode_extents,
        .listing_extents = &listing_extents,
        .seen_inode_numbers = &seen_inode_numbers,
        .any_data_compressed = &any_data_compressed,
        .mtime_s = std.mem.readInt(u32, image[8..12], .little),
        .data_intervals = &data_intervals,
        .frag_plains = frag_plains.items,
        .frag_used = &frag_used,
        .seen_inode_offsets = &seen_inode_offsets,
        .seen_listing_offsets = &seen_listing_offsets,
    };
    const root_ref = std.mem.readInt(u64, image[32..40], .little);
    if (!squashVerifyDir(&ctx, root_ref, "", 0, 1, 0)) return false;
    if (seen.count() != expected_dirs.count() + expected_files.count()) return false;
    // Superblock inode count includes the root.
    if (std.mem.readInt(u32, image[4..8], .little) != seen.count() + 1) return false;
    // Fragment tails tile each fragment from offset 0 with no
    // gap or overlap, every fragment is used, and the padding
    // after the last tail is zero.
    for (frag_plains.items, 0..) |plain, fi| {
        var intervals: std.ArrayList([2]usize) = .empty;
        for (frag_used.items) |used| {
            if (used[0] == fi) intervals.append(g_alloc, .{ used[1], used[2] }) catch return false;
        }
        if (intervals.items.len == 0) return false;
        std.sort.block([2]usize, intervals.items, {}, struct {
            fn lt(_: void, a: [2]usize, b: [2]usize) bool {
                return a[0] < b[0];
            }
        }.lt);
        var frag_cursor: usize = 0;
        for (intervals.items) |interval| {
            if (interval[0] != frag_cursor or interval[1] <= interval[0]) return false;
            frag_cursor = interval[1];
        }
        for (plain[frag_cursor..]) |b| if (b != 0) return false;
    }
    // Every xattr set is used by at least one inode, and the
    // data flag agrees with the blocks actually present.
    for (xattr_used.items) |used| if (!used) return false;
    if ((sb_flags & squash_flag_uncompressed_data != 0) == any_data_compressed) return false;
    // Inode and listing extents tile their streams exactly: no
    // hidden inodes, no unreferenced listing bytes.
    for ([_]*std.ArrayList([2]usize){ &inode_extents, &listing_extents }) |extents| {
        std.sort.block([2]usize, extents.items, {}, struct {
            fn lt(_: void, a: [2]usize, b: [2]usize) bool {
                return a[0] < b[0];
            }
        }.lt);
        var extent_cursor: usize = 0;
        for (extents.items) |extent| {
            if (extent[0] != extent_cursor or extent[1] <= extent[0]) return false;
            extent_cursor = extent[1];
        }
    }
    if (inode_extents.items.len == 0) return false;
    {
        var inode_total: usize = 0;
        for (inode_extents.items) |extent| inode_total = extent[1];
        if (inode_total != inode_exact.total_plain) return false;
        var listing_total: usize = 0;
        for (listing_extents.items) |extent| listing_total = extent[1];
        if (listing_total != dir_exact.total_plain) return false;
    }
    // Data section is exactly the files' blocks: no overlaps, no
    // unreferenced bytes between superblock and inode table.
    std.sort.block([2]usize, data_intervals.items, {}, struct {
        fn lt(_: void, a: [2]usize, b: [2]usize) bool {
            return a[0] < b[0];
        }
    }.lt);
    var cursor: usize = 96;
    for (data_intervals.items) |interval| {
        if (interval[0] != cursor or interval[1] < interval[0]) return false;
        cursor = interval[1];
    }
    return cursor == inode_table;
}

fn squashVerifyDir(ctx: *SquashVerifyCtx, inode_ref: u64, prefix: []const u8, depth: usize, want_inode: u32, want_parent: u32) bool {
    if (depth > 64) return false;
    if (ctx.seen_refs.contains(inode_ref)) return false;
    ctx.seen_refs.put(inode_ref, {}) catch return false;
    // Alias refs through crafted block offsets must not reach
    // the same inode bytes twice: dedupe by stream offset, and
    // require the block part to be a real block boundary.
    const inode_stream_off = squashMetaStreamOffset(ctx.image, ctx.inode_table, ctx.inode_table_end, inode_ref >> 16, @intCast(inode_ref & 0xFFFF)) orelse return false;
    if (ctx.seen_inode_offsets.contains(inode_stream_off)) return false;
    ctx.seen_inode_offsets.put(inode_stream_off, {}) catch return false;
    const head = squashReadMeta(ctx.image, ctx.inode_table, ctx.inode_table_end, inode_ref >> 16, @intCast(inode_ref & 0xFFFF), 40) orelse
        squashReadMeta(ctx.image, ctx.inode_table, ctx.inode_table_end, inode_ref >> 16, @intCast(inode_ref & 0xFFFF), 32) orelse return false;
    const inode_type = std.mem.readInt(u16, head[0..2], .little);
    if (inode_type != 1 and inode_type != 8) return false;
    if (ctx.seen_inode_numbers.contains(want_inode)) return false;
    ctx.seen_inode_numbers.put(want_inode, {}) catch return false;
    const want_mode = ctx.expected_modes.get(prefix) orelse return false;
    if (std.mem.readInt(u16, head[2..4], .little) != @as(u16, @intCast(want_mode))) return false;
    const want_xattrs = ctx.expected_xattrs.get(prefix) orelse return false;
    if (std.mem.readInt(u16, head[4..6], .little) != 0) return false;
    if (std.mem.readInt(u16, head[6..8], .little) != 0) return false;
    if (std.mem.readInt(u32, head[8..12], .little) != ctx.mtime_s) return false;
    if (std.mem.readInt(u32, head[12..16], .little) != want_inode) return false;
    var start_block: u32 = 0;
    var listing_len: usize = 0;
    var offset: u16 = 0;
    var index_count: usize = 0;
    var nlink: u32 = 0;
    if (inode_type == 1) {
        if (head.len < 32) return false;
        if (want_xattrs.len > 0) return false;
        ctx.inode_extents.append(g_alloc, .{ inode_stream_off, inode_stream_off + 32 }) catch return false;
        start_block = std.mem.readInt(u32, head[16..20], .little);
        nlink = std.mem.readInt(u32, head[20..24], .little);
        const file_size = std.mem.readInt(u16, head[24..26], .little);
        if (file_size < 3) return false;
        listing_len = file_size - 3;
        offset = std.mem.readInt(u16, head[26..28], .little);
        if (std.mem.readInt(u32, head[28..32], .little) != want_parent) return false;
    } else {
        if (head.len < 40) return false;
        nlink = std.mem.readInt(u32, head[16..20], .little);
        const file_size = std.mem.readInt(u32, head[20..24], .little);
        if (file_size < 3) return false;
        listing_len = file_size - 3;
        start_block = std.mem.readInt(u32, head[24..28], .little);
        if (std.mem.readInt(u32, head[28..32], .little) != want_parent) return false;
        index_count = std.mem.readInt(u16, head[32..34], .little);
        offset = std.mem.readInt(u16, head[34..36], .little);
        const xattr_index = std.mem.readInt(u32, head[36..40], .little);
        if (want_xattrs.len == 0) {
            if (xattr_index != 0xFFFF_FFFF) return false;
            if (listing_len + 3 <= 0xFFFF) return false; // basic would do
        } else {
            if (xattr_index >= ctx.xattr_sets.len) return false;
            if (!xattrSetsEqual(ctx.xattr_sets[xattr_index], want_xattrs)) return false;
            ctx.xattr_used.items[xattr_index] = true;
        }
    }
    if (nlink < 2) return false;
    if (listing_len == 0) {
        if (index_count != 0 or nlink != 2) return false;
        if (start_block != 0 or offset != 0) return false;
        if (inode_type == 8) {
            ctx.inode_extents.append(g_alloc, .{ inode_stream_off, inode_stream_off + 40 }) catch return false;
        }
        return true;
    }
    const listing_stream_off = squashMetaStreamOffset(ctx.image, ctx.dir_table, ctx.dir_table_end, start_block, offset) orelse return false;
    if (ctx.seen_listing_offsets.contains(listing_stream_off)) return false;
    ctx.seen_listing_offsets.put(listing_stream_off, {}) catch return false;
    const listing = squashReadMeta(ctx.image, ctx.dir_table, ctx.dir_table_end, start_block, offset, listing_len) orelse return false;
    ctx.listing_extents.append(g_alloc, .{ listing_stream_off, listing_stream_off + listing_len }) catch return false;
    const GroupSeen = struct { listing_off: usize, block: u32, first_name: []const u8 };
    var groups_seen: std.ArrayList(GroupSeen) = .empty;
    var at: usize = 0;
    var subdirs: u32 = 0;
    var prev_name: []const u8 = "";
    while (at < listing.len) {
        if (at + 12 > listing.len) return false;
        const group_off = at;
        const count_raw = std.mem.readInt(u32, listing[at..][0..4], .little);
        if (count_raw > 255) return false;
        const count = count_raw + 1;
        const group_block = std.mem.readInt(u32, listing[at + 4 ..][0..4], .little);
        const group_inode = std.mem.readInt(u32, listing[at + 8 ..][0..4], .little);
        at += 12;
        for (0..count) |child_i| {
            if (at + 8 > listing.len) return false;
            const child_offset = std.mem.readInt(u16, listing[at..][0..2], .little);
            const delta = std.mem.readInt(i16, listing[at + 2 ..][0..2], .little);
            const child_type = std.mem.readInt(u16, listing[at + 4 ..][0..2], .little);
            const name_len = @as(usize, std.mem.readInt(u16, listing[at + 6 ..][0..2], .little)) + 1;
            at += 8;
            if (at + name_len > listing.len) return false;
            const name = listing[at .. at + name_len];
            at += name_len;
            if (name_len > 255 or std.mem.indexOfAny(u8, name, "/\x00") != null) return false;
            if (std.mem.eql(u8, name, ".") or std.mem.eql(u8, name, "..")) return false;
            // Directory listings are sorted by name.
            if (prev_name.len > 0 and std.mem.order(u8, prev_name, name) != .lt) return false;
            prev_name = name;
            if (child_i == 0) {
                // Index start_block is the directory-metadata block
                // holding this group, found by walking blocks so
                // compressed metadata maps correctly too. The
                // listing stream offset of the group is derived
                // from the listing start (start_block, offset):
                // stream bytes before it are offset within the
                // first block plus whole blocks before start_block,
                // which squashMetaBlockAt resolves from the table
                // start when given the group's table-relative
                // position via a second walk anchored at the
                // listing start block.
                const listing_stream = squashMetaStreamOffset(ctx.image, ctx.dir_table, ctx.dir_table_end, start_block, offset) orelse return false;
                const group_stream = listing_stream + group_off;
                const index_block64 = squashMetaBlockAt(ctx.image, ctx.dir_table, ctx.dir_table_end, group_stream) orelse return false;
                if (index_block64 > std.math.maxInt(u32)) return false;
                groups_seen.append(g_alloc, .{ .listing_off = group_off, .block = @intCast(index_block64), .first_name = name }) catch return false;
            }
            const child_path = if (prefix.len == 0) name else std.fmt.allocPrint(g_alloc, "{s}/{s}", .{ prefix, name }) catch return false;
            if (ctx.seen.contains(child_path)) return false;
            ctx.seen.put(g_alloc.dupe(u8, child_path) catch return false, {}) catch return false;
            const child_ref = (@as(u64, group_block) << 16) | child_offset;
            const child_inode: i64 = @as(i64, group_inode) + delta;
            if (child_inode < 1 or child_inode > std.math.maxInt(u32)) return false;
            if (child_type == 1) {
                if (!ctx.expected_dirs.contains(child_path)) return false;
                subdirs += 1;
                if (!squashVerifyDir(ctx, child_ref, child_path, depth + 1, @intCast(child_inode), want_inode)) return false;
            } else if (child_type == 2) {
                const want = ctx.expected_files.get(child_path) orelse return false;
                const want_file_mode = ctx.expected_modes.get(child_path) orelse return false;
                if (!squashVerifyFile(ctx, child_ref, child_path, want, @intCast(child_inode), want_file_mode)) return false;
            } else return false;
        }
    }
    if (at != listing.len) return false;
    if (nlink != 2 + subdirs) return false;
    if (inode_type == 8) {
        // The extended directory index must mirror the listing
        // groups exactly: offset, metadata block, first name.
        if (groups_seen.items.len != index_count) return false;
        var index_len: usize = 0;
        for (groups_seen.items) |group| index_len += 12 + group.first_name.len;
        const index_data = squashReadMeta(ctx.image, ctx.inode_table, ctx.inode_table_end, inode_ref >> 16, @intCast(inode_ref & 0xFFFF), 40 + index_len) orelse return false;
        var iat: usize = 40;
        for (groups_seen.items) |group| {
            if (std.mem.readInt(u32, index_data[iat..][0..4], .little) != group.listing_off) return false;
            if (std.mem.readInt(u32, index_data[iat + 4 ..][0..4], .little) != group.block) return false;
            const name_len_raw = std.mem.readInt(u32, index_data[iat + 8 ..][0..4], .little);
            if (name_len_raw >= 255) return false;
            const name_len = @as(usize, name_len_raw) + 1;
            if (name_len != group.first_name.len) return false;
            if (!std.mem.eql(u8, index_data[iat + 12 .. iat + 12 + name_len], group.first_name)) return false;
            iat += 12 + name_len;
        }
        if (iat != index_data.len) return false;
        ctx.inode_extents.append(g_alloc, .{ inode_stream_off, inode_stream_off + 40 + index_len }) catch return false;
    }
    return true;
}

fn squashVerifyFile(ctx: *SquashVerifyCtx, inode_ref: u64, path: []const u8, want: []const u8, want_inode: u32, want_mode: u32) bool {
    if (ctx.seen_refs.contains(inode_ref)) return false;
    ctx.seen_refs.put(inode_ref, {}) catch return false;
    const inode_stream_off = squashMetaStreamOffset(ctx.image, ctx.inode_table, ctx.inode_table_end, inode_ref >> 16, @intCast(inode_ref & 0xFFFF)) orelse return false;
    if (ctx.seen_inode_offsets.contains(inode_stream_off)) return false;
    ctx.seen_inode_offsets.put(inode_stream_off, {}) catch return false;
    const head = squashReadMeta(ctx.image, ctx.inode_table, ctx.inode_table_end, inode_ref >> 16, @intCast(inode_ref & 0xFFFF), 56) orelse
        squashReadMeta(ctx.image, ctx.inode_table, ctx.inode_table_end, inode_ref >> 16, @intCast(inode_ref & 0xFFFF), 32) orelse return false;
    const inode_type = std.mem.readInt(u16, head[0..2], .little);
    if (inode_type != 2 and inode_type != 9) return false;
    if (ctx.seen_inode_numbers.contains(want_inode)) return false;
    ctx.seen_inode_numbers.put(want_inode, {}) catch return false;
    if (std.mem.readInt(u16, head[2..4], .little) != @as(u16, @intCast(want_mode))) return false;
    if (std.mem.readInt(u16, head[4..6], .little) != 0) return false;
    if (std.mem.readInt(u16, head[6..8], .little) != 0) return false;
    if (std.mem.readInt(u32, head[8..12], .little) != ctx.mtime_s) return false;
    if (std.mem.readInt(u32, head[12..16], .little) != want_inode) return false;
    const want_xattrs = ctx.expected_xattrs.get(path) orelse return false;
    var data_start: u64 = 0;
    var frag_index: u32 = 0;
    var frag_offset: u32 = 0;
    var size: u64 = 0;
    var header_len: usize = 32;
    if (inode_type == 2) {
        if (want_xattrs.len > 0) return false;
        data_start = std.mem.readInt(u32, head[16..20], .little);
        frag_index = std.mem.readInt(u32, head[20..24], .little);
        frag_offset = std.mem.readInt(u32, head[24..28], .little);
        size = std.mem.readInt(u32, head[28..32], .little);
    } else {
        if (head.len < 56) return false;
        if (want_xattrs.len == 0) return false;
        header_len = 56;
        data_start = std.mem.readInt(u64, head[16..24], .little);
        size = std.mem.readInt(u64, head[24..32], .little);
        if (std.mem.readInt(u64, head[32..40], .little) != 0) return false; // sparse
        if (std.mem.readInt(u32, head[40..44], .little) != 1) return false; // nlink
        frag_index = std.mem.readInt(u32, head[44..48], .little);
        frag_offset = std.mem.readInt(u32, head[48..52], .little);
        const xattr_index = std.mem.readInt(u32, head[52..56], .little);
        if (xattr_index >= ctx.xattr_sets.len) return false;
        if (!xattrSetsEqual(ctx.xattr_sets[xattr_index], want_xattrs)) return false;
        ctx.xattr_used.items[xattr_index] = true;
    }
    if (size != want.len) return false;
    // Data blocks live between the superblock and the inode table.
    if (data_start < 96 or data_start > ctx.inode_table) return false;
    const tail_len = want.len % 131072;
    const has_frag = frag_index != 0xFFFF_FFFF;
    if (has_frag != (tail_len > 0)) return false;
    if (!has_frag and frag_offset != 0) return false;
    const nblocks = want.len / 131072;
    ctx.inode_extents.append(g_alloc, .{ inode_stream_off, inode_stream_off + header_len + 4 * nblocks }) catch return false;
    var block_sizes: []const u8 = &.{};
    if (nblocks > 0) {
        const full = squashReadMeta(ctx.image, ctx.inode_table, ctx.inode_table_end, inode_ref >> 16, @intCast(inode_ref & 0xFFFF), header_len + 4 * nblocks) orelse return false;
        block_sizes = full[header_len..];
    }
    var cursor: usize = @intCast(data_start);
    var done: usize = 0;
    for (0..nblocks) |bi| {
        const bs = std.mem.readInt(u32, block_sizes[bi * 4 ..][0..4], .little);
        const stored_len: usize = bs & 0x00FF_FFFF;
        const not_compressed = bs & 0x0100_0000 != 0;
        if (bs & 0xFE00_0000 != 0 or stored_len == 0) return false;
        if (!not_compressed) ctx.any_data_compressed.* = true;
        const chunk_len: usize = 131072;
        if (cursor + stored_len > ctx.inode_table) return false;
        const stored = ctx.image[cursor .. cursor + stored_len];
        if (not_compressed) {
            if (stored_len != chunk_len) return false;
            if (!std.mem.eql(u8, stored, want[done .. done + chunk_len])) return false;
        } else {
            if (stored_len >= chunk_len) return false;
            if (!verifyZlib(stored, want[done .. done + chunk_len])) return false;
        }
        ctx.data_intervals.append(g_alloc, .{ cursor, cursor + stored_len }) catch return false;
        cursor += stored_len;
        done += chunk_len;
    }
    if (done != nblocks * 131072) return false;
    if (has_frag) {
        if (frag_index >= ctx.frag_plains.len) return false;
        const plain = ctx.frag_plains[frag_index];
        if (frag_offset + tail_len > plain.len) return false;
        if (!std.mem.eql(u8, plain[frag_offset .. frag_offset + tail_len], want[done..])) return false;
        ctx.frag_used.append(g_alloc, .{ frag_index, frag_offset, frag_offset + tail_len }) catch return false;
    }
    return true;
}

// Structural verification of a deb (self-written or dpkg-deb
// produced): exact ar members, control fields, exact data tar.
fn verifyDeb(data: []const u8, bin_data: []const u8, debarch: []const u8) bool {
    const members = arMembers(data) orelse return false;
    if (members.len != 3) return false;
    if (!std.mem.eql(u8, members[0].name, "debian-binary")) return false;
    if (!std.mem.eql(u8, members[0].data, "2.0\n")) return false;
    if (!std.mem.eql(u8, members[1].name, "control.tar.gz")) return false;
    if (!std.mem.eql(u8, members[2].name, "data.tar.gz")) return false;
    for (members) |member| if (member.mode != 0o644) return false;
    const control_tar = verifyGzip(members[1].data) orelse return false;
    const control_entries = tarEntries(control_tar) orelse return false;
    if (control_entries.len != 2 and control_entries.len != 3) return false;
    if (!std.mem.eql(u8, control_entries[0].name, "./") or !control_entries[0].dir) return false;
    if (control_entries[0].mode != 0o755) return false;
    if (!std.mem.eql(u8, control_entries[1].name, "./control") or control_entries[1].dir) return false;
    if (control_entries[1].mode != 0o644) return false;
    const control = control_entries[1].data;
    if (!textFieldsWhitelist(control, &.{ "Package: ", "Version: ", "Architecture: ", "Maintainer: ", "Installed-Size: ", "Description: " })) return false;
    if (!std.mem.eql(u8, textFieldUnique(control, "Package: ") orelse return false, "iftester")) return false;
    if (!std.mem.eql(u8, textFieldUnique(control, "Version: ") orelse return false, "0.1a1")) return false;
    if (!std.mem.eql(u8, textFieldUnique(control, "Architecture: ") orelse return false, debarch)) return false;
    if (!std.mem.eql(u8, textFieldUnique(control, "Maintainer: ") orelse return false, "iF")) return false;
    if (!std.mem.eql(u8, textFieldUnique(control, "Description: ") orelse return false, "iFTester")) return false;
    if (textFieldUnique(control, "Installed-Size: ")) |installed| {
        const want_installed = (bin_data.len + 1023) / 1024;
        if ((parseCanonicalUsize(installed) orelse return false) != want_installed) return false;
    }
    if (control_entries.len == 3) {
        if (md5Hex(bin_data).len != 32) return false;
        if (!std.mem.eql(u8, control_entries[2].name, "./md5sums")) return false;
        if (control_entries[2].dir or control_entries[2].mode != 0o644) return false;
        const want_a = std.fmt.allocPrint(g_alloc, "{s}  usr/bin/iftester\n", .{md5Hex(bin_data)}) catch return false;
        const want_b = std.fmt.allocPrint(g_alloc, "{s}  ./usr/bin/iftester\n", .{md5Hex(bin_data)}) catch return false;
        if (!std.mem.eql(u8, control_entries[2].data, want_a) and
            !std.mem.eql(u8, control_entries[2].data, want_b)) return false;
    }
    const data_tar = verifyGzip(members[2].data) orelse return false;
    const data_entries = tarEntries(data_tar) orelse return false;
    const with_root = [_]TarEntry{
        .{ .name = "./", .mode = 0o755, .data = "", .dir = true },
        .{ .name = "./usr/", .mode = 0o755, .data = "", .dir = true },
        .{ .name = "./usr/bin/", .mode = 0o755, .data = "", .dir = true },
        .{ .name = "./usr/bin/iftester", .mode = 0o755, .data = bin_data },
    };
    const without_root = [_]TarEntry{
        .{ .name = "./usr/", .mode = 0o755, .data = "", .dir = true },
        .{ .name = "./usr/bin/", .mode = 0o755, .data = "", .dir = true },
        .{ .name = "./usr/bin/iftester", .mode = 0o755, .data = bin_data },
    };
    return tarExpect(data_entries, &with_root) or tarExpect(data_entries, &without_root);
}

fn archMtree(pkginfo: []const u8, bin_data: []const u8, builddate: i64) ?[]u8 {
    if (md5Hex(pkginfo).len != 32 or sha256Hex(pkginfo).len != 64 or
        md5Hex(bin_data).len != 32 or sha256Hex(bin_data).len != 64) return null;
    return std.fmt.allocPrint(g_alloc,
        \\#mtree
        \\/set type=file uid=0 gid=0 mode=644
        \\./.PKGINFO time={d} size={d} md5digest={s} sha256digest={s} type=file
        \\./usr time={d} mode=755 type=dir
        \\./usr/bin time={d} mode=755 type=dir
        \\./usr/bin/iftester time={d} mode=755 size={d} md5digest={s} sha256digest={s} type=file
        \\
    , .{
        builddate, pkginfo.len, md5Hex(pkginfo), sha256Hex(pkginfo),
        builddate, builddate,
        builddate, bin_data.len, md5Hex(bin_data), sha256Hex(bin_data),
    }) catch null;
}

fn mtreeField(line: []const u8, key: []const u8) ?[]const u8 {
    var tokens = std.mem.tokenizeAny(u8, line, " \t");
    _ = tokens.next();
    while (tokens.next()) |token| {
        if (std.mem.startsWith(u8, token, key) and token.len > key.len and token[key.len] == '=') {
            return token[key.len + 1 ..];
        }
    }
    return null;
}

// Arch package: exact tar entries, .PKGINFO fields, and a .MTREE
// whose digests/sizes/modes match the payload. Unsigned (pacman
// signature verification is a separate, key-holding step).
fn verifyArchPackage(gz: []const u8, bin_data: []const u8, arch: []const u8) bool {
    const tar = verifyGzip(gz) orelse return false;
    const entries = tarEntries(tar) orelse return false;
    if (entries.len != 5) return false;
    const names = [_][]const u8{ ".PKGINFO", ".MTREE", "usr/", "usr/bin/", "usr/bin/iftester" };
    const modes = [_]u64{ 0o644, 0o644, 0o755, 0o755, 0o755 };
    for (entries, names, modes) |entry, name, mode| {
        if (!std.mem.eql(u8, entry.name, name) or entry.mode != mode) return false;
    }
    if (!std.mem.eql(u8, entries[4].data, bin_data)) return false;
    const pkginfo = entries[0].data;
    if (!textFieldsWhitelist(pkginfo, &.{ "pkgname = ", "pkgbase = ", "pkgver = ", "pkgdesc = ", "builddate = ", "packager = ", "size = ", "arch = ", "license = " })) return false;
    if (!std.mem.eql(u8, textFieldUnique(pkginfo, "pkgname = ") orelse return false, "iftester")) return false;
    if (!std.mem.eql(u8, textFieldUnique(pkginfo, "pkgbase = ") orelse return false, "iftester")) return false;
    if (!std.mem.eql(u8, textFieldUnique(pkginfo, "pkgver = ") orelse return false, "0.1a1-1")) return false;
    if (!std.mem.eql(u8, textFieldUnique(pkginfo, "pkgdesc = ") orelse return false, "iFTester")) return false;
    if (!std.mem.eql(u8, textFieldUnique(pkginfo, "packager = ") orelse return false, "iFCM")) return false;
    if (!std.mem.eql(u8, textFieldUnique(pkginfo, "arch = ") orelse return false, arch)) return false;
    if (!std.mem.eql(u8, textFieldUnique(pkginfo, "license = ") orelse return false, "Unlicense")) return false;
    const size_text = textFieldUnique(pkginfo, "size = ") orelse return false;
    if ((parseCanonicalUsize(size_text) orelse return false) != bin_data.len) return false;
    const mtree = verifyGzip(entries[1].data) orelse return false;
    var lines = std.mem.splitScalar(u8, mtree, '\n');
    if (!std.mem.eql(u8, lines.next() orelse return false, "#mtree")) return false;
    if (!std.mem.eql(u8, lines.next() orelse return false, "/set type=file uid=0 gid=0 mode=644")) return false;
    const builddate_text = textFieldUnique(pkginfo, "builddate = ") orelse return false;
    const builddate = parseCanonicalUsize(builddate_text) orelse return false;
    if (builddate > std.math.maxInt(i64)) return false;
    // Byte-exact .MTREE: field-by-field checks with first-match
    // token lookup would wave through duplicate/extra tokens.
    const want_mtree = archMtree(pkginfo, bin_data, @intCast(builddate)) orelse return false;
    if (!std.mem.eql(u8, mtree, want_mtree)) return false;
    const want_paths = [_][]const u8{ "./.PKGINFO", "./usr", "./usr/bin", "./usr/bin/iftester" };
    const want_types = [_][]const u8{ "file", "dir", "dir", "file" };
    const want_modes = [_][]const u8{ "644", "755", "755", "755" };
    for (want_paths, want_types, want_modes, 0..) |path, typ, mode, wi| {
        const line = lines.next() orelse return false;
        var tokens = std.mem.tokenizeAny(u8, line, " \t");
        if (!std.mem.eql(u8, tokens.next() orelse return false, path)) return false;
        if (!std.mem.eql(u8, mtreeField(line, "type") orelse return false, typ)) return false;
        if (!std.mem.eql(u8, mtreeField(line, "mode") orelse "644", mode)) return false;
        const time_text = mtreeField(line, "time") orelse return false;
        if (!std.mem.eql(u8, time_text, builddate_text)) return false;
        if (wi == 0 or wi == 3) {
            const payload = if (wi == 0) pkginfo else bin_data;
            const mtree_size = std.fmt.parseInt(usize, mtreeField(line, "size") orelse return false, 10) catch return false;
            if (mtree_size != payload.len) return false;
            if (!std.mem.eql(u8, mtreeField(line, "md5digest") orelse return false, md5Hex(payload))) return false;
            if (!std.mem.eql(u8, mtreeField(line, "sha256digest") orelse return false, sha256Hex(payload))) return false;
        }
    }
    if (lines.next()) |extra| if (extra.len > 0) return false;
    return true;
}

// Alpine apk v2 (unsigned): gzip(control) ++ gzip(data), exact
// members, datahash over the data member. A signature segment
// (.SIGN.* in the control tar) is absent by design; installing
// needs --allow-untrusted until a signing key exists.
fn verifyAlpine(apk: []const u8, bin_data: []const u8, arch: []const u8, libc: []const u8) bool {
    const control_len = gzipMemberLen(apk) orelse return false;
    if (control_len >= apk.len) return false;
    const data_member = apk[control_len..];
    if ((gzipMemberLen(data_member) orelse return false) != data_member.len) return false;
    const control_tar = verifyGzip(apk[0..control_len]) orelse return false;
    const control_entries = tarEntries(control_tar) orelse return false;
    if (control_entries.len != 1) return false;
    if (!std.mem.eql(u8, control_entries[0].name, ".PKGINFO") or control_entries[0].mode != 0o644) return false;
    const pkginfo = control_entries[0].data;
    if (!textFieldsWhitelist(pkginfo, &.{ "pkgname = ", "pkgver = ", "arch = ", "size = ", "origin = ", "pkgdesc = ", "builddate = ", "packager = ", "license = ", "depend = ", "datahash = " })) return false;
    if (!std.mem.eql(u8, textFieldUnique(pkginfo, "pkgname = ") orelse return false, "iftester")) return false;
    if (!std.mem.eql(u8, textFieldUnique(pkginfo, "pkgver = ") orelse return false, "0.1a1-r0")) return false;
    if (!std.mem.eql(u8, textFieldUnique(pkginfo, "arch = ") orelse return false, arch)) return false;
    const size_text = textFieldUnique(pkginfo, "size = ") orelse return false;
    if ((parseCanonicalUsize(size_text) orelse return false) != bin_data.len) return false;
    if (sha256Hex(data_member).len != 64) return false;
    if (!std.mem.eql(u8, textFieldUnique(pkginfo, "datahash = ") orelse return false, sha256Hex(data_member))) return false;
    if (!std.mem.eql(u8, textFieldUnique(pkginfo, "origin = ") orelse return false, "iftester")) return false;
    if (!std.mem.eql(u8, textFieldUnique(pkginfo, "pkgdesc = ") orelse return false, "iFTester")) return false;
    if (!std.mem.eql(u8, textFieldUnique(pkginfo, "packager = ") orelse return false, "iFCM")) return false;
    const apk_builddate = parseCanonicalUsize(textFieldUnique(pkginfo, "builddate = ") orelse return false) orelse return false;
    if (apk_builddate > std.math.maxInt(i64)) return false;
    if (!std.mem.eql(u8, textFieldUnique(pkginfo, "license = ") orelse return false, "Unlicense")) return false;
    if (std.mem.eql(u8, libc, "musl")) {
        const want_depend = std.fmt.allocPrint(g_alloc, "so:libc.musl-{s}.so.1", .{arch}) catch return false;
        if (!std.mem.eql(u8, textFieldUnique(pkginfo, "depend = ") orelse return false, want_depend)) return false;
    } else if (textFieldUnique(pkginfo, "depend = ") != null) {
        return false;
    }
    const data_tar = verifyGzip(data_member) orelse return false;
    const data_entries = tarEntries(data_tar) orelse return false;
    return tarExpect(data_entries, &.{
        .{ .name = "usr/", .mode = 0o755, .data = "", .dir = true },
        .{ .name = "usr/bin/", .mode = 0o755, .data = "", .dir = true },
        .{ .name = "usr/bin/iftester", .mode = 0o755, .data = bin_data },
    });
}

fn appDirMatches(appdir: []const u8, bin_data: []const u8, icon: []const u8) bool {
    // Exactly the four files and two directories the squashfs
    // entries describe: an extra planted file would ride along
    // in the AppDir the final step packages.
    const want_listing = std.fmt.allocPrint(g_alloc, "{s}/AppRun\n{s}/iftester.desktop\n{s}/iftester.png\n{s}/usr\n{s}/usr/bin\n{s}/usr/bin/iftester", .{ appdir, appdir, appdir, appdir, appdir, appdir }) catch return false;
    const listing_cmd = std.fmt.allocPrint(g_alloc, "test \"$(find {s} -mindepth 1 -print | sort)\" = {s}", .{ shellQuote(appdir), shellQuote(want_listing) }) catch return false;
    if (!runCmd(listing_cmd)) return false;
    const checks = [_]struct { rel: []const u8, want: []const u8, exec: bool }{
        .{ .rel = "AppRun", .want = "#!/bin/sh\nexec \"$APPDIR/usr/bin/iftester\" \"$@\"\n", .exec = true },
        .{ .rel = "iftester.desktop", .want = "[Desktop Entry]\nType=Application\nName=iFTester\nExec=iftester\nIcon=iftester\nCategories=Network;\n", .exec = false },
        .{ .rel = "iftester.png", .want = icon, .exec = false },
        .{ .rel = "usr/bin/iftester", .want = bin_data, .exec = true },
    };
    for (checks) |check| {
        const path = std.fmt.allocPrint(g_alloc, "{s}/{s}", .{ appdir, check.rel }) catch return false;
        const back = readFileLimit(path, 512 * 1024 * 1024) orelse return false;
        if (!std.mem.eql(u8, back, check.want)) return false;
        if (statInfo(path)) |info| {
            if (info.mode & 0o170000 != 0o100000) return false;
            if (check.exec and info.mode & 0o111 == 0) return false;
        }
    }
    return true;
}

fn signingPolicyAllowsUnsigned(package: []const u8) bool {
    const needs_signer = !std.mem.eql(u8, package, "none");
    // Any signer-shaped environment means the caller expects a
    // signed package. Scan by prefix, not by an exact-name list:
    // IFCM_SIGNING_CERT_FILE or IFCM_CODESIGN_IDENTITY would
    // otherwise slip past the four names once listed here and an
    // unsigned package would pass as signed. Names only: values
    // (key material included) are never read, printed or stored.
    // IFCM_SIGNING_POLICY is the one allowed name, handled below.
    if (needs_signer) {
        var i: usize = 0;
        while (c.environ[i]) |entry| : (i += 1) {
            const text = std.mem.span(entry);
            const eq = std.mem.indexOfScalar(u8, text, '=') orelse continue;
            const name = text[0..eq];
            if (std.mem.eql(u8, name, "IFCM_SIGNING_POLICY")) continue;
            if (std.mem.startsWith(u8, name, "IFCM_SIGNING_") or
                std.mem.startsWith(u8, name, "IFCM_SIGN_") or
                std.mem.startsWith(u8, name, "IFCM_SIGNER") or
                std.mem.startsWith(u8, name, "IFCM_GPG_") or
                std.mem.startsWith(u8, name, "IFCM_PGP_") or
                std.mem.startsWith(u8, name, "IFCM_CODESIGN") or
                std.mem.startsWith(u8, name, "IFCM_CERT_") or
                std.mem.startsWith(u8, name, "IFCM_PRIVATE_") or
                std.mem.startsWith(u8, name, "IFCM_NOTARIZE") or
                std.mem.startsWith(u8, name, "IFCM_APPLE_") or
                std.mem.startsWith(u8, name, "IFCM_AUTHENTICODE") or
                std.mem.startsWith(u8, name, "IFCM_KEY") or
                std.mem.startsWith(u8, name, "IFCM_SECRET") or
                std.mem.startsWith(u8, name, "IFCM_TOKEN") or
                std.mem.startsWith(u8, name, "IFCM_PASSWORD") or
                std.mem.startsWith(u8, name, "IFCM_PASSPHRASE") or
                std.mem.startsWith(u8, name, "IFCM_CREDENTIAL") or
                std.mem.startsWith(u8, name, "IFCM_NOTARY") or
                std.mem.startsWith(u8, name, "IFCM_KEYCHAIN") or
                std.mem.startsWith(u8, name, "IFCM_IDENTITY") or
                std.mem.startsWith(u8, name, "IFCM_COSIGN") or
                std.mem.startsWith(u8, name, "IFCM_SIGSTORE") or
                std.mem.startsWith(u8, name, "IFCM_MINISIGN") or
                std.mem.startsWith(u8, name, "IFCM_TIMESTAMP"))
            {
                print("[package] refused: {s} is set but iFCM has no signer; key material is never read here and an unsigned package must not pass as signed\n", .{name});
                return false;
            }
        }
    }
    if (c.getenv("IFCM_SIGNING_POLICY")) |policy_z| {
        const policy = std.mem.span(policy_z);
        if (std.mem.eql(u8, policy, "unsigned")) return true;
        if (std.mem.eql(u8, policy, "require-signed") or std.mem.eql(u8, policy, "signed")) {
            if (needs_signer) {
                print("[package] refused: IFCM_SIGNING_POLICY={s} but {s} signing is not implemented; no unsigned package was written\n", .{ policy, package });
                return false;
            }
            return true;
        }
        print("[package] refused: unknown IFCM_SIGNING_POLICY value (want unsigned or require-signed)\n", .{});
        return false;
    }
    return true;
}

fn doPackage(o: Opts) bool {
    if (!signingPolicyAllowsUnsigned(o.package)) return false;
    if (std.mem.indexOfAny(u8, g_root, "\n\r") != null) {
        print("[package] refused: root path contains a newline\n", .{});
        return false;
    }
    const bin = std.fmt.allocPrint(g_alloc, "{s}/{s}", .{ distPath(), o.out }) catch return false;
    if (isSymlinkPath(bin)) {
        print("[package] refused: binary is a symlink: {s}\n", .{bin});
        return false;
    }
    if (!fileExists(bin)) {
        print("[package] refused: binary does not exist: {s}\n", .{bin});
        return false;
    }
    const name = std.fmt.allocPrint(g_alloc, "iFTester-v0.1a1-{s}-{s}", .{ o.os, o.arch }) catch return false;
    const dist = if (g_dist_override.len > 0)
        g_dist_override
    else
        std.fmt.allocPrint(g_alloc, "{s}/dist", .{g_root}) catch return false;
    if (hasSymlinkBelowRoot(dist)) {
        print("[package] refused: {s} is a symlink; packages would land outside the root\n", .{dist});
        return false;
    }
    if (!runCmd(std.fmt.allocPrint(g_alloc, "mkdir -p {s}", .{shellQuote(dist)}) catch return false)) {
        print("[package] cannot create {s}\n", .{dist});
        return false;
    }
    if (std.mem.eql(u8, o.package, "appimage")) {
        const appdir = std.fmt.allocPrint(g_alloc, "{s}/AppDir", .{dist}) catch return false;
        const icon = appIconPng() orelse return false;
        const setup = std.fmt.allocPrint(g_alloc, "test ! -L {s} && rm -rf {s} && mkdir -p {s} && cp {s} {s} && printf '#!/bin/sh\\nexec \"$APPDIR/usr/bin/iftester\" \"$@\"\\n' > {s} && chmod +x {s} && printf '[Desktop Entry]\\nType=Application\\nName=iFTester\\nExec=iftester\\nIcon=iftester\\nCategories=Network;\\n' > {s}", .{ shellQuote(appdir), shellQuote(appdir), shellQuote(std.fmt.allocPrint(g_alloc, "{s}/usr/bin", .{appdir}) catch ""), shellQuote(bin), shellQuote(std.fmt.allocPrint(g_alloc, "{s}/usr/bin/iftester", .{appdir}) catch ""), shellQuote(std.fmt.allocPrint(g_alloc, "{s}/AppRun", .{appdir}) catch ""), shellQuote(std.fmt.allocPrint(g_alloc, "{s}/AppRun", .{appdir}) catch ""), shellQuote(std.fmt.allocPrint(g_alloc, "{s}/iftester.desktop", .{appdir}) catch "") }) catch return false;
        print("[package] appimage\n", .{});
        if (!runCmd(setup)) return false;
        if (!writeFile(std.fmt.allocPrint(g_alloc, "{s}/iftester.png", .{appdir}) catch "", icon)) return false;
        const bin_data = readFileLimit(bin, 512 * 1024 * 1024) orelse {
            print("[package] refused: cannot read binary (missing or over 512MB): {s}\n", .{bin});
            return false;
        };
        if (bin_data.len == 0) {
            print("[package] refused: binary is empty: {s}\n", .{bin});
            return false;
        }
        if (!appDirMatches(appdir, bin_data, icon)) {
            print("[package] AppDir contents differ from the squashfs entries; no AppImage produced\n", .{});
            return false;
        }
        const image = squashfsImage(&.{
            .{ .name = "AppRun", .mode = 0o755, .data = "#!/bin/sh\nexec \"$APPDIR/usr/bin/iftester\" \"$@\"\n" },
            .{ .name = "iftester.desktop", .mode = 0o644, .data = "[Desktop Entry]\nType=Application\nName=iFTester\nExec=iftester\nIcon=iftester\nCategories=Network;\n" },
            .{ .name = "iftester.png", .mode = 0o644, .data = icon },
            .{ .name = "usr/bin/iftester", .mode = 0o755, .data = bin_data },
        }) orelse {
            print("[package] squashfs writer or structural verification failed; no AppImage produced\n", .{});
            return false;
        };
        print("[package] squashfs image built and structurally verified in memory ({d} bytes, deflated data blocks, metadata compressed when it shrinks, fragment-packed tails, xattr table when entries state xattrs); AppImage generation is held for the final release step, so no .AppImage file was written. AppDir is at {s}\n", .{ image.len, appdir });
        return false;
    }
    // Remaining formats are written by iFCM itself from the format
    // specifications (deb via dpkg-deb when present, since that is
    // the reference implementation; the self-written deb is the
    // fallback and is structurally verified either way it is made).
    const bin_data = readFileLimit(bin, 512 * 1024 * 1024) orelse {
        print("[package] refused: cannot read binary (missing or over 512MB): {s}\n", .{bin});
        return false;
    };
    if (bin_data.len == 0) {
        print("[package] refused: binary is empty: {s}\n", .{bin});
        return false;
    }
    if (std.mem.eql(u8, o.package, "tar.gz")) {
        const tar = tarArchive(&.{.{ .name = o.out, .mode = 0o755, .data = bin_data }}) orelse return false;
        const gz = gzipData(tar) orelse return false;
        const back_tar = verifyGzip(gz) orelse return false;
        const back_entries = tarEntries(back_tar) orelse return false;
        if (!tarExpect(back_entries, &.{.{ .name = o.out, .mode = 0o755, .data = bin_data }})) {
            print("[package] tar.gz structural verification failed\n", .{});
            return false;
        }
        print("[package] tar.gz (self-written)\n", .{});
        return writePackage(std.fmt.allocPrint(g_alloc, "{s}/{s}.tar.gz", .{ dist, name }) catch return false, gz);
    }
    if (std.mem.eql(u8, o.package, "deb")) {
        const deb_name = std.fmt.allocPrint(g_alloc, "iFTester-v0.1a1-linux-debian-{s}", .{o.arch}) catch return false;
        const debarch = if (std.mem.eql(u8, o.arch, "x86_64")) "amd64" else if (std.mem.eql(u8, o.arch, "aarch64")) "arm64" else o.arch;
        const out = std.fmt.allocPrint(g_alloc, "{s}/{s}.deb", .{ dist, deb_name }) catch return false;
        dpkg: {
            if (!runCmd("command -v dpkg-deb >/dev/null 2>&1")) break :dpkg;
            const debroot = std.fmt.allocPrint(g_alloc, "{s}/objs/.ifcm-cache/debroot", .{g_root}) catch return false;
            const tmp_out = std.fmt.allocPrint(g_alloc, "{s}.tmp-{d}", .{ out, c.getpid() }) catch return false;
            const cmd = std.fmt.allocPrint(g_alloc, "test ! -L {s} && rm -rf {s} && mkdir -p {s} {s} && cp {s} {s} && printf 'Package: iftester\\nVersion: 0.1a1\\nArchitecture: %s\\nMaintainer: iF\\nDescription: iFTester\\n' {s} > {s} && chmod 755 {s} {s} {s} {s} {s} && chmod 644 {s} && dpkg-deb -Zgzip --build --root-owner-group {s} {s}", .{ shellQuote(debroot), shellQuote(debroot), shellQuote(std.fmt.allocPrint(g_alloc, "{s}/DEBIAN", .{debroot}) catch ""), shellQuote(std.fmt.allocPrint(g_alloc, "{s}/usr/bin", .{debroot}) catch ""), shellQuote(bin), shellQuote(std.fmt.allocPrint(g_alloc, "{s}/usr/bin/iftester", .{debroot}) catch ""), shellQuote(debarch), shellQuote(std.fmt.allocPrint(g_alloc, "{s}/DEBIAN/control", .{debroot}) catch ""), shellQuote(debroot), shellQuote(std.fmt.allocPrint(g_alloc, "{s}/DEBIAN", .{debroot}) catch ""), shellQuote(std.fmt.allocPrint(g_alloc, "{s}/usr", .{debroot}) catch ""), shellQuote(std.fmt.allocPrint(g_alloc, "{s}/usr/bin", .{debroot}) catch ""), shellQuote(std.fmt.allocPrint(g_alloc, "{s}/usr/bin/iftester", .{debroot}) catch ""), shellQuote(std.fmt.allocPrint(g_alloc, "{s}/DEBIAN/control", .{debroot}) catch ""), shellQuote(debroot), shellQuote(tmp_out) }) catch return false;
            // A planted symlink at the temp path would make
            // dpkg-deb write through it; refuse before building.
            if (!runCmd(std.fmt.allocPrint(g_alloc, "test ! -L {s}", .{shellQuote(tmp_out)}) catch return false)) {
                print("[package] refused: deb temp path is a symlink\n", .{});
                return false;
            }
            print("[package] deb (dpkg-deb)\n", .{});
            if (!runCmd(cmd)) {
                unlinkPath(tmp_out);
                return false;
            }
            if (isSymlinkPath(tmp_out)) {
                print("[package] refused: deb temp path became a symlink\n", .{});
                unlinkPath(tmp_out);
                return false;
            }
            const produced = readFileLimit(tmp_out, 600 * 1024 * 1024) orelse {
                print("[package] dpkg-deb produced no readable deb\n", .{});
                unlinkPath(tmp_out);
                return false;
            };
            if (!verifyDeb(produced, bin_data, debarch)) {
                print("[package] dpkg-deb output failed structural verification; writing the deb directly\n", .{});
                unlinkPath(tmp_out);
                break :dpkg;
            }
            const deb_ok = writePackage(out, produced);
            unlinkPath(tmp_out);
            return deb_ok;
        }
        const control = std.fmt.allocPrint(g_alloc, "Package: iftester\nVersion: 0.1a1\nArchitecture: {s}\nMaintainer: iF\nInstalled-Size: {d}\nDescription: iFTester\n", .{ debarch, (bin_data.len + 1023) / 1024 }) catch return false;
        const control_tar = tarArchive(&.{
            .{ .name = "./", .mode = 0o755, .data = "", .dir = true },
            .{ .name = "./control", .mode = 0o644, .data = control },
        }) orelse return false;
        const data_tar = tarArchive(&.{
            .{ .name = "./usr/", .mode = 0o755, .data = "", .dir = true },
            .{ .name = "./usr/bin/", .mode = 0o755, .data = "", .dir = true },
            .{ .name = "./usr/bin/iftester", .mode = 0o755, .data = bin_data },
        }) orelse return false;
        const control_gz = gzipData(control_tar) orelse return false;
        const data_gz = gzipData(data_tar) orelse return false;
        if (!verifyGzipTar(control_gz) or !verifyGzipTar(data_gz)) {
            print("[package] deb structural verification failed\n", .{});
            return false;
        }
        const deb = arArchive(&.{
            .{ .name = "debian-binary", .mode = 0o644, .data = "2.0\n" },
            .{ .name = "control.tar.gz", .mode = 0o644, .data = control_gz },
            .{ .name = "data.tar.gz", .mode = 0o644, .data = data_gz },
        }) orelse return false;
        if (!verifyDeb(deb, bin_data, debarch)) {
            print("[package] deb structural verification failed\n", .{});
            return false;
        }
        print("[package] deb (self-written ar+tar.gz, structurally verified)\n", .{});
        return writePackage(out, deb);
    }
    if (std.mem.eql(u8, o.package, "arch")) {
        // PKGBUILD is still written for a makepkg-based rebuild,
        // but the package itself is self-written: makepkg refuses
        // to run as root and needs a full build environment.
        const pkgbuild = std.fmt.allocPrint(g_alloc, "pkgname=iftester\npkgver=0.1a1\npkgrel=1\narch=('{s}')\npackage() {{\n  install -Dm755 \"{s}\" \"$pkgdir/usr/bin/iftester\"\n}}\n", .{ o.arch, shellDoubleQuoteEscape(bin) }) catch return false;
        const builddate = @max(0, @divTrunc(epochMs(), 1000));
        const pkginfo = std.fmt.allocPrint(g_alloc, "pkgname = iftester\npkgbase = iftester\npkgver = 0.1a1-1\npkgdesc = iFTester\nbuilddate = {d}\npackager = iFCM\nsize = {d}\narch = {s}\nlicense = Unlicense\n", .{ builddate, bin_data.len, o.arch }) catch return false;
        const mtree_text = archMtree(pkginfo, bin_data, builddate) orelse return false;
        const mtree_gz = gzipData(mtree_text) orelse return false;
        const tar = tarArchive(&.{
            .{ .name = ".PKGINFO", .mode = 0o644, .data = pkginfo },
            .{ .name = ".MTREE", .mode = 0o644, .data = mtree_gz },
            .{ .name = "usr/", .mode = 0o755, .data = "", .dir = true },
            .{ .name = "usr/bin/", .mode = 0o755, .data = "", .dir = true },
            .{ .name = "usr/bin/iftester", .mode = 0o755, .data = bin_data },
        }) orelse return false;
        const gz = gzipData(tar) orelse return false;
        if (!verifyArchPackage(gz, bin_data, o.arch)) { print("[package] arch structural verification failed\n", .{}); return false; }
        if (!writeFileAtomic(std.fmt.allocPrint(g_alloc, "{s}/PKGBUILD", .{dist}) catch "", pkgbuild)) return false;
        print("[package] arch (self-written .pkg.tar.gz with .MTREE, structurally verified; unsigned, not verified by pacman)\n", .{});
        return writePackage(std.fmt.allocPrint(g_alloc, "{s}/iFTester-v0.1a1-linux-arch-{s}.pkg.tar.gz", .{ dist, o.arch }) catch return false, gz);
    }
    if (std.mem.eql(u8, o.package, "alpine")) {
        const apkbuild = std.fmt.allocPrint(g_alloc, "pkgname=iftester\npkgver=0.1a1\npkgrel=0\narch=\"{s}\"\npackage() {{\n  install -Dm755 \"{s}\" \"$pkgdir/usr/bin/iftester\"\n}}\n", .{ o.arch, shellDoubleQuoteEscape(bin) }) catch return false;
        // Unsigned apk v2: gzip(control tar) ++ gzip(data tar).
        // Installing it needs `apk add --allow-untrusted`; there is
        // no signing key in iFCM and none is invented here.
        const data_tar = tarArchive(&.{
            .{ .name = "usr/", .mode = 0o755, .data = "", .dir = true },
            .{ .name = "usr/bin/", .mode = 0o755, .data = "", .dir = true },
            .{ .name = "usr/bin/iftester", .mode = 0o755, .data = bin_data },
        }) orelse return false;
        const data_gz = gzipData(data_tar) orelse return false;
        const depend = if (std.mem.eql(u8, o.libc, "musl"))
            std.fmt.allocPrint(g_alloc, "depend = so:libc.musl-{s}.so.1\n", .{o.arch}) catch ""
        else
            "";
        const pkginfo = std.fmt.allocPrint(g_alloc, "pkgname = iftester\npkgver = 0.1a1-r0\narch = {s}\nsize = {d}\norigin = iftester\npkgdesc = iFTester\nbuilddate = {d}\npackager = iFCM\nlicense = Unlicense\n{s}datahash = {s}\n", .{ o.arch, bin_data.len, @max(0, @divTrunc(epochMs(), 1000)), depend, sha256Hex(data_gz) }) catch return false;
        const control_tar = tarArchive(&.{
            .{ .name = ".PKGINFO", .mode = 0o644, .data = pkginfo },
        }) orelse return false;
        const control_gz = gzipData(control_tar) orelse return false;
        if (!verifyGzipTar(control_gz) or !verifyGzipTar(data_gz)) {
            print("[package] alpine structural verification failed\n", .{});
            return false;
        }
        var apk: std.ArrayList(u8) = .empty;
        apk.appendSlice(g_alloc, control_gz) catch return false;
        apk.appendSlice(g_alloc, data_gz) catch return false;
        if (!verifyAlpine(apk.items, bin_data, o.arch, o.libc)) {
            print("[package] alpine structural verification failed\n", .{});
            return false;
        }
        if (!writeFileAtomic(std.fmt.allocPrint(g_alloc, "{s}/APKBUILD", .{dist}) catch "", apkbuild)) return false;
        print("[package] alpine (self-written unsigned .apk, structurally verified; install with apk add --allow-untrusted)\n", .{});
        return writePackage(std.fmt.allocPrint(g_alloc, "{s}/iFTester-v0.1a1-linux-alpine-{s}.apk", .{ dist, o.arch }) catch return false, apk.items);
    }
    if (std.mem.eql(u8, o.package, "rpm")) {
        const spec = std.fmt.allocPrint(g_alloc, "Name: iftester\nVersion: 0.1a1\nRelease: 1\nBuildArch: {s}\nSummary: iFTester\nLicense: Unlicense\n%description\niFTester\n%install\nmkdir -p %{{buildroot}}/usr/bin\ncp \"{s}\" %{{buildroot}}/usr/bin/iftester\n%files\n/usr/bin/iftester\n", .{ o.arch, shellDoubleQuoteEscape(bin) }) catch return false;
        const rpm = rpmPackage(o.arch, bin_data) orelse {
            print("[package] rpm writer or structural verification failed; no rpm produced\n", .{});
            return false;
        };
        if (!writeFileAtomic(std.fmt.allocPrint(g_alloc, "{s}/iftester.spec", .{dist}) catch "", spec)) return false;
        print("[package] rpm (self-written lead+signature+header+cpio.gz, structurally verified; not verified by rpm, unsigned)\n", .{});
        return writePackage(std.fmt.allocPrint(g_alloc, "{s}/iFTester-v0.1a1-linux-RHEL-{s}.rpm", .{ dist, o.arch }) catch return false, rpm);
    }
    print("unknown package: {s}\n", .{o.package});
    return false;
}

const Constraint = struct { name: []const u8, op: []const u8, ver: []const u8, optional: bool = false };
const ComboFile = struct {
    path: []const u8,
    provides: []const u8 = "",
    provides_version: []const u8 = "",
    requires: std.ArrayList([]const u8) = .empty,
    optional_requires: std.ArrayList([]const u8) = .empty,
    conflicts: std.ArrayList([]const u8) = .empty,
    constraints: std.ArrayList(Constraint) = .empty,
    exports: std.ArrayList([]const u8) = .empty,
    bytes: usize = 0,
    decl_error: []const u8 = "",
    content_hash: []const u8 = "",
};

// Version grammar: 1-4 numeric core parts, optional semver
// prerelease (-alpha.1) and build metadata (+build, ignored in
// comparison). Numeric identifiers have no leading zeros.
fn validVersion(v: []const u8) bool {
    if (v.len == 0 or v.len > 64) return false;
    var rest = v;
    if (std.mem.indexOfScalar(u8, rest, '+')) |at| {
        const build = rest[at + 1 ..];
        rest = rest[0..at];
        if (build.len == 0) return false;
        var ids = std.mem.splitScalar(u8, build, '.');
        while (ids.next()) |id| {
            if (id.len == 0 or id.len > 32) return false;
            for (id) |ch| if (!std.ascii.isAlphanumeric(ch) and ch != '-') return false;
        }
    }
    var core = rest;
    if (std.mem.indexOfScalar(u8, rest, '-')) |at| {
        core = rest[0..at];
        const pre = rest[at + 1 ..];
        if (pre.len == 0) return false;
        var ids = std.mem.splitScalar(u8, pre, '.');
        while (ids.next()) |id| {
            if (id.len == 0 or id.len > 16) return false;
            var numeric = true;
            for (id) |ch| {
                if (!std.ascii.isAlphanumeric(ch) and ch != '-') return false;
                if (!std.ascii.isDigit(ch)) numeric = false;
            }
            if (numeric and id.len > 1 and id[0] == '0') return false;
        }
    }
    var parts = std.mem.splitScalar(u8, core, '.');
    var n: usize = 0;
    while (parts.next()) |part| {
        n += 1;
        if (n > 4 or part.len == 0 or part.len > 6) return false;
        for (part) |ch| if (!std.ascii.isDigit(ch)) return false;
        if (part.len > 1 and part[0] == '0') return false;
    }
    return n > 0;
}

fn versionCore(v: []const u8) []const u8 {
    var end = v.len;
    if (std.mem.indexOfScalar(u8, v, '+')) |at| end = @min(end, at);
    if (std.mem.indexOfScalar(u8, v, '-')) |at| end = @min(end, at);
    return v[0..end];
}

fn versionPrerelease(v: []const u8) []const u8 {
    // A dash inside build metadata (1.0+build-x) is not a
    // prerelease separator.
    const core_end = std.mem.indexOfScalar(u8, v, '+') orelse v.len;
    const dash = std.mem.indexOfScalar(u8, v[0..core_end], '-') orelse return "";
    return v[dash + 1 .. core_end];
}

fn versionPart(v: []const u8, idx: usize) u32 {
    var parts = std.mem.splitScalar(u8, versionCore(v), '.');
    var i: usize = 0;
    while (parts.next()) |part| {
        if (i == idx) return std.fmt.parseInt(u32, part, 10) catch 0;
        i += 1;
    }
    return 0;
}

fn versionCmp(a: []const u8, b: []const u8) i32 {
    for (0..4) |i| {
        const av = versionPart(a, i);
        const bv = versionPart(b, i);
        if (av != bv) return if (av < bv) -1 else 1;
    }
    const apre = versionPrerelease(a);
    const bpre = versionPrerelease(b);
    if (apre.len == 0 and bpre.len == 0) return 0;
    if (apre.len == 0) return 1; // release > prerelease
    if (bpre.len == 0) return -1;
    var a_ids = std.mem.splitScalar(u8, apre, '.');
    var b_ids = std.mem.splitScalar(u8, bpre, '.');
    while (true) {
        const aid = a_ids.next();
        const bid = b_ids.next();
        if (aid == null and bid == null) return 0;
        if (aid == null) return -1;
        if (bid == null) return 1;
        const x = aid.?;
        const y = bid.?;
        const x_num = std.fmt.parseInt(u64, x, 10) catch null;
        const y_num = std.fmt.parseInt(u64, y, 10) catch null;
        if (x_num != null and y_num != null) {
            if (x_num.? != y_num.?) return if (x_num.? < y_num.?) -1 else 1;
        } else if (x_num != null) {
            return -1; // numeric < alphanumeric
        } else if (y_num != null) {
            return 1;
        } else {
            switch (std.mem.order(u8, x, y)) {
                .lt => return -1,
                .gt => return 1,
                .eq => {},
            }
        }
    }
}

fn constraintOk(op: []const u8, have: []const u8, want: []const u8) bool {
    const cmp = versionCmp(have, want);
    if (std.mem.eql(u8, op, ">=")) return cmp >= 0;
    if (std.mem.eql(u8, op, "<=")) return cmp <= 0;
    if (std.mem.eql(u8, op, ">")) return cmp > 0;
    if (std.mem.eql(u8, op, "<")) return cmp < 0;
    return cmp == 0;
}

// One requires token: name, name? (optional), name>=1.2 / name@1.2
// (version constraint), name?>=1.2 (optional with constraint: the
// version is checked only when a provider is selected).
fn addRequireToken(cf: *ComboFile, token: []const u8) void {
    var name = token;
    var optional = false;
    if (std.mem.endsWith(u8, name, "?")) {
        optional = true;
        name = name[0 .. name.len - 1];
    }
    const ops = [_][]const u8{ ">=", "<=", "==", ">", "<", "@" };
    for (ops) |op| {
        if (std.mem.indexOf(u8, name, op)) |at| {
            var base = name[0..at];
            const ver = name[at + op.len ..];
            if (std.mem.endsWith(u8, base, "?")) {
                optional = true;
                base = base[0 .. base.len - 1];
            }
            if (!validVersion(ver) or base.len == 0) {
                cf.decl_error = "bad version constraint in requires";
                return;
            }
            if (optional) {
                addOptionalRequire(cf, base);
            } else {
                addRequire(cf, base);
            }
            const norm_op = if (std.mem.eql(u8, op, "@")) "==" else op;
            for (cf.constraints.items) |con| {
                if (std.mem.eql(u8, con.name, base) and std.mem.eql(u8, con.op, norm_op) and
                    std.mem.eql(u8, con.ver, ver) and con.optional == optional) return;
            }
            if (cf.constraints.items.len >= 4096) {
                cf.decl_error = "too many version constraints";
                return;
            }
            cf.constraints.append(g_alloc, .{ .name = base, .op = norm_op, .ver = ver, .optional = optional }) catch { cf.decl_error = "out of memory recording declaration"; };
            return;
        }
    }
    if (optional) {
        addOptionalRequire(cf, name);
    } else {
        addRequire(cf, name);
    }
}

// A capability name becomes a Zig module name (-M<name>=path and
// @import("<name>")), so it must be a plain identifier and must not
// shadow the modules Zig itself provides.
fn validModuleName(name: []const u8) bool {
    if (name.len == 0 or name.len > 128) return false;
    if (std.mem.eql(u8, name, "root") or std.mem.eql(u8, name, "std") or std.mem.eql(u8, name, "builtin")) return false;
    for (name, 0..) |ch, i| {
        const ok = std.ascii.isAlphabetic(ch) or ch == '_' or (i > 0 and std.ascii.isDigit(ch));
        if (!ok) return false;
    }
    return true;
}

fn addRequire(cf: *ComboFile, name: []const u8) void {
    for (cf.requires.items) |r| {
        if (std.mem.eql(u8, r, name)) return;
    }
    if (cf.requires.items.len >= 4096) {
        cf.decl_error = "too many declared names";
        return;
    }
    cf.requires.append(g_alloc, name) catch { cf.decl_error = "out of memory recording declaration"; };
}

fn addOptionalRequire(cf: *ComboFile, name: []const u8) void {
    for (cf.optional_requires.items) |r| {
        if (std.mem.eql(u8, r, name)) return;
    }
    if (cf.optional_requires.items.len >= 4096) {
        cf.decl_error = "too many declared names";
        return;
    }
    cf.optional_requires.append(g_alloc, name) catch { cf.decl_error = "out of memory recording declaration"; };
}

// Blank out string/char literals and non-declaration comments while
// preserving byte offsets and newlines, so line-based declaration and
// export detection in parseDecl cannot fire inside a literal, a
// multiline string (\\ lines) or a comment. `// ifcm:` comment lines
// are kept verbatim: they are the declaration syntax itself.
fn maskNonCode(data: []const u8) []const u8 {
    const out = g_alloc.dupe(u8, data) catch {
        _ = g_alloc_failed.fetchAdd(1, .seq_cst);
        return data;
    };
    var i: usize = 0;
    var line_start = true;
    while (i < out.len) {
        const ch = out[i];
        if (ch == '\n') { line_start = true; i += 1; continue; }
        if (line_start and (ch == ' ' or ch == '\t' or ch == '\r')) { i += 1; continue; }
        if (ch == '\\' and i + 1 < out.len and out[i + 1] == '\\' and
            multilineStringAt(data, i, line_start))
        {
            while (i < out.len and out[i] != '\n') { out[i] = ' '; i += 1; }
            continue;
        }
        const at_line_start = line_start;
        line_start = false;
        if (ch == '/' and i + 1 < out.len and out[i + 1] == '/') {
            const rest = out[i..];
            const is_decl = at_line_start and std.mem.startsWith(u8, rest, "// ifcm:");
            while (i < out.len and out[i] != '\n') {
                if (!is_decl) out[i] = ' ';
                i += 1;
            }
            continue;
        }
        if (ch == '"' and i > 0 and out[i - 1] == '@') {
            i += 1;
            while (i < out.len and out[i] != '"' and out[i] != '\n') {
                if (out[i] == '\\' and i + 1 < out.len) i += 1;
                if (i < out.len) i += 1;
            }
            if (i < out.len and out[i] == '"') i += 1;
            continue;
        }
        if (ch == '"' or ch == '\'') {
            const quote = ch;
            out[i] = ' ';
            i += 1;
            while (i < out.len and out[i] != quote and out[i] != '\n') {
                if (out[i] == '\\' and i + 1 < out.len and out[i + 1] != '\n') {
                    out[i] = ' ';
                    i += 1;
                }
                if (i < out.len and out[i] != '\n') { out[i] = ' '; i += 1; }
            }
            if (i < out.len and out[i] == quote) { out[i] = ' '; i += 1; }
            continue;
        }
        i += 1;
    }
    return out;
}

// Export declaration at line start: [pub] export [threadlocal]
// (fn|var|const) NAME, with any whitespace between the words.
// NAME may be an @"..." identifier literal (escapes kept raw, so
// duplicate detection compares the same spelling).
fn parseExportName(trimmed: []const u8) ?[]const u8 {
    var rest = trimmed;
    const word = struct {
        fn take(text: *[]const u8, want: []const u8) bool {
            if (!std.mem.startsWith(u8, text.*, want)) return false;
            const after = text.*[want.len..];
            if (after.len == 0 or (after[0] != ' ' and after[0] != '\t')) return false;
            text.* = std.mem.trimStart(u8, after, " \t");
            return true;
        }
    }.take;
    _ = word(&rest, "pub");
    if (!word(&rest, "export")) return null;
    _ = word(&rest, "threadlocal");
    if (!word(&rest, "fn") and !word(&rest, "var") and !word(&rest, "const")) return null;
    if (std.mem.startsWith(u8, rest, "@\"")) {
        var i: usize = 2;
        while (i < rest.len) : (i += 1) {
            if (rest[i] == '\\') {
                i += 1;
                continue;
            }
            if (rest[i] == '"') {
                // @"if_foo" and if_foo are the same symbol; a
                // plain-identifier literal must compare equal to
                // the bare spelling or duplicates slip through.
                const raw = rest[2..i];
                if (std.mem.indexOfScalar(u8, raw, '\\') == null) return raw;
                var decoded: std.ArrayList(u8) = .empty;
                var j: usize = 0;
                while (j < raw.len) {
                    if (raw[j] == '\\' and j + 1 < raw.len) {
                        const esc = raw[j + 1];
                        if (esc == 'x' and j + 3 < raw.len) {
                            const v = std.fmt.parseInt(u8, raw[j + 2 .. j + 4], 16) catch return raw;
                            decoded.append(g_alloc, v) catch return raw;
                            j += 4;
                            continue;
                        }
                        const byte: ?u8 = switch (esc) {
                            'n' => '\n',
                            'r' => '\r',
                            't' => '\t',
                            '\\' => '\\',
                            '"' => '"',
                            '\'' => '\'',
                            else => null,
                        };
                        if (byte) |b| {
                            decoded.append(g_alloc, b) catch return raw;
                            j += 2;
                            continue;
                        }
                        return raw;
                    }
                    decoded.append(g_alloc, raw[j]) catch return raw;
                    j += 1;
                }
                return decoded.items;
            }
        }
        return null;
    }
    const stop = std.mem.indexOfAny(u8, rest, "([: \t=;") orelse rest.len;
    if (stop == 0) return null;
    return rest[0..stop];
}

fn parseDecl(path: []const u8) ComboFile {
    const failed_before = g_alloc_failed.load(.seq_cst);
    var cf = ComboFile{ .path = path };
    if (statInfo(path)) |info| {
        cf.bytes = @intCast(@min(info.size, std.math.maxInt(usize)));
        if (info.size > 64 * 1024 * 1024) {
            cf.decl_error = "part file over 64MB";
            return cf;
        }
    }
    const raw_data_full = readFile(path) orelse {
        cf.decl_error = "unreadable part file";
        return cf;
    };
    const raw_data = if (std.mem.startsWith(u8, raw_data_full, "\xef\xbb\xbf"))
        raw_data_full[3..]
    else
        raw_data_full;
    cf.bytes = raw_data_full.len;
    cf.content_hash = sha256Hex(raw_data_full);
    if (cf.content_hash.len != 64 and cf.decl_error.len == 0) {
        cf.decl_error = "content hash failed (out of memory)";
    }
    const data = maskNonCode(raw_data);
    var lines = std.mem.splitScalar(u8, data, '\n');
    while (lines.next()) |raw_line| {
        const trimmed = std.mem.trim(u8, raw_line, " \t\r");
        if (!std.mem.startsWith(u8, trimmed, "// ifcm:") and
            std.mem.startsWith(u8, trimmed, "//") and
            std.mem.indexOf(u8, trimmed, "ifcm:") != null and
            std.mem.indexOf(u8, trimmed, "ifcm:").? <= 4 and cf.decl_error.len == 0)
        {
            // Near-miss declaration comment (//ifcm:, /// ifcm:)
            // is a typo, not a comment.
            cf.decl_error = "malformed ifcm declaration comment (want exactly '// ifcm:')";
        }
        if (std.mem.startsWith(u8, trimmed, "// ifcm:")) {
            // Token grammar: whitespace-separated key=value tokens
            // in any order. A key inside another word or a note
            // (xprovides=, note="requires=y") is not a declaration.
            var tokens = std.mem.tokenizeAny(u8, trimmed["// ifcm:".len..], " \t\r");
            var saw_key = false;
            while (tokens.next()) |token| {
                if (std.mem.startsWith(u8, token, "provides=")) {
                    saw_key = true;
                    const value = token["provides=".len..];
                    if (std.mem.endsWith(u8, value, ",")) cf.decl_error = "provides= ends with a comma";
                    var name = value;
                    var ver: []const u8 = "";
                    if (std.mem.indexOfScalar(u8, value, '@')) |at| {
                        name = value[0..at];
                        ver = value[at + 1 ..];
                        if (!validVersion(ver)) cf.decl_error = "bad provides version";
                    }
                    if (name.len == 0) {
                        cf.decl_error = "provides= with no name";
                    } else if (cf.provides.len > 0 and (!std.mem.eql(u8, cf.provides, name) or !std.mem.eql(u8, cf.provides_version, ver))) {
                        cf.decl_error = "conflicting provides declarations";
                    } else {
                        cf.provides = name;
                        cf.provides_version = ver;
                    }
                } else if (std.mem.startsWith(u8, token, "requires=")) {
                    saw_key = true;
                    var it = std.mem.splitScalar(u8, token["requires=".len..], ',');
                    var any_req = false;
                    while (it.next()) |r| {
                        if (r.len == 0) {
                            cf.decl_error = "empty name in requires=";
                        } else {
                            addRequireToken(&cf, r);
                        }
                        any_req = true;
                    }
                    if (!any_req) cf.decl_error = "requires= with no names";
                } else if (std.mem.startsWith(u8, token, "conflicts=")) {
                    saw_key = true;
                    var it = std.mem.splitScalar(u8, token["conflicts=".len..], ',');
                    var any_conf = false;
                    while (it.next()) |r| {
                        if (r.len == 0) {
                            cf.decl_error = "empty name in conflicts=";
                            any_conf = true;
                            continue;
                        }
                        var dup = false;
                        for (cf.conflicts.items) |x| if (std.mem.eql(u8, x, r)) { dup = true; };
                        if (!dup) {
                            if (cf.conflicts.items.len >= 4096) {
                                cf.decl_error = "too many declared names";
                            } else {
                                cf.conflicts.append(g_alloc, r) catch { cf.decl_error = "out of memory recording declaration"; };
                            }
                        }
                        any_conf = true;
                    }
                    if (!any_conf) cf.decl_error = "conflicts= with no names";
                } else {
                    cf.decl_error = "unknown token in ifcm declaration";
                }
            }
            if (!saw_key and cf.decl_error.len == 0) cf.decl_error = "empty ifcm declaration";
            continue;
        }
        if (parseExportName(trimmed)) |exp| {
            if (cf.exports.items.len >= 4096) {
                cf.decl_error = "too many exports";
            } else {
                cf.exports.append(g_alloc, exp) catch { cf.decl_error = "out of memory recording declaration"; };
            }
        }
    }
    // Named imports are effective requirements even when the
    // declaration forgot them. The scanner skips comments and
    // string literals, so only real imports count.
    for (scanImports(raw_data).items) |imp| {
        if (imp.embed) continue;
        const rel = imp.rel;
        if (rel.len == 0 or std.mem.indexOfScalar(u8, rel, '/') != null) continue;
        if (std.mem.endsWith(u8, rel, ".zig")) continue;
        if (std.mem.eql(u8, rel, "std") or std.mem.eql(u8, rel, "builtin") or std.mem.eql(u8, rel, "root")) continue;
        addRequire(&cf, rel);
    }
    if (g_alloc_failed.load(.seq_cst) != failed_before and cf.decl_error.len == 0) {
        cf.decl_error = "dependency scan incomplete (out of memory or bad import escape)";
    }
    if (cf.provides.len > 0 and !validModuleName(cf.provides)) {
        cf.decl_error = "provides is not a valid module name";
    }
    if (cf.requires.items.len > 4096 or cf.optional_requires.items.len > 4096 or
        cf.conflicts.items.len > 4096) cf.decl_error = "too many declared names";
    for (cf.requires.items) |req| {
        if (!validModuleName(req)) cf.decl_error = "requires is not a valid module name";
        if (cf.provides.len > 0 and std.mem.eql(u8, req, cf.provides)) {
            cf.decl_error = "part requires its own capability";
        }
    }
    for (cf.optional_requires.items) |req| {
        if (!validModuleName(req)) cf.decl_error = "optional requires is not a valid module name";
        if (cf.provides.len > 0 and std.mem.eql(u8, req, cf.provides)) {
            cf.decl_error = "part optionally requires its own capability";
        }
    }
    for (cf.conflicts.items) |cap| {
        if (!validModuleName(cap)) cf.decl_error = "conflicts is not a valid module name";
        if (cf.provides.len > 0 and std.mem.eql(u8, cap, cf.provides)) {
            cf.decl_error = "part conflicts with its own capability";
        }
    }
    return cf;
}

fn providerMap(files: []ComboFile) std.StringHashMap(usize) {
    var map = std.StringHashMap(usize).init(g_alloc);
    for (files, 0..) |f, i| {
        if (f.provides.len == 0) continue;
        if (!map.contains(f.provides)) map.put(f.provides, i) catch { _ = g_alloc_failed.fetchAdd(1, .seq_cst); };
    }
    return map;
}

const max_combo_parts: usize = 2048;

fn comboResolve(files: []ComboFile, budget: usize) bool {
    const failed_before = g_alloc_failed.load(.seq_cst);
    var total: usize = 0;
    for (files) |f| total +|= f.bytes;
    print("combo: {d} file(s), {d} bytes, budget {d}\n", .{ files.len, total, budget });
    if (files.len > max_combo_parts) {
        print("combo: {d} parts exceeds the {d}-part combination cap; select a smaller subset\n", .{ files.len, max_combo_parts });
        return false;
    }
    if (total > budget) {
        print("combo: dependency budget exceeded\n", .{});
        return false;
    }
    const providers = providerMap(files);
    if (g_alloc_failed.load(.seq_cst) != failed_before) {
        print("combo: provider map incomplete (out of memory)\n", .{});
        return false;
    }
    var ok = true;
    for (files) |f| {
        if (f.decl_error.len > 0) {
            print("combo: bad declaration in {s}: {s} (provides '{s}')\n", .{ f.path, f.decl_error, f.provides });
            ok = false;
        }
        if (!fileExists(f.path)) {
            print("combo: selected file does not exist: {s}\n", .{f.path});
            ok = false;
        }
        for (f.requires.items) |req| {
            if (!providers.contains(req)) {
                print("combo: missing capability '{s}' required by {s} (select a provider or disable that part)\n", .{ req, f.path });
                ok = false;
            }
        }
        for (f.constraints.items) |con| {
            if (providers.get(con.name)) |pi| {
                const have = files[pi].provides_version;
                if (have.len == 0) {
                    print("combo: {s} requires {s}{s}{s} but provider {s} declares no version\n", .{ f.path, con.name, con.op, con.ver, files[pi].path });
                    ok = false;
                } else if (!constraintOk(con.op, have, con.ver)) {
                    print("combo: {s} requires {s}{s}{s} but provider {s} is version {s}\n", .{ f.path, con.name, con.op, con.ver, files[pi].path, have });
                    ok = false;
                }
            }
        }
        for (f.conflicts.items) |cap| {
            if (providers.get(cap)) |pi| {
                print("combo: {s} conflicts with capability '{s}' provided by {s}\n", .{ f.path, cap, files[pi].path });
                ok = false;
            }
        }
        // Glue roots and libroot pull the whole core into one object;
        // in an archive that duplicates every core export. They are
        // shared-library roots for `bindings`, not combo parts.
        if (std.mem.eql(u8, f.provides, "libroot") or std.mem.endsWith(u8, f.provides, "_root")) {
            print("combo: {s} (provides '{s}') is a shared-library root, not an archive part; select the parts it wraps instead\n", .{ f.path, f.provides });
            ok = false;
        }
    }
    // Same file selected twice through aliases (symlink/hard
    // link/different spelling) would compile twice into the
    // archive; lexical dedupe upstream cannot see it.
    var seen_inodes = std.StringHashMap([]const u8).init(g_alloc);
    for (files) |f| {
        if (statInfo(f.path)) |info| {
            if (info.ino == 0) continue;
            const key = std.fmt.allocPrint(g_alloc, "{d}:{d}", .{ info.dev, info.ino }) catch {
                ok = false;
                continue;
            };
            if (seen_inodes.get(key)) |other| {
                print("combo: same file selected twice: {s} and {s}\n", .{ other, f.path });
                ok = false;
            } else {
                seen_inodes.put(key, f.path) catch {
                    ok = false;
                };
            }
        }
    }
    // Duplicate providers make the combination ambiguous.
    var seen_provides = std.StringHashMap([]const u8).init(g_alloc);
    for (files) |f| {
        if (f.provides.len == 0) continue;
        if (seen_provides.get(f.provides)) |other| {
            print("combo: duplicate capability '{s}' provided by {s} and {s}\n", .{ f.provides, other, f.path });
            ok = false;
        } else {
            seen_provides.put(f.provides, f.path) catch {
                ok = false;
            };
        }
    }
    // Duplicate C exports across (or within) selected parts would
    // collide in the archive: each part is compiled as its own
    // root, and a named import also inlines the provider's
    // exports. Catch it here with both file names instead of a
    // linker error.
    var seen_exports = std.StringHashMap([]const u8).init(g_alloc);
    for (files) |f| {
        for (f.exports.items) |exp| {
            if (seen_exports.get(exp)) |other| {
                print("combo: duplicate export '{s}' in {s} and {s}\n", .{ exp, other, f.path });
                ok = false;
            } else {
                seen_exports.put(exp, f.path) catch {
                    ok = false;
                };
            }
        }
    }
    // Full cycle detection over provides->requires edges (DFS colors).
    const colors = g_alloc.alloc(u8, files.len) catch return false;
    @memset(colors, 0);
    for (files, 0..) |_, fi| {
        if (!comboDfs(files, &providers, colors, fi)) ok = false;
    }
    return ok;
}

fn comboDfs(files: []ComboFile, providers: *const std.StringHashMap(usize), colors: []u8, start_idx: usize) bool {
    if (colors[start_idx] == 2) return true;
    const Frame = struct { idx: usize, next_req: usize };
    var stack: std.ArrayList(Frame) = .empty;
    var ok = true;
    colors[start_idx] = 1;
    stack.append(g_alloc, .{ .idx = start_idx, .next_req = 0 }) catch return false;
    while (stack.items.len > 0) {
        const top = &stack.items[stack.items.len - 1];
        if (top.next_req >= files[top.idx].requires.items.len + files[top.idx].optional_requires.items.len) {
            colors[top.idx] = 2;
            _ = stack.pop();
            continue;
        }
        const req = if (top.next_req < files[top.idx].requires.items.len)
            files[top.idx].requires.items[top.next_req]
        else
            files[top.idx].optional_requires.items[top.next_req - files[top.idx].requires.items.len];
        top.next_req += 1;
        if (providers.get(req)) |gi| {
            if (colors[gi] == 1) {
                print("combo: cycle involving {s} (provides '{s}')\n", .{ files[gi].path, files[gi].provides });
                ok = false;
            } else if (colors[gi] == 0) {
                colors[gi] = 1;
                stack.append(g_alloc, .{ .idx = gi, .next_req = 0 }) catch return false;
            }
        }
    }
    return ok;
}
fn sanitize(path: []const u8) []const u8 {
    const out = g_alloc.dupe(u8, path) catch {
        _ = g_alloc_failed.fetchAdd(1, .seq_cst);
        return "";
    };
    for (out) |*ch| {
        if (!std.ascii.isAlphanumeric(ch.*)) ch.* = '_';
    }
    var h = std.crypto.hash.sha2.Sha256.init(.{});
    h.update(normalizePath(path));
    var d: [32]u8 = undefined;
    h.final(&d);
    const hex = std.fmt.bytesToHex(d, .lower);
    const stem = if (out.len > 120) out[out.len - 120 ..] else out;
    return std.fmt.allocPrint(g_alloc, "{s}-{s}", .{ stem, hex[0..16] }) catch {
        _ = g_alloc_failed.fetchAdd(1, .seq_cst);
        return "";
    };
}

fn knownProvider(cap: []const u8) ?[]const u8 {
    const table = [_][2][]const u8{
        .{ "abi", "iF/abi.zig" },
        .{ "illca", "iF/illca/illca.zig" },
        .{ "fin", "iF/Fin/fin.zig" },
        .{ "template", "iF/template.zig" },
        .{ "api", "iF/api.zig" },
        .{ "libroot", "iF/libroot.zig" },
        .{ "ifcore_jni", "iF/bindings/ifcore_jni.zig" },
        .{ "ifcore_nif", "iF/bindings/ifcore_nif.zig" },
        .{ "ifcore_nif_elixir", "iF/bindings/ifcore_nif_elixir.zig" },
        .{ "ifcore_napi", "iF/bindings/ifcore_napi.zig" },
        .{ "ifcore_ocaml_stub", "iF/bindings/ifcore_ocaml_stub.zig" },
        .{ "ifcore_jni_root", "iF/bindings/ifcore_jni_root.zig" },
        .{ "ifcore_nif_root", "iF/bindings/ifcore_nif_root.zig" },
        .{ "ifcore_nif_elixir_root", "iF/bindings/ifcore_nif_elixir_root.zig" },
        .{ "ifcore_napi_root", "iF/bindings/ifcore_napi_root.zig" },
        .{ "ifcore_r", "iF/bindings/ifcore_r.zig" },
        .{ "ifcore_r_root", "iF/bindings/ifcore_r_root.zig" },
        .{ "ifcore_partinfo_wrap", "iF/bindings/ifcore_partinfo_wrap.zig" },
    };
    for (table) |row| {
        if (std.mem.eql(u8, row[0], cap)) {
            return std.fmt.allocPrint(g_alloc, "{s}/{s}", .{ g_root, row[1] }) catch {
                // OOM must not read as "unknown capability": the
                // caller would discover/report the wrong cause.
                _ = g_alloc_failed.fetchAdd(1, .seq_cst);
                return null;
            };
        }
    }
    return null;
}

fn collectClosure(files: []ComboFile, providers: *const std.StringHashMap(usize), idx: usize, seen: []bool) void {
    var stack: std.ArrayList(usize) = .empty;
    stack.append(g_alloc, idx) catch {
        _ = g_alloc_failed.fetchAdd(1, .seq_cst);
        return;
    };
    while (stack.pop()) |cur| {
        if (seen[cur]) continue;
        seen[cur] = true;
        for (files[cur].requires.items) |req| {
            if (providers.get(req)) |pi| stack.append(g_alloc, pi) catch {
                _ = g_alloc_failed.fetchAdd(1, .seq_cst);
            };
        }
        for (files[cur].optional_requires.items) |req| {
            if (providers.get(req)) |pi| stack.append(g_alloc, pi) catch {
                _ = g_alloc_failed.fetchAdd(1, .seq_cst);
            };
        }
    }
}

// Build the -M/--dep argument string for compiling files[root_idx]
// as the root module. Every capability in its dependency closure
// (abi, illca, fin, api, template, glue, custom parts) becomes a
// named module pointing at the selected provider file, so a part
// may @import any selected capability, not only abi. Each module
// is given the union of its closure's capabilities as deps: files
// pulled in by path import share their importer's module, so a
// helper's named import must resolve in that module too.
fn moduleArgs(files: []ComboFile, providers: *const std.StringHashMap(usize), root_idx: usize) []const u8 {
    var out: std.ArrayList(u8) = .empty;
    const closure = g_alloc.alloc(bool, files.len) catch {
        _ = g_alloc_failed.fetchAdd(1, .seq_cst);
        return "";
    };
    @memset(closure, false);
    collectClosure(files, providers, root_idx, closure);
    var order: std.ArrayList(usize) = .empty;
    order.append(g_alloc, root_idx) catch {
        _ = g_alloc_failed.fetchAdd(1, .seq_cst);
    };
    for (files, 0..) |_, i| {
        if (closure[i] and i != root_idx) order.append(g_alloc, i) catch {
            _ = g_alloc_failed.fetchAdd(1, .seq_cst);
        };
    }
    for (order.items) |mi| {
        // Deps of module mi are exactly its dependency closure
        // minus itself: every closure member was reached through
        // a requires/optional edge from inside the closure, and
        // every needed provider is in the closure by construction.
        const sub = g_alloc.alloc(bool, files.len) catch {
            _ = g_alloc_failed.fetchAdd(1, .seq_cst);
            continue;
        };
        @memset(sub, false);
        collectClosure(files, providers, mi, sub);
        for (files, 0..) |g, gi| {
            if (g.provides.len == 0 or gi == mi or !sub[gi]) continue;
            out.appendSlice(g_alloc, " --dep ") catch {
                _ = g_alloc_failed.fetchAdd(1, .seq_cst);
            };
            out.appendSlice(g_alloc, g.provides) catch {
                _ = g_alloc_failed.fetchAdd(1, .seq_cst);
            };
        }
        const mod_name = if (mi == root_idx) "root" else files[mi].provides;
        const mod_arg = std.fmt.allocPrint(g_alloc, " -M{s}={s}", .{ mod_name, shellQuote(files[mi].path) }) catch {
            _ = g_alloc_failed.fetchAdd(1, .seq_cst);
            continue;
        };
        out.appendSlice(g_alloc, mod_arg) catch {
            _ = g_alloc_failed.fetchAdd(1, .seq_cst);
        };
    }
    return out.items;
}


// Arbitrary-project part discovery: any directory tree of .zig
// files with `// ifcm: provides=...` declarations is a part pool,
// not only the iF tree. Build/cache output is excluded so stale
// copies cannot shadow real parts. Results are memoized in-process
// and cached in an index file validated by directory mtimes plus
// per-file mtime/size; a corrupt or stale index falls back to a
// full rescan, never to wrong data.
const DeclEntry = struct {
    path: []const u8,
    provides: []const u8 = "",
    provides_version: []const u8 = "",
    requires: std.ArrayList([]const u8) = .empty,
    optional_requires: std.ArrayList([]const u8) = .empty,
    conflicts: std.ArrayList([]const u8) = .empty,
    constraints: std.ArrayList(Constraint) = .empty,
    exports: std.ArrayList([]const u8) = .empty,
    decl_error: []const u8 = "",
    bytes: usize = 0,
    content_hash: []const u8 = "",
};

// Exclusion is relative to the scanned directory: .git/.zig-cache/
// zig-out/.ifcm-cache are excluded at any depth, while dist/objs/
// cache-* only at the top level (a part folder literally named
// "dist" deeper in an arbitrary project, or scanned directly,
// stays visible).
fn isExcludedRel(rel: []const u8) bool {
    var it = std.mem.splitScalar(u8, rel, '/');
    var first = true;
    while (it.next()) |seg| {
        if (std.mem.eql(u8, seg, ".git") or std.mem.eql(u8, seg, ".zig-cache") or
            std.mem.eql(u8, seg, "zig-out") or std.mem.eql(u8, seg, ".ifcm-cache")) return true;
        if (first and (std.mem.eql(u8, seg, "dist") or std.mem.eql(u8, seg, "objs") or
            std.mem.startsWith(u8, seg, "cache-"))) return true;
        first = false;
    }
    return false;
}

fn relToDir(dir: []const u8, path: []const u8) []const u8 {
    const nd = normalizePath(dir);
    const np = normalizePath(path);
    if (std.mem.eql(u8, nd, ".")) return np;
    if (std.mem.startsWith(u8, np, nd) and np.len > nd.len and np[nd.len] == '/') return np[nd.len + 1 ..];
    return np;
}

const max_discover_entries: usize = 100_000;

// One find(1) walk with build-output directories pruned (not merely
// filtered afterwards, which still walked every cache tree).
// Symlinked files count; symlinked directories are not followed
// (find's default), so a part pool behind a directory symlink must
// be named directly.
fn findPatternEscape(text: []const u8) ?[]const u8 {
    var out: std.ArrayList(u8) = .empty;
    for (text) |ch| {
        if (std.mem.indexOfScalar(u8, "\\*?[]", ch) != null) out.append(g_alloc, '\\') catch return null;
        out.append(g_alloc, ch) catch return null;
    }
    return out.items;
}

fn findList(dir_in: []const u8, dirs_only: bool) ?std.ArrayList([]const u8) {
    if (dir_in.len == 0) return null;
    const dir = if (dir_in.len > 1 and std.mem.endsWith(u8, dir_in, "/"))
        dir_in[0 .. dir_in.len - 1]
    else
        dir_in;
    const what = if (dirs_only) "-type d" else "\\( -type f -o -type l \\) -name '*.zig'";
    // .git/.zig-cache/zig-out/.ifcm-cache are pruned at any depth;
    // dist/objs/cache-* only directly under the scanned directory,
    // so a part folder with one of those names deeper in an
    // arbitrary project (or scanned directly) stays visible.
    const base = findPatternEscape(if (std.mem.eql(u8, dir, "/")) "" else dir) orelse return null;
    // Trailing slash makes find descend into a symlinked scan
    // root instead of listing the link itself and finding nothing.
    const find_root = if (std.mem.endsWith(u8, dir, "/")) dir else std.fmt.allocPrint(g_alloc, "{s}/", .{dir}) catch return null;
    const cmd = std.fmt.allocPrint(g_alloc, "find {s} -mindepth 1 \\( -type d \\( -name .git -o -name .zig-cache -o -name zig-out -o -name .ifcm-cache -o -path {s} -o -path {s} -o -path {s} \\) \\) -prune -o {s} -print0 2>/dev/null", .{
        shellQuote(find_root),
        shellQuote(std.fmt.allocPrint(g_alloc, "{s}/dist", .{base}) catch return null),
        shellQuote(std.fmt.allocPrint(g_alloc, "{s}/objs", .{base}) catch return null),
        shellQuote(std.fmt.allocPrint(g_alloc, "{s}/cache-*", .{base}) catch return null),
        what,
    }) catch return null;
    const z = std.fmt.allocPrintSentinel(g_alloc, "{s}", .{cmd}, 0) catch return null;
    var fds: [2]c_int = .{ -1, -1 };
    if (c.pipe(&fds) != 0) return null;
    const pid = c.fork();
    if (pid < 0) {
        _ = c.close(fds[0]);
        _ = c.close(fds[1]);
        return null;
    }
    if (pid == 0) {
        _ = c.setsid();
        _ = c.dup2(fds[1], 1);
        _ = c.close(fds[0]);
        _ = c.close(fds[1]);
        _ = c.execl("/bin/sh", "sh", "-c", z.ptr, null);
        c._exit(127);
    }
    _ = c.close(fds[1]);
    const deadline: i64 = if (g_find_timeout_ms > 0) nowMs() + g_find_timeout_ms else 0;
    var data: std.ArrayList(u8) = .empty;
    var chunk: [8192]u8 = undefined;
    var over = false;
    var timed_out = false;
    var read_failed = false;
    var io_errors: usize = 0;
    while (true) {
        var wait_ms: c_int = -1;
        if (deadline > 0) {
            const remain = deadline - nowMs();
            if (remain <= 0) { timed_out = true; break; }
            wait_ms = @intCast(@min(remain, 60_000));
        }
        var pfd = c.PollFd{ .fd = fds[0], .events = 1, .revents = 0 };
        const ready = c.poll(&pfd, 1, wait_ms);
        if (ready == 0) { timed_out = true; break; }
        if (ready < 0) {
            io_errors += 1;
            if (io_errors > 1000) { read_failed = true; break; }
            continue;
        }
        const n = c.read(fds[0], &chunk, chunk.len);
        if (n == 0) break;
        if (n < 0) {
            io_errors += 1;
            if (io_errors > 1000) { read_failed = true; break; }
            continue;
        }
        io_errors = 0;
        const got: usize = @intCast(n);
        if (data.items.len + got > 32 * 1024 * 1024) {
            over = true;
            break;
        }
        data.appendSlice(g_alloc, chunk[0..got]) catch {
            over = true;
            break;
        };
    }
    _ = c.close(fds[0]);
    if (timed_out or over or read_failed) {
        _ = c.kill(-pid, 9);
        _ = c.kill(pid, 9);
    }
    var status: c_int = 0;
    _ = c.waitpid(pid, &status, 0);
    if (timed_out) {
        print("discover: scan of {s} timed out after {d}ms (IFCM_FIND_TIMEOUT_MS, 0 = no timeout)\n", .{ dir, g_find_timeout_ms });
        return null;
    }
    if (over) {
        print("discover: scan of {s} exceeds size cap; narrow the directory\n", .{dir});
        return null;
    }
    if (read_failed or status != 0) return null;
    var out: std.ArrayList([]const u8) = .empty;
    var seen = std.StringHashMap(void).init(g_alloc);
    var it = std.mem.splitScalar(u8, data.items, 0);
    while (it.next()) |path| {
        if (path.len == 0) continue;
        if (path.len > 4096) {
            print("discover: path over 4096 bytes under {s}; refusing scan\n", .{dir});
            return null;
        }
        const norm = normalizePath(path);
        if (isExcludedRel(relToDir(dir, norm))) continue;
        if (seen.contains(norm)) continue;
        seen.put(g_alloc.dupe(u8, norm) catch return null, {}) catch return null;
        out.append(g_alloc, g_alloc.dupe(u8, norm) catch return null) catch return null;
        if (out.items.len > max_discover_entries) {
            print("discover: more than {d} entries under {s}; narrow the directory\n", .{ max_discover_entries, dir });
            return null;
        }
    }
    std.sort.block([]const u8, out.items, {}, struct {
        fn lt(_: void, a: []const u8, b: []const u8) bool {
            return std.mem.order(u8, a, b) == .lt;
        }
    }.lt);
    return out;
}

const DirStamp = struct { path: []const u8, mtime_ns: i128 };

fn dirStamps(dir: []const u8) ?std.ArrayList(DirStamp) {
    var stamps: std.ArrayList(DirStamp) = .empty;
    const root_info = statInfo(dir) orelse return null;
    if (root_info.mode & 0o170000 != 0o040000) return null;
    stamps.append(g_alloc, .{ .path = normalizePath(dir), .mtime_ns = root_info.mtime_ns }) catch return null;
    const dirs = findList(dir, true) orelse return null;
    for (dirs.items) |d| {
        const info = statInfo(d) orelse return null;
        stamps.append(g_alloc, .{ .path = d, .mtime_ns = info.mtime_ns }) catch return null;
    }
    return stamps;
}

fn scanEntries(dir: []const u8) ?std.ArrayList(DeclEntry) {
    const paths = findList(dir, false) orelse return null;
    var entries: std.ArrayList(DeclEntry) = .empty;
    for (paths.items) |path| {
        const cf = parseDecl(path);
        var entry = DeclEntry{
            .path = path,
            .provides = cf.provides,
            .provides_version = cf.provides_version,
            .decl_error = cf.decl_error,
            .bytes = cf.bytes,
            .content_hash = cf.content_hash,
        };
        for (cf.requires.items) |r| entry.requires.append(g_alloc, r) catch { entry.decl_error = "out of memory recording declaration"; };
        for (cf.optional_requires.items) |r| entry.optional_requires.append(g_alloc, r) catch { entry.decl_error = "out of memory recording declaration"; };
        for (cf.conflicts.items) |r| entry.conflicts.append(g_alloc, r) catch { entry.decl_error = "out of memory recording declaration"; };
        for (cf.constraints.items) |con| entry.constraints.append(g_alloc, con) catch { entry.decl_error = "out of memory recording declaration"; };
        for (cf.exports.items) |x| entry.exports.append(g_alloc, x) catch { entry.decl_error = "out of memory recording declaration"; };
        if (entry.decl_error.len == 0 and statInfo(path) == null and !fileExists(path)) {
            entry.decl_error = "unreadable";
        }
        entries.append(g_alloc, entry) catch return null;
    }
    return entries;
}

fn discoverIndexPath(dir: []const u8) ?[]const u8 {
    if (envFlagEnabled("IFCM_NO_INDEX")) return null;
    if (c.getenv("IFCM_INDEX_DIR")) |env_dir| {
        const base = std.mem.span(env_dir);
        // Empty would form "/discover-..." at the filesystem root;
        // control characters would forge index/log lines.
        if (base.len == 0) return null;
        for (base) |ch| if (ch < 0x20 or ch == 0x7f) return null;
        var h = std.crypto.hash.sha2.Sha256.init(.{});
        h.update(normalizePath(dir));
        var d: [32]u8 = undefined;
        h.final(&d);
        const hex = std.fmt.bytesToHex(d, .lower);
        return std.fmt.allocPrint(g_alloc, "{s}/discover-{s}.txt", .{ base, hex[0..16] }) catch null;
    }
    return std.fmt.allocPrint(g_alloc, "{s}/.ifcm-cache/discover-index.txt", .{dir}) catch null;
}

fn indexFieldOk(text: []const u8) bool {
    return std.mem.indexOfAny(u8, text, "\t\n\r") == null;
}

const max_index_bytes: usize = 16 * 1024 * 1024;
const max_index_field: usize = 4096;
const max_index_names: usize = 4096;

fn writeDiscoverIndex(dir: []const u8, entries: []DeclEntry) void {
    if (entries.len > max_discover_entries) return;
    // A scan that ran out of memory recorded decl_errors that a
    // rescan would not reproduce; do not persist them by hash.
    for (entries) |e| {
        if (std.mem.indexOf(u8, e.decl_error, "out of memory") != null) return;
    }
    const index_path = discoverIndexPath(dir) orelse return;
    const stamps = dirStamps(dir) orelse return;
    var body: std.ArrayList(u8) = .empty;
    if (!indexFieldOk(normalizePath(dir)) or normalizePath(dir).len > max_index_field) return;
    if (stamps.items.len > max_discover_entries) return;
    body.appendSlice(g_alloc, std.fmt.allocPrint(g_alloc, "ifcm-discover-index-v4\t{s}\t{d}\t{d}\n", .{ normalizePath(dir), stamps.items.len, entries.len }) catch return) catch return;
    for (stamps.items) |st| {
        if (!indexFieldOk(st.path) or st.path.len > max_index_field) return;
        body.appendSlice(g_alloc, std.fmt.allocPrint(g_alloc, "D\t{d}\t{s}\n", .{ st.mtime_ns, st.path }) catch return) catch return;
        if (body.items.len > max_index_bytes) return;
    }
    for (entries) |e| {
        const info = statInfo(e.path) orelse return;
        if (!indexFieldOk(e.path) or !indexFieldOk(e.provides) or !indexFieldOk(e.decl_error)) return;
        if (e.path.len > max_index_field or e.provides.len > 128 or e.decl_error.len > 256) return;
        if (e.requires.items.len + e.optional_requires.items.len + e.constraints.items.len > max_index_names) return;
        if (e.exports.items.len > max_index_names or e.conflicts.items.len > max_index_names) return;
        var req_csv: std.ArrayList(u8) = .empty;
        var req_count: usize = 0;
        // Every constraint is its own token: a>=1.0,a<2.0 must
        // round-trip both bounds, not just the last one written.
        const ReqToken = struct { name: []const u8, optional: bool };
        var plain: std.ArrayList(ReqToken) = .empty;
        // A plain token is needed exactly when no constraint of
        // the same optional-ness recreates that edge: required
        // plus optional-constrained keeps both tokens.
        for (e.requires.items) |r| {
            var recreated = false;
            for (e.constraints.items) |con| {
                if (!con.optional and std.mem.eql(u8, con.name, r)) recreated = true;
            }
            if (!recreated) plain.append(g_alloc, .{ .name = r, .optional = false }) catch return;
        }
        for (e.optional_requires.items) |r| {
            var recreated = false;
            for (e.constraints.items) |con| {
                if (con.optional and std.mem.eql(u8, con.name, r)) recreated = true;
            }
            if (!recreated) plain.append(g_alloc, .{ .name = r, .optional = true }) catch return;
        }
        for (plain.items) |item| {
            const token = if (item.optional)
                std.fmt.allocPrint(g_alloc, "{s}?", .{item.name}) catch return
            else
                item.name;
            if (token.len > 224 or !indexFieldOk(token) or std.mem.indexOfScalar(u8, token, ',') != null) return;
            if (req_count > 0) req_csv.append(g_alloc, ',') catch return;
            req_csv.appendSlice(g_alloc, token) catch return;
            req_count += 1;
        }
        for (e.constraints.items) |con| {
            const token = std.fmt.allocPrint(g_alloc, "{s}{s}{s}{s}", .{ con.name, if (con.optional) "?" else "", con.op, con.ver }) catch return;
            if (token.len > 224 or !indexFieldOk(token) or std.mem.indexOfScalar(u8, token, ',') != null) return;
            if (req_count > 0) req_csv.append(g_alloc, ',') catch return;
            req_csv.appendSlice(g_alloc, token) catch return;
            req_count += 1;
        }
        if (req_csv.items.len > max_index_field * 4) return;
        var conf_csv: std.ArrayList(u8) = .empty;
        for (e.conflicts.items, 0..) |r, ri| {
            if (r.len > 128 or !indexFieldOk(r) or std.mem.indexOfScalar(u8, r, ',') != null) return;
            if (ri > 0) conf_csv.append(g_alloc, ',') catch return;
            conf_csv.appendSlice(g_alloc, r) catch return;
        }
        if (!indexFieldOk(e.provides_version) or e.provides_version.len > 64) return;
        if (e.content_hash.len != 64) return;
        var exp_csv: std.ArrayList(u8) = .empty;
        for (e.exports.items, 0..) |x, xi| {
            if (x.len > 256 or !indexFieldOk(x) or std.mem.indexOfScalar(u8, x, ',') != null) return;
            if (xi > 0) exp_csv.append(g_alloc, ',') catch return;
            exp_csv.appendSlice(g_alloc, x) catch return;
        }
        body.appendSlice(g_alloc, std.fmt.allocPrint(g_alloc, "F\t{d}\t{d}\t{d}\t{d}\t{s}\t{s}\t{s}\t{s}\t{s}\t{d}\t{s}\t{s}\t{s}\n", .{ info.mtime_ns, info.size, info.dev, info.ino, e.provides, e.provides_version, conf_csv.items, req_csv.items, exp_csv.items, e.bytes, e.decl_error, e.content_hash, e.path }) catch return) catch return;
        if (body.items.len > max_index_bytes) return;
    }
    const parent = std.fs.path.dirname(index_path) orelse ".";
    if (!runCmd(std.fmt.allocPrint(g_alloc, "mkdir -p {s}", .{shellQuote(parent)}) catch return)) {
        print("[discover] note: cannot create index dir {s}; continuing without index\n", .{parent});
        return;
    }
    lockSpin(&g_write_lock);
    const wrote = writeFileAtomic(index_path, body.items);
    unlockSpin(&g_write_lock);
    if (!wrote) {
        print("[discover] note: cannot write index {s}; continuing without index\n", .{index_path});
    }
}

// Reuse only when every directory stamp and every file mtime/size
// still matches: a created/deleted/renamed file changes its parent
// directory stamp, a modified file changes its own stamp. Content
// changed while preserving both mtime and size is not detected
// (same limitation as make); IFCM_NO_INDEX=1 forces a rescan.
fn pathUnderDir(dir: []const u8, path: []const u8) bool {
    const base = normalizePath(dir);
    const norm = normalizePath(path);
    if (std.mem.eql(u8, base, ".")) {
        return norm.len > 0 and norm[0] != '/' and !std.mem.startsWith(u8, norm, "../");
    }
    if (std.mem.eql(u8, base, "/")) return std.mem.startsWith(u8, norm, "/");
    return norm.len > base.len and std.mem.startsWith(u8, norm, base) and norm[base.len] == '/';
}

fn readDiscoverIndex(dir: []const u8) ?std.ArrayList(DeclEntry) {
    const index_path = discoverIndexPath(dir) orelse return null;
    const data = readFileLimit(index_path, max_index_bytes) orelse return null;
    if (data.len == 0 or data[data.len - 1] != '\n') return null;
    if (std.mem.indexOfScalar(u8, data, '\r') != null) return null;
    var lines = std.mem.splitScalar(u8, data, '\n');
    const header = lines.next() orelse return null;
    var hf = std.mem.splitScalar(u8, header, '\t');
    if (!std.mem.eql(u8, hf.next() orelse return null, "ifcm-discover-index-v4")) return null;
    if (!std.mem.eql(u8, hf.next() orelse return null, normalizePath(dir))) return null;
    const ndirs = parseCanonicalUsize(hf.next() orelse return null) orelse return null;
    const nfiles = parseCanonicalUsize(hf.next() orelse return null) orelse return null;
    if (hf.next() != null or ndirs > max_discover_entries or nfiles > max_discover_entries) return null;
    var indexed_dirs = std.StringHashMap(i128).init(g_alloc);
    for (0..ndirs) |_| {
        const line = lines.next() orelse return null;
        var f = std.mem.splitScalar(u8, line, '\t');
        if (!std.mem.eql(u8, f.next() orelse return null, "D")) return null;
        const stamp = std.fmt.parseInt(i128, f.next() orelse return null, 10) catch return null;
        const path = f.rest();
        if (path.len == 0 or path.len > max_index_field or indexed_dirs.contains(path)) return null;
        if (!std.mem.eql(u8, normalizePath(path), normalizePath(dir)) and !pathUnderDir(dir, path)) return null;
        indexed_dirs.put(g_alloc.dupe(u8, path) catch return null, stamp) catch return null;
    }
    const current = dirStamps(dir) orelse return null;
    if (current.items.len != ndirs) return null;
    for (current.items) |st| {
        const old = indexed_dirs.get(st.path) orelse return null;
        if (old != st.mtime_ns) return null;
    }
    var entries: std.ArrayList(DeclEntry) = .empty;
    var seen_file_paths = std.StringHashMap(void).init(g_alloc);
    for (0..nfiles) |_| {
        const line = lines.next() orelse return null;
        var f = std.mem.splitScalar(u8, line, '\t');
        if (!std.mem.eql(u8, f.next() orelse return null, "F")) return null;
        const stamp = std.fmt.parseInt(i128, f.next() orelse return null, 10) catch return null;
        const size = parseCanonicalUsize(f.next() orelse return null) orelse return null;
        const dev = parseCanonicalUsize(f.next() orelse return null) orelse return null;
        const ino = parseCanonicalUsize(f.next() orelse return null) orelse return null;
        const provides = f.next() orelse return null;
        const provides_version = f.next() orelse return null;
        const conf_csv = f.next() orelse return null;
        const req_csv = f.next() orelse return null;
        const exp_csv = f.next() orelse return null;
        const bytes = parseCanonicalUsize(f.next() orelse return null) orelse return null;
        const decl_error = f.next() orelse return null;
        const content_hash = f.next() orelse return null;
        const path = f.rest();
        if (path.len == 0 or path.len > max_index_field) return null;
        // A tampered or stale index must not point outside the
        // scanned tree or invent capabilities: paths stay under
        // dir, end in .zig, and names are valid module names.
        if (!pathUnderDir(dir, path) or !std.mem.endsWith(u8, path, ".zig")) return null;
        if (isExcludedRel(relToDir(dir, normalizePath(path)))) return null;
        if (provides.len > 128 or decl_error.len > 256) return null;
        if (provides.len > 0 and !validModuleName(provides)) return null;
        for (decl_error) |ch| if (ch < 0x20 or ch == 0x7f) return null;
        if (req_csv.len > max_index_field * 4 or exp_csv.len > max_index_field * 4) return null;
        if (bytes != size) return null;
        if (seen_file_paths.contains(path)) return null;
        seen_file_paths.put(g_alloc.dupe(u8, path) catch return null, {}) catch return null;
        const info = statInfo(path) orelse return null;
        if (info.mtime_ns != stamp or info.size != size or info.dev != dev or info.ino != ino) return null;
        // Content hash closes the same-mtime/same-size rewrite
        // hole: stamps alone cannot see it, the hash can.
        if (content_hash.len != 64) return null;
        for (content_hash) |ch| {
            if (!std.ascii.isDigit(ch) and (ch < 'a' or ch > 'f')) return null;
        }
        if (!std.mem.eql(u8, normalizePath(path), path)) return null;
        const actual_hash = fileSha256Hex(path) orelse return null;
        if (!std.mem.eql(u8, actual_hash, content_hash)) return null;
        if (provides_version.len > 64 or (provides_version.len > 0 and !validVersion(provides_version))) return null;
        if (conf_csv.len > max_index_field * 4) return null;
        var entry = DeclEntry{
            .path = g_alloc.dupe(u8, path) catch return null,
            .provides = g_alloc.dupe(u8, provides) catch return null,
            .provides_version = g_alloc.dupe(u8, provides_version) catch return null,
            .decl_error = g_alloc.dupe(u8, decl_error) catch return null,
            .bytes = bytes,
            .content_hash = g_alloc.dupe(u8, content_hash) catch return null,
        };
        if (conf_csv.len > 0) {
            var cit = std.mem.splitScalar(u8, conf_csv, ',');
            while (cit.next()) |x| {
                if (x.len == 0 or x.len > 128 or !validModuleName(x) or entry.conflicts.items.len >= max_index_names) return null;
                for (entry.conflicts.items) |prev| if (std.mem.eql(u8, prev, x)) return null;
                entry.conflicts.append(g_alloc, g_alloc.dupe(u8, x) catch return null) catch return null;
            }
        }
        if (exp_csv.len > 0) {
            var xit = std.mem.splitScalar(u8, exp_csv, ',');
            while (xit.next()) |x| {
                if (x.len == 0 or x.len > 256 or entry.exports.items.len >= max_index_names) return null;
                for (entry.exports.items) |prev| if (std.mem.eql(u8, prev, x)) return null;
                for (x) |ch| if (ch < 0x20 or ch == 0x7f) return null;
                entry.exports.append(g_alloc, g_alloc.dupe(u8, x) catch return null) catch return null;
            }
        }
        if (req_csv.len > 0) {
            var seen_tokens = std.StringHashMap(void).init(g_alloc);
            var rit = std.mem.splitScalar(u8, req_csv, ',');
            while (rit.next()) |r| {
                if (r.len == 0 or r.len > 224) return null;
                if (seen_tokens.contains(r)) return null;
                seen_tokens.put(g_alloc.dupe(u8, r) catch return null, {}) catch return null;
                if (entry.requires.items.len + entry.optional_requires.items.len >= max_index_names) return null;
                var holder = ComboFile{ .path = entry.path };
                addRequireToken(&holder, g_alloc.dupe(u8, r) catch return null);
                if (holder.decl_error.len > 0) return null;
                for (holder.requires.items) |x| if (!validModuleName(x)) return null;
                for (holder.optional_requires.items) |x| if (!validModuleName(x)) return null;
                for (holder.requires.items) |x| entry.requires.append(g_alloc, x) catch return null;
                for (holder.optional_requires.items) |x| entry.optional_requires.append(g_alloc, x) catch return null;
                for (holder.constraints.items) |con| entry.constraints.append(g_alloc, con) catch return null;
            }
        }
        entries.append(g_alloc, entry) catch return null;
    }
    if (lines.next()) |extra| {
        if (extra.len > 0 or lines.next() != null) return null;
    }
    const current_files = findList(dir, false) orelse return null;
    if (current_files.items.len != entries.items.len) return null;
    var indexed_paths = std.StringHashMap(void).init(g_alloc);
    for (entries.items) |e| {
        indexed_paths.put(e.path, {}) catch return null;
    }
    for (current_files.items) |path| {
        if (!indexed_paths.contains(path)) return null;
    }
    return entries;
}

const DiscoverMemo = struct { dir: []const u8, entries: std.ArrayList(DeclEntry) };
var g_discover_memo: std.ArrayList(DiscoverMemo) = .empty;

fn discoverEntries(dir: []const u8) ?std.ArrayList(DeclEntry) {
    const key = normalizePath(dir);
    lockSpin(&g_memo_lock);
    defer unlockSpin(&g_memo_lock);
    for (g_discover_memo.items) |memo| {
        if (std.mem.eql(u8, memo.dir, key)) return memo.entries;
    }
    const entries = readDiscoverIndex(dir) orelse blk: {
        const scanned = scanEntries(dir) orelse return null;
        writeDiscoverIndex(dir, scanned.items);
        break :blk scanned;
    };
    if (g_discover_memo.items.len < 256) {
        if (g_alloc.dupe(u8, key)) |owned| {
            g_discover_memo.append(g_alloc, .{ .dir = owned, .entries = entries }) catch {};
        } else |_| {}
    }
    return entries;
}

const Discovered = struct { path: ?[]const u8 = null, ambiguous: bool = false };

// Find a provider for an unknown capability anywhere under the
// project root. Exactly one provider wins; several is an error the
// caller reports, never a silent pick.
fn discoverProvider(cap: []const u8) Discovered {
    const entries = discoverEntries(g_root) orelse {
        print("[dep] cannot scan {s} for capability '{s}'\n", .{ g_root, cap });
        return .{};
    };
    var found: ?[]const u8 = null;
    for (entries.items) |e| {
        if (std.mem.eql(u8, e.provides, cap)) {
            // The index only nominates candidates; the file itself
            // must declare the capability it was nominated for.
            const fresh = parseDecl(e.path);
            if (!std.mem.eql(u8, fresh.provides, cap)) continue;
            if (found != null and !std.mem.eql(u8, normalizePath(found.?), normalizePath(e.path))) {
                print("[dep] capability '{s}' is provided by both {s} and {s}; select one explicitly\n", .{ cap, found.?, e.path });
                return .{ .ambiguous = true };
            }
            found = e.path;
        }
    }
    return .{ .path = found };
}

fn doDiscover(args: []const []const u8) u8 {
    var dirs: std.ArrayList([]const u8) = .empty;
    var root_seen = false;
    var i: usize = 0;
    while (i < args.len) : (i += 1) {
        const a = args[i];
        if (std.mem.eql(u8, a, "--root") or std.mem.eql(u8, a, "--folders")) {
            if (i + 1 >= args.len) { print("discover: option {s} needs a value\n", .{a}); return 2; }
            if (std.mem.eql(u8, a, "--root")) {
                // --root sets the project root; it is not also a scan
                // directory unless no directory is named at all.
                if (root_seen) { print("discover: duplicate --root\n", .{}); return 2; }
                root_seen = true;
                if (args[i + 1].len == 0) { print("discover: empty --root value refused\n", .{}); return 2; }
                g_root = args[i + 1];
            } else {
                var it = std.mem.splitScalar(u8, args[i + 1], ',');
                while (it.next()) |d| {
                    const t = std.mem.trim(u8, d, " \t\r");
                    if (t.len == 0) { print("discover: empty folder in --folders list\n", .{}); return 2; }
                    dirs.append(g_alloc, t) catch return 1;
                }
            }
            i += 1;
        } else if (std.mem.startsWith(u8, a, "--")) {
            print("discover: unknown option: {s}\n", .{a});
            return 2;
        } else {
            if (a.len == 0) { print("discover: empty folder argument refused\n", .{}); return 2; }
            dirs.append(g_alloc, a) catch return 1;
        }
    }
    if (dirs.items.len == 0) dirs.append(g_alloc, g_root) catch return 1;
    var parts: usize = 0;
    var plain: usize = 0;
    var bad: usize = 0;
    var seen_caps = std.StringHashMap([]const u8).init(g_alloc);
    var seen_paths = std.StringHashMap(void).init(g_alloc);
    var seen_dirs = std.StringHashMap(void).init(g_alloc);
    for (dirs.items) |dir| {
        const nd = normalizePath(dir);
        if (seen_dirs.contains(nd)) continue;
        seen_dirs.put(g_alloc.dupe(u8, nd) catch {
            print("discover: out of memory\n", .{});
            return 1;
        }, {}) catch {
            print("discover: out of memory\n", .{});
            return 1;
        };
        const entries = discoverEntries(dir) orelse {
            print("discover: cannot scan {s}\n", .{dir});
            return 1;
        };
        for (entries.items) |entry| {
            // Overlapping scan directories see the same file twice;
            // that is not a duplicate provider.
            if (seen_paths.contains(entry.path)) continue;
            seen_paths.put(g_alloc.dupe(u8, entry.path) catch {
                print("discover: out of memory\n", .{});
                return 1;
            }, {}) catch {
                print("discover: out of memory\n", .{});
                return 1;
            };
            // The listing is a report about files, so it shows the
            // declarations re-parsed from disk; index text alone
            // never puts a capability in the report.
            const fresh = parseDecl(entry.path);
            const e = DeclEntry{
                .path = entry.path,
                .provides = fresh.provides,
                .requires = fresh.requires,
                .exports = fresh.exports,
                .decl_error = fresh.decl_error,
            };
            if (e.provides.len == 0) {
                plain += 1;
                if (e.decl_error.len > 0) {
                    print("{s} DECL-ERROR: {s}\n", .{ e.path, e.decl_error });
                    bad += 1;
                }
                continue;
            }
            parts += 1;
            print("{s} provides={s} requires=", .{ e.path, e.provides });
            for (e.requires.items, 0..) |r, ri| print("{s}{s}", .{ if (ri > 0) "," else "", r });
            print(" exports={d}", .{e.exports.items.len});
            if (e.decl_error.len > 0) { print(" DECL-ERROR: {s}", .{e.decl_error}); bad += 1; }
            if (seen_caps.get(e.provides)) |other| {
                print(" DUPLICATE-PROVIDES (also {s})", .{other});
                bad += 1;
            } else {
                seen_caps.put(g_alloc.dupe(u8, e.provides) catch {
                    print(" OUT-OF-MEMORY", .{});
                    bad += 1;
                    print("\n", .{});
                    continue;
                }, e.path) catch {
                    print(" OUT-OF-MEMORY", .{});
                    bad += 1;
                };
            }
            print("\n", .{});
        }
    }
    print("discover: {d} part(s), {d} plain .zig file(s), {d} problem(s)\n", .{ parts, plain, bad });
    return if (bad == 0) 0 else 1;
}

fn validArchiveName(archive: []const u8) bool {
    if (archive.len == 0 or archive.len > 255 or archive[0] == '-') return false;
    if (std.mem.eql(u8, archive, ".") or std.mem.eql(u8, archive, "..")) return false;
    for (archive) |ch| {
        if (ch < 0x21 or ch == 0x7f) return false;
        if (std.mem.indexOfScalar(u8, "/\\'\" ;&|<>$`", ch) != null) return false;
    }
    return true;
}

fn buildCombo(files_in: []ComboFile, budget: usize, archive: []const u8) bool {
    if (!validArchiveName(archive)) {
        print("invalid --archive name: {s}\n", .{archive});
        return false;
    }
    // Dependency resolution: auto-add known providers for missing
    // capabilities so any selected subset builds on its own.
    var files_list: std.ArrayList(ComboFile) = .empty;
    var seen_paths = std.StringHashMap(void).init(g_alloc);
    var provided = std.StringHashMap(void).init(g_alloc);
    for (files_in) |f| {
        const key = normalizePath(f.path);
        if (seen_paths.contains(key)) continue;
        seen_paths.put(g_alloc.dupe(u8, key) catch {
            _ = g_alloc_failed.fetchAdd(1, .seq_cst);
            continue;
        }, {}) catch {
            _ = g_alloc_failed.fetchAdd(1, .seq_cst);
            continue;
        };
        files_list.append(g_alloc, f) catch { _ = g_alloc_failed.fetchAdd(1, .seq_cst); };
        if (f.provides.len > 0) provided.put(f.provides, {}) catch {
            _ = g_alloc_failed.fetchAdd(1, .seq_cst);
        };
    }
    var changed = true;
    var attempted = std.StringHashMap(void).init(g_alloc);
    while (changed) {
        changed = false;
        if (files_list.items.len > max_combo_parts + 64) break;
        const snapshot_len = files_list.items.len;
        var fi: usize = 0;
        while (fi < snapshot_len) : (fi += 1) {
            const f = files_list.items[fi];
            for (f.requires.items) |req| {
                if (provided.contains(req)) continue;
                // Try each missing capability once: re-adding a
                // provider whose file is missing (provides stays
                // empty) would loop forever appending copies.
                if (attempted.contains(req)) continue;
                attempted.put(req, {}) catch {
                    _ = g_alloc_failed.fetchAdd(1, .seq_cst);
                };
                var path: ?[]const u8 = null;
                if (knownProvider(req)) |known| {
                    print("[dep] auto-added {s} (provides {s}, required by {s})\n", .{ known, req, f.path });
                    path = known;
                } else {
                    const disc = discoverProvider(req);
                    if (disc.path) |found| {
                        print("[dep] discovered {s} (provides {s}, required by {s})\n", .{ found, req, f.path });
                        path = found;
                    }
                }
                if (path) |provider_path| {
                    const key = normalizePath(provider_path);
                    if (seen_paths.contains(key)) continue;
                    seen_paths.put(g_alloc.dupe(u8, key) catch {
                        _ = g_alloc_failed.fetchAdd(1, .seq_cst);
                        continue;
                    }, {}) catch {
                        _ = g_alloc_failed.fetchAdd(1, .seq_cst);
                        continue;
                    };
                    const cf = parseDecl(provider_path);
                    if (cf.provides.len > 0) provided.put(cf.provides, {}) catch {
                        _ = g_alloc_failed.fetchAdd(1, .seq_cst);
                    };
                    files_list.append(g_alloc, cf) catch { _ = g_alloc_failed.fetchAdd(1, .seq_cst); };
                    changed = true;
                }
            }
        }
    }
    const files = files_list.items;
    if (!comboResolve(files, budget)) return false;
    if (!setupMemBudget()) return false;
    g_running = 0;
    g_peak_running = 0;
    g_mem_reserved_kb = 0;
    // Objects are separated by target, as in doBuild: sharing one
    // objs/combo across targets made x86_64 and aarch64 combos
    // overwrite each other's cache entries on every switch.
    const combo_target = if (g_combo_target.len > 0) g_combo_target else hostTarget();
    const combo_rel = std.fmt.allocPrint(g_alloc, "objs/combo/{s}", .{combo_target}) catch return false;
    for ([_][]const u8{ "objs", "objs/combo", combo_rel, "dist" }) |rel| {
        const dir = std.fmt.allocPrint(g_alloc, "{s}/{s}", .{ g_root, rel }) catch return false;
        if (hasSymlinkBelowRoot(dir)) {
            print("combo: refused: {s} is a symlink; outputs would land outside the root\n", .{dir});
            return false;
        }
    }
    const combo_dir = std.fmt.allocPrint(g_alloc, "{s}/{s}", .{ g_root, combo_rel }) catch return false;
    if (!runCmd(std.fmt.allocPrint(g_alloc, "mkdir -p {s} {s}", .{ shellQuote(combo_dir), shellQuote(std.fmt.allocPrint(g_alloc, "{s}/dist", .{g_root}) catch "") }) catch return false)) { print("combo: cannot create objs/combo and dist under {s}\n", .{g_root}); return false; }
    if (g_mem_budget_kb > 0) {
        print("[mem] budget {d} MB for concurrent combo compiles, target {s}\n", .{ g_mem_budget_kb / 1024, combo_target });
    } else {
        print("[mem] budget unbounded (no MemAvailable), target {s}\n", .{combo_target});
    }
    const providers = providerMap(files);
    _ = zigVersion();
    var obj_paths: std.ArrayList([]const u8) = .empty;
    var seen_objs = std.StringHashMap(void).init(g_alloc);
    for (files) |f| {
        const stem = sanitize(f.path);
        if (stem.len == 0) {
            print("combo: cannot form object name for {s} (out of memory)\n", .{f.path});
            return false;
        }
        const obj = std.fmt.allocPrint(g_alloc, "{s}/{s}.o", .{ combo_dir, stem }) catch return false;
        // Two parts sharing one object path would race in the
        // parallel build and collide in the archive.
        if (seen_objs.contains(obj)) {
            print("combo: object path collision for {s}: {s}\n", .{ f.path, obj });
            return false;
        }
        seen_objs.put(obj, {}) catch return false;
        obj_paths.append(g_alloc, obj) catch return false;
    }
    // Module wiring is computed once, before threads start, so
    // workers never rebuild provider maps or closures in parallel.
    var wirings: std.ArrayList([]const u8) = .empty;
    const wiring_failed_before = g_alloc_failed.load(.seq_cst);
    for (files, 0..) |_, fi| {
        wirings.append(g_alloc, moduleArgs(files, &providers, fi)) catch return false;
    }
    if (g_alloc_failed.load(.seq_cst) != wiring_failed_before) {
        print("combo: module wiring incomplete (out of memory)\n", .{});
        return false;
    }
    var combo_failed: std.atomic.Value(usize) = .init(0);
    const ComboJob = struct {
        files: []ComboFile,
        providers: *const std.StringHashMap(usize),
        obj_paths: []const []const u8,
        wirings: []const []const u8,
        budget: usize,
        next: *std.atomic.Value(usize),
        failed: *std.atomic.Value(usize),
        fn run(job: @This()) void {
            while (true) {
                const fi = job.next.fetchAdd(1, .seq_cst);
                if (fi >= job.files.len) return;
                if (!buildOne(job, fi)) _ = job.failed.fetchAdd(1, .seq_cst);
            }
        }
        fn cacheKey(job: @This(), fi: usize) ?CacheKey {
            const f = job.files[fi];
            var hasher = std.crypto.hash.sha2.Sha256.init(.{});
            hashField(&hasher, "version:", "ifcm-combo-cache-v10");
            hashField(&hasher, "zig:", g_zig);
            hashField(&hasher, "zig-version:", zigVersion());
            hashCacheEnv(&hasher);
            hashField(&hasher, "target:", if (g_combo_target.len > 0) g_combo_target else hostTarget());
            hashField(&hasher, "optimize:", "ReleaseFast");
            hashField(&hasher, "link:", "-lc");
            hashField(&hasher, "wiring:", job.wirings[fi]);
            var visited = std.StringHashMap(void).init(g_alloc);
            var total: usize = 0;
            const failed_before = g_alloc_failed.load(.seq_cst);
            hashDeps(f.path, &hasher, &visited, &total);
            const closure = g_alloc.alloc(bool, job.files.len) catch return null;
            @memset(closure, false);
            collectClosure(job.files, job.providers, fi, closure);
            for (job.files, 0..) |g, gi| {
                if (closure[gi] and gi != fi) hashDeps(g.path, &hasher, &visited, &total);
            }
            if (g_alloc_failed.load(.seq_cst) != failed_before) return null;
            var digest: [32]u8 = undefined;
            hasher.final(&digest);
            return .{
                .hex = std.fmt.bytesToHex(digest, .lower),
                .total = total,
                .visited = visited,
            };
        }
        fn buildOne(job: @This(), fi: usize) bool {
            const f = job.files[fi];
            const obj = job.obj_paths[fi];
            const key = cacheKey(job, fi) orelse {
                print("[fail] {s}: dependency scan incomplete (out of memory)\n", .{f.path});
                return false;
            };
            const total = key.total;
            const hex = key.hex;
            if (total > job.budget) {
                print("[fail] {s}: dependency closure {d} bytes exceeds budget {d}\n", .{ f.path, total, job.budget });
                return false;
            }
            const manifest = std.fmt.allocPrint(g_alloc, "{s}.hash", .{obj}) catch return false;
            if (fileExists(obj) and manifestMatches(manifest, obj, &hex) and elfFileOkForTarget(obj, g_combo_target)) {
                _ = g_hits.fetchAdd(1, .seq_cst);
                print("[cache hit] {s}\n", .{f.path});
                return true;
            }
            _ = g_misses.fetchAdd(1, .seq_cst);
            const est_kb = estimateChunkRssKb(total);
            acquireComboSlot(est_kb);
            defer releaseComboSlot(est_kb);
            const t0 = nowMs();
            const target_arg = if (g_combo_target.len > 0) std.fmt.allocPrint(g_alloc, " -target {s}", .{g_combo_target}) catch return false else "";
            const tmp_obj = std.fmt.allocPrint(g_alloc, "{s}.tmp-{d}-{d}", .{ obj, c.getpid(), fi }) catch return false;
            const cache_dir = zigCacheDir();
            const wiring = job.wirings[fi];
            const cmd = std.fmt.allocPrint(g_alloc, "rm -f {s} && {s} build-obj -OReleaseFast -lc -j1{s} --cache-dir {s}{s} -femit-bin={s} && test ! -L {s} && mv -f {s} {s}", .{ shellQuote(tmp_obj), shellQuote(g_zig), target_arg, shellQuote(cache_dir), wiring, shellQuote(tmp_obj), shellQuote(tmp_obj), shellQuote(tmp_obj), shellQuote(obj) }) catch return false;
            if (!runCmd(cmd)) {
                print("[fail] {s}\n", .{f.path});
                return false;
            }
            if (!elfFileOkForTarget(obj, g_combo_target)) {
                unlinkPath(obj);
                print("[fail] {s}: object is not an ELF for target {s}; object dropped\n", .{ f.path, if (g_combo_target.len > 0) g_combo_target else "host" });
                return false;
            }
            // The whole dependency closure, not just the selected
            // file, must be unchanged since the key was computed.
            const recheck = cacheKey(job, fi);
            if (recheck == null or !std.mem.eql(u8, &recheck.?.hex, &hex)) {
                unlinkPath(obj);
                print("[fail] {s}: dependency closure changed during the build; object dropped\n", .{f.path});
                return false;
            }
            if (!writeManifest(manifest, obj, &hex)) print("[cache] warning: could not record manifest for {s}\n", .{f.path});
            print("[done] {s} in {d}ms\n", .{ f.path, nowMs() - t0 });
            return true;
        }
    };
    var combo_next: std.atomic.Value(usize) = .init(0);
    const job = ComboJob{ .files = files, .providers = &providers, .obj_paths = obj_paths.items, .wirings = wirings.items, .budget = budget, .next = &combo_next, .failed = &combo_failed };
    const njobs = @min(@min(g_jobs, files.len), 32);
    if (njobs <= 1) {
        ComboJob.run(job);
    } else {
        var threads: [32]?std.Thread = @splat(null);
        var spawned: usize = 0;
        for (0..njobs) |ti| {
            threads[ti] = std.Thread.spawn(.{}, ComboJob.run, .{job}) catch null;
            if (threads[ti] != null) spawned += 1;
        }
        if (spawned == 0) ComboJob.run(job);
        for (threads) |maybe_thread| {
            if (maybe_thread) |t| t.join();
        }
    }
    print("[combo] {d} part(s), peak concurrent {d}\n", .{ files.len, g_peak_running });
    if (combo_failed.load(.seq_cst) > 0) return false;
    for (files) |f| {
        const fresh = parseDecl(f.path);
        if (fresh.content_hash.len != 64 or f.content_hash.len != 64 or
            !std.mem.eql(u8, fresh.content_hash, f.content_hash) or
            !std.mem.eql(u8, fresh.provides, f.provides))
        {
            print("combo: {s} changed during the build; archive not updated\n", .{f.path});
            return false;
        }
    }
    const archive_path = std.fmt.allocPrint(g_alloc, "{s}/dist/{s}", .{ g_root, archive }) catch return false;
    const tmp_archive = std.fmt.allocPrint(g_alloc, "{s}.tmp-{d}", .{ archive_path, c.getpid() }) catch return false;
    // `ar rcs` into an existing archive keeps members of parts that
    // were deselected; build a fresh temp archive (in batches, so
    // the command line stays bounded) and rename it into place.
    // zig ar avoids depending on host ar for cross objects.
    if (!runCmd(std.fmt.allocPrint(g_alloc, "rm -f {s}", .{shellQuote(tmp_archive)}) catch return false)) return false;
    var start_idx: usize = 0;
    while (start_idx < obj_paths.items.len) {
        const batch_end = @min(start_idx + 128, obj_paths.items.len);
        var objs: std.ArrayList(u8) = .empty;
        for (obj_paths.items[start_idx..batch_end]) |obj| {
            objs.appendSlice(g_alloc, " ") catch return false;
            objs.appendSlice(g_alloc, shellQuote(obj)) catch return false;
        }
        const cmd = std.fmt.allocPrint(g_alloc, "{s} ar rcs {s}{s}", .{ shellQuote(g_zig), shellQuote(tmp_archive), objs.items }) catch return false;
        if (!runCmd(cmd)) {
            print("combo: archive creation failed\n", .{});
            return false;
        }
        start_idx = batch_end;
    }
    // The archive must contain exactly the selected objects,
    // under their basenames, none empty: `ar` succeeding is not
    // proof the member set is the combination that was selected.
    if (isSymlinkPath(tmp_archive) or isSymlinkPath(archive_path)) {
        print("combo: refused: archive path is a symlink\n", .{});
        unlinkPath(tmp_archive);
        return false;
    }
    const archive_data = readFileLimit(tmp_archive, 600 * 1024 * 1024) orelse return false;
    const members = arMembers(archive_data) orelse {
        print("combo: archive failed structural verification\n", .{});
        return false;
    };
    if (members.len != obj_paths.items.len) {
        print("combo: archive has {d} members, expected {d}\n", .{ members.len, obj_paths.items.len });
        return false;
    }
    // Exact members, in order, byte-identical to the objects:
    // name-set membership alone would pass a corrupted member.
    for (members, obj_paths.items) |member, obj| {
        const base = std.fs.path.basename(obj);
        if (!std.mem.eql(u8, member.name, base) or member.data.len == 0) {
            print("combo: archive member mismatch: {s} vs {s}\n", .{ member.name, base });
            return false;
        }
        const obj_hash = fileSha256Hex(obj) orelse return false;
        if (!std.mem.eql(u8, obj_hash, sha256Hex(member.data))) {
            print("combo: archive member {s} content differs from object\n", .{base});
            return false;
        }
    }
    const archive_hash = sha256Hex(archive_data);
    if (!runCmd(std.fmt.allocPrint(g_alloc, "test ! -L {s} && test ! -L {s} && mv -f {s} {s} && test ! -L {s} && ls -l {s}", .{ shellQuote(tmp_archive), shellQuote(archive_path), shellQuote(tmp_archive), shellQuote(archive_path), shellQuote(archive_path), shellQuote(archive_path) }) catch return false)) return false;
    const back_hash = fileSha256Hex(archive_path) orelse return false;
    return std.mem.eql(u8, back_hash, archive_hash);
}

// Returns null when an explicitly named folder/discover directory
// cannot be scanned or selects nothing: proceeding with the rest
// would silently build a smaller combination than requested.
fn collectCombo(preset: []const u8, files_arg: []const u8, folders_arg: []const u8, discover_arg: []const u8) ?std.ArrayList(ComboFile) {
    const failed_before = g_alloc_failed.load(.seq_cst);
    var out: std.ArrayList(ComboFile) = .empty;
    var seen = std.StringHashMap(void).init(g_alloc);
    const addPath = struct {
        fn f(list: *std.ArrayList(ComboFile), seen_: *std.StringHashMap(void), p: []const u8) void {
            if (p.len == 0) {
                _ = g_alloc_failed.fetchAdd(1, .seq_cst);
                return;
            }
            const key = normalizePath(p);
            if (seen_.contains(key)) return;
            seen_.put(g_alloc.dupe(u8, key) catch {
                _ = g_alloc_failed.fetchAdd(1, .seq_cst);
                return;
            }, {}) catch {
                _ = g_alloc_failed.fetchAdd(1, .seq_cst);
                return;
            };
            list.append(g_alloc, parseDecl(p)) catch {
                _ = g_alloc_failed.fetchAdd(1, .seq_cst);
            };
        }
    }.f;
    const addEntry = struct {
        fn f(list: *std.ArrayList(ComboFile), seen_: *std.StringHashMap(void), e: DeclEntry) void {
            const key = normalizePath(e.path);
            if (seen_.contains(key)) return;
            seen_.put(g_alloc.dupe(u8, key) catch {
                _ = g_alloc_failed.fetchAdd(1, .seq_cst);
                return;
            }, {}) catch {
                _ = g_alloc_failed.fetchAdd(1, .seq_cst);
                return;
            };
            // The discover index caches declarations next to a
            // content hash, but nothing binds the cached text to
            // that hash: a tampered index could relabel a file's
            // capability. Selected parts are re-parsed from the
            // file itself; the index only decides candidacy.
            list.append(g_alloc, parseDecl(e.path)) catch {
                _ = g_alloc_failed.fetchAdd(1, .seq_cst);
            };
        }
    }.f;
    if (std.mem.eql(u8, preset, "illca") or std.mem.eql(u8, preset, "core") or std.mem.eql(u8, preset, "minibrowser")) {
        addPath(&out, &seen, std.fmt.allocPrint(g_alloc, "{s}/iF/abi.zig", .{g_root}) catch "");
        addPath(&out, &seen, std.fmt.allocPrint(g_alloc, "{s}/iF/illca/illca.zig", .{g_root}) catch "");
    }
    if (std.mem.eql(u8, preset, "fin") or std.mem.eql(u8, preset, "core") or std.mem.eql(u8, preset, "minibrowser")) {
        addPath(&out, &seen, std.fmt.allocPrint(g_alloc, "{s}/iF/abi.zig", .{g_root}) catch "");
        addPath(&out, &seen, std.fmt.allocPrint(g_alloc, "{s}/iF/Fin/fin.zig", .{g_root}) catch "");
    }
    if (std.mem.eql(u8, preset, "core")) {
        addPath(&out, &seen, std.fmt.allocPrint(g_alloc, "{s}/iF/api.zig", .{g_root}) catch "");
    }
    if (std.mem.eql(u8, preset, "template")) {
        addPath(&out, &seen, std.fmt.allocPrint(g_alloc, "{s}/iF/abi.zig", .{g_root}) catch "");
        addPath(&out, &seen, std.fmt.allocPrint(g_alloc, "{s}/iF/template.zig", .{g_root}) catch "");
    }
    if (files_arg.len > 0) {
        var it = std.mem.splitScalar(u8, files_arg, ',');
        while (it.next()) |raw| {
            const p = std.mem.trim(u8, raw, " \t\r");
            if (p.len == 0) {
                print("combo: empty element in --files list\n", .{});
                return null;
            }
            addPath(&out, &seen, if (std.mem.startsWith(u8, p, "/")) p else std.fmt.allocPrint(g_alloc, "{s}/{s}", .{ g_root, p }) catch return null);
        }
    }
    if (folders_arg.len > 0) {
        var it = std.mem.splitScalar(u8, folders_arg, ',');
        while (it.next()) |raw_folder| {
            const folder = std.mem.trim(u8, raw_folder, " \t\r");
            if (folder.len == 0) {
                print("combo: empty element in --folders list\n", .{});
                return null;
            }
            const folder_path = if (std.mem.startsWith(u8, folder, "/")) folder else std.fmt.allocPrint(g_alloc, "{s}/{s}", .{ g_root, folder }) catch return null;
            const entries = discoverEntries(folder_path) orelse {
                print("combo: cannot scan folder {s}\n", .{folder_path});
                return null;
            };
            if (entries.items.len == 0) {
                print("combo: no .zig files under {s}\n", .{folder_path});
                return null;
            }
            for (entries.items) |e| addEntry(&out, &seen, e);
        }
    }
    if (discover_arg.len > 0) {
        // Auto-discover declared parts only; plain .zig files in the
        // tree are helpers, not parts, and stay unselected.
        var it = std.mem.splitScalar(u8, discover_arg, ',');
        while (it.next()) |raw_dir| {
            const dir = std.mem.trim(u8, raw_dir, " \t\r");
            if (dir.len == 0) {
                print("combo: empty element in --discover list\n", .{});
                return null;
            }
            const dir_path = if (std.mem.startsWith(u8, dir, "/")) dir else std.fmt.allocPrint(g_alloc, "{s}/{s}", .{ g_root, dir }) catch return null;
            const entries = discoverEntries(dir_path) orelse {
                print("combo: cannot scan folder {s}\n", .{dir_path});
                return null;
            };
            var added: usize = 0;
            for (entries.items) |e| {
                // Candidacy is decided by the file's own
                // declaration: an index that invents or erases a
                // provides= must not change the selected set.
                if (parseDecl(e.path).provides.len > 0) {
                    addEntry(&out, &seen, e);
                    added += 1;
                }
            }
            print("[discover] {s}: {d} declared part(s) selected\n", .{ dir_path, added });
            if (added == 0) {
                print("combo: no declared parts under {s}; refusing to build without them\n", .{dir_path});
                return null;
            }
        }
    }
    if (g_alloc_failed.load(.seq_cst) != failed_before) {
        print("combo: selection incomplete (out of memory)\n", .{});
        return null;
    }
    if (out.items.len > max_combo_parts) {
        print("combo: {d} selected parts exceeds the {d}-part combination cap\n", .{ out.items.len, max_combo_parts });
        return null;
    }
    return out;
}

fn validTargetTriple(target: []const u8) bool {
    if (target.len == 0 or target.len > 128 or std.mem.indexOfScalar(u8, target, '-') == null) return false;
    if (!std.ascii.isAlphanumeric(target[0]) or
        !std.ascii.isAlphanumeric(target[target.len - 1])) return false;
    if (std.mem.indexOf(u8, target, "..") != null or
        std.mem.indexOf(u8, target, "--") != null or
        std.mem.indexOf(u8, target, ".-") != null or
        std.mem.indexOf(u8, target, "-.") != null) return false;
    for (target) |ch| {
        if (!std.ascii.isAlphanumeric(ch) and ch != '-' and ch != '_' and ch != '.') return false;
    }
    return true;
}

fn doCombo(args: []const []const u8) u8 {
    var preset: []const u8 = "";
    var files_arg: []const u8 = "";
    var folders_arg: []const u8 = "";
    var discover_arg: []const u8 = "";
    var budget: usize = 64 * 1024 * 1024;
    var budget_set = false;
    var archive: []const u8 = "libifcore.a";
    var archive_set = false;
    var seen_opts: std.ArrayList([]const u8) = .empty;
    var i: usize = 0;
    while (i < args.len) : (i += 1) {
        const a = args[i];
        if (seenOption(&seen_opts, a)) {
            print("combo: duplicate option: {s}\n", .{a});
            return 2;
        }
        if (i + 1 >= args.len) {
            print("combo: option {s} needs a value\n", .{a});
            return 2;
        }
        const next = args[i + 1];
        if (std.mem.eql(u8, a, "--preset")) {
            if (next.len == 0) { print("combo: empty --preset value refused\n", .{}); return 2; }
            preset = next;
            i += 1;
        } else if (std.mem.eql(u8, a, "--files")) {
            if (next.len == 0) { print("combo: empty --files value refused\n", .{}); return 2; }
            files_arg = next;
            i += 1;
        } else if (std.mem.eql(u8, a, "--folders")) {
            if (next.len == 0) { print("combo: empty --folders value refused\n", .{}); return 2; }
            folders_arg = next;
            i += 1;
        } else if (std.mem.eql(u8, a, "--discover")) {
            if (next.len == 0) { print("combo: empty --discover value refused\n", .{}); return 2; }
            discover_arg = next;
            i += 1;
        } else if (std.mem.eql(u8, a, "--root")) {
            if (next.len == 0) { print("empty --root value refused\n", .{}); return 2; }
            g_root = next;
            i += 1;
        } else if (std.mem.eql(u8, a, "--zig")) {
            if (next.len == 0) { print("empty --zig value refused\n", .{}); return 2; }
            g_zig = next;
            i += 1;
        } else if (std.mem.eql(u8, a, "--budget")) {
            budget_set = true;
            budget = parseCanonicalUsize(next) orelse {
                print("combo: invalid --budget: {s}\n", .{next});
                return 2;
            };
            if (budget == 0 or budget > 4 * 1024 * 1024 * 1024) {
                print("combo: --budget must be 1..4294967296\n", .{});
                return 2;
            }
            i += 1;
        } else if (std.mem.eql(u8, a, "--archive")) {
            if (next.len == 0) { print("combo: empty --archive value refused\n", .{}); return 2; }
            archive_set = true;
            archive = next;
            i += 1;
        } else if (std.mem.eql(u8, a, "--jobs")) {
            g_jobs = parseCanonicalUsize(next) orelse {
                print("combo: invalid --jobs: {s}\n", .{next});
                return 2;
            };
            if (g_jobs == 0 or g_jobs > 256) {
                print("combo: --jobs must be 1..256\n", .{});
                return 2;
            }
            i += 1;
        } else if (std.mem.eql(u8, a, "--target")) {
            if (!validTargetTriple(next)) {
                print("combo: invalid --target: {s}\n", .{next});
                return 2;
            }
            g_combo_target = next;
            i += 1;
        } else {
            print("combo: unknown option: {s}\n", .{a});
            return 2;
        }
    }
    if (preset.len > 0 and !inList(&[_][]const u8{ "illca", "fin", "core", "template", "minibrowser" }, preset)) {
        print("combo: unknown preset: {s} (illca|fin|core|template|minibrowser)\n", .{preset});
        return 2;
    }
    if (!validArchiveName(archive)) {
        print("combo: invalid --archive name: {s}\n", .{archive});
        return 2;
    }
    if (std.mem.eql(u8, preset, "minibrowser")) {
        // The full build takes os/arch/libc from `build`, not from
        // combo options; silently dropping --target/--files here
        // would build something other than what was asked for.
        if (files_arg.len > 0 or folders_arg.len > 0 or discover_arg.len > 0 or g_combo_target.len > 0 or archive_set or budget_set) {
            print("combo: preset minibrowser takes no --files/--folders/--discover/--target/--archive/--budget; use `build --all --arch ...` for a full build\n", .{});
            return 2;
        }
        print("preset minibrowser = full core build\n", .{});
        var o = Opts{};
        o.all = true;
        return doBuild(o);
    }
    const files = collectCombo(preset, files_arg, folders_arg, discover_arg) orelse return 1;
    if (files.items.len == 0) {
        print("nothing selected. Use --preset illca|fin|core|template|minibrowser, --files a.zig,b.zig, --folders iF/illca,iF/Fin, or --discover DIR\n", .{});
        return 2;
    }
    const t0 = nowMs();
    const ok = buildCombo(files.items, budget, archive);
    const hits = g_hits.load(.seq_cst);
    const misses = g_misses.load(.seq_cst);
    print("combo {s}: hits={d} misses={d} total {d}ms\n", .{ if (ok) "ok" else "FAILED", hits, misses, nowMs() - t0 });
    return if (ok) 0 else 1;
}

// The verify matrix pool has exactly one definition:
// iF/matrix-pool.txt, embedded here and read by
// scripts/prepare-combo-matrix.sh. Neither side hardcodes the pool,
// so the subset definition cannot drift between them.
const matrix_pool_text = @embedFile("matrix-pool.txt");
const MatrixPart = struct { name: []const u8, path: []const u8 };

fn matrixPool() ?std.ArrayList(MatrixPart) {
    var pool: std.ArrayList(MatrixPart) = .empty;
    var seen = std.StringHashMap(void).init(g_alloc);
    var lines = std.mem.splitScalar(u8, matrix_pool_text, '\n');
    while (lines.next()) |raw| {
        const line = std.mem.trim(u8, raw, " \t\r");
        if (line.len == 0 or line[0] == '#') continue;
        var fields = std.mem.tokenizeAny(u8, line, " \t");
        const name = fields.next() orelse return null;
        const path = fields.next() orelse return null;
        if (fields.next() != null) return null;
        if (!validModuleName(name)) return null;
        if (path.len == 0 or path[0] == '/' or
            std.mem.indexOfAny(u8, path, "\\'\" ;&|<>$`\t\r") != null or !std.mem.endsWith(u8, path, ".zig")) return null;
        var seg_it = std.mem.splitScalar(u8, path, '/');
        while (seg_it.next()) |seg| {
            if (seg.len == 0 or std.mem.eql(u8, seg, ".") or std.mem.eql(u8, seg, "..")) return null;
        }
        if (seen.contains(name)) return null;
        seen.put(name, {}) catch return null;
        for (pool.items) |prev| {
            if (std.mem.eql(u8, prev.path, path)) return null;
        }
        pool.append(g_alloc, .{ .name = name, .path = path }) catch return null;
    }
    // 2^n subsets: cap the pool so a future addition cannot turn
    // verify into an unbounded combination explosion.
    if (pool.items.len == 0 or pool.items.len > 10) return null;
    return pool;
}

fn doVerify(args: []const []const u8) u8 {
    var seen_opts: std.ArrayList([]const u8) = .empty;
    var i: usize = 0;
    while (i < args.len) : (i += 1) {
        const a = args[i];
        if (seenOption(&seen_opts, a)) {
            print("verify: duplicate option: {s}\n", .{a});
            return 2;
        }
        if (i + 1 >= args.len) {
            print("verify: option {s} needs a value\n", .{a});
            return 2;
        }
        const next = args[i + 1];
        if (std.mem.eql(u8, a, "--root")) {
            if (next.len == 0) { print("empty --root value refused\n", .{}); return 2; }
            g_root = next;
            i += 1;
        } else if (std.mem.eql(u8, a, "--zig")) {
            if (next.len == 0) { print("empty --zig value refused\n", .{}); return 2; }
            g_zig = next;
            i += 1;
        } else {
            print("verify: unknown option: {s}\n", .{a});
            return 2;
        }
    }
    const pool = matrixPool() orelse {
        print("verify: iF/matrix-pool.txt is invalid (1..10 parts, 'name path' per line)\n", .{});
        return 2;
    };
    var names: std.ArrayList(u8) = .empty;
    for (pool.items, 0..) |part, pi| {
        if (pi > 0) names.appendSlice(g_alloc, "/") catch return 1;
        names.appendSlice(g_alloc, part.name) catch return 1;
    }
    var report: std.ArrayList(u8) = .empty;
    var pass: usize = 0;
    var fail: usize = 0;
    const subsets = (@as(usize, 1) << @intCast(pool.items.len)) - 1;
    var mask: usize = 1;
    while (mask <= subsets) : (mask += 1) {
        var files: std.ArrayList(ComboFile) = .empty;
        var label: std.ArrayList(u8) = .empty;
        for (pool.items, 0..) |part, j| {
            if (mask & (@as(usize, 1) << @intCast(j)) != 0) {
                const part_path = std.fmt.allocPrint(g_alloc, "{s}/{s}", .{ g_root, part.path }) catch return 1;
                files.append(g_alloc, parseDecl(part_path)) catch return 1;
                label.appendSlice(g_alloc, part.path) catch return 1;
                label.appendSlice(g_alloc, " ") catch return 1;
            }
        }
        const ok = buildCombo(files.items, 64 * 1024 * 1024, "libifcore-verify.a");
        if (ok) pass += 1 else fail += 1;
        const line = std.fmt.allocPrint(g_alloc, "{s}: {s}\n", .{ if (ok) "PASS" else "FAIL", label.items }) catch return 1;
        report.appendSlice(g_alloc, line) catch return 1;
        print("{s}", .{line});
    }
    const summary = std.fmt.allocPrint(g_alloc, "verify matrix (all {d} non-empty subsets of {s} from iF/matrix-pool.txt, each with auto-added dependency closure): pass={d} fail={d}\n", .{ subsets, names.items, pass, fail }) catch return 1;
    report.appendSlice(g_alloc, summary) catch return 1;
    print("{s}", .{summary});
    const verify_dist = std.fmt.allocPrint(g_alloc, "{s}/dist", .{g_root}) catch return 1;
    if (hasSymlinkBelowRoot(verify_dist)) {
        print("verify: refused: {s} is a symlink; the report would land outside the root\n", .{verify_dist});
        return 1;
    }
    if (!runCmd(std.fmt.allocPrint(g_alloc, "mkdir -p {s}", .{shellQuote(verify_dist)}) catch "")) return 1;
    if (!writeFileAtomic(std.fmt.allocPrint(g_alloc, "{s}/dist/verify-report.txt", .{g_root}) catch "", report.items)) {
        print("verify: could not write dist/verify-report.txt\n", .{});
        return 1;
    }
    return if (fail == 0) 0 else 1;
}

fn doBindings(args: []const []const u8) u8 {
    var out_dir: []const u8 = "";
    var seen_opts: std.ArrayList([]const u8) = .empty;
    var i: usize = 0;
    while (i < args.len) : (i += 1) {
        const a = args[i];
        if (seenOption(&seen_opts, a)) {
            print("bindings: duplicate option: {s}\n", .{a});
            return 2;
        }
        if (i + 1 >= args.len) {
            print("bindings: option {s} needs a value\n", .{a});
            return 2;
        }
        const next = args[i + 1];
        if (std.mem.eql(u8, a, "--root")) {
            if (next.len == 0) { print("empty --root value refused\n", .{}); return 2; }
            g_root = next;
            i += 1;
        } else if (std.mem.eql(u8, a, "--zig")) {
            if (next.len == 0) { print("empty --zig value refused\n", .{}); return 2; }
            g_zig = next;
            i += 1;
        } else if (std.mem.eql(u8, a, "--out")) {
            if (next.len == 0) { print("bindings: empty --out value refused\n", .{}); return 2; }
            out_dir = next;
            i += 1;
        } else if (std.mem.eql(u8, a, "--target")) {
            if (!validTargetTriple(next)) {
                print("bindings: invalid --target: {s}\n", .{next});
                return 2;
            }
            g_combo_target = next;
            i += 1;
        } else {
            print("bindings: unknown option: {s}\n", .{a});
            return 2;
        }
    }
    const dir = if (out_dir.len > 0) out_dir else std.fmt.allocPrint(g_alloc, "{s}/iF/bindings", .{g_root}) catch return 1;
    const bindings_dist = std.fmt.allocPrint(g_alloc, "{s}/dist", .{g_root}) catch return 1;
    const dir_linked = if (out_dir.len > 0 and !std.mem.startsWith(u8, dir, "/"))
        hasSymlinkComponent(dir)
    else if (out_dir.len > 0)
        isSymlinkPath(dir)
    else
        hasSymlinkBelowRoot(dir);
    if (dir_linked or hasSymlinkBelowRoot(bindings_dist)) {
        print("bindings: refused: output or dist directory is a symlink\n", .{});
        return 1;
    }
    if (!runCmd(std.fmt.allocPrint(g_alloc, "mkdir -p {s} {s}", .{ shellQuote(dir), shellQuote(std.fmt.allocPrint(g_alloc, "{s}/dist", .{g_root}) catch "") }) catch return 1)) return 1;
    const files = [_][2][]const u8{
        .{ "ifcore.h", "#ifndef IFCORE_H\n#define IFCORE_H\n#include <stdint.h>\n#include <stddef.h>\n#ifdef __cplusplus\nextern \"C\" {\n#endif\n/* iF v0.1a1 C ABI. Result codes: 0 = success, negative = failure. */\n#define IF_OK 0\n#define IF_ERR_INVALID (-1)\n#define IF_ERR_NOT_INITIALIZED (-2)\n#define IF_ERR_NOT_IMPLEMENTED (-3)\n#define IF_ERR_OUT_OF_MEMORY (-4)\n#define IF_ERR_NETWORK (-5)\n#define IF_ERR_TIMEOUT (-6)\n#define IF_ERR_CANCELLED (-7)\n#define IF_ERR_UNSUPPORTED (-8)\n#define IF_CAP_EVAL (1u << 0)\n#define IF_CAP_RENDER (1u << 1)\n#define IF_CAP_TOR (1u << 2)\n#define IF_CAP_JIT (1u << 3)\n/* size is sizeof(if_part_info) as built into the library; callers must\n   check it (and if_part_info_size()) before trusting later fields, so a\n   future layout change fails loudly instead of reading shifted fields. */\ntypedef struct {\n    uint32_t size;\n    const char* name;\n    uint32_t version;\n} if_part_info;\n/* The mirror layout every binding assumes, checked at compile\n   time where the language allows it. */\n#if defined(__cplusplus)\n#define IF_LAYOUT_ASSERT(cond, msg) static_assert(cond, msg)\n#elif defined(__STDC_VERSION__) && __STDC_VERSION__ >= 201112L\n#define IF_LAYOUT_ASSERT(cond, msg) _Static_assert(cond, msg)\n#endif\n#ifdef IF_LAYOUT_ASSERT\nIF_LAYOUT_ASSERT(offsetof(if_part_info, size) == 0,\n                 \"if_part_info.size must be first\");\nIF_LAYOUT_ASSERT(offsetof(if_part_info, name) == sizeof(void*),\n                 \"if_part_info.name must follow size\");\nIF_LAYOUT_ASSERT(offsetof(if_part_info, version) ==\n                     offsetof(if_part_info, name) + sizeof(void*),\n                 \"if_part_info.version must follow name\");\n#undef IF_LAYOUT_ASSERT\n#endif\nuint32_t illca_version(void);\nif_part_info illca_info(void);\nuint32_t fin_version(void);\nif_part_info fin_info(void);\nuint32_t if_version(void);\nconst char* if_version_string(void);\nconst char* if_error_string(int code);\nint if_init(void);\nvoid if_deinit(void);\nint if_is_initialized(void);\nuint32_t if_part_count(void);\n/* NULL when index >= if_part_count(). */\nconst char* if_part_name(uint32_t index);\n/* Bits at or above if_part_count() are masked off; the return\n   value is the effective mask actually stored. */\nuint32_t if_select_parts(uint32_t mask);\nuint32_t if_selected_parts(void);\n/* name: 1..126 chars, no control characters. Built-in part\n   names (see if_part_name) and duplicates are refused with\n   IF_ERR_INVALID; at most 64 registrations are retained,\n   beyond that IF_ERR_OUT_OF_MEMORY. */\nint if_template_register(const char* name);\nuint32_t if_registered_part_count(void);\nvoid if_cache_record(int hit);\nuint64_t if_cache_hits(void);\nuint64_t if_cache_misses(void);\nvoid if_set_jit(int on);\nint if_get_jit(void);\nvoid if_set_memory_limit_mb(uint32_t mb);\nuint32_t if_get_memory_limit_mb(void);\nvoid if_set_cache_limit_mb(uint32_t mb);\nuint32_t if_get_cache_limit_mb(void);\nvoid if_set_tor(int on);\nint if_get_tor(void);\nuint32_t if_part_info_size(void);\nint if_template_answer(void);\nconst char* if_template_name(void);\nconst char* if_template_version(void);\nuint32_t if_template_version_code(void);\nif_part_info if_template_info(void);\nuint32_t if_template_capabilities(void);\nint if_template_init(void);\nvoid if_template_deinit(void);\nint if_template_is_initialized(void);\nuint32_t if_template_init_count(void);\nint if_template_last_error(void);\nvoid if_template_set_jit(int on);\nint if_template_get_jit(void);\nvoid if_template_set_memory_limit_mb(uint32_t mb);\nuint32_t if_template_get_memory_limit_mb(void);\nvoid if_template_set_cache_limit_mb(uint32_t mb);\nuint32_t if_template_get_cache_limit_mb(void);\nvoid if_template_set_tor(int on);\nint if_template_get_tor(void);\n/* NULL script/url is IF_ERR_INVALID, never a dereference; an\n   unimplemented hook is IF_ERR_NOT_IMPLEMENTED, never a fake\n   success. eval_into writes at most out_len bytes including\n   the NUL and returns the byte count needed excluding the\n   NUL, so a return >= out_len means truncated and retryable;\n   NULL out with out_len 0 is a pure size query, and every\n   error path leaves a valid buffer as the empty string. */\nint if_template_eval(const char* script);\nint if_template_eval_into(const char* script, char* out, size_t out_len);\nint if_template_render(const char* url, uint32_t width, uint32_t height);\n/* PartInfo out-parameter wrappers (not part of the 50-export\n   core ABI): for FFI layers that cannot return structs by\n   value. out must point at writable if_part_info storage;\n   returns IF_OK or IF_ERR_INVALID for NULL. */\nint if_illca_info_into(if_part_info* out);\nint if_fin_info_into(if_part_info* out);\nint if_template_info_into(if_part_info* out);\n/* DOM/CSS/JS/Wasm/media/network/Tor/FTP/PDF/extension hosts: declared in the full core, not in libifcore yet. */\n#ifdef __cplusplus\n}\n#endif\n#endif\n" },
        .{ "ifcore.rs", "// Full 50-export ABI declarations in the extern block below;\n// safe wrappers cover a subset. Link against libifcore built by `ifcm bindings` (dist/). The\n// generated build.rs adds dist/ to the link search path when this\n// directory is the crate root; otherwise pass\n// RUSTFLAGS=\"-L <root>/dist -C link-arg=-Wl,-rpath,<root>/dist\".\nuse std::ffi::{c_char, c_int, CStr};\n\n#[repr(C)]\n#[derive(Debug, Clone, Copy)]\npub struct PartInfo {\n    pub size: u32,\n    pub name: *const c_char,\n    pub version: u32,\n}\n\nconst _: () = assert!(std::mem::offset_of!(PartInfo, size) == 0);\nconst _: () = assert!(\n    std::mem::offset_of!(PartInfo, name)\n        == std::mem::size_of::<*const c_char>());\nconst _: () = assert!(\n    std::mem::offset_of!(PartInfo, version)\n        == std::mem::offset_of!(PartInfo, name)\n            + std::mem::size_of::<*const c_char>());\n\nimpl PartInfo {\n    pub fn name_str(&self) -> Option<&str> {\n        if self.name.is_null() || self.size as usize != std::mem::size_of::<PartInfo>() {\n            return None;\n        }\n        unsafe { CStr::from_ptr(self.name) }.to_str().ok()\n    }\n}\n\n#[link(name = \"ifcore\")]\nunsafe extern \"C\" {\n    fn illca_version() -> u32;\n    fn illca_info() -> PartInfo;\n    fn fin_version() -> u32;\n    fn fin_info() -> PartInfo;\n    fn if_version() -> u32;\n    fn if_version_string() -> *const c_char;\n    fn if_error_string(a0: c_int) -> *const c_char;\n    fn if_init() -> c_int;\n    fn if_deinit();\n    fn if_is_initialized() -> c_int;\n    fn if_part_count() -> u32;\n    fn if_part_name(a0: u32) -> *const c_char;\n    fn if_select_parts(a0: u32) -> u32;\n    fn if_selected_parts() -> u32;\n    fn if_template_register(a0: *const c_char) -> c_int;\n    fn if_registered_part_count() -> u32;\n    fn if_cache_record(a0: c_int);\n    fn if_cache_hits() -> u64;\n    fn if_cache_misses() -> u64;\n    fn if_set_jit(a0: c_int);\n    fn if_get_jit() -> c_int;\n    fn if_set_memory_limit_mb(a0: u32);\n    fn if_get_memory_limit_mb() -> u32;\n    fn if_set_cache_limit_mb(a0: u32);\n    fn if_get_cache_limit_mb() -> u32;\n    fn if_set_tor(a0: c_int);\n    fn if_get_tor() -> c_int;\n    fn if_part_info_size() -> u32;\n    fn if_template_answer() -> c_int;\n    fn if_template_name() -> *const c_char;\n    fn if_template_version() -> *const c_char;\n    fn if_template_version_code() -> u32;\n    fn if_template_info() -> PartInfo;\n    fn if_template_capabilities() -> u32;\n    fn if_template_init() -> c_int;\n    fn if_template_deinit();\n    fn if_template_is_initialized() -> c_int;\n    fn if_template_init_count() -> u32;\n    fn if_template_last_error() -> c_int;\n    fn if_template_set_jit(a0: c_int);\n    fn if_template_get_jit() -> c_int;\n    fn if_template_set_memory_limit_mb(a0: u32);\n    fn if_template_get_memory_limit_mb() -> u32;\n    fn if_template_set_cache_limit_mb(a0: u32);\n    fn if_template_get_cache_limit_mb() -> u32;\n    fn if_template_set_tor(a0: c_int);\n    fn if_template_get_tor() -> c_int;\n    fn if_template_eval(a0: *const c_char) -> c_int;\n    fn if_template_eval_into(a0: *const c_char, a1: *mut c_char, a2: usize) -> c_int;\n    fn if_template_render(a0: *const c_char, a1: u32, a2: u32) -> c_int;\n}\n\npub fn illca_version_rs() -> u32 { unsafe { illca_version() } }\npub fn fin_version_rs() -> u32 { unsafe { fin_version() } }\npub fn if_version_rs() -> u32 { unsafe { if_version() } }\npub fn illca_info_rs() -> PartInfo { unsafe { illca_info() } }\npub fn fin_info_rs() -> PartInfo { unsafe { fin_info() } }\npub fn part_info_size() -> u32 { unsafe { if_part_info_size() } }\npub fn version_string() -> Option<&'static str> {\n    let p = unsafe { if_version_string() };\n    if p.is_null() { None } else { unsafe { CStr::from_ptr(p) }.to_str().ok() }\n}\npub fn template_answer() -> i32 { unsafe { if_template_answer() } }\npub fn init() -> i32 { unsafe { if_init() } }\npub fn deinit() { unsafe { if_deinit() } }\npub fn is_initialized() -> bool { unsafe { if_is_initialized() != 0 } }\n" },
        .{ "ifcore.go", "package ifcore\n\n// Full ABI via cgo + ifcore.h (all 50 exports callable as\n// C.<name>); wrappers below cover a subset.\n\n/*\n#cgo LDFLAGS: -L${SRCDIR}/../../dist -lifcore -Wl,-rpath,${SRCDIR}/../../dist\n#include \"ifcore.h\"\n*/\nimport \"C\"\n\nfunc IllcaVersion() uint32 { return uint32(C.illca_version()) }\nfunc FinVersion() uint32   { return uint32(C.fin_version()) }\nfunc Version() uint32      { return uint32(C.if_version()) }\n\n// IllcaInfo returns (size, name, version); size must equal\n// PartInfoSize() or the library layout differs from this header.\nfunc checkedInfo(info C.if_part_info) (uint32, string, uint32) {\n\t// C.GoString(NULL) is \"\", which would pass as an unnamed\n\t// part; a size this header does not know means the fields\n\t// after it cannot be trusted either.\n\tif info.name == nil || uint32(info.size) != PartInfoSize() {\n\t\tpanic(\"ifcore: if_part_info layout mismatch or NULL name\")\n\t}\n\treturn uint32(info.size), C.GoString(info.name), uint32(info.version)\n}\nfunc IllcaInfo() (uint32, string, uint32) { return checkedInfo(C.illca_info()) }\nfunc FinInfo() (uint32, string, uint32)   { return checkedInfo(C.fin_info()) }\nfunc PartInfoSize() uint32  { return uint32(C.if_part_info_size()) }\nfunc TemplateAnswer() int32 { return int32(C.if_template_answer()) }\nfunc VersionString() string {\n\ttext := C.if_version_string()\n\tif text == nil {\n\t\tpanic(\"ifcore: if_version_string returned NULL\")\n\t}\n\treturn C.GoString(text)\n}\nfunc Init() int32           { return int32(C.if_init()) }\nfunc Deinit()               { C.if_deinit() }\nfunc IsInitialized() bool   { return C.if_is_initialized() != 0 }\n" },
        .{ "ifcore.py", "# Full iF C ABI (v0.1a1) via ctypes. Set IFCORE_LIB to libifcore.so.\nimport ctypes, os, sys\n_default = 'libifcore.dylib' if sys.platform == 'darwin' else 'ifcore.dll' if sys.platform.startswith('win') else 'libifcore.so'\n_lib_path = os.environ.get('IFCORE_LIB', _default)\nif not _lib_path:\n    raise RuntimeError('IFCORE_LIB is set but empty')\n_lib = ctypes.CDLL(_lib_path)\n\nclass PartInfo(ctypes.Structure):\n    _fields_ = [('size', ctypes.c_uint32), ('name', ctypes.c_char_p),\n                ('version', ctypes.c_uint32)]\n\n_U32, _I, _U64, _S, _V = (ctypes.c_uint32, ctypes.c_int, ctypes.c_uint64,\n                          ctypes.c_char_p, None)\nfor _n, _r, _a in [\n    ('illca_version', _U32, []), ('illca_info', PartInfo, []),\n    ('fin_version', _U32, []), ('fin_info', PartInfo, []),\n    ('if_version', _U32, []), ('if_version_string', _S, []),\n    ('if_error_string', _S, [_I]), ('if_init', _I, []),\n    ('if_deinit', _V, []), ('if_is_initialized', _I, []),\n    ('if_part_count', _U32, []), ('if_part_name', _S, [_U32]),\n    ('if_select_parts', _U32, [_U32]), ('if_selected_parts', _U32, []),\n    ('if_template_register', _I, [_S]),\n    ('if_registered_part_count', _U32, []),\n    ('if_cache_record', _V, [_I]), ('if_cache_hits', _U64, []),\n    ('if_cache_misses', _U64, []), ('if_set_jit', _V, [_I]),\n    ('if_get_jit', _I, []), ('if_set_memory_limit_mb', _V, [_U32]),\n    ('if_get_memory_limit_mb', _U32, []),\n    ('if_set_cache_limit_mb', _V, [_U32]),\n    ('if_get_cache_limit_mb', _U32, []), ('if_set_tor', _V, [_I]),\n    ('if_get_tor', _I, []), ('if_part_info_size', _U32, []),\n    ('if_template_answer', _I, []), ('if_template_name', _S, []),\n    ('if_template_version', _S, []),\n    ('if_template_version_code', _U32, []),\n    ('if_template_info', PartInfo, []),\n    ('if_template_capabilities', _U32, []),\n    ('if_template_init', _I, []), ('if_template_deinit', _V, []),\n    ('if_template_is_initialized', _I, []),\n    ('if_template_init_count', _U32, []),\n    ('if_template_last_error', _I, []),\n    ('if_template_set_jit', _V, [_I]), ('if_template_get_jit', _I, []),\n    ('if_template_set_memory_limit_mb', _V, [_U32]),\n    ('if_template_get_memory_limit_mb', _U32, []),\n    ('if_template_set_cache_limit_mb', _V, [_U32]),\n    ('if_template_get_cache_limit_mb', _U32, []),\n    ('if_template_set_tor', _V, [_I]), ('if_template_get_tor', _I, []),\n    ('if_template_eval', _I, [_S]),\n    ('if_template_eval_into', _I, [_S, ctypes.c_char_p, ctypes.c_size_t]),\n    ('if_template_render', _I, [_S, _U32, _U32]),\n]:\n    _f = getattr(_lib, _n)  # missing symbol = stale lib: fail at import\n    _f.restype = _r\n    _f.argtypes = _a\n\nif _lib.if_part_info_size() != ctypes.sizeof(PartInfo):\n    raise RuntimeError('if_part_info layout mismatch: lib size %r, '\n                       'binding size %r' % (_lib.if_part_info_size(),\n                                            ctypes.sizeof(PartInfo)))\n\ndef _info(fn):\n    v = fn()\n    if v.size != ctypes.sizeof(PartInfo) or \\\n            _lib.if_part_info_size() != ctypes.sizeof(PartInfo):\n        raise RuntimeError('if_part_info layout mismatch: lib size %r, '\n                           'binding size %r' % (v.size,\n                                                ctypes.sizeof(PartInfo)))\n    if not v.name:\n        raise RuntimeError('if_part_info name is NULL (stale library?)')\n    return (v.name.decode(), v.version)\n\ndef illca_version(): return _lib.illca_version()\ndef fin_version(): return _lib.fin_version()\ndef illca_info(): return _info(_lib.illca_info)\ndef fin_info(): return _info(_lib.fin_info)\ndef template_info(): return _info(_lib.if_template_info)\ndef template_answer(): return _lib.if_template_answer()\ndef version_string():\n    v = _lib.if_version_string()\n    if not v:\n        raise RuntimeError('if_version_string returned NULL')\n    return v.decode()\ndef error_string(code):\n    # ctypes wraps out-of-range ints instead of refusing them.\n    if isinstance(code, bool) or not isinstance(code, int) \\\n            or not -2147483648 <= code <= 2147483647:\n        raise ValueError('error code out of int32 range: %r' % (code,))\n    v = _lib.if_error_string(code)\n    if not v:\n        raise RuntimeError('if_error_string returned NULL')\n    return v.decode()\ndef part_name(i):\n    if isinstance(i, bool) or not isinstance(i, int) \\\n            or not 0 <= i <= 4294967295:\n        raise ValueError('part index out of uint32 range: %r' % (i,))\n    v = _lib.if_part_name(i)\n    return v.decode() if v else None\ndef template_eval_into(script, size=256):\n    # Returns (code, bytes). Negative code = abi error; a return value\n    # >= buffer size means \"needed that many bytes\", so retry bigger.\n    if isinstance(size, bool) or not isinstance(size, int) \\\n            or not 1 <= size <= 16777216:\n        raise ValueError('buffer size out of range: %r' % (size,))\n    data = script.encode() if isinstance(script, str) else script\n    if not isinstance(data, (bytes, bytearray)) or b'\\x00' in data:\n        # A NUL would silently truncate the script at the C string.\n        raise ValueError('script must be str/bytes without NUL')\n    while True:\n        buf = ctypes.create_string_buffer(size)\n        code = _lib.if_template_eval_into(bytes(data), buf, size)\n        if code < 0 or code < size:\n            return (code, buf.value if code >= 0 else b'')\n        size = code + 1\n        if size > 16777216:\n            raise RuntimeError('eval result over 16MB cap')\n" },
        .{ "ifcore.d.ts", "export declare function illcaVersion(): number;\nexport declare function finVersion(): number;\nexport declare function ifVersion(): number;\nexport declare function templateAnswer(): number;\n" },
        .{ "ifcore.js", "// Node N-API addon, all 50 ABI functions: `ifcm bindings`\n// builds dist/ifcore.node (see ifcore_napi.zig). Set\n// IFCORE_NODE to its path to override. Fails loudly when the\n// addon is missing instead of pretending.\nconst path = require('path');\n// An explicit IFCORE_NODE is a contract: empty, or a path that\n// fails to load, must fail here instead of silently loading a\n// different addon from a fallback candidate.\nlet addon = null;\nlet lastError = null;\nif (process.env.IFCORE_NODE !== undefined) {\n  if (!process.env.IFCORE_NODE) {\n    throw new Error('IFCORE_NODE is set but empty');\n  }\n  addon = require(process.env.IFCORE_NODE);\n} else {\n  const candidates = [\n    path.join(__dirname, 'ifcore.node'),\n    path.join(__dirname, '..', '..', 'dist', 'ifcore.node'),\n  ];\n  for (const candidate of candidates) {\n    try { addon = require(candidate); break; } catch (e) { lastError = e; }\n  }\n  if (!addon) {\n    throw new Error('ifcore.node not found (run `ifcm bindings`, or set ' +\n      'IFCORE_NODE): ' + (lastError && lastError.message));\n  }\n}\n// A stale addon missing exports would surface as undefined\n// functions at call time; refuse it at load instead.\nfor (const name of [\n  'illcaVersion', 'illcaInfo', 'finVersion', 'finInfo', 'ifVersion',\n  'versionString', 'errorString', 'init', 'deinit', 'isInitialized',\n  'partCount', 'partName', 'selectParts', 'selectedParts',\n  'templateRegister', 'registeredPartCount', 'cacheRecord',\n  'cacheHits', 'cacheMisses', 'setJit', 'getJit', 'setMemoryLimitMb',\n  'getMemoryLimitMb', 'setCacheLimitMb', 'getCacheLimitMb', 'setTor',\n  'getTor', 'partInfoSize', 'templateAnswer', 'templateName',\n  'templateVersion', 'templateVersionCode', 'templateInfo',\n  'templateCapabilities', 'templateInit', 'templateDeinit',\n  'templateIsInitialized', 'templateInitCount', 'templateLastError',\n  'templateSetJit', 'templateGetJit', 'templateSetMemoryLimitMb',\n  'templateGetMemoryLimitMb', 'templateSetCacheLimitMb',\n  'templateGetCacheLimitMb', 'templateSetTor', 'templateGetTor',\n  'templateEval', 'templateEvalInto', 'templateRender',\n]) {\n  if (typeof addon[name] !== 'function') {\n    throw new Error('ifcore.node is missing export: ' + name);\n  }\n}\nmodule.exports = {\n  illcaVersion: addon.illcaVersion,\n  illcaInfo: addon.illcaInfo,\n  finVersion: addon.finVersion,\n  finInfo: addon.finInfo,\n  ifVersion: addon.ifVersion,\n  versionString: addon.versionString,\n  errorString: addon.errorString,\n  init: addon.init,\n  deinit: addon.deinit,\n  isInitialized: addon.isInitialized,\n  partCount: addon.partCount,\n  partName: addon.partName,\n  selectParts: addon.selectParts,\n  selectedParts: addon.selectedParts,\n  templateRegister: addon.templateRegister,\n  registeredPartCount: addon.registeredPartCount,\n  cacheRecord: addon.cacheRecord,\n  cacheHits: addon.cacheHits,\n  cacheMisses: addon.cacheMisses,\n  setJit: addon.setJit,\n  getJit: addon.getJit,\n  setMemoryLimitMb: addon.setMemoryLimitMb,\n  getMemoryLimitMb: addon.getMemoryLimitMb,\n  setCacheLimitMb: addon.setCacheLimitMb,\n  getCacheLimitMb: addon.getCacheLimitMb,\n  setTor: addon.setTor,\n  getTor: addon.getTor,\n  partInfoSize: addon.partInfoSize,\n  templateAnswer: addon.templateAnswer,\n  templateName: addon.templateName,\n  templateVersion: addon.templateVersion,\n  templateVersionCode: addon.templateVersionCode,\n  templateInfo: addon.templateInfo,\n  templateCapabilities: addon.templateCapabilities,\n  templateInit: addon.templateInit,\n  templateDeinit: addon.templateDeinit,\n  templateIsInitialized: addon.templateIsInitialized,\n  templateInitCount: addon.templateInitCount,\n  templateLastError: addon.templateLastError,\n  templateSetJit: addon.templateSetJit,\n  templateGetJit: addon.templateGetJit,\n  templateSetMemoryLimitMb: addon.templateSetMemoryLimitMb,\n  templateGetMemoryLimitMb: addon.templateGetMemoryLimitMb,\n  templateSetCacheLimitMb: addon.templateSetCacheLimitMb,\n  templateGetCacheLimitMb: addon.templateGetCacheLimitMb,\n  templateSetTor: addon.templateSetTor,\n  templateGetTor: addon.templateGetTor,\n  templateEval: addon.templateEval,\n  templateEvalInto: addon.templateEvalInto,\n  templateRender: addon.templateRender,\n};\n" },
        .{ "IFCore.swift", "// Full ABI via the CIfCore module (all 50 exports in\n// ifcore.h are callable directly); wrappers cover a subset. The CIfCore module comes\n// from module.modulemap in this directory (see its build line);\n// without that module on the search path this file fails to\n// compile instead of failing at link time with missing symbols.\nimport CIfCore\n\npublic func illcaVersion() -> UInt32 { illca_version() }\npublic func finVersion() -> UInt32 { fin_version() }\npublic func ifVersion() -> UInt32 { if_version() }\npublic func templateAnswer() -> Int32 { if_template_answer() }\npublic func versionString() -> String {\n    guard let text = if_version_string() else {\n        preconditionFailure(\"if_version_string returned NULL\")\n    }\n    return String(cString: text)\n}\npublic func illcaInfo() -> (size: UInt32, name: String, version: UInt32) {\n    let info = illca_info()\n    guard info.size == if_part_info_size(),\n          info.size == UInt32(MemoryLayout<if_part_info>.size),\n          let name = info.name else {\n        preconditionFailure(\"if_part_info layout mismatch or NULL name\")\n    }\n    return (info.size, String(cString: name), info.version)\n}\n" },
        .{ "IFCore.kt", "// JNI glue: `ifcm bindings` builds dist/libifcore_jni.so exporting\n// Java_IFCore_* symbols (see ifcore_jni.zig), all 50 ABI\n// functions. Put dist/ on java.library.path. @JvmStatic makes\n// these static methods of class IFCore (default package);\n// moving the class changes JNI symbols. PartInfo:\n// <name>Info() returns longArrayOf(size, version).\nobject IFCore {\n    init { System.loadLibrary(\"ifcore_jni\") }\n    @JvmStatic external fun illcaVersion(): Int\n    @JvmStatic external fun illcaInfo(): LongArray?\n    @JvmStatic external fun illcaInfoName(): String?\n    @JvmStatic external fun finVersion(): Int\n    @JvmStatic external fun finInfo(): LongArray?\n    @JvmStatic external fun finInfoName(): String?\n    @JvmStatic external fun ifVersion(): Int\n    @JvmStatic external fun versionString(): String?\n    @JvmStatic external fun errorString(a0: Int): String?\n    @JvmStatic external fun init(): Int\n    @JvmStatic external fun deinit(): Unit\n    @JvmStatic external fun isInitialized(): Int\n    @JvmStatic external fun partCount(): Int\n    @JvmStatic external fun partName(a0: Int): String?\n    @JvmStatic external fun selectParts(a0: Int): Int\n    @JvmStatic external fun selectedParts(): Int\n    @JvmStatic external fun templateRegister(a0: String?): Int\n    @JvmStatic external fun registeredPartCount(): Int\n    @JvmStatic external fun cacheRecord(a0: Int): Unit\n    @JvmStatic external fun cacheHits(): Long\n    @JvmStatic external fun cacheMisses(): Long\n    @JvmStatic external fun setJit(a0: Int): Unit\n    @JvmStatic external fun getJit(): Int\n    @JvmStatic external fun setMemoryLimitMb(a0: Int): Unit\n    @JvmStatic external fun getMemoryLimitMb(): Int\n    @JvmStatic external fun setCacheLimitMb(a0: Int): Unit\n    @JvmStatic external fun getCacheLimitMb(): Int\n    @JvmStatic external fun setTor(a0: Int): Unit\n    @JvmStatic external fun getTor(): Int\n    @JvmStatic external fun partInfoSize(): Int\n    @JvmStatic external fun templateAnswer(): Int\n    @JvmStatic external fun templateName(): String?\n    @JvmStatic external fun templateVersion(): String?\n    @JvmStatic external fun templateVersionCode(): Int\n    @JvmStatic external fun templateInfo(): LongArray?\n    @JvmStatic external fun templateInfoName(): String?\n    @JvmStatic external fun templateCapabilities(): Int\n    @JvmStatic external fun templateInit(): Int\n    @JvmStatic external fun templateDeinit(): Unit\n    @JvmStatic external fun templateIsInitialized(): Int\n    @JvmStatic external fun templateInitCount(): Int\n    @JvmStatic external fun templateLastError(): Int\n    @JvmStatic external fun templateSetJit(a0: Int): Unit\n    @JvmStatic external fun templateGetJit(): Int\n    @JvmStatic external fun templateSetMemoryLimitMb(a0: Int): Unit\n    @JvmStatic external fun templateGetMemoryLimitMb(): Int\n    @JvmStatic external fun templateSetCacheLimitMb(a0: Int): Unit\n    @JvmStatic external fun templateGetCacheLimitMb(): Int\n    @JvmStatic external fun templateSetTor(a0: Int): Unit\n    @JvmStatic external fun templateGetTor(): Int\n    @JvmStatic external fun templateEval(a0: String?): Int\n    @JvmStatic external fun templateEvalInto(a0: String?, a1: ByteArray?): Int\n    @JvmStatic external fun templateRender(a0: String?, a1: Int, a2: Int): Int\n}\n" },
        .{ "IFCore.cs", "using System;\nusing System.Runtime.InteropServices;\n// Full 50-export ABI declarations (ifcore.h); string returns are\n// IntPtr for Marshal.PtrToStringAnsi. libifcore must be on the\n// loader path (dist/ after `ifcm bindings`).\npublic static class IFCore {\n    [StructLayout(LayoutKind.Sequential)]\n    public struct PartInfo {\n        public uint Size;\n        public IntPtr Name;\n        public uint Version;\n    }\n    [DllImport(\"ifcore\", CallingConvention = CallingConvention.Cdecl)]\n    public static extern uint illca_version();\n    [DllImport(\"ifcore\", CallingConvention = CallingConvention.Cdecl)]\n    public static extern PartInfo illca_info();\n    [DllImport(\"ifcore\", CallingConvention = CallingConvention.Cdecl)]\n    public static extern uint fin_version();\n    [DllImport(\"ifcore\", CallingConvention = CallingConvention.Cdecl)]\n    public static extern PartInfo fin_info();\n    [DllImport(\"ifcore\", CallingConvention = CallingConvention.Cdecl)]\n    public static extern uint if_version();\n    [DllImport(\"ifcore\", CallingConvention = CallingConvention.Cdecl)]\n    public static extern IntPtr if_version_string();\n    [DllImport(\"ifcore\", CallingConvention = CallingConvention.Cdecl)]\n    public static extern IntPtr if_error_string(int a0);\n    [DllImport(\"ifcore\", CallingConvention = CallingConvention.Cdecl)]\n    public static extern int if_init();\n    [DllImport(\"ifcore\", CallingConvention = CallingConvention.Cdecl)]\n    public static extern void if_deinit();\n    [DllImport(\"ifcore\", CallingConvention = CallingConvention.Cdecl)]\n    public static extern int if_is_initialized();\n    [DllImport(\"ifcore\", CallingConvention = CallingConvention.Cdecl)]\n    public static extern uint if_part_count();\n    [DllImport(\"ifcore\", CallingConvention = CallingConvention.Cdecl)]\n    public static extern IntPtr if_part_name(uint a0);\n    [DllImport(\"ifcore\", CallingConvention = CallingConvention.Cdecl)]\n    public static extern uint if_select_parts(uint a0);\n    [DllImport(\"ifcore\", CallingConvention = CallingConvention.Cdecl)]\n    public static extern uint if_selected_parts();\n    [DllImport(\"ifcore\", CallingConvention = CallingConvention.Cdecl)]\n    public static extern int if_template_register(string a0);\n    [DllImport(\"ifcore\", CallingConvention = CallingConvention.Cdecl)]\n    public static extern uint if_registered_part_count();\n    [DllImport(\"ifcore\", CallingConvention = CallingConvention.Cdecl)]\n    public static extern void if_cache_record(int a0);\n    [DllImport(\"ifcore\", CallingConvention = CallingConvention.Cdecl)]\n    public static extern ulong if_cache_hits();\n    [DllImport(\"ifcore\", CallingConvention = CallingConvention.Cdecl)]\n    public static extern ulong if_cache_misses();\n    [DllImport(\"ifcore\", CallingConvention = CallingConvention.Cdecl)]\n    public static extern void if_set_jit(int a0);\n    [DllImport(\"ifcore\", CallingConvention = CallingConvention.Cdecl)]\n    public static extern int if_get_jit();\n    [DllImport(\"ifcore\", CallingConvention = CallingConvention.Cdecl)]\n    public static extern void if_set_memory_limit_mb(uint a0);\n    [DllImport(\"ifcore\", CallingConvention = CallingConvention.Cdecl)]\n    public static extern uint if_get_memory_limit_mb();\n    [DllImport(\"ifcore\", CallingConvention = CallingConvention.Cdecl)]\n    public static extern void if_set_cache_limit_mb(uint a0);\n    [DllImport(\"ifcore\", CallingConvention = CallingConvention.Cdecl)]\n    public static extern uint if_get_cache_limit_mb();\n    [DllImport(\"ifcore\", CallingConvention = CallingConvention.Cdecl)]\n    public static extern void if_set_tor(int a0);\n    [DllImport(\"ifcore\", CallingConvention = CallingConvention.Cdecl)]\n    public static extern int if_get_tor();\n    [DllImport(\"ifcore\", CallingConvention = CallingConvention.Cdecl)]\n    public static extern uint if_part_info_size();\n    [DllImport(\"ifcore\", CallingConvention = CallingConvention.Cdecl)]\n    public static extern int if_template_answer();\n    [DllImport(\"ifcore\", CallingConvention = CallingConvention.Cdecl)]\n    public static extern IntPtr if_template_name();\n    [DllImport(\"ifcore\", CallingConvention = CallingConvention.Cdecl)]\n    public static extern IntPtr if_template_version();\n    [DllImport(\"ifcore\", CallingConvention = CallingConvention.Cdecl)]\n    public static extern uint if_template_version_code();\n    [DllImport(\"ifcore\", CallingConvention = CallingConvention.Cdecl)]\n    public static extern PartInfo if_template_info();\n    [DllImport(\"ifcore\", CallingConvention = CallingConvention.Cdecl)]\n    public static extern uint if_template_capabilities();\n    [DllImport(\"ifcore\", CallingConvention = CallingConvention.Cdecl)]\n    public static extern int if_template_init();\n    [DllImport(\"ifcore\", CallingConvention = CallingConvention.Cdecl)]\n    public static extern void if_template_deinit();\n    [DllImport(\"ifcore\", CallingConvention = CallingConvention.Cdecl)]\n    public static extern int if_template_is_initialized();\n    [DllImport(\"ifcore\", CallingConvention = CallingConvention.Cdecl)]\n    public static extern uint if_template_init_count();\n    [DllImport(\"ifcore\", CallingConvention = CallingConvention.Cdecl)]\n    public static extern int if_template_last_error();\n    [DllImport(\"ifcore\", CallingConvention = CallingConvention.Cdecl)]\n    public static extern void if_template_set_jit(int a0);\n    [DllImport(\"ifcore\", CallingConvention = CallingConvention.Cdecl)]\n    public static extern int if_template_get_jit();\n    [DllImport(\"ifcore\", CallingConvention = CallingConvention.Cdecl)]\n    public static extern void if_template_set_memory_limit_mb(uint a0);\n    [DllImport(\"ifcore\", CallingConvention = CallingConvention.Cdecl)]\n    public static extern uint if_template_get_memory_limit_mb();\n    [DllImport(\"ifcore\", CallingConvention = CallingConvention.Cdecl)]\n    public static extern void if_template_set_cache_limit_mb(uint a0);\n    [DllImport(\"ifcore\", CallingConvention = CallingConvention.Cdecl)]\n    public static extern uint if_template_get_cache_limit_mb();\n    [DllImport(\"ifcore\", CallingConvention = CallingConvention.Cdecl)]\n    public static extern void if_template_set_tor(int a0);\n    [DllImport(\"ifcore\", CallingConvention = CallingConvention.Cdecl)]\n    public static extern int if_template_get_tor();\n    [DllImport(\"ifcore\", CallingConvention = CallingConvention.Cdecl)]\n    public static extern int if_template_eval(string a0);\n    [DllImport(\"ifcore\", CallingConvention = CallingConvention.Cdecl)]\n    public static extern int if_template_eval_into(string a0, IntPtr a1, UIntPtr a2);\n    [DllImport(\"ifcore\", CallingConvention = CallingConvention.Cdecl)]\n    public static extern int if_template_render(string a0, uint a1, uint a2);\n    // The raw string externs above truncate at an embedded\n    // NUL during Ansi marshaling; these wrappers refuse a\n    // null or NUL-bearing argument instead of evaluating a\n    // prefix of what the caller wrote.\n    private static string CheckedArg(string a0) {\n        if (a0 == null) throw new ArgumentNullException(nameof(a0));\n        if (a0.IndexOf('\\0') >= 0)\n            throw new ArgumentException(\n                \"argument contains an embedded NUL\", nameof(a0));\n        return a0;\n    }\n    public static int TemplateRegister(string a0) =>\n        if_template_register(CheckedArg(a0));\n    public static int TemplateEval(string a0) =>\n        if_template_eval(CheckedArg(a0));\n    public static int TemplateEvalInto(string a0, IntPtr a1,\n            UIntPtr a2) =>\n        if_template_eval_into(CheckedArg(a0), a1, a2);\n    public static int TemplateRender(string a0, uint a1,\n            uint a2) =>\n        if_template_render(CheckedArg(a0), a1, a2);\n    public static string VersionString() =>\n        Marshal.PtrToStringAnsi(if_version_string())\n        ?? throw new InvalidOperationException(\n            \"if_version_string returned NULL\");\n    // Refuse a layout this binding does not understand instead of\n    // reading shifted fields.\n    private static (string Name, uint Version) Checked(PartInfo info) {\n        int expected = Marshal.SizeOf<PartInfo>();\n        if (info.Size != expected || info.Size != if_part_info_size())\n            throw new InvalidOperationException(\n                $\"if_part_info layout mismatch: lib {info.Size}, binding {expected}\");\n        return (Marshal.PtrToStringAnsi(info.Name)\n            ?? throw new InvalidOperationException(\n                \"if_part_info name is NULL\"), info.Version);\n    }\n    public static (string Name, uint Version) IllcaInfo() => Checked(illca_info());\n    public static (string Name, uint Version) FinInfo() => Checked(fin_info());\n    public static (string Name, uint Version) TemplateInfo() => Checked(if_template_info());\n}\n" },
        .{ "ifcore.rb", "# Full 50-export ABI declarations (Fiddle); full ABI in ifcore.h.\n# PartInfo is returned by value; check info.size against\n# if_part_info_size() before trusting name/version.\nrequire 'fiddle'\nrequire 'fiddle/import'\nmodule IFCore\n  extend Fiddle::Importer\n  if ENV.key?('IFCORE_LIB') && ENV['IFCORE_LIB'].empty?\n    raise 'IFCORE_LIB is set but empty'\n  end\n  dlload ENV.fetch('IFCORE_LIB', 'libifcore.so')\n  PartInfo = struct(['unsigned int size', 'char* name',\n                     'unsigned int version'])\n  extern 'unsigned int illca_version()'\n  extern 'PartInfo illca_info()'\n  extern 'unsigned int fin_version()'\n  extern 'PartInfo fin_info()'\n  extern 'unsigned int if_version()'\n  extern 'char* if_version_string()'\n  extern 'char* if_error_string(int)'\n  extern 'int if_init()'\n  extern 'void if_deinit()'\n  extern 'int if_is_initialized()'\n  extern 'unsigned int if_part_count()'\n  extern 'char* if_part_name(unsigned int)'\n  extern 'unsigned int if_select_parts(unsigned int)'\n  extern 'unsigned int if_selected_parts()'\n  extern 'int if_template_register(char*)'\n  extern 'unsigned int if_registered_part_count()'\n  extern 'void if_cache_record(int)'\n  extern 'unsigned long long if_cache_hits()'\n  extern 'unsigned long long if_cache_misses()'\n  extern 'void if_set_jit(int)'\n  extern 'int if_get_jit()'\n  extern 'void if_set_memory_limit_mb(unsigned int)'\n  extern 'unsigned int if_get_memory_limit_mb()'\n  extern 'void if_set_cache_limit_mb(unsigned int)'\n  extern 'unsigned int if_get_cache_limit_mb()'\n  extern 'void if_set_tor(int)'\n  extern 'int if_get_tor()'\n  extern 'unsigned int if_part_info_size()'\n  extern 'int if_template_answer()'\n  extern 'char* if_template_name()'\n  extern 'char* if_template_version()'\n  extern 'unsigned int if_template_version_code()'\n  extern 'PartInfo if_template_info()'\n  extern 'unsigned int if_template_capabilities()'\n  extern 'int if_template_init()'\n  extern 'void if_template_deinit()'\n  extern 'int if_template_is_initialized()'\n  extern 'unsigned int if_template_init_count()'\n  extern 'int if_template_last_error()'\n  extern 'void if_template_set_jit(int)'\n  extern 'int if_template_get_jit()'\n  extern 'void if_template_set_memory_limit_mb(unsigned int)'\n  extern 'unsigned int if_template_get_memory_limit_mb()'\n  extern 'void if_template_set_cache_limit_mb(unsigned int)'\n  extern 'unsigned int if_template_get_cache_limit_mb()'\n  extern 'void if_template_set_tor(int)'\n  extern 'int if_template_get_tor()'\n  extern 'int if_template_eval(char*)'\n  extern 'int if_template_eval_into(char*, char*, unsigned long)'\n  extern 'int if_template_render(char*, unsigned int, unsigned int)'\n  def self.version_string\n    ptr = if_version_string\n    raise 'if_version_string returned NULL' if ptr.nil? || ptr.null?\n    ptr.to_s\n  end\n  # The raw char* externs truncate at an embedded NUL; these\n  # wrappers refuse instead of evaluating a shorter string\n  # than the caller wrote.\n  def self.checked_string(value)\n    unless value.is_a?(String) && !value.include?(\"\\0\")\n      raise ArgumentError, 'argument must be a String without NUL'\n    end\n    value\n  end\n  def self.template_register_checked(name)\n    if_template_register(checked_string(name))\n  end\n  def self.template_eval_checked(script)\n    if_template_eval(checked_string(script))\n  end\n  def self.template_render_checked(url, width, height)\n    if_template_render(checked_string(url), width, height)\n  end\nend\n" },
        .{ "ifcore.php", "<?php\n// Full 50-export ABI declarations; full ABI in ifcore.h.\n// Requires ext-ffi enabled. Every declared function is callable\n// as $ifcore_ffi-><name>(...).\n$ifcore_lib = getenv('IFCORE_LIB');\nif ($ifcore_lib === '') {\n    throw new RuntimeException('IFCORE_LIB is set but empty');\n}\n$ifcore_ffi = FFI::cdef(\n    'typedef struct { unsigned int size; const char* name; unsigned int version; } if_part_info;' .\n    'unsigned int illca_version(void);' .\n    'if_part_info illca_info(void);' .\n    'unsigned int fin_version(void);' .\n    'if_part_info fin_info(void);' .\n    'unsigned int if_version(void);' .\n    'const char* if_version_string(void);' .\n    'const char* if_error_string(int);' .\n    'int if_init(void);' .\n    'void if_deinit(void);' .\n    'int if_is_initialized(void);' .\n    'unsigned int if_part_count(void);' .\n    'const char* if_part_name(unsigned int);' .\n    'unsigned int if_select_parts(unsigned int);' .\n    'unsigned int if_selected_parts(void);' .\n    'int if_template_register(const char*);' .\n    'unsigned int if_registered_part_count(void);' .\n    'void if_cache_record(int);' .\n    'unsigned long long if_cache_hits(void);' .\n    'unsigned long long if_cache_misses(void);' .\n    'void if_set_jit(int);' .\n    'int if_get_jit(void);' .\n    'void if_set_memory_limit_mb(unsigned int);' .\n    'unsigned int if_get_memory_limit_mb(void);' .\n    'void if_set_cache_limit_mb(unsigned int);' .\n    'unsigned int if_get_cache_limit_mb(void);' .\n    'void if_set_tor(int);' .\n    'int if_get_tor(void);' .\n    'unsigned int if_part_info_size(void);' .\n    'int if_template_answer(void);' .\n    'const char* if_template_name(void);' .\n    'const char* if_template_version(void);' .\n    'unsigned int if_template_version_code(void);' .\n    'if_part_info if_template_info(void);' .\n    'unsigned int if_template_capabilities(void);' .\n    'int if_template_init(void);' .\n    'void if_template_deinit(void);' .\n    'int if_template_is_initialized(void);' .\n    'unsigned int if_template_init_count(void);' .\n    'int if_template_last_error(void);' .\n    'void if_template_set_jit(int);' .\n    'int if_template_get_jit(void);' .\n    'void if_template_set_memory_limit_mb(unsigned int);' .\n    'unsigned int if_template_get_memory_limit_mb(void);' .\n    'void if_template_set_cache_limit_mb(unsigned int);' .\n    'unsigned int if_template_get_cache_limit_mb(void);' .\n    'void if_template_set_tor(int);' .\n    'int if_template_get_tor(void);' .\n    'int if_template_eval(const char*);' .\n    'int if_template_eval_into(const char*, char*, size_t);' .\n    'int if_template_render(const char*, unsigned int, unsigned int);',\n    $ifcore_lib === false ? 'libifcore.so' : $ifcore_lib);\n// A stale library with a different PartInfo layout must fail at\n// load, not hand shifted fields to the first info caller.\nif (FFI::sizeof($ifcore_ffi->type('if_part_info'))\n        !== $ifcore_ffi->if_part_info_size()) {\n    throw new RuntimeException('if_part_info layout mismatch');\n}\nfunction ifcore_illca_version(): int {\n    global $ifcore_ffi;\n    return $ifcore_ffi->illca_version();\n}\nfunction ifcore_fin_version(): int {\n    global $ifcore_ffi;\n    return $ifcore_ffi->fin_version();\n}\nfunction ifcore_template_answer(): int {\n    global $ifcore_ffi;\n    return $ifcore_ffi->if_template_answer();\n}\n" },
        .{ "ifcore.lua", "-- Full 50-export ABI declarations (LuaJIT FFI); full ABI in\n-- ifcore.h. The returned table exposes lib, so every declared\n-- function is callable as lib.<name>(...).\nlocal ffi = require('ffi')\nffi.cdef[[\ntypedef struct { unsigned int size; const char* name; unsigned int version; } if_part_info;\nunsigned int illca_version(void);\nif_part_info illca_info(void);\nunsigned int fin_version(void);\nif_part_info fin_info(void);\nunsigned int if_version(void);\nconst char* if_version_string(void);\nconst char* if_error_string(int);\nint if_init(void);\nvoid if_deinit(void);\nint if_is_initialized(void);\nunsigned int if_part_count(void);\nconst char* if_part_name(unsigned int);\nunsigned int if_select_parts(unsigned int);\nunsigned int if_selected_parts(void);\nint if_template_register(const char*);\nunsigned int if_registered_part_count(void);\nvoid if_cache_record(int);\nunsigned long long if_cache_hits(void);\nunsigned long long if_cache_misses(void);\nvoid if_set_jit(int);\nint if_get_jit(void);\nvoid if_set_memory_limit_mb(unsigned int);\nunsigned int if_get_memory_limit_mb(void);\nvoid if_set_cache_limit_mb(unsigned int);\nunsigned int if_get_cache_limit_mb(void);\nvoid if_set_tor(int);\nint if_get_tor(void);\nunsigned int if_part_info_size(void);\nint if_template_answer(void);\nconst char* if_template_name(void);\nconst char* if_template_version(void);\nunsigned int if_template_version_code(void);\nif_part_info if_template_info(void);\nunsigned int if_template_capabilities(void);\nint if_template_init(void);\nvoid if_template_deinit(void);\nint if_template_is_initialized(void);\nunsigned int if_template_init_count(void);\nint if_template_last_error(void);\nvoid if_template_set_jit(int);\nint if_template_get_jit(void);\nvoid if_template_set_memory_limit_mb(unsigned int);\nunsigned int if_template_get_memory_limit_mb(void);\nvoid if_template_set_cache_limit_mb(unsigned int);\nunsigned int if_template_get_cache_limit_mb(void);\nvoid if_template_set_tor(int);\nint if_template_get_tor(void);\nint if_template_eval(const char*);\nint if_template_eval_into(const char*, char*, size_t);\nint if_template_render(const char*, unsigned int, unsigned int);\n]]\nlocal lib_path = os.getenv('IFCORE_LIB')\nif lib_path == '' then error('IFCORE_LIB is set but empty') end\nlocal lib = ffi.load(lib_path or 'ifcore')\nif lib.if_part_info_size() ~= ffi.sizeof('if_part_info') then\n  error('if_part_info layout mismatch with libifcore')\nend\nreturn {\n  lib = lib,\n  illca_version = function() return lib.illca_version() end,\n  fin_version = function() return lib.fin_version() end,\n  if_version = function() return lib.if_version() end,\n  template_answer = function() return lib.if_template_answer() end,\n}\n" },
        .{ "ifcore.pl", "# Full 50-export ABI declarations (FFI::Platypus); full ABI\n# in ifcore.h. PartInfo returns by value as a record.\nuse strict;\nuse warnings;\nuse FFI::Platypus;\npackage IFCore::PartInfo {\n  use FFI::Platypus::Record;\n  record_layout_1(uint32 => 'size', string => 'name',\n                  uint32 => 'version');\n}\npackage IFCore;\ndie \"IFCORE_LIB is set but empty\\n\"\n  if defined $ENV{IFCORE_LIB} && $ENV{IFCORE_LIB} eq '';\nmy $ffi = FFI::Platypus->new(api => 2,\n                             lib => $ENV{IFCORE_LIB} // 'libifcore.so');\n$ffi->type('record(IFCore::PartInfo)' => 'part_info');\n$ffi->attach(illca_version => [] => 'uint32');\n$ffi->attach(illca_info => [] => 'part_info');\n$ffi->attach(fin_version => [] => 'uint32');\n$ffi->attach(fin_info => [] => 'part_info');\n$ffi->attach(if_version => [] => 'uint32');\n$ffi->attach(if_version_string => [] => 'string');\n$ffi->attach(if_error_string => ['int'] => 'string');\n$ffi->attach(if_init => [] => 'int');\n$ffi->attach(if_deinit => [] => 'void');\n$ffi->attach(if_is_initialized => [] => 'int');\n$ffi->attach(if_part_count => [] => 'uint32');\n$ffi->attach(if_part_name => ['uint32'] => 'string');\n$ffi->attach(if_select_parts => ['uint32'] => 'uint32');\n$ffi->attach(if_selected_parts => [] => 'uint32');\n$ffi->attach(if_template_register => ['string'] => 'int');\n$ffi->attach(if_registered_part_count => [] => 'uint32');\n$ffi->attach(if_cache_record => ['int'] => 'void');\n$ffi->attach(if_cache_hits => [] => 'uint64');\n$ffi->attach(if_cache_misses => [] => 'uint64');\n$ffi->attach(if_set_jit => ['int'] => 'void');\n$ffi->attach(if_get_jit => [] => 'int');\n$ffi->attach(if_set_memory_limit_mb => ['uint32'] => 'void');\n$ffi->attach(if_get_memory_limit_mb => [] => 'uint32');\n$ffi->attach(if_set_cache_limit_mb => ['uint32'] => 'void');\n$ffi->attach(if_get_cache_limit_mb => [] => 'uint32');\n$ffi->attach(if_set_tor => ['int'] => 'void');\n$ffi->attach(if_get_tor => [] => 'int');\n$ffi->attach(if_part_info_size => [] => 'uint32');\n$ffi->attach(if_template_answer => [] => 'int');\n$ffi->attach(if_template_name => [] => 'string');\n$ffi->attach(if_template_version => [] => 'string');\n$ffi->attach(if_template_version_code => [] => 'uint32');\n$ffi->attach(if_template_info => [] => 'part_info');\n$ffi->attach(if_template_capabilities => [] => 'uint32');\n$ffi->attach(if_template_init => [] => 'int');\n$ffi->attach(if_template_deinit => [] => 'void');\n$ffi->attach(if_template_is_initialized => [] => 'int');\n$ffi->attach(if_template_init_count => [] => 'uint32');\n$ffi->attach(if_template_last_error => [] => 'int');\n$ffi->attach(if_template_set_jit => ['int'] => 'void');\n$ffi->attach(if_template_get_jit => [] => 'int');\n$ffi->attach(if_template_set_memory_limit_mb => ['uint32'] => 'void');\n$ffi->attach(if_template_get_memory_limit_mb => [] => 'uint32');\n$ffi->attach(if_template_set_cache_limit_mb => ['uint32'] => 'void');\n$ffi->attach(if_template_get_cache_limit_mb => [] => 'uint32');\n$ffi->attach(if_template_set_tor => ['int'] => 'void');\n$ffi->attach(if_template_get_tor => [] => 'int');\n$ffi->attach(if_template_eval => ['string'] => 'int');\n$ffi->attach(if_template_eval_into => ['string', 'opaque', 'size_t'] => 'int');\n$ffi->attach(if_template_render => ['string', 'uint32', 'uint32'] => 'int');\n1;\n" },
        .{ "IFCore.hs", "{-# LANGUAGE ForeignFunctionInterface #-}\n-- All 50 ABI functions (ifcore.h): 47 direct declarations plus\n-- the three PartInfo values through the if_*_info_into wrapper\n-- exports (Haskell FFI cannot return a struct by value). The\n-- wrapper writes into caller storage; check the size field\n-- against partInfoSize before trusting name/version.\n-- Link with -lifcore.\nmodule IFCore where\nimport Foreign.C.String (CString)\nimport Foreign.C.Types\nimport Foreign.Ptr (Ptr)\nimport Foreign.Storable (Storable (..), peekByteOff, pokeByteOff)\nforeign import ccall \"illca_version\" illcaVersion :: IO CUInt\nforeign import ccall \"fin_version\" finVersion :: IO CUInt\nforeign import ccall \"if_version\" version :: IO CUInt\nforeign import ccall \"if_version_string\" versionString :: IO CString\nforeign import ccall \"if_error_string\" errorString :: CInt -> IO CString\nforeign import ccall \"if_init\" init :: IO CInt\nforeign import ccall \"if_deinit\" deinit :: IO ()\nforeign import ccall \"if_is_initialized\" isInitialized :: IO CInt\nforeign import ccall \"if_part_count\" partCount :: IO CUInt\nforeign import ccall \"if_part_name\" partName :: CUInt -> IO CString\nforeign import ccall \"if_select_parts\" selectParts :: CUInt -> IO CUInt\nforeign import ccall \"if_selected_parts\" selectedParts :: IO CUInt\nforeign import ccall \"if_template_register\" templateRegister :: CString -> IO CInt\nforeign import ccall \"if_registered_part_count\" registeredPartCount :: IO CUInt\nforeign import ccall \"if_cache_record\" cacheRecord :: CInt -> IO ()\nforeign import ccall \"if_cache_hits\" cacheHits :: IO CULLong\nforeign import ccall \"if_cache_misses\" cacheMisses :: IO CULLong\nforeign import ccall \"if_set_jit\" setJit :: CInt -> IO ()\nforeign import ccall \"if_get_jit\" getJit :: IO CInt\nforeign import ccall \"if_set_memory_limit_mb\" setMemoryLimitMb :: CUInt -> IO ()\nforeign import ccall \"if_get_memory_limit_mb\" getMemoryLimitMb :: IO CUInt\nforeign import ccall \"if_set_cache_limit_mb\" setCacheLimitMb :: CUInt -> IO ()\nforeign import ccall \"if_get_cache_limit_mb\" getCacheLimitMb :: IO CUInt\nforeign import ccall \"if_set_tor\" setTor :: CInt -> IO ()\nforeign import ccall \"if_get_tor\" getTor :: IO CInt\nforeign import ccall \"if_part_info_size\" partInfoSize :: IO CUInt\nforeign import ccall \"if_template_answer\" templateAnswer :: IO CInt\nforeign import ccall \"if_template_name\" templateName :: IO CString\nforeign import ccall \"if_template_version\" templateVersion :: IO CString\nforeign import ccall \"if_template_version_code\" templateVersionCode :: IO CUInt\nforeign import ccall \"if_template_capabilities\" templateCapabilities :: IO CUInt\nforeign import ccall \"if_template_init\" templateInit :: IO CInt\nforeign import ccall \"if_template_deinit\" templateDeinit :: IO ()\nforeign import ccall \"if_template_is_initialized\" templateIsInitialized :: IO CInt\nforeign import ccall \"if_template_init_count\" templateInitCount :: IO CUInt\nforeign import ccall \"if_template_last_error\" templateLastError :: IO CInt\nforeign import ccall \"if_template_set_jit\" templateSetJit :: CInt -> IO ()\nforeign import ccall \"if_template_get_jit\" templateGetJit :: IO CInt\nforeign import ccall \"if_template_set_memory_limit_mb\" templateSetMemoryLimitMb :: CUInt -> IO ()\nforeign import ccall \"if_template_get_memory_limit_mb\" templateGetMemoryLimitMb :: IO CUInt\nforeign import ccall \"if_template_set_cache_limit_mb\" templateSetCacheLimitMb :: CUInt -> IO ()\nforeign import ccall \"if_template_get_cache_limit_mb\" templateGetCacheLimitMb :: IO CUInt\nforeign import ccall \"if_template_set_tor\" templateSetTor :: CInt -> IO ()\nforeign import ccall \"if_template_get_tor\" templateGetTor :: IO CInt\nforeign import ccall \"if_template_eval\" templateEval :: CString -> IO CInt\nforeign import ccall \"if_template_eval_into\" templateEvalInto :: CString -> Ptr CChar -> CSize -> IO CInt\nforeign import ccall \"if_template_render\" templateRender :: CString -> CUInt -> CUInt -> IO CInt\ndata PartInfo = PartInfo\n  { partInfoSizeField :: CUInt\n  , partInfoName :: CString\n  , partInfoVersion :: CUInt\n  }\n-- The wrapper writes the C struct into caller storage, so the\n-- record needs the C layout (size, padding, name, version) via\n-- Storable; the boxed heap representation is not that layout,\n-- and sizeOf must include the tail padding the wrapper writes.\npartInfoNameOffset :: Int\npartInfoNameOffset = alignment (undefined :: CString)\ninstance Storable PartInfo where\n  sizeOf _ =\n    let raw = partInfoNameOffset + sizeOf (undefined :: CString)\n              + sizeOf (undefined :: CUInt)\n        align = alignment (undefined :: CString)\n    in ((raw + align - 1) `div` align) * align\n  alignment _ = alignment (undefined :: CString)\n  peek ptr = do\n    size <- peekByteOff ptr 0\n    name <- peekByteOff ptr partInfoNameOffset\n    version <- peekByteOff ptr\n                 (partInfoNameOffset + sizeOf (undefined :: CString))\n    return (PartInfo size name version)\n  poke ptr (PartInfo size name version) = do\n    pokeByteOff ptr 0 size\n    pokeByteOff ptr partInfoNameOffset name\n    pokeByteOff ptr\n      (partInfoNameOffset + sizeOf (undefined :: CString)) version\nforeign import ccall \"if_illca_info_into\" illcaInfoInto :: Ptr PartInfo -> IO CInt\nforeign import ccall \"if_fin_info_into\" finInfoInto :: Ptr PartInfo -> IO CInt\nforeign import ccall \"if_template_info_into\" templateInfoInto :: Ptr PartInfo -> IO CInt\n" },
        .{ "ifcore.ml", "(* All 50 ABI functions. Version codes out of OCaml int\n   range return -1 (see stub). OCaml stub: `ifcm bindings`\n   builds dist/ifcore_ocaml_stub.o (see\n   ifcore_ocaml_stub.zig). Link example:\n     ocamlopt -o demo ifcore.ml main.ml \\\n       dist/ifcore_ocaml_stub.o dist/libifcore.a -cclib -lm\n   PartInfo is (size, name, version); check size against\n   if_part_info_size () before trusting the other fields. *)\nexternal illca_version : unit -> int = \"caml_ifcore_illca_version\"\nexternal illca_info : unit -> int * string * int = \"caml_ifcore_illca_info\"\nexternal fin_version : unit -> int = \"caml_ifcore_fin_version\"\nexternal fin_info : unit -> int * string * int = \"caml_ifcore_fin_info\"\nexternal if_version : unit -> int = \"caml_ifcore_if_version\"\nexternal if_version_string : unit -> string = \"caml_ifcore_if_version_string\"\nexternal if_error_string : int -> string = \"caml_ifcore_if_error_string\"\nexternal if_init : unit -> int = \"caml_ifcore_if_init\"\nexternal if_deinit : unit -> unit = \"caml_ifcore_if_deinit\"\nexternal if_is_initialized : unit -> int = \"caml_ifcore_if_is_initialized\"\nexternal if_part_count : unit -> int = \"caml_ifcore_if_part_count\"\nexternal if_part_name : int -> string = \"caml_ifcore_if_part_name\"\nexternal if_select_parts : int -> int = \"caml_ifcore_if_select_parts\"\nexternal if_selected_parts : unit -> int = \"caml_ifcore_if_selected_parts\"\nexternal if_template_register : string -> int = \"caml_ifcore_if_template_register\"\nexternal if_registered_part_count : unit -> int = \"caml_ifcore_if_registered_part_count\"\nexternal if_cache_record : int -> unit = \"caml_ifcore_if_cache_record\"\nexternal if_cache_hits : unit -> int64 = \"caml_ifcore_if_cache_hits\"\nexternal if_cache_misses : unit -> int64 = \"caml_ifcore_if_cache_misses\"\nexternal if_set_jit : int -> unit = \"caml_ifcore_if_set_jit\"\nexternal if_get_jit : unit -> int = \"caml_ifcore_if_get_jit\"\nexternal if_set_memory_limit_mb : int -> unit = \"caml_ifcore_if_set_memory_limit_mb\"\nexternal if_get_memory_limit_mb : unit -> int = \"caml_ifcore_if_get_memory_limit_mb\"\nexternal if_set_cache_limit_mb : int -> unit = \"caml_ifcore_if_set_cache_limit_mb\"\nexternal if_get_cache_limit_mb : unit -> int = \"caml_ifcore_if_get_cache_limit_mb\"\nexternal if_set_tor : int -> unit = \"caml_ifcore_if_set_tor\"\nexternal if_get_tor : unit -> int = \"caml_ifcore_if_get_tor\"\nexternal if_part_info_size : unit -> int = \"caml_ifcore_if_part_info_size\"\nexternal template_answer : unit -> int = \"caml_ifcore_template_answer\"\nexternal if_template_name : unit -> string = \"caml_ifcore_if_template_name\"\nexternal if_template_version : unit -> string = \"caml_ifcore_if_template_version\"\nexternal if_template_version_code : unit -> int = \"caml_ifcore_if_template_version_code\"\nexternal if_template_info : unit -> int * string * int = \"caml_ifcore_if_template_info\"\nexternal if_template_capabilities : unit -> int = \"caml_ifcore_if_template_capabilities\"\nexternal if_template_init : unit -> int = \"caml_ifcore_if_template_init\"\nexternal if_template_deinit : unit -> unit = \"caml_ifcore_if_template_deinit\"\nexternal if_template_is_initialized : unit -> int = \"caml_ifcore_if_template_is_initialized\"\nexternal if_template_init_count : unit -> int = \"caml_ifcore_if_template_init_count\"\nexternal if_template_last_error : unit -> int = \"caml_ifcore_if_template_last_error\"\nexternal if_template_set_jit : int -> unit = \"caml_ifcore_if_template_set_jit\"\nexternal if_template_get_jit : unit -> int = \"caml_ifcore_if_template_get_jit\"\nexternal if_template_set_memory_limit_mb : int -> unit = \"caml_ifcore_if_template_set_memory_limit_mb\"\nexternal if_template_get_memory_limit_mb : unit -> int = \"caml_ifcore_if_template_get_memory_limit_mb\"\nexternal if_template_set_cache_limit_mb : int -> unit = \"caml_ifcore_if_template_set_cache_limit_mb\"\nexternal if_template_get_cache_limit_mb : unit -> int = \"caml_ifcore_if_template_get_cache_limit_mb\"\nexternal if_template_set_tor : int -> unit = \"caml_ifcore_if_template_set_tor\"\nexternal if_template_get_tor : unit -> int = \"caml_ifcore_if_template_get_tor\"\nexternal if_template_eval : string -> int = \"caml_ifcore_if_template_eval\"\nexternal if_template_eval_into : string -> bytes -> int = \"caml_ifcore_if_template_eval_into\"\nexternal if_template_render : string -> int -> int -> int = \"caml_ifcore_if_template_render\"\n" },
        .{ "ifcore.erl", "%% NIF glue: `ifcm bindings` builds dist/libifcore_nif.so whose\n%% nif_init entry name is \"ifcore\" (see ifcore_nif.zig), all 50\n%% ABI functions. The .so must be findable at the path below;\n%% set IFCORE_NIF to override. Strings are latin1 lists,\n%% PartInfo is {Size, Name, Version}, void returns ok.\n-module(ifcore).\n-export([illca_version/0, illca_info/0, fin_version/0, fin_info/0, if_version/0, if_version_string/0, if_error_string/1, if_init/0, if_deinit/0, if_is_initialized/0, if_part_count/0, if_part_name/1, if_select_parts/1, if_selected_parts/0, if_template_register/1, if_registered_part_count/0, if_cache_record/1, if_cache_hits/0, if_cache_misses/0, if_set_jit/1, if_get_jit/0, if_set_memory_limit_mb/1, if_get_memory_limit_mb/0, if_set_cache_limit_mb/1, if_get_cache_limit_mb/0, if_set_tor/1, if_get_tor/0, if_part_info_size/0, template_answer/0, if_template_name/0, if_template_version/0, if_template_version_code/0, if_template_info/0, if_template_capabilities/0, if_template_init/0, if_template_deinit/0, if_template_is_initialized/0, if_template_init_count/0, if_template_last_error/0, if_template_set_jit/1, if_template_get_jit/0, if_template_set_memory_limit_mb/1, if_template_get_memory_limit_mb/0, if_template_set_cache_limit_mb/1, if_template_get_cache_limit_mb/0, if_template_set_tor/1, if_template_get_tor/0, if_template_eval/1, if_template_eval_into/2, if_template_render/3]).\n-on_load(init/0).\n\ninit() ->\n    case os:getenv(\"IFCORE_NIF\") of\n        \"\" -> {error, \"IFCORE_NIF is set but empty\"};\n        Env ->\n            Path = case Env of\n                       false -> \"./libifcore_nif\";\n                       P -> P\n                   end,\n            case erlang:load_nif(Path, 0) of\n                ok -> ok;\n                %% Reload would keep the old glue running while\n                %% reporting success; refuse so stale code is\n                %% never mistaken for the new library.\n                {error, {reload, _}} -> {error, {reload, stale_nif_glue}};\n                {error, Reason} -> {error, Reason}\n            end\n    end.\n\nillca_version() -> erlang:nif_error(not_loaded).\nillca_info() -> erlang:nif_error(not_loaded).\nfin_version() -> erlang:nif_error(not_loaded).\nfin_info() -> erlang:nif_error(not_loaded).\nif_version() -> erlang:nif_error(not_loaded).\nif_version_string() -> erlang:nif_error(not_loaded).\nif_error_string(_0) -> erlang:nif_error(not_loaded).\nif_init() -> erlang:nif_error(not_loaded).\nif_deinit() -> erlang:nif_error(not_loaded).\nif_is_initialized() -> erlang:nif_error(not_loaded).\nif_part_count() -> erlang:nif_error(not_loaded).\nif_part_name(_0) -> erlang:nif_error(not_loaded).\nif_select_parts(_0) -> erlang:nif_error(not_loaded).\nif_selected_parts() -> erlang:nif_error(not_loaded).\nif_template_register(_0) -> erlang:nif_error(not_loaded).\nif_registered_part_count() -> erlang:nif_error(not_loaded).\nif_cache_record(_0) -> erlang:nif_error(not_loaded).\nif_cache_hits() -> erlang:nif_error(not_loaded).\nif_cache_misses() -> erlang:nif_error(not_loaded).\nif_set_jit(_0) -> erlang:nif_error(not_loaded).\nif_get_jit() -> erlang:nif_error(not_loaded).\nif_set_memory_limit_mb(_0) -> erlang:nif_error(not_loaded).\nif_get_memory_limit_mb() -> erlang:nif_error(not_loaded).\nif_set_cache_limit_mb(_0) -> erlang:nif_error(not_loaded).\nif_get_cache_limit_mb() -> erlang:nif_error(not_loaded).\nif_set_tor(_0) -> erlang:nif_error(not_loaded).\nif_get_tor() -> erlang:nif_error(not_loaded).\nif_part_info_size() -> erlang:nif_error(not_loaded).\ntemplate_answer() -> erlang:nif_error(not_loaded).\nif_template_name() -> erlang:nif_error(not_loaded).\nif_template_version() -> erlang:nif_error(not_loaded).\nif_template_version_code() -> erlang:nif_error(not_loaded).\nif_template_info() -> erlang:nif_error(not_loaded).\nif_template_capabilities() -> erlang:nif_error(not_loaded).\nif_template_init() -> erlang:nif_error(not_loaded).\nif_template_deinit() -> erlang:nif_error(not_loaded).\nif_template_is_initialized() -> erlang:nif_error(not_loaded).\nif_template_init_count() -> erlang:nif_error(not_loaded).\nif_template_last_error() -> erlang:nif_error(not_loaded).\nif_template_set_jit(_0) -> erlang:nif_error(not_loaded).\nif_template_get_jit() -> erlang:nif_error(not_loaded).\nif_template_set_memory_limit_mb(_0) -> erlang:nif_error(not_loaded).\nif_template_get_memory_limit_mb() -> erlang:nif_error(not_loaded).\nif_template_set_cache_limit_mb(_0) -> erlang:nif_error(not_loaded).\nif_template_get_cache_limit_mb() -> erlang:nif_error(not_loaded).\nif_template_set_tor(_0) -> erlang:nif_error(not_loaded).\nif_template_get_tor() -> erlang:nif_error(not_loaded).\nif_template_eval(_0) -> erlang:nif_error(not_loaded).\nif_template_eval_into(_0, _1) -> erlang:nif_error(not_loaded).\nif_template_render(_0, _1, _2) -> erlang:nif_error(not_loaded).\n" },
        .{ "ifcore.ex", "# NIF glue: `ifcm bindings` builds dist/libifcore_nif_elixir.so\n# whose nif_init entry name is \"Elixir.IFCore\" (see\n# ifcore_nif_elixir.zig), all 50 ABI functions. Set\n# IFCORE_NIF_ELIXIR to the library path without extension.\n# Strings are charlists, PartInfo is {size, name, version}.\ndefmodule IFCore do\n  @on_load :load_nif\n\n  def load_nif do\n    path = System.get_env(\"IFCORE_NIF_ELIXIR\", \"./libifcore_nif_elixir\")\n    if path == \"\" do\n      {:error, \"IFCORE_NIF_ELIXIR is set but empty\"}\n    else\n      case :erlang.load_nif(String.to_charlist(path), 0) do\n        :ok -> :ok\n        # Reload would keep the old glue running while reporting\n        # success; refuse so stale code is never mistaken for\n        # the new library.\n        {:error, {:reload, _}} -> {:error, {:reload, :stale_nif_glue}}\n        {:error, reason} -> {:error, reason}\n      end\n    end\n  end\n\n  def illca_version(), do: :erlang.nif_error(:not_loaded)\n  def illca_info(), do: :erlang.nif_error(:not_loaded)\n  def fin_version(), do: :erlang.nif_error(:not_loaded)\n  def fin_info(), do: :erlang.nif_error(:not_loaded)\n  def if_version(), do: :erlang.nif_error(:not_loaded)\n  def if_version_string(), do: :erlang.nif_error(:not_loaded)\n  def if_error_string(_a0), do: :erlang.nif_error(:not_loaded)\n  def if_init(), do: :erlang.nif_error(:not_loaded)\n  def if_deinit(), do: :erlang.nif_error(:not_loaded)\n  def if_is_initialized(), do: :erlang.nif_error(:not_loaded)\n  def if_part_count(), do: :erlang.nif_error(:not_loaded)\n  def if_part_name(_a0), do: :erlang.nif_error(:not_loaded)\n  def if_select_parts(_a0), do: :erlang.nif_error(:not_loaded)\n  def if_selected_parts(), do: :erlang.nif_error(:not_loaded)\n  def if_template_register(_a0), do: :erlang.nif_error(:not_loaded)\n  def if_registered_part_count(), do: :erlang.nif_error(:not_loaded)\n  def if_cache_record(_a0), do: :erlang.nif_error(:not_loaded)\n  def if_cache_hits(), do: :erlang.nif_error(:not_loaded)\n  def if_cache_misses(), do: :erlang.nif_error(:not_loaded)\n  def if_set_jit(_a0), do: :erlang.nif_error(:not_loaded)\n  def if_get_jit(), do: :erlang.nif_error(:not_loaded)\n  def if_set_memory_limit_mb(_a0), do: :erlang.nif_error(:not_loaded)\n  def if_get_memory_limit_mb(), do: :erlang.nif_error(:not_loaded)\n  def if_set_cache_limit_mb(_a0), do: :erlang.nif_error(:not_loaded)\n  def if_get_cache_limit_mb(), do: :erlang.nif_error(:not_loaded)\n  def if_set_tor(_a0), do: :erlang.nif_error(:not_loaded)\n  def if_get_tor(), do: :erlang.nif_error(:not_loaded)\n  def if_part_info_size(), do: :erlang.nif_error(:not_loaded)\n  def template_answer(), do: :erlang.nif_error(:not_loaded)\n  def if_template_name(), do: :erlang.nif_error(:not_loaded)\n  def if_template_version(), do: :erlang.nif_error(:not_loaded)\n  def if_template_version_code(), do: :erlang.nif_error(:not_loaded)\n  def if_template_info(), do: :erlang.nif_error(:not_loaded)\n  def if_template_capabilities(), do: :erlang.nif_error(:not_loaded)\n  def if_template_init(), do: :erlang.nif_error(:not_loaded)\n  def if_template_deinit(), do: :erlang.nif_error(:not_loaded)\n  def if_template_is_initialized(), do: :erlang.nif_error(:not_loaded)\n  def if_template_init_count(), do: :erlang.nif_error(:not_loaded)\n  def if_template_last_error(), do: :erlang.nif_error(:not_loaded)\n  def if_template_set_jit(_a0), do: :erlang.nif_error(:not_loaded)\n  def if_template_get_jit(), do: :erlang.nif_error(:not_loaded)\n  def if_template_set_memory_limit_mb(_a0), do: :erlang.nif_error(:not_loaded)\n  def if_template_get_memory_limit_mb(), do: :erlang.nif_error(:not_loaded)\n  def if_template_set_cache_limit_mb(_a0), do: :erlang.nif_error(:not_loaded)\n  def if_template_get_cache_limit_mb(), do: :erlang.nif_error(:not_loaded)\n  def if_template_set_tor(_a0), do: :erlang.nif_error(:not_loaded)\n  def if_template_get_tor(), do: :erlang.nif_error(:not_loaded)\n  def if_template_eval(_a0), do: :erlang.nif_error(:not_loaded)\n  def if_template_eval_into(_a0, _a1), do: :erlang.nif_error(:not_loaded)\n  def if_template_render(_a0, _a1, _a2), do: :erlang.nif_error(:not_loaded)\nend\n" },
        .{ "IFCore.scala", "// JNI glue: `ifcm bindings` builds dist/libifcore_jni.so. A Scala\n// object's native methods live on class IFCore$, so the glue\n// exports Java_IFCore_00024_* symbols (see ifcore_jni.zig),\n// all 50 ABI functions. Put dist/ on java.library.path.\n// Default package assumed. PartInfo: <name>Info() returns\n// Array(size, version); <name>InfoName() returns the name.\nobject IFCore {\n  System.loadLibrary(\"ifcore_jni\")\n  @native def illcaVersion(): Int\n  @native def illcaInfo(): Array[Long]\n  @native def illcaInfoName(): String\n  @native def finVersion(): Int\n  @native def finInfo(): Array[Long]\n  @native def finInfoName(): String\n  @native def ifVersion(): Int\n  @native def versionString(): String\n  @native def errorString(a0: Int): String\n  @native def init(): Int\n  @native def deinit(): Unit\n  @native def isInitialized(): Int\n  @native def partCount(): Int\n  @native def partName(a0: Int): String\n  @native def selectParts(a0: Int): Int\n  @native def selectedParts(): Int\n  @native def templateRegister(a0: String): Int\n  @native def registeredPartCount(): Int\n  @native def cacheRecord(a0: Int): Unit\n  @native def cacheHits(): Long\n  @native def cacheMisses(): Long\n  @native def setJit(a0: Int): Unit\n  @native def getJit(): Int\n  @native def setMemoryLimitMb(a0: Int): Unit\n  @native def getMemoryLimitMb(): Int\n  @native def setCacheLimitMb(a0: Int): Unit\n  @native def getCacheLimitMb(): Int\n  @native def setTor(a0: Int): Unit\n  @native def getTor(): Int\n  @native def partInfoSize(): Int\n  @native def templateAnswer(): Int\n  @native def templateName(): String\n  @native def templateVersion(): String\n  @native def templateVersionCode(): Int\n  @native def templateInfo(): Array[Long]\n  @native def templateInfoName(): String\n  @native def templateCapabilities(): Int\n  @native def templateInit(): Int\n  @native def templateDeinit(): Unit\n  @native def templateIsInitialized(): Int\n  @native def templateInitCount(): Int\n  @native def templateLastError(): Int\n  @native def templateSetJit(a0: Int): Unit\n  @native def templateGetJit(): Int\n  @native def templateSetMemoryLimitMb(a0: Int): Unit\n  @native def templateGetMemoryLimitMb(): Int\n  @native def templateSetCacheLimitMb(a0: Int): Unit\n  @native def templateGetCacheLimitMb(): Int\n  @native def templateSetTor(a0: Int): Unit\n  @native def templateGetTor(): Int\n  @native def templateEval(a0: String): Int\n  @native def templateEvalInto(a0: String, a1: Array[Byte]): Int\n  @native def templateRender(a0: String, a1: Int, a2: Int): Int\n}\n" },
        .{ "ifcore.dart", "// All 50 ABI functions (ifcore.h): 47 direct declarations plus\n// the three PartInfo values through the if_*_info_into wrapper\n// exports, which write into caller storage. Check the size\n// field against partInfoSize() before trusting name/version.\nimport 'dart:ffi';\nimport 'dart:io';\n\nfinal _lib = DynamicLibrary.open(_libPath());\n\nString _libPath() {\n  final path = Platform.environment['IFCORE_LIB'];\n  if (path != null && path.isEmpty) {\n    throw StateError('IFCORE_LIB is set but empty');\n  }\n  return path ?? 'libifcore.so';\n}\nfinal illcaVersion =\n    _lib.lookupFunction<Uint32 Function(), int Function()>('illca_version');\nfinal finVersion =\n    _lib.lookupFunction<Uint32 Function(), int Function()>('fin_version');\nfinal version =\n    _lib.lookupFunction<Uint32 Function(), int Function()>('if_version');\nfinal versionString =\n    _lib.lookupFunction<Pointer<Uint8> Function(), Pointer<Uint8> Function()>('if_version_string');\nfinal errorString =\n    _lib.lookupFunction<Pointer<Uint8> Function(Int32), Pointer<Uint8> Function(int)>('if_error_string');\nfinal init =\n    _lib.lookupFunction<Int32 Function(), int Function()>('if_init');\nfinal deinit =\n    _lib.lookupFunction<Void Function(), void Function()>('if_deinit');\nfinal isInitialized =\n    _lib.lookupFunction<Int32 Function(), int Function()>('if_is_initialized');\nfinal partCount =\n    _lib.lookupFunction<Uint32 Function(), int Function()>('if_part_count');\nfinal partName =\n    _lib.lookupFunction<Pointer<Uint8> Function(Uint32), Pointer<Uint8> Function(int)>('if_part_name');\nfinal selectParts =\n    _lib.lookupFunction<Uint32 Function(Uint32), int Function(int)>('if_select_parts');\nfinal selectedParts =\n    _lib.lookupFunction<Uint32 Function(), int Function()>('if_selected_parts');\nfinal templateRegister =\n    _lib.lookupFunction<Int32 Function(Pointer<Uint8>), int Function(Pointer<Uint8>)>('if_template_register');\nfinal registeredPartCount =\n    _lib.lookupFunction<Uint32 Function(), int Function()>('if_registered_part_count');\nfinal cacheRecord =\n    _lib.lookupFunction<Void Function(Int32), void Function(int)>('if_cache_record');\nfinal cacheHits =\n    _lib.lookupFunction<Uint64 Function(), int Function()>('if_cache_hits');\nfinal cacheMisses =\n    _lib.lookupFunction<Uint64 Function(), int Function()>('if_cache_misses');\nfinal setJit =\n    _lib.lookupFunction<Void Function(Int32), void Function(int)>('if_set_jit');\nfinal getJit =\n    _lib.lookupFunction<Int32 Function(), int Function()>('if_get_jit');\nfinal setMemoryLimitMb =\n    _lib.lookupFunction<Void Function(Uint32), void Function(int)>('if_set_memory_limit_mb');\nfinal getMemoryLimitMb =\n    _lib.lookupFunction<Uint32 Function(), int Function()>('if_get_memory_limit_mb');\nfinal setCacheLimitMb =\n    _lib.lookupFunction<Void Function(Uint32), void Function(int)>('if_set_cache_limit_mb');\nfinal getCacheLimitMb =\n    _lib.lookupFunction<Uint32 Function(), int Function()>('if_get_cache_limit_mb');\nfinal setTor =\n    _lib.lookupFunction<Void Function(Int32), void Function(int)>('if_set_tor');\nfinal getTor =\n    _lib.lookupFunction<Int32 Function(), int Function()>('if_get_tor');\nfinal partInfoSize =\n    _lib.lookupFunction<Uint32 Function(), int Function()>('if_part_info_size');\nfinal templateAnswer =\n    _lib.lookupFunction<Int32 Function(), int Function()>('if_template_answer');\nfinal templateName =\n    _lib.lookupFunction<Pointer<Uint8> Function(), Pointer<Uint8> Function()>('if_template_name');\nfinal templateVersion =\n    _lib.lookupFunction<Pointer<Uint8> Function(), Pointer<Uint8> Function()>('if_template_version');\nfinal templateVersionCode =\n    _lib.lookupFunction<Uint32 Function(), int Function()>('if_template_version_code');\nfinal templateCapabilities =\n    _lib.lookupFunction<Uint32 Function(), int Function()>('if_template_capabilities');\nfinal templateInit =\n    _lib.lookupFunction<Int32 Function(), int Function()>('if_template_init');\nfinal templateDeinit =\n    _lib.lookupFunction<Void Function(), void Function()>('if_template_deinit');\nfinal templateIsInitialized =\n    _lib.lookupFunction<Int32 Function(), int Function()>('if_template_is_initialized');\nfinal templateInitCount =\n    _lib.lookupFunction<Uint32 Function(), int Function()>('if_template_init_count');\nfinal templateLastError =\n    _lib.lookupFunction<Int32 Function(), int Function()>('if_template_last_error');\nfinal templateSetJit =\n    _lib.lookupFunction<Void Function(Int32), void Function(int)>('if_template_set_jit');\nfinal templateGetJit =\n    _lib.lookupFunction<Int32 Function(), int Function()>('if_template_get_jit');\nfinal templateSetMemoryLimitMb =\n    _lib.lookupFunction<Void Function(Uint32), void Function(int)>('if_template_set_memory_limit_mb');\nfinal templateGetMemoryLimitMb =\n    _lib.lookupFunction<Uint32 Function(), int Function()>('if_template_get_memory_limit_mb');\nfinal templateSetCacheLimitMb =\n    _lib.lookupFunction<Void Function(Uint32), void Function(int)>('if_template_set_cache_limit_mb');\nfinal templateGetCacheLimitMb =\n    _lib.lookupFunction<Uint32 Function(), int Function()>('if_template_get_cache_limit_mb');\nfinal templateSetTor =\n    _lib.lookupFunction<Void Function(Int32), void Function(int)>('if_template_set_tor');\nfinal templateGetTor =\n    _lib.lookupFunction<Int32 Function(), int Function()>('if_template_get_tor');\nfinal templateEval =\n    _lib.lookupFunction<Int32 Function(Pointer<Uint8>), int Function(Pointer<Uint8>)>('if_template_eval');\nfinal templateEvalInto =\n    _lib.lookupFunction<Int32 Function(Pointer<Uint8>, Pointer<Uint8>, IntPtr), int Function(Pointer<Uint8>, Pointer<Uint8>, int)>('if_template_eval_into');\nfinal templateRender =\n    _lib.lookupFunction<Int32 Function(Pointer<Uint8>, Uint32, Uint32), int Function(Pointer<Uint8>, int, int)>('if_template_render');\nfinal class PartInfo extends Struct {\n  @Uint32()\n  external int size;\n  external Pointer<Uint8> name;\n  @Uint32()\n  external int version;\n}\n\nfinal illcaInfoInto = _lib.lookupFunction<\n    Int32 Function(Pointer<PartInfo>),\n    int Function(Pointer<PartInfo>)>('if_illca_info_into');\nfinal finInfoInto = _lib.lookupFunction<\n    Int32 Function(Pointer<PartInfo>),\n    int Function(Pointer<PartInfo>)>('if_fin_info_into');\nfinal templateInfoInto = _lib.lookupFunction<\n    Int32 Function(Pointer<PartInfo>),\n    int Function(Pointer<PartInfo>)>('if_template_info_into');\n\n// A stale library with a different PartInfo layout must fail at\n// load, not hand shifted fields to the first info caller.\nfinal _layoutCheck = () {\n  if (sizeOf<PartInfo>() != partInfoSize()) {\n    throw StateError('if_part_info layout mismatch: lib size '\n        '${partInfoSize()}, binding size ${sizeOf<PartInfo>()}');\n  }\n  return true;\n}();\n" },
        .{ "ifcore.jl", "# Full 50-export ABI declarations (ifcore.h).\nconst libifcore = get(ENV, \"IFCORE_LIB\", \"libifcore.so\")\nisempty(libifcore) && error(\"IFCORE_LIB is set but empty\")\nstruct IfPartInfo\n    size::UInt32\n    name::Cstring\n    version::UInt32\nend\nfieldoffset(IfPartInfo, 2) == sizeof(Ptr{Cvoid}) ||\n    error(\"IfPartInfo layout drift from if_part_info\")\nfieldoffset(IfPartInfo, 3) ==\n    fieldoffset(IfPartInfo, 2) + sizeof(Ptr{Cvoid}) ||\n    error(\"IfPartInfo layout drift from if_part_info\")\nillca_version() = ccall((:illca_version, libifcore), UInt32, ())\nillca_info() = ccall((:illca_info, libifcore), IfPartInfo, ())\nfin_version() = ccall((:fin_version, libifcore), UInt32, ())\nfin_info() = ccall((:fin_info, libifcore), IfPartInfo, ())\nif_version() = ccall((:if_version, libifcore), UInt32, ())\nif_version_string() = ccall((:if_version_string, libifcore), Cstring, ())\nif_error_string(a0) = ccall((:if_error_string, libifcore), Cstring, (Cint,), a0)\nif_init() = ccall((:if_init, libifcore), Cint, ())\nif_deinit() = ccall((:if_deinit, libifcore), Cvoid, ())\nif_is_initialized() = ccall((:if_is_initialized, libifcore), Cint, ())\nif_part_count() = ccall((:if_part_count, libifcore), UInt32, ())\nif_part_name(a0) = ccall((:if_part_name, libifcore), Cstring, (UInt32,), a0)\nif_select_parts(a0) = ccall((:if_select_parts, libifcore), UInt32, (UInt32,), a0)\nif_selected_parts() = ccall((:if_selected_parts, libifcore), UInt32, ())\nif_template_register(a0) = ccall((:if_template_register, libifcore), Cint, (Cstring,), a0)\nif_registered_part_count() = ccall((:if_registered_part_count, libifcore), UInt32, ())\nif_cache_record(a0) = ccall((:if_cache_record, libifcore), Cvoid, (Cint,), a0)\nif_cache_hits() = ccall((:if_cache_hits, libifcore), UInt64, ())\nif_cache_misses() = ccall((:if_cache_misses, libifcore), UInt64, ())\nif_set_jit(a0) = ccall((:if_set_jit, libifcore), Cvoid, (Cint,), a0)\nif_get_jit() = ccall((:if_get_jit, libifcore), Cint, ())\nif_set_memory_limit_mb(a0) = ccall((:if_set_memory_limit_mb, libifcore), Cvoid, (UInt32,), a0)\nif_get_memory_limit_mb() = ccall((:if_get_memory_limit_mb, libifcore), UInt32, ())\nif_set_cache_limit_mb(a0) = ccall((:if_set_cache_limit_mb, libifcore), Cvoid, (UInt32,), a0)\nif_get_cache_limit_mb() = ccall((:if_get_cache_limit_mb, libifcore), UInt32, ())\nif_set_tor(a0) = ccall((:if_set_tor, libifcore), Cvoid, (Cint,), a0)\nif_get_tor() = ccall((:if_get_tor, libifcore), Cint, ())\nif_part_info_size() = ccall((:if_part_info_size, libifcore), UInt32, ())\nif_template_answer() = ccall((:if_template_answer, libifcore), Cint, ())\nif_template_name() = ccall((:if_template_name, libifcore), Cstring, ())\nif_template_version() = ccall((:if_template_version, libifcore), Cstring, ())\nif_template_version_code() = ccall((:if_template_version_code, libifcore), UInt32, ())\nif_template_info() = ccall((:if_template_info, libifcore), IfPartInfo, ())\nif_template_capabilities() = ccall((:if_template_capabilities, libifcore), UInt32, ())\nif_template_init() = ccall((:if_template_init, libifcore), Cint, ())\nif_template_deinit() = ccall((:if_template_deinit, libifcore), Cvoid, ())\nif_template_is_initialized() = ccall((:if_template_is_initialized, libifcore), Cint, ())\nif_template_init_count() = ccall((:if_template_init_count, libifcore), UInt32, ())\nif_template_last_error() = ccall((:if_template_last_error, libifcore), Cint, ())\nif_template_set_jit(a0) = ccall((:if_template_set_jit, libifcore), Cvoid, (Cint,), a0)\nif_template_get_jit() = ccall((:if_template_get_jit, libifcore), Cint, ())\nif_template_set_memory_limit_mb(a0) = ccall((:if_template_set_memory_limit_mb, libifcore), Cvoid, (UInt32,), a0)\nif_template_get_memory_limit_mb() = ccall((:if_template_get_memory_limit_mb, libifcore), UInt32, ())\nif_template_set_cache_limit_mb(a0) = ccall((:if_template_set_cache_limit_mb, libifcore), Cvoid, (UInt32,), a0)\nif_template_get_cache_limit_mb() = ccall((:if_template_get_cache_limit_mb, libifcore), UInt32, ())\nif_template_set_tor(a0) = ccall((:if_template_set_tor, libifcore), Cvoid, (Cint,), a0)\nif_template_get_tor() = ccall((:if_template_get_tor, libifcore), Cint, ())\nif_template_eval(a0) = ccall((:if_template_eval, libifcore), Cint, (Cstring,), a0)\nif_template_eval_into(a0, a1, a2) = ccall((:if_template_eval_into, libifcore), Cint, (Cstring, Ptr{UInt8}, Csize_t), a0, a1, a2)\nif_template_render(a0, a1, a2) = ccall((:if_template_render, libifcore), Cint, (Cstring, UInt32, UInt32), a0, a1, a2)\ntemplate_answer() = if_template_answer()\n" },
        .{ "ifcore.R", "# R .Call binding, all 50 ABI functions: `ifcm bindings`\n# builds dist/libifcore_r.so with registered .Call routines\n# (see ifcore_r.zig). Set IFCORE_R_LIB to its path. Fails\n# loudly when the library is missing. PartInfo returns\n# list(size, name, version); u64 returns a double.\n.ifcore_lib <- Sys.getenv(\"IFCORE_R_LIB\", \"./libifcore_r.so\")\nif (!nzchar(.ifcore_lib)) {\n  stop(\"IFCORE_R_LIB is set but empty\")\n}\nif (!file.exists(.ifcore_lib)) {\n  stop(\"libifcore_r.so not found (run `ifcm bindings`, or set IFCORE_R_LIB): \",\n       .ifcore_lib)\n}\ndyn.load(.ifcore_lib)\nillca_version <- function() .Call(\"ifcore_illca_version\", PACKAGE = \"ifcore_r\")\nillca_info <- function() .Call(\"ifcore_illca_info\", PACKAGE = \"ifcore_r\")\nfin_version <- function() .Call(\"ifcore_fin_version\", PACKAGE = \"ifcore_r\")\nfin_info <- function() .Call(\"ifcore_fin_info\", PACKAGE = \"ifcore_r\")\nif_version <- function() .Call(\"ifcore_if_version\", PACKAGE = \"ifcore_r\")\nif_version_string <- function() .Call(\"ifcore_if_version_string\", PACKAGE = \"ifcore_r\")\nif_error_string <- function(a0) .Call(\"ifcore_if_error_string\", a0, PACKAGE = \"ifcore_r\")\nif_init <- function() .Call(\"ifcore_if_init\", PACKAGE = \"ifcore_r\")\nif_deinit <- function() .Call(\"ifcore_if_deinit\", PACKAGE = \"ifcore_r\")\nif_is_initialized <- function() .Call(\"ifcore_if_is_initialized\", PACKAGE = \"ifcore_r\")\nif_part_count <- function() .Call(\"ifcore_if_part_count\", PACKAGE = \"ifcore_r\")\nif_part_name <- function(a0) .Call(\"ifcore_if_part_name\", a0, PACKAGE = \"ifcore_r\")\nif_select_parts <- function(a0) .Call(\"ifcore_if_select_parts\", a0, PACKAGE = \"ifcore_r\")\nif_selected_parts <- function() .Call(\"ifcore_if_selected_parts\", PACKAGE = \"ifcore_r\")\nif_template_register <- function(a0) .Call(\"ifcore_if_template_register\", a0, PACKAGE = \"ifcore_r\")\nif_registered_part_count <- function() .Call(\"ifcore_if_registered_part_count\", PACKAGE = \"ifcore_r\")\nif_cache_record <- function(a0) .Call(\"ifcore_if_cache_record\", a0, PACKAGE = \"ifcore_r\")\nif_cache_hits <- function() .Call(\"ifcore_if_cache_hits\", PACKAGE = \"ifcore_r\")\nif_cache_misses <- function() .Call(\"ifcore_if_cache_misses\", PACKAGE = \"ifcore_r\")\nif_set_jit <- function(a0) .Call(\"ifcore_if_set_jit\", a0, PACKAGE = \"ifcore_r\")\nif_get_jit <- function() .Call(\"ifcore_if_get_jit\", PACKAGE = \"ifcore_r\")\nif_set_memory_limit_mb <- function(a0) .Call(\"ifcore_if_set_memory_limit_mb\", a0, PACKAGE = \"ifcore_r\")\nif_get_memory_limit_mb <- function() .Call(\"ifcore_if_get_memory_limit_mb\", PACKAGE = \"ifcore_r\")\nif_set_cache_limit_mb <- function(a0) .Call(\"ifcore_if_set_cache_limit_mb\", a0, PACKAGE = \"ifcore_r\")\nif_get_cache_limit_mb <- function() .Call(\"ifcore_if_get_cache_limit_mb\", PACKAGE = \"ifcore_r\")\nif_set_tor <- function(a0) .Call(\"ifcore_if_set_tor\", a0, PACKAGE = \"ifcore_r\")\nif_get_tor <- function() .Call(\"ifcore_if_get_tor\", PACKAGE = \"ifcore_r\")\nif_part_info_size <- function() .Call(\"ifcore_if_part_info_size\", PACKAGE = \"ifcore_r\")\ntemplate_answer <- function() .Call(\"ifcore_template_answer\", PACKAGE = \"ifcore_r\")\nif_template_name <- function() .Call(\"ifcore_if_template_name\", PACKAGE = \"ifcore_r\")\nif_template_version <- function() .Call(\"ifcore_if_template_version\", PACKAGE = \"ifcore_r\")\nif_template_version_code <- function() .Call(\"ifcore_if_template_version_code\", PACKAGE = \"ifcore_r\")\nif_template_info <- function() .Call(\"ifcore_if_template_info\", PACKAGE = \"ifcore_r\")\nif_template_capabilities <- function() .Call(\"ifcore_if_template_capabilities\", PACKAGE = \"ifcore_r\")\nif_template_init <- function() .Call(\"ifcore_if_template_init\", PACKAGE = \"ifcore_r\")\nif_template_deinit <- function() .Call(\"ifcore_if_template_deinit\", PACKAGE = \"ifcore_r\")\nif_template_is_initialized <- function() .Call(\"ifcore_if_template_is_initialized\", PACKAGE = \"ifcore_r\")\nif_template_init_count <- function() .Call(\"ifcore_if_template_init_count\", PACKAGE = \"ifcore_r\")\nif_template_last_error <- function() .Call(\"ifcore_if_template_last_error\", PACKAGE = \"ifcore_r\")\nif_template_set_jit <- function(a0) .Call(\"ifcore_if_template_set_jit\", a0, PACKAGE = \"ifcore_r\")\nif_template_get_jit <- function() .Call(\"ifcore_if_template_get_jit\", PACKAGE = \"ifcore_r\")\nif_template_set_memory_limit_mb <- function(a0) .Call(\"ifcore_if_template_set_memory_limit_mb\", a0, PACKAGE = \"ifcore_r\")\nif_template_get_memory_limit_mb <- function() .Call(\"ifcore_if_template_get_memory_limit_mb\", PACKAGE = \"ifcore_r\")\nif_template_set_cache_limit_mb <- function(a0) .Call(\"ifcore_if_template_set_cache_limit_mb\", a0, PACKAGE = \"ifcore_r\")\nif_template_get_cache_limit_mb <- function() .Call(\"ifcore_if_template_get_cache_limit_mb\", PACKAGE = \"ifcore_r\")\nif_template_set_tor <- function(a0) .Call(\"ifcore_if_template_set_tor\", a0, PACKAGE = \"ifcore_r\")\nif_template_get_tor <- function() .Call(\"ifcore_if_template_get_tor\", PACKAGE = \"ifcore_r\")\nif_template_eval <- function(a0) .Call(\"ifcore_if_template_eval\", a0, PACKAGE = \"ifcore_r\")\nif_template_eval_into <- function(a0, a1) .Call(\"ifcore_if_template_eval_into\", a0, a1, PACKAGE = \"ifcore_r\")\nif_template_render <- function(a0, a1, a2) .Call(\"ifcore_if_template_render\", a0, a1, a2, PACKAGE = \"ifcore_r\")\n" },
        .{ "ifcore.m", "% Subset binding (MATLAB); full ABI in ifcore.h.\n% libifcore and ifcore.h must be on the MATLAB path.\nif ~libisloaded('libifcore')\n    loadlibrary('libifcore', 'ifcore.h');\nend\ndisp(calllib('libifcore', 'illca_version'));\n" },
        .{ "ifcore.f90", "! Subset binding; full ABI in ifcore.h. Version codes are small\n! positive values, so the signed c_int32_t view is exact here; the\n! C type is uint32_t.\nprogram ifcore_demo\n  use iso_c_binding\n  interface\n    function illca_version() bind(C, name='illca_version')\n      import :: c_int32_t\n      integer(c_int32_t) :: illca_version\n    end function\n    function fin_version() bind(C, name='fin_version')\n      import :: c_int32_t\n      integer(c_int32_t) :: fin_version\n    end function\n    function if_template_answer() bind(C, name='if_template_answer')\n      import :: c_int\n      integer(c_int) :: if_template_answer\n    end function\n  end interface\n  print *, illca_version(), fin_version(), if_template_answer()\nend program\n" },
        .{ "ifcore.adb", "-- Subset binding; full ABI in ifcore.h. Link with -lifcore.\nwith Interfaces;\nwith Ada.Text_IO;\nprocedure Ifcore_Demo is\n   function Illca_Version return Interfaces.Unsigned_32\n     with Import, Convention => C, External_Name => \"illca_version\";\n   function Fin_Version return Interfaces.Unsigned_32\n     with Import, Convention => C, External_Name => \"fin_version\";\n   function Template_Answer return Interfaces.Integer_32\n     with Import, Convention => C, External_Name => \"if_template_answer\";\nbegin\n   Ada.Text_IO.Put_Line (Interfaces.Unsigned_32'Image (Illca_Version));\n   Ada.Text_IO.Put_Line (Interfaces.Unsigned_32'Image (Fin_Version));\n   Ada.Text_IO.Put_Line (Interfaces.Integer_32'Image (Template_Answer));\nend Ifcore_Demo;\n" },
        .{ "ifcore.d", "// Full 50-export ABI declarations (ifcore.h). Link with -lifcore.\nextern(C) struct IfPartInfo {\n    uint size;\n    const(char)* name;\n    uint version_;\n}\nstatic assert(IfPartInfo.size.offsetof == 0);\nstatic assert(IfPartInfo.name.offsetof == (void*).sizeof);\nstatic assert(IfPartInfo.version_.offsetof ==\n              IfPartInfo.name.offsetof + (void*).sizeof);\nextern(C) uint illca_version();\nextern(C) IfPartInfo illca_info();\nextern(C) uint fin_version();\nextern(C) IfPartInfo fin_info();\nextern(C) uint if_version();\nextern(C) const(char)* if_version_string();\nextern(C) const(char)* if_error_string(int);\nextern(C) int if_init();\nextern(C) void if_deinit();\nextern(C) int if_is_initialized();\nextern(C) uint if_part_count();\nextern(C) const(char)* if_part_name(uint);\nextern(C) uint if_select_parts(uint);\nextern(C) uint if_selected_parts();\nextern(C) int if_template_register(const(char)*);\nextern(C) uint if_registered_part_count();\nextern(C) void if_cache_record(int);\nextern(C) ulong if_cache_hits();\nextern(C) ulong if_cache_misses();\nextern(C) void if_set_jit(int);\nextern(C) int if_get_jit();\nextern(C) void if_set_memory_limit_mb(uint);\nextern(C) uint if_get_memory_limit_mb();\nextern(C) void if_set_cache_limit_mb(uint);\nextern(C) uint if_get_cache_limit_mb();\nextern(C) void if_set_tor(int);\nextern(C) int if_get_tor();\nextern(C) uint if_part_info_size();\nextern(C) int if_template_answer();\nextern(C) const(char)* if_template_name();\nextern(C) const(char)* if_template_version();\nextern(C) uint if_template_version_code();\nextern(C) IfPartInfo if_template_info();\nextern(C) uint if_template_capabilities();\nextern(C) int if_template_init();\nextern(C) void if_template_deinit();\nextern(C) int if_template_is_initialized();\nextern(C) uint if_template_init_count();\nextern(C) int if_template_last_error();\nextern(C) void if_template_set_jit(int);\nextern(C) int if_template_get_jit();\nextern(C) void if_template_set_memory_limit_mb(uint);\nextern(C) uint if_template_get_memory_limit_mb();\nextern(C) void if_template_set_cache_limit_mb(uint);\nextern(C) uint if_template_get_cache_limit_mb();\nextern(C) void if_template_set_tor(int);\nextern(C) int if_template_get_tor();\nextern(C) int if_template_eval(const(char)*);\nextern(C) int if_template_eval_into(const(char)*, char*, size_t);\nextern(C) int if_template_render(const(char)*, uint, uint);\n" },
        .{ "ifcore.nim", "# Full 50-export ABI declarations (ifcore.h).\ntype IfPartInfo* {.bycopy.} = object\n  size*: uint32\n  name*: cstring\n  version*: uint32\n# The mirror layout every binding assumes, checked at compile\n# time: a drifted field order fails the build instead of\n# reading shifted fields from a by-value return.\nstatic:\n  doAssert offsetOf(IfPartInfo, size) == 0\n  doAssert offsetOf(IfPartInfo, name) == sizeof(pointer)\n  doAssert offsetOf(IfPartInfo, version) ==\n    offsetOf(IfPartInfo, name) + sizeof(pointer)\n  doAssert sizeof(IfPartInfo) ==\n    offsetOf(IfPartInfo, version) + sizeof(pointer)\nproc illca_version*(): uint32 {.importc, dynlib: \"libifcore.so\".}\nproc illca_info*(): IfPartInfo {.importc, dynlib: \"libifcore.so\".}\nproc fin_version*(): uint32 {.importc, dynlib: \"libifcore.so\".}\nproc fin_info*(): IfPartInfo {.importc, dynlib: \"libifcore.so\".}\nproc if_version*(): uint32 {.importc, dynlib: \"libifcore.so\".}\nproc if_version_string*(): cstring {.importc, dynlib: \"libifcore.so\".}\nproc if_error_string*(a0: cint): cstring {.importc, dynlib: \"libifcore.so\".}\nproc if_init*(): cint {.importc, dynlib: \"libifcore.so\".}\nproc if_deinit*() {.importc, dynlib: \"libifcore.so\".}\nproc if_is_initialized*(): cint {.importc, dynlib: \"libifcore.so\".}\nproc if_part_count*(): uint32 {.importc, dynlib: \"libifcore.so\".}\nproc if_part_name*(a0: uint32): cstring {.importc, dynlib: \"libifcore.so\".}\nproc if_select_parts*(a0: uint32): uint32 {.importc, dynlib: \"libifcore.so\".}\nproc if_selected_parts*(): uint32 {.importc, dynlib: \"libifcore.so\".}\nproc if_template_register*(a0: cstring): cint {.importc, dynlib: \"libifcore.so\".}\nproc if_registered_part_count*(): uint32 {.importc, dynlib: \"libifcore.so\".}\nproc if_cache_record*(a0: cint) {.importc, dynlib: \"libifcore.so\".}\nproc if_cache_hits*(): uint64 {.importc, dynlib: \"libifcore.so\".}\nproc if_cache_misses*(): uint64 {.importc, dynlib: \"libifcore.so\".}\nproc if_set_jit*(a0: cint) {.importc, dynlib: \"libifcore.so\".}\nproc if_get_jit*(): cint {.importc, dynlib: \"libifcore.so\".}\nproc if_set_memory_limit_mb*(a0: uint32) {.importc, dynlib: \"libifcore.so\".}\nproc if_get_memory_limit_mb*(): uint32 {.importc, dynlib: \"libifcore.so\".}\nproc if_set_cache_limit_mb*(a0: uint32) {.importc, dynlib: \"libifcore.so\".}\nproc if_get_cache_limit_mb*(): uint32 {.importc, dynlib: \"libifcore.so\".}\nproc if_set_tor*(a0: cint) {.importc, dynlib: \"libifcore.so\".}\nproc if_get_tor*(): cint {.importc, dynlib: \"libifcore.so\".}\nproc if_part_info_size*(): uint32 {.importc, dynlib: \"libifcore.so\".}\nproc if_template_answer*(): cint {.importc, dynlib: \"libifcore.so\".}\nproc if_template_name*(): cstring {.importc, dynlib: \"libifcore.so\".}\nproc if_template_version*(): cstring {.importc, dynlib: \"libifcore.so\".}\nproc if_template_version_code*(): uint32 {.importc, dynlib: \"libifcore.so\".}\nproc if_template_info*(): IfPartInfo {.importc, dynlib: \"libifcore.so\".}\nproc if_template_capabilities*(): uint32 {.importc, dynlib: \"libifcore.so\".}\nproc if_template_init*(): cint {.importc, dynlib: \"libifcore.so\".}\nproc if_template_deinit*() {.importc, dynlib: \"libifcore.so\".}\nproc if_template_is_initialized*(): cint {.importc, dynlib: \"libifcore.so\".}\nproc if_template_init_count*(): uint32 {.importc, dynlib: \"libifcore.so\".}\nproc if_template_last_error*(): cint {.importc, dynlib: \"libifcore.so\".}\nproc if_template_set_jit*(a0: cint) {.importc, dynlib: \"libifcore.so\".}\nproc if_template_get_jit*(): cint {.importc, dynlib: \"libifcore.so\".}\nproc if_template_set_memory_limit_mb*(a0: uint32) {.importc, dynlib: \"libifcore.so\".}\nproc if_template_get_memory_limit_mb*(): uint32 {.importc, dynlib: \"libifcore.so\".}\nproc if_template_set_cache_limit_mb*(a0: uint32) {.importc, dynlib: \"libifcore.so\".}\nproc if_template_get_cache_limit_mb*(): uint32 {.importc, dynlib: \"libifcore.so\".}\nproc if_template_set_tor*(a0: cint) {.importc, dynlib: \"libifcore.so\".}\nproc if_template_get_tor*(): cint {.importc, dynlib: \"libifcore.so\".}\nproc if_template_eval*(a0: cstring): cint {.importc, dynlib: \"libifcore.so\".}\nproc if_template_eval_into*(a0: cstring, a1: ptr uint8, a2: uint): cint {.importc, dynlib: \"libifcore.so\".}\nproc if_template_render*(a0: cstring, a1: uint32, a2: uint32): cint {.importc, dynlib: \"libifcore.so\".}\n" },
        .{ "ifcore.cr", "# Full 50-export ABI declarations (ifcore.h).\n@[Link(\"ifcore\")]\nlib IFCore\n  struct PartInfo\n    size : UInt32\n    name : UInt8*\n    version : UInt32\n  end\n  fun illca_version() : UInt32\n  fun illca_info() : PartInfo\n  fun fin_version() : UInt32\n  fun fin_info() : PartInfo\n  fun if_version() : UInt32\n  fun if_version_string() : UInt8*\n  fun if_error_string(Int32) : UInt8*\n  fun if_init() : Int32\n  fun if_deinit() : Void\n  fun if_is_initialized() : Int32\n  fun if_part_count() : UInt32\n  fun if_part_name(UInt32) : UInt8*\n  fun if_select_parts(UInt32) : UInt32\n  fun if_selected_parts() : UInt32\n  fun if_template_register(UInt8*) : Int32\n  fun if_registered_part_count() : UInt32\n  fun if_cache_record(Int32) : Void\n  fun if_cache_hits() : UInt64\n  fun if_cache_misses() : UInt64\n  fun if_set_jit(Int32) : Void\n  fun if_get_jit() : Int32\n  fun if_set_memory_limit_mb(UInt32) : Void\n  fun if_get_memory_limit_mb() : UInt32\n  fun if_set_cache_limit_mb(UInt32) : Void\n  fun if_get_cache_limit_mb() : UInt32\n  fun if_set_tor(Int32) : Void\n  fun if_get_tor() : Int32\n  fun if_part_info_size() : UInt32\n  fun if_template_answer() : Int32\n  fun if_template_name() : UInt8*\n  fun if_template_version() : UInt8*\n  fun if_template_version_code() : UInt32\n  fun if_template_info() : PartInfo\n  fun if_template_capabilities() : UInt32\n  fun if_template_init() : Int32\n  fun if_template_deinit() : Void\n  fun if_template_is_initialized() : Int32\n  fun if_template_init_count() : UInt32\n  fun if_template_last_error() : Int32\n  fun if_template_set_jit(Int32) : Void\n  fun if_template_get_jit() : Int32\n  fun if_template_set_memory_limit_mb(UInt32) : Void\n  fun if_template_get_memory_limit_mb() : UInt32\n  fun if_template_set_cache_limit_mb(UInt32) : Void\n  fun if_template_get_cache_limit_mb() : UInt32\n  fun if_template_set_tor(Int32) : Void\n  fun if_template_get_tor() : Int32\n  fun if_template_eval(UInt8*) : Int32\n  fun if_template_eval_into(UInt8*, UInt8*, LibC::SizeT) : Int32\n  fun if_template_render(UInt8*, UInt32, UInt32) : Int32\nend\n\n# A stale library with a different PartInfo layout must fail at\n# load, not hand shifted fields to the first info caller.\nif sizeof(IFCore::PartInfo) != IFCore.if_part_info_size.to_i64\n  raise \"if_part_info layout mismatch: lib size \" \\\n        \"#{IFCore.if_part_info_size}, binding size \" \\\n        \"#{sizeof(IFCore::PartInfo)}\"\nend\n" },
        .{ "ifcore.zig", "// Full iF C ABI (v0.1a1), mirroring ifcore.h. Link libifcore.\npub const OK: c_int = 0;\npub const ERR_INVALID: c_int = -1;\npub const ERR_NOT_INITIALIZED: c_int = -2;\npub const ERR_NOT_IMPLEMENTED: c_int = -3;\npub const ERR_OUT_OF_MEMORY: c_int = -4;\npub const ERR_NETWORK: c_int = -5;\npub const ERR_TIMEOUT: c_int = -6;\npub const ERR_CANCELLED: c_int = -7;\npub const ERR_UNSUPPORTED: c_int = -8;\npub const CAP_EVAL: u32 = 1 << 0;\npub const CAP_RENDER: u32 = 1 << 1;\npub const CAP_TOR: u32 = 1 << 2;\npub const CAP_JIT: u32 = 1 << 3;\npub const PartInfo = extern struct {\n    size: u32,\n    name: [*:0]const u8,\n    version: u32,\n};\ncomptime {\n    // Mirror of abi.PartInfo: fail the build if this copy drifts\n    // from the library layout instead of reading shifted fields.\n    if (@offsetOf(PartInfo, \"size\") != 0 or\n        @offsetOf(PartInfo, \"name\") != @alignOf([*:0]const u8) or\n        @offsetOf(PartInfo, \"version\") !=\n            @offsetOf(PartInfo, \"name\") + @sizeOf([*:0]const u8))\n        @compileError(\"PartInfo layout drift from abi.PartInfo\");\n}\npub extern fn illca_version() u32;\npub extern fn illca_info() PartInfo;\npub extern fn fin_version() u32;\npub extern fn fin_info() PartInfo;\npub extern fn if_version() u32;\npub extern fn if_version_string() [*:0]const u8;\npub extern fn if_error_string(code: c_int) [*:0]const u8;\npub extern fn if_init() c_int;\npub extern fn if_deinit() void;\npub extern fn if_is_initialized() c_int;\npub extern fn if_part_count() u32;\npub extern fn if_part_name(index: u32) ?[*:0]const u8;\npub extern fn if_select_parts(mask: u32) u32;\npub extern fn if_selected_parts() u32;\npub extern fn if_template_register(name: ?[*:0]const u8) c_int;\npub extern fn if_registered_part_count() u32;\npub extern fn if_cache_record(hit: c_int) void;\npub extern fn if_cache_hits() u64;\npub extern fn if_cache_misses() u64;\npub extern fn if_set_jit(on: c_int) void;\npub extern fn if_get_jit() c_int;\npub extern fn if_set_memory_limit_mb(mb: u32) void;\npub extern fn if_get_memory_limit_mb() u32;\npub extern fn if_set_cache_limit_mb(mb: u32) void;\npub extern fn if_get_cache_limit_mb() u32;\npub extern fn if_set_tor(on: c_int) void;\npub extern fn if_get_tor() c_int;\npub extern fn if_part_info_size() u32;\npub extern fn if_template_answer() c_int;\npub extern fn if_template_name() [*:0]const u8;\npub extern fn if_template_version() [*:0]const u8;\npub extern fn if_template_version_code() u32;\npub extern fn if_template_info() PartInfo;\npub extern fn if_template_capabilities() u32;\npub extern fn if_template_init() c_int;\npub extern fn if_template_deinit() void;\npub extern fn if_template_is_initialized() c_int;\npub extern fn if_template_init_count() u32;\npub extern fn if_template_last_error() c_int;\npub extern fn if_template_set_jit(on: c_int) void;\npub extern fn if_template_get_jit() c_int;\npub extern fn if_template_set_memory_limit_mb(mb: u32) void;\npub extern fn if_template_get_memory_limit_mb() u32;\npub extern fn if_template_set_cache_limit_mb(mb: u32) void;\npub extern fn if_template_get_cache_limit_mb() u32;\npub extern fn if_template_set_tor(on: c_int) void;\npub extern fn if_template_get_tor() c_int;\npub extern fn if_template_eval(script: ?[*:0]const u8) c_int;\npub extern fn if_template_eval_into(script: ?[*:0]const u8, out: ?[*]u8, out_len: usize) c_int;\npub extern fn if_template_render(url: ?[*:0]const u8, width: u32, height: u32) c_int;\n// PartInfo out-parameter wrappers, mirroring ifcore.h.\npub extern fn if_illca_info_into(out: ?*PartInfo) c_int;\npub extern fn if_fin_info_into(out: ?*PartInfo) c_int;\npub extern fn if_template_info_into(out: ?*PartInfo) c_int;\n" },
        .{ "ifcore.sh", "#!/bin/sh\n# Shell has no direct FFI; call through the python3 ctypes bridge.\n# IFCORE_LIB must point at libifcore.so.\npython3 -c \"import ctypes,os,sys; p=os.environ.get('IFCORE_LIB'); sys.exit('IFCORE_LIB must point at libifcore.so') if not p else print(ctypes.CDLL(p).illca_version())\"\n" },
        .{ "ifcore.wat", ";; Wasm host imports for the iF C ABI (host provides these).\n(module\n  (import \"ifcore\" \"illca_version\" (func $illca_version (result i32)))\n  (import \"ifcore\" \"fin_version\" (func $fin_version (result i32)))\n  (import \"ifcore\" \"if_version\" (func $if_version (result i32)))\n  (export \"illca_version\" (func $illca_version))\n  (export \"fin_version\" (func $fin_version))\n  (export \"if_version\" (func $if_version)))\n" },
        .{ "IFCore.java", "// JNI glue: `ifcm bindings` builds dist/libifcore_jni.so exporting\n// Java_IFCore_* symbols (see ifcore_jni.zig), all 50 ABI\n// functions. Put dist/ on java.library.path. The class must\n// stay in the default package named IFCore, or the JNI symbol\n// names change. PartInfo: <name>Info() returns\n// long[]{size, version}; <name>InfoName() returns the name.\npublic final class IFCore {\n    static { System.loadLibrary(\"ifcore_jni\"); }\n    public static native int illcaVersion();\n    public static native long[] illcaInfo();\n    public static native String illcaInfoName();\n    public static native int finVersion();\n    public static native long[] finInfo();\n    public static native String finInfoName();\n    public static native int ifVersion();\n    public static native String versionString();\n    public static native String errorString(int a0);\n    public static native int init();\n    public static native void deinit();\n    public static native int isInitialized();\n    public static native int partCount();\n    public static native String partName(int a0);\n    public static native int selectParts(int a0);\n    public static native int selectedParts();\n    public static native int templateRegister(String a0);\n    public static native int registeredPartCount();\n    public static native void cacheRecord(int a0);\n    public static native long cacheHits();\n    public static native long cacheMisses();\n    public static native void setJit(int a0);\n    public static native int getJit();\n    public static native void setMemoryLimitMb(int a0);\n    public static native int getMemoryLimitMb();\n    public static native void setCacheLimitMb(int a0);\n    public static native int getCacheLimitMb();\n    public static native void setTor(int a0);\n    public static native int getTor();\n    public static native int partInfoSize();\n    public static native int templateAnswer();\n    public static native String templateName();\n    public static native String templateVersion();\n    public static native int templateVersionCode();\n    public static native long[] templateInfo();\n    public static native String templateInfoName();\n    public static native int templateCapabilities();\n    public static native int templateInit();\n    public static native void templateDeinit();\n    public static native int templateIsInitialized();\n    public static native int templateInitCount();\n    public static native int templateLastError();\n    public static native void templateSetJit(int a0);\n    public static native int templateGetJit();\n    public static native void templateSetMemoryLimitMb(int a0);\n    public static native int templateGetMemoryLimitMb();\n    public static native void templateSetCacheLimitMb(int a0);\n    public static native int templateGetCacheLimitMb();\n    public static native void templateSetTor(int a0);\n    public static native int templateGetTor();\n    public static native int templateEval(String a0);\n    public static native int templateEvalInto(String a0, byte[] a1);\n    public static native int templateRender(String a0, int a1, int a2);\n}\n" },
        .{ "build.rs", "// Generated by `ifcm bindings`. Only used when iF/bindings is the\n// crate root; harmless otherwise.\nfn main() {\n    // An unset manifest dir would silently point the link\n    // search at \"/../../dist\"; a newline in it would inject\n    // extra cargo directives through the println protocol.\n    let manifest = std::env::var(\"CARGO_MANIFEST_DIR\")\n        .expect(\"CARGO_MANIFEST_DIR must be set by cargo\");\n    assert!(\n        !manifest.is_empty() && !manifest.contains(['\\n', '\\r']),\n        \"CARGO_MANIFEST_DIR is empty or contains a newline\"\n    );\n    println!(\"cargo:rustc-link-search=native={manifest}/../../dist\");\n    println!(\"cargo:rustc-link-arg=-Wl,-rpath,{manifest}/../../dist\");\n    println!(\"cargo:rerun-if-changed=../../dist/libifcore.so\");\n}\n" },
        .{ "ifcore_jni.zig", "// JNI glue for IFCore.java / IFCore.kt / IFCore.scala (default\n// package), all 50 ABI functions. Built by `ifcm bindings` into\n// dist/libifcore_jni.so together with the core (see\n// ifcore_jni_root.zig). Java/Kotlin @JvmStatic natives are static\n// methods of class IFCore; a Scala object's natives are instance\n// methods of class IFCore$, whose JNI name escapes '$' as _00024.\n// PartInfo returns as long[]{size, version} plus a separate\n// <name>InfoName() String, since JNI has no struct return.\n// String/array access goes through the JNINativeInterface vtable\n// at its standard indices (NewStringUTF 166, GetStringUTFChars\n// 168, ReleaseStringUTFChars 169, GetArrayLength 170,\n// NewLongArray 179, GetByteArrayElements 183,\n// ReleaseByteArrayElements 191, SetLongArrayRegion 211).\n// GetStringUTFChars yields modified UTF-8; jniGetString decodes\n// it to plain UTF-8 (CESU-8 surrogate pairs become the real\n// supplementary character) into a malloc-owned buffer that\n// jniReleaseString frees. Embedded NUL, unpaired surrogates\n// and malformed sequences are refused, never garbled.\n// ifcm: provides=ifcore_jni\nconst PartInfo = extern struct { size: u32, name: ?[*:0]const u8, version: u32 };\ncomptime {\n    // Mirror of abi.PartInfo: fail the build if this copy drifts\n    // from the library layout instead of reading shifted fields.\n    if (@offsetOf(PartInfo, \"size\") != 0 or\n        @offsetOf(PartInfo, \"name\") != @alignOf(?[*:0]const u8) or\n        @offsetOf(PartInfo, \"version\") !=\n            @offsetOf(PartInfo, \"name\") + @sizeOf(?[*:0]const u8))\n        @compileError(\"PartInfo layout drift from abi.PartInfo\");\n}\nextern fn illca_version() u32;\nextern fn illca_info() PartInfo;\nextern fn fin_version() u32;\nextern fn fin_info() PartInfo;\nextern fn if_version() u32;\nextern fn if_version_string() ?[*:0]const u8;\nextern fn if_error_string(c_int) ?[*:0]const u8;\nextern fn if_init() c_int;\nextern fn if_deinit() void;\nextern fn if_is_initialized() c_int;\nextern fn if_part_count() u32;\nextern fn if_part_name(u32) ?[*:0]const u8;\nextern fn if_select_parts(u32) u32;\nextern fn if_selected_parts() u32;\nextern fn if_template_register(?[*:0]const u8) c_int;\nextern fn if_registered_part_count() u32;\nextern fn if_cache_record(c_int) void;\nextern fn if_cache_hits() u64;\nextern fn if_cache_misses() u64;\nextern fn if_set_jit(c_int) void;\nextern fn if_get_jit() c_int;\nextern fn if_set_memory_limit_mb(u32) void;\nextern fn if_get_memory_limit_mb() u32;\nextern fn if_set_cache_limit_mb(u32) void;\nextern fn if_get_cache_limit_mb() u32;\nextern fn if_set_tor(c_int) void;\nextern fn if_get_tor() c_int;\nextern fn if_part_info_size() u32;\nextern fn if_template_answer() c_int;\nextern fn if_template_name() ?[*:0]const u8;\nextern fn if_template_version() ?[*:0]const u8;\nextern fn if_template_version_code() u32;\nextern fn if_template_info() PartInfo;\nextern fn if_template_capabilities() u32;\nextern fn if_template_init() c_int;\nextern fn if_template_deinit() void;\nextern fn if_template_is_initialized() c_int;\nextern fn if_template_init_count() u32;\nextern fn if_template_last_error() c_int;\nextern fn if_template_set_jit(c_int) void;\nextern fn if_template_get_jit() c_int;\nextern fn if_template_set_memory_limit_mb(u32) void;\nextern fn if_template_get_memory_limit_mb() u32;\nextern fn if_template_set_cache_limit_mb(u32) void;\nextern fn if_template_get_cache_limit_mb() u32;\nextern fn if_template_set_tor(c_int) void;\nextern fn if_template_get_tor() c_int;\nextern fn if_template_eval(?[*:0]const u8) c_int;\nextern fn if_template_eval_into(?[*:0]const u8, ?[*]u8, usize) c_int;\nextern fn if_template_render(?[*:0]const u8, u32, u32) c_int;\nconst JniEnv = ?*anyopaque;\nconst JObject = ?*anyopaque;\nfn jniFn(env: JniEnv, index: usize) ?*const anyopaque {\n    const table_ptr: *const [*]const ?*const anyopaque = @ptrCast(@alignCast(env orelse return null));\n    return table_ptr.*[index];\n}\nextern \"c\" fn malloc(size: usize) ?[*]u8;\nextern \"c\" fn free(ptr: ?*anyopaque) void;\nfn jniReleaseUtfChars(env: JniEnv, value: JObject, chars: [*:0]const u8) void {\n    const Fn = *const fn (JniEnv, JObject, [*:0]const u8) callconv(.c) void;\n    const f: Fn = @ptrCast(@alignCast(jniFn(env, 169) orelse return));\n    f(env, value, chars);\n}\nfn jniNewString(env: JniEnv, text: ?[*:0]const u8) JObject {\n    const s = text orelse return null;\n    // NewStringUTF takes modified UTF-8: a supplementary\n    // character in plain UTF-8 (4-byte sequence) or any malformed\n    // sequence would come back garbled, so refuse with null\n    // instead of handing Java a different string than the core\n    // produced. BMP text is byte-identical in both encodings.\n    const bytes = @import(\"std\").mem.span(s);\n    var i: usize = 0;\n    while (i < bytes.len) {\n        const b = bytes[i];\n        if (b < 0x80) {\n            i += 1;\n        } else if (b >= 0xC2 and b <= 0xDF) {\n            if (i + 1 >= bytes.len or bytes[i + 1] & 0xC0 != 0x80)\n                return null;\n            i += 2;\n        } else if (b >= 0xE0 and b <= 0xEF) {\n            if (i + 2 >= bytes.len or bytes[i + 1] & 0xC0 != 0x80 or\n                bytes[i + 2] & 0xC0 != 0x80) return null;\n            if (b == 0xE0 and bytes[i + 1] < 0xA0) return null;\n            if (b == 0xED and bytes[i + 1] >= 0xA0) return null;\n            i += 3;\n        } else return null;\n    }\n    const Fn = *const fn (JniEnv, [*:0]const u8) callconv(.c) JObject;\n    const f: Fn = @ptrCast(@alignCast(jniFn(env, 166) orelse return null));\n    return f(env, s);\n}\n// Decode modified UTF-8 into out (at least text.len + 1 bytes):\n// CESU-8 surrogate pairs become one 4-byte UTF-8 sequence, every\n// other valid sequence copies through. Embedded NUL (C0 80),\n// unpaired surrogates, overlong forms, stray continuations and\n// 4-byte sequences (not modified UTF-8) are refused.\nfn jniDecodeModifiedUtf8(text: []const u8, out: [*]u8) bool {\n    var i: usize = 0;\n    var o: usize = 0;\n    while (i < text.len) {\n        const b = text[i];\n        if (b < 0x80) {\n            if (b == 0) return false;\n            out[o] = b;\n            o += 1;\n            i += 1;\n        } else if (b >= 0xC2 and b <= 0xDF) {\n            if (i + 1 >= text.len or text[i + 1] & 0xC0 != 0x80)\n                return false;\n            out[o] = b;\n            out[o + 1] = text[i + 1];\n            o += 2;\n            i += 2;\n        } else if (b >= 0xE0 and b <= 0xEF) {\n            if (i + 2 >= text.len or text[i + 1] & 0xC0 != 0x80 or\n                text[i + 2] & 0xC0 != 0x80) return false;\n            if (b == 0xE0 and text[i + 1] < 0xA0) return false;\n            if (b == 0xED and text[i + 1] >= 0xA0) {\n                // Surrogate half: only a high+low pair is a\n                // character; a lone half is refused.\n                if (text[i + 1] > 0xAF) return false;\n                if (i + 5 >= text.len or text[i + 3] != 0xED or\n                    text[i + 4] < 0xB0 or text[i + 4] > 0xBF or\n                    text[i + 5] & 0xC0 != 0x80) return false;\n                const hi: u32 = (@as(u32, b & 0x0F) << 12) |\n                    (@as(u32, text[i + 1] & 0x3F) << 6) |\n                    (text[i + 2] & 0x3F);\n                const lo: u32 = (@as(u32, text[i + 3] & 0x0F) << 12) |\n                    (@as(u32, text[i + 4] & 0x3F) << 6) |\n                    (text[i + 5] & 0x3F);\n                const cp: u32 = 0x10000 + ((hi - 0xD800) << 10) +\n                    (lo - 0xDC00);\n                out[o] = @intCast(0xF0 | (cp >> 18));\n                out[o + 1] = @intCast(0x80 | ((cp >> 12) & 0x3F));\n                out[o + 2] = @intCast(0x80 | ((cp >> 6) & 0x3F));\n                out[o + 3] = @intCast(0x80 | (cp & 0x3F));\n                o += 4;\n                i += 6;\n            } else {\n                out[o] = b;\n                out[o + 1] = text[i + 1];\n                out[o + 2] = text[i + 2];\n                o += 3;\n                i += 3;\n            }\n        } else return false;\n    }\n    out[o] = 0;\n    return true;\n}\nfn jniGetString(env: JniEnv, value: JObject) ?[*:0]const u8 {\n    if (value == null) return null;\n    const Fn = *const fn (JniEnv, JObject, ?*u8) callconv(.c) ?[*:0]const u8;\n    const f: Fn = @ptrCast(@alignCast(jniFn(env, 168) orelse return null));\n    const chars = f(env, value, null) orelse return null;\n    const text = @import(\"std\").mem.span(chars);\n    const out = malloc(text.len + 1) orelse {\n        jniReleaseUtfChars(env, value, chars);\n        return null;\n    };\n    const ok = jniDecodeModifiedUtf8(text, out);\n    jniReleaseUtfChars(env, value, chars);\n    if (!ok) {\n        free(out);\n        return null;\n    }\n    return @ptrCast(out);\n}\nfn jniReleaseString(env: JniEnv, value: JObject, chars: ?[*:0]const u8) void {\n    _ = env;\n    _ = value;\n    // jniGetString buffers are malloc-owned (see above); the\n    // Java string itself was already released there.\n    if (chars) |owned| free(@ptrCast(@constCast(owned)));\n}\n// Java int cannot express u32 values above 2^31-1, and every\n// such slot here (part mask, limits, dimensions) is meaningless\n// there; bit-casting a negative would select all parts or clamp\n// a limit to the maximum instead of refusing.\nfn jniU32(value: i32) ?u32 {\n    if (value < 0) return null;\n    return @intCast(value);\n}\nfn jniInfoArray(env: JniEnv, info: PartInfo) JObject {\n    const NewFn = *const fn (JniEnv, i32) callconv(.c) JObject;\n    const new_array: NewFn = @ptrCast(@alignCast(jniFn(env, 179) orelse return null));\n    const array = new_array(env, 2) orelse return null;\n    const values = [2]i64{ info.size, info.version };\n    const SetFn = *const fn (JniEnv, JObject, i32, i32, [*]const i64) callconv(.c) void;\n    const set_region: SetFn = @ptrCast(@alignCast(jniFn(env, 211) orelse return null));\n    set_region(env, array, 0, 2, &values);\n    return array;\n}\nexport fn JNI_OnLoad(vm: ?*anyopaque, reserved: ?*anyopaque) callconv(.c) i32 {\n    _ = vm;\n    _ = reserved;\n    return 0x00010006; // JNI_VERSION_1_6\n}\nexport fn Java_IFCore_illcaVersion(env: JniEnv, self: JObject) callconv(.c) i32 {\n    _ = env;\n    _ = self;\n    const result: i32 = @bitCast(illca_version());\n    return result;\n}\nexport fn @\"Java_IFCore_00024_illcaVersion\"(env: JniEnv, self: JObject) callconv(.c) i32 {\n    return Java_IFCore_illcaVersion(env, self);\n}\nexport fn Java_IFCore_illcaInfo(env: JniEnv, self: JObject) callconv(.c) JObject {\n    _ = self;\n    return jniInfoArray(env, illca_info());\n}\nexport fn @\"Java_IFCore_00024_illcaInfo\"(env: JniEnv, self: JObject) callconv(.c) JObject {\n    return Java_IFCore_illcaInfo(env, self);\n}\nexport fn Java_IFCore_illcaInfoName(env: JniEnv, self: JObject) callconv(.c) JObject {\n    _ = self;\n    return jniNewString(env, illca_info().name);\n}\nexport fn @\"Java_IFCore_00024_illcaInfoName\"(env: JniEnv, self: JObject) callconv(.c) JObject {\n    return Java_IFCore_illcaInfoName(env, self);\n}\nexport fn Java_IFCore_finVersion(env: JniEnv, self: JObject) callconv(.c) i32 {\n    _ = env;\n    _ = self;\n    const result: i32 = @bitCast(fin_version());\n    return result;\n}\nexport fn @\"Java_IFCore_00024_finVersion\"(env: JniEnv, self: JObject) callconv(.c) i32 {\n    return Java_IFCore_finVersion(env, self);\n}\nexport fn Java_IFCore_finInfo(env: JniEnv, self: JObject) callconv(.c) JObject {\n    _ = self;\n    return jniInfoArray(env, fin_info());\n}\nexport fn @\"Java_IFCore_00024_finInfo\"(env: JniEnv, self: JObject) callconv(.c) JObject {\n    return Java_IFCore_finInfo(env, self);\n}\nexport fn Java_IFCore_finInfoName(env: JniEnv, self: JObject) callconv(.c) JObject {\n    _ = self;\n    return jniNewString(env, fin_info().name);\n}\nexport fn @\"Java_IFCore_00024_finInfoName\"(env: JniEnv, self: JObject) callconv(.c) JObject {\n    return Java_IFCore_finInfoName(env, self);\n}\nexport fn Java_IFCore_ifVersion(env: JniEnv, self: JObject) callconv(.c) i32 {\n    _ = env;\n    _ = self;\n    const result: i32 = @bitCast(if_version());\n    return result;\n}\nexport fn @\"Java_IFCore_00024_ifVersion\"(env: JniEnv, self: JObject) callconv(.c) i32 {\n    return Java_IFCore_ifVersion(env, self);\n}\nexport fn Java_IFCore_versionString(env: JniEnv, self: JObject) callconv(.c) JObject {\n    _ = self;\n    const result = if_version_string();\n    return jniNewString(env, result);\n}\nexport fn @\"Java_IFCore_00024_versionString\"(env: JniEnv, self: JObject) callconv(.c) JObject {\n    return Java_IFCore_versionString(env, self);\n}\nexport fn Java_IFCore_errorString(env: JniEnv, self: JObject, a0: i32) callconv(.c) JObject {\n    _ = self;\n    const result = if_error_string(a0);\n    return jniNewString(env, result);\n}\nexport fn @\"Java_IFCore_00024_errorString\"(env: JniEnv, self: JObject, a0: i32) callconv(.c) JObject {\n    return Java_IFCore_errorString(env, self, a0);\n}\nexport fn Java_IFCore_init(env: JniEnv, self: JObject) callconv(.c) i32 {\n    _ = env;\n    _ = self;\n    const result = if_init();\n    return result;\n}\nexport fn @\"Java_IFCore_00024_init\"(env: JniEnv, self: JObject) callconv(.c) i32 {\n    return Java_IFCore_init(env, self);\n}\nexport fn Java_IFCore_deinit(env: JniEnv, self: JObject) callconv(.c) void {\n    _ = env;\n    _ = self;\n    if_deinit();\n}\nexport fn @\"Java_IFCore_00024_deinit\"(env: JniEnv, self: JObject) callconv(.c) void {\n    return Java_IFCore_deinit(env, self);\n}\nexport fn Java_IFCore_isInitialized(env: JniEnv, self: JObject) callconv(.c) i32 {\n    _ = env;\n    _ = self;\n    const result = if_is_initialized();\n    return result;\n}\nexport fn @\"Java_IFCore_00024_isInitialized\"(env: JniEnv, self: JObject) callconv(.c) i32 {\n    return Java_IFCore_isInitialized(env, self);\n}\nexport fn Java_IFCore_partCount(env: JniEnv, self: JObject) callconv(.c) i32 {\n    _ = env;\n    _ = self;\n    const result: i32 = @bitCast(if_part_count());\n    return result;\n}\nexport fn @\"Java_IFCore_00024_partCount\"(env: JniEnv, self: JObject) callconv(.c) i32 {\n    return Java_IFCore_partCount(env, self);\n}\nexport fn Java_IFCore_partName(env: JniEnv, self: JObject, a0: i32) callconv(.c) JObject {\n    _ = self;\n    const result = if_part_name(jniU32(a0) orelse return null);\n    return jniNewString(env, result);\n}\nexport fn @\"Java_IFCore_00024_partName\"(env: JniEnv, self: JObject, a0: i32) callconv(.c) JObject {\n    return Java_IFCore_partName(env, self, a0);\n}\nexport fn Java_IFCore_selectParts(env: JniEnv, self: JObject, a0: i32) callconv(.c) i32 {\n    _ = env;\n    _ = self;\n    const v = jniU32(a0) orelse return -1;\n    const result: i32 = @bitCast(if_select_parts(v));\n    return result;\n}\nexport fn @\"Java_IFCore_00024_selectParts\"(env: JniEnv, self: JObject, a0: i32) callconv(.c) i32 {\n    return Java_IFCore_selectParts(env, self, a0);\n}\nexport fn Java_IFCore_selectedParts(env: JniEnv, self: JObject) callconv(.c) i32 {\n    _ = env;\n    _ = self;\n    const result: i32 = @bitCast(if_selected_parts());\n    return result;\n}\nexport fn @\"Java_IFCore_00024_selectedParts\"(env: JniEnv, self: JObject) callconv(.c) i32 {\n    return Java_IFCore_selectedParts(env, self);\n}\nexport fn Java_IFCore_templateRegister(env: JniEnv, self: JObject, a0: JObject) callconv(.c) i32 {\n    _ = self;\n    const s0 = jniGetString(env, a0);\n    if (a0 != null and s0 == null) return -4;\n    const result = if_template_register(s0);\n    jniReleaseString(env, a0, s0);\n    return result;\n}\nexport fn @\"Java_IFCore_00024_templateRegister\"(env: JniEnv, self: JObject, a0: JObject) callconv(.c) i32 {\n    return Java_IFCore_templateRegister(env, self, a0);\n}\nexport fn Java_IFCore_registeredPartCount(env: JniEnv, self: JObject) callconv(.c) i32 {\n    _ = env;\n    _ = self;\n    const result: i32 = @bitCast(if_registered_part_count());\n    return result;\n}\nexport fn @\"Java_IFCore_00024_registeredPartCount\"(env: JniEnv, self: JObject) callconv(.c) i32 {\n    return Java_IFCore_registeredPartCount(env, self);\n}\nexport fn Java_IFCore_cacheRecord(env: JniEnv, self: JObject, a0: i32) callconv(.c) void {\n    _ = env;\n    _ = self;\n    if_cache_record(a0);\n}\nexport fn @\"Java_IFCore_00024_cacheRecord\"(env: JniEnv, self: JObject, a0: i32) callconv(.c) void {\n    return Java_IFCore_cacheRecord(env, self, a0);\n}\nexport fn Java_IFCore_cacheHits(env: JniEnv, self: JObject) callconv(.c) i64 {\n    _ = env;\n    _ = self;\n    return @bitCast(if_cache_hits());\n}\nexport fn @\"Java_IFCore_00024_cacheHits\"(env: JniEnv, self: JObject) callconv(.c) i64 {\n    return Java_IFCore_cacheHits(env, self);\n}\nexport fn Java_IFCore_cacheMisses(env: JniEnv, self: JObject) callconv(.c) i64 {\n    _ = env;\n    _ = self;\n    return @bitCast(if_cache_misses());\n}\nexport fn @\"Java_IFCore_00024_cacheMisses\"(env: JniEnv, self: JObject) callconv(.c) i64 {\n    return Java_IFCore_cacheMisses(env, self);\n}\nexport fn Java_IFCore_setJit(env: JniEnv, self: JObject, a0: i32) callconv(.c) void {\n    _ = env;\n    _ = self;\n    if_set_jit(a0);\n}\nexport fn @\"Java_IFCore_00024_setJit\"(env: JniEnv, self: JObject, a0: i32) callconv(.c) void {\n    return Java_IFCore_setJit(env, self, a0);\n}\nexport fn Java_IFCore_getJit(env: JniEnv, self: JObject) callconv(.c) i32 {\n    _ = env;\n    _ = self;\n    const result = if_get_jit();\n    return result;\n}\nexport fn @\"Java_IFCore_00024_getJit\"(env: JniEnv, self: JObject) callconv(.c) i32 {\n    return Java_IFCore_getJit(env, self);\n}\nexport fn Java_IFCore_setMemoryLimitMb(env: JniEnv, self: JObject, a0: i32) callconv(.c) void {\n    _ = env;\n    _ = self;\n    if (jniU32(a0)) |v| if_set_memory_limit_mb(v);\n}\nexport fn @\"Java_IFCore_00024_setMemoryLimitMb\"(env: JniEnv, self: JObject, a0: i32) callconv(.c) void {\n    return Java_IFCore_setMemoryLimitMb(env, self, a0);\n}\nexport fn Java_IFCore_getMemoryLimitMb(env: JniEnv, self: JObject) callconv(.c) i32 {\n    _ = env;\n    _ = self;\n    const result: i32 = @bitCast(if_get_memory_limit_mb());\n    return result;\n}\nexport fn @\"Java_IFCore_00024_getMemoryLimitMb\"(env: JniEnv, self: JObject) callconv(.c) i32 {\n    return Java_IFCore_getMemoryLimitMb(env, self);\n}\nexport fn Java_IFCore_setCacheLimitMb(env: JniEnv, self: JObject, a0: i32) callconv(.c) void {\n    _ = env;\n    _ = self;\n    if (jniU32(a0)) |v| if_set_cache_limit_mb(v);\n}\nexport fn @\"Java_IFCore_00024_setCacheLimitMb\"(env: JniEnv, self: JObject, a0: i32) callconv(.c) void {\n    return Java_IFCore_setCacheLimitMb(env, self, a0);\n}\nexport fn Java_IFCore_getCacheLimitMb(env: JniEnv, self: JObject) callconv(.c) i32 {\n    _ = env;\n    _ = self;\n    const result: i32 = @bitCast(if_get_cache_limit_mb());\n    return result;\n}\nexport fn @\"Java_IFCore_00024_getCacheLimitMb\"(env: JniEnv, self: JObject) callconv(.c) i32 {\n    return Java_IFCore_getCacheLimitMb(env, self);\n}\nexport fn Java_IFCore_setTor(env: JniEnv, self: JObject, a0: i32) callconv(.c) void {\n    _ = env;\n    _ = self;\n    if_set_tor(a0);\n}\nexport fn @\"Java_IFCore_00024_setTor\"(env: JniEnv, self: JObject, a0: i32) callconv(.c) void {\n    return Java_IFCore_setTor(env, self, a0);\n}\nexport fn Java_IFCore_getTor(env: JniEnv, self: JObject) callconv(.c) i32 {\n    _ = env;\n    _ = self;\n    const result = if_get_tor();\n    return result;\n}\nexport fn @\"Java_IFCore_00024_getTor\"(env: JniEnv, self: JObject) callconv(.c) i32 {\n    return Java_IFCore_getTor(env, self);\n}\nexport fn Java_IFCore_partInfoSize(env: JniEnv, self: JObject) callconv(.c) i32 {\n    _ = env;\n    _ = self;\n    const result: i32 = @bitCast(if_part_info_size());\n    return result;\n}\nexport fn @\"Java_IFCore_00024_partInfoSize\"(env: JniEnv, self: JObject) callconv(.c) i32 {\n    return Java_IFCore_partInfoSize(env, self);\n}\nexport fn Java_IFCore_templateAnswer(env: JniEnv, self: JObject) callconv(.c) i32 {\n    _ = env;\n    _ = self;\n    const result = if_template_answer();\n    return result;\n}\nexport fn @\"Java_IFCore_00024_templateAnswer\"(env: JniEnv, self: JObject) callconv(.c) i32 {\n    return Java_IFCore_templateAnswer(env, self);\n}\nexport fn Java_IFCore_templateName(env: JniEnv, self: JObject) callconv(.c) JObject {\n    _ = self;\n    const result = if_template_name();\n    return jniNewString(env, result);\n}\nexport fn @\"Java_IFCore_00024_templateName\"(env: JniEnv, self: JObject) callconv(.c) JObject {\n    return Java_IFCore_templateName(env, self);\n}\nexport fn Java_IFCore_templateVersion(env: JniEnv, self: JObject) callconv(.c) JObject {\n    _ = self;\n    const result = if_template_version();\n    return jniNewString(env, result);\n}\nexport fn @\"Java_IFCore_00024_templateVersion\"(env: JniEnv, self: JObject) callconv(.c) JObject {\n    return Java_IFCore_templateVersion(env, self);\n}\nexport fn Java_IFCore_templateVersionCode(env: JniEnv, self: JObject) callconv(.c) i32 {\n    _ = env;\n    _ = self;\n    const result: i32 = @bitCast(if_template_version_code());\n    return result;\n}\nexport fn @\"Java_IFCore_00024_templateVersionCode\"(env: JniEnv, self: JObject) callconv(.c) i32 {\n    return Java_IFCore_templateVersionCode(env, self);\n}\nexport fn Java_IFCore_templateInfo(env: JniEnv, self: JObject) callconv(.c) JObject {\n    _ = self;\n    return jniInfoArray(env, if_template_info());\n}\nexport fn @\"Java_IFCore_00024_templateInfo\"(env: JniEnv, self: JObject) callconv(.c) JObject {\n    return Java_IFCore_templateInfo(env, self);\n}\nexport fn Java_IFCore_templateInfoName(env: JniEnv, self: JObject) callconv(.c) JObject {\n    _ = self;\n    return jniNewString(env, if_template_info().name);\n}\nexport fn @\"Java_IFCore_00024_templateInfoName\"(env: JniEnv, self: JObject) callconv(.c) JObject {\n    return Java_IFCore_templateInfoName(env, self);\n}\nexport fn Java_IFCore_templateCapabilities(env: JniEnv, self: JObject) callconv(.c) i32 {\n    _ = env;\n    _ = self;\n    const result: i32 = @bitCast(if_template_capabilities());\n    return result;\n}\nexport fn @\"Java_IFCore_00024_templateCapabilities\"(env: JniEnv, self: JObject) callconv(.c) i32 {\n    return Java_IFCore_templateCapabilities(env, self);\n}\nexport fn Java_IFCore_templateInit(env: JniEnv, self: JObject) callconv(.c) i32 {\n    _ = env;\n    _ = self;\n    const result = if_template_init();\n    return result;\n}\nexport fn @\"Java_IFCore_00024_templateInit\"(env: JniEnv, self: JObject) callconv(.c) i32 {\n    return Java_IFCore_templateInit(env, self);\n}\nexport fn Java_IFCore_templateDeinit(env: JniEnv, self: JObject) callconv(.c) void {\n    _ = env;\n    _ = self;\n    if_template_deinit();\n}\nexport fn @\"Java_IFCore_00024_templateDeinit\"(env: JniEnv, self: JObject) callconv(.c) void {\n    return Java_IFCore_templateDeinit(env, self);\n}\nexport fn Java_IFCore_templateIsInitialized(env: JniEnv, self: JObject) callconv(.c) i32 {\n    _ = env;\n    _ = self;\n    const result = if_template_is_initialized();\n    return result;\n}\nexport fn @\"Java_IFCore_00024_templateIsInitialized\"(env: JniEnv, self: JObject) callconv(.c) i32 {\n    return Java_IFCore_templateIsInitialized(env, self);\n}\nexport fn Java_IFCore_templateInitCount(env: JniEnv, self: JObject) callconv(.c) i32 {\n    _ = env;\n    _ = self;\n    const result: i32 = @bitCast(if_template_init_count());\n    return result;\n}\nexport fn @\"Java_IFCore_00024_templateInitCount\"(env: JniEnv, self: JObject) callconv(.c) i32 {\n    return Java_IFCore_templateInitCount(env, self);\n}\nexport fn Java_IFCore_templateLastError(env: JniEnv, self: JObject) callconv(.c) i32 {\n    _ = env;\n    _ = self;\n    const result = if_template_last_error();\n    return result;\n}\nexport fn @\"Java_IFCore_00024_templateLastError\"(env: JniEnv, self: JObject) callconv(.c) i32 {\n    return Java_IFCore_templateLastError(env, self);\n}\nexport fn Java_IFCore_templateSetJit(env: JniEnv, self: JObject, a0: i32) callconv(.c) void {\n    _ = env;\n    _ = self;\n    if_template_set_jit(a0);\n}\nexport fn @\"Java_IFCore_00024_templateSetJit\"(env: JniEnv, self: JObject, a0: i32) callconv(.c) void {\n    return Java_IFCore_templateSetJit(env, self, a0);\n}\nexport fn Java_IFCore_templateGetJit(env: JniEnv, self: JObject) callconv(.c) i32 {\n    _ = env;\n    _ = self;\n    const result = if_template_get_jit();\n    return result;\n}\nexport fn @\"Java_IFCore_00024_templateGetJit\"(env: JniEnv, self: JObject) callconv(.c) i32 {\n    return Java_IFCore_templateGetJit(env, self);\n}\nexport fn Java_IFCore_templateSetMemoryLimitMb(env: JniEnv, self: JObject, a0: i32) callconv(.c) void {\n    _ = env;\n    _ = self;\n    if (jniU32(a0)) |v| if_template_set_memory_limit_mb(v);\n}\nexport fn @\"Java_IFCore_00024_templateSetMemoryLimitMb\"(env: JniEnv, self: JObject, a0: i32) callconv(.c) void {\n    return Java_IFCore_templateSetMemoryLimitMb(env, self, a0);\n}\nexport fn Java_IFCore_templateGetMemoryLimitMb(env: JniEnv, self: JObject) callconv(.c) i32 {\n    _ = env;\n    _ = self;\n    const result: i32 = @bitCast(if_template_get_memory_limit_mb());\n    return result;\n}\nexport fn @\"Java_IFCore_00024_templateGetMemoryLimitMb\"(env: JniEnv, self: JObject) callconv(.c) i32 {\n    return Java_IFCore_templateGetMemoryLimitMb(env, self);\n}\nexport fn Java_IFCore_templateSetCacheLimitMb(env: JniEnv, self: JObject, a0: i32) callconv(.c) void {\n    _ = env;\n    _ = self;\n    if (jniU32(a0)) |v| if_template_set_cache_limit_mb(v);\n}\nexport fn @\"Java_IFCore_00024_templateSetCacheLimitMb\"(env: JniEnv, self: JObject, a0: i32) callconv(.c) void {\n    return Java_IFCore_templateSetCacheLimitMb(env, self, a0);\n}\nexport fn Java_IFCore_templateGetCacheLimitMb(env: JniEnv, self: JObject) callconv(.c) i32 {\n    _ = env;\n    _ = self;\n    const result: i32 = @bitCast(if_template_get_cache_limit_mb());\n    return result;\n}\nexport fn @\"Java_IFCore_00024_templateGetCacheLimitMb\"(env: JniEnv, self: JObject) callconv(.c) i32 {\n    return Java_IFCore_templateGetCacheLimitMb(env, self);\n}\nexport fn Java_IFCore_templateSetTor(env: JniEnv, self: JObject, a0: i32) callconv(.c) void {\n    _ = env;\n    _ = self;\n    if_template_set_tor(a0);\n}\nexport fn @\"Java_IFCore_00024_templateSetTor\"(env: JniEnv, self: JObject, a0: i32) callconv(.c) void {\n    return Java_IFCore_templateSetTor(env, self, a0);\n}\nexport fn Java_IFCore_templateGetTor(env: JniEnv, self: JObject) callconv(.c) i32 {\n    _ = env;\n    _ = self;\n    const result = if_template_get_tor();\n    return result;\n}\nexport fn @\"Java_IFCore_00024_templateGetTor\"(env: JniEnv, self: JObject) callconv(.c) i32 {\n    return Java_IFCore_templateGetTor(env, self);\n}\nexport fn Java_IFCore_templateEval(env: JniEnv, self: JObject, a0: JObject) callconv(.c) i32 {\n    _ = self;\n    const s0 = jniGetString(env, a0);\n    if (a0 != null and s0 == null) return -4;\n    const result = if_template_eval(s0);\n    jniReleaseString(env, a0, s0);\n    return result;\n}\nexport fn @\"Java_IFCore_00024_templateEval\"(env: JniEnv, self: JObject, a0: JObject) callconv(.c) i32 {\n    return Java_IFCore_templateEval(env, self, a0);\n}\nexport fn Java_IFCore_templateEvalInto(env: JniEnv, self: JObject, a0: JObject, a1: JObject) callconv(.c) i32 {\n    _ = self;\n    const s0 = jniGetString(env, a0);\n    if (a0 != null and s0 == null) return -4;\n    var buf_len: usize = 0;\n    var buf_ptr: ?[*]u8 = null;\n    if (a1 != null) {\n        const LenFn = *const fn (JniEnv, JObject) callconv(.c) i32;\n        const len_fn: LenFn = @ptrCast(@alignCast(jniFn(env, 170) orelse {\n            jniReleaseString(env, a0, s0);\n            return -4;\n        }));\n        const n = len_fn(env, a1);\n        if (n < 0) {\n            jniReleaseString(env, a0, s0);\n            return -1;\n        }\n        buf_len = @intCast(n);\n        const GetFn = *const fn (JniEnv, JObject, ?*u8) callconv(.c) ?[*]u8;\n        const get_fn: GetFn = @ptrCast(@alignCast(jniFn(env, 183) orelse {\n            jniReleaseString(env, a0, s0);\n            return -4;\n        }));\n        buf_ptr = get_fn(env, a1, null);\n        if (buf_ptr == null and buf_len > 0) {\n            jniReleaseString(env, a0, s0);\n            return -4;\n        }\n    }\n    const result = if_template_eval_into(s0, buf_ptr, buf_len);\n    jniReleaseString(env, a0, s0);\n    if (a1 != null and buf_ptr != null) {\n        const RelFn = *const fn (JniEnv, JObject, [*]u8, i32) callconv(.c) void;\n        const rel_fn: RelFn = @ptrCast(@alignCast(jniFn(env, 191) orelse return -4));\n        rel_fn(env, a1, buf_ptr.?, 0);\n    }\n    return result;\n}\nexport fn @\"Java_IFCore_00024_templateEvalInto\"(env: JniEnv, self: JObject, a0: JObject, a1: JObject) callconv(.c) i32 {\n    return Java_IFCore_templateEvalInto(env, self, a0, a1);\n}\nexport fn Java_IFCore_templateRender(env: JniEnv, self: JObject, a0: JObject, a1: i32, a2: i32) callconv(.c) i32 {\n    _ = self;\n    const s0 = jniGetString(env, a0);\n    if (a0 != null and s0 == null) return -4;\n    const w = jniU32(a1) orelse {\n        jniReleaseString(env, a0, s0);\n        return -1;\n    };\n    const h = jniU32(a2) orelse {\n        jniReleaseString(env, a0, s0);\n        return -1;\n    };\n    const result = if_template_render(s0, w, h);\n    jniReleaseString(env, a0, s0);\n    return result;\n}\nexport fn @\"Java_IFCore_00024_templateRender\"(env: JniEnv, self: JObject, a0: JObject, a1: i32, a2: i32) callconv(.c) i32 {\n    return Java_IFCore_templateRender(env, self, a0, a1, a2);\n}\n" },
        .{ "ifcore_nif.zig", "// Erlang NIF glue (entry name \"ifcore\"), all 50 ABI\n// functions. Built by `ifcm bindings` together with the core\n// (see the matching *_root.zig). The entry layout is the ERTS\n// NIF 2.16 ABI (OTP 24+); enif_* symbols are provided by the\n// BEAM at load time, so this file must only be loaded as a NIF.\n// Strings cross as latin1 lists (enif_make_string/get_string,\n// 8192-byte cap, badarg beyond it); PartInfo returns as\n// {Size, Name, Version}; void returns the atom ok;\n// if_template_eval_into(Script, Size) returns {Code, Binary}.\n// ifcm: provides=ifcore_nif\nconst PartInfo = extern struct { size: u32, name: ?[*:0]const u8, version: u32 };\ncomptime {\n    // Mirror of abi.PartInfo: fail the build if this copy drifts\n    // from the library layout instead of reading shifted fields.\n    if (@offsetOf(PartInfo, \"size\") != 0 or\n        @offsetOf(PartInfo, \"name\") != @alignOf(?[*:0]const u8) or\n        @offsetOf(PartInfo, \"version\") !=\n            @offsetOf(PartInfo, \"name\") + @sizeOf(?[*:0]const u8))\n        @compileError(\"PartInfo layout drift from abi.PartInfo\");\n}\nextern fn illca_version() u32;\nextern fn illca_info() PartInfo;\nextern fn fin_version() u32;\nextern fn fin_info() PartInfo;\nextern fn if_version() u32;\nextern fn if_version_string() ?[*:0]const u8;\nextern fn if_error_string(c_int) ?[*:0]const u8;\nextern fn if_init() c_int;\nextern fn if_deinit() void;\nextern fn if_is_initialized() c_int;\nextern fn if_part_count() u32;\nextern fn if_part_name(u32) ?[*:0]const u8;\nextern fn if_select_parts(u32) u32;\nextern fn if_selected_parts() u32;\nextern fn if_template_register(?[*:0]const u8) c_int;\nextern fn if_registered_part_count() u32;\nextern fn if_cache_record(c_int) void;\nextern fn if_cache_hits() u64;\nextern fn if_cache_misses() u64;\nextern fn if_set_jit(c_int) void;\nextern fn if_get_jit() c_int;\nextern fn if_set_memory_limit_mb(u32) void;\nextern fn if_get_memory_limit_mb() u32;\nextern fn if_set_cache_limit_mb(u32) void;\nextern fn if_get_cache_limit_mb() u32;\nextern fn if_set_tor(c_int) void;\nextern fn if_get_tor() c_int;\nextern fn if_part_info_size() u32;\nextern fn if_template_answer() c_int;\nextern fn if_template_name() ?[*:0]const u8;\nextern fn if_template_version() ?[*:0]const u8;\nextern fn if_template_version_code() u32;\nextern fn if_template_info() PartInfo;\nextern fn if_template_capabilities() u32;\nextern fn if_template_init() c_int;\nextern fn if_template_deinit() void;\nextern fn if_template_is_initialized() c_int;\nextern fn if_template_init_count() u32;\nextern fn if_template_last_error() c_int;\nextern fn if_template_set_jit(c_int) void;\nextern fn if_template_get_jit() c_int;\nextern fn if_template_set_memory_limit_mb(u32) void;\nextern fn if_template_get_memory_limit_mb() u32;\nextern fn if_template_set_cache_limit_mb(u32) void;\nextern fn if_template_get_cache_limit_mb() u32;\nextern fn if_template_set_tor(c_int) void;\nextern fn if_template_get_tor() c_int;\nextern fn if_template_eval(?[*:0]const u8) c_int;\nextern fn if_template_eval_into(?[*:0]const u8, ?[*]u8, usize) c_int;\nextern fn if_template_render(?[*:0]const u8, u32, u32) c_int;\nconst ErlNifEnv = opaque {};\nconst ErlNifTerm = usize;\nconst ErlNifBinary = extern struct {\n    size: usize,\n    data: ?[*]u8,\n    ref_bin: ?*anyopaque,\n    spare: [2]?*anyopaque,\n};\nextern \"c\" fn enif_make_uint(env: ?*ErlNifEnv, value: c_uint) ErlNifTerm;\nextern \"c\" fn enif_make_int(env: ?*ErlNifEnv, value: c_int) ErlNifTerm;\nextern \"c\" fn enif_make_uint64(env: ?*ErlNifEnv, value: u64) ErlNifTerm;\nextern \"c\" fn enif_make_atom(env: ?*ErlNifEnv, name: [*:0]const u8) ErlNifTerm;\nextern \"c\" fn enif_make_string(env: ?*ErlNifEnv, text: [*:0]const u8, encoding: c_int) ErlNifTerm;\nextern \"c\" fn enif_get_string(env: ?*ErlNifEnv, term: ErlNifTerm, buf: [*]u8, size: c_uint, encoding: c_int) c_int;\nextern \"c\" fn enif_get_uint(env: ?*ErlNifEnv, term: ErlNifTerm, value: *c_uint) c_int;\nextern \"c\" fn enif_get_int(env: ?*ErlNifEnv, term: ErlNifTerm, value: *c_int) c_int;\nextern \"c\" fn enif_make_badarg(env: ?*ErlNifEnv) ErlNifTerm;\nextern \"c\" fn enif_make_tuple(env: ?*ErlNifEnv, count: c_uint, ...) ErlNifTerm;\nextern \"c\" fn enif_make_new_binary(env: ?*ErlNifEnv, size: usize, bin: *ErlNifBinary) ErlNifTerm;\n// enif_get_string copies embedded NUL codepoints too; as a C\n// string they would silently truncate the script/name. Refuse.\nfn nifGetString(env: ?*ErlNifEnv, term: ErlNifTerm, buf: [*]u8, size: c_uint) bool {\n    const got = enif_get_string(env, term, buf, size, 1);\n    if (got <= 0) return false;\n    for (buf[0..@intCast(got - 1)]) |ch| if (ch == 0) return false;\n    return true;\n}\nfn nifString(env: ?*ErlNifEnv, text: ?[*:0]const u8) ErlNifTerm {\n    const s = text orelse return enif_make_atom(env, \"nil\");\n    return enif_make_string(env, s, 1); // ERL_NIF_LATIN1\n}\nfn nifInfo(env: ?*ErlNifEnv, info: PartInfo) ErlNifTerm {\n    // A size this glue does not know, or a NULL name, means the\n    // library layout is not the one mirrored above; a tuple\n    // with nil for the name would pass shifted fields as data.\n    if (info.name == null or info.size != if_part_info_size() or\n        info.size != @sizeOf(PartInfo))\n        return enif_make_badarg(env);\n    return enif_make_tuple(env, 3, enif_make_uint(env, info.size), nifString(env, info.name), enif_make_uint(env, info.version));\n}\nfn nif_illca_version(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_uint(env, illca_version());\n}\nfn nif_illca_info(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return nifInfo(env, illca_info());\n}\nfn nif_fin_version(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_uint(env, fin_version());\n}\nfn nif_fin_info(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return nifInfo(env, fin_info());\n}\nfn nif_if_version(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_uint(env, if_version());\n}\nfn nif_if_version_string(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return nifString(env, if_version_string());\n}\nfn nif_if_error_string(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    if (argc != 1) return enif_make_badarg(env);\n    var v0: c_int = 0;\n    if (enif_get_int(env, argv[0], &v0) == 0) return enif_make_badarg(env);\n    return nifString(env, if_error_string(v0));\n}\nfn nif_if_init(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_int(env, if_init());\n}\nfn nif_if_deinit(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    if_deinit();\n    return enif_make_atom(env, \"ok\");\n}\nfn nif_if_is_initialized(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_int(env, if_is_initialized());\n}\nfn nif_if_part_count(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_uint(env, if_part_count());\n}\nfn nif_if_part_name(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    if (argc != 1) return enif_make_badarg(env);\n    var v0: c_uint = 0;\n    if (enif_get_uint(env, argv[0], &v0) == 0) return enif_make_badarg(env);\n    return nifString(env, if_part_name(v0));\n}\nfn nif_if_select_parts(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    if (argc != 1) return enif_make_badarg(env);\n    var v0: c_uint = 0;\n    if (enif_get_uint(env, argv[0], &v0) == 0) return enif_make_badarg(env);\n    return enif_make_uint(env, if_select_parts(v0));\n}\nfn nif_if_selected_parts(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_uint(env, if_selected_parts());\n}\nfn nif_if_template_register(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    if (argc != 1) return enif_make_badarg(env);\n    var buf0: [8192]u8 = undefined;\n    if (!nifGetString(env, argv[0], &buf0, buf0.len)) return enif_make_badarg(env);\n    return enif_make_int(env, if_template_register(@ptrCast(&buf0)));\n}\nfn nif_if_registered_part_count(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_uint(env, if_registered_part_count());\n}\nfn nif_if_cache_record(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    if (argc != 1) return enif_make_badarg(env);\n    var v0: c_int = 0;\n    if (enif_get_int(env, argv[0], &v0) == 0) return enif_make_badarg(env);\n    if_cache_record(v0);\n    return enif_make_atom(env, \"ok\");\n}\nfn nif_if_cache_hits(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_uint64(env, if_cache_hits());\n}\nfn nif_if_cache_misses(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_uint64(env, if_cache_misses());\n}\nfn nif_if_set_jit(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    if (argc != 1) return enif_make_badarg(env);\n    var v0: c_int = 0;\n    if (enif_get_int(env, argv[0], &v0) == 0) return enif_make_badarg(env);\n    if_set_jit(v0);\n    return enif_make_atom(env, \"ok\");\n}\nfn nif_if_get_jit(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_int(env, if_get_jit());\n}\nfn nif_if_set_memory_limit_mb(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    if (argc != 1) return enif_make_badarg(env);\n    var v0: c_uint = 0;\n    if (enif_get_uint(env, argv[0], &v0) == 0) return enif_make_badarg(env);\n    if_set_memory_limit_mb(v0);\n    return enif_make_atom(env, \"ok\");\n}\nfn nif_if_get_memory_limit_mb(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_uint(env, if_get_memory_limit_mb());\n}\nfn nif_if_set_cache_limit_mb(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    if (argc != 1) return enif_make_badarg(env);\n    var v0: c_uint = 0;\n    if (enif_get_uint(env, argv[0], &v0) == 0) return enif_make_badarg(env);\n    if_set_cache_limit_mb(v0);\n    return enif_make_atom(env, \"ok\");\n}\nfn nif_if_get_cache_limit_mb(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_uint(env, if_get_cache_limit_mb());\n}\nfn nif_if_set_tor(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    if (argc != 1) return enif_make_badarg(env);\n    var v0: c_int = 0;\n    if (enif_get_int(env, argv[0], &v0) == 0) return enif_make_badarg(env);\n    if_set_tor(v0);\n    return enif_make_atom(env, \"ok\");\n}\nfn nif_if_get_tor(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_int(env, if_get_tor());\n}\nfn nif_if_part_info_size(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_uint(env, if_part_info_size());\n}\nfn nif_template_answer(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_int(env, if_template_answer());\n}\nfn nif_if_template_name(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return nifString(env, if_template_name());\n}\nfn nif_if_template_version(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return nifString(env, if_template_version());\n}\nfn nif_if_template_version_code(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_uint(env, if_template_version_code());\n}\nfn nif_if_template_info(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return nifInfo(env, if_template_info());\n}\nfn nif_if_template_capabilities(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_uint(env, if_template_capabilities());\n}\nfn nif_if_template_init(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_int(env, if_template_init());\n}\nfn nif_if_template_deinit(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    if_template_deinit();\n    return enif_make_atom(env, \"ok\");\n}\nfn nif_if_template_is_initialized(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_int(env, if_template_is_initialized());\n}\nfn nif_if_template_init_count(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_uint(env, if_template_init_count());\n}\nfn nif_if_template_last_error(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_int(env, if_template_last_error());\n}\nfn nif_if_template_set_jit(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    if (argc != 1) return enif_make_badarg(env);\n    var v0: c_int = 0;\n    if (enif_get_int(env, argv[0], &v0) == 0) return enif_make_badarg(env);\n    if_template_set_jit(v0);\n    return enif_make_atom(env, \"ok\");\n}\nfn nif_if_template_get_jit(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_int(env, if_template_get_jit());\n}\nfn nif_if_template_set_memory_limit_mb(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    if (argc != 1) return enif_make_badarg(env);\n    var v0: c_uint = 0;\n    if (enif_get_uint(env, argv[0], &v0) == 0) return enif_make_badarg(env);\n    if_template_set_memory_limit_mb(v0);\n    return enif_make_atom(env, \"ok\");\n}\nfn nif_if_template_get_memory_limit_mb(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_uint(env, if_template_get_memory_limit_mb());\n}\nfn nif_if_template_set_cache_limit_mb(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    if (argc != 1) return enif_make_badarg(env);\n    var v0: c_uint = 0;\n    if (enif_get_uint(env, argv[0], &v0) == 0) return enif_make_badarg(env);\n    if_template_set_cache_limit_mb(v0);\n    return enif_make_atom(env, \"ok\");\n}\nfn nif_if_template_get_cache_limit_mb(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_uint(env, if_template_get_cache_limit_mb());\n}\nfn nif_if_template_set_tor(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    if (argc != 1) return enif_make_badarg(env);\n    var v0: c_int = 0;\n    if (enif_get_int(env, argv[0], &v0) == 0) return enif_make_badarg(env);\n    if_template_set_tor(v0);\n    return enif_make_atom(env, \"ok\");\n}\nfn nif_if_template_get_tor(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_int(env, if_template_get_tor());\n}\nfn nif_if_template_eval(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    if (argc != 1) return enif_make_badarg(env);\n    var buf0: [8192]u8 = undefined;\n    if (!nifGetString(env, argv[0], &buf0, buf0.len)) return enif_make_badarg(env);\n    return enif_make_int(env, if_template_eval(@ptrCast(&buf0)));\n}\nfn nif_if_template_eval_into(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    if (argc != 2) return enif_make_badarg(env);\n    var buf0: [8192]u8 = undefined;\n    if (!nifGetString(env, argv[0], &buf0, buf0.len)) return enif_make_badarg(env);\n    var out_size: c_uint = 0;\n    if (enif_get_uint(env, argv[1], &out_size) == 0 or out_size > 1048576) return enif_make_badarg(env);\n    var bin: ErlNifBinary = undefined;\n    const term = enif_make_new_binary(env, out_size, &bin);\n    const code = if_template_eval_into(@ptrCast(&buf0), bin.data, out_size);\n    return enif_make_tuple(env, 2, enif_make_int(env, code), term);\n}\nfn nif_if_template_render(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    if (argc != 3) return enif_make_badarg(env);\n    var buf0: [8192]u8 = undefined;\n    if (!nifGetString(env, argv[0], &buf0, buf0.len)) return enif_make_badarg(env);\n    var v1: c_uint = 0;\n    if (enif_get_uint(env, argv[1], &v1) == 0) return enif_make_badarg(env);\n    var v2: c_uint = 0;\n    if (enif_get_uint(env, argv[2], &v2) == 0) return enif_make_badarg(env);\n    return enif_make_int(env, if_template_render(@ptrCast(&buf0), v1, v2));\n}\nfn nifLoad(env: ?*ErlNifEnv, priv: *?*anyopaque, load_info: ErlNifTerm) callconv(.c) c_int {\n    _ = env;\n    _ = load_info;\n    priv.* = null;\n    return 0;\n}\nconst ErlNifFunc = extern struct {\n    name: [*:0]const u8,\n    arity: c_uint,\n    fptr: *const fn (?*ErlNifEnv, c_int, [*]const ErlNifTerm) callconv(.c) ErlNifTerm,\n    flags: c_uint,\n};\nconst ErlNifEntry = extern struct {\n    major: c_int,\n    minor: c_int,\n    name: [*:0]const u8,\n    num_of_funcs: c_int,\n    funcs: [*]ErlNifFunc,\n    load: ?*const fn (?*ErlNifEnv, *?*anyopaque, ErlNifTerm) callconv(.c) c_int,\n    reload: ?*const fn (?*ErlNifEnv, *?*anyopaque, ErlNifTerm) callconv(.c) c_int,\n    upgrade: ?*const fn (?*ErlNifEnv, *?*anyopaque, *?*anyopaque, ErlNifTerm) callconv(.c) c_int,\n    unload: ?*const fn (?*ErlNifEnv, ?*anyopaque) callconv(.c) void,\n    vm_variant: [*:0]const u8,\n    options: c_uint,\n    sizeof_ErlNifResourceTypeInit: usize,\n    min_erts: [*:0]const u8,\n};\nvar funcs = [_]ErlNifFunc{\n    .{ .name = \"illca_version\", .arity = 0, .fptr = &nif_illca_version, .flags = 0 },\n    .{ .name = \"illca_info\", .arity = 0, .fptr = &nif_illca_info, .flags = 0 },\n    .{ .name = \"fin_version\", .arity = 0, .fptr = &nif_fin_version, .flags = 0 },\n    .{ .name = \"fin_info\", .arity = 0, .fptr = &nif_fin_info, .flags = 0 },\n    .{ .name = \"if_version\", .arity = 0, .fptr = &nif_if_version, .flags = 0 },\n    .{ .name = \"if_version_string\", .arity = 0, .fptr = &nif_if_version_string, .flags = 0 },\n    .{ .name = \"if_error_string\", .arity = 1, .fptr = &nif_if_error_string, .flags = 0 },\n    .{ .name = \"if_init\", .arity = 0, .fptr = &nif_if_init, .flags = 0 },\n    .{ .name = \"if_deinit\", .arity = 0, .fptr = &nif_if_deinit, .flags = 0 },\n    .{ .name = \"if_is_initialized\", .arity = 0, .fptr = &nif_if_is_initialized, .flags = 0 },\n    .{ .name = \"if_part_count\", .arity = 0, .fptr = &nif_if_part_count, .flags = 0 },\n    .{ .name = \"if_part_name\", .arity = 1, .fptr = &nif_if_part_name, .flags = 0 },\n    .{ .name = \"if_select_parts\", .arity = 1, .fptr = &nif_if_select_parts, .flags = 0 },\n    .{ .name = \"if_selected_parts\", .arity = 0, .fptr = &nif_if_selected_parts, .flags = 0 },\n    .{ .name = \"if_template_register\", .arity = 1, .fptr = &nif_if_template_register, .flags = 0 },\n    .{ .name = \"if_registered_part_count\", .arity = 0, .fptr = &nif_if_registered_part_count, .flags = 0 },\n    .{ .name = \"if_cache_record\", .arity = 1, .fptr = &nif_if_cache_record, .flags = 0 },\n    .{ .name = \"if_cache_hits\", .arity = 0, .fptr = &nif_if_cache_hits, .flags = 0 },\n    .{ .name = \"if_cache_misses\", .arity = 0, .fptr = &nif_if_cache_misses, .flags = 0 },\n    .{ .name = \"if_set_jit\", .arity = 1, .fptr = &nif_if_set_jit, .flags = 0 },\n    .{ .name = \"if_get_jit\", .arity = 0, .fptr = &nif_if_get_jit, .flags = 0 },\n    .{ .name = \"if_set_memory_limit_mb\", .arity = 1, .fptr = &nif_if_set_memory_limit_mb, .flags = 0 },\n    .{ .name = \"if_get_memory_limit_mb\", .arity = 0, .fptr = &nif_if_get_memory_limit_mb, .flags = 0 },\n    .{ .name = \"if_set_cache_limit_mb\", .arity = 1, .fptr = &nif_if_set_cache_limit_mb, .flags = 0 },\n    .{ .name = \"if_get_cache_limit_mb\", .arity = 0, .fptr = &nif_if_get_cache_limit_mb, .flags = 0 },\n    .{ .name = \"if_set_tor\", .arity = 1, .fptr = &nif_if_set_tor, .flags = 0 },\n    .{ .name = \"if_get_tor\", .arity = 0, .fptr = &nif_if_get_tor, .flags = 0 },\n    .{ .name = \"if_part_info_size\", .arity = 0, .fptr = &nif_if_part_info_size, .flags = 0 },\n    .{ .name = \"template_answer\", .arity = 0, .fptr = &nif_template_answer, .flags = 0 },\n    .{ .name = \"if_template_name\", .arity = 0, .fptr = &nif_if_template_name, .flags = 0 },\n    .{ .name = \"if_template_version\", .arity = 0, .fptr = &nif_if_template_version, .flags = 0 },\n    .{ .name = \"if_template_version_code\", .arity = 0, .fptr = &nif_if_template_version_code, .flags = 0 },\n    .{ .name = \"if_template_info\", .arity = 0, .fptr = &nif_if_template_info, .flags = 0 },\n    .{ .name = \"if_template_capabilities\", .arity = 0, .fptr = &nif_if_template_capabilities, .flags = 0 },\n    .{ .name = \"if_template_init\", .arity = 0, .fptr = &nif_if_template_init, .flags = 0 },\n    .{ .name = \"if_template_deinit\", .arity = 0, .fptr = &nif_if_template_deinit, .flags = 0 },\n    .{ .name = \"if_template_is_initialized\", .arity = 0, .fptr = &nif_if_template_is_initialized, .flags = 0 },\n    .{ .name = \"if_template_init_count\", .arity = 0, .fptr = &nif_if_template_init_count, .flags = 0 },\n    .{ .name = \"if_template_last_error\", .arity = 0, .fptr = &nif_if_template_last_error, .flags = 0 },\n    .{ .name = \"if_template_set_jit\", .arity = 1, .fptr = &nif_if_template_set_jit, .flags = 0 },\n    .{ .name = \"if_template_get_jit\", .arity = 0, .fptr = &nif_if_template_get_jit, .flags = 0 },\n    .{ .name = \"if_template_set_memory_limit_mb\", .arity = 1, .fptr = &nif_if_template_set_memory_limit_mb, .flags = 0 },\n    .{ .name = \"if_template_get_memory_limit_mb\", .arity = 0, .fptr = &nif_if_template_get_memory_limit_mb, .flags = 0 },\n    .{ .name = \"if_template_set_cache_limit_mb\", .arity = 1, .fptr = &nif_if_template_set_cache_limit_mb, .flags = 0 },\n    .{ .name = \"if_template_get_cache_limit_mb\", .arity = 0, .fptr = &nif_if_template_get_cache_limit_mb, .flags = 0 },\n    .{ .name = \"if_template_set_tor\", .arity = 1, .fptr = &nif_if_template_set_tor, .flags = 0 },\n    .{ .name = \"if_template_get_tor\", .arity = 0, .fptr = &nif_if_template_get_tor, .flags = 0 },\n    .{ .name = \"if_template_eval\", .arity = 1, .fptr = &nif_if_template_eval, .flags = 0 },\n    .{ .name = \"if_template_eval_into\", .arity = 2, .fptr = &nif_if_template_eval_into, .flags = 0 },\n    .{ .name = \"if_template_render\", .arity = 3, .fptr = &nif_if_template_render, .flags = 0 },\n};\nvar entry = ErlNifEntry{\n    .major = 2,\n    .minor = 16,\n    .name = \"ifcore\",\n    .num_of_funcs = funcs.len,\n    .funcs = &funcs,\n    .load = &nifLoad,\n    .reload = null,\n    .upgrade = null,\n    .unload = null,\n    .vm_variant = \"beam.vanilla\",\n    .options = 0,\n    .sizeof_ErlNifResourceTypeInit = @sizeOf([3]?*anyopaque),\n    .min_erts = \"erts-12.0\",\n};\nexport fn nif_init() callconv(.c) *ErlNifEntry {\n    return &entry;\n}\n" },
        .{ "ifcore_nif_elixir.zig", "// Elixir NIF glue (entry name \"Elixir.IFCore\"), all 50 ABI\n// functions. Built by `ifcm bindings` together with the core\n// (see the matching *_root.zig). The entry layout is the ERTS\n// NIF 2.16 ABI (OTP 24+); enif_* symbols are provided by the\n// BEAM at load time, so this file must only be loaded as a NIF.\n// Strings cross as latin1 lists (enif_make_string/get_string,\n// 8192-byte cap, badarg beyond it); PartInfo returns as\n// {Size, Name, Version}; void returns the atom ok;\n// if_template_eval_into(Script, Size) returns {Code, Binary}.\n// ifcm: provides=ifcore_nif_elixir\nconst PartInfo = extern struct { size: u32, name: ?[*:0]const u8, version: u32 };\ncomptime {\n    // Mirror of abi.PartInfo: fail the build if this copy drifts\n    // from the library layout instead of reading shifted fields.\n    if (@offsetOf(PartInfo, \"size\") != 0 or\n        @offsetOf(PartInfo, \"name\") != @alignOf(?[*:0]const u8) or\n        @offsetOf(PartInfo, \"version\") !=\n            @offsetOf(PartInfo, \"name\") + @sizeOf(?[*:0]const u8))\n        @compileError(\"PartInfo layout drift from abi.PartInfo\");\n}\nextern fn illca_version() u32;\nextern fn illca_info() PartInfo;\nextern fn fin_version() u32;\nextern fn fin_info() PartInfo;\nextern fn if_version() u32;\nextern fn if_version_string() ?[*:0]const u8;\nextern fn if_error_string(c_int) ?[*:0]const u8;\nextern fn if_init() c_int;\nextern fn if_deinit() void;\nextern fn if_is_initialized() c_int;\nextern fn if_part_count() u32;\nextern fn if_part_name(u32) ?[*:0]const u8;\nextern fn if_select_parts(u32) u32;\nextern fn if_selected_parts() u32;\nextern fn if_template_register(?[*:0]const u8) c_int;\nextern fn if_registered_part_count() u32;\nextern fn if_cache_record(c_int) void;\nextern fn if_cache_hits() u64;\nextern fn if_cache_misses() u64;\nextern fn if_set_jit(c_int) void;\nextern fn if_get_jit() c_int;\nextern fn if_set_memory_limit_mb(u32) void;\nextern fn if_get_memory_limit_mb() u32;\nextern fn if_set_cache_limit_mb(u32) void;\nextern fn if_get_cache_limit_mb() u32;\nextern fn if_set_tor(c_int) void;\nextern fn if_get_tor() c_int;\nextern fn if_part_info_size() u32;\nextern fn if_template_answer() c_int;\nextern fn if_template_name() ?[*:0]const u8;\nextern fn if_template_version() ?[*:0]const u8;\nextern fn if_template_version_code() u32;\nextern fn if_template_info() PartInfo;\nextern fn if_template_capabilities() u32;\nextern fn if_template_init() c_int;\nextern fn if_template_deinit() void;\nextern fn if_template_is_initialized() c_int;\nextern fn if_template_init_count() u32;\nextern fn if_template_last_error() c_int;\nextern fn if_template_set_jit(c_int) void;\nextern fn if_template_get_jit() c_int;\nextern fn if_template_set_memory_limit_mb(u32) void;\nextern fn if_template_get_memory_limit_mb() u32;\nextern fn if_template_set_cache_limit_mb(u32) void;\nextern fn if_template_get_cache_limit_mb() u32;\nextern fn if_template_set_tor(c_int) void;\nextern fn if_template_get_tor() c_int;\nextern fn if_template_eval(?[*:0]const u8) c_int;\nextern fn if_template_eval_into(?[*:0]const u8, ?[*]u8, usize) c_int;\nextern fn if_template_render(?[*:0]const u8, u32, u32) c_int;\nconst ErlNifEnv = opaque {};\nconst ErlNifTerm = usize;\nconst ErlNifBinary = extern struct {\n    size: usize,\n    data: ?[*]u8,\n    ref_bin: ?*anyopaque,\n    spare: [2]?*anyopaque,\n};\nextern \"c\" fn enif_make_uint(env: ?*ErlNifEnv, value: c_uint) ErlNifTerm;\nextern \"c\" fn enif_make_int(env: ?*ErlNifEnv, value: c_int) ErlNifTerm;\nextern \"c\" fn enif_make_uint64(env: ?*ErlNifEnv, value: u64) ErlNifTerm;\nextern \"c\" fn enif_make_atom(env: ?*ErlNifEnv, name: [*:0]const u8) ErlNifTerm;\nextern \"c\" fn enif_make_string(env: ?*ErlNifEnv, text: [*:0]const u8, encoding: c_int) ErlNifTerm;\nextern \"c\" fn enif_get_string(env: ?*ErlNifEnv, term: ErlNifTerm, buf: [*]u8, size: c_uint, encoding: c_int) c_int;\nextern \"c\" fn enif_get_uint(env: ?*ErlNifEnv, term: ErlNifTerm, value: *c_uint) c_int;\nextern \"c\" fn enif_get_int(env: ?*ErlNifEnv, term: ErlNifTerm, value: *c_int) c_int;\nextern \"c\" fn enif_make_badarg(env: ?*ErlNifEnv) ErlNifTerm;\nextern \"c\" fn enif_make_tuple(env: ?*ErlNifEnv, count: c_uint, ...) ErlNifTerm;\nextern \"c\" fn enif_make_new_binary(env: ?*ErlNifEnv, size: usize, bin: *ErlNifBinary) ErlNifTerm;\n// enif_get_string copies embedded NUL codepoints too; as a C\n// string they would silently truncate the script/name. Refuse.\nfn nifGetString(env: ?*ErlNifEnv, term: ErlNifTerm, buf: [*]u8, size: c_uint) bool {\n    const got = enif_get_string(env, term, buf, size, 1);\n    if (got <= 0) return false;\n    for (buf[0..@intCast(got - 1)]) |ch| if (ch == 0) return false;\n    return true;\n}\nfn nifString(env: ?*ErlNifEnv, text: ?[*:0]const u8) ErlNifTerm {\n    const s = text orelse return enif_make_atom(env, \"nil\");\n    return enif_make_string(env, s, 1); // ERL_NIF_LATIN1\n}\nfn nifInfo(env: ?*ErlNifEnv, info: PartInfo) ErlNifTerm {\n    // A size this glue does not know, or a NULL name, means the\n    // library layout is not the one mirrored above; a tuple\n    // with nil for the name would pass shifted fields as data.\n    if (info.name == null or info.size != if_part_info_size() or\n        info.size != @sizeOf(PartInfo))\n        return enif_make_badarg(env);\n    return enif_make_tuple(env, 3, enif_make_uint(env, info.size), nifString(env, info.name), enif_make_uint(env, info.version));\n}\nfn nif_illca_version(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_uint(env, illca_version());\n}\nfn nif_illca_info(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return nifInfo(env, illca_info());\n}\nfn nif_fin_version(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_uint(env, fin_version());\n}\nfn nif_fin_info(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return nifInfo(env, fin_info());\n}\nfn nif_if_version(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_uint(env, if_version());\n}\nfn nif_if_version_string(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return nifString(env, if_version_string());\n}\nfn nif_if_error_string(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    if (argc != 1) return enif_make_badarg(env);\n    var v0: c_int = 0;\n    if (enif_get_int(env, argv[0], &v0) == 0) return enif_make_badarg(env);\n    return nifString(env, if_error_string(v0));\n}\nfn nif_if_init(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_int(env, if_init());\n}\nfn nif_if_deinit(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    if_deinit();\n    return enif_make_atom(env, \"ok\");\n}\nfn nif_if_is_initialized(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_int(env, if_is_initialized());\n}\nfn nif_if_part_count(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_uint(env, if_part_count());\n}\nfn nif_if_part_name(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    if (argc != 1) return enif_make_badarg(env);\n    var v0: c_uint = 0;\n    if (enif_get_uint(env, argv[0], &v0) == 0) return enif_make_badarg(env);\n    return nifString(env, if_part_name(v0));\n}\nfn nif_if_select_parts(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    if (argc != 1) return enif_make_badarg(env);\n    var v0: c_uint = 0;\n    if (enif_get_uint(env, argv[0], &v0) == 0) return enif_make_badarg(env);\n    return enif_make_uint(env, if_select_parts(v0));\n}\nfn nif_if_selected_parts(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_uint(env, if_selected_parts());\n}\nfn nif_if_template_register(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    if (argc != 1) return enif_make_badarg(env);\n    var buf0: [8192]u8 = undefined;\n    if (!nifGetString(env, argv[0], &buf0, buf0.len)) return enif_make_badarg(env);\n    return enif_make_int(env, if_template_register(@ptrCast(&buf0)));\n}\nfn nif_if_registered_part_count(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_uint(env, if_registered_part_count());\n}\nfn nif_if_cache_record(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    if (argc != 1) return enif_make_badarg(env);\n    var v0: c_int = 0;\n    if (enif_get_int(env, argv[0], &v0) == 0) return enif_make_badarg(env);\n    if_cache_record(v0);\n    return enif_make_atom(env, \"ok\");\n}\nfn nif_if_cache_hits(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_uint64(env, if_cache_hits());\n}\nfn nif_if_cache_misses(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_uint64(env, if_cache_misses());\n}\nfn nif_if_set_jit(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    if (argc != 1) return enif_make_badarg(env);\n    var v0: c_int = 0;\n    if (enif_get_int(env, argv[0], &v0) == 0) return enif_make_badarg(env);\n    if_set_jit(v0);\n    return enif_make_atom(env, \"ok\");\n}\nfn nif_if_get_jit(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_int(env, if_get_jit());\n}\nfn nif_if_set_memory_limit_mb(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    if (argc != 1) return enif_make_badarg(env);\n    var v0: c_uint = 0;\n    if (enif_get_uint(env, argv[0], &v0) == 0) return enif_make_badarg(env);\n    if_set_memory_limit_mb(v0);\n    return enif_make_atom(env, \"ok\");\n}\nfn nif_if_get_memory_limit_mb(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_uint(env, if_get_memory_limit_mb());\n}\nfn nif_if_set_cache_limit_mb(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    if (argc != 1) return enif_make_badarg(env);\n    var v0: c_uint = 0;\n    if (enif_get_uint(env, argv[0], &v0) == 0) return enif_make_badarg(env);\n    if_set_cache_limit_mb(v0);\n    return enif_make_atom(env, \"ok\");\n}\nfn nif_if_get_cache_limit_mb(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_uint(env, if_get_cache_limit_mb());\n}\nfn nif_if_set_tor(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    if (argc != 1) return enif_make_badarg(env);\n    var v0: c_int = 0;\n    if (enif_get_int(env, argv[0], &v0) == 0) return enif_make_badarg(env);\n    if_set_tor(v0);\n    return enif_make_atom(env, \"ok\");\n}\nfn nif_if_get_tor(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_int(env, if_get_tor());\n}\nfn nif_if_part_info_size(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_uint(env, if_part_info_size());\n}\nfn nif_template_answer(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_int(env, if_template_answer());\n}\nfn nif_if_template_name(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return nifString(env, if_template_name());\n}\nfn nif_if_template_version(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return nifString(env, if_template_version());\n}\nfn nif_if_template_version_code(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_uint(env, if_template_version_code());\n}\nfn nif_if_template_info(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return nifInfo(env, if_template_info());\n}\nfn nif_if_template_capabilities(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_uint(env, if_template_capabilities());\n}\nfn nif_if_template_init(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_int(env, if_template_init());\n}\nfn nif_if_template_deinit(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    if_template_deinit();\n    return enif_make_atom(env, \"ok\");\n}\nfn nif_if_template_is_initialized(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_int(env, if_template_is_initialized());\n}\nfn nif_if_template_init_count(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_uint(env, if_template_init_count());\n}\nfn nif_if_template_last_error(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_int(env, if_template_last_error());\n}\nfn nif_if_template_set_jit(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    if (argc != 1) return enif_make_badarg(env);\n    var v0: c_int = 0;\n    if (enif_get_int(env, argv[0], &v0) == 0) return enif_make_badarg(env);\n    if_template_set_jit(v0);\n    return enif_make_atom(env, \"ok\");\n}\nfn nif_if_template_get_jit(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_int(env, if_template_get_jit());\n}\nfn nif_if_template_set_memory_limit_mb(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    if (argc != 1) return enif_make_badarg(env);\n    var v0: c_uint = 0;\n    if (enif_get_uint(env, argv[0], &v0) == 0) return enif_make_badarg(env);\n    if_template_set_memory_limit_mb(v0);\n    return enif_make_atom(env, \"ok\");\n}\nfn nif_if_template_get_memory_limit_mb(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_uint(env, if_template_get_memory_limit_mb());\n}\nfn nif_if_template_set_cache_limit_mb(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    if (argc != 1) return enif_make_badarg(env);\n    var v0: c_uint = 0;\n    if (enif_get_uint(env, argv[0], &v0) == 0) return enif_make_badarg(env);\n    if_template_set_cache_limit_mb(v0);\n    return enif_make_atom(env, \"ok\");\n}\nfn nif_if_template_get_cache_limit_mb(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_uint(env, if_template_get_cache_limit_mb());\n}\nfn nif_if_template_set_tor(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    if (argc != 1) return enif_make_badarg(env);\n    var v0: c_int = 0;\n    if (enif_get_int(env, argv[0], &v0) == 0) return enif_make_badarg(env);\n    if_template_set_tor(v0);\n    return enif_make_atom(env, \"ok\");\n}\nfn nif_if_template_get_tor(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    _ = argv;\n    if (argc != 0) return enif_make_badarg(env);\n    return enif_make_int(env, if_template_get_tor());\n}\nfn nif_if_template_eval(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    if (argc != 1) return enif_make_badarg(env);\n    var buf0: [8192]u8 = undefined;\n    if (!nifGetString(env, argv[0], &buf0, buf0.len)) return enif_make_badarg(env);\n    return enif_make_int(env, if_template_eval(@ptrCast(&buf0)));\n}\nfn nif_if_template_eval_into(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    if (argc != 2) return enif_make_badarg(env);\n    var buf0: [8192]u8 = undefined;\n    if (!nifGetString(env, argv[0], &buf0, buf0.len)) return enif_make_badarg(env);\n    var out_size: c_uint = 0;\n    if (enif_get_uint(env, argv[1], &out_size) == 0 or out_size > 1048576) return enif_make_badarg(env);\n    var bin: ErlNifBinary = undefined;\n    const term = enif_make_new_binary(env, out_size, &bin);\n    const code = if_template_eval_into(@ptrCast(&buf0), bin.data, out_size);\n    return enif_make_tuple(env, 2, enif_make_int(env, code), term);\n}\nfn nif_if_template_render(env: ?*ErlNifEnv, argc: c_int, argv: [*]const ErlNifTerm) callconv(.c) ErlNifTerm {\n    if (argc != 3) return enif_make_badarg(env);\n    var buf0: [8192]u8 = undefined;\n    if (!nifGetString(env, argv[0], &buf0, buf0.len)) return enif_make_badarg(env);\n    var v1: c_uint = 0;\n    if (enif_get_uint(env, argv[1], &v1) == 0) return enif_make_badarg(env);\n    var v2: c_uint = 0;\n    if (enif_get_uint(env, argv[2], &v2) == 0) return enif_make_badarg(env);\n    return enif_make_int(env, if_template_render(@ptrCast(&buf0), v1, v2));\n}\nfn nifLoad(env: ?*ErlNifEnv, priv: *?*anyopaque, load_info: ErlNifTerm) callconv(.c) c_int {\n    _ = env;\n    _ = load_info;\n    priv.* = null;\n    return 0;\n}\nconst ErlNifFunc = extern struct {\n    name: [*:0]const u8,\n    arity: c_uint,\n    fptr: *const fn (?*ErlNifEnv, c_int, [*]const ErlNifTerm) callconv(.c) ErlNifTerm,\n    flags: c_uint,\n};\nconst ErlNifEntry = extern struct {\n    major: c_int,\n    minor: c_int,\n    name: [*:0]const u8,\n    num_of_funcs: c_int,\n    funcs: [*]ErlNifFunc,\n    load: ?*const fn (?*ErlNifEnv, *?*anyopaque, ErlNifTerm) callconv(.c) c_int,\n    reload: ?*const fn (?*ErlNifEnv, *?*anyopaque, ErlNifTerm) callconv(.c) c_int,\n    upgrade: ?*const fn (?*ErlNifEnv, *?*anyopaque, *?*anyopaque, ErlNifTerm) callconv(.c) c_int,\n    unload: ?*const fn (?*ErlNifEnv, ?*anyopaque) callconv(.c) void,\n    vm_variant: [*:0]const u8,\n    options: c_uint,\n    sizeof_ErlNifResourceTypeInit: usize,\n    min_erts: [*:0]const u8,\n};\nvar funcs = [_]ErlNifFunc{\n    .{ .name = \"illca_version\", .arity = 0, .fptr = &nif_illca_version, .flags = 0 },\n    .{ .name = \"illca_info\", .arity = 0, .fptr = &nif_illca_info, .flags = 0 },\n    .{ .name = \"fin_version\", .arity = 0, .fptr = &nif_fin_version, .flags = 0 },\n    .{ .name = \"fin_info\", .arity = 0, .fptr = &nif_fin_info, .flags = 0 },\n    .{ .name = \"if_version\", .arity = 0, .fptr = &nif_if_version, .flags = 0 },\n    .{ .name = \"if_version_string\", .arity = 0, .fptr = &nif_if_version_string, .flags = 0 },\n    .{ .name = \"if_error_string\", .arity = 1, .fptr = &nif_if_error_string, .flags = 0 },\n    .{ .name = \"if_init\", .arity = 0, .fptr = &nif_if_init, .flags = 0 },\n    .{ .name = \"if_deinit\", .arity = 0, .fptr = &nif_if_deinit, .flags = 0 },\n    .{ .name = \"if_is_initialized\", .arity = 0, .fptr = &nif_if_is_initialized, .flags = 0 },\n    .{ .name = \"if_part_count\", .arity = 0, .fptr = &nif_if_part_count, .flags = 0 },\n    .{ .name = \"if_part_name\", .arity = 1, .fptr = &nif_if_part_name, .flags = 0 },\n    .{ .name = \"if_select_parts\", .arity = 1, .fptr = &nif_if_select_parts, .flags = 0 },\n    .{ .name = \"if_selected_parts\", .arity = 0, .fptr = &nif_if_selected_parts, .flags = 0 },\n    .{ .name = \"if_template_register\", .arity = 1, .fptr = &nif_if_template_register, .flags = 0 },\n    .{ .name = \"if_registered_part_count\", .arity = 0, .fptr = &nif_if_registered_part_count, .flags = 0 },\n    .{ .name = \"if_cache_record\", .arity = 1, .fptr = &nif_if_cache_record, .flags = 0 },\n    .{ .name = \"if_cache_hits\", .arity = 0, .fptr = &nif_if_cache_hits, .flags = 0 },\n    .{ .name = \"if_cache_misses\", .arity = 0, .fptr = &nif_if_cache_misses, .flags = 0 },\n    .{ .name = \"if_set_jit\", .arity = 1, .fptr = &nif_if_set_jit, .flags = 0 },\n    .{ .name = \"if_get_jit\", .arity = 0, .fptr = &nif_if_get_jit, .flags = 0 },\n    .{ .name = \"if_set_memory_limit_mb\", .arity = 1, .fptr = &nif_if_set_memory_limit_mb, .flags = 0 },\n    .{ .name = \"if_get_memory_limit_mb\", .arity = 0, .fptr = &nif_if_get_memory_limit_mb, .flags = 0 },\n    .{ .name = \"if_set_cache_limit_mb\", .arity = 1, .fptr = &nif_if_set_cache_limit_mb, .flags = 0 },\n    .{ .name = \"if_get_cache_limit_mb\", .arity = 0, .fptr = &nif_if_get_cache_limit_mb, .flags = 0 },\n    .{ .name = \"if_set_tor\", .arity = 1, .fptr = &nif_if_set_tor, .flags = 0 },\n    .{ .name = \"if_get_tor\", .arity = 0, .fptr = &nif_if_get_tor, .flags = 0 },\n    .{ .name = \"if_part_info_size\", .arity = 0, .fptr = &nif_if_part_info_size, .flags = 0 },\n    .{ .name = \"template_answer\", .arity = 0, .fptr = &nif_template_answer, .flags = 0 },\n    .{ .name = \"if_template_name\", .arity = 0, .fptr = &nif_if_template_name, .flags = 0 },\n    .{ .name = \"if_template_version\", .arity = 0, .fptr = &nif_if_template_version, .flags = 0 },\n    .{ .name = \"if_template_version_code\", .arity = 0, .fptr = &nif_if_template_version_code, .flags = 0 },\n    .{ .name = \"if_template_info\", .arity = 0, .fptr = &nif_if_template_info, .flags = 0 },\n    .{ .name = \"if_template_capabilities\", .arity = 0, .fptr = &nif_if_template_capabilities, .flags = 0 },\n    .{ .name = \"if_template_init\", .arity = 0, .fptr = &nif_if_template_init, .flags = 0 },\n    .{ .name = \"if_template_deinit\", .arity = 0, .fptr = &nif_if_template_deinit, .flags = 0 },\n    .{ .name = \"if_template_is_initialized\", .arity = 0, .fptr = &nif_if_template_is_initialized, .flags = 0 },\n    .{ .name = \"if_template_init_count\", .arity = 0, .fptr = &nif_if_template_init_count, .flags = 0 },\n    .{ .name = \"if_template_last_error\", .arity = 0, .fptr = &nif_if_template_last_error, .flags = 0 },\n    .{ .name = \"if_template_set_jit\", .arity = 1, .fptr = &nif_if_template_set_jit, .flags = 0 },\n    .{ .name = \"if_template_get_jit\", .arity = 0, .fptr = &nif_if_template_get_jit, .flags = 0 },\n    .{ .name = \"if_template_set_memory_limit_mb\", .arity = 1, .fptr = &nif_if_template_set_memory_limit_mb, .flags = 0 },\n    .{ .name = \"if_template_get_memory_limit_mb\", .arity = 0, .fptr = &nif_if_template_get_memory_limit_mb, .flags = 0 },\n    .{ .name = \"if_template_set_cache_limit_mb\", .arity = 1, .fptr = &nif_if_template_set_cache_limit_mb, .flags = 0 },\n    .{ .name = \"if_template_get_cache_limit_mb\", .arity = 0, .fptr = &nif_if_template_get_cache_limit_mb, .flags = 0 },\n    .{ .name = \"if_template_set_tor\", .arity = 1, .fptr = &nif_if_template_set_tor, .flags = 0 },\n    .{ .name = \"if_template_get_tor\", .arity = 0, .fptr = &nif_if_template_get_tor, .flags = 0 },\n    .{ .name = \"if_template_eval\", .arity = 1, .fptr = &nif_if_template_eval, .flags = 0 },\n    .{ .name = \"if_template_eval_into\", .arity = 2, .fptr = &nif_if_template_eval_into, .flags = 0 },\n    .{ .name = \"if_template_render\", .arity = 3, .fptr = &nif_if_template_render, .flags = 0 },\n};\nvar entry = ErlNifEntry{\n    .major = 2,\n    .minor = 16,\n    .name = \"Elixir.IFCore\",\n    .num_of_funcs = funcs.len,\n    .funcs = &funcs,\n    .load = &nifLoad,\n    .reload = null,\n    .upgrade = null,\n    .unload = null,\n    .vm_variant = \"beam.vanilla\",\n    .options = 0,\n    .sizeof_ErlNifResourceTypeInit = @sizeOf([3]?*anyopaque),\n    .min_erts = \"erts-12.0\",\n};\nexport fn nif_init() callconv(.c) *ErlNifEntry {\n    return &entry;\n}\n" },
        .{ "ifcore_napi.zig", "// Node N-API glue, all 50 ABI functions. Built by\n// `ifcm bindings` into dist/ifcore.node together with the core\n// (see ifcore_napi_root.zig). napi_* symbols are provided by\n// Node at load time. PartInfo returns {size, name, version};\n// templateEvalInto(script, length) returns {code, text};\n// void returns undefined; bad arguments throw TypeError.\n// ifcm: provides=ifcore_napi\nconst PartInfo = extern struct { size: u32, name: ?[*:0]const u8, version: u32 };\ncomptime {\n    // Mirror of abi.PartInfo: fail the build if this copy drifts\n    // from the library layout instead of reading shifted fields.\n    if (@offsetOf(PartInfo, \"size\") != 0 or\n        @offsetOf(PartInfo, \"name\") != @alignOf(?[*:0]const u8) or\n        @offsetOf(PartInfo, \"version\") !=\n            @offsetOf(PartInfo, \"name\") + @sizeOf(?[*:0]const u8))\n        @compileError(\"PartInfo layout drift from abi.PartInfo\");\n}\nextern fn illca_version() u32;\nextern fn illca_info() PartInfo;\nextern fn fin_version() u32;\nextern fn fin_info() PartInfo;\nextern fn if_version() u32;\nextern fn if_version_string() ?[*:0]const u8;\nextern fn if_error_string(c_int) ?[*:0]const u8;\nextern fn if_init() c_int;\nextern fn if_deinit() void;\nextern fn if_is_initialized() c_int;\nextern fn if_part_count() u32;\nextern fn if_part_name(u32) ?[*:0]const u8;\nextern fn if_select_parts(u32) u32;\nextern fn if_selected_parts() u32;\nextern fn if_template_register(?[*:0]const u8) c_int;\nextern fn if_registered_part_count() u32;\nextern fn if_cache_record(c_int) void;\nextern fn if_cache_hits() u64;\nextern fn if_cache_misses() u64;\nextern fn if_set_jit(c_int) void;\nextern fn if_get_jit() c_int;\nextern fn if_set_memory_limit_mb(u32) void;\nextern fn if_get_memory_limit_mb() u32;\nextern fn if_set_cache_limit_mb(u32) void;\nextern fn if_get_cache_limit_mb() u32;\nextern fn if_set_tor(c_int) void;\nextern fn if_get_tor() c_int;\nextern fn if_part_info_size() u32;\nextern fn if_template_answer() c_int;\nextern fn if_template_name() ?[*:0]const u8;\nextern fn if_template_version() ?[*:0]const u8;\nextern fn if_template_version_code() u32;\nextern fn if_template_info() PartInfo;\nextern fn if_template_capabilities() u32;\nextern fn if_template_init() c_int;\nextern fn if_template_deinit() void;\nextern fn if_template_is_initialized() c_int;\nextern fn if_template_init_count() u32;\nextern fn if_template_last_error() c_int;\nextern fn if_template_set_jit(c_int) void;\nextern fn if_template_get_jit() c_int;\nextern fn if_template_set_memory_limit_mb(u32) void;\nextern fn if_template_get_memory_limit_mb() u32;\nextern fn if_template_set_cache_limit_mb(u32) void;\nextern fn if_template_get_cache_limit_mb() u32;\nextern fn if_template_set_tor(c_int) void;\nextern fn if_template_get_tor() c_int;\nextern fn if_template_eval(?[*:0]const u8) c_int;\nextern fn if_template_eval_into(?[*:0]const u8, ?[*]u8, usize) c_int;\nextern fn if_template_render(?[*:0]const u8, u32, u32) c_int;\nconst NapiEnv = ?*anyopaque;\nconst NapiValue = ?*anyopaque;\nconst NapiCallbackInfo = ?*anyopaque;\nconst NapiCallback = *const fn (NapiEnv, NapiCallbackInfo) callconv(.c) NapiValue;\nextern \"c\" fn napi_create_uint32(env: NapiEnv, value: u32, result: *NapiValue) c_int;\nextern \"c\" fn napi_create_int32(env: NapiEnv, value: i32, result: *NapiValue) c_int;\nextern \"c\" fn napi_create_int64(env: NapiEnv, value: i64, result: *NapiValue) c_int;\nextern \"c\" fn napi_create_string_utf8(env: NapiEnv, text: [*:0]const u8, length: usize, result: *NapiValue) c_int;\nextern \"c\" fn napi_create_object(env: NapiEnv, result: *NapiValue) c_int;\nextern \"c\" fn napi_get_undefined(env: NapiEnv, result: *NapiValue) c_int;\nextern \"c\" fn napi_get_cb_info(env: NapiEnv, info: NapiCallbackInfo, argc: *usize, argv: [*]NapiValue, this_arg: ?*NapiValue, data: ?*?*anyopaque) c_int;\nextern \"c\" fn napi_get_value_double(env: NapiEnv, value: NapiValue, result: *f64) c_int;\nextern \"c\" fn napi_get_value_string_utf8(env: NapiEnv, value: NapiValue, buf: ?[*]u8, bufsize: usize, result: *usize) c_int;\nextern \"c\" fn napi_create_function(env: NapiEnv, utf8name: [*:0]const u8, length: usize, cb: NapiCallback, data: ?*anyopaque, result: *NapiValue) c_int;\nextern \"c\" fn napi_set_named_property(env: NapiEnv, object: NapiValue, utf8name: [*:0]const u8, value: NapiValue) c_int;\nextern \"c\" fn napi_throw_error(env: NapiEnv, code: ?[*:0]const u8, msg: [*:0]const u8) c_int;\nextern \"c\" fn napi_throw_type_error(env: NapiEnv, code: ?[*:0]const u8, msg: [*:0]const u8) c_int;\nextern \"c\" fn malloc(size: usize) ?[*]u8;\nextern \"c\" fn free(ptr: ?*anyopaque) void;\nfn napiFail(env: NapiEnv, msg: [*:0]const u8) NapiValue {\n    _ = napi_throw_type_error(env, null, msg);\n    return null;\n}\n// The uint32/int32 N-API getters apply ToUint32/ToInt32: -1\n// wraps to 4294967295 (the all-parts mask), 1.9 truncates to 1\n// and NaN becomes 0, none of which is the value the caller\n// wrote. Read a double and require an exact in-range integer.\nfn napiGetExact(env: NapiEnv, value: NapiValue, min: f64, max: f64) ?f64 {\n    var d: f64 = 0;\n    if (napi_get_value_double(env, value, &d) != 0) return null;\n    if (d != d or d < min or d > max or d != @trunc(d)) return null;\n    return d;\n}\nfn napiGetU32(env: NapiEnv, value: NapiValue, result: *u32) bool {\n    const d = napiGetExact(env, value, 0, 4294967295) orelse return false;\n    result.* = @intFromFloat(d);\n    return true;\n}\nfn napiGetI32(env: NapiEnv, value: NapiValue, result: *i32) bool {\n    const d = napiGetExact(env, value, -2147483648, 2147483647) orelse return false;\n    result.* = @intFromFloat(d);\n    return true;\n}\nfn napiU32(env: NapiEnv, value: u32) NapiValue {\n    var result: NapiValue = null;\n    if (napi_create_uint32(env, value, &result) != 0) return napiFail(env, \"ifcore: napi_create_uint32 failed\");\n    return result;\n}\nfn napiI32(env: NapiEnv, value: i32) NapiValue {\n    var result: NapiValue = null;\n    if (napi_create_int32(env, value, &result) != 0) return napiFail(env, \"ifcore: napi_create_int32 failed\");\n    return result;\n}\nfn napiString(env: NapiEnv, text: ?[*:0]const u8) NapiValue {\n    const s = text orelse {\n        var result: NapiValue = null;\n        if (napi_get_undefined(env, &result) != 0) return napiFail(env, \"ifcore: napi_get_undefined failed\");\n        return result;\n    };\n    var result: NapiValue = null;\n    if (napi_create_string_utf8(env, s, ~@as(usize, 0), &result) != 0) return napiFail(env, \"ifcore: napi_create_string_utf8 failed\");\n    return result;\n}\nfn napiInfo(env: NapiEnv, info: PartInfo) NapiValue {\n    // A size this glue does not know, or a NULL name, means the\n    // library layout is not the one mirrored above; answering\n    // {name: undefined} would let shifted fields pass as data.\n    if (info.name == null or info.size != if_part_info_size() or\n        info.size != @sizeOf(PartInfo))\n        return napiFail(env, \"ifcore: if_part_info layout mismatch or NULL name\");\n    var object: NapiValue = null;\n    if (napi_create_object(env, &object) != 0) return napiFail(env, \"ifcore: napi_create_object failed\");\n    // A failed conversion already threw; its NULL result must\n    // not be passed on as a property value.\n    const size = napiU32(env, info.size);\n    if (size == null) return null;\n    if (napi_set_named_property(env, object, \"size\", size) != 0) return null;\n    const name = napiString(env, info.name);\n    if (name == null) return null;\n    if (napi_set_named_property(env, object, \"name\", name) != 0) return null;\n    const version = napiU32(env, info.version);\n    if (version == null) return null;\n    if (napi_set_named_property(env, object, \"version\", version) != 0) return null;\n    return object;\n}\nfn napiArgs(env: NapiEnv, info: NapiCallbackInfo, argv: []NapiValue) bool {\n    var argc: usize = argv.len;\n    if (napi_get_cb_info(env, info, &argc, argv.ptr, null, null) != 0) return false;\n    // Exact arity: an extra argument is a caller bug, and\n    // silently dropping it can hide a shifted argument list.\n    return argc == argv.len;\n}\nfn napiGetString(env: NapiEnv, value: NapiValue) ?[*:0]u8 {\n    var len: usize = 0;\n    if (napi_get_value_string_utf8(env, value, null, 0, &len) != 0) return null;\n    if (len > 1048576) return null;\n    const buf = malloc(len + 1) orelse return null;\n    var written: usize = 0;\n    if (napi_get_value_string_utf8(env, value, buf, len + 1, &written) != 0) {\n        free(buf);\n        return null;\n    }\n    // A JS string may contain embedded NUL; as a C string it\n    // would silently truncate. A short write is likewise not\n    // the string the caller passed.\n    if (written != len) {\n        free(buf);\n        return null;\n    }\n    for (buf[0..written]) |ch| {\n        if (ch == 0) {\n            free(buf);\n            return null;\n        }\n    }\n    buf[written] = 0;\n    return @ptrCast(buf);\n}\nfn cb_illca_version(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {\n    _ = info;\n    const result = napiU32(env, illca_version());\n    return result;\n}\nfn cb_illca_info(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {\n    _ = info;\n    return napiInfo(env, illca_info());\n}\nfn cb_fin_version(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {\n    _ = info;\n    const result = napiU32(env, fin_version());\n    return result;\n}\nfn cb_fin_info(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {\n    _ = info;\n    return napiInfo(env, fin_info());\n}\nfn cb_if_version(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {\n    _ = info;\n    const result = napiU32(env, if_version());\n    return result;\n}\nfn cb_if_version_string(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {\n    _ = info;\n    const result = napiString(env, if_version_string());\n    return result;\n}\nfn cb_if_error_string(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {\n    var argv: [1]NapiValue = @splat(null);\n    if (!napiArgs(env, info, &argv)) return napiFail(env, \"ifcore: bad arguments\");\n    var v0: i32 = 0;\n    if (!napiGetI32(env, argv[0], &v0)) return napiFail(env, \"ifcore: expected int32\");\n    const result = napiString(env, if_error_string(v0));\n    return result;\n}\nfn cb_if_init(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {\n    _ = info;\n    const result = napiI32(env, if_init());\n    return result;\n}\nfn cb_if_deinit(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {\n    _ = info;\n    if_deinit();\n    var result: NapiValue = null;\n    if (napi_get_undefined(env, &result) != 0) return napiFail(env, \"ifcore: napi_get_undefined failed\");\n    return result;\n}\nfn cb_if_is_initialized(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {\n    _ = info;\n    const result = napiI32(env, if_is_initialized());\n    return result;\n}\nfn cb_if_part_count(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {\n    _ = info;\n    const result = napiU32(env, if_part_count());\n    return result;\n}\nfn cb_if_part_name(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {\n    var argv: [1]NapiValue = @splat(null);\n    if (!napiArgs(env, info, &argv)) return napiFail(env, \"ifcore: bad arguments\");\n    var v0: u32 = 0;\n    if (!napiGetU32(env, argv[0], &v0)) return napiFail(env, \"ifcore: expected uint32\");\n    const result = napiString(env, if_part_name(v0));\n    return result;\n}\nfn cb_if_select_parts(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {\n    var argv: [1]NapiValue = @splat(null);\n    if (!napiArgs(env, info, &argv)) return napiFail(env, \"ifcore: bad arguments\");\n    var v0: u32 = 0;\n    if (!napiGetU32(env, argv[0], &v0)) return napiFail(env, \"ifcore: expected uint32\");\n    const result = napiU32(env, if_select_parts(v0));\n    return result;\n}\nfn cb_if_selected_parts(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {\n    _ = info;\n    const result = napiU32(env, if_selected_parts());\n    return result;\n}\nfn cb_if_template_register(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {\n    var argv: [1]NapiValue = @splat(null);\n    if (!napiArgs(env, info, &argv)) return napiFail(env, \"ifcore: bad arguments\");\n    const s0 = napiGetString(env, argv[0]) orelse return napiFail(env, \"ifcore: expected string\");\n    const result = napiI32(env, if_template_register(s0));\n    free(s0);\n    return result;\n}\nfn cb_if_registered_part_count(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {\n    _ = info;\n    const result = napiU32(env, if_registered_part_count());\n    return result;\n}\nfn cb_if_cache_record(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {\n    var argv: [1]NapiValue = @splat(null);\n    if (!napiArgs(env, info, &argv)) return napiFail(env, \"ifcore: bad arguments\");\n    var v0: i32 = 0;\n    if (!napiGetI32(env, argv[0], &v0)) return napiFail(env, \"ifcore: expected int32\");\n    if_cache_record(v0);\n    var result: NapiValue = null;\n    if (napi_get_undefined(env, &result) != 0) return napiFail(env, \"ifcore: napi_get_undefined failed\");\n    return result;\n}\nfn cb_if_cache_hits(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {\n    _ = info;\n    var result: NapiValue = null;\n    if (napi_create_int64(env, @bitCast(if_cache_hits()), &result) != 0) return napiFail(env, \"ifcore: napi_create_int64 failed\");\n    return result;\n}\nfn cb_if_cache_misses(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {\n    _ = info;\n    var result: NapiValue = null;\n    if (napi_create_int64(env, @bitCast(if_cache_misses()), &result) != 0) return napiFail(env, \"ifcore: napi_create_int64 failed\");\n    return result;\n}\nfn cb_if_set_jit(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {\n    var argv: [1]NapiValue = @splat(null);\n    if (!napiArgs(env, info, &argv)) return napiFail(env, \"ifcore: bad arguments\");\n    var v0: i32 = 0;\n    if (!napiGetI32(env, argv[0], &v0)) return napiFail(env, \"ifcore: expected int32\");\n    if_set_jit(v0);\n    var result: NapiValue = null;\n    if (napi_get_undefined(env, &result) != 0) return napiFail(env, \"ifcore: napi_get_undefined failed\");\n    return result;\n}\nfn cb_if_get_jit(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {\n    _ = info;\n    const result = napiI32(env, if_get_jit());\n    return result;\n}\nfn cb_if_set_memory_limit_mb(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {\n    var argv: [1]NapiValue = @splat(null);\n    if (!napiArgs(env, info, &argv)) return napiFail(env, \"ifcore: bad arguments\");\n    var v0: u32 = 0;\n    if (!napiGetU32(env, argv[0], &v0)) return napiFail(env, \"ifcore: expected uint32\");\n    if_set_memory_limit_mb(v0);\n    var result: NapiValue = null;\n    if (napi_get_undefined(env, &result) != 0) return napiFail(env, \"ifcore: napi_get_undefined failed\");\n    return result;\n}\nfn cb_if_get_memory_limit_mb(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {\n    _ = info;\n    const result = napiU32(env, if_get_memory_limit_mb());\n    return result;\n}\nfn cb_if_set_cache_limit_mb(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {\n    var argv: [1]NapiValue = @splat(null);\n    if (!napiArgs(env, info, &argv)) return napiFail(env, \"ifcore: bad arguments\");\n    var v0: u32 = 0;\n    if (!napiGetU32(env, argv[0], &v0)) return napiFail(env, \"ifcore: expected uint32\");\n    if_set_cache_limit_mb(v0);\n    var result: NapiValue = null;\n    if (napi_get_undefined(env, &result) != 0) return napiFail(env, \"ifcore: napi_get_undefined failed\");\n    return result;\n}\nfn cb_if_get_cache_limit_mb(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {\n    _ = info;\n    const result = napiU32(env, if_get_cache_limit_mb());\n    return result;\n}\nfn cb_if_set_tor(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {\n    var argv: [1]NapiValue = @splat(null);\n    if (!napiArgs(env, info, &argv)) return napiFail(env, \"ifcore: bad arguments\");\n    var v0: i32 = 0;\n    if (!napiGetI32(env, argv[0], &v0)) return napiFail(env, \"ifcore: expected int32\");\n    if_set_tor(v0);\n    var result: NapiValue = null;\n    if (napi_get_undefined(env, &result) != 0) return napiFail(env, \"ifcore: napi_get_undefined failed\");\n    return result;\n}\nfn cb_if_get_tor(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {\n    _ = info;\n    const result = napiI32(env, if_get_tor());\n    return result;\n}\nfn cb_if_part_info_size(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {\n    _ = info;\n    const result = napiU32(env, if_part_info_size());\n    return result;\n}\nfn cb_template_answer(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {\n    _ = info;\n    const result = napiI32(env, if_template_answer());\n    return result;\n}\nfn cb_if_template_name(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {\n    _ = info;\n    const result = napiString(env, if_template_name());\n    return result;\n}\nfn cb_if_template_version(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {\n    _ = info;\n    const result = napiString(env, if_template_version());\n    return result;\n}\nfn cb_if_template_version_code(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {\n    _ = info;\n    const result = napiU32(env, if_template_version_code());\n    return result;\n}\nfn cb_if_template_info(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {\n    _ = info;\n    return napiInfo(env, if_template_info());\n}\nfn cb_if_template_capabilities(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {\n    _ = info;\n    const result = napiU32(env, if_template_capabilities());\n    return result;\n}\nfn cb_if_template_init(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {\n    _ = info;\n    const result = napiI32(env, if_template_init());\n    return result;\n}\nfn cb_if_template_deinit(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {\n    _ = info;\n    if_template_deinit();\n    var result: NapiValue = null;\n    if (napi_get_undefined(env, &result) != 0) return napiFail(env, \"ifcore: napi_get_undefined failed\");\n    return result;\n}\nfn cb_if_template_is_initialized(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {\n    _ = info;\n    const result = napiI32(env, if_template_is_initialized());\n    return result;\n}\nfn cb_if_template_init_count(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {\n    _ = info;\n    const result = napiU32(env, if_template_init_count());\n    return result;\n}\nfn cb_if_template_last_error(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {\n    _ = info;\n    const result = napiI32(env, if_template_last_error());\n    return result;\n}\nfn cb_if_template_set_jit(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {\n    var argv: [1]NapiValue = @splat(null);\n    if (!napiArgs(env, info, &argv)) return napiFail(env, \"ifcore: bad arguments\");\n    var v0: i32 = 0;\n    if (!napiGetI32(env, argv[0], &v0)) return napiFail(env, \"ifcore: expected int32\");\n    if_template_set_jit(v0);\n    var result: NapiValue = null;\n    if (napi_get_undefined(env, &result) != 0) return napiFail(env, \"ifcore: napi_get_undefined failed\");\n    return result;\n}\nfn cb_if_template_get_jit(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {\n    _ = info;\n    const result = napiI32(env, if_template_get_jit());\n    return result;\n}\nfn cb_if_template_set_memory_limit_mb(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {\n    var argv: [1]NapiValue = @splat(null);\n    if (!napiArgs(env, info, &argv)) return napiFail(env, \"ifcore: bad arguments\");\n    var v0: u32 = 0;\n    if (!napiGetU32(env, argv[0], &v0)) return napiFail(env, \"ifcore: expected uint32\");\n    if_template_set_memory_limit_mb(v0);\n    var result: NapiValue = null;\n    if (napi_get_undefined(env, &result) != 0) return napiFail(env, \"ifcore: napi_get_undefined failed\");\n    return result;\n}\nfn cb_if_template_get_memory_limit_mb(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {\n    _ = info;\n    const result = napiU32(env, if_template_get_memory_limit_mb());\n    return result;\n}\nfn cb_if_template_set_cache_limit_mb(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {\n    var argv: [1]NapiValue = @splat(null);\n    if (!napiArgs(env, info, &argv)) return napiFail(env, \"ifcore: bad arguments\");\n    var v0: u32 = 0;\n    if (!napiGetU32(env, argv[0], &v0)) return napiFail(env, \"ifcore: expected uint32\");\n    if_template_set_cache_limit_mb(v0);\n    var result: NapiValue = null;\n    if (napi_get_undefined(env, &result) != 0) return napiFail(env, \"ifcore: napi_get_undefined failed\");\n    return result;\n}\nfn cb_if_template_get_cache_limit_mb(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {\n    _ = info;\n    const result = napiU32(env, if_template_get_cache_limit_mb());\n    return result;\n}\nfn cb_if_template_set_tor(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {\n    var argv: [1]NapiValue = @splat(null);\n    if (!napiArgs(env, info, &argv)) return napiFail(env, \"ifcore: bad arguments\");\n    var v0: i32 = 0;\n    if (!napiGetI32(env, argv[0], &v0)) return napiFail(env, \"ifcore: expected int32\");\n    if_template_set_tor(v0);\n    var result: NapiValue = null;\n    if (napi_get_undefined(env, &result) != 0) return napiFail(env, \"ifcore: napi_get_undefined failed\");\n    return result;\n}\nfn cb_if_template_get_tor(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {\n    _ = info;\n    const result = napiI32(env, if_template_get_tor());\n    return result;\n}\nfn cb_if_template_eval(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {\n    var argv: [1]NapiValue = @splat(null);\n    if (!napiArgs(env, info, &argv)) return napiFail(env, \"ifcore: bad arguments\");\n    const s0 = napiGetString(env, argv[0]) orelse return napiFail(env, \"ifcore: expected string\");\n    const result = napiI32(env, if_template_eval(s0));\n    free(s0);\n    return result;\n}\nfn cb_if_template_eval_into(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {\n    var argv: [2]NapiValue = @splat(null);\n    if (!napiArgs(env, info, &argv)) return napiFail(env, \"ifcore: bad arguments\");\n    const s0 = napiGetString(env, argv[0]) orelse return napiFail(env, \"ifcore: expected string\");\n    var out_len: u32 = 0;\n    if (!napiGetU32(env, argv[1], &out_len) or out_len > 1048576) {\n        free(s0);\n        return napiFail(env, \"ifcore: bad length\");\n    }\n    const out_buf = malloc(@as(usize, out_len) + 1) orelse {\n        free(s0);\n        return napiFail(env, \"ifcore: out of memory\");\n    };\n    out_buf[0] = 0;\n    const code = if_template_eval_into(s0, out_buf, out_len);\n    free(s0);\n    var object: NapiValue = null;\n    if (napi_create_object(env, &object) != 0) {\n        free(out_buf);\n        return napiFail(env, \"ifcore: napi_create_object failed\");\n    }\n    const code_value = napiI32(env, code);\n    if (code_value == null or\n        napi_set_named_property(env, object, \"code\", code_value) != 0)\n    {\n        free(out_buf);\n        return null;\n    }\n    const text: [*:0]const u8 = @ptrCast(out_buf);\n    const text_value = napiString(env, text);\n    if (text_value == null or\n        napi_set_named_property(env, object, \"text\", text_value) != 0)\n    {\n        free(out_buf);\n        return null;\n    }\n    free(out_buf);\n    return object;\n}\nfn cb_if_template_render(env: NapiEnv, info: NapiCallbackInfo) callconv(.c) NapiValue {\n    var argv: [3]NapiValue = @splat(null);\n    if (!napiArgs(env, info, &argv)) return napiFail(env, \"ifcore: bad arguments\");\n    const s0 = napiGetString(env, argv[0]) orelse return napiFail(env, \"ifcore: expected string\");\n    var v1: u32 = 0;\n    if (!napiGetU32(env, argv[1], &v1)) {\n        free(s0);\n        return napiFail(env, \"ifcore: expected uint32\");\n    }\n    var v2: u32 = 0;\n    if (!napiGetU32(env, argv[2], &v2)) {\n        free(s0);\n        return napiFail(env, \"ifcore: expected uint32\");\n    }\n    const result = napiI32(env, if_template_render(s0, v1, v2));\n    free(s0);\n    return result;\n}\nfn register(env: NapiEnv, exports: NapiValue, name: [*:0]const u8, cb: NapiCallback) bool {\n    var func: NapiValue = null;\n    if (napi_create_function(env, name, ~@as(usize, 0), cb, null, &func) != 0) {\n        _ = napi_throw_error(env, null, \"ifcore: napi_create_function failed\");\n        return false;\n    }\n    if (napi_set_named_property(env, exports, name, func) != 0) {\n        _ = napi_throw_error(env, null, \"ifcore: napi_set_named_property failed\");\n        return false;\n    }\n    return true;\n}\nexport fn napi_register_module_v1(env: NapiEnv, exports: NapiValue) callconv(.c) NapiValue {\n    if (!register(env, exports, \"illcaVersion\", &cb_illca_version)) return null;\n    if (!register(env, exports, \"illcaInfo\", &cb_illca_info)) return null;\n    if (!register(env, exports, \"finVersion\", &cb_fin_version)) return null;\n    if (!register(env, exports, \"finInfo\", &cb_fin_info)) return null;\n    if (!register(env, exports, \"ifVersion\", &cb_if_version)) return null;\n    if (!register(env, exports, \"versionString\", &cb_if_version_string)) return null;\n    if (!register(env, exports, \"errorString\", &cb_if_error_string)) return null;\n    if (!register(env, exports, \"init\", &cb_if_init)) return null;\n    if (!register(env, exports, \"deinit\", &cb_if_deinit)) return null;\n    if (!register(env, exports, \"isInitialized\", &cb_if_is_initialized)) return null;\n    if (!register(env, exports, \"partCount\", &cb_if_part_count)) return null;\n    if (!register(env, exports, \"partName\", &cb_if_part_name)) return null;\n    if (!register(env, exports, \"selectParts\", &cb_if_select_parts)) return null;\n    if (!register(env, exports, \"selectedParts\", &cb_if_selected_parts)) return null;\n    if (!register(env, exports, \"templateRegister\", &cb_if_template_register)) return null;\n    if (!register(env, exports, \"registeredPartCount\", &cb_if_registered_part_count)) return null;\n    if (!register(env, exports, \"cacheRecord\", &cb_if_cache_record)) return null;\n    if (!register(env, exports, \"cacheHits\", &cb_if_cache_hits)) return null;\n    if (!register(env, exports, \"cacheMisses\", &cb_if_cache_misses)) return null;\n    if (!register(env, exports, \"setJit\", &cb_if_set_jit)) return null;\n    if (!register(env, exports, \"getJit\", &cb_if_get_jit)) return null;\n    if (!register(env, exports, \"setMemoryLimitMb\", &cb_if_set_memory_limit_mb)) return null;\n    if (!register(env, exports, \"getMemoryLimitMb\", &cb_if_get_memory_limit_mb)) return null;\n    if (!register(env, exports, \"setCacheLimitMb\", &cb_if_set_cache_limit_mb)) return null;\n    if (!register(env, exports, \"getCacheLimitMb\", &cb_if_get_cache_limit_mb)) return null;\n    if (!register(env, exports, \"setTor\", &cb_if_set_tor)) return null;\n    if (!register(env, exports, \"getTor\", &cb_if_get_tor)) return null;\n    if (!register(env, exports, \"partInfoSize\", &cb_if_part_info_size)) return null;\n    if (!register(env, exports, \"templateAnswer\", &cb_template_answer)) return null;\n    if (!register(env, exports, \"templateName\", &cb_if_template_name)) return null;\n    if (!register(env, exports, \"templateVersion\", &cb_if_template_version)) return null;\n    if (!register(env, exports, \"templateVersionCode\", &cb_if_template_version_code)) return null;\n    if (!register(env, exports, \"templateInfo\", &cb_if_template_info)) return null;\n    if (!register(env, exports, \"templateCapabilities\", &cb_if_template_capabilities)) return null;\n    if (!register(env, exports, \"templateInit\", &cb_if_template_init)) return null;\n    if (!register(env, exports, \"templateDeinit\", &cb_if_template_deinit)) return null;\n    if (!register(env, exports, \"templateIsInitialized\", &cb_if_template_is_initialized)) return null;\n    if (!register(env, exports, \"templateInitCount\", &cb_if_template_init_count)) return null;\n    if (!register(env, exports, \"templateLastError\", &cb_if_template_last_error)) return null;\n    if (!register(env, exports, \"templateSetJit\", &cb_if_template_set_jit)) return null;\n    if (!register(env, exports, \"templateGetJit\", &cb_if_template_get_jit)) return null;\n    if (!register(env, exports, \"templateSetMemoryLimitMb\", &cb_if_template_set_memory_limit_mb)) return null;\n    if (!register(env, exports, \"templateGetMemoryLimitMb\", &cb_if_template_get_memory_limit_mb)) return null;\n    if (!register(env, exports, \"templateSetCacheLimitMb\", &cb_if_template_set_cache_limit_mb)) return null;\n    if (!register(env, exports, \"templateGetCacheLimitMb\", &cb_if_template_get_cache_limit_mb)) return null;\n    if (!register(env, exports, \"templateSetTor\", &cb_if_template_set_tor)) return null;\n    if (!register(env, exports, \"templateGetTor\", &cb_if_template_get_tor)) return null;\n    if (!register(env, exports, \"templateEval\", &cb_if_template_eval)) return null;\n    if (!register(env, exports, \"templateEvalInto\", &cb_if_template_eval_into)) return null;\n    if (!register(env, exports, \"templateRender\", &cb_if_template_render)) return null;\n    return exports;\n}\n" },
        .{ "ifcore_ocaml_stub.zig", "// OCaml C-stub glue for ifcore.ml, all 50 ABI functions.\n// Built by `ifcm bindings` into dist/ifcore_ocaml_stub.o; link\n// it with dist/libifcore.a. OCaml ints are tagged (value<<1)|1;\n// u32 values out of OCaml int range return the tagged sentinel\n// -1 instead of wrapping. Strings are copied with\n// caml_copy_string; PartInfo returns (size, name, version) as a\n// tuple built under a registered GC root; u64 returns int64.\n// ifcm: provides=ifcore_ocaml_stub\nconst PartInfo = extern struct { size: u32, name: ?[*:0]const u8, version: u32 };\ncomptime {\n    // Mirror of abi.PartInfo: fail the build if this copy drifts\n    // from the library layout instead of reading shifted fields.\n    if (@offsetOf(PartInfo, \"size\") != 0 or\n        @offsetOf(PartInfo, \"name\") != @alignOf(?[*:0]const u8) or\n        @offsetOf(PartInfo, \"version\") !=\n            @offsetOf(PartInfo, \"name\") + @sizeOf(?[*:0]const u8))\n        @compileError(\"PartInfo layout drift from abi.PartInfo\");\n}\nextern fn illca_version() u32;\nextern fn illca_info() PartInfo;\nextern fn fin_version() u32;\nextern fn fin_info() PartInfo;\nextern fn if_version() u32;\nextern fn if_version_string() ?[*:0]const u8;\nextern fn if_error_string(c_int) ?[*:0]const u8;\nextern fn if_init() c_int;\nextern fn if_deinit() void;\nextern fn if_is_initialized() c_int;\nextern fn if_part_count() u32;\nextern fn if_part_name(u32) ?[*:0]const u8;\nextern fn if_select_parts(u32) u32;\nextern fn if_selected_parts() u32;\nextern fn if_template_register(?[*:0]const u8) c_int;\nextern fn if_registered_part_count() u32;\nextern fn if_cache_record(c_int) void;\nextern fn if_cache_hits() u64;\nextern fn if_cache_misses() u64;\nextern fn if_set_jit(c_int) void;\nextern fn if_get_jit() c_int;\nextern fn if_set_memory_limit_mb(u32) void;\nextern fn if_get_memory_limit_mb() u32;\nextern fn if_set_cache_limit_mb(u32) void;\nextern fn if_get_cache_limit_mb() u32;\nextern fn if_set_tor(c_int) void;\nextern fn if_get_tor() c_int;\nextern fn if_part_info_size() u32;\nextern fn if_template_answer() c_int;\nextern fn if_template_name() ?[*:0]const u8;\nextern fn if_template_version() ?[*:0]const u8;\nextern fn if_template_version_code() u32;\nextern fn if_template_info() PartInfo;\nextern fn if_template_capabilities() u32;\nextern fn if_template_init() c_int;\nextern fn if_template_deinit() void;\nextern fn if_template_is_initialized() c_int;\nextern fn if_template_init_count() u32;\nextern fn if_template_last_error() c_int;\nextern fn if_template_set_jit(c_int) void;\nextern fn if_template_get_jit() c_int;\nextern fn if_template_set_memory_limit_mb(u32) void;\nextern fn if_template_get_memory_limit_mb() u32;\nextern fn if_template_set_cache_limit_mb(u32) void;\nextern fn if_template_get_cache_limit_mb() u32;\nextern fn if_template_set_tor(c_int) void;\nextern fn if_template_get_tor() c_int;\nextern fn if_template_eval(?[*:0]const u8) c_int;\nextern fn if_template_eval_into(?[*:0]const u8, ?[*]u8, usize) c_int;\nextern fn if_template_render(?[*:0]const u8, u32, u32) c_int;\nconst Value = isize;\nextern \"c\" fn caml_copy_string(text: [*:0]const u8) Value;\nextern \"c\" fn caml_copy_int64(value: i64) Value;\nextern \"c\" fn caml_alloc_tuple(size: usize) Value;\nextern \"c\" fn caml_modify(field: *Value, value: Value) void;\nextern \"c\" fn caml_register_global_root(root: *Value) void;\nextern \"c\" fn caml_remove_global_root(root: *Value) void;\nextern \"c\" fn caml_string_length(value: Value) usize;\nfn valInt(value: isize) Value {\n    return (value << 1) | 1;\n}\nfn intVal(value: Value) isize {\n    return value >> 1;\n}\n// OCaml ints are 63-bit: clamping negatives to 0 made\n// part_name(-1) answer part 0, and @intCast of a value above\n// u32 range truncated (or panicked) instead of refusing.\nfn u32Val(value: Value) ?u32 {\n    const v = intVal(value);\n    if (v < 0 or v > 4294967295) return null;\n    return @intCast(v);\n}\nfn i32Val(value: Value) ?c_int {\n    const v = intVal(value);\n    if (v < -2147483648 or v > 2147483647) return null;\n    return @intCast(v);\n}\nfn valU32(value: u32) Value {\n    const max: i64 = (@as(i64, 1) << (@bitSizeOf(isize) - 2)) - 1;\n    if (@as(i64, value) > max) return valInt(-1);\n    return valInt(@intCast(value));\n}\nfn valString(text: ?[*:0]const u8) Value {\n    return caml_copy_string(text orelse \"\");\n}\nfn valInfo(info: PartInfo) Value {\n    var name = valString(info.name);\n    caml_register_global_root(&name);\n    const tuple = caml_alloc_tuple(3);\n    const fields: [*]Value = @ptrFromInt(@as(usize, @bitCast(tuple)));\n    caml_modify(&fields[0], valU32(info.size));\n    caml_modify(&fields[1], name);\n    caml_modify(&fields[2], valU32(info.version));\n    caml_remove_global_root(&name);\n    return tuple;\n}\nfn stringVal(value: Value) [*:0]const u8 {\n    return @ptrFromInt(@as(usize, @bitCast(value)));\n}\n// An OCaml string may contain embedded NUL bytes; passing it as a\n// C string would silently truncate the script/name at the NUL.\n// Refuse instead of evaluating a prefix the caller never wrote.\nfn stringValChecked(value: Value) ?[*:0]const u8 {\n    const len = caml_string_length(value);\n    const ptr: [*]const u8 = @ptrFromInt(@as(usize, @bitCast(value)));\n    for (ptr[0..len]) |ch| if (ch == 0) return null;\n    return @ptrCast(ptr);\n}\nexport fn caml_ifcore_illca_version(unit: Value) callconv(.c) Value {\n    _ = unit;\n    return valU32(illca_version());\n}\nexport fn caml_ifcore_illca_info(unit: Value) callconv(.c) Value {\n    _ = unit;\n    return valInfo(illca_info());\n}\nexport fn caml_ifcore_fin_version(unit: Value) callconv(.c) Value {\n    _ = unit;\n    return valU32(fin_version());\n}\nexport fn caml_ifcore_fin_info(unit: Value) callconv(.c) Value {\n    _ = unit;\n    return valInfo(fin_info());\n}\nexport fn caml_ifcore_if_version(unit: Value) callconv(.c) Value {\n    _ = unit;\n    return valU32(if_version());\n}\nexport fn caml_ifcore_if_version_string(unit: Value) callconv(.c) Value {\n    _ = unit;\n    return valString(if_version_string());\n}\nexport fn caml_ifcore_if_error_string(a0: Value) callconv(.c) Value {\n    const v = i32Val(a0) orelse return valString(null);\n    return valString(if_error_string(v));\n}\nexport fn caml_ifcore_if_init(unit: Value) callconv(.c) Value {\n    _ = unit;\n    return valInt(if_init());\n}\nexport fn caml_ifcore_if_deinit(unit: Value) callconv(.c) Value {\n    _ = unit;\n    if_deinit();\n    return valInt(0);\n}\nexport fn caml_ifcore_if_is_initialized(unit: Value) callconv(.c) Value {\n    _ = unit;\n    return valInt(if_is_initialized());\n}\nexport fn caml_ifcore_if_part_count(unit: Value) callconv(.c) Value {\n    _ = unit;\n    return valU32(if_part_count());\n}\nexport fn caml_ifcore_if_part_name(a0: Value) callconv(.c) Value {\n    const v = u32Val(a0) orelse return valString(null);\n    return valString(if_part_name(v));\n}\nexport fn caml_ifcore_if_select_parts(a0: Value) callconv(.c) Value {\n    const v = u32Val(a0) orelse return valInt(-1);\n    return valU32(if_select_parts(v));\n}\nexport fn caml_ifcore_if_selected_parts(unit: Value) callconv(.c) Value {\n    _ = unit;\n    return valU32(if_selected_parts());\n}\nexport fn caml_ifcore_if_template_register(a0: Value) callconv(.c) Value {\n    const s = stringValChecked(a0) orelse return valInt(-1);\n    return valInt(if_template_register(s));\n}\nexport fn caml_ifcore_if_registered_part_count(unit: Value) callconv(.c) Value {\n    _ = unit;\n    return valU32(if_registered_part_count());\n}\nexport fn caml_ifcore_if_cache_record(a0: Value) callconv(.c) Value {\n    const v = i32Val(a0) orelse return valInt(-1);\n    if_cache_record(v);\n    return valInt(0);\n}\nexport fn caml_ifcore_if_cache_hits(unit: Value) callconv(.c) Value {\n    _ = unit;\n    return caml_copy_int64(@bitCast(if_cache_hits()));\n}\nexport fn caml_ifcore_if_cache_misses(unit: Value) callconv(.c) Value {\n    _ = unit;\n    return caml_copy_int64(@bitCast(if_cache_misses()));\n}\nexport fn caml_ifcore_if_set_jit(a0: Value) callconv(.c) Value {\n    const v = i32Val(a0) orelse return valInt(-1);\n    if_set_jit(v);\n    return valInt(0);\n}\nexport fn caml_ifcore_if_get_jit(unit: Value) callconv(.c) Value {\n    _ = unit;\n    return valInt(if_get_jit());\n}\nexport fn caml_ifcore_if_set_memory_limit_mb(a0: Value) callconv(.c) Value {\n    const v = u32Val(a0) orelse return valInt(-1);\n    if_set_memory_limit_mb(v);\n    return valInt(0);\n}\nexport fn caml_ifcore_if_get_memory_limit_mb(unit: Value) callconv(.c) Value {\n    _ = unit;\n    return valU32(if_get_memory_limit_mb());\n}\nexport fn caml_ifcore_if_set_cache_limit_mb(a0: Value) callconv(.c) Value {\n    const v = u32Val(a0) orelse return valInt(-1);\n    if_set_cache_limit_mb(v);\n    return valInt(0);\n}\nexport fn caml_ifcore_if_get_cache_limit_mb(unit: Value) callconv(.c) Value {\n    _ = unit;\n    return valU32(if_get_cache_limit_mb());\n}\nexport fn caml_ifcore_if_set_tor(a0: Value) callconv(.c) Value {\n    const v = i32Val(a0) orelse return valInt(-1);\n    if_set_tor(v);\n    return valInt(0);\n}\nexport fn caml_ifcore_if_get_tor(unit: Value) callconv(.c) Value {\n    _ = unit;\n    return valInt(if_get_tor());\n}\nexport fn caml_ifcore_if_part_info_size(unit: Value) callconv(.c) Value {\n    _ = unit;\n    return valU32(if_part_info_size());\n}\nexport fn caml_ifcore_template_answer(unit: Value) callconv(.c) Value {\n    _ = unit;\n    return valInt(if_template_answer());\n}\nexport fn caml_ifcore_if_template_name(unit: Value) callconv(.c) Value {\n    _ = unit;\n    return valString(if_template_name());\n}\nexport fn caml_ifcore_if_template_version(unit: Value) callconv(.c) Value {\n    _ = unit;\n    return valString(if_template_version());\n}\nexport fn caml_ifcore_if_template_version_code(unit: Value) callconv(.c) Value {\n    _ = unit;\n    return valU32(if_template_version_code());\n}\nexport fn caml_ifcore_if_template_info(unit: Value) callconv(.c) Value {\n    _ = unit;\n    return valInfo(if_template_info());\n}\nexport fn caml_ifcore_if_template_capabilities(unit: Value) callconv(.c) Value {\n    _ = unit;\n    return valU32(if_template_capabilities());\n}\nexport fn caml_ifcore_if_template_init(unit: Value) callconv(.c) Value {\n    _ = unit;\n    return valInt(if_template_init());\n}\nexport fn caml_ifcore_if_template_deinit(unit: Value) callconv(.c) Value {\n    _ = unit;\n    if_template_deinit();\n    return valInt(0);\n}\nexport fn caml_ifcore_if_template_is_initialized(unit: Value) callconv(.c) Value {\n    _ = unit;\n    return valInt(if_template_is_initialized());\n}\nexport fn caml_ifcore_if_template_init_count(unit: Value) callconv(.c) Value {\n    _ = unit;\n    return valU32(if_template_init_count());\n}\nexport fn caml_ifcore_if_template_last_error(unit: Value) callconv(.c) Value {\n    _ = unit;\n    return valInt(if_template_last_error());\n}\nexport fn caml_ifcore_if_template_set_jit(a0: Value) callconv(.c) Value {\n    const v = i32Val(a0) orelse return valInt(-1);\n    if_template_set_jit(v);\n    return valInt(0);\n}\nexport fn caml_ifcore_if_template_get_jit(unit: Value) callconv(.c) Value {\n    _ = unit;\n    return valInt(if_template_get_jit());\n}\nexport fn caml_ifcore_if_template_set_memory_limit_mb(a0: Value) callconv(.c) Value {\n    const v = u32Val(a0) orelse return valInt(-1);\n    if_template_set_memory_limit_mb(v);\n    return valInt(0);\n}\nexport fn caml_ifcore_if_template_get_memory_limit_mb(unit: Value) callconv(.c) Value {\n    _ = unit;\n    return valU32(if_template_get_memory_limit_mb());\n}\nexport fn caml_ifcore_if_template_set_cache_limit_mb(a0: Value) callconv(.c) Value {\n    const v = u32Val(a0) orelse return valInt(-1);\n    if_template_set_cache_limit_mb(v);\n    return valInt(0);\n}\nexport fn caml_ifcore_if_template_get_cache_limit_mb(unit: Value) callconv(.c) Value {\n    _ = unit;\n    return valU32(if_template_get_cache_limit_mb());\n}\nexport fn caml_ifcore_if_template_set_tor(a0: Value) callconv(.c) Value {\n    const v = i32Val(a0) orelse return valInt(-1);\n    if_template_set_tor(v);\n    return valInt(0);\n}\nexport fn caml_ifcore_if_template_get_tor(unit: Value) callconv(.c) Value {\n    _ = unit;\n    return valInt(if_template_get_tor());\n}\nexport fn caml_ifcore_if_template_eval(a0: Value) callconv(.c) Value {\n    const s = stringValChecked(a0) orelse return valInt(-1);\n    return valInt(if_template_eval(s));\n}\nexport fn caml_ifcore_if_template_eval_into(a0: Value, a1: Value) callconv(.c) Value {\n    const s = stringValChecked(a0) orelse return valInt(-1);\n    return valInt(if_template_eval_into(s, @ptrCast(@as([*]u8, @ptrFromInt(@as(usize, @bitCast(a1))))), caml_string_length(a1)));\n}\nexport fn caml_ifcore_if_template_render(a0: Value, a1: Value, a2: Value) callconv(.c) Value {\n    const s = stringValChecked(a0) orelse return valInt(-1);\n    const w = u32Val(a1) orelse return valInt(-1);\n    const h = u32Val(a2) orelse return valInt(-1);\n    return valInt(if_template_render(s, w, h));\n}\n" },
        .{ "ifcore_jni_root.zig", "// Shared-library root: core + ifcore_jni glue in one library.\n// Built by `ifcm bindings`; named-module imports keep this\n// working when bindings are generated into a custom --out dir.\n// ifcm: provides=ifcore_jni_root requires=libroot,ifcore_jni\ncomptime {\n    _ = @import(\"libroot\");\n    _ = @import(\"ifcore_jni\");\n}\n" },
        .{ "ifcore_nif_root.zig", "// Shared-library root: core + ifcore_nif glue in one library.\n// Built by `ifcm bindings`; named-module imports keep this\n// working when bindings are generated into a custom --out dir.\n// ifcm: provides=ifcore_nif_root requires=libroot,ifcore_nif\ncomptime {\n    _ = @import(\"libroot\");\n    _ = @import(\"ifcore_nif\");\n}\n" },
        .{ "ifcore_nif_elixir_root.zig", "// Shared-library root: core + ifcore_nif_elixir glue in one library.\n// Built by `ifcm bindings`; named-module imports keep this\n// working when bindings are generated into a custom --out dir.\n// ifcm: provides=ifcore_nif_elixir_root requires=libroot,ifcore_nif_elixir\ncomptime {\n    _ = @import(\"libroot\");\n    _ = @import(\"ifcore_nif_elixir\");\n}\n" },
        .{ "ifcore_napi_root.zig", "// Shared-library root: core + ifcore_napi glue in one library.\n// Built by `ifcm bindings`; named-module imports keep this\n// working when bindings are generated into a custom --out dir.\n// ifcm: provides=ifcore_napi_root requires=libroot,ifcore_napi\ncomptime {\n    _ = @import(\"libroot\");\n    _ = @import(\"ifcore_napi\");\n}\n" },
        .{ "module.modulemap", "// Swift/clang module for the iF C ABI. Compile IFCore.swift with\n// this directory on the module search path and dist/ on the\n// library search path, e.g.:\n//   swiftc -I iF/bindings -L dist -lifcore IFCore.swift main.swift\nmodule CIfCore {\n    header \"ifcore.h\"\n    link \"ifcore\"\n    export *\n}\n" },
        .{ "ifcore_r.zig", "// R .Call glue, all 50 ABI functions. Built by\n// `ifcm bindings` into dist/libifcore_r.so together with the\n// core (see ifcore_r_root.zig). R provides the Rf_* symbols at\n// load time; this file must only be loaded by R (dyn.load).\n// SEXP is opaque: values are created only through Rf_* calls.\n// u64 returns a double (exact below 2^53); void returns 0;\n// PartInfo returns list(size, name, version) with names.\n// The DLL name R derives from libifcore_r.so is \"ifcore_r\",\n// hence R_init_ifcore_r and PACKAGE=\"ifcore_r\" in ifcore.R.\n// ifcm: provides=ifcore_r\nconst PartInfo = extern struct { size: u32, name: ?[*:0]const u8, version: u32 };\ncomptime {\n    // Mirror of abi.PartInfo: fail the build if this copy drifts\n    // from the library layout instead of reading shifted fields.\n    if (@offsetOf(PartInfo, \"size\") != 0 or\n        @offsetOf(PartInfo, \"name\") != @alignOf(?[*:0]const u8) or\n        @offsetOf(PartInfo, \"version\") !=\n            @offsetOf(PartInfo, \"name\") + @sizeOf(?[*:0]const u8))\n        @compileError(\"PartInfo layout drift from abi.PartInfo\");\n}\nextern fn illca_version() u32;\nextern fn illca_info() PartInfo;\nextern fn fin_version() u32;\nextern fn fin_info() PartInfo;\nextern fn if_version() u32;\nextern fn if_version_string() ?[*:0]const u8;\nextern fn if_error_string(c_int) ?[*:0]const u8;\nextern fn if_init() c_int;\nextern fn if_deinit() void;\nextern fn if_is_initialized() c_int;\nextern fn if_part_count() u32;\nextern fn if_part_name(u32) ?[*:0]const u8;\nextern fn if_select_parts(u32) u32;\nextern fn if_selected_parts() u32;\nextern fn if_template_register(?[*:0]const u8) c_int;\nextern fn if_registered_part_count() u32;\nextern fn if_cache_record(c_int) void;\nextern fn if_cache_hits() u64;\nextern fn if_cache_misses() u64;\nextern fn if_set_jit(c_int) void;\nextern fn if_get_jit() c_int;\nextern fn if_set_memory_limit_mb(u32) void;\nextern fn if_get_memory_limit_mb() u32;\nextern fn if_set_cache_limit_mb(u32) void;\nextern fn if_get_cache_limit_mb() u32;\nextern fn if_set_tor(c_int) void;\nextern fn if_get_tor() c_int;\nextern fn if_part_info_size() u32;\nextern fn if_template_answer() c_int;\nextern fn if_template_name() ?[*:0]const u8;\nextern fn if_template_version() ?[*:0]const u8;\nextern fn if_template_version_code() u32;\nextern fn if_template_info() PartInfo;\nextern fn if_template_capabilities() u32;\nextern fn if_template_init() c_int;\nextern fn if_template_deinit() void;\nextern fn if_template_is_initialized() c_int;\nextern fn if_template_init_count() u32;\nextern fn if_template_last_error() c_int;\nextern fn if_template_set_jit(c_int) void;\nextern fn if_template_get_jit() c_int;\nextern fn if_template_set_memory_limit_mb(u32) void;\nextern fn if_template_get_memory_limit_mb() u32;\nextern fn if_template_set_cache_limit_mb(u32) void;\nextern fn if_template_get_cache_limit_mb() u32;\nextern fn if_template_set_tor(c_int) void;\nextern fn if_template_get_tor() c_int;\nextern fn if_template_eval(?[*:0]const u8) c_int;\nextern fn if_template_eval_into(?[*:0]const u8, ?[*]u8, usize) c_int;\nextern fn if_template_render(?[*:0]const u8, u32, u32) c_int;\nconst SEXP = ?*anyopaque;\nextern \"c\" fn Rf_ScalarInteger(value: c_int) SEXP;\nextern \"c\" fn Rf_ScalarReal(value: f64) SEXP;\nextern \"c\" fn Rf_mkChar(text: [*:0]const u8) SEXP;\nextern \"c\" fn Rf_ScalarString(value: SEXP) SEXP;\nextern \"c\" fn Rf_asInteger(value: SEXP) c_int;\nextern \"c\" fn Rf_asReal(value: SEXP) f64;\nextern \"c\" fn Rf_asChar(value: SEXP) SEXP;\nextern \"c\" fn Rf_isInteger(value: SEXP) c_int;\nextern \"c\" fn Rf_isReal(value: SEXP) c_int;\nextern \"c\" fn Rf_isString(value: SEXP) c_int;\nextern \"c\" fn Rf_xlength(value: SEXP) isize;\nextern \"c\" fn SET_STRING_ELT(x: SEXP, i: isize, v: SEXP) void;\nextern \"c\" var R_NaString: SEXP;\nextern \"c\" fn R_CHAR(value: SEXP) [*:0]const u8;\nextern \"c\" fn Rf_allocVector(kind: c_int, length: isize) SEXP;\nextern \"c\" fn SET_VECTOR_ELT(x: SEXP, i: isize, v: SEXP) SEXP;\nextern \"c\" fn Rf_install(name: [*:0]const u8) SEXP;\nextern \"c\" fn Rf_setAttrib(x: SEXP, name: SEXP, value: SEXP) SEXP;\nextern \"c\" fn R_registerRoutines(info: ?*anyopaque, c_routines: ?*const anyopaque, call_routines: ?*const CallMethodDef, fortran_routines: ?*const anyopaque, external_routines: ?*const anyopaque) void;\nextern \"c\" fn R_useDynamicSymbols(info: ?*anyopaque, value: c_int) c_int;\nfn rString(text: ?[*:0]const u8) SEXP {\n    // NULL is NA_character_, not the empty string: part_name\n    // out of range must not answer \"\" as if a part were so named.\n    const s = text orelse return Rf_ScalarString(R_NaString);\n    return Rf_ScalarString(Rf_mkChar(s));\n}\nfn rInfo(info: PartInfo) SEXP {\n    const list = Rf_allocVector(19, 3); // VECSXP\n    _ = SET_VECTOR_ELT(list, 0, Rf_ScalarInteger(@bitCast(info.size)));\n    _ = SET_VECTOR_ELT(list, 1, rString(info.name));\n    _ = SET_VECTOR_ELT(list, 2, Rf_ScalarInteger(@bitCast(info.version)));\n    const names = Rf_allocVector(16, 3); // STRSXP\n    // names is a STRSXP: SET_VECTOR_ELT is for lists and R\n    // rejects it here; SET_STRING_ELT is the string setter.\n    SET_STRING_ELT(names, 0, Rf_mkChar(\"size\"));\n    SET_STRING_ELT(names, 1, Rf_mkChar(\"name\"));\n    SET_STRING_ELT(names, 2, Rf_mkChar(\"version\"));\n    _ = Rf_setAttrib(list, Rf_install(\"names\"), names);\n    return list;\n}\nfn rGetString(value: SEXP) ?[*:0]const u8 {\n    // Rf_asChar stringifies numbers and takes a vector's first\n    // element without a word; require one actual string.\n    if (Rf_isString(value) == 0 or Rf_xlength(value) != 1)\n        return null;\n    // NA_character_ coerces to the CHARSXP whose text is \"NA\";\n    // without this check eval/register would run on the literal\n    // string \"NA\" the caller never wrote.\n    const chars = Rf_asChar(value);\n    if (chars == R_NaString) return null;\n    return R_CHAR(chars);\n}\n// Rf_asInteger reports NA (and un-coercible input) as INT_MIN;\n// bit-casting that into a u32 limit/mask silently applied the\n// largest value. Refuse NA, and refuse negatives for u32 slots.\nfn rGetInt(value: SEXP) ?c_int {\n    // Rf_asInteger parses \"5\", maps TRUE to 1 and takes a\n    // vector's first element; require one actual number.\n    if ((Rf_isInteger(value) == 0 and Rf_isReal(value) == 0) or\n        Rf_xlength(value) != 1) return null;\n    const v = Rf_asInteger(value);\n    if (v == -2147483647 - 1) return null;\n    // Rf_asInteger truncates doubles (1.9 -> 1): a fractional\n    // value is not the integer the caller wrote, so refuse when\n    // the real view disagrees with the integer view.\n    if (Rf_asReal(value) != @as(f64, @floatFromInt(v))) return null;\n    return v;\n}\nfn rGetU32(value: SEXP) ?u32 {\n    const v = rGetInt(value) orelse return null;\n    if (v < 0) return null;\n    return @intCast(v);\n}\nfn r_illca_version() callconv(.c) SEXP {\n    return Rf_ScalarInteger(@bitCast(illca_version()));\n}\nfn r_illca_info() callconv(.c) SEXP {\n    return rInfo(illca_info());\n}\nfn r_fin_version() callconv(.c) SEXP {\n    return Rf_ScalarInteger(@bitCast(fin_version()));\n}\nfn r_fin_info() callconv(.c) SEXP {\n    return rInfo(fin_info());\n}\nfn r_if_version() callconv(.c) SEXP {\n    return Rf_ScalarInteger(@bitCast(if_version()));\n}\nfn r_if_version_string() callconv(.c) SEXP {\n    return rString(if_version_string());\n}\nfn r_if_error_string(a0: SEXP) callconv(.c) SEXP {\n    const v = rGetInt(a0) orelse return rString(null);\n    return rString(if_error_string(v));\n}\nfn r_if_init() callconv(.c) SEXP {\n    return Rf_ScalarInteger(if_init());\n}\nfn r_if_deinit() callconv(.c) SEXP {\n    if_deinit();\n    return Rf_ScalarInteger(0);\n}\nfn r_if_is_initialized() callconv(.c) SEXP {\n    return Rf_ScalarInteger(if_is_initialized());\n}\nfn r_if_part_count() callconv(.c) SEXP {\n    return Rf_ScalarInteger(@bitCast(if_part_count()));\n}\nfn r_if_part_name(a0: SEXP) callconv(.c) SEXP {\n    const v = rGetU32(a0) orelse return rString(null);\n    return rString(if_part_name(v));\n}\nfn r_if_select_parts(a0: SEXP) callconv(.c) SEXP {\n    const v = rGetU32(a0) orelse return Rf_ScalarInteger(-1);\n    return Rf_ScalarInteger(@bitCast(if_select_parts(v)));\n}\nfn r_if_selected_parts() callconv(.c) SEXP {\n    return Rf_ScalarInteger(@bitCast(if_selected_parts()));\n}\nfn r_if_template_register(a0: SEXP) callconv(.c) SEXP {\n    const s = rGetString(a0) orelse return Rf_ScalarInteger(-1);\n    return Rf_ScalarInteger(if_template_register(s));\n}\nfn r_if_registered_part_count() callconv(.c) SEXP {\n    return Rf_ScalarInteger(@bitCast(if_registered_part_count()));\n}\nfn r_if_cache_record(a0: SEXP) callconv(.c) SEXP {\n    const v = rGetInt(a0) orelse return Rf_ScalarInteger(-1);\n    if_cache_record(v);\n    return Rf_ScalarInteger(0);\n}\nfn r_if_cache_hits() callconv(.c) SEXP {\n    return Rf_ScalarReal(@floatFromInt(if_cache_hits()));\n}\nfn r_if_cache_misses() callconv(.c) SEXP {\n    return Rf_ScalarReal(@floatFromInt(if_cache_misses()));\n}\nfn r_if_set_jit(a0: SEXP) callconv(.c) SEXP {\n    const v = rGetInt(a0) orelse return Rf_ScalarInteger(-1);\n    if_set_jit(v);\n    return Rf_ScalarInteger(0);\n}\nfn r_if_get_jit() callconv(.c) SEXP {\n    return Rf_ScalarInteger(if_get_jit());\n}\nfn r_if_set_memory_limit_mb(a0: SEXP) callconv(.c) SEXP {\n    const v = rGetU32(a0) orelse return Rf_ScalarInteger(-1);\n    if_set_memory_limit_mb(v);\n    return Rf_ScalarInteger(0);\n}\nfn r_if_get_memory_limit_mb() callconv(.c) SEXP {\n    return Rf_ScalarInteger(@bitCast(if_get_memory_limit_mb()));\n}\nfn r_if_set_cache_limit_mb(a0: SEXP) callconv(.c) SEXP {\n    const v = rGetU32(a0) orelse return Rf_ScalarInteger(-1);\n    if_set_cache_limit_mb(v);\n    return Rf_ScalarInteger(0);\n}\nfn r_if_get_cache_limit_mb() callconv(.c) SEXP {\n    return Rf_ScalarInteger(@bitCast(if_get_cache_limit_mb()));\n}\nfn r_if_set_tor(a0: SEXP) callconv(.c) SEXP {\n    const v = rGetInt(a0) orelse return Rf_ScalarInteger(-1);\n    if_set_tor(v);\n    return Rf_ScalarInteger(0);\n}\nfn r_if_get_tor() callconv(.c) SEXP {\n    return Rf_ScalarInteger(if_get_tor());\n}\nfn r_if_part_info_size() callconv(.c) SEXP {\n    return Rf_ScalarInteger(@bitCast(if_part_info_size()));\n}\nfn r_template_answer() callconv(.c) SEXP {\n    return Rf_ScalarInteger(if_template_answer());\n}\nfn r_if_template_name() callconv(.c) SEXP {\n    return rString(if_template_name());\n}\nfn r_if_template_version() callconv(.c) SEXP {\n    return rString(if_template_version());\n}\nfn r_if_template_version_code() callconv(.c) SEXP {\n    return Rf_ScalarInteger(@bitCast(if_template_version_code()));\n}\nfn r_if_template_info() callconv(.c) SEXP {\n    return rInfo(if_template_info());\n}\nfn r_if_template_capabilities() callconv(.c) SEXP {\n    return Rf_ScalarInteger(@bitCast(if_template_capabilities()));\n}\nfn r_if_template_init() callconv(.c) SEXP {\n    return Rf_ScalarInteger(if_template_init());\n}\nfn r_if_template_deinit() callconv(.c) SEXP {\n    if_template_deinit();\n    return Rf_ScalarInteger(0);\n}\nfn r_if_template_is_initialized() callconv(.c) SEXP {\n    return Rf_ScalarInteger(if_template_is_initialized());\n}\nfn r_if_template_init_count() callconv(.c) SEXP {\n    return Rf_ScalarInteger(@bitCast(if_template_init_count()));\n}\nfn r_if_template_last_error() callconv(.c) SEXP {\n    return Rf_ScalarInteger(if_template_last_error());\n}\nfn r_if_template_set_jit(a0: SEXP) callconv(.c) SEXP {\n    const v = rGetInt(a0) orelse return Rf_ScalarInteger(-1);\n    if_template_set_jit(v);\n    return Rf_ScalarInteger(0);\n}\nfn r_if_template_get_jit() callconv(.c) SEXP {\n    return Rf_ScalarInteger(if_template_get_jit());\n}\nfn r_if_template_set_memory_limit_mb(a0: SEXP) callconv(.c) SEXP {\n    const v = rGetU32(a0) orelse return Rf_ScalarInteger(-1);\n    if_template_set_memory_limit_mb(v);\n    return Rf_ScalarInteger(0);\n}\nfn r_if_template_get_memory_limit_mb() callconv(.c) SEXP {\n    return Rf_ScalarInteger(@bitCast(if_template_get_memory_limit_mb()));\n}\nfn r_if_template_set_cache_limit_mb(a0: SEXP) callconv(.c) SEXP {\n    const v = rGetU32(a0) orelse return Rf_ScalarInteger(-1);\n    if_template_set_cache_limit_mb(v);\n    return Rf_ScalarInteger(0);\n}\nfn r_if_template_get_cache_limit_mb() callconv(.c) SEXP {\n    return Rf_ScalarInteger(@bitCast(if_template_get_cache_limit_mb()));\n}\nfn r_if_template_set_tor(a0: SEXP) callconv(.c) SEXP {\n    const v = rGetInt(a0) orelse return Rf_ScalarInteger(-1);\n    if_template_set_tor(v);\n    return Rf_ScalarInteger(0);\n}\nfn r_if_template_get_tor() callconv(.c) SEXP {\n    return Rf_ScalarInteger(if_template_get_tor());\n}\nfn r_if_template_eval(a0: SEXP) callconv(.c) SEXP {\n    const s = rGetString(a0) orelse return Rf_ScalarInteger(-1);\n    return Rf_ScalarInteger(if_template_eval(s));\n}\nfn r_if_template_eval_into(a0: SEXP, a1: SEXP) callconv(.c) SEXP {\n    const s = rGetString(a0) orelse return Rf_ScalarInteger(-1);\n    const want = rGetU32(a1) orelse return Rf_ScalarInteger(-1);\n    const out_len: usize = want;\n    var buf: [1048576]u8 = undefined;\n    if (out_len > buf.len) return Rf_ScalarInteger(-1);\n    buf[0] = 0;\n    const code = if_template_eval_into(s, &buf, out_len);\n    const list = Rf_allocVector(19, 2);\n    _ = SET_VECTOR_ELT(list, 0, Rf_ScalarInteger(code));\n    _ = SET_VECTOR_ELT(list, 1, rString(@ptrCast(&buf)));\n    return list;\n}\nfn r_if_template_render(a0: SEXP, a1: SEXP, a2: SEXP) callconv(.c) SEXP {\n    const s = rGetString(a0) orelse return Rf_ScalarInteger(-1);\n    const w = rGetU32(a1) orelse return Rf_ScalarInteger(-1);\n    const h = rGetU32(a2) orelse return Rf_ScalarInteger(-1);\n    return Rf_ScalarInteger(if_template_render(s, w, h));\n}\nconst CallMethodDef = extern struct {\n    name: ?[*:0]const u8,\n    fun: ?*const fn () callconv(.c) SEXP,\n    num_args: c_int,\n};\nvar call_methods = [_]CallMethodDef{\n    .{ .name = \"ifcore_illca_version\", .fun = @ptrCast(&r_illca_version), .num_args = 0 },\n    .{ .name = \"ifcore_illca_info\", .fun = @ptrCast(&r_illca_info), .num_args = 0 },\n    .{ .name = \"ifcore_fin_version\", .fun = @ptrCast(&r_fin_version), .num_args = 0 },\n    .{ .name = \"ifcore_fin_info\", .fun = @ptrCast(&r_fin_info), .num_args = 0 },\n    .{ .name = \"ifcore_if_version\", .fun = @ptrCast(&r_if_version), .num_args = 0 },\n    .{ .name = \"ifcore_if_version_string\", .fun = @ptrCast(&r_if_version_string), .num_args = 0 },\n    .{ .name = \"ifcore_if_error_string\", .fun = @ptrCast(&r_if_error_string), .num_args = 1 },\n    .{ .name = \"ifcore_if_init\", .fun = @ptrCast(&r_if_init), .num_args = 0 },\n    .{ .name = \"ifcore_if_deinit\", .fun = @ptrCast(&r_if_deinit), .num_args = 0 },\n    .{ .name = \"ifcore_if_is_initialized\", .fun = @ptrCast(&r_if_is_initialized), .num_args = 0 },\n    .{ .name = \"ifcore_if_part_count\", .fun = @ptrCast(&r_if_part_count), .num_args = 0 },\n    .{ .name = \"ifcore_if_part_name\", .fun = @ptrCast(&r_if_part_name), .num_args = 1 },\n    .{ .name = \"ifcore_if_select_parts\", .fun = @ptrCast(&r_if_select_parts), .num_args = 1 },\n    .{ .name = \"ifcore_if_selected_parts\", .fun = @ptrCast(&r_if_selected_parts), .num_args = 0 },\n    .{ .name = \"ifcore_if_template_register\", .fun = @ptrCast(&r_if_template_register), .num_args = 1 },\n    .{ .name = \"ifcore_if_registered_part_count\", .fun = @ptrCast(&r_if_registered_part_count), .num_args = 0 },\n    .{ .name = \"ifcore_if_cache_record\", .fun = @ptrCast(&r_if_cache_record), .num_args = 1 },\n    .{ .name = \"ifcore_if_cache_hits\", .fun = @ptrCast(&r_if_cache_hits), .num_args = 0 },\n    .{ .name = \"ifcore_if_cache_misses\", .fun = @ptrCast(&r_if_cache_misses), .num_args = 0 },\n    .{ .name = \"ifcore_if_set_jit\", .fun = @ptrCast(&r_if_set_jit), .num_args = 1 },\n    .{ .name = \"ifcore_if_get_jit\", .fun = @ptrCast(&r_if_get_jit), .num_args = 0 },\n    .{ .name = \"ifcore_if_set_memory_limit_mb\", .fun = @ptrCast(&r_if_set_memory_limit_mb), .num_args = 1 },\n    .{ .name = \"ifcore_if_get_memory_limit_mb\", .fun = @ptrCast(&r_if_get_memory_limit_mb), .num_args = 0 },\n    .{ .name = \"ifcore_if_set_cache_limit_mb\", .fun = @ptrCast(&r_if_set_cache_limit_mb), .num_args = 1 },\n    .{ .name = \"ifcore_if_get_cache_limit_mb\", .fun = @ptrCast(&r_if_get_cache_limit_mb), .num_args = 0 },\n    .{ .name = \"ifcore_if_set_tor\", .fun = @ptrCast(&r_if_set_tor), .num_args = 1 },\n    .{ .name = \"ifcore_if_get_tor\", .fun = @ptrCast(&r_if_get_tor), .num_args = 0 },\n    .{ .name = \"ifcore_if_part_info_size\", .fun = @ptrCast(&r_if_part_info_size), .num_args = 0 },\n    .{ .name = \"ifcore_template_answer\", .fun = @ptrCast(&r_template_answer), .num_args = 0 },\n    .{ .name = \"ifcore_if_template_name\", .fun = @ptrCast(&r_if_template_name), .num_args = 0 },\n    .{ .name = \"ifcore_if_template_version\", .fun = @ptrCast(&r_if_template_version), .num_args = 0 },\n    .{ .name = \"ifcore_if_template_version_code\", .fun = @ptrCast(&r_if_template_version_code), .num_args = 0 },\n    .{ .name = \"ifcore_if_template_info\", .fun = @ptrCast(&r_if_template_info), .num_args = 0 },\n    .{ .name = \"ifcore_if_template_capabilities\", .fun = @ptrCast(&r_if_template_capabilities), .num_args = 0 },\n    .{ .name = \"ifcore_if_template_init\", .fun = @ptrCast(&r_if_template_init), .num_args = 0 },\n    .{ .name = \"ifcore_if_template_deinit\", .fun = @ptrCast(&r_if_template_deinit), .num_args = 0 },\n    .{ .name = \"ifcore_if_template_is_initialized\", .fun = @ptrCast(&r_if_template_is_initialized), .num_args = 0 },\n    .{ .name = \"ifcore_if_template_init_count\", .fun = @ptrCast(&r_if_template_init_count), .num_args = 0 },\n    .{ .name = \"ifcore_if_template_last_error\", .fun = @ptrCast(&r_if_template_last_error), .num_args = 0 },\n    .{ .name = \"ifcore_if_template_set_jit\", .fun = @ptrCast(&r_if_template_set_jit), .num_args = 1 },\n    .{ .name = \"ifcore_if_template_get_jit\", .fun = @ptrCast(&r_if_template_get_jit), .num_args = 0 },\n    .{ .name = \"ifcore_if_template_set_memory_limit_mb\", .fun = @ptrCast(&r_if_template_set_memory_limit_mb), .num_args = 1 },\n    .{ .name = \"ifcore_if_template_get_memory_limit_mb\", .fun = @ptrCast(&r_if_template_get_memory_limit_mb), .num_args = 0 },\n    .{ .name = \"ifcore_if_template_set_cache_limit_mb\", .fun = @ptrCast(&r_if_template_set_cache_limit_mb), .num_args = 1 },\n    .{ .name = \"ifcore_if_template_get_cache_limit_mb\", .fun = @ptrCast(&r_if_template_get_cache_limit_mb), .num_args = 0 },\n    .{ .name = \"ifcore_if_template_set_tor\", .fun = @ptrCast(&r_if_template_set_tor), .num_args = 1 },\n    .{ .name = \"ifcore_if_template_get_tor\", .fun = @ptrCast(&r_if_template_get_tor), .num_args = 0 },\n    .{ .name = \"ifcore_if_template_eval\", .fun = @ptrCast(&r_if_template_eval), .num_args = 1 },\n    .{ .name = \"ifcore_if_template_eval_into\", .fun = @ptrCast(&r_if_template_eval_into), .num_args = 2 },\n    .{ .name = \"ifcore_if_template_render\", .fun = @ptrCast(&r_if_template_render), .num_args = 3 },\n    .{ .name = null, .fun = null, .num_args = 0 },\n};\nexport fn R_init_ifcore_r(info: ?*anyopaque) callconv(.c) void {\n    R_registerRoutines(info, null, &call_methods[0], null, null);\n    _ = R_useDynamicSymbols(info, 0);\n}\n" },
        .{ "ifcore_r_root.zig", "// Shared-library root: core + ifcore_r glue in one library.\n// Built by `ifcm bindings`; named-module imports keep this\n// working when bindings are generated into a custom --out dir.\n// ifcm: provides=ifcore_r_root requires=libroot,ifcore_r\ncomptime {\n    _ = @import(\"libroot\");\n    _ = @import(\"ifcore_r\");\n}\n" },
        .{ "ifcore_partinfo_wrap.zig", "// PartInfo by-pointer wrappers for languages whose FFI cannot\n// return a struct by value (Haskell, Dart). Each writes the\n// PartInfo into caller storage and returns 0, or -1 for NULL.\n// Built into libifcore by `ifcm bindings` (archive and shared).\n// ifcm: provides=ifcore_partinfo_wrap requires=abi\nconst abi = @import(\"abi\");\nextern fn illca_info() abi.PartInfo;\nextern fn fin_info() abi.PartInfo;\nextern fn if_template_info() abi.PartInfo;\n\nexport fn if_illca_info_into(out: ?*abi.PartInfo) callconv(.c) c_int {\n    const slot = out orelse return abi.ERR_INVALID;\n    slot.* = illca_info();\n    return abi.OK;\n}\nexport fn if_fin_info_into(out: ?*abi.PartInfo) callconv(.c) c_int {\n    const slot = out orelse return abi.ERR_INVALID;\n    slot.* = fin_info();\n    return abi.OK;\n}\nexport fn if_template_info_into(out: ?*abi.PartInfo) callconv(.c) c_int {\n    const slot = out orelse return abi.ERR_INVALID;\n    slot.* = if_template_info();\n    return abi.OK;\n}\n" },
    };
    if (files.len > 128) {
        print("bindings: generated file count {d} exceeds cap 128\n", .{files.len});
        return 1;
    }
    var write_failures: usize = 0;
    for (files) |f| {
        const path = std.fmt.allocPrint(g_alloc, "{s}/{s}", .{ dir, f[0] }) catch {
            write_failures += 1;
            continue;
        };
        if (writeFileAtomic(path, f[1])) print("[binding] {s}\n", .{path}) else {
            print("[binding FAIL] {s}\n", .{path});
            write_failures += 1;
        }
    }
    if (write_failures > 0) {
        print("bindings: {d} file(s) could not be written\n", .{write_failures});
        return 1;
    }
    // Static archive (core preset incl. api, plus template) and the
    // dynamic library through the general module wiring, so the
    // archive and the .so export the same symbol set as ifcore.h.
    var combo = collectCombo("core", "iF/template.zig", "", "") orelse return 1;
    combo.append(g_alloc, parseDecl(std.fmt.allocPrint(g_alloc, "{s}/ifcore_partinfo_wrap.zig", .{dir}) catch return 1)) catch return 1;
    if (!buildCombo(combo.items, 64 * 1024 * 1024, "libifcore.a")) return 1;
    var dyn_files = collectCombo("core", "iF/template.zig,iF/libroot.zig", "", "") orelse return 1;
    dyn_files.append(g_alloc, parseDecl(std.fmt.allocPrint(g_alloc, "{s}/ifcore_partinfo_wrap.zig", .{dir}) catch return 1)) catch return 1;
    var libroot_idx: ?usize = null;
    for (dyn_files.items, 0..) |f, fi| {
        if (std.mem.eql(u8, f.provides, "libroot")) libroot_idx = fi;
    }
    const target_arg = if (g_combo_target.len > 0) std.fmt.allocPrint(g_alloc, " -target {s}", .{g_combo_target}) catch return 1 else "";
    const target_os: []const u8 = if (g_combo_target.len > 0) g_combo_target else @tagName(@import("builtin").os.tag);
    const is_macos = std.mem.indexOf(u8, target_os, "macos") != null or std.mem.indexOf(u8, target_os, "darwin") != null or std.mem.indexOf(u8, target_os, "ios") != null;
    const is_windows = std.mem.indexOf(u8, target_os, "windows") != null;
    const lib_ext: []const u8 = if (is_macos) "dylib" else if (is_windows) "dll" else "so";
    const lib_prefix: []const u8 = if (is_windows) "" else "lib";
    const core_lib = std.fmt.allocPrint(g_alloc, "{s}ifcore.{s}", .{ lib_prefix, lib_ext }) catch return 1;
    const soname_arg = if (is_windows) "" else std.fmt.allocPrint(g_alloc, " -fsoname={s}", .{core_lib}) catch return 1;
    const wiring_failed_before = g_alloc_failed.load(.seq_cst);
    const dyn_wiring = moduleArgs(dyn_files.items, &providerMap(dyn_files.items), libroot_idx orelse return 1);
    if (g_alloc_failed.load(.seq_cst) != wiring_failed_before) {
        print("bindings: module wiring incomplete (out of memory)\n", .{});
        return 1;
    }
    const dyn_out = std.fmt.allocPrint(g_alloc, "{s}/dist/{s}", .{ g_root, core_lib }) catch return 1;
    const dyn_tmp = std.fmt.allocPrint(g_alloc, "{s}.tmp-{d}", .{ dyn_out, c.getpid() }) catch return 1;
    if (isSymlinkPath(dyn_out)) {
        print("bindings: refused: {s} is a symlink\n", .{dyn_out});
        return 1;
    }
    // Temp emit + verified rename, as with the link step: exit 0
    // without writing must not pass a stale library as fresh.
    const dyn = std.fmt.allocPrint(g_alloc, "rm -f {s} && {s} build-lib -dynamic{s} -OReleaseFast -lc -j1{s} --cache-dir {s}{s} -femit-bin={s} && test -f {s} && test -s {s} && test ! -L {s} && test ! -L {s} && mv -f {s} {s} && ls -l {s} {s}", .{ shellQuote(dyn_tmp), shellQuote(g_zig), soname_arg, target_arg, shellQuote(zigCacheDir()), dyn_wiring, shellQuote(dyn_tmp), shellQuote(dyn_tmp), shellQuote(dyn_tmp), shellQuote(dyn_tmp), shellQuote(dyn_out), shellQuote(dyn_tmp), shellQuote(dyn_out), shellQuote(std.fmt.allocPrint(g_alloc, "{s}/dist/libifcore.a", .{g_root}) catch return 1), shellQuote(dyn_out) }) catch return 1;
    if (!runCmd(dyn)) {
        print("dynamic library build failed\n", .{});
        return 1;
    }
    if (!elfFileOkForTarget(dyn_out, g_combo_target)) {
        unlinkPath(dyn_out);
        print("dynamic library is not an ELF for target {s}; dropped\n", .{if (g_combo_target.len > 0) g_combo_target else "host"});
        return 1;
    }
    // Glue libraries: core + JNI / NIF / N-API glue in one shared
    // library each, so the host loader finds both the glue entry
    // points and the core symbols they forward to.
    const glue_libs = [_][3][]const u8{
        .{ "ifcore_jni_root.zig", "ifcore_jni", "ifcore_jni" },
        .{ "ifcore_nif_root.zig", "ifcore_nif", "ifcore_nif" },
        .{ "ifcore_nif_elixir_root.zig", "ifcore_nif_elixir", "ifcore_nif_elixir" },
        .{ "ifcore_napi_root.zig", "ifcore_napi", "" },
        .{ "ifcore_r_root.zig", "ifcore_r", "ifcore_r" },
    };
    for (glue_libs) |glue| {
        const out_name = if (glue[2].len == 0) "ifcore.node" else std.fmt.allocPrint(g_alloc, "{s}{s}.{s}", .{ lib_prefix, glue[2], lib_ext }) catch return 1;
        const glue_soname = if (is_windows or glue[2].len == 0) "" else std.fmt.allocPrint(g_alloc, " -fsoname={s}", .{out_name}) catch return 1;
        const glue_out = std.fmt.allocPrint(g_alloc, "{s}/dist/{s}", .{ g_root, out_name }) catch return 1;
        const glue_tmp = std.fmt.allocPrint(g_alloc, "{s}.tmp-{d}", .{ glue_out, c.getpid() }) catch return 1;
        if (isSymlinkPath(glue_out)) {
            print("bindings: refused: {s} is a symlink\n", .{glue_out});
            return 1;
        }
        const cmd = std.fmt.allocPrint(g_alloc, "rm -f {s} && {s} build-lib -dynamic{s} -OReleaseFast -lc -j1{s} --cache-dir {s} --dep libroot --dep {s} -Mroot={s} --dep abi --dep ifcore_partinfo_wrap -Mlibroot={s} -M{s}={s} --dep abi -Mifcore_partinfo_wrap={s} -Mabi={s} -femit-bin={s} && test -f {s} && test -s {s} && test ! -L {s} && test ! -L {s} && mv -f {s} {s}", .{ shellQuote(glue_tmp), shellQuote(g_zig), glue_soname, target_arg, shellQuote(zigCacheDir()), glue[1], shellQuote(std.fmt.allocPrint(g_alloc, "{s}/{s}", .{ dir, glue[0] }) catch return 1), shellQuote(std.fmt.allocPrint(g_alloc, "{s}/iF/libroot.zig", .{g_root}) catch return 1), glue[1], shellQuote(std.fmt.allocPrint(g_alloc, "{s}/{s}.zig", .{ dir, glue[1] }) catch return 1), shellQuote(std.fmt.allocPrint(g_alloc, "{s}/ifcore_partinfo_wrap.zig", .{dir}) catch return 1), shellQuote(std.fmt.allocPrint(g_alloc, "{s}/iF/abi.zig", .{g_root}) catch return 1), shellQuote(glue_tmp), shellQuote(glue_tmp), shellQuote(glue_tmp), shellQuote(glue_tmp), shellQuote(glue_out), shellQuote(glue_tmp), shellQuote(glue_out) }) catch return 1;
        if (!runCmd(cmd)) {
            print("glue library build failed: {s}\n", .{out_name});
            return 1;
        }
        if (!elfFileOkForTarget(glue_out, g_combo_target)) {
            unlinkPath(glue_out);
            print("glue library {s} is not an ELF for target {s}; dropped\n", .{ out_name, if (g_combo_target.len > 0) g_combo_target else "host" });
            return 1;
        }
        print("[glue] dist/{s}\n", .{out_name});
    }
    // OCaml stub object: linked by ocamlopt with libifcore.a.
    const ocaml_out = std.fmt.allocPrint(g_alloc, "{s}/dist/ifcore_ocaml_stub.o", .{g_root}) catch return 1;
    const ocaml_tmp = std.fmt.allocPrint(g_alloc, "{s}.tmp-{d}", .{ ocaml_out, c.getpid() }) catch return 1;
    if (isSymlinkPath(ocaml_out)) {
        print("bindings: refused: {s} is a symlink\n", .{ocaml_out});
        return 1;
    }
    const ocaml_cmd = std.fmt.allocPrint(g_alloc, "rm -f {s} && {s} build-obj -OReleaseFast -lc -j1{s} --cache-dir {s} -Mroot={s} -femit-bin={s} && test -f {s} && test -s {s} && test ! -L {s} && test ! -L {s} && mv -f {s} {s}", .{ shellQuote(ocaml_tmp), shellQuote(g_zig), target_arg, shellQuote(zigCacheDir()), shellQuote(std.fmt.allocPrint(g_alloc, "{s}/ifcore_ocaml_stub.zig", .{dir}) catch return 1), shellQuote(ocaml_tmp), shellQuote(ocaml_tmp), shellQuote(ocaml_tmp), shellQuote(ocaml_tmp), shellQuote(ocaml_out), shellQuote(ocaml_tmp), shellQuote(ocaml_out) }) catch return 1;
    if (!runCmd(ocaml_cmd)) {
        print("OCaml stub build failed\n", .{});
        return 1;
    }
    if (!elfFileOkForTarget(ocaml_out, g_combo_target)) {
        unlinkPath(ocaml_out);
        print("OCaml stub is not an ELF for target {s}; dropped\n", .{if (g_combo_target.len > 0) g_combo_target else "host"});
        return 1;
    }
    print("[glue] dist/ifcore_ocaml_stub.o\n", .{});
    print("bindings: generated in {s}; libraries in {s}/dist\n", .{ dir, g_root });
    print("note: library names use .{s} for target {s}; soname/install-name is set except on Windows\n", .{ lib_ext, target_os });
    print("note: JNI/NIF/N-API/OCaml/R glue is generated and built; Swift uses module.modulemap (CIfCore)\n", .{});
    return 0;
}

// Generic project tooling: iF core generation is one use of iFCM, not the
// only one. These commands work on any project/command/files.
fn joinCmd(args: []const []const u8) ?[*:0]u8 {
    var len: usize = 0;
    for (args) |a| {
        len +|= a.len +| 3;
        for (a) |ch| {
            if (ch == '\'') len +|= 3;
        }
    }
    if (len > 16 * 1024 * 1024) return null;
    const buf = g_alloc.alloc(u8, len + 1) catch return null;
    var pos: usize = 0;
    for (args, 0..) |a, i| {
        if (i > 0) {
            buf[pos] = ' ';
            pos += 1;
        }
        buf[pos] = '\'';
        pos += 1;
        for (a) |ch| {
            if (ch == '\'') {
                @memcpy(buf[pos .. pos + 4], "'\\''");
                pos += 4;
            } else {
                buf[pos] = ch;
                pos += 1;
            }
        }
        buf[pos] = '\'';
        pos += 1;
    }
    buf[pos] = 0;
    return @ptrCast(buf.ptr);
}
// The command must follow `--`; options before it belong to iFCM,
// everything after it belongs to the command (a command argument
// like --reps must never be eaten by iFCM's own option parsing).
fn cmdAfterDashDash(args: []const []const u8) ?[]const []const u8 {
    for (args, 0..) |a, i| {
        if (std.mem.eql(u8, a, "--")) {
            if (i + 1 >= args.len) return null;
            return args[i + 1 ..];
        }
    }
    return null;
}
fn exitCodeOf(status: c_int) i32 {
    if (status == -1) return 127; // system()/waitpid itself failed
    if ((status & 0x7f) == 0) return @intCast((status >> 8) & 0xff);
    return 128 + @as(i32, @intCast(status & 0x7f));
}
fn signalOf(status: c_int) i32 {
    if (status == -1 or (status & 0x7f) == 0) return 0;
    return @intCast(status & 0x7f);
}
fn doTest(args: []const []const u8) u8 {
    if (args.len == 0 or !std.mem.eql(u8, args[0], "--")) {
        print("usage: ifcm test -- COMMAND [ARGS...]\n", .{});
        return 2;
    }
    const cmd = cmdAfterDashDash(args) orelse {
        print("usage: ifcm test -- COMMAND [ARGS...]\n", .{});
        return 2;
    };
    const z = joinCmd(cmd) orelse return 1;
    const t0 = nowMs();
    const result = runShell(std.mem.span(z));
    const wall = nowMs() - t0;
    const code = exitCodeOf(result.status);
    const sig = signalOf(result.status);
    if (result.timed_out) print("test: FAIL timeout wall={d}ms\n", .{wall});
    if (sig != 0) print("test: FAIL signal={d} wall={d}ms\n", .{ sig, wall });
    print("test: {s} exit={d} wall={d}ms\n", .{ if (code == 0 and !result.timed_out) "PASS" else "FAIL", code, wall });
    return if (code == 0 and !result.timed_out) 0 else 1;
}
fn doBench(args: []const []const u8) u8 {
    var reps: usize = 3;
    var seen_opts: std.ArrayList([]const u8) = .empty;
    var i: usize = 0;
    while (i < args.len and !std.mem.eql(u8, args[i], "--")) : (i += 1) {
        if (std.mem.eql(u8, args[i], "--reps")) {
            if (i + 1 >= args.len) { print("bench: --reps needs a value\n", .{}); return 2; }
            if (seenOption(&seen_opts, args[i])) { print("bench: duplicate --reps\n", .{}); return 2; }
            reps = parseCanonicalUsize(args[i + 1]) orelse {
                print("bench: invalid --reps: {s}\n", .{args[i + 1]});
                return 2;
            };
            i += 1;
        } else {
            print("bench: unknown option: {s}\n", .{args[i]});
            return 2;
        }
    }
    if (reps == 0 or reps > 1000) {
        print("bench: --reps must be 1..1000\n", .{});
        return 2;
    }
    const cmd = cmdAfterDashDash(args) orelse {
        print("usage: ifcm bench [--reps N] -- COMMAND [ARGS...]\n", .{});
        return 2;
    };
    const z = joinCmd(cmd) orelse return 1;
    var times: [1000]i64 = undefined;
    var fails: usize = 0;
    var r: usize = 0;
    while (r < reps) : (r += 1) {
        const t0 = nowMs();
        const result = runShell(std.mem.span(z));
        times[r] = nowMs() - t0;
        if (exitCodeOf(result.status) != 0 or result.timed_out) fails += 1;
        print("bench rep {d}: {d}ms{s}\n", .{ r, times[r], if (result.timed_out) " (timeout)" else "" });
    }
    std.sort.block(i64, times[0..reps], {}, std.sort.asc(i64));
    var sum: i64 = 0;
    for (times[0..reps]) |t| sum += t;
    const median = if (reps % 2 == 1) times[reps / 2] else @divTrunc(times[reps / 2 - 1] + times[reps / 2], 2);
    print("bench: reps={d} min={d}ms median={d}ms mean={d}ms max={d}ms fails={d}\n", .{ reps, times[0], median, @divTrunc(sum, @as(i64, @intCast(reps))), times[reps - 1], fails });
    return if (fails == 0) 0 else 1;
}
fn doMeasure(args: []const []const u8) u8 {
    if (args.len == 0 or !std.mem.eql(u8, args[0], "--")) {
        print("usage: ifcm measure -- COMMAND [ARGS...]\n", .{});
        return 2;
    }
    const cmd = cmdAfterDashDash(args) orelse {
        print("usage: ifcm measure -- COMMAND [ARGS...]\n", .{});
        return 2;
    };
    const z = joinCmd(cmd) orelse return 1;
    const t0 = nowMs();
    const pid = c.fork();
    if (pid < 0) {
        print("measure: fork failed\n", .{});
        return 1;
    }
    if (pid == 0) {
        _ = c.setsid();
        const st = c.system(z);
        var ru: [144]u8 align(8) = @splat(0);
        if (c.getrusage(-1, &ru) == 0 and @import("builtin").os.tag == .linux) {
            // ru_maxrss sits after two timevals on Linux; on other
            // systems the layout and unit differ, so report nothing
            // rather than a wrong number.
            const maxrss_kb: i64 = @bitCast(std.mem.readInt(u64, ru[32..40], .little));
            print("measure: child_maxrss={d}KB ({d}MB)\n", .{ maxrss_kb, @divTrunc(maxrss_kb, 1024) });
        } else {
            print("measure: child_maxrss=unavailable on this platform\n", .{});
        }
        c._exit(@intCast(exitCodeOf(st)));
    }
    var status: c_int = 0;
    var timed_out = false;
    var wait_errors: usize = 0;
    while (true) {
        const done = c.waitpid(pid, &status, 1); // WNOHANG
        if (done == pid) break;
        if (done < 0) {
            wait_errors += 1;
            if (wait_errors > 1000) {
                _ = c.kill(-pid, 9);
                _ = c.kill(pid, 9);
                _ = c.waitpid(pid, &status, 0);
                print("measure: waitpid failed; child killed, not orphaned\n", .{});
                return 1;
            }
            sleepMs(1);
            continue;
        }
        if (g_cmd_timeout_ms > 0 and nowMs() - t0 >= g_cmd_timeout_ms) {
            _ = c.kill(-pid, 9);
            _ = c.kill(pid, 9);
            _ = c.waitpid(pid, &status, 0);
            timed_out = true;
            break;
        }
        sleepMs(5);
    }
    const wall = nowMs() - t0;
    const code = exitCodeOf(status);
    const sig = signalOf(status);
    if (timed_out) print("measure: FAIL timeout wall={d}ms\n", .{wall});
    if (sig != 0) print("measure: FAIL signal={d} wall={d}ms\n", .{ sig, wall });
    print("measure: exit={d} wall={d}ms\n", .{ code, wall });
    return if (code == 0 and !timed_out) 0 else 1;
}
const Image = struct { w: usize, h: usize, px: []u8 };
var g_image_error: []const u8 = "unrecognized image format";

fn parsePpm(data: []const u8) ?Image {
    if (data.len < 3 or data[0] != 'P' or data[1] != '6') return null;
    var i: usize = 2;
    var vals: [3]usize = .{ 0, 0, 0 };
    var vi: usize = 0;
    while (vi < 3) {
        while (i < data.len and (data[i] == ' ' or data[i] == '\n' or data[i] == '\r' or data[i] == '\t')) i += 1;
        if (i < data.len and data[i] == '#') {
            while (i < data.len and data[i] != '\n') i += 1;
            continue;
        }
        var v: usize = 0;
        var any = false;
        while (i < data.len and data[i] >= '0' and data[i] <= '9') : (i += 1) {
            v = v *| 10 +| (data[i] - '0');
            any = true;
        }
        if (!any) return null;
        vals[vi] = v;
        vi += 1;
    }
    if (i >= data.len) return null;
    // One whitespace delimiter; CRLF counts as one.
    if (data[i] == '\r' and i + 1 < data.len and data[i + 1] == '\n') i += 2 else i += 1;
    const w = vals[0];
    const h = vals[1];
    const maxval = vals[2];
    if (w == 0 or h == 0 or maxval == 0 or maxval > 65535) return null;
    if (w > 100000 or h > 100000 or w *| h > 64_000_000) return null;
    const bps: usize = if (maxval > 255) 2 else 1;
    if (data.len - i < w * h * 3 * bps) return null;
    const px = g_alloc.alloc(u8, w * h * 3) catch {
        g_image_error = "out of memory decoding PPM";
        return null;
    };
    var si = i;
    for (px) |*dst| {
        const raw: usize = if (bps == 2) (@as(usize, data[si]) << 8) | data[si + 1] else data[si];
        si += bps;
        dst.* = @intCast(raw * 255 / maxval);
    }
    return .{ .w = w, .h = h, .px = px };
}

fn pngSample(row: []const u8, idx: usize, depth: usize) usize {
    // idx-th sample in a scanline at the given bit depth.
    if (depth == 8) return row[idx];
    if (depth == 16) return (@as(usize, row[idx * 2]) << 8) | row[idx * 2 + 1];
    const bit = idx * depth;
    const byte = row[bit / 8];
    const shift: u3 = @intCast(8 - depth - (bit % 8));
    const mask: u8 = @intCast((@as(usize, 1) << @intCast(depth)) - 1);
    return (byte >> shift) & mask;
}

fn parsePng(data: []const u8) ?Image {
    const sig = [_]u8{ 137, 80, 78, 71, 13, 10, 26, 10 };
    if (data.len < 8 or !std.mem.eql(u8, data[0..8], &sig)) return null;
    var w: usize = 0;
    var h: usize = 0;
    var depth: usize = 0;
    var color: u8 = 0;
    var interlace: u8 = 0;
    var palette: []const u8 = "";
    var trns: []const u8 = "";
    var idat: std.ArrayList(u8) = .empty;
    var i: usize = 8;
    var saw_iend = false;
    var saw_ihdr = false;
    var saw_idat = false;
    while (i + 12 <= data.len) {
        const clen: usize = std.mem.readInt(u32, data[i..][0..4], .big);
        const ctype = data[i + 4 .. i + 8];
        if (clen > data.len or i + 12 + clen > data.len) { g_image_error = "truncated PNG chunk"; return null; }
        const body = data[i + 8 .. i + 8 + clen];
        // CRC covers chunk type + body; a corrupt chunk must not
        // decode into silently wrong pixels.
        var crc = std.hash.Crc32.init();
        crc.update(ctype);
        crc.update(body);
        if (crc.final() != std.mem.readInt(u32, data[i + 8 + clen ..][0..4], .big)) {
            g_image_error = "PNG chunk CRC mismatch";
            return null;
        }
        if (std.mem.eql(u8, ctype, "IHDR")) {
            if (saw_ihdr or i != 8) { g_image_error = "misplaced PNG IHDR"; return null; }
            saw_ihdr = true;
            if (body.len != 13) return null;
            w = std.mem.readInt(u32, body[0..4], .big);
            h = std.mem.readInt(u32, body[4..8], .big);
            depth = body[8];
            color = body[9];
            interlace = body[12];
            if (body[10] != 0 or body[11] != 0) { g_image_error = "unknown PNG compression/filter method"; return null; }
        } else if (std.mem.eql(u8, ctype, "PLTE")) {
            if (palette.len > 0 or saw_idat or body.len % 3 != 0 or body.len > 256 * 3) {
                g_image_error = "bad PNG PLTE chunk";
                return null;
            }
            palette = body;
        } else if (std.mem.eql(u8, ctype, "tRNS")) {
            if (saw_idat) { g_image_error = "PNG tRNS after IDAT"; return null; }
            trns = body;
        } else if (std.mem.eql(u8, ctype, "IDAT")) {
            saw_idat = true;
            if (idat.items.len + body.len > 256 * 1024 * 1024) {
                g_image_error = "PNG IDAT too large";
                return null;
            }
            idat.appendSlice(g_alloc, body) catch return null;
        } else if (std.mem.eql(u8, ctype, "IEND")) {
            saw_iend = true;
            break;
        }
        i += 12 + clen;
    }
    if (!saw_ihdr or !saw_idat or w == 0 or h == 0 or w > 100000 or h > 100000 or w *| h > 64_000_000 or !saw_iend) {
        g_image_error = "bad PNG dimensions or missing IHDR/IDAT/IEND";
        return null;
    }
    const channels: usize = switch (color) { 0, 3 => 1, 2 => 3, 4 => 2, 6 => 4, else => { g_image_error = "unsupported PNG color type"; return null; } };
    const depth_ok = switch (color) {
        0 => depth == 1 or depth == 2 or depth == 4 or depth == 8 or depth == 16,
        3 => depth == 1 or depth == 2 or depth == 4 or depth == 8,
        else => depth == 8 or depth == 16,
    };
    if (!depth_ok or interlace > 1) { g_image_error = "unsupported PNG bit depth/interlace"; return null; }
    if (color == 3 and palette.len < 3) { g_image_error = "palette PNG without PLTE"; return null; }
    // Expected inflated size over all passes.
    const passes: [7][4]usize = .{
        .{ 0, 0, 8, 8 }, .{ 4, 0, 8, 8 }, .{ 0, 4, 4, 8 }, .{ 2, 0, 4, 4 },
        .{ 0, 2, 2, 4 }, .{ 1, 0, 2, 2 }, .{ 0, 1, 1, 2 },
    };
    const npass: usize = if (interlace == 1) 7 else 1;
    var expected: usize = 0;
    for (0..npass) |pi| {
        const pw = if (interlace == 1) (w + passes[pi][2] - 1 - passes[pi][0]) / passes[pi][2] else w;
        const ph = if (interlace == 1) (h + passes[pi][3] - 1 - passes[pi][1]) / passes[pi][3] else h;
        if (pw == 0 or ph == 0) continue;
        const row_bytes = (pw * channels * depth + 7) / 8;
        expected += ph * (1 + row_bytes);
    }
    var input = std.Io.Reader.fixed(idat.items);
    var window: [std.compress.flate.max_window_len]u8 = undefined;
    var dec = std.compress.flate.Decompress.init(&input, .zlib, &window);
    const raw = dec.reader.allocRemaining(g_alloc, .limited(expected + 1)) catch {
        g_image_error = "PNG zlib stream does not decode";
        return null;
    };
    if (raw.len != expected) { g_image_error = "PNG inflated size mismatch"; return null; }
    const px = g_alloc.alloc(u8, w * h * 3) catch {
        g_image_error = "out of memory decoding PNG";
        return null;
    };
    @memset(px, 255);
    const bpp: usize = @max(1, (channels * depth) / 8);
    var pos: usize = 0;
    for (0..npass) |pi| {
        const x0 = if (interlace == 1) passes[pi][0] else 0;
        const y0 = if (interlace == 1) passes[pi][1] else 0;
        const dx = if (interlace == 1) passes[pi][2] else 1;
        const dy = if (interlace == 1) passes[pi][3] else 1;
        const pw = if (interlace == 1) (w + dx - 1 - x0) / dx else w;
        const ph = if (interlace == 1) (h + dy - 1 - y0) / dy else h;
        if (pw == 0 or ph == 0) continue;
        const row_bytes = (pw * channels * depth + 7) / 8;
        var prev: []u8 = g_alloc.alloc(u8, row_bytes) catch return null;
        @memset(prev, 0);
        for (0..ph) |ry| {
            const filter = raw[pos];
            pos += 1;
            const row = g_alloc.dupe(u8, raw[pos .. pos + row_bytes]) catch return null;
            pos += row_bytes;
            for (row, 0..) |*byte, bi| {
                const left: i32 = if (bi >= bpp) row[bi - bpp] else 0;
                const up: i32 = prev[bi];
                const up_left: i32 = if (bi >= bpp) prev[bi - bpp] else 0;
                const add: i32 = switch (filter) {
                    0 => 0,
                    1 => left,
                    2 => up,
                    3 => @divTrunc(left + up, 2),
                    4 => blk: {
                        const pp = left + up - up_left;
                        const pa = @abs(pp - left);
                        const pb = @abs(pp - up);
                        const pc = @abs(pp - up_left);
                        break :blk if (pa <= pb and pa <= pc) left else if (pb <= pc) up else up_left;
                    },
                    else => { g_image_error = "unknown PNG row filter"; return null; },
                };
                byte.* = byte.* +% @as(u8, @truncate(@as(u32, @bitCast(add))));
            }
            prev = row;
            const y = y0 + ry * dy;
            for (0..pw) |rx| {
                const x = x0 + rx * dx;
                const di = (y * w + x) * 3;
                const maxv: usize = (@as(usize, 1) << @intCast(depth)) - 1;
                var rgb: [3]usize = .{ 0, 0, 0 };
                var alpha: usize = 255;
                switch (color) {
                    0 => {
                        const sample_raw = pngSample(row, rx, depth);
                        const v = sample_raw * 255 / maxv;
                        rgb = .{ v, v, v };
                        if (trns.len >= 2 and sample_raw == std.mem.readInt(u16, trns[0..2], .big)) alpha = 0;
                    },
                    3 => {
                        const idx = pngSample(row, rx, depth);
                        if (idx * 3 + 2 >= palette.len) { g_image_error = "PNG palette index out of range"; return null; }
                        rgb = .{ palette[idx * 3], palette[idx * 3 + 1], palette[idx * 3 + 2] };
                        if (idx < trns.len) alpha = trns[idx];
                    },
                    2, 6 => {
                        var transparent = color == 2 and trns.len >= 6;
                        for (0..3) |ch| {
                            const sample_raw = pngSample(row, rx * channels + ch, depth);
                            rgb[ch] = sample_raw * 255 / maxv;
                            if (transparent and sample_raw != std.mem.readInt(u16, trns[ch * 2 ..][0..2], .big)) transparent = false;
                        }
                        if (transparent) alpha = 0;
                        if (color == 6) alpha = pngSample(row, rx * channels + 3, depth) * 255 / maxv;
                    },
                    4 => {
                        const v = pngSample(row, rx * 2, depth) * 255 / maxv;
                        rgb = .{ v, v, v };
                        alpha = pngSample(row, rx * 2 + 1, depth) * 255 / maxv;
                    },
                    else => unreachable,
                }
                // Composite over the white sheet background instead
                // of showing transparent pixels as black.
                for (0..3) |ch| {
                    px[di + ch] = @intCast((rgb[ch] * alpha + 255 * (255 - alpha)) / 255);
                }
            }
        }
    }
    return .{ .w = w, .h = h, .px = px };
}

const JpegHuff = struct {
    counts: [16]u8 = @splat(0),
    symbols: [256]u8 = @splat(0),
    present: bool = false,
};
const JpegComp = struct {
    id: u8 = 0, hs: usize = 1, vs: usize = 1, tq: usize = 0,
    dc_table: usize = 0, ac_table: usize = 0, dc_pred: i32 = 0,
    // bw/bh: block grid of this component alone (non-interleaved
    // scans). gw/gh: allocated grid, padded to interleaved MCU
    // multiples (dummy blocks in interleaved scans land there).
    bw: usize = 0, bh: usize = 0, gw: usize = 0, gh: usize = 0,
    coef: []i16 = &.{},
    // Bit k set once coefficient k has had its first scan; guards
    // refinement-before-first and duplicate first scans.
    init_mask: u64 = 0,
};
const BitReader = struct {
    data: []const u8, pos: usize = 0, acc: u32 = 0, nbits: u32 = 0,
    fn bit(self: *BitReader) ?u32 {
        while (self.nbits == 0) {
            if (self.pos >= self.data.len) return null;
            const b = self.data[self.pos];
            self.pos += 1;
            if (b == 0xFF) {
                if (self.pos < self.data.len and self.data[self.pos] == 0) {
                    self.pos += 1; // stuffed 0xFF data byte
                    self.acc = 0xFF;
                    self.nbits = 8;
                } else if (self.pos < self.data.len and self.data[self.pos] == 0xFF) {
                    continue; // fill byte before a marker
                } else {
                    // Marker inside scan data: restart markers are
                    // consumed by the scan loop; anything else ends it.
                    self.pos -= 1;
                    return null;
                }
            } else {
                self.acc = b;
                self.nbits = 8;
            }
        }
        self.nbits -= 1;
        return (self.acc >> @intCast(self.nbits)) & 1;
    }
    fn bits(self: *BitReader, n: u32) ?u32 {
        var v: u32 = 0;
        for (0..n) |_| v = (v << 1) | (self.bit() orelse return null);
        return v;
    }
    fn alignByte(self: *BitReader) void { self.nbits = 0; }
};

fn jpegDecodeSym(br: *BitReader, table: *const JpegHuff) ?u8 {
    var code: u32 = 0;
    var idx: usize = 0;
    for (0..16) |len| {
        code = (code << 1) | (br.bit() orelse return null);
        const count = table.counts[len];
        if (code < count) return table.symbols[idx + code];
        code -= count;
        idx += count;
    }
    return null;
}
fn jpegExtend(v: u32, n: u32) i32 {
    if (n == 0) return 0;
    const iv: i32 = @intCast(v);
    if (v < (@as(u32, 1) << @intCast(n - 1))) return iv - (@as(i32, 1) << @intCast(n)) + 1;
    return iv;
}

const jpeg_zigzag = [64]usize{ 0, 1, 8, 16, 9, 2, 3, 10, 17, 24, 32, 25, 18, 11, 4, 5, 12, 19, 26, 33, 40, 48, 41, 34, 27, 20, 13, 6, 7, 14, 21, 28, 35, 42, 49, 56, 57, 50, 43, 36, 29, 22, 15, 23, 30, 37, 44, 51, 58, 59, 52, 45, 38, 31, 39, 46, 53, 60, 61, 54, 47, 55, 62, 63 };

fn jpegStore(coef: *i16, value: i32) bool {
    if (value < -32768 or value > 32767) {
        g_image_error = "JPEG coefficient out of range";
        return false;
    }
    coef.* = @intCast(value);
    return true;
}

// Successive-approximation correction of one already-nonzero
// coefficient (AC refinement): read one bit, and if set move the
// coefficient one step (p1) away from zero when that bit position
// is not already set in its two's-complement form.
fn jpegRefineOne(coef: *i16, br: *BitReader, p1: i32) bool {
    const cur: i32 = coef.*;
    if (cur == 0 or (cur & p1) != 0) return true;
    const b = br.bit() orelse {
        g_image_error = "JPEG entropy decode failed (refinement)";
        return false;
    };
    if (b == 0) return true;
    return jpegStore(coef, cur + if (cur > 0) p1 else -p1);
}

const JpegScanMode = enum { sequential, dc_first, dc_refine, ac_first, ac_refine };

// Decode one SOS scan into the coefficient planes. Returns bytes
// consumed from scan_data (the next marker starts there), or null
// with g_image_error set. Covers sequential, progressive DC/AC
// first and refinement scans, spectral selection (Ss..Se) and
// successive approximation (Ah/Al), interleaved and single-
// component scans, restart intervals and EOB runs.
fn jpegDecodeScan(
    scan_data: []const u8,
    comps: *[4]JpegComp,
    scan_idx: [4]usize,
    ns: usize,
    mode: JpegScanMode,
    ss: usize,
    se: usize,
    al: u32,
    dc_tables: *const [4]JpegHuff,
    ac_tables: *const [4]JpegHuff,
    restart_interval: usize,
    w: usize,
    h: usize,
    hmax: usize,
    vmax: usize,
    work: *usize,
) ?usize {
    var br = BitReader{ .data = scan_data };
    const interleaved = ns > 1;
    const mcux = (w + hmax * 8 - 1) / (hmax * 8);
    const mcuy = (h + vmax * 8 - 1) / (vmax * 8);
    const units = if (interleaved) mcux * mcuy else comps[scan_idx[0]].bw * comps[scan_idx[0]].bh;
    for (0..ns) |si| comps[scan_idx[si]].dc_pred = 0;
    var eobrun: usize = 0;
    var restarts: usize = 0;
    const p1: i32 = @as(i32, 1) << @intCast(al);
    var unit: usize = 0;
    while (unit < units) : (unit += 1) {
        work.* += 1;
        if (work.* > 100_000_000) {
            g_image_error = "JPEG decode work cap exceeded";
            return null;
        }
        if (restart_interval > 0 and unit > 0 and unit % restart_interval == 0) {
            br.alignByte();
            while (br.pos + 1 < br.data.len and br.data[br.pos] == 0xFF and br.data[br.pos + 1] == 0xFF) br.pos += 1;
            const expected: u8 = 0xD0 + @as(u8, @intCast(restarts % 8));
            if (br.pos + 1 >= br.data.len or br.data[br.pos] != 0xFF or br.data[br.pos + 1] != expected) {
                g_image_error = "JPEG restart marker missing or out of sequence";
                return null;
            }
            br.pos += 2;
            restarts += 1;
            eobrun = 0;
            for (0..ns) |si| comps[scan_idx[si]].dc_pred = 0;
        }
        for (0..ns) |si| {
            const comp = &comps[scan_idx[si]];
            const blocks_x = if (interleaved) comp.hs else 1;
            const blocks_y = if (interleaved) comp.vs else 1;
            for (0..blocks_y) |by| {
                for (0..blocks_x) |bx| {
                    const block_x = if (interleaved) (unit % mcux) * comp.hs + bx else unit % comp.bw;
                    const block_y = if (interleaved) (unit / mcux) * comp.vs + by else unit / comp.bw;
                    if (block_x >= comp.gw or block_y >= comp.gh) {
                        g_image_error = "JPEG block outside component grid";
                        return null;
                    }
                    const coef = comp.coef[(block_y * comp.gw + block_x) * 64 ..][0..64];
                    switch (mode) {
                        .sequential, .dc_first => {
                            const cat = jpegDecodeSym(&br, &dc_tables[comp.dc_table]) orelse {
                                g_image_error = "JPEG entropy decode failed (DC)";
                                return null;
                            };
                            if (cat > 15) {
                                g_image_error = "JPEG DC category out of range";
                                return null;
                            }
                            const diff = jpegExtend(br.bits(cat) orelse {
                                g_image_error = "JPEG entropy decode failed (DC bits)";
                                return null;
                            }, cat);
                            comp.dc_pred += diff;
                            if (comp.dc_pred > (1 << 20) or comp.dc_pred < -(1 << 20)) {
                                g_image_error = "JPEG DC predictor out of range";
                                return null;
                            }
                            if (!jpegStore(&coef[0], comp.dc_pred << @intCast(al))) return null;
                            if (mode == .sequential) {
                                var k: usize = 1;
                                while (k < 64) {
                                    const sym = jpegDecodeSym(&br, &ac_tables[comp.ac_table]) orelse {
                                        g_image_error = "JPEG entropy decode failed (AC)";
                                        return null;
                                    };
                                    const run = sym >> 4;
                                    const size = sym & 15;
                                    if (size == 0) {
                                        if (run != 15) break;
                                        k += 16;
                                        continue;
                                    }
                                    k += run;
                                    if (k >= 64) {
                                        g_image_error = "JPEG AC run past block end";
                                        return null;
                                    }
                                    const value = jpegExtend(br.bits(size) orelse {
                                        g_image_error = "JPEG entropy decode failed (AC bits)";
                                        return null;
                                    }, size);
                                    if (!jpegStore(&coef[jpeg_zigzag[k]], value)) return null;
                                    k += 1;
                                }
                                if (k > 64) {
                                    g_image_error = "JPEG AC run past block end";
                                    return null;
                                }
                            }
                        },
                        .dc_refine => {
                            const b = br.bit() orelse {
                                g_image_error = "JPEG entropy decode failed (DC refinement)";
                                return null;
                            };
                            if (b != 0 and (@as(i32, coef[0]) & p1) == 0) {
                                if (!jpegStore(&coef[0], @as(i32, coef[0]) + p1)) return null;
                            }
                        },
                        .ac_first => {
                            if (eobrun > 0) {
                                eobrun -= 1;
                            } else {
                                var k: usize = ss;
                                while (k <= se) {
                                    const sym = jpegDecodeSym(&br, &ac_tables[comp.ac_table]) orelse {
                                        g_image_error = "JPEG entropy decode failed (AC first)";
                                        return null;
                                    };
                                    const run = sym >> 4;
                                    const size = sym & 15;
                                    if (size == 0) {
                                        if (run == 15) {
                                            k += 16;
                                            continue;
                                        }
                                        eobrun = @as(usize, 1) << @intCast(run);
                                        if (run > 0) eobrun += br.bits(run) orelse {
                                            g_image_error = "JPEG entropy decode failed (EOB run)";
                                            return null;
                                        };
                                        eobrun -= 1;
                                        break;
                                    }
                                    if (size != 1) {
                                        g_image_error = "JPEG AC first size must be 1";
                                        return null;
                                    }
                                    k += run;
                                    if (k > se) {
                                        g_image_error = "JPEG AC run past scan band";
                                        return null;
                                    }
                                    const sign = br.bit() orelse {
                                        g_image_error = "JPEG entropy decode failed (AC sign)";
                                        return null;
                                    };
                                    if (!jpegStore(&coef[jpeg_zigzag[k]], if (sign != 0) p1 else -p1)) return null;
                                    k += 1;
                                }
                            }
                        },
                        .ac_refine => {
                            if (eobrun > 0) {
                                var k: usize = ss;
                                while (k <= se) : (k += 1) {
                                    if (!jpegRefineOne(&coef[jpeg_zigzag[k]], &br, p1)) return null;
                                }
                                eobrun -= 1;
                            } else {
                                var k: usize = ss;
                                scan_block: while (k <= se) {
                                    const sym = jpegDecodeSym(&br, &ac_tables[comp.ac_table]) orelse {
                                        g_image_error = "JPEG entropy decode failed (AC refinement)";
                                        return null;
                                    };
                                    const run = sym >> 4;
                                    const size = sym & 15;
                                    if (size == 0) {
                                        if (run < 15) {
                                            eobrun = @as(usize, 1) << @intCast(run);
                                            if (run > 0) eobrun += br.bits(run) orelse {
                                                g_image_error = "JPEG entropy decode failed (EOB run)";
                                                return null;
                                            };
                                            while (k <= se) : (k += 1) {
                                                if (!jpegRefineOne(&coef[jpeg_zigzag[k]], &br, p1)) return null;
                                            }
                                            eobrun -= 1;
                                            break :scan_block;
                                        }
                                        // ZRL: skip 16 zero coefficients,
                                        // correcting nonzero ones met.
                                        var remain: usize = 16;
                                        while (k <= se and remain > 0) {
                                            if (coef[jpeg_zigzag[k]] != 0) {
                                                if (!jpegRefineOne(&coef[jpeg_zigzag[k]], &br, p1)) return null;
                                            } else {
                                                remain -= 1;
                                            }
                                            k += 1;
                                        }
                                        continue :scan_block;
                                    }
                                    if (size != 1) {
                                        g_image_error = "JPEG AC refinement size must be 1";
                                        return null;
                                    }
                                    const sign = br.bit() orelse {
                                        g_image_error = "JPEG entropy decode failed (AC sign)";
                                        return null;
                                    };
                                    const new_coef: i32 = if (sign != 0) p1 else -p1;
                                    var run_left: usize = run;
                                    while (k <= se) {
                                        if (coef[jpeg_zigzag[k]] != 0) {
                                            if (!jpegRefineOne(&coef[jpeg_zigzag[k]], &br, p1)) return null;
                                        } else if (run_left == 0) {
                                            break;
                                        } else {
                                            run_left -= 1;
                                        }
                                        k += 1;
                                    }
                                    if (k > se) {
                                        g_image_error = "JPEG AC run past scan band";
                                        return null;
                                    }
                                    if (!jpegStore(&coef[jpeg_zigzag[k]], new_coef)) return null;
                                    k += 1;
                                }
                            }
                        },
                    }
                }
            }
        }
    }
    if (eobrun != 0) {
        g_image_error = "JPEG EOB run extends past scan end";
        return null;
    }
    br.alignByte();
    return br.pos;
}

fn jpegIdctBlock(coef: []const i16, qt: *const [64]u16, plane: []u8, stride: usize, ox: usize, oy: usize, precision: usize) void {
    var tmp: [64]f32 = undefined;
    for (0..8) |yy| {
        for (0..8) |xx| {
            var sum: f32 = 0;
            for (0..8) |u| {
                const cu: f32 = if (u == 0) 0.35355339 else 0.5;
                const val: f32 = @as(f32, @floatFromInt(coef[yy * 8 + u])) * @as(f32, @floatFromInt(qt[yy * 8 + u]));
                sum += cu * val * @cos((2.0 * @as(f32, @floatFromInt(xx)) + 1.0) * @as(f32, @floatFromInt(u)) * 3.14159265 / 16.0);
            }
            tmp[yy * 8 + xx] = sum;
        }
    }
    for (0..8) |yy| {
        for (0..8) |xx| {
            var sum: f32 = 0;
            for (0..8) |v| {
                const cv: f32 = if (v == 0) 0.35355339 else 0.5;
                sum += cv * tmp[v * 8 + xx] * @cos((2.0 * @as(f32, @floatFromInt(yy)) + 1.0) * @as(f32, @floatFromInt(v)) * 3.14159265 / 16.0);
            }
            const shift: f32 = @floatFromInt(@as(usize, 1) << @intCast(precision - 1));
            const maxv: f32 = @floatFromInt((@as(usize, 1) << @intCast(precision)) - 1);
            const out_v = @round((sum + shift) * 255.0 / maxv);
            plane[(oy + yy) * stride + ox + xx] = @intFromFloat(@min(255.0, @max(0.0, out_v)));
        }
    }
}

// Height may be deferred to a DNL segment after the first scan
// (SOF Y=0). Entropy data stuffs every 0xFF data byte as FF00, so
// an FF DC pair inside the first scan is unambiguously the DNL
// marker; locate it before decoding so geometry is known, then
// validate the segment again when the marker walk reaches it.
fn jpegFindDnl(data: []const u8) ?usize {
    var i: usize = 2;
    while (i + 1 < data.len) {
        if (data[i] != 0xFF) return null;
        var marker = data[i + 1];
        while (marker == 0xFF and i + 2 < data.len) { i += 1; marker = data[i + 1]; }
        i += 2;
        if (marker == 0xD9 or marker == 0x01) return null;
        if (i + 2 > data.len) return null;
        const seglen: usize = std.mem.readInt(u16, data[i..][0..2], .big);
        if (seglen < 2 or i + seglen > data.len) return null;
        if (marker == 0xDA) {
            var j = i + seglen;
            while (j + 1 < data.len) {
                if (data[j] == 0xFF and data[j + 1] == 0xDC) {
                    if (j + 6 > data.len) return null;
                    const dnl_len = std.mem.readInt(u16, data[j + 2 ..][0..2], .big);
                    if (dnl_len != 4) return null;
                    const nl = std.mem.readInt(u16, data[j + 4 ..][0..2], .big);
                    if (nl == 0) return null;
                    return nl;
                }
                if (data[j] == 0xFF and data[j + 1] != 0x00 and data[j + 1] != 0xFF and
                    !(data[j + 1] >= 0xD0 and data[j + 1] <= 0xD7)) return null;
                j += 1;
            }
            return null;
        }
        i += seglen;
    }
    return null;
}

// Arithmetic-coding conditioning (DAC): DC tables carry lower/
// upper bounds, AC tables the Kx threshold. Defaults per T.81
// when no DAC segment overrides them. Stored now so the future
// QM-coder scan decoder consumes exactly what was validated here.
const JpegArithCond = struct {
    dc_lower: [4]u8 = @splat(0),
    dc_upper: [4]u8 = @splat(1),
    ac_kx: [4]u8 = @splat(5),
    dc_seen: [4]bool = @splat(false),
    ac_seen: [4]bool = @splat(false),
    // Scan count at last definition: redefinition between scans
    // is legal, conflicting values in one inter-scan gap are not.
    dc_seen_scan: [4]i32 = @splat(-1),
    ac_seen_scan: [4]i32 = @splat(-1),
};

// QM-coder design (T.81 Annex F), groundwork only. A probability
// estimation state is an index into the 47-entry state table
// (Qe estimate, next state after MPS/LPS, MPS/LPS switch flag)
// plus the current MPS sense. The register machine below is the
// INITDEC/BYTEIN/RENORMD skeleton: A/C/CT registers, 0xFF byte
// stuffing (FF00), restart markers terminating the arithmetic
// segment, and 0xFF padding past the end. The state table values
// and the DC/AC statistical models (conditioning contexts from
// JpegArithCond, DC difference categories, AC run/size contexts,
// restart reset of all contexts) still need transcription from
// T.81 with test-vector validation, so decode() refuses: no
// pixel is ever produced from an unverified table.
const JpegQmState = struct {
    index: u8 = 0,
    mps: u1 = 0,
};

const JpegQmTableEntry = struct {
    qe: u16,
    next_mps: u8,
    next_lps: u8,
    switch_mps: bool,
};

// Filled only from a verified T.81 state-table transcription
// with arithmetic test vectors; null keeps every scan failing
// loudly. The digest slot is the transcription's fingerprint:
// canonical serialization is, per entry in index order, qe as
// u16 little-endian, next_mps, next_lps, switch_mps as 0/1,
// hashed with SHA-256. A table whose digest slot is null or
// mismatched is refused even if it passes structural checks,
// so filling the table alone can never start producing pixels.
const jpeg_qm_table: ?[47]JpegQmTableEntry = null;
const jpeg_qm_table_sha256: ?[32]u8 = null;

fn jpegQmTableDigestOk(table: *const [47]JpegQmTableEntry) bool {
    const want = jpeg_qm_table_sha256 orelse return false;
    var hasher = std.crypto.hash.sha2.Sha256.init(.{});
    for (table) |entry| {
        var qe_bytes: [2]u8 = undefined;
        std.mem.writeInt(u16, &qe_bytes, entry.qe, .little);
        hasher.update(&qe_bytes);
        hasher.update(&[_]u8{ entry.next_mps, entry.next_lps, if (entry.switch_mps) 1 else 0 });
    }
    var digest: [32]u8 = undefined;
    hasher.final(&digest);
    return std.mem.eql(u8, &digest, &want);
}

// Statistical context bank: every context starts at state 0
// with MPS=0 and reset() restores that at restart markers.
// Counts are supplied by the (still unverified) DC/AC models;
// the bank itself bounds indices so a model bug cannot read
// another context's state.
const JpegArithContexts = struct {
    states: []JpegQmState,
    fn init(count: usize) ?JpegArithContexts {
        const states = g_alloc.alloc(JpegQmState, count) catch return null;
        for (states) |*state| state.* = .{};
        return .{ .states = states };
    }
    fn reset(self: *JpegArithContexts) void {
        for (self.states) |*state| state.* = .{};
    }
    fn get(self: *JpegArithContexts, index: usize) ?*JpegQmState {
        if (index >= self.states.len) return null;
        return &self.states[index];
    }
};

fn jpegQmTableValid(table: *const [47]JpegQmTableEntry) bool {
    // Structural necessary conditions only; they cannot prove a
    // transcription is the T.81 table, which is why decode still
    // refuses while jpeg_qm_table is null.
    for (table, 0..) |entry, i| {
        if (entry.qe == 0 or entry.qe >= 0x8000) return false;
        if (entry.next_mps >= 47 or entry.next_lps >= 47) return false;
        // Higher states estimate rarer LPS events: Qe must not
        // grow with the state index.
        if (i > 0 and entry.qe > table[i - 1].qe) return false;
    }
    var reachable: [47]bool = @splat(false);
    reachable[0] = true;
    var changed = true;
    while (changed) {
        changed = false;
        for (table, 0..) |entry, i| {
            if (!reachable[i]) continue;
            if (!reachable[entry.next_mps]) { reachable[entry.next_mps] = true; changed = true; }
            if (!reachable[entry.next_lps]) { reachable[entry.next_lps] = true; changed = true; }
        }
    }
    for (reachable) |ok| if (!ok) return false;
    return true;
}

// Statistical-model placeholders, explicitly unverified against
// T.81 Annex F: the context-bank sizes and the DC conditioning
// class shape below are invented allocation bounds, not the
// T.81 context layout. The real model must replace them and be
// confirmed with test vectors before any pixel is produced.
const jpeg_arith_dc_contexts: usize = 64;
const jpeg_arith_ac_contexts: usize = 256;

fn jpegArithDcClass(cond: *const JpegArithCond, table: usize, prev_diff: i32) ?usize {
    if (table > 3) return null;
    const lower: i32 = cond.dc_lower[table];
    const upper: i32 = cond.dc_upper[table];
    const mag: i32 = if (prev_diff < 0) -prev_diff else prev_diff;
    var category: usize = 0;
    var v = mag;
    while (v > 0) : (v >>= 1) category += 1;
    const band: usize = if (category <= lower) 0 else if (category <= upper) 1 else 2;
    const sign: usize = if (prev_diff < 0) 1 else 0;
    const class = band * 2 + sign;
    if (class >= jpeg_arith_dc_contexts) return null;
    return class;
}

const JpegQmDecoder = struct {
    data: []const u8,
    pos: usize = 0,
    a: u32 = 0x8000,
    c: u32 = 0,
    ct: i32 = 0,
    marker: ?u8 = null,
    // Index of the 0xFF that introduced `marker`; restart
    // handling resumes at marker_pos + 2, never re-reading the
    // marker byte as entropy data.
    marker_pos: usize = 0,

    fn byteIn(self: *JpegQmDecoder) u8 {
        // Unverified placeholder assumption: past a marker or the
        // end of data this feeds 0xFF padding. T.81 BYTEIN
        // behavior here must be confirmed with test vectors
        // before decode() is enabled; today decode() always
        // refuses, so the assumption cannot reach pixels.
        if (self.marker != null) return 0xFF;
        if (self.pos >= self.data.len) return 0xFF;
        const b = self.data[self.pos];
        self.pos += 1;
        if (b == 0xFF) {
            // FF00 is a stuffed data FF; FFFF..FFxx is fill
            // bytes before a marker; any other FFxx ends the
            // arithmetic segment.
            var look = self.pos;
            while (look < self.data.len and self.data[look] == 0xFF) look += 1;
            if (look >= self.data.len) {
                self.pos = look;
                return 0xFF;
            }
            if (self.data[look] == 0x00) {
                // Fill FFs then FF00 is still a stuffed data FF.
                self.pos = look + 1;
                return 0xFF;
            }
            self.marker = self.data[look];
            self.marker_pos = look - 1;
            self.pos = look + 1;
            return 0xFF;
        }
        return b;
    }

    fn init(self: *JpegQmDecoder) void {
        self.a = 0x8000;
        self.c = @as(u32, self.byteIn()) << 16;
        self.c |= @as(u32, self.byteIn()) << 8;
        self.ct = 0;
        self.renorm();
    }

    fn renorm(self: *JpegQmDecoder) void {
        while (self.a < 0x8000) {
            if (self.ct == 0) {
                self.c |= self.byteIn();
                self.ct = 8;
            }
            self.a <<= 1;
            self.c <<= 1;
            self.ct -= 1;
        }
    }

    fn resetForRestart(self: *JpegQmDecoder) bool {
        // Restart: consume the RSTn marker byteIn stopped at,
        // then re-initialize registers; contexts are reset by
        // the caller through JpegArithContexts.reset.
        const marker = self.marker orelse return false;
        if (marker < 0xD0 or marker > 0xD7) return false;
        self.pos = self.marker_pos + 2;
        self.marker = null;
        self.init();
        return true;
    }

    fn decode(self: *JpegQmDecoder, state: *JpegQmState) ?u1 {
        _ = self;
        if (state.index >= 47) return null;
        const table = jpeg_qm_table orelse return null;
        if (!jpegQmTableValid(&table)) return null;
        if (!jpegQmTableDigestOk(&table)) return null;
        // MPS/LPS exchange itself stays unimplemented until the
        // table and models are verified against test vectors.
        return null;
    }
};

// Same shape as jpegDecodeScan so the arithmetic path slots in
// without changing parseJpeg: entropy data slice, components,
// scan component indices, mode/band, restart interval, geometry,
// work budget; returns bytes consumed including any RST markers.
fn jpegDecodeScanArith(
    cond: *const JpegArithCond,
    data: []const u8,
    comps: *[4]JpegComp,
    scan_idx: [4]usize,
    ns: usize,
    mode: JpegScanMode,
    ss: usize,
    se: usize,
    al: u32,
    restart_interval: usize,
    w: usize,
    h: usize,
    hmax: usize,
    vmax: usize,
    work: *usize,
) ?usize {
    // Validated skeleton: geometry, band, context banks and
    // restart accounting are wired so the verified model drops
    // in without reshaping parseJpeg. The first entropy decode
    // still fails because the state table is unverified, so no
    // coefficient or pixel is ever produced here.
    if (ns == 0 or ns > 4 or w == 0 or h == 0 or hmax == 0 or vmax == 0) {
        g_image_error = "bad arithmetic JPEG scan geometry";
        return null;
    }
    if (ss > se or se > 63 or al > 13) {
        g_image_error = "bad arithmetic JPEG scan band";
        return null;
    }
    const mcux = (w + hmax * 8 - 1) / (hmax * 8);
    const mcuy = (h + vmax * 8 - 1) / (vmax * 8);
    var blocks_per_mcu: usize = 0;
    for (0..ns) |si| {
        const comp = comps[scan_idx[si]];
        blocks_per_mcu += if (ns == 1) 1 else comp.hs * comp.vs;
    }
    const total_mcus = if (ns == 1) blk: {
        const comp = comps[scan_idx[0]];
        break :blk comp.bw * comp.bh;
    } else mcux * mcuy;
    if (total_mcus == 0 or blocks_per_mcu == 0) {
        g_image_error = "empty arithmetic JPEG scan";
        return null;
    }
    work.* += total_mcus * blocks_per_mcu;
    if (work.* > 256_000_000) {
        g_image_error = "JPEG decode work budget exceeded";
        return null;
    }
    var dc_contexts = JpegArithContexts.init(jpeg_arith_dc_contexts * 4) orelse {
        g_image_error = "out of memory decoding JPEG";
        return null;
    };
    var ac_contexts = JpegArithContexts.init(jpeg_arith_ac_contexts * 4) orelse {
        g_image_error = "out of memory decoding JPEG";
        return null;
    };
    var decoder = JpegQmDecoder{ .data = data };
    decoder.init();
    var mcu: usize = 0;
    while (mcu < total_mcus) : (mcu += 1) {
        if (restart_interval > 0 and mcu > 0 and mcu % restart_interval == 0) {
            if (!decoder.resetForRestart()) {
                g_image_error = "missing JPEG restart marker in arithmetic scan";
                return null;
            }
            dc_contexts.reset();
            ac_contexts.reset();
        }
        for (0..ns) |si| {
            const comp = comps[scan_idx[si]];
            const class = jpegArithDcClass(cond, comp.dc_table, 0) orelse {
                g_image_error = "bad arithmetic JPEG DC conditioning class";
                return null;
            };
            const state = dc_contexts.get(comp.dc_table * jpeg_arith_dc_contexts + class) orelse return null;
            _ = ac_contexts.get(comp.ac_table * jpeg_arith_ac_contexts) orelse return null;
            _ = mode;
            if (decoder.decode(state) == null) {
                g_image_error = "arithmetic-coded JPEG entropy decoding is not implemented (DAC conditioning, QM registers and context banks are in place, state table/models unverified, pixels are not faked)";
                return null;
            }
        }
    }
    g_image_error = "arithmetic-coded JPEG entropy decoding is not implemented (state table/models unverified, pixels are not faked)";
    return null;
}

fn parseJpeg(data: []const u8) ?Image {
    if (data.len < 4 or data[0] != 0xFF or data[1] != 0xD8) return null;
    var qt: [4][64]u16 = @splat(@splat(0));
    var qt_present: [4]bool = @splat(false);
    var qt_pq: [4]u8 = @splat(0);
    var dc_tables: [4]JpegHuff = @splat(.{});
    var ac_tables: [4]JpegHuff = @splat(.{});
    var comps: [4]JpegComp = @splat(.{});
    var ncomp: usize = 0;
    var w: usize = 0;
    var h: usize = 0;
    var hmax: usize = 1;
    var vmax: usize = 1;
    var progressive = false;
    var arithmetic = false;
    var arith_cond = JpegArithCond{};
    var saw_dac = false;
    var saw_dht = false;
    var precision: usize = 8;
    var dnl_expected: usize = 0;
    var saw_dnl = false;
    var have_frame = false;
    var adobe_transform: ?u8 = null;
    var restart_interval: usize = 0;
    var scans: usize = 0;
    var work: usize = 0;
    var saw_eoi = false;
    var i: usize = 2;
    while (i + 1 < data.len) {
        if (data[i] != 0xFF) { g_image_error = "corrupt JPEG marker stream"; return null; }
        var marker = data[i + 1];
        while (marker == 0xFF and i + 2 < data.len) { i += 1; marker = data[i + 1]; }
        i += 2;
        if (marker == 0xD9) { saw_eoi = true; break; }
        if (marker == 0x01) continue; // TEM, no length
        if (marker >= 0xD0 and marker <= 0xD7) {
            g_image_error = "JPEG restart marker outside scan";
            return null;
        }
        if (marker == 0xD8) { g_image_error = "duplicate JPEG SOI"; return null; }
        if (i + 2 > data.len) { g_image_error = "truncated JPEG segment"; return null; }
        const seglen: usize = std.mem.readInt(u16, data[i..][0..2], .big);
        if (seglen < 2 or i + seglen > data.len) { g_image_error = "truncated JPEG segment"; return null; }
        const seg = data[i + 2 .. i + seglen];
        switch (marker) {
            0xDB => { // DQT
                var p: usize = 0;
                while (p < seg.len) {
                    const pq = seg[p] >> 4;
                    const tq = seg[p] & 15;
                    p += 1;
                    if (tq > 3 or pq > 1) { g_image_error = "bad JPEG quant table header"; return null; }
                    const nbytes: usize = if (pq == 0) 64 else 128;
                    if (p + nbytes > seg.len) { g_image_error = "truncated JPEG quant table"; return null; }
                    if (scans > 0 and qt_present[tq]) {
                        // Coefficients are stored unquantized and
                        // IDCT runs at the end, so a changed table
                        // would retroactively requantize earlier
                        // scans. Identical redefinition is fine.
                        for (0..64) |k| {
                            const want = if (pq == 0) seg[p + k] else std.mem.readInt(u16, seg[p + k * 2 ..][0..2], .big);
                            if (qt[tq][jpeg_zigzag[k]] != want) {
                                g_image_error = "JPEG quant table redefined after scan data";
                                return null;
                            }
                        }
                    }
                    for (0..64) |k| {
                        qt[tq][jpeg_zigzag[k]] = if (pq == 0) seg[p + k] else std.mem.readInt(u16, seg[p + k * 2 ..][0..2], .big);
                        if (qt[tq][jpeg_zigzag[k]] == 0) { g_image_error = "JPEG quantizer value is zero"; return null; }
                    }
                    if (have_frame and precision == 8 and pq == 1) {
                        g_image_error = "16-bit JPEG quant table in 8-bit frame";
                        return null;
                    }
                    qt_present[tq] = true;
                    qt_pq[tq] = @intCast(pq);
                    p += nbytes;
                }
            },
            0xC4 => { // DHT
                if (have_frame and arithmetic) { g_image_error = "JPEG Huffman table in arithmetic frame"; return null; }
                saw_dht = true;
                var p: usize = 0;
                while (p < seg.len) {
                    const class = seg[p] >> 4;
                    const id = seg[p] & 15;
                    p += 1;
                    if (id > 3 or class > 1 or p + 16 > seg.len) { g_image_error = "bad JPEG Huffman table header"; return null; }
                    var table = JpegHuff{ .present = true };
                    var total: usize = 0;
                    for (0..16) |k| { table.counts[k] = seg[p + k]; total += seg[p + k]; }
                    p += 16;
                    if (total == 0) { g_image_error = "empty JPEG Huffman table"; return null; }
                    if (total > 256 or p + total > seg.len) { g_image_error = "truncated JPEG Huffman table"; return null; }
                    // Canonical-code Kraft check: an overfull table
                    // is corrupt, not a decodable variant.
                    var code_space: usize = 0;
                    for (0..16) |k| {
                        code_space = (code_space + table.counts[k]) << 1;
                        if (code_space > (@as(usize, 1) << @intCast(k + 2))) {
                            g_image_error = "overfull JPEG Huffman table";
                            return null;
                        }
                    }
                    @memcpy(table.symbols[0..total], seg[p .. p + total]);
                    if (class == 0) {
                        for (table.symbols[0..total]) |sym| {
                            if (sym > 15) { g_image_error = "JPEG DC category out of range"; return null; }
                        }
                        dc_tables[id] = table;
                    } else {
                        ac_tables[id] = table;
                    }
                    p += total;
                }
            },
            0xC0, 0xC1, 0xC2, 0xC9, 0xCA => { // SOF0/1/2 Huffman, SOF9/10 arithmetic (SOF11 is lossless)
                if (have_frame) { g_image_error = "multiple JPEG frames"; return null; }
                if (seg.len < 6) { g_image_error = "truncated JPEG frame header"; return null; }
                if (seg[0] != 8 and seg[0] != 12) { g_image_error = "only 8/12-bit JPEG is supported"; return null; }
                if (marker == 0xC0 and seg[0] != 8) { g_image_error = "baseline JPEG precision must be 8"; return null; }
                precision = seg[0];
                if (precision == 8) {
                    for (0..4) |tq| {
                        if (qt_present[tq] and qt_pq[tq] == 1) {
                            g_image_error = "16-bit JPEG quant table in 8-bit frame";
                            return null;
                        }
                    }
                }
                h = std.mem.readInt(u16, seg[1..3], .big);
                w = std.mem.readInt(u16, seg[3..5], .big);
                ncomp = seg[5];
                if (h == 0) {
                    h = jpegFindDnl(data) orelse {
                        g_image_error = "JPEG height is deferred (DNL) but no valid DNL segment follows the first scan";
                        return null;
                    };
                    dnl_expected = h;
                }
                if (w == 0 or w *| h > 64_000_000 or (ncomp != 1 and ncomp != 3 and ncomp != 4)) {
                    g_image_error = "unsupported JPEG dimensions/components (1, 3 or 4 components)";
                    return null;
                }
                if (seg.len != 6 + ncomp * 3) { g_image_error = "bad JPEG frame header length"; return null; }
                progressive = marker == 0xC2 or marker == 0xCA;
                arithmetic = marker >= 0xC9;
                if (arithmetic and saw_dht) { g_image_error = "JPEG Huffman table in arithmetic frame"; return null; }
                if (!arithmetic and saw_dac) { g_image_error = "JPEG DAC segment in Huffman frame"; return null; }
                hmax = 1;
                vmax = 1;
                for (0..ncomp) |ci| {
                    comps[ci].id = seg[6 + ci * 3];
                    comps[ci].hs = seg[7 + ci * 3] >> 4;
                    comps[ci].vs = seg[7 + ci * 3] & 15;
                    comps[ci].tq = seg[8 + ci * 3];
                    if (comps[ci].hs == 0 or comps[ci].hs > 4 or comps[ci].vs == 0 or comps[ci].vs > 4 or comps[ci].tq > 3) {
                        g_image_error = "bad JPEG sampling factor or quant table id";
                        return null;
                    }
                    for (0..ci) |cj| {
                        if (comps[cj].id == comps[ci].id) { g_image_error = "duplicate JPEG component id"; return null; }
                    }
                    hmax = @max(hmax, comps[ci].hs);
                    vmax = @max(vmax, comps[ci].vs);
                }
                const mcux = (w + hmax * 8 - 1) / (hmax * 8);
                const mcuy = (h + vmax * 8 - 1) / (vmax * 8);
                var coef_total: usize = 0;
                for (0..ncomp) |ci| {
                    const comp = &comps[ci];
                    const samples_x = (w * comp.hs + hmax - 1) / hmax;
                    const samples_y = (h * comp.vs + vmax - 1) / vmax;
                    comp.bw = (samples_x + 7) / 8;
                    comp.bh = (samples_y + 7) / 8;
                    comp.gw = @max(comp.bw, mcux * comp.hs);
                    comp.gh = @max(comp.bh, mcuy * comp.vs);
                    coef_total += comp.gw * comp.gh * 64;
                    if (coef_total > 128_000_000) {
                        g_image_error = "JPEG coefficient plane too large";
                        return null;
                    }
                }
                for (0..ncomp) |ci| {
                    const comp = &comps[ci];
                    comp.coef = g_alloc.alloc(i16, comp.gw * comp.gh * 64) catch {
                        g_image_error = "out of memory decoding JPEG";
                        return null;
                    };
                    @memset(comp.coef, 0);
                }
                have_frame = true;
            },
            0xC3, 0xC5, 0xC6, 0xC7, 0xCB, 0xCD, 0xCE, 0xCF => {
                g_image_error = "lossless/differential JPEG frame is not supported";
                return null;
            },
            0xCC => {
                // DAC may redefine conditioning between scans;
                // conflicting values within the segment stream
                // are still rejected below.
                if (have_frame and !arithmetic) { g_image_error = "JPEG DAC segment in Huffman frame"; return null; }
                saw_dac = true;
                var p: usize = 0;
                if (seg.len == 0 or seg.len % 2 != 0) { g_image_error = "bad JPEG DAC segment length"; return null; }
                while (p < seg.len) {
                    const class = seg[p] >> 4;
                    const id = seg[p] & 15;
                    const cs = seg[p + 1];
                    p += 2;
                    if (id > 3 or class > 1) { g_image_error = "bad JPEG DAC table id"; return null; }
                    if (class == 0) {
                        const lower = cs >> 4;
                        const upper = cs & 15;
                        if (lower > upper) { g_image_error = "JPEG DAC DC conditioning bounds out of order"; return null; }
                        if (arith_cond.dc_seen[id] and arith_cond.dc_seen_scan[id] == @as(i32, @intCast(scans)) and
                            (arith_cond.dc_lower[id] != lower or arith_cond.dc_upper[id] != upper))
                        {
                            g_image_error = "conflicting JPEG DAC DC conditioning";
                            return null;
                        }
                        arith_cond.dc_seen[id] = true;
                        arith_cond.dc_seen_scan[id] = @intCast(scans);
                        arith_cond.dc_lower[id] = lower;
                        arith_cond.dc_upper[id] = upper;
                    } else if (cs == 0 or cs > 63) {
                        g_image_error = "JPEG DAC AC conditioning Kx out of range";
                        return null;
                    } else {
                        if (arith_cond.ac_seen[id] and arith_cond.ac_seen_scan[id] == @as(i32, @intCast(scans)) and arith_cond.ac_kx[id] != cs) {
                            g_image_error = "conflicting JPEG DAC AC conditioning";
                            return null;
                        }
                        arith_cond.ac_seen[id] = true;
                        arith_cond.ac_seen_scan[id] = @intCast(scans);
                        arith_cond.ac_kx[id] = cs;
                    }
                }
            },
            0xDC => {
                if (seg.len != 2) { g_image_error = "bad JPEG DNL segment length"; return null; }
                const nl: usize = std.mem.readInt(u16, seg[0..2], .big);
                if (dnl_expected == 0) { g_image_error = "JPEG DNL without deferred height"; return null; }
                if (scans != 1 or saw_dnl) { g_image_error = "JPEG DNL must follow the first scan exactly once"; return null; }
                if (nl == 0 or nl != h) { g_image_error = "JPEG DNL height does not match frame height"; return null; }
                saw_dnl = true;
            },
            0xDD => { // DRI
                if (seg.len != 2) { g_image_error = "bad JPEG restart interval segment"; return null; }
                restart_interval = std.mem.readInt(u16, seg[0..2], .big);
            },
            0xEE => { // APP14 Adobe transform
                if (seg.len == 12 and std.mem.eql(u8, seg[0..5], "Adobe")) {
                    if (scans > 0) { g_image_error = "JPEG Adobe APP14 after scan data"; return null; }
                    if (adobe_transform != null and adobe_transform.? != seg[11]) {
                        g_image_error = "conflicting JPEG Adobe APP14 transforms";
                        return null;
                    }
                    adobe_transform = seg[11];
                }
            },
            0xDA => { // SOS
                if (!have_frame) { g_image_error = "JPEG scan before frame header"; return null; }
                scans += 1;
                if (scans > 64) { g_image_error = "too many JPEG scans"; return null; }
                if (seg.len < 1) { g_image_error = "truncated JPEG scan header"; return null; }
                const ns: usize = seg[0];
                if (ns == 0 or ns > 4 or ns > ncomp or seg.len != 1 + ns * 2 + 3) {
                    g_image_error = "bad JPEG scan header";
                    return null;
                }
                const ss: usize = seg[1 + ns * 2];
                const se: usize = seg[2 + ns * 2];
                const ah: u32 = seg[3 + ns * 2] >> 4;
                const al: u32 = seg[3 + ns * 2] & 15;
                var scan_idx: [4]usize = @splat(0);
                var sampling_sum: usize = 0;
                for (0..ns) |si| {
                    const id = seg[1 + si * 2];
                    const tables = seg[2 + si * 2];
                    var found: ?usize = null;
                    for (0..ncomp) |cj| {
                        if (comps[cj].id == id) found = cj;
                    }
                    const ci = found orelse {
                        g_image_error = "JPEG scan references unknown component";
                        return null;
                    };
                    for (0..si) |sj| {
                        if (scan_idx[sj] == ci) { g_image_error = "JPEG scan lists a component twice"; return null; }
                    }
                    scan_idx[si] = ci;
                    comps[ci].dc_table = tables >> 4;
                    comps[ci].ac_table = tables & 15;
                    if (comps[ci].dc_table > 3 or comps[ci].ac_table > 3) {
                        g_image_error = "bad JPEG Huffman table id in scan";
                        return null;
                    }
                    sampling_sum += comps[ci].hs * comps[ci].vs;
                }
                if (ns > 1 and sampling_sum > 10) {
                    g_image_error = "JPEG interleaved MCU over 10 blocks";
                    return null;
                }
                var mode: JpegScanMode = undefined;
                var band_mask: u64 = 0;
                if (progressive) {
                    if (al > 13 or ah > 13) { g_image_error = "JPEG successive approximation bit position out of range"; return null; }
                    if (ss == 0) {
                        if (se != 0) { g_image_error = "JPEG DC scan must have Se=0"; return null; }
                        mode = if (ah == 0) .dc_first else .dc_refine;
                        band_mask = 1;
                    } else {
                        if (ns != 1) { g_image_error = "JPEG progressive AC scan must be single-component"; return null; }
                        if (se < ss or se > 63) { g_image_error = "JPEG spectral selection band out of range"; return null; }
                        mode = if (ah == 0) .ac_first else .ac_refine;
                        for (ss..se + 1) |k| band_mask |= @as(u64, 1) << @intCast(k);
                    }
                    if (ah > 0 and al != ah - 1) {
                        g_image_error = "JPEG refinement scan must have Al = Ah-1";
                        return null;
                    }
                } else {
                    if (ss != 0 or se != 63 or ah != 0 or al != 0) {
                        g_image_error = "bad sequential JPEG scan parameters";
                        return null;
                    }
                    mode = .sequential;
                    band_mask = ~@as(u64, 0);
                }
                for (0..ns) |si| {
                    const comp = &comps[scan_idx[si]];
                    if (!qt_present[comp.tq]) { g_image_error = "JPEG scan references missing quant table"; return null; }
                    if (!arithmetic and (mode == .sequential or mode == .dc_first or mode == .dc_refine) and !dc_tables[comp.dc_table].present and mode != .dc_refine) {
                        g_image_error = "JPEG scan references missing DC Huffman table";
                        return null;
                    }
                    if (!arithmetic and (mode == .sequential or mode == .ac_first or mode == .ac_refine) and !ac_tables[comp.ac_table].present) {
                        g_image_error = "JPEG scan references missing AC Huffman table";
                        return null;
                    }
                    if (ah == 0) {
                        if (comp.init_mask & band_mask != 0) {
                            g_image_error = "duplicate JPEG first scan for a coefficient band";
                            return null;
                        }
                    } else {
                        if (comp.init_mask & band_mask != band_mask) {
                            g_image_error = "JPEG refinement scan before its first scan";
                            return null;
                        }
                    }
                }
                const consumed = if (arithmetic)
                    jpegDecodeScanArith(&arith_cond, data[i + seglen ..], &comps, scan_idx, ns, mode, ss, se, al, restart_interval, w, h, hmax, vmax, &work) orelse return null
                else
                    jpegDecodeScan(data[i + seglen ..], &comps, scan_idx, ns, mode, ss, se, al, &dc_tables, &ac_tables, restart_interval, w, h, hmax, vmax, &work) orelse return null;
                for (0..ns) |si| comps[scan_idx[si]].init_mask |= band_mask;
                i += seglen + consumed;
                continue;
            },
            else => {},
        }
        i += seglen;
    }
    if (!have_frame or scans == 0) {
        g_image_error = "JPEG has no scan data";
        return null;
    }
    if (!saw_eoi) {
        g_image_error = "truncated JPEG (no EOI marker)";
        return null;
    }
    if (dnl_expected > 0 and !saw_dnl) {
        g_image_error = "JPEG DNL segment missing after first scan";
        return null;
    }
    for (0..ncomp) |ci| {
        if (comps[ci].init_mask != ~@as(u64, 0)) {
            g_image_error = "incomplete JPEG (some coefficient bands were never scanned)";
            return null;
        }
    }
    // IDCT each component plane, then convert to RGB. Adobe APP14
    // transform 0 and R/G/B component ids mean the planes already
    // are RGB; otherwise they are YCbCr (JFIF ids 1,2,3 included).
    if (adobe_transform) |transform| {
        const ok = switch (ncomp) {
            1 => transform == 0,
            3 => transform == 0 or transform == 1,
            4 => transform == 0 or transform == 2,
            else => false,
        };
        if (!ok) {
            g_image_error = "JPEG Adobe transform does not match component count";
            return null;
        }
    }
    const is_rgb = ncomp == 3 and ((comps[0].id == 'R' and comps[1].id == 'G' and comps[2].id == 'B') or
        (adobe_transform != null and adobe_transform.? == 0));
    var planes: [4][]u8 = .{ &.{}, &.{}, &.{}, &.{} };
    var plane_total: usize = 0;
    for (0..ncomp) |ci| {
        const comp = &comps[ci];
        const pw = comp.gw * 8;
        const ph = comp.gh * 8;
        plane_total += pw * ph;
        if (plane_total > 256 * 1024 * 1024) {
            g_image_error = "JPEG sample planes too large";
            return null;
        }
        planes[ci] = g_alloc.alloc(u8, pw * ph) catch {
            g_image_error = "out of memory decoding JPEG";
            return null;
        };
        for (0..comp.gh) |by| {
            for (0..comp.gw) |bx| {
                jpegIdctBlock(comp.coef[(by * comp.gw + bx) * 64 ..][0..64], &qt[comp.tq], planes[ci], pw, bx * 8, by * 8, precision);
            }
        }
    }
    const px = g_alloc.alloc(u8, w * h * 3) catch {
        g_image_error = "out of memory decoding JPEG";
        return null;
    };
    for (0..h) |y| {
        for (0..w) |x| {
            const di = (y * w + x) * 3;
            if (ncomp == 1) {
                const comp = &comps[0];
                const v = planes[0][y * comp.gw * 8 + x];
                px[di] = v; px[di + 1] = v; px[di + 2] = v;
            } else if (ncomp == 4) {
                var sample: [4]f32 = undefined;
                for (0..4) |ci| {
                    const comp = &comps[ci];
                    const sx = x * comp.hs / hmax;
                    const sy = y * comp.vs / vmax;
                    sample[ci] = @floatFromInt(planes[ci][sy * comp.gw * 8 + sx]);
                }
                var cmyk: [4]f32 = undefined;
                if (adobe_transform != null and adobe_transform.? == 2) {
                    const yy = sample[0];
                    const cb = sample[1] - 128.0;
                    const cr = sample[2] - 128.0;
                    cmyk[0] = 255.0 - @min(255.0, @max(0.0, yy + 1.402 * cr));
                    cmyk[1] = 255.0 - @min(255.0, @max(0.0, yy - 0.344136 * cb - 0.714136 * cr));
                    cmyk[2] = 255.0 - @min(255.0, @max(0.0, yy + 1.772 * cb));
                    cmyk[3] = 255.0 - sample[3];
                } else if (adobe_transform != null) {
                    for (0..4) |ci| cmyk[ci] = 255.0 - sample[ci];
                } else {
                    for (0..4) |ci| cmyk[ci] = sample[ci];
                }
                for (0..3) |ci| {
                    const v = (255.0 - cmyk[ci]) * (255.0 - cmyk[3]) / 255.0;
                    px[di + ci] = @intFromFloat(@min(255.0, @max(0.0, @round(v))));
                }
            } else {
                var sample: [3]f32 = undefined;
                for (0..3) |ci| {
                    const comp = &comps[ci];
                    const sx = x * comp.hs / hmax;
                    const sy = y * comp.vs / vmax;
                    sample[ci] = @floatFromInt(planes[ci][sy * comp.gw * 8 + sx]);
                }
                if (is_rgb) {
                    px[di] = @intFromFloat(sample[0]);
                    px[di + 1] = @intFromFloat(sample[1]);
                    px[di + 2] = @intFromFloat(sample[2]);
                } else {
                    const yy = sample[0];
                    const cb = sample[1] - 128.0;
                    const cr = sample[2] - 128.0;
                    px[di] = @intFromFloat(@min(255.0, @max(0.0, @round(yy + 1.402 * cr))));
                    px[di + 1] = @intFromFloat(@min(255.0, @max(0.0, @round(yy - 0.344136 * cb - 0.714136 * cr))));
                    px[di + 2] = @intFromFloat(@min(255.0, @max(0.0, @round(yy + 1.772 * cb))));
                }
            }
        }
    }
    return .{ .w = w, .h = h, .px = px };
}

fn parseImage(data: []const u8) ?Image {
    g_image_error = "unrecognized image format (PPM P6, PNG, or JPEG expected)";
    if (data.len >= 2 and data[0] == 'P' and data[1] == '6') {
        g_image_error = "corrupt PPM";
        return parsePpm(data);
    }
    if (data.len >= 8 and data[0] == 137 and data[1] == 80) return parsePng(data);
    if (data.len >= 2 and data[0] == 0xFF and data[1] == 0xD8) return parseJpeg(data);
    return null;
}

fn doSheet(args: []const []const u8) u8 {
    var out_path: []const u8 = "contact-sheet.ppm";
    var cols: usize = 4;
    var files: std.ArrayList([]const u8) = .empty;
    var seen_opts: std.ArrayList([]const u8) = .empty;
    var i: usize = 0;
    while (i < args.len) : (i += 1) {
        if (std.mem.eql(u8, args[i], "--out") or std.mem.eql(u8, args[i], "--cols")) {
            if (seenOption(&seen_opts, args[i])) { print("sheet: duplicate option: {s}\n", .{args[i]}); return 2; }
            if (i + 1 >= args.len) { print("sheet: option {s} needs a value\n", .{args[i]}); return 2; }
            if (std.mem.eql(u8, args[i], "--out")) {
                if (args[i + 1].len == 0) { print("sheet: empty --out value refused\n", .{}); return 2; }
                out_path = args[i + 1];
            } else {
                cols = parseCanonicalUsize(args[i + 1]) orelse {
                    print("sheet: invalid --cols: {s}\n", .{args[i + 1]});
                    return 2;
                };
            }
            i += 1;
        } else if (std.mem.startsWith(u8, args[i], "--")) {
            print("sheet: unknown option: {s}\n", .{args[i]});
            return 2;
        } else files.append(g_alloc, args[i]) catch return 1;
    }
    if (files.items.len == 0 or cols == 0 or cols > 256 or files.items.len > 10000) {
        print("usage: ifcm sheet [--out FILE.ppm] [--cols N] IMAGE.(ppm|png|jpg)...\n", .{});
        return 2;
    }
    for (files.items) |path| {
        if (sameFile(path, out_path)) {
            print("sheet: --out would overwrite an input image: {s}\n", .{path});
            return 2;
        }
    }
    const cw: usize = 256;
    const chh: usize = 175;
    const rows = (files.items.len + cols - 1) / cols;
    const W = cols * cw;
    const H = rows * chh;
    if (W *| H > 64_000_000) {
        print("sheet: canvas {d}x{d} too large\n", .{ W, H });
        return 2;
    }
    const canvas = g_alloc.alloc(u8, W * H * 3) catch return 1;
    @memset(canvas, 255);
    var ok: usize = 0;
    for (files.items, 0..) |path, idx| {
        const data = readFileLimit(path, 256 * 1024 * 1024) orelse {
            print("sheet: cannot read {s} (missing or over 256MB)\n", .{path});
            continue;
        };
        const img = parseImage(data) orelse {
            print("sheet: {s}: {s}\n", .{ path, g_image_error });
            continue;
        };
        ok += 1;
        // Letterbox: preserve aspect ratio inside the cell instead
        // of stretching every screenshot to the cell shape.
        const scale = @min(@as(f64, @floatFromInt(cw)) / @as(f64, @floatFromInt(img.w)), @as(f64, @floatFromInt(chh)) / @as(f64, @floatFromInt(img.h)));
        const dw: usize = @max(1, @as(usize, @intFromFloat(@floor(@as(f64, @floatFromInt(img.w)) * scale))));
        const dh: usize = @max(1, @as(usize, @intFromFloat(@floor(@as(f64, @floatFromInt(img.h)) * scale))));
        const ox = (idx % cols) * cw + (cw - dw) / 2;
        const oy = (idx / cols) * chh + (chh - dh) / 2;
        var y: usize = 0;
        while (y < dh) : (y += 1) {
            const sy = y * img.h / dh;
            var x: usize = 0;
            while (x < dw) : (x += 1) {
                const sx = x * img.w / dw;
                const si = (sy * img.w + sx) * 3;
                const di = ((oy + y) * W + ox + x) * 3;
                canvas[di] = img.px[si];
                canvas[di + 1] = img.px[si + 1];
                canvas[di + 2] = img.px[si + 2];
            }
        }
    }
    if (ok == 0) {
        print("sheet: no readable images; nothing written\n", .{});
        return 1;
    }
    // Atomic: a failed sheet never truncates the previous one.
    var ppm: std.ArrayList(u8) = .empty;
    ppm.appendSlice(g_alloc, std.fmt.allocPrint(g_alloc, "P6\n{d} {d}\n255\n", .{ W, H }) catch return 1) catch return 1;
    ppm.appendSlice(g_alloc, canvas) catch return 1;
    if (!writeFileAtomic(out_path, ppm.items)) {
        print("sheet: writing {s} failed\n", .{out_path});
        return 1;
    }
    print("sheet: {s} {d}x{d} images={d}/{d} cols={d}\n", .{ out_path, W, H, ok, files.items.len, cols });
    return if (ok == files.items.len) 0 else 1;
}
const FailClass = enum { timeout, crash, network, compile, link, missing, blank, other };
fn classifyFail(line: []const u8) FailClass {
    var lower_buf: [512]u8 = undefined;
    const n = @min(line.len, lower_buf.len);
    for (line[0..n], 0..) |ch, idx| lower_buf[idx] = std.ascii.toLower(ch);
    const l = lower_buf[0..n];
    const has = struct {
        fn f(hay: []const u8, needles: []const []const u8) bool {
            for (needles) |nd| {
                if (std.mem.indexOf(u8, hay, nd) != null) return true;
            }
            return false;
        }
    }.f;
    if (has(l, &.{ "timeout", "timed out", "deadline" })) return .timeout;
    if (has(l, &.{ "segfault", "segmentation", "abort", "panic", "signal=", "sigsegv", "sigabrt", "core dumped", "crash" })) return .crash;
    if (has(l, &.{ "403", "404", "429", "dns", "connection refused", "network", "tls", "certificate", "cloudflare", "captcha" })) return .network;
    if (has(l, &.{ "undefined symbol", "linker", "ld:", "duplicate symbol" })) return .link;
    if (has(l, &.{ "compile", "error:", "syntax" })) return .compile;
    if (has(l, &.{ "not found", "no such file", "missing", "cannot read", "unreadable" })) return .missing;
    if (has(l, &.{ "blank", "white screen", "invisible", "not rendered", "empty page" })) return .blank;
    return .other;
}
fn wordIn(line: []const u8, word: []const u8) bool {
    var i: usize = 0;
    while (std.mem.indexOfPos(u8, line, i, word)) |at| {
        const before_ok = at == 0 or !std.ascii.isAlphanumeric(line[at - 1]);
        const after = at + word.len;
        const after_ok = after >= line.len or !std.ascii.isAlphanumeric(line[after]);
        if (before_ok and after_ok) return true;
        i = at + 1;
    }
    return false;
}
fn doReport(args: []const []const u8) u8 {
    if (args.len == 0) {
        print("usage: ifcm report LOGFILE...\n", .{});
        return 2;
    }
    var pass: usize = 0;
    var fail: usize = 0;
    var unreadable: usize = 0;
    var counts: [8]usize = @splat(0);
    for (args) |path| {
        if (std.mem.startsWith(u8, path, "--")) {
            print("report: unknown option: {s}\n", .{path});
            return 2;
        }
        const data = readFile(path) orelse {
            print("report: cannot read {s}\n", .{path});
            unreadable += 1;
            counts[@intFromEnum(FailClass.missing)] += 1;
            continue;
        };
        var it = std.mem.splitScalar(u8, data, '\n');
        while (it.next()) |line| {
            // One verdict per line; FAIL wins so a line mentioning
            // both is never counted as a pass.
            if (wordIn(line, "FAIL") or wordIn(line, "FAILED") or wordIn(line, "FAILURE")) {
                fail += 1;
                const class = classifyFail(line);
                counts[@intFromEnum(class)] += 1;
                var shown_buf: [200]u8 = undefined;
                const shown_len = @min(line.len, shown_buf.len);
                @memcpy(shown_buf[0..shown_len], line[0..shown_len]);
                for (shown_buf[0..shown_len]) |*ch| {
                    if (ch.* < 0x20 or ch.* == 0x7f) ch.* = '?';
                }
                print("FAIL[{s}] {s}\n", .{ @tagName(class), shown_buf[0..shown_len] });
            } else if (wordIn(line, "PASS") or wordIn(line, "PASSED")) {
                pass += 1;
            }
        }
    }
    print("report: pass_lines={d} fail_lines={d} unreadable={d} total={d}\n", .{ pass, fail, unreadable, pass + fail });
    print("report: failures by class: timeout={d} crash={d} network={d} compile={d} link={d} missing={d} blank={d} other={d}\n", .{
        counts[@intFromEnum(FailClass.timeout)], counts[@intFromEnum(FailClass.crash)],
        counts[@intFromEnum(FailClass.network)], counts[@intFromEnum(FailClass.compile)],
        counts[@intFromEnum(FailClass.link)], counts[@intFromEnum(FailClass.missing)],
        counts[@intFromEnum(FailClass.blank)], counts[@intFromEnum(FailClass.other)],
    });
    if (pass + fail == 0 and unreadable == 0) print("report: no PASS/FAIL lines found; this is not a pass\n", .{});
    return if (fail == 0 and unreadable == 0 and pass > 0) 0 else 1;
}
fn doTemplate(args: []const []const u8) u8 {
    // ifcm template new [--name PART] FILE.zig
    // Without --name the file is the template verbatim. With --name
    // every template identifier (provides, if_template_* exports,
    // part name) is renamed so the copy builds as its own part
    // without colliding with the template's exports.
    var name: []const u8 = "";
    var file: []const u8 = "";
    var i: usize = 0;
    if (args.len == 0 or !std.mem.eql(u8, args[0], "new")) {
        print("usage: ifcm template new [--name PART] FILE.zig\n", .{});
        return 2;
    }
    i = 1;
    while (i < args.len) : (i += 1) {
        if (std.mem.eql(u8, args[i], "--name")) {
            if (i + 1 >= args.len) { print("template: --name needs a value\n", .{}); return 2; }
            if (name.len > 0) { print("template: duplicate --name\n", .{}); return 2; }
            if (args[i + 1].len == 0) { print("template: empty --name value refused\n", .{}); return 2; }
            name = args[i + 1];
            i += 1;
        } else if (std.mem.startsWith(u8, args[i], "--")) {
            print("template: unknown option: {s}\n", .{args[i]});
            return 2;
        } else if (file.len == 0) {
            file = args[i];
        } else {
            print("template: unexpected extra argument: {s}\n", .{args[i]});
            return 2;
        }
    }
    if (file.len == 0 or !std.mem.endsWith(u8, file, ".zig")) {
        print("usage: ifcm template new [--name PART] FILE.zig\n", .{});
        return 2;
    }
    if (name.len > 0 and !validModuleName(name)) {
        print("template: --name must be a plain identifier (not root/std/builtin): {s}\n", .{name});
        return 2;
    }
    if (name.len > 64 or inList(&[_][]const u8{ "abi", "illca", "fin", "template", "api", "libroot" }, name) or std.mem.startsWith(u8, name, "ifcore_")) {
        print("template: --name {s} collides with a built-in part; pick another name\n", .{name});
        return 2;
    }
    var src: []const u8 = @embedFile("template.zig");
    if (name.len > 0) {
        src = std.mem.replaceOwned(u8, g_alloc, src, "if_template_", std.fmt.allocPrint(g_alloc, "if_{s}_", .{name}) catch return 1) catch return 1;
        src = std.mem.replaceOwned(u8, g_alloc, src, "provides=template", std.fmt.allocPrint(g_alloc, "provides={s}", .{name}) catch return 1) catch return 1;
        src = std.mem.replaceOwned(u8, g_alloc, src, "\"template\"", std.fmt.allocPrint(g_alloc, "\"{s}\"", .{name}) catch return 1) catch return 1;
    }
    var pbuf: [4096]u8 = undefined;
    const pz = std.fmt.bufPrintSentinel(&pbuf, "{s}", .{file}, 0) catch return 1;
    // Exclusive create: no check-then-write race, and a symlink at
    // the target is not followed into an overwrite.
    const f = c.fopen(pz.ptr, "wbx") orelse {
        if (fileExists(file)) {
            print("template: {s} already exists, not overwritten\n", .{file});
        } else {
            print("template: cannot create {s}\n", .{file});
        }
        return 1;
    };
    const wrote = c.fwrite(src.ptr, 1, src.len, f) == src.len;
    const closed = c.fclose(f) == 0;
    if (!wrote or !closed) {
        _ = c.unlink(pz.ptr);
        print("template: writing {s} failed; partial file removed\n", .{file});
        return 1;
    }
    print("template: wrote {s} ({d} bytes); edit it, then: ifcm combo --files {s}\n", .{ file, src.len, file });
    return 0;
}

fn usage() void {
    print(
        \\usage:
        \\  ifcm help
        \\  ifcm list
        \\  ifcm gui
        \\  ifcm build --all [--os linux] [--distro generic] [--arch x86_64]
        \\             [--libc glibc|musl] [--package FMT] [--packages deb,rpm,...]
        \\             [--parts chunk00,chunk01] [--jobs N] [--root DIR] [--zig PATH]
        \\             [--out NAME] [--no-link] [--src DIR] [--strip]
        \\             [--optimize Debug|ReleaseSafe|ReleaseFast|ReleaseSmall]
        \\  ifcm combo [--preset illca|fin|core|template|minibrowser]
        \\             [--files a.zig,b.zig] [--folders dir1,dir2] [--discover dir1,dir2]
        \\             [--target TRIPLE] [--archive NAME] [--budget N]
        \\             [--jobs N] [--root DIR] [--zig PATH]
        \\  ifcm verify [--root DIR] [--zig PATH]
        \\  ifcm discover [--root DIR] [--folders dir1,dir2] [DIR...]
        \\  ifcm bindings [--out DIR]
        \\  ifcm template new [--name PART] FILE.zig
        \\  ifcm test -- COMMAND [ARGS...]
        \\  ifcm bench [--reps N] -- COMMAND [ARGS...]
        \\  ifcm measure -- COMMAND [ARGS...]
        \\  ifcm sheet [--out FILE.ppm] [--cols N] IMAGE.(ppm|png|jpg)...
        \\  ifcm report LOGFILE...
        \\build: sources are taken from --src, else ROOT or ROOT/src/zig;
        \\       objects and caches go under ROOT/objs, the program and
        \\       packages under ROOT/dist as iFTester-v0.1a1-OS-ARCH
        \\       (deb/rpm/arch/alpine add the family: linux-debian, linux-RHEL,
        \\       linux-arch, linux-alpine). --jobs N compiles up to N parts at
        \\       once within the memory budget (default 4).
        \\env: IFCM_ZIG/ZIG, IFCM_CMD_TIMEOUT_MS (0=none),
        \\     IFCM_MEM_BUDGET_MB (default 85% of MemAvailable, 0=unbounded),
        \\     IFCM_FIND_TIMEOUT_MS (default 120000, 0=none),
        \\     IFCM_NO_INDEX=1, IFCM_INDEX_DIR, IFCM_ADOPT_OBJECTS=1,
        \\     SOURCE_DATE_EPOCH (canonical seconds; pins package dates),
        \\     IFCM_SIGNING_POLICY=unsigned|require-signed (no signer yet:
        \\     require-signed and IFCM_SIGNING_KEY_ID refuse packaging)
        \\
    , .{});
}

fn readLine(buf: []u8) ?[]const u8 {
    var zbuf: [1024]u8 = @splat(0);
    if (c.fgets(&zbuf, zbuf.len, c.stdin) == null) return null;
    const s = std.mem.span(@as([*:0]u8, @ptrCast(&zbuf)));
    var bad = false;
    // Non-zero bytes after the first NUL mean the line held an
    // embedded NUL; the visible prefix is not the whole answer.
    for (zbuf[s.len + 1 ..]) |ch| {
        if (ch != 0) bad = true;
    }
    if (s.len == zbuf.len - 1 and s[s.len - 1] != '\n') {
        var drain: [1024]u8 = undefined;
        while (c.fgets(&drain, drain.len, c.stdin)) |more| {
            const ms = std.mem.span(@as([*:0]u8, @ptrCast(more)));
            if (ms.len == 0 or ms[ms.len - 1] == '\n') break;
        }
        bad = true;
    }
    const t = std.mem.trim(u8, s, " \r\n\t");
    if (bad or t.len > buf.len) {
        print("(input refused: too long or contains NUL; nothing built)\n", .{});
        return null;
    }
    @memcpy(buf[0..t.len], t);
    return buf[0..t.len];
}

fn guiPick(title: []const u8, items: []const []const u8) ?usize {
    print("\n== {s} ==\n", .{title});
    for (items, 0..) |it, i| print("  [{d}] {s}\n", .{ i + 1, it });
    while (true) {
        print("select number (empty = keep default, q = quit): ", .{});
        var buf: [256]u8 = undefined;
        const line = readLine(&buf) orelse {
            g_gui_eof = true;
            return null;
        };
        if (line.len == 0) return null;
        if (std.mem.eql(u8, line, "q") or std.mem.eql(u8, line, "quit")) {
            g_gui_eof = true;
            return null;
        }
        const n = parseCanonicalUsize(line) orelse {
            print("not a number: {s} (try again, empty = default, q = quit)\n", .{line});
            continue;
        };
        if (n < 1 or n > items.len) {
            print("out of range: {d} (1..{d}, try again)\n", .{ n, items.len });
            continue;
        }
        return n - 1;
    }
}

fn guiContains(haystack: []const u8, needle: []const u8) bool {
    if (needle.len == 0 or needle.len > haystack.len) return false;
    for (0..haystack.len - needle.len + 1) |at| {
        var match = true;
        for (needle, 0..) |ch, k| {
            if (std.ascii.toLower(haystack[at + k]) != std.ascii.toLower(ch)) match = false;
        }
        if (match) return true;
    }
    return false;
}

// Shared part-selection screen: nothing selected initially;
// toggle by number/range, a/n/i, /text search, /text+ select
// matches. An invalid token rejects the whole line unchanged.
// Returns null on q/quit/EOF (nothing built).
fn guiSelect(title: []const u8, labels: []const []const u8) ?[]bool {
    const selected = g_alloc.alloc(bool, labels.len) catch return null;
    @memset(selected, false);
    while (true) {
        print("\n== {s} ==\n", .{title});
        for (labels, 0..) |label, i| print("  [{d}] {s} {s}\n", .{ i + 1, if (selected[i]) "[x]" else "[ ]", label });
        print("  [a] select all  [n] select none  [i] invert  [/text] search  [/text+] select matches  [q] quit\ntoggle numbers/ranges (e.g. 1 3-5) / a / n / i / empty=done: ", .{});
        var buf: [1024]u8 = undefined;
        const line = readLine(&buf) orelse {
            print("\ngui: input closed, nothing built\n", .{});
            return null;
        };
        if (line.len == 0) return selected;
        const next_selected = g_alloc.dupe(bool, selected) catch return null;
        var valid = true;
        var tokens = std.mem.tokenizeAny(u8, line, " \t,");
        var token_count: usize = 0;
        while (tokens.next()) |token| {
            token_count += 1;
            if (std.mem.eql(u8, token, "q") or std.mem.eql(u8, token, "quit")) {
                print("\ngui: quit, nothing built\n", .{});
                return null;
            } else if (std.mem.eql(u8, token, "a")) {
                for (next_selected) |*sel| sel.* = true;
            } else if (std.mem.eql(u8, token, "n")) {
                for (next_selected) |*sel| sel.* = false;
            } else if (std.mem.eql(u8, token, "i")) {
                for (next_selected) |*sel| sel.* = !sel.*;
            } else if (token[0] == '/') {
                if (token.len == 1 or (token.len == 2 and token[1] == '+')) {
                    print("invalid search token: {s} (nothing changed)\n", .{token});
                    valid = false;
                    break;
                }
                const select_matches = token[token.len - 1] == '+' and token.len > 2;
                const needle = if (select_matches) token[1 .. token.len - 1] else token[1..];
                var matches: usize = 0;
                for (labels, 0..) |label, ci| {
                    if (guiContains(label, needle)) {
                        matches += 1;
                        if (select_matches) {
                            next_selected[ci] = true;
                        } else {
                            print("  match [{d}] {s} {s}\n", .{ ci + 1, if (next_selected[ci]) "[x]" else "[ ]", label });
                        }
                    }
                }
                if (matches == 0) print("  no part matches '{s}'\n", .{needle});
                if (select_matches) print("  selected {d} match(es) for '{s}'\n", .{ matches, needle });
            } else if (std.mem.indexOfScalar(u8, token, '-')) |dash| {
                const lo = parseCanonicalUsize(token[0..dash]) orelse {
                    print("invalid range: {s}\n", .{token});
                    valid = false;
                    break;
                };
                const hi = parseCanonicalUsize(token[dash + 1 ..]) orelse {
                    print("invalid range: {s}\n", .{token});
                    valid = false;
                    break;
                };
                if (lo < 1 or hi > labels.len or lo > hi) {
                    print("range out of bounds: {s} (1..{d})\n", .{ token, labels.len });
                    valid = false;
                    break;
                }
                for (lo..hi + 1) |n| next_selected[n - 1] = !next_selected[n - 1];
            } else {
                const n = parseCanonicalUsize(token) orelse {
                    print("invalid token: {s} (nothing changed)\n", .{token});
                    valid = false;
                    break;
                };
                if (n < 1 or n > labels.len) {
                    print("out of range: {d} (1..{d}, nothing changed)\n", .{ n, labels.len });
                    valid = false;
                    break;
                }
                next_selected[n - 1] = !next_selected[n - 1];
            }
        }
        if (valid and token_count > 0) @memcpy(selected, next_selected);
    }
}

// Combo mode: any folder trees of declared .zig parts (comma
// separated), an optional preset, target triple and budget,
// selected on the same screen as chunks and built through
// buildCombo (dependency closure, cache, archive) instead of
// doBuild. Selection still starts empty; a preset only adds its
// parts after the explicit preset pick, never preselects rows.
fn guiCombo() u8 {
    print("\nfolders with declared .zig parts, comma separated (relative to root, empty/q = cancel): ", .{});
    var buf: [1024]u8 = undefined;
    const line = readLine(&buf) orelse {
        print("\ngui: input closed, nothing built\n", .{});
        return 0;
    };
    if (line.len == 0 or std.mem.eql(u8, line, "q") or std.mem.eql(u8, line, "quit")) {
        print("gui: cancelled, nothing built\n", .{});
        return 0;
    }
    const folders_line = g_alloc.dupe(u8, line) catch return 1;
    var declared: std.ArrayList(DeclEntry) = .empty;
    var labels: std.ArrayList([]const u8) = .empty;
    var seen_paths = std.StringHashMap(void).init(g_alloc);
    var folder_count: usize = 0;
    var folder_it = std.mem.splitScalar(u8, folders_line, ',');
    while (folder_it.next()) |raw_folder| {
        const folder = std.mem.trim(u8, raw_folder, " \t\r");
        if (folder.len == 0) {
            print("gui: empty folder in list; nothing built\n", .{});
            return 2;
        }
        folder_count += 1;
        if (folder_count > 32) {
            print("gui: at most 32 folders; nothing built\n", .{});
            return 2;
        }
        const folder_path = if (std.mem.startsWith(u8, folder, "/"))
            folder
        else
            std.fmt.allocPrint(g_alloc, "{s}/{s}", .{ g_root, folder }) catch return 1;
        const entries = discoverEntries(folder_path) orelse {
            print("gui: cannot scan folder {s}; nothing built\n", .{folder_path});
            return 1;
        };
        var declared_here: usize = 0;
        for (entries.items) |indexed| {
            const fresh = parseDecl(indexed.path);
            if (fresh.provides.len == 0) continue;
            const entry = DeclEntry{
                .path = indexed.path,
                .provides = fresh.provides,
                .decl_error = fresh.decl_error,
            };
            declared_here += 1;
            const key = normalizePath(entry.path);
            if (seen_paths.contains(key)) continue;
            seen_paths.put(g_alloc.dupe(u8, key) catch return 1, {}) catch return 1;
            declared.append(g_alloc, entry) catch return 1;
            labels.append(g_alloc, std.fmt.allocPrint(g_alloc, "{s}  ({s}){s}", .{
                entry.provides,
                entry.path,
                if (entry.decl_error.len > 0) "  [bad declaration]" else "",
            }) catch return 1) catch return 1;
        }
        if (declared_here == 0) {
            print("gui: no declared parts under {s}; nothing built\n", .{folder_path});
            return 0;
        }
    }
    if (folder_count == 0 or declared.items.len == 0) {
        print("gui: no declared parts; nothing built\n", .{});
        return 0;
    }
    if (declared.items.len > max_combo_parts) {
        print("gui: {d} declared parts exceeds the {d}-part combination cap; narrow the folders\n", .{ declared.items.len, max_combo_parts });
        return 2;
    }
    const presets = [_][]const u8{ "none", "illca", "fin", "core", "template" };
    var preset: []const u8 = "";
    if (guiPick("Preset (added to the selection)", &presets)) |pi| {
        if (pi > 0) preset = presets[pi];
    }
    if (g_gui_eof) { print("\ngui: input closed, nothing built\n", .{}); return 0; }
    const selected = guiSelect("Parts (declared in folders)", labels.items) orelse return 0;
    var files: std.ArrayList(ComboFile) = .empty;
    for (declared.items, 0..) |entry, i| {
        if (!selected[i]) continue;
        // Selected parts are re-parsed from disk: the discover
        // index only lists candidates, it never supplies the
        // declarations a build trusts.
        const fresh = parseDecl(entry.path);
        if (!std.mem.eql(u8, fresh.provides, entry.provides)) {
            print("gui: declaration of {s} changed since listing; nothing built\n", .{entry.path});
            return 1;
        }
        files.append(g_alloc, fresh) catch return 1;
    }
    if (preset.len > 0) {
        const preset_files = collectCombo(preset, "", "", "") orelse return 1;
        for (preset_files.items) |pf| {
            var dup = false;
            for (files.items) |existing| {
                if (std.mem.eql(u8, normalizePath(existing.path), normalizePath(pf.path))) dup = true;
            }
            if (!dup) files.append(g_alloc, pf) catch return 1;
        }
    }
    if (files.items.len == 0) {
        print("gui: no parts selected; nothing built (selection starts empty by design)\n", .{});
        return 0;
    }
    var target: []const u8 = "";
    while (true) {
        print("target triple (empty = host, q = cancel): ", .{});
        var tbuf: [256]u8 = undefined;
        const tline = readLine(&tbuf) orelse return 0;
        if (tline.len == 0) break;
        if (std.mem.eql(u8, tline, "q") or std.mem.eql(u8, tline, "quit")) {
            print("gui: cancelled, nothing built\n", .{});
            return 0;
        }
        if (!validTargetTriple(tline)) {
            print("invalid target triple: {s} (try again)\n", .{tline});
            continue;
        }
        target = g_alloc.dupe(u8, tline) catch return 1;
        break;
    }
    var budget: usize = 64 * 1024 * 1024;
    while (true) {
        print("budget in MB (empty = 64, q = cancel): ", .{});
        var bbuf: [256]u8 = undefined;
        const bline = readLine(&bbuf) orelse return 0;
        if (bline.len == 0) break;
        if (std.mem.eql(u8, bline, "q") or std.mem.eql(u8, bline, "quit")) {
            print("gui: cancelled, nothing built\n", .{});
            return 0;
        }
        const mb = parseCanonicalUsize(bline) orelse {
            print("invalid budget: {s} (try again)\n", .{bline});
            continue;
        };
        if (mb == 0 or mb > 4096) {
            print("budget must be 1..4096 MB (try again)\n", .{});
            continue;
        }
        budget = mb * 1024 * 1024;
        break;
    }
    var archive: []const u8 = "libifcore.a";
    while (true) {
        print("archive name (empty = libifcore.a, q = cancel): ", .{});
        var abuf: [256]u8 = undefined;
        const aline = readLine(&abuf) orelse return 0;
        if (aline.len == 0) break;
        if (std.mem.eql(u8, aline, "q") or std.mem.eql(u8, aline, "quit")) {
            print("gui: cancelled, nothing built\n", .{});
            return 0;
        }
        if (!validArchiveName(aline)) {
            print("invalid archive name: {s} (try again)\n", .{aline});
            continue;
        }
        archive = g_alloc.dupe(u8, aline) catch return 1;
        break;
    }
    print("\nselected: folders={d} preset={s} parts={d} target={s} budget={d} archive={s}\nbuild now? [y/N]: ", .{
        folder_count,
        if (preset.len > 0) preset else "none",
        files.items.len,
        if (target.len > 0) target else "host",
        budget,
        archive,
    });
    var cbuf: [256]u8 = undefined;
    const confirm = readLine(&cbuf) orelse return 0;
    if (!std.mem.eql(u8, confirm, "y") and !std.mem.eql(u8, confirm, "Y") and !std.mem.eql(u8, confirm, "yes")) {
        print("gui: cancelled, nothing built\n", .{});
        return 0;
    }
    if (target.len > 0) g_combo_target = target;
    return if (buildCombo(files.items, budget, archive)) 0 else 1;
}

const GuiPartRows = struct {
    labels: [][]const u8,
    folder_rows: usize,
    folder_masks: [][CHUNKS.len]bool,
};

// Parts screen rows: one folder row per directory the chunks draw
// their modules from (selecting it selects every chunk that imports
// from that folder), then one file row per chunk listing its modules.
fn guiPartRows() ?GuiPartRows {
    var folders: std.ArrayList([]const u8) = .empty;
    var masks: std.ArrayList([CHUNKS.len]bool) = .empty;
    var file_labels: std.ArrayList([]const u8) = .empty;
    const src_ok = resolveSourceDir(&CHUNKS);
    const base = if (src_ok) g_src else "";
    if (src_ok) {
        folders.append(g_alloc, g_alloc.dupe(u8, base) catch return null) catch return null;
        masks.append(g_alloc, @splat(true)) catch return null;
    }
    for (CHUNKS, 0..) |ch, ci| {
        var mods: std.ArrayList(u8) = .empty;
        if (src_ok) {
            const path = std.fmt.allocPrint(g_alloc, "{s}/{s}.zig", .{ base, ch }) catch return null;
            if (readFile(path)) |data| {
                for (scanImports(data).items) |imp| {
                    if (imp.c_include or !std.mem.endsWith(u8, imp.rel, ".zig")) continue;
                    mods.append(g_alloc, ' ') catch return null;
                    mods.appendSlice(g_alloc, imp.rel[0 .. imp.rel.len - 4]) catch return null;
                    const sub = std.fs.path.dirname(imp.rel) orelse continue;
                    const folder = std.fmt.allocPrint(g_alloc, "{s}/{s}", .{ base, sub }) catch return null;
                    var found: ?usize = null;
                    for (folders.items, 0..) |f, fi| {
                        if (std.mem.eql(u8, f, folder)) found = fi;
                    }
                    if (found == null) {
                        folders.append(g_alloc, folder) catch return null;
                        masks.append(g_alloc, @splat(false)) catch return null;
                        found = folders.items.len - 1;
                    }
                    masks.items[found.?][ci] = true;
                }
            }
        }
        file_labels.append(g_alloc, std.fmt.allocPrint(g_alloc, "file    {s}.zig:{s}", .{ ch, mods.items }) catch return null) catch return null;
    }
    var labels: std.ArrayList([]const u8) = .empty;
    for (folders.items, masks.items) |f, m| {
        var n: usize = 0;
        for (m) |b| n += @intFromBool(b);
        labels.append(g_alloc, std.fmt.allocPrint(g_alloc, "folder  {s}/  ({d} part{s})", .{ f, n, if (n == 1) "" else "s" }) catch return null) catch return null;
    }
    labels.appendSlice(g_alloc, file_labels.items) catch return null;
    return .{ .labels = labels.items, .folder_rows = folders.items.len, .folder_masks = masks.items };
}

fn gui() u8 {
    print("【iFCM】 illca-Fin Core Maker\n", .{});
    print("root: {s}  zig: {s}\n", .{ g_root, g_zig });
    if (guiPick("Build kind", &[_][]const u8{ "chunk build (iFTester parts)", "combo build (arbitrary folder parts)" })) |kind| {
        if (kind == 1) return guiCombo();
    }
    if (g_gui_eof) { print("\ngui: input closed, nothing built\n", .{}); return 0; }
    var o = Opts{};
    if (guiPick("OS", &OSES)) |i| o.os = OSES[i];
    if (g_gui_eof) { print("\ngui: input closed, nothing built\n", .{}); return 0; }
    if (std.mem.eql(u8, o.os, "linux")) {
        if (guiPick("Linux distro", &DISTROS)) |i| o.distro = DISTROS[i];
        if (g_gui_eof) { print("\ngui: input closed, nothing built\n", .{}); return 0; }
    }
    if (guiPick("Architecture", &ARCHES)) |i| o.arch = ARCHES[i];
    if (g_gui_eof) { print("\ngui: input closed, nothing built\n", .{}); return 0; }
    if (std.mem.eql(u8, o.os, "linux") or std.mem.eql(u8, o.os, "android")) {
        if (guiPick("Libc", &[_][]const u8{ "glibc", "musl" })) |i| o.libc = if (i == 0) "glibc" else "musl";
        if (g_gui_eof) { print("\ngui: input closed, nothing built\n", .{}); return 0; }
    }
    // Parts: nothing selected initially; toggle by number, empty line = done.
    // A line may hold several tokens: numbers, ranges (2-5), a/n/i,
    // /text (search, case-insensitive), /text+ (select matches).
    // An invalid token rejects the whole line with no state change,
    // instead of silently ignoring the typo.
    const rows = guiPartRows() orelse {
        print("gui: out of memory; nothing built\n", .{});
        return 1;
    };
    const selected = guiSelect("Parts (folder/file)", rows.labels) orelse return 0;
    var chosen: [CHUNKS.len]bool = @splat(false);
    for (rows.folder_masks, 0..) |mask, fi| {
        if (!selected[fi]) continue;
        for (mask, 0..) |b, ci| chosen[ci] = chosen[ci] or b;
    }
    for (CHUNKS, 0..) |ch, i| {
        if (selected[rows.folder_rows + i] or chosen[i]) o.parts.append(g_alloc, ch) catch {
            print("gui: out of memory; nothing built\n", .{});
            return 1;
        };
    }
    if (o.parts.items.len == 0) {
        print("gui: no parts selected; nothing built (selection starts empty by design)\n", .{});
        return 0;
    }
    if (guiPick("Package", &PACKAGES)) |i| o.package = PACKAGES[i];
    if (g_gui_eof) { print("\ngui: input closed, nothing built\n", .{}); return 0; }
    o.out = defaultOutName(o);
    if (!validateOpts(o)) {
        print("gui: selection is not buildable; nothing built\n", .{});
        return 2;
    }
    print("\nselected: os={s} distro={s} arch={s} libc={s} package={s} out=dist/{s}\nparts ({d}):", .{ o.os, o.distro, o.arch, o.libc, o.package, o.out, o.parts.items.len });
    for (o.parts.items) |p| print(" {s}", .{p});
    print("\nbuild now? [y/N]: ", .{});
    var buf: [256]u8 = undefined;
    const line = readLine(&buf) orelse return 0;
    if (!std.mem.eql(u8, line, "y") and !std.mem.eql(u8, line, "Y") and !std.mem.eql(u8, line, "yes")) {
        print("gui: cancelled, nothing built\n", .{});
        return 0;
    }
    return doBuild(o);
}

pub fn main(init: std.process.Init.Minimal) u8 {
    const code = mainInner(init);
    if (code == 0 and g_print_failed.load(.seq_cst)) return 1;
    return code;
}

fn mainInner(init: std.process.Init.Minimal) u8 {
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    g_locked_alloc = .{ .child = arena.allocator() };
    g_alloc = g_locked_alloc.allocator();
    if (c.getenv("IFCM_ZIG") orelse c.getenv("ZIG")) |z| {
        if (z[0] == 0) {
            print("IFCM_ZIG/ZIG is set but empty; refusing an unnamed toolchain\n", .{});
            return 2;
        }
        g_zig = std.mem.span(z);
    }
    if (c.getenv("IFCM_FIND_TIMEOUT_MS")) |t| {
        const parsed_find = parseCanonicalUsize(std.mem.span(t)) orelse {
            print("invalid IFCM_FIND_TIMEOUT_MS: {s} (milliseconds, 0 = no timeout)\n", .{std.mem.span(t)});
            return 2;
        };
        g_find_timeout_ms = @intCast(@min(parsed_find, 86_400_001));
        if (g_find_timeout_ms < 0 or g_find_timeout_ms > 24 * 60 * 60 * 1000) {
            print("IFCM_FIND_TIMEOUT_MS must be 0..86400000\n", .{});
            return 2;
        }
    }
    if (c.getenv("IFCM_CMD_TIMEOUT_MS")) |t| {
        const text = std.mem.span(t);
        const parsed_cmd = parseCanonicalUsize(text) orelse {
            print("invalid IFCM_CMD_TIMEOUT_MS: {s} (milliseconds, 0 = no timeout)\n", .{text});
            return 2;
        };
        g_cmd_timeout_ms = @intCast(@min(parsed_cmd, 86_400_001));
        if (g_cmd_timeout_ms < 0 or g_cmd_timeout_ms > 24 * 60 * 60 * 1000) {
            print("IFCM_CMD_TIMEOUT_MS must be 0..86400000\n", .{});
            return 2;
        }
    }
    const argv = init.args.vector;
    var args: std.ArrayList([]const u8) = .empty;
    for (argv) |a| args.append(g_alloc, std.mem.span(a)) catch return 1;
    if (args.items.len != argv.len) return 1;
    if (args.items.len < 2) {
        usage();
        return 0;
    }
    const cmd = args.items[1];
    if (std.mem.eql(u8, cmd, "help") or std.mem.eql(u8, cmd, "--help") or std.mem.eql(u8, cmd, "-h")) {
        if (args.items.len > 2) { print("help: unexpected extra argument: {s}\n", .{args.items[2]}); return 2; }
        usage();
        return 0;
    }
    if (std.mem.eql(u8, cmd, "list")) {
        if (args.items.len > 2) { print("list: unexpected extra argument: {s}\n", .{args.items[2]}); return 2; }
        print("os:", .{});
        for (OSES) |x| print(" {s}", .{x});
        print("\ndistro:", .{});
        for (DISTROS) |x| print(" {s}", .{x});
        print("\narch:", .{});
        for (ARCHES) |x| print(" {s}", .{x});
        print("\nparts:", .{});
        for (CHUNKS) |x| print(" {s}", .{x});
        print("\npackages:", .{});
        for (PACKAGES) |x| print(" {s}", .{x});
        print("\n", .{});
        return 0;
    }
    if (!parseSourceDateEpoch()) return 2;
    if (std.mem.eql(u8, cmd, "gui")) {
        if (args.items.len > 2) { print("gui: unexpected extra argument: {s}\n", .{args.items[2]}); return 2; }
        return gui();
    }
    if (std.mem.eql(u8, cmd, "combo")) return doCombo(args.items[2..]);
    if (std.mem.eql(u8, cmd, "verify")) return doVerify(args.items[2..]);
    if (std.mem.eql(u8, cmd, "discover")) return doDiscover(args.items[2..]);
    if (std.mem.eql(u8, cmd, "bindings")) return doBindings(args.items[2..]);
    if (std.mem.eql(u8, cmd, "test")) return doTest(args.items[2..]);
    if (std.mem.eql(u8, cmd, "bench")) return doBench(args.items[2..]);
    if (std.mem.eql(u8, cmd, "measure")) return doMeasure(args.items[2..]);
    if (std.mem.eql(u8, cmd, "sheet")) return doSheet(args.items[2..]);
    if (std.mem.eql(u8, cmd, "report")) return doReport(args.items[2..]);
    if (std.mem.eql(u8, cmd, "template")) return doTemplate(args.items[2..]);
    if (std.mem.eql(u8, cmd, "build")) {
        var o = Opts{};
        var seen_opts: std.ArrayList([]const u8) = .empty;
        var i: usize = 2;
        while (i < args.items.len) : (i += 1) {
            const a = args.items[i];
            if (seenOption(&seen_opts, a)) {
                print("build: duplicate option: {s}\n", .{a});
                return 2;
            }
            const needs_value = inList(&[_][]const u8{ "--os", "--distro", "--arch", "--libc", "--package", "--packages", "--out", "--root", "--src", "--zig", "--jobs", "--parts", "--optimize" }, a);
            if (needs_value and i + 1 >= args.items.len) {
                print("build: option {s} needs a value\n", .{a});
                return 2;
            }
            const next = if (i + 1 < args.items.len) args.items[i + 1] else "";
            if (std.mem.eql(u8, a, "--all")) o.all = true else if (std.mem.eql(u8, a, "--no-link")) o.link = false else if (std.mem.eql(u8, a, "--os")) {
                o.os = next;
                i += 1;
            } else if (std.mem.eql(u8, a, "--distro")) {
                o.distro = next;
                i += 1;
            } else if (std.mem.eql(u8, a, "--arch")) {
                o.arch = next;
                i += 1;
            } else if (std.mem.eql(u8, a, "--libc")) {
                o.libc = next;
                i += 1;
            } else if (std.mem.eql(u8, a, "--package")) {
                o.package = next;
                i += 1;
            } else if (std.mem.eql(u8, a, "--packages")) {
                var it = std.mem.splitScalar(u8, next, ',');
                while (it.next()) |raw| {
                    const pkg = std.mem.trim(u8, raw, " \t\r");
                    if (pkg.len == 0) {
                        print("build: empty entry in --packages list\n", .{});
                        return 2;
                    }
                    o.packages.append(g_alloc, pkg) catch return 1;
                }
                if (o.packages.items.len == 0 or o.packages.items.len > PACKAGES.len) {
                    print("build: --packages must name 1..{d} formats\n", .{PACKAGES.len});
                    return 2;
                }
                i += 1;
            } else if (std.mem.eql(u8, a, "--out")) {
                o.out = next;
                i += 1;
            } else if (std.mem.eql(u8, a, "--root")) {
                if (next.len == 0) { print("empty --root value refused\n", .{}); return 2; }
                g_root = next;
                g_root_explicit = true;
                i += 1;
            } else if (std.mem.eql(u8, a, "--strip")) o.strip = true else if (std.mem.eql(u8, a, "--src")) {
                if (next.len == 0) { print("empty --src value refused\n", .{}); return 2; }
                g_src = next;
                i += 1;
            } else if (std.mem.eql(u8, a, "--zig")) {
                if (next.len == 0) { print("empty --zig value refused\n", .{}); return 2; }
                g_zig = next;
                i += 1;
            } else if (std.mem.eql(u8, a, "--optimize")) {
                o.optimize = next;
                i += 1;
            } else if (std.mem.eql(u8, a, "--jobs")) {
                g_jobs = parseCanonicalUsize(next) orelse {
                    print("build: invalid --jobs: {s}\n", .{next});
                    return 2;
                };
                i += 1;
            } else if (std.mem.eql(u8, a, "--parts")) {
                var it = std.mem.splitScalar(u8, next, ',');
                while (it.next()) |raw| {
                    const part = std.mem.trim(u8, raw, " \t\r");
                    if (part.len == 0) {
                        print("build: empty entry in --parts list\n", .{});
                        return 2;
                    }
                    o.parts.append(g_alloc, part) catch return 1;
                }
                i += 1;
            } else {
                print("unknown option: {s}\n", .{a});
                usage();
                return 2;
            }
        }
        return doBuild(o);
    }
    usage();
    return 2;
}
