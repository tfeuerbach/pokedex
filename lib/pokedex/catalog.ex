defmodule Pokedex.Catalog do
  @moduledoc """
  ETS-backed pokemon catalog. Loads from a JSON snapshot on disk at boot.
  Refresh data by running `mix pokemon.seed` and redeploying.
  """
  use GenServer
  require Logger

  @table :pokemon_catalog

  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  def all do
    case :ets.lookup(@table, :catalog) do
      [{:catalog, list}] -> list
      [] -> []
    end
  end

  def ready? do
    :ets.lookup(@table, :catalog) != []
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
      {:ok, catalog} ->
        Logger.info("[Catalog] loaded #{length(catalog)} pokemon from snapshot")
        :ets.insert(@table, {:catalog, catalog})

      :miss ->
        Logger.info("[Catalog] no snapshot found, run mix pokemon.seed")
    end

    {:noreply, state}
  end

  defp snapshot_path do
    Path.join(:code.priv_dir(:pokedex), "data/catalog.json")
  end

  defp load_from_disk do
    path = snapshot_path()

    if File.exists?(path) do
      catalog =
        path
        |> File.read!()
        |> Jason.decode!()
        |> Enum.map(fn e ->
          %{
            id: e["id"],
            name: e["name"],
            artwork: e["artwork"],
            artwork_shiny: e["artwork_shiny"],
            dream_world: e["dream_world"],
            types: e["types"],
            generation: e["generation"]
          }
        end)
        |> Enum.sort_by(& &1.id)

      {:ok, catalog}
    else
      :miss
    end
  rescue
    e ->
      Logger.warning("[Catalog] bad snapshot: #{Exception.message(e)}")
      :miss
  end

  def write_to_disk(catalog) do
    path = snapshot_path()
    File.mkdir_p!(Path.dirname(path))

    json =
      catalog
      |> Enum.map(fn p ->
        %{
          id: p.id,
          name: p.name,
          artwork: p.artwork,
          artwork_shiny: Map.get(p, :artwork_shiny),
          dream_world: Map.get(p, :dream_world),
          types: p.types,
          generation: p.generation
        }
      end)
      |> Jason.encode!(pretty: true)

    File.write!(path, json)
  end
end
