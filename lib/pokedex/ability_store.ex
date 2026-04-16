defmodule Pokedex.AbilityStore do
  @moduledoc """
  ETS-backed store for ability details. Loads from a JSON snapshot on disk at boot.
  Keyed by ability name (e.g. "overgrow") for microsecond lookups.
  """
  use GenServer
  require Logger

  @table :pokemon_abilities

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
        Logger.info("[AbilityStore] loaded #{count} abilities from snapshot")

      :miss ->
        Logger.info("[AbilityStore] no snapshot found, run mix pokemon.seed")
    end

    {:noreply, state}
  end

  defp snapshot_path do
    Path.join(:code.priv_dir(:pokedex), "data/abilities.json")
  end

  defp load_from_disk do
    path = snapshot_path()

    if File.exists?(path) do
      data = path |> File.read!() |> Jason.decode!()

      Enum.each(data, fn {name, detail} ->
        :ets.insert(@table, {name, %{effect: detail["effect"] || ""}})
      end)

      {:ok, map_size(data)}
    else
      :miss
    end
  rescue
    e ->
      Logger.warning("[AbilityStore] bad snapshot: #{Exception.message(e)}")
      :miss
  end

  def write_to_disk(data) when is_map(data) do
    path = snapshot_path()
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, Jason.encode!(data))
  end
end
