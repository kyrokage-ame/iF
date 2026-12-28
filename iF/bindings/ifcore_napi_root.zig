// Shared-library root: core + ifcore_napi glue in one library.
// Built by `ifcm bindings`; named-module imports keep this
// working when bindings are generated into a custom --out dir.
// ifcm: provides=ifcore_napi_root requires=libroot,ifcore_napi
comptime {
    _ = @import("libroot");
    _ = @import("ifcore_napi");
}
