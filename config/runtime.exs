import Config

if System.get_env("PHX_SERVER") do
  config :pokedex, PokedexWeb.Endpoint, server: true
end

config :pokedex, PokedexWeb.Endpoint,
  http: [port: String.to_integer(System.get_env("PORT", "4000"))]

if config_env() == :prod do
  secret_key_base =
    System.get_env("SECRET_KEY_BASE") ||
      raise "environment variable SECRET_KEY_BASE is missing"

  host =
    System.get_env("PHX_HOST") ||
      case System.get_env("FLY_APP_NAME") do
        nil -> "localhost"
        name -> "#{name}.fly.dev"
      end

  check_origin =
    case System.get_env("PHX_CHECK_ORIGIN") do
      "false" -> false
      nil -> ["https://" <> host, "http://" <> host]
      origins -> String.split(origins, ",", trim: true)
    end

  config :pokedex, :dns_cluster_query, System.get_env("DNS_CLUSTER_QUERY")

  config :pokedex, PokedexWeb.Endpoint,
    url: [host: host, port: 443, scheme: "https"],
    http: [ip: {0, 0, 0, 0, 0, 0, 0, 0}],
    secret_key_base: secret_key_base,
    check_origin: check_origin
end
