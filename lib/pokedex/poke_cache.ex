defmodule Pokedex.PokeCache do
  @moduledoc false
  use GenServer

  @table :poke_cache

  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @impl true
  def init(_opts) do
    :ets.new(@table, [:named_table, :public, :set])
    {:ok, %{}}
  end

  def fetch(key, fun) when is_function(fun, 0) do
    case :ets.lookup(@table, key) do
      [{^key, val}] ->
        val

      [] ->
        val = fun.()
        :ets.insert(@table, {key, val})
        val
    end
  end
end
