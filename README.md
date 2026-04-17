# LiveView Pokédex

**[pokedex.tfeuerbach.dev](https://pokedex.tfeuerbach.dev)**

[![Elixir](https://img.shields.io/badge/Elixir-1.18-4B275F?logo=elixir&logoColor=white)](https://elixir-lang.org)
[![Phoenix](https://img.shields.io/badge/Phoenix-1.8-F05423?logo=phoenixframework&logoColor=white)](https://www.phoenixframework.org)
[![LiveView](https://img.shields.io/badge/LiveView-1.1-F05423)](https://hexdocs.pm/phoenix_live_view)
[![Tailwind CSS](https://img.shields.io/badge/Tailwind_CSS-4.1-38BDF8?logo=tailwindcss&logoColor=white)](https://tailwindcss.com)
[![daisyUI](https://img.shields.io/badge/daisyUI-5-1AD1A5?logo=daisyui&logoColor=white)](https://daisyui.com)
[![PokeAPI](https://img.shields.io/badge/PokeAPI-v2-EF5350)](https://pokeapi.co)

A browsable, filterable Pokédex and Machinedex built with Elixir and Phoenix LiveView. Every Pokémon across all nine generations displayed in a responsive grid with animated sprites, official artwork, Dream World SVGs, interactive 3D models, type/generation filtering, shiny variants, cries, and detailed stat breakdowns. Browse every TM/HM across all game versions with expandable detail panels — all in real time with no page reloads.

## Features

- **Full catalog** — all 1,025 Pokémon from Generations I through IX
- **Real-time search** — instant text filtering by name or Pokédex number with FLIP animations
- **Client-side filtering** — filter by generation dropdown and/or multi-select type buttons with smooth CSS transitions
- **Four view modes per Pokémon** — Official Artwork, Animated Sprite, Dream World (SVG), and interactive 3D Model (via `<model-viewer>`)
- **Shiny toggle** — switch between regular and shiny variants across all view modes
- **Pokémon cries** — play each Pokémon's cry audio from PokeAPI
- **Detail modal** — flavor text, height/weight, abilities with effect tooltips, base stat bars, and version-accurate level-up & TM/HM moves with type, power, accuracy, and PP
- **Machinedex** — browse every TM/HM across all 26 game version groups; click any row to expand in-game descriptions, battle mechanics (priority, status effects, flinch/crit rates, drain/recoil, multi-hit), stat change badges, and learner counts
- **Version group selector** — switch between game versions to see accurate learnsets and TM lists; defaults to the Pokémon's native generation
- **Dark/light/system theme** — toggle persisted via `localStorage`
- **Pre-warmed catalog** — ETS-backed cache loaded from JSON snapshots at boot for instant page loads
- **Local sprite serving** — all artwork, animated sprites, and SVGs downloaded at build time via `mix pokemon.seed` and served from `Plug.Static`

## Architecture

```mermaid
flowchart LR
  subgraph seed [Build Time · mix pokemon.seed]
    PokeAPI[PokeAPI v2] --> Fetch
    ProjectPokemon[Project Pokemon] --> Sprites[Download Sprites]
    Fetch[Fetch catalog, details,\nmoves, abilities, TMs]
    Fetch --> JSON[(5 JSON snapshots)]
    Sprites --> Static[(priv/static/sprites)]
  end

  subgraph server [Phoenix Server · Application Boot]
    JSON --> ETS[5 GenServers\nload JSON into ETS]

    subgraph ets [ETS Tables · read_concurrency]
      Catalog[Catalog]
      Details[PokemonDetails]
      Moves[MoveStore]
      Abilities[AbilityStore]
      Machines[Machines]
    end

    ETS --> ets

    subgraph live [LiveViews · zero API calls]
      GridLive[GridLive\nPokédex grid + modal]
      TMLive[TMLive\nMachinedex]
    end

    Catalog & Details & Moves & Abilities --> GridLive
    Machines & Moves --> TMLive
  end

  subgraph client [Browser]
    LiveJS[LiveView JS + Hooks]
    Endpoint[Plug.Static\nserves sprites]
  end

  live <-->|WebSocket| LiveJS
  Static --> Endpoint
  Pokemon3D[Pokemon 3D API\nGLB models] -.->|CDN at runtime| LiveJS
```

**Build time** — `mix pokemon.seed` fetches everything from PokeAPI: the full catalog (all 9 generations), every Pokémon's details and learnsets across all version groups, ~800 moves with battle mechanics, ~300 abilities, and 2,200+ TM entries. It writes 5 JSON snapshots to `priv/data/` and downloads all sprite variants into `priv/static/sprites/`. Run as part of your deploy pipeline or on a schedule to pick up new generations.

**Boot** — Five GenServers load their JSON snapshots into ETS tables with `:read_concurrency`. Total memory footprint is ~50 MB. No network calls.

**Runtime** — Everything is served from ETS. Clicking a Pokémon assembles stats, moves, and abilities from three microsecond ETS lookups — no loading spinners, no API calls. The Machinedex works the same way. Switching version groups, filtering, searching — all instant. The only external request at runtime is loading 3D `.glb` models from a CDN.

## Data Sources

| Source | What it provides |
|---|---|
| [PokeAPI v2](https://pokeapi.co) | Pokémon stats/abilities/moves, TM/machine mappings, move details (effects, flavor text, meta), official artwork, Dream World SVGs, cries |
| [Project Pokemon](https://projectpokemon.org) | Animated 3D sprite GIFs |
| [Pokemon 3D API](https://github.com/Pokemon-3D-api/assets) | Interactive `.glb` models for `<model-viewer>` |

## Project Structure

```
lib/
├── pokedex/                  # Business logic (no web dependencies)
│   ├── application.ex        # OTP supervision tree (5 data GenServers)
│   ├── catalog.ex            # GenServer — ETS grid catalog
│   ├── machines.ex           # GenServer — ETS TM/machine mappings
│   ├── pokemon_details.ex    # GenServer — ETS full pokemon details + learnsets
│   ├── move_store.ex         # GenServer — ETS move details (type, power, meta, learners)
│   ├── ability_store.ex      # GenServer — ETS ability descriptions
│   ├── poke_api.ex           # PokeAPI v2 HTTP client (used by seed task)
│   └── poke_cache.ex         # GenServer — ETS request-level cache (seed time)
├── pokedex_web/              # Web layer
│   ├── live/
│   │   ├── grid_live.ex      # Pokemon grid — filters, search, modal, detail views
│   │   ├── grid_live.html.heex
│   │   ├── tm_live.ex        # Machinedex — version group selector, sortable table, expandable details
│   │   └── tm_live.html.heex
│   ├── components/
│   │   ├── core_components.ex
│   │   └── layouts.ex        # App shell, navigation, flash group, theme toggle
│   ├── endpoint.ex           # Plug pipeline, static file serving
│   └── router.ex             # Routes: / → GridLive, /tms → TMLive
├── mix/tasks/
│   └── pokemon.seed.ex       # Build-time fetcher — catalog, details, moves, abilities, machines, sprites
assets/
├── js/app.js                 # LiveSocket, JS hooks (PokedexFilter, PlayCry, ModelViewer)
└── css/app.css               # Tailwind v4, daisyUI themes, card/tooltip animations
priv/
├── data/                     # All generated by mix pokemon.seed (~19 MB total)
│   ├── catalog.json          # Grid catalog (id, name, artwork, types, generation)
│   ├── pokemon_details.json  # Full details + per-VG learnsets for all 1,025 pokemon
│   ├── moves.json            # ~800 moves with effects, meta, flavor texts, learners
│   ├── abilities.json        # ~300 abilities with effect descriptions
│   └── machines.json         # TM/machine mappings across 26 version groups
└── static/sprites/           # Locally served sprite assets
    ├── artwork/              # Official artwork PNGs (normal + shiny/)
    ├── animated/             # Animated 3D sprite GIFs (normal + shiny/)
    └── dreamworld/           # Dream World SVGs
```

## Development

### Prerequisites

- [Elixir](https://elixir-lang.org/install.html) 1.15+
- [Erlang/OTP](https://www.erlang.org/) 27+
- [Node.js](https://nodejs.org/)

### Setup

```bash
git clone https://github.com/YOUR_USERNAME/pokedex.git
cd pokedex
mix setup              # Install deps + build assets
mix pokemon.seed       # Fetch all data from PokeAPI
mix phx.server         # Start at http://localhost:4000
```

`mix pokemon.seed` fetches the full Pokémon catalog, all move/ability details, TM mappings, and sprite artwork from PokeAPI. It only needs to be run once — the data is cached to `priv/data/` as JSON snapshots.

### Common commands

| Command | What it does |
|---|---|
| `mix phx.server` | Start the dev server |
| `mix pokemon.seed` | Re-fetch all data from PokeAPI |
| `mix precommit` | Compile (warnings-as-errors), format, and run tests |
| `mix test` | Run the test suite |
| `mix format` | Format all Elixir files |

### Docker

```bash
docker build -t pokedex .
docker run -p 4000:4000 -e SECRET_KEY_BASE=$(mix phx.gen.secret) -e PHX_HOST=localhost pokedex
```

The Dockerfile runs `mix pokemon.seed` during the build stage, so the image ships fully self-contained with all data baked in.

## License

MIT — see [LICENSE](LICENSE). Pokémon is a trademark of Nintendo / Game Freak / The Pokémon Company. This project is not affiliated with or endorsed by them.
