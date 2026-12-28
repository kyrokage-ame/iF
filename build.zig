const std = @import("std");
const builtin = @import("builtin");

fn linkPlatformLibs(module: *std.Build.Module, target: std.Build.ResolvedTarget) void {
    if (target.result.os.tag == .windows) {
        module.linkSystemLibrary("ws2_32", .{});
        module.linkSystemLibrary("bcrypt", .{});
    }
}

fn needsIosLibSystemStub(target: std.Build.ResolvedTarget) bool {
    const os = target.result.os.tag;
    const abi = target.result.abi;
    if (abi == .simulator) return false;
    return os == .ios or os == .tvos or os == .watchos or os == .visionos;
}

fn iosLibSystemStub(b: *std.Build, target: std.Build.ResolvedTarget) ?std.Build.LazyPath {
    if (!needsIosLibSystemStub(target)) return null;
    const io = b.graph.io;
    const zig_dir = std.fs.path.dirname(b.graph.zig_exe) orelse return null;
    const candidates = [_][]const u8{
        b.pathJoin(&.{ zig_dir, "lib", "libc", "darwin", "libSystem.tbd" }),
        b.pathJoin(&.{ zig_dir, "..", "lib", "libc", "darwin", "libSystem.tbd" }),
    };
    for (candidates) |candidate| {
        const contents = std.Io.Dir.cwd().readFileAlloc(io, candidate, b.allocator, .limited(16 * 1024 * 1024)) catch continue;
        const step1 = std.mem.replaceOwned(u8, b.allocator, contents, "-maccatalyst", "-ios") catch return null;
        const step2 = std.mem.replaceOwned(u8, b.allocator, step1, "-macos", "-ios") catch return null;
        const wf = b.addWriteFiles();
        return wf.add("illca-ios-libSystem.tbd", step2);
    }
    return null;
}

fn androidTriple(target: std.Build.ResolvedTarget) ?[]const u8 {
    return switch (target.result.cpu.arch) {
        .aarch64 => "aarch64-linux-android",
        .arm, .thumb => "arm-linux-androideabi",
        .x86_64 => "x86_64-linux-android",
        .x86 => "i686-linux-android",
        else => null,
    };
}

fn findAndroidNdk(b: *std.Build) ?[]const u8 {
    const io = b.graph.io;
    const env_names = [_][]const u8{ "ANDROID_NDK_HOME", "ANDROID_NDK_ROOT", "ANDROID_NDK" };
    for (env_names) |name| {
        if (b.graph.environ_map.get(name)) |value| {
            if (value.len > 0) return value;
        }
    }
    if (b.graph.environ_map.get("HOME")) |home| {
        const direct = [_][]const u8{
            b.pathJoin(&.{ home, "workspace", "tools", "ndk" }),
            b.pathJoin(&.{ home, "android-ndk" }),
            b.pathJoin(&.{ home, "Android", "Sdk", "ndk-bundle" }),
        };
        for (direct) |candidate| {
            if (std.Io.Dir.cwd().access(io, candidate, .{})) |_| {
                return candidate;
            } else |_| {}
        }
        const sdk_ndk = b.pathJoin(&.{ home, "Android", "Sdk", "ndk" });
        var dir = std.Io.Dir.cwd().openDir(io, sdk_ndk, .{ .iterate = true }) catch null;
        if (dir) |*d| {
            defer d.close(io);
            var it = d.iterate();
            var best: ?[]const u8 = null;
            while (it.next(io) catch null) |entry| {
                if (entry.kind != .directory) continue;
                if (best == null or std.mem.order(u8, entry.name, best.?) == .gt) {
                    best = b.allocator.dupe(u8, entry.name) catch null;
                }
            }
            if (best) |name| return b.pathJoin(&.{ sdk_ndk, name });
        }
    }
    const fixed = [_][]const u8{ "/opt/android-ndk", "/usr/lib/android-sdk/ndk-bundle" };
    for (fixed) |candidate| {
        if (std.Io.Dir.cwd().access(io, candidate, .{})) |_| {
            return candidate;
        } else |_| {}
    }
    return null;
}

