%% NIF glue: `ifcm bindings` builds dist/libifcore_nif.so whose
%% nif_init entry name is "ifcore" (see ifcore_nif.zig), all 50
%% ABI functions. The .so must be findable at the path below;
%% set IFCORE_NIF to override. Strings are latin1 lists,
%% PartInfo is {Size, Name, Version}, void returns ok.
-module(ifcore).
-export([illca_version/0, illca_info/0, fin_version/0, fin_info/0, if_version/0, if_version_string/0, if_error_string/1, if_init/0, if_deinit/0, if_is_initialized/0, if_part_count/0, if_part_name/1, if_select_parts/1, if_selected_parts/0, if_template_register/1, if_registered_part_count/0, if_cache_record/1, if_cache_hits/0, if_cache_misses/0, if_set_jit/1, if_get_jit/0, if_set_memory_limit_mb/1, if_get_memory_limit_mb/0, if_set_cache_limit_mb/1, if_get_cache_limit_mb/0, if_set_tor/1, if_get_tor/0, if_part_info_size/0, template_answer/0, if_template_name/0, if_template_version/0, if_template_version_code/0, if_template_info/0, if_template_capabilities/0, if_template_init/0, if_template_deinit/0, if_template_is_initialized/0, if_template_init_count/0, if_template_last_error/0, if_template_set_jit/1, if_template_get_jit/0, if_template_set_memory_limit_mb/1, if_template_get_memory_limit_mb/0, if_template_set_cache_limit_mb/1, if_template_get_cache_limit_mb/0, if_template_set_tor/1, if_template_get_tor/0, if_template_eval/1, if_template_eval_into/2, if_template_render/3]).
-on_load(init/0).

init() ->
    case os:getenv("IFCORE_NIF") of
        "" -> {error, "IFCORE_NIF is set but empty"};
        Env ->
            Path = case Env of
                       false -> "./libifcore_nif";
                       P -> P
                   end,
            case erlang:load_nif(Path, 0) of
                ok -> ok;
                %% Reload would keep the old glue running while
                %% reporting success; refuse so stale code is
                %% never mistaken for the new library.
                {error, {reload, _}} -> {error, {reload, stale_nif_glue}};
                {error, Reason} -> {error, Reason}
            end
    end.

illca_version() -> erlang:nif_error(not_loaded).
illca_info() -> erlang:nif_error(not_loaded).
fin_version() -> erlang:nif_error(not_loaded).
fin_info() -> erlang:nif_error(not_loaded).
if_version() -> erlang:nif_error(not_loaded).
if_version_string() -> erlang:nif_error(not_loaded).
if_error_string(_0) -> erlang:nif_error(not_loaded).
if_init() -> erlang:nif_error(not_loaded).
if_deinit() -> erlang:nif_error(not_loaded).
if_is_initialized() -> erlang:nif_error(not_loaded).
if_part_count() -> erlang:nif_error(not_loaded).
if_part_name(_0) -> erlang:nif_error(not_loaded).
if_select_parts(_0) -> erlang:nif_error(not_loaded).
if_selected_parts() -> erlang:nif_error(not_loaded).
if_template_register(_0) -> erlang:nif_error(not_loaded).
if_registered_part_count() -> erlang:nif_error(not_loaded).
if_cache_record(_0) -> erlang:nif_error(not_loaded).
if_cache_hits() -> erlang:nif_error(not_loaded).
if_cache_misses() -> erlang:nif_error(not_loaded).
if_set_jit(_0) -> erlang:nif_error(not_loaded).
if_get_jit() -> erlang:nif_error(not_loaded).
if_set_memory_limit_mb(_0) -> erlang:nif_error(not_loaded).
if_get_memory_limit_mb() -> erlang:nif_error(not_loaded).
if_set_cache_limit_mb(_0) -> erlang:nif_error(not_loaded).
if_get_cache_limit_mb() -> erlang:nif_error(not_loaded).
if_set_tor(_0) -> erlang:nif_error(not_loaded).
if_get_tor() -> erlang:nif_error(not_loaded).
if_part_info_size() -> erlang:nif_error(not_loaded).
template_answer() -> erlang:nif_error(not_loaded).
if_template_name() -> erlang:nif_error(not_loaded).
if_template_version() -> erlang:nif_error(not_loaded).
if_template_version_code() -> erlang:nif_error(not_loaded).
if_template_info() -> erlang:nif_error(not_loaded).
if_template_capabilities() -> erlang:nif_error(not_loaded).
if_template_init() -> erlang:nif_error(not_loaded).
if_template_deinit() -> erlang:nif_error(not_loaded).
if_template_is_initialized() -> erlang:nif_error(not_loaded).
if_template_init_count() -> erlang:nif_error(not_loaded).
if_template_last_error() -> erlang:nif_error(not_loaded).
if_template_set_jit(_0) -> erlang:nif_error(not_loaded).
if_template_get_jit() -> erlang:nif_error(not_loaded).
if_template_set_memory_limit_mb(_0) -> erlang:nif_error(not_loaded).
if_template_get_memory_limit_mb() -> erlang:nif_error(not_loaded).
if_template_set_cache_limit_mb(_0) -> erlang:nif_error(not_loaded).
if_template_get_cache_limit_mb() -> erlang:nif_error(not_loaded).
if_template_set_tor(_0) -> erlang:nif_error(not_loaded).
if_template_get_tor() -> erlang:nif_error(not_loaded).
if_template_eval(_0) -> erlang:nif_error(not_loaded).
if_template_eval_into(_0, _1) -> erlang:nif_error(not_loaded).
if_template_render(_0, _1, _2) -> erlang:nif_error(not_loaded).
