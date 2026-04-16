defmodule Pokedex.PokemonDetails do
  @moduledoc """
  ETS-backed store for full pokemon detail data. Loads from a JSON snapshot at boot.
  Keyed by pokemon ID for microsecond lookups. Stores stats, abilities,
  flavor text, and per-version-group learnsets (move name + level references).
  """
  use GenServer
  require Logger

  @table :pokemon_details

  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  def get(id) when is_integer(id) do
    case :ets.lookup(@table, id) do
      [{^id, detail}] -> detail
      [] -> nil
    end
  end

  def get(id) when is_binary(id) do
    case Integer.parse(id) do
      {int_id, ""} -> get(int_id)
      _ -> nil
    end
  end

  def ready? do
    :ets.info(@table) != :undefined and :ets.info(@table, :size) > 0
  rescue
    ArgumentError -> false
  end

  @impl true
  def init(_opts) do
    :ets.new(@table, [:named_table, :public, :set, read_concurrency: true])
    send(self(), :load)
    {:ok, %{}}
  end

  @impl true
  def handle_info(:load, state) do
    case load_from_disk() do
      {:ok, count} ->
        Logger.info("[PokemonDetails] loaded #{count} pokemon from snapshot")

      :miss ->
        Logger.info("[PokemonDetails] no snapshot found, run mix pokemon.seed")
    end

    {:noreply, state}
  end

  defp snapshot_path do
    Path.join(:code.priv_dir(:pokedex), "data/pokemon_details.json")
  end

  defp load_from_disk do
    path = snapshot_path()

    if File.exists?(path) do
      data = path |> File.read!() |> Jason.decode!()

      Enum.each(data, fn {id_str, detail} ->
        {id, ""} = Integer.parse(id_str)
        :ets.insert(@table, {id, atomize_detail(detail)})
      end)

      {:ok, map_size(data)}
    else
      :miss
    end
  rescue
    e ->
      Logger.warning("[PokemonDetails] bad snapshot: #{Exception.message(e)}")
      :miss
  end

  defp atomize_detail(d) do
    %{
      name: d["name"],
      height_dm: d["height_dm"],
      weight_hg: d["weight_hg"],
      cry_url: d["cry_url"],
      flavor_text: d["flavor_text"] || "",
      generation: d["generation"],
      types: d["types"] || [],
      stats:
        Enum.map(d["stats"] || [], fn s ->
          %{name: s["name"], base: s["base"]}
        end),
      abilities:
        Enum.map(d["abilities"] || [], fn a ->
          %{name: a["name"], hidden: a["hidden"]}
        end),
      available_version_groups: d["available_version_groups"] || [],
      learnsets:
        Map.new(d["learnsets"] || %{}, fn {vg, ls} ->
          {vg,
           %{
             level_up:
               Enum.map(ls["level_up"] || [], fn m ->
                 %{name: m["name"], level: m["level"]}
               end),
             machine:
               Enum.map(ls["machine"] || [], fn m ->
                 %{name: m["name"], level: m["level"]}
               end)
           }}
        end)
    }
  end

  def write_to_disk(data) when is_map(data) do
    path = snapshot_path()
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, Jason.encode!(data))
  end
end
