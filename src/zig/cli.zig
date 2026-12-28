const root = @import("root.zig");

comptime {
    _ = root;
}

extern fn if_cli_main(argc: c_int, argv: [*][*:0]u8) c_int;

pub export fn main(argc: c_int, argv: [*][*:0]u8) c_int {
    if (argc <= 0 or argc > 4096) return 2;
    if (@intFromPtr(argv) == 0) return 2;
    var total: usize = 0;
    for (0..@intCast(argc)) |i| {
        if (@intFromPtr(argv[i]) == 0) return 2;
        var n: usize = 0;
        while (n <= 4 * 1024 * 1024) : (n += 1) {
            if (argv[i][n] == 0) break;
        } else return 2;
        total += n + 1;
        if (total > 16 * 1024 * 1024) return 2;
    }
    return if_cli_main(argc, argv);
}
