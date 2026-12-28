// Shared-library root: core + ifcore_jni glue in one library.
// Built by `ifcm bindings`; named-module imports keep this
// working when bindings are generated into a custom --out dir.
// ifcm: provides=ifcore_jni_root requires=libroot,ifcore_jni
comptime {
    _ = @import("libroot");
    _ = @import("ifcore_jni");
}
