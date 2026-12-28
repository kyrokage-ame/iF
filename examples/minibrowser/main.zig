const builtin = @import("builtin");

extern fn printf(fmt: [*:0]const u8, ...) c_int;
extern fn fprintf(f: ?*anyopaque, fmt: [*:0]const u8, ...) c_int;
extern fn fflush(f: ?*anyopaque) c_int;
extern fn fgets(buf: [*]u8, n: c_int, f: ?*anyopaque) ?[*]u8;
extern fn fopen(path: [*:0]const u8, mode: [*:0]const u8) ?*anyopaque;
extern fn fclose(f: ?*anyopaque) c_int;
extern fn fwrite(ptr: *const anyopaque, size: usize, n: usize, f: ?*anyopaque) usize;
extern fn malloc(n: usize) ?[*]u8;
extern fn free(p: ?*anyopaque) void;
extern fn strcmp(a: [*:0]const u8, b: [*:0]const u8) c_int;
extern fn strncmp(a: [*:0]const u8, b: [*:0]const u8, n: usize) c_int;
extern fn strlen(s: [*:0]const u8) usize;
extern fn strcpy(dst: [*]u8, src: [*:0]const u8) [*]u8;
extern fn strtol(s: [*:0]const u8, end: ?*[*]u8, base: c_int) c_long;
extern fn strtod(s: [*:0]const u8, end: ?*[*]u8) f64;
extern fn __acrt_iob_func(index: c_uint) ?*anyopaque;

extern fn if_host_render(url: ?[*:0]const u8, device_width: c_int, device_height: c_int, dpr: f32, mobile_mode: c_int, scroll_y: f32, run_scripts: c_int, flags: c_int, out_rgba: ?[*]u8, out_cap: usize, out_width: ?*c_int, out_height: ?*c_int, out_content_height: ?*f32, out_scale: ?*f32, title_buf: ?[*]u8, title_cap: usize, final_url_buf: ?[*]u8, final_url_cap: usize, err_buf: ?[*]u8, err_cap: usize) c_int;
extern fn if_host_link_count() c_int;
extern fn if_host_stats(out_engine_used: ?*usize, out_engine_peak: ?*usize, out_rss_bytes: ?*usize, out_cpu_percent: ?*f32) c_int;
extern fn if_host_clear_cache() void;

const is_darwin = builtin.os.tag == .macos or builtin.os.tag == .ios or builtin.os.tag == .tvos or builtin.os.tag == .watchos or builtin.os.tag == .visionos;

fn streamIn() ?*anyopaque {
    if (builtin.os.tag == .windows) return __acrt_iob_func(0);
    if (is_darwin) return @extern(*?*anyopaque, .{ .name = "__stdinp" }).*;
    return @extern(*?*anyopaque, .{ .name = "stdin" }).*;
}

fn streamOut() ?*anyopaque {
    if (builtin.os.tag == .windows) return __acrt_iob_func(1);
    if (is_darwin) return @extern(*?*anyopaque, .{ .name = "__stdoutp" }).*;
    return @extern(*?*anyopaque, .{ .name = "stdout" }).*;
}

fn streamErr() ?*anyopaque {
    if (builtin.os.tag == .windows) return __acrt_iob_func(2);
    if (is_darwin) return @extern(*?*anyopaque, .{ .name = "__stderrp" }).*;
    return @extern(*?*anyopaque, .{ .name = "stderr" }).*;
}

const max_history = 128;
var history: [max_history][4096]u8 = undefined;
var history_len: usize = 0;
var history_pos: usize = 0;
var view_width: c_int = 800;
var view_height: c_int = 600;
var mobile_mode: c_int = 0;
var scroll_y: f32 = 0;

fn currentUrl() ?[*:0]const u8 {
    if (history_len == 0) return null;
    return @ptrCast(&history[history_pos]);
}

