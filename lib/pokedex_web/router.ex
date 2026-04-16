defmodule PokedexWeb.Router do
  use PokedexWeb, :router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {PokedexWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
  end

  scope "/", PokedexWeb do
    pipe_through :browser

    live "/", GridLive, :index
    live "/tms", TMLive, :index
  end
end
