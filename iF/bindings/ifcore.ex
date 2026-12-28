# NIF glue: `ifcm bindings` builds dist/libifcore_nif_elixir.so
# whose nif_init entry name is "Elixir.IFCore" (see
# ifcore_nif_elixir.zig), all 50 ABI functions. Set
# IFCORE_NIF_ELIXIR to the library path without extension.
# Strings are charlists, PartInfo is {size, name, version}.
defmodule IFCore do
  @on_load :load_nif

  def load_nif do
    path = System.get_env("IFCORE_NIF_ELIXIR", "./libifcore_nif_elixir")
    if path == "" do
      {:error, "IFCORE_NIF_ELIXIR is set but empty"}
    else
      case :erlang.load_nif(String.to_charlist(path), 0) do
        :ok -> :ok
        # Reload would keep the old glue running while reporting
        # success; refuse so stale code is never mistaken for
        # the new library.
        {:error, {:reload, _}} -> {:error, {:reload, :stale_nif_glue}}
        {:error, reason} -> {:error, reason}
      end
    end
  end

  def illca_version(), do: :erlang.nif_error(:not_loaded)
  def illca_info(), do: :erlang.nif_error(:not_loaded)
  def fin_version(), do: :erlang.nif_error(:not_loaded)
  def fin_info(), do: :erlang.nif_error(:not_loaded)
  def if_version(), do: :erlang.nif_error(:not_loaded)
  def if_version_string(), do: :erlang.nif_error(:not_loaded)
  def if_error_string(_a0), do: :erlang.nif_error(:not_loaded)
  def if_init(), do: :erlang.nif_error(:not_loaded)
  def if_deinit(), do: :erlang.nif_error(:not_loaded)
  def if_is_initialized(), do: :erlang.nif_error(:not_loaded)
  def if_part_count(), do: :erlang.nif_error(:not_loaded)
  def if_part_name(_a0), do: :erlang.nif_error(:not_loaded)
  def if_select_parts(_a0), do: :erlang.nif_error(:not_loaded)
  def if_selected_parts(), do: :erlang.nif_error(:not_loaded)
  def if_template_register(_a0), do: :erlang.nif_error(:not_loaded)
  def if_registered_part_count(), do: :erlang.nif_error(:not_loaded)
  def if_cache_record(_a0), do: :erlang.nif_error(:not_loaded)
  def if_cache_hits(), do: :erlang.nif_error(:not_loaded)
  def if_cache_misses(), do: :erlang.nif_error(:not_loaded)
  def if_set_jit(_a0), do: :erlang.nif_error(:not_loaded)
  def if_get_jit(), do: :erlang.nif_error(:not_loaded)
  def if_set_memory_limit_mb(_a0), do: :erlang.nif_error(:not_loaded)
  def if_get_memory_limit_mb(), do: :erlang.nif_error(:not_loaded)
  def if_set_cache_limit_mb(_a0), do: :erlang.nif_error(:not_loaded)
  def if_get_cache_limit_mb(), do: :erlang.nif_error(:not_loaded)
  def if_set_tor(_a0), do: :erlang.nif_error(:not_loaded)
  def if_get_tor(), do: :erlang.nif_error(:not_loaded)
  def if_part_info_size(), do: :erlang.nif_error(:not_loaded)
  def template_answer(), do: :erlang.nif_error(:not_loaded)
  def if_template_name(), do: :erlang.nif_error(:not_loaded)
  def if_template_version(), do: :erlang.nif_error(:not_loaded)
  def if_template_version_code(), do: :erlang.nif_error(:not_loaded)
  def if_template_info(), do: :erlang.nif_error(:not_loaded)
  def if_template_capabilities(), do: :erlang.nif_error(:not_loaded)
  def if_template_init(), do: :erlang.nif_error(:not_loaded)
  def if_template_deinit(), do: :erlang.nif_error(:not_loaded)
  def if_template_is_initialized(), do: :erlang.nif_error(:not_loaded)
  def if_template_init_count(), do: :erlang.nif_error(:not_loaded)
  def if_template_last_error(), do: :erlang.nif_error(:not_loaded)
  def if_template_set_jit(_a0), do: :erlang.nif_error(:not_loaded)
  def if_template_get_jit(), do: :erlang.nif_error(:not_loaded)
  def if_template_set_memory_limit_mb(_a0), do: :erlang.nif_error(:not_loaded)
  def if_template_get_memory_limit_mb(), do: :erlang.nif_error(:not_loaded)
  def if_template_set_cache_limit_mb(_a0), do: :erlang.nif_error(:not_loaded)
  def if_template_get_cache_limit_mb(), do: :erlang.nif_error(:not_loaded)
  def if_template_set_tor(_a0), do: :erlang.nif_error(:not_loaded)
  def if_template_get_tor(), do: :erlang.nif_error(:not_loaded)
  def if_template_eval(_a0), do: :erlang.nif_error(:not_loaded)
  def if_template_eval_into(_a0, _a1), do: :erlang.nif_error(:not_loaded)
  def if_template_render(_a0, _a1, _a2), do: :erlang.nif_error(:not_loaded)
end