fn pushHistory(url: [*:0]const u8) void {
    if (history_len > 0) history_len = history_pos + 1;
    if (history_len >= max_history) {
        var i: usize = 1;
        while (i < max_history) : (i += 1) {
            _ = strcpy(&history[i - 1], @ptrCast(&history[i]));
        }
        history_len = max_history - 1;
    }
    const n = strlen(url);
    const cap = history[0].len - 1;
    const take = if (n > cap) cap else n;
    var i: usize = 0;
    while (i < take) : (i += 1) history[history_len][i] = url[i];
    history[history_len][take] = 0;
    history_pos = history_len;
    history_len += 1;
}

fn writePpm(path: [*:0]const u8, rgba: [*]const u8, w: c_int, h: c_int) bool {
    const fp = fopen(path, "wb") orelse return false;
    defer _ = fclose(fp);
    _ = fprintf(fp, "P6\n%d %d\n255\n", w, h);
    const row = malloc(@intCast(w * 3)) orelse return false;
    defer free(row);
    var y: c_int = 0;
    while (y < h) : (y += 1) {
        var x: c_int = 0;
        while (x < w) : (x += 1) {
            const src: usize = @intCast((y * w + x) * 4);
            const dst: usize = @intCast(x * 3);
            row[dst] = rgba[src];
            row[dst + 1] = rgba[src + 1];
            row[dst + 2] = rgba[src + 2];
        }
        if (fwrite(row, 1, @intCast(w * 3), fp) != @as(usize, @intCast(w * 3))) return false;
    }
    return true;
}

fn render(out_path: ?[*:0]const u8, force: bool) c_int {
    const url = currentUrl() orelse {
        _ = fprintf(streamErr(), "no page\n");
        return 1;
    };
    const cap: usize = @intCast(view_width * view_height * 4);
    const rgba = malloc(cap) orelse return 1;
    defer free(rgba);
    var title: [1024]u8 = @splat(0);
    var final_url: [4096]u8 = @splat(0);
    var err: [1024]u8 = @splat(0);
    var out_w: c_int = 0;
    var out_h: c_int = 0;
    var content_h: f32 = 0;
    var scale: f32 = 1;
    const rc = if_host_render(url, view_width, view_height, 1, mobile_mode, scroll_y, 1, if (force) 1 else 0, rgba, cap, &out_w, &out_h, &content_h, &scale, &title, title.len, &final_url, final_url.len, &err, err.len);
    if (rc != 0) {
        _ = fprintf(streamErr(), "render failed (%d): %s\n", rc, @as([*:0]const u8, @ptrCast(&err)));
        return 1;
    }
    _ = printf("url: %s\ntitle: %s\nsize: %dx%d content-height: %.0f links: %d\n", @as([*:0]const u8, @ptrCast(&final_url)), @as([*:0]const u8, @ptrCast(&title)), out_w, out_h, content_h, if_host_link_count());
    var used: usize = 0;
    var peak: usize = 0;
    var rss: usize = 0;
    var cpu: f32 = 0;
    if (if_host_stats(&used, &peak, &rss, &cpu) == 0) {
        _ = printf("engine: %zu bytes peak: %zu rss: %zu cpu: %.1f%%\n", used, peak, rss, cpu);
    }
    if (out_path) |path| {
        if (!writePpm(path, rgba, out_w, out_h)) {
            _ = fprintf(streamErr(), "cannot write %s\n", path);
            return 1;
        }
        _ = printf("saved: %s\n", path);
    }
    _ = fflush(streamOut());
    return 0;
}

fn printHelp() void {
    _ = printf("illca-browser 0.1.0-alpha.1\n");
    _ = printf("usage: illca-browser [url] [--out file.ppm] [--width N] [--height N] [--mobile|--desktop]\n");
    _ = printf("commands: open <url> | back | forward | reload | scroll <y> | save <file.ppm> | links | help | quit\n");
}

