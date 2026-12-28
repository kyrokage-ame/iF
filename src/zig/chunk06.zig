pub const m0 = @import("text.zig");
pub const m1 = @import("jit_opt.zig");
pub const m2 = @import("jit.zig");
comptime {
    _ = m0;
    _ = m1;
    _ = m2;
}
