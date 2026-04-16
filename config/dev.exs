import Config

config :pokedex, PokedexWeb.Endpoint,
  http: [ip: {0, 0, 0, 0}, port: String.to_integer(System.get_env("PORT") || "4001")],
  check_origin: false,
  code_reloader: true,
  debug_errors: true,
  secret_key_base: "f9T64ROfCjZ3MZCFUq4TRsc4t3PhJtAI9JseK0mW9Pw/2ZaIfLgbDsalQFy1LvNK",
  watchers: [
    esbuild: {Esbuild, :install_and_run, [:pokedex, ~w(--sourcemap=inline --watch)]},
    tailwind: {Tailwind, :install_and_run, [:pokedex, ~w(--watch)]}
  ]

config :pokedex, PokedexWeb.Endpoint,
  live_reload: [
    web_console_logger: true,
    patterns: [
      ~r"priv/static/(?!uploads/).*\.(js|css|png|jpeg|jpg|gif|svg)$",
      ~r"priv/gettext/.*\.po$",
      ~r"lib/pokedex_web/router\.ex$",
      ~r"lib/pokedex_web/(controllers|live|components)/.*\.(ex|heex)$",
      ~r"lib/pokedex/.*\.ex$"
    ]
  ]

config :pokedex, dev_routes: true

config :logger, :default_formatter, format: "[$level] $message\n"

config :phoenix, :stacktrace_depth, 20
config :phoenix, :plug_init_mode, :runtime

config :phoenix_live_view,
  debug_heex_annotations: true,
  debug_attributes: true,
  enable_expensive_runtime_checks: true