fn trimLine(line: [*]u8) [*:0]u8 {
    var start: usize = 0;
    while (line[start] == ' ' or line[start] == '\t') start += 1;
    var end = strlen(@ptrCast(line + start));
    while (end > 0 and (line[start + end - 1] == '\n' or line[start + end - 1] == '\r' or line[start + end - 1] == ' ' or line[start + end - 1] == '\t')) end -= 1;
    line[start + end] = 0;
    return @ptrCast(line + start);
}

fn runCommand(line: [*:0]u8) bool {
    if (line[0] == 0) return true;
    if (strcmp(line, "quit") == 0 or strcmp(line, "exit") == 0) return false;
    if (strcmp(line, "help") == 0) {
        printHelp();
        return true;
    }
    if (strncmp(line, "open ", 5) == 0) {
        pushHistory(@ptrCast(line + 5));
        scroll_y = 0;
        _ = render(null, false);
        return true;
    }
    if (strcmp(line, "back") == 0) {
        if (history_pos > 0) {
            history_pos -= 1;
            scroll_y = 0;
            _ = render(null, false);
        } else {
            _ = printf("no back page\n");
        }
        return true;
    }
    if (strcmp(line, "forward") == 0) {
        if (history_pos + 1 < history_len) {
            history_pos += 1;
            scroll_y = 0;
            _ = render(null, false);
        } else {
            _ = printf("no forward page\n");
        }
        return true;
    }
    if (strcmp(line, "reload") == 0) {
        if_host_clear_cache();
        _ = render(null, true);
        return true;
    }
    if (strncmp(line, "scroll ", 7) == 0) {
        scroll_y = @floatCast(strtod(@ptrCast(line + 7), null));
        if (scroll_y < 0) scroll_y = 0;
        _ = render(null, false);
        return true;
    }
    if (strncmp(line, "save ", 5) == 0) {
        _ = render(@ptrCast(line + 5), false);
        return true;
    }
    if (strcmp(line, "links") == 0) {
        _ = printf("links: %d\n", if_host_link_count());
        return true;
    }
    _ = fprintf(streamErr(), "unknown command: %s\n", line);
    return true;
}

pub export fn main(argc: c_int, argv: [*][*:0]u8) c_int {
    var out_path: ?[*:0]const u8 = null;
    var i: usize = 1;
    const n: usize = @intCast(argc);
    while (i < n) : (i += 1) {
        const arg = argv[i];
        if (strcmp(arg, "--help") == 0 or strcmp(arg, "-h") == 0) {
            printHelp();
            return 0;
        } else if (strcmp(arg, "--mobile") == 0) {
            mobile_mode = 1;
        } else if (strcmp(arg, "--desktop") == 0) {
            mobile_mode = 0;
        } else if (strcmp(arg, "--out") == 0 and i + 1 < n) {
            i += 1;
            out_path = argv[i];
        } else if (strcmp(arg, "--width") == 0 and i + 1 < n) {
            i += 1;
            view_width = @intCast(strtol(argv[i], null, 10));
        } else if (strcmp(arg, "--height") == 0 and i + 1 < n) {
            i += 1;
            view_height = @intCast(strtol(argv[i], null, 10));
        } else if (arg[0] == '-') {
            _ = fprintf(streamErr(), "unknown option: %s\n", arg);
            return 2;
        } else {
            pushHistory(arg);
        }
    }
    if (view_width < 1 or view_width > 8192 or view_height < 1 or view_height > 8192) {
        _ = fprintf(streamErr(), "invalid size\n");
        return 2;
    }
    if (history_len > 0) {
        const rc = render(out_path, false);
        if (out_path != null) return rc;
        if (rc != 0) return rc;
    } else {
        printHelp();
    }
    var line: [8192]u8 = undefined;
    while (true) {
        _ = printf("> ");
        _ = fflush(streamOut());
        if (fgets(&line, line.len, streamIn()) == null) break;
        if (!runCommand(trimLine(&line))) break;
    }
    return 0;
}
