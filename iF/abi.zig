// ifcm: provides=abi
pub const version: u32 = 1;
pub const version_string: [*:0]const u8 = "v0.1a1";
// size is always @sizeOf(PartInfo) of the building library. It is
// the first field so any caller, however old its header, can read it
// and refuse a layout it does not understand instead of reading
// name/version at shifted offsets.
pub const PartInfo = extern struct {
    size: u32,
    name: [*:0]const u8,
    version: u32,
};
pub const part_info_size: u32 = @sizeOf(PartInfo);
pub fn makePartInfo(name: [*:0]const u8) PartInfo {
    return .{ .size = part_info_size, .name = name, .version = version };
}
comptime {
    if (@offsetOf(PartInfo, "size") != 0) @compileError("PartInfo.size must be first");
    if (@offsetOf(PartInfo, "name") != @alignOf([*:0]const u8))
        @compileError("PartInfo.name must follow size at pointer alignment");
    if (@offsetOf(PartInfo, "version") !=
        @offsetOf(PartInfo, "name") + @sizeOf([*:0]const u8))
        @compileError("PartInfo.version must follow name");
    if (@sizeOf(PartInfo) != @offsetOf(PartInfo, "version") + 4 and
        @sizeOf(PartInfo) != @offsetOf(PartInfo, "version") + 8)
        @compileError("PartInfo size must be version end plus tail padding");
}
// Shared iF C-ABI result codes. 0 = success, negative = failure.
pub const OK: c_int = 0;
pub const ERR_INVALID: c_int = -1;
pub const ERR_NOT_INITIALIZED: c_int = -2;
pub const ERR_NOT_IMPLEMENTED: c_int = -3;
pub const ERR_OUT_OF_MEMORY: c_int = -4;
pub const ERR_NETWORK: c_int = -5;
pub const ERR_TIMEOUT: c_int = -6;
pub const ERR_CANCELLED: c_int = -7;
pub const ERR_UNSUPPORTED: c_int = -8;
// Capability bits returned by if_template_capabilities().
pub const CAP_EVAL: u32 = 1 << 0;
pub const CAP_RENDER: u32 = 1 << 1;
pub const CAP_TOR: u32 = 1 << 2;
pub const CAP_JIT: u32 = 1 << 3;
