// ifcm: provides=libroot requires=abi,illca,fin,template,api,ifcore_partinfo_wrap
comptime {
    _ = @import("illca/illca.zig");
    _ = @import("Fin/fin.zig");
    _ = @import("template.zig");
    _ = @import("api.zig");
    _ = @import("ifcore_partinfo_wrap");
}
