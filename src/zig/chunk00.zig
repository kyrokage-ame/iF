pub const m0 = @import("compress.zig");
pub const m1 = @import("crypto.zig");
pub const m2 = @import("extdeep.zig");
pub const m3 = @import("http2.zig");
pub const m4 = @import("net.zig");
pub const m5 = @import("pdf.zig");
pub const m6 = @import("quic.zig");
pub const m7 = @import("schemes.zig");
pub const m8 = @import("tls.zig");
pub const m9 = @import("tor.zig");
pub const m10 = @import("drm/drm.zig");
comptime {
    _ = m0;
    _ = m1;
    _ = m2;
    _ = m3;
    _ = m4;
    _ = m5;
    _ = m6;
    _ = m7;
    _ = m8;
    _ = m9;
    _ = m10;
}
