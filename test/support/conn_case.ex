defmodule PokedexWeb.ConnCase do
  @moduledoc false
  use ExUnit.CaseTemplate

  using do
    quote do
      @endpoint PokedexWeb.Endpoint

      use PokedexWeb, :verified_routes

      import Plug.Conn
      import Phoenix.ConnTest
      import PokedexWeb.ConnCase
    end
  end

  setup _tags do
    {:ok, conn: Phoenix.ConnTest.build_conn()}
  end
end
