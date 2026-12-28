pub const m0 = @import("wasm.zig");
pub const m1 = @import("wasm_jit.zig");
comptime {
    _ = m0;
    _ = m1;
}