fn androidLibcFile(b: *std.Build, target: std.Build.ResolvedTarget) ?std.Build.LazyPath {
    if (!target.result.abi.isAndroid()) return null;
    const triple = androidTriple(target) orelse return null;
    const ndk = findAndroidNdk(b) orelse return null;
    const host_tag: []const u8 = switch (builtin.os.tag) {
        .macos => "darwin-x86_64",
        .windows => "windows-x86_64",
        else => "linux-x86_64",
    };
    const sysroot = b.pathJoin(&.{ ndk, "toolchains", "llvm", "prebuilt", host_tag, "sysroot" });
    const io = b.graph.io;
    var api: u32 = target.result.os.version_range.linux.android;
    if (api == 0) api = 26;
    while (api >= 21) : (api -= 1) {
        const crt_dir = b.fmt("{s}/usr/lib/{s}/{d}", .{ sysroot, triple, api });
        const libc_so = b.pathJoin(&.{ crt_dir, "libc.so" });
        if (std.Io.Dir.cwd().access(io, libc_so, .{})) |_| {
            const contents = b.fmt(
                "include_dir={s}/usr/include\nsys_include_dir={s}/usr/include/{s}\ncrt_dir={s}\nmsvc_lib_dir=\nkernel32_lib_dir=\ncc_dir={s}\ndarwin_sdk_dir=\n",
                .{ sysroot, sysroot, triple, crt_dir, crt_dir },
            );
            const wf = b.addWriteFiles();
            return wf.add("illca-android-libc.txt", contents);
        } else |_| {}
        if (api == 21) break;
    }
    return null;
}

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const ios_stub = iosLibSystemStub(b, target);
    const android_libc = androidLibcFile(b, target);
    const lib_module = b.createModule(.{
        .root_source_file = b.path("src/zig/root.zig"),
        .target = target,
        .optimize = optimize,
        .link_libc = true,
        .strip = true,
    });
    linkPlatformLibs(lib_module, target);
    const lib = b.addLibrary(.{
        .name = "illca",
        .linkage = .static,
        .root_module = lib_module,
    });
    if (android_libc) |libc_file| lib.setLibCFile(libc_file);
    b.installArtifact(lib);
    const exe_module = b.createModule(.{
        .root_source_file = b.path("examples/cli/main.zig"),
        .target = target,
        .optimize = optimize,
        .link_libc = true,
        .strip = true,
    });
    if (ios_stub) |stub| exe_module.addObjectFile(stub);
    const exe = b.addExecutable(.{
        .name = "illca",
        .root_module = exe_module,
    });
    if (android_libc) |libc_file| exe.setLibCFile(libc_file);
    linkPlatformLibs(exe_module, target);
    exe.root_module.linkLibrary(lib);
    b.installArtifact(exe);
    const browser_module = b.createModule(.{
        .root_source_file = b.path("examples/minibrowser/main.zig"),
        .target = target,
        .optimize = optimize,
        .link_libc = true,
        .strip = true,
    });
    if (ios_stub) |stub| browser_module.addObjectFile(stub);
    const browser = b.addExecutable(.{
        .name = "illca-browser",
        .root_module = browser_module,
    });
    if (android_libc) |libc_file| browser.setLibCFile(libc_file);
    linkPlatformLibs(browser_module, target);
    browser.root_module.linkLibrary(lib);
    b.installArtifact(browser);
    const run_step = b.step("run", "Run illca CLI");
    const run_cmd = b.addRunArtifact(exe);
    run_cmd.addPassthruArgs();
    run_step.dependOn(&run_cmd.step);
    const test_step = b.step("test", "Run C ABI tests against the Zig engine");
    const test_names = [_][]const u8{
        "test_base",
        "test_css2",
        "test_dom_layout",
        "test_font",
        "test_graphics",
        "test_group_g",
        "test_group_m",
        "test_https",
        "test_i18n",
        "test_image",
        "test_jit",
        "test_jit2",
        "test_js",
        "test_js_vm",
        "test_media",
        "test_drm",
        "test_ech",
        "test_memory",
        "test_net2",
        "test_net_live",
        "test_proxy",
        "test_render",
        "test_special",
        "test_tls",
        "test_wasm",
        "test_webapi",
    };
    for (test_names) |name| {
        const path = b.fmt("tests/{s}.c", .{name});
        const test_module = b.createModule(.{
            .target = target,
            .optimize = optimize,
            .link_libc = true,
        });
        test_module.addCSourceFile(.{
            .file = b.path(path),
            .flags = &.{"-std=c11"},
        });
        test_module.addIncludePath(b.path("include"));
        if (ios_stub) |stub| test_module.addObjectFile(stub);
        const test_exe = b.addExecutable(.{
            .name = name,
            .root_module = test_module,
        });
        if (android_libc) |libc_file| test_exe.setLibCFile(libc_file);
        linkPlatformLibs(test_module, target);
        test_exe.root_module.linkLibrary(lib);
        const run_test = b.addRunArtifact(test_exe);
        test_step.dependOn(&run_test.step);
    }
}
