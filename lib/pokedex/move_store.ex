defmodule Pokedex.MoveStore do
  @moduledoc """
  ETS-backed store for move details. Loads from a JSON snapshot on disk at boot.
  Keyed by move name (e.g. "thunderbolt") for microsecond lookups.
  """
  use GenServer
  require Logger

  @table :pokemon_moves

  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  def get(name) when is_binary(name) do
    case :ets.lookup(@table, name) do
      [{^name, detail}] -> detail
      [] -> nil
    end
  end

  def get_many(names) when is_list(names) do
    Map.new(names, fn name -> {name, get(name)} end)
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
        Logger.info("[MoveStore] loaded #{count} moves from snapshot")

      :miss ->
        Logger.info("[MoveStore] no snapshot found, run mix pokemon.seed")
    end

    {:noreply, state}
  end

  defp snapshot_path do
    Path.join(:code.priv_dir(:pokedex), "data/moves.json")
  end

  defp load_from_disk do
    path = snapshot_path()

    if File.exists?(path) do
      data = path |> File.read!() |> Jason.decode!()

      Enum.each(data, fn {name, detail} ->
        :ets.insert(@table, {name, atomize_move(detail)})
      end)

      {:ok, map_size(data)}
    else
      :miss
    end
  rescue
    e ->
      Logger.warning("[MoveStore] bad snapshot: #{Exception.message(e)}")
      :miss
  end

  defp atomize_move(m) do
    meta = m["meta"] || %{}

    %{
      type: m["type"],
      category: m["category"],
      power: m["power"],
      accuracy: m["accuracy"],
      pp: m["pp"],
      effect: m["effect"] || "",
      long_effect: m["long_effect"] || "",
      effect_chance: m["effect_chance"],
      priority: m["priority"] || 0,
      target: m["target"] || "—",
      ailment: meta["ailment"],
      ailment_chance: meta["ailment_chance"] || 0,
      flinch_chance: meta["flinch_chance"] || 0,
      crit_rate: meta["crit_rate"] || 0,
      drain: meta["drain"] || 0,
      healing: meta["healing"] || 0,
      min_hits: meta["min_hits"],
      max_hits: meta["max_hits"],
      min_turns: meta["min_turns"],
      max_turns: meta["max_turns"],
      stat_changes:
        Enum.map(m["stat_changes"] || [], fn sc ->
          %{stat: sc["stat"], change: sc["change"]}
        end),
      flavor_texts: m["flavor_texts"] || %{},
      learners: m["learners"] || []
    }
  end

  def write_to_disk(data) when is_map(data) do
    path = snapshot_path()
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, Jason.encode!(data))
  end
end
