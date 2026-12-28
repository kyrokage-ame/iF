// PartInfo by-pointer wrappers for languages whose FFI cannot
// return a struct by value (Haskell, Dart). Each writes the
// PartInfo into caller storage and returns 0, or -1 for NULL.
// Built into libifcore by `ifcm bindings` (archive and shared).
// ifcm: provides=ifcore_partinfo_wrap requires=abi
const abi = @import("abi");
extern fn illca_info() abi.PartInfo;
extern fn fin_info() abi.PartInfo;
extern fn if_template_info() abi.PartInfo;

export fn if_illca_info_into(out: ?*abi.PartInfo) callconv(.c) c_int {
    const slot = out orelse return abi.ERR_INVALID;
    slot.* = illca_info();
    return abi.OK;
}
export fn if_fin_info_into(out: ?*abi.PartInfo) callconv(.c) c_int {
    const slot = out orelse return abi.ERR_INVALID;
    slot.* = fin_info();
    return abi.OK;
}
export fn if_template_info_into(out: ?*abi.PartInfo) callconv(.c) c_int {
    const slot = out orelse return abi.ERR_INVALID;
    slot.* = if_template_info();
    return abi.OK;
}
