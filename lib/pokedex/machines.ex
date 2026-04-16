defmodule Pokedex.Machines do
  @moduledoc """
  ETS-backed TM/machine data. Loads from a JSON snapshot on disk at boot.
  Provides lookups by version group.
  """
  use GenServer
  require Logger

  @table :pokemon_machines

  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  def for_version_group(vg) do
    case :ets.lookup(@table, {:vg, vg}) do
      [{{:vg, ^vg}, machines}] -> machines
      [] -> []
    end
  end

  def version_groups do
    case :ets.lookup(@table, :version_groups) do
      [{:version_groups, vgs}] -> vgs
      [] -> []
    end
  end

  def ready? do
    :ets.lookup(@table, :version_groups) != []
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
      {:ok, data} ->
        store(data)
        Logger.info("[Machines] loaded #{map_size(data)} version groups from snapshot")

      :miss ->
        Logger.info("[Machines] no snapshot found, TM data unavailable until seeded")
    end

    {:noreply, state}
  end

  defp store(data) do
    vgs = Map.keys(data) |> Enum.sort()
    :ets.insert(@table, {:version_groups, vgs})

    Enum.each(data, fn {vg, machines} ->
      :ets.insert(@table, {{:vg, vg}, machines})
    end)
  end

  defp snapshot_path do
    Path.join(:code.priv_dir(:pokedex), "data/machines.json")
  end

  defp load_from_disk do
    path = snapshot_path()

    if File.exists?(path) do
      data =
        path
        |> File.read!()
        |> Jason.decode!()
        |> Map.new(fn {vg, machines} ->
          {vg,
           Enum.map(machines, fn m ->
             %{
               tm_number: m["tm_number"],
               move_name: m["move_name"]
             }
           end)}
        end)

      {:ok, data}
    else
      :miss
    end
  rescue
    e ->
      Logger.warning("[Machines] bad snapshot: #{Exception.message(e)}")
      :miss
  end

  def write_to_disk(data) do
    path = snapshot_path()
    File.mkdir_p!(Path.dirname(path))
    json = Jason.encode!(data, pretty: true)
    File.write!(path, json)
  end
end
