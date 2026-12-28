// ifcm: provides=fin requires=abi
const abi = @import("abi");
export fn fin_version() callconv(.c) u32 {
    return abi.version;
}
export fn fin_info() callconv(.c) abi.PartInfo {
    return abi.makePartInfo("fin");
}
