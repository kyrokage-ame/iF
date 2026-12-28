// ifcm: provides=illca requires=abi
const abi = @import("abi");
export fn illca_version() callconv(.c) u32 {
    return abi.version;
}
export fn illca_info() callconv(.c) abi.PartInfo {
    return abi.makePartInfo("illca");
}
