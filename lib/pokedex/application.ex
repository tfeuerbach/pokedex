defmodule Pokedex.Application do
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      PokedexWeb.Telemetry,
      Pokedex.PokeCache,
      Pokedex.Catalog,
      Pokedex.Machines,
      Pokedex.MoveStore,
      Pokedex.AbilityStore,
      Pokedex.PokemonDetails,
      {DNSCluster, query: Application.get_env(:pokedex, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: Pokedex.PubSub},
      PokedexWeb.Endpoint
    ]

    opts = [strategy: :one_for_one, name: Pokedex.Supervisor]
    Supervisor.start_link(children, opts)
  end

  @impl true
  def config_change(changed, _new, removed) do
    PokedexWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
