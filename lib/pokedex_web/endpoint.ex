defmodule PokedexWeb.Endpoint do
  use Phoenix.Endpoint, otp_app: :pokedex

  @session_options [
    store: :cookie,
    key: "_pokedex_key",
    signing_salt: "sRKahO5+",
    same_site: "Lax"
  ]

  socket "/live", Phoenix.LiveView.Socket,
    websocket: [connect_info: [session: @session_options]],
    longpoll: [connect_info: [session: @session_options]]

  plug Plug.Static,
    at: "/",
    from: :pokedex,
    gzip: not code_reloading?,
    only: PokedexWeb.static_paths(),
    raise_on_missing_only: code_reloading?

  if code_reloading? do
    socket "/phoenix/live_reload/socket", Phoenix.LiveReloader.Socket
    plug Phoenix.LiveReloader
    plug Phoenix.CodeReloader
  end

  @static_prefixes ~w(assets fonts images sprites)
  plug :missing_static_404

  plug Plug.RequestId
  plug Plug.Telemetry, event_prefix: [:phoenix, :endpoint]

  plug Plug.Parsers,
    parsers: [:urlencoded, :multipart, :json],
    pass: ["*/*"],
    json_decoder: Phoenix.json_library()

  plug Plug.MethodOverride
  plug Plug.Head
  plug Plug.Session, @session_options
  plug PokedexWeb.Router

  defp missing_static_404(%{path_info: [dir | _]} = conn, _opts) when dir in @static_prefixes do
    conn |> send_resp(404, "") |> halt()
  end

  defp missing_static_404(conn, _opts), do: conn
end
