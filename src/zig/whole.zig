const std = @import("std");
extern fn if_cli_main(argc: c_int, argv: [*][*:0]u8) c_int;
pub fn main(init: std.process.Init.Minimal) u8 {
    const argv: [*][*:0]u8 = @ptrCast(@constCast(init.args.vector.ptr));
    const rc = if_cli_main(@intCast(init.args.vector.len), argv);
    return @intCast(rc & 0xff);
}
