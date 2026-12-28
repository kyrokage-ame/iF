// Shared-library root: core + ifcore_nif_elixir glue in one library.
// Built by `ifcm bindings`; named-module imports keep this
// working when bindings are generated into a custom --out dir.
// ifcm: provides=ifcore_nif_elixir_root requires=libroot,ifcore_nif_elixir
comptime {
    _ = @import("libroot");
    _ = @import("ifcore_nif_elixir");
}
