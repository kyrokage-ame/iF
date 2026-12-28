// Shared-library root: core + ifcore_r glue in one library.
// Built by `ifcm bindings`; named-module imports keep this
// working when bindings are generated into a custom --out dir.
// ifcm: provides=ifcore_r_root requires=libroot,ifcore_r
comptime {
    _ = @import("libroot");
    _ = @import("ifcore_r");
}
