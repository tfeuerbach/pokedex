defmodule PokedexWeb.GridLive do
  use PokedexWeb, :live_view

  alias PokedexWeb.Layouts

  @all_types ~w(normal fire water grass electric ice fighting poison ground flying
    psychic bug rock ghost dragon dark steel fairy)

  @model_base "https://raw.githubusercontent.com/Pokemon-3D-api/assets/main/models/opt"

  @version_group_labels %{
    "red-blue" => "Red / Blue",
    "yellow" => "Yellow",
    "gold-silver" => "Gold / Silver",
    "crystal" => "Crystal",
    "ruby-sapphire" => "Ruby / Sapphire",
    "emerald" => "Emerald",
    "firered-leafgreen" => "FireRed / LeafGreen",
    "diamond-pearl" => "Diamond / Pearl",
    "platinum" => "Platinum",
    "heartgold-soulsilver" => "HeartGold / SoulSilver",
    "black-white" => "Black / White",
    "black-2-white-2" => "Black 2 / White 2",
    "colosseum" => "Colosseum",
    "xd" => "XD: Gale of Darkness",
    "x-y" => "X / Y",
    "omega-ruby-alpha-sapphire" => "Omega Ruby / Alpha Sapphire",
    "sun-moon" => "Sun / Moon",
    "ultra-sun-ultra-moon" => "Ultra Sun / Ultra Moon",
    "lets-go-pikachu-lets-go-eevee" => "Let's Go, Pikachu! / Let's Go, Eevee!",
    "sword-shield" => "Sword / Shield",
    "the-isle-of-armor" => "The Isle of Armor",
    "the-crown-tundra" => "The Crown Tundra",
    "brilliant-diamond-shining-pearl" => "Brilliant Diamond / Shining Pearl",
    "legends-arceus" => "Legends: Arceus",
    "scarlet-violet" => "Scarlet / Violet",
    "the-teal-mask" => "The Teal Mask",
    "the-indigo-disk" => "The Indigo Disk",
    "legends-za" => "Legends: Z-A",
    "red-green-japan" => "Red / Green (Japan)",
    "blue-japan" => "Blue (Japan)"
  }

  @impl true
  def mount(_params, _session, socket) do
    catalog = Pokedex.Catalog.all()

    {:ok,
     socket
     |> assign(:page_title, "LiveView Pokédex")
     |> assign(:all_types, @all_types)
     |> assign(:generation_filter, :all)
     |> assign(:type_filter, [])
     |> assign(:search_term, "")
     |> assign(:modal_id, nil)
     |> assign(:modal_basic, nil)
     |> assign(:modal_view, :artwork)
     |> assign(:modal_shiny, false)
     |> assign(:modal_pokemon, nil)
     |> assign(:model_error, false)
     |> assign(:selected_version_group, nil)
     |> assign(:move_tab, :level_up)
     |> assign(:pokemon_level, 50)
     |> assign(:catalog, catalog)
     |> assign(:details_available, Pokedex.PokemonDetails.ready?())}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    socket =
      case params do
        %{"pokemon" => name} when is_binary(name) and name != "" ->
          case Enum.find(socket.assigns.catalog, &(&1.name == name)) do
            nil ->
              socket

            basic ->
              detail = assemble_pokemon_detail(basic.id, nil)

              socket
              |> assign(:modal_id, basic.id)
              |> assign(:modal_basic, basic)
              |> assign(:modal_view, :artwork)
              |> assign(:modal_shiny, false)
              |> assign(:model_error, false)
              |> assign(:selected_version_group, detail && detail.version_group)
              |> assign(:move_tab, :level_up)
              |> assign(:modal_pokemon, detail)
          end

        _ ->
          socket
      end

    {:noreply, socket}
  end

  @impl true
  def handle_event("set_generation", %{"generation" => v}, socket) do
    filter =
      case v do
        "all" -> :all
        "" -> :all
        x -> String.to_integer(x)
      end

    {:noreply,
     socket
     |> assign(:generation_filter, filter)
     |> push_event("pokedex_filter", %{
       gen: encode_filter(filter),
       type: encode_type_filter(socket.assigns.type_filter),
       search: socket.assigns.search_term
     })}
  end

  def handle_event("set_type", %{"type" => v}, socket) do
    current = socket.assigns.type_filter

    filter =
      case v do
        "all" ->
          []

        t when is_binary(t) ->
          if t in current, do: List.delete(current, t), else: current ++ [t]
      end

    {:noreply,
     socket
     |> assign(:type_filter, filter)
     |> push_event("pokedex_filter", %{
       gen: encode_filter(socket.assigns.generation_filter),
       type: encode_type_filter(filter),
       search: socket.assigns.search_term
     })}
  end

  def handle_event("search", %{"search" => term}, socket) do
    {:noreply,
     socket
     |> assign(:search_term, term)
     |> push_event("pokedex_filter", %{
       gen: encode_filter(socket.assigns.generation_filter),
       type: encode_type_filter(socket.assigns.type_filter),
       search: term
     })}
  end

  def handle_event("open_modal", %{"id" => id}, socket) do
    id = String.to_integer(id)
    basic = Enum.find(socket.assigns.catalog, &(&1.id == id))
    detail = assemble_pokemon_detail(id, nil)

    {:noreply,
     socket
     |> assign(:modal_id, id)
     |> assign(:modal_basic, basic)
     |> assign(:modal_view, :artwork)
     |> assign(:modal_shiny, false)
     |> assign(:model_error, false)
     |> assign(:selected_version_group, detail && detail.version_group)
     |> assign(:move_tab, :level_up)
     |> assign(:modal_pokemon, detail)}
  end

  def handle_event("set_version_group", %{"version_group" => vg}, socket) do
    id = socket.assigns.modal_id
    detail = assemble_pokemon_detail(id, vg)

    {:noreply,
     socket
     |> assign(:selected_version_group, vg)
     |> assign(:modal_pokemon, detail)}
  end

  def handle_event("set_move_tab", %{"tab" => tab}, socket) do
    move_tab =
      case tab do
        "machine" -> :machine
        _ -> :level_up
      end

    {:noreply, assign(socket, :move_tab, move_tab)}
  end

  def handle_event("set_level", %{"level" => level_str}, socket) do
    level = String.to_integer(level_str) |> max(1) |> min(100)
    {:noreply, assign(socket, :pokemon_level, level)}
  end

  def handle_event("noop", _, socket), do: {:noreply, socket}

  def handle_event("close_modal", _, socket) do
    {:noreply,
     socket
     |> assign(:modal_id, nil)
     |> assign(:modal_basic, nil)
     |> assign(:modal_pokemon, nil)}
  end

  def handle_event("set_view", %{"mode" => mode}, socket) do
    view =
      case mode do
        "artwork" -> :artwork
        "sprite" -> :sprite
        "dreamworld" -> :dream_world
        "3d" -> :model_3d
        _ -> :artwork
      end

    {:noreply,
     socket
     |> assign(:modal_view, view)
     |> assign(:model_error, false)}
  end

  def handle_event("toggle_shiny", _, socket) do
    {:noreply,
     socket
     |> assign(:modal_shiny, !socket.assigns.modal_shiny)
     |> assign(:model_error, false)}
  end

  def handle_event("model_load_error", _, socket) do
    {:noreply, assign(socket, :model_error, true)}
  end

  defp model_url(id, true = _shiny), do: "#{@model_base}/shiny/#{id}.glb"
  defp model_url(id, _shiny), do: "#{@model_base}/regular/#{id}.glb"

  defp artwork_path(id, true = _shiny), do: "/sprites/artwork/shiny/#{id}.png"
  defp artwork_path(id, _shiny), do: "/sprites/artwork/#{id}.png"

  defp animated_sprite_path(name, true = _shiny),
    do: "/sprites/animated/shiny/#{sprite_name(name)}.gif"

  defp animated_sprite_path(name, _shiny), do: "/sprites/animated/#{sprite_name(name)}.gif"

  @sprite_name_map %{
    "nidoran-f" => "nidoran_f",
    "nidoran-m" => "nidoran_m",
    "mr-mime" => "mr.mime",
    "mime-jr" => "mime_jr",
    "mr-rime" => "mr.rime",
    "tapu-koko" => "tapukoko",
    "tapu-lele" => "tapulele",
    "tapu-bulu" => "tapubulu",
    "tapu-fini" => "tapufini",
    "type-null" => "typenull"
  }
  defp sprite_name(name), do: Map.get(@sprite_name_map, name, name)

  defp encode_filter(:all), do: "all"
  defp encode_filter(g) when is_integer(g), do: Integer.to_string(g)
  defp encode_filter(s) when is_binary(s), do: s

  defp encode_type_filter([]), do: "all"
  defp encode_type_filter(types) when is_list(types), do: Enum.join(types, "|")

  defp assemble_pokemon_detail(id, version_group) do
    case Pokedex.PokemonDetails.get(id) do
      nil ->
        nil

      detail ->
        target_vg = version_group || Pokedex.PokeAPI.default_version_group(detail.generation)

        target_vg =
          if target_vg in detail.available_version_groups,
            do: target_vg,
            else: List.first(detail.available_version_groups) || target_vg

        learnset = Map.get(detail.learnsets, target_vg, %{level_up: [], machine: []})

        level_up_moves = enrich_moves(learnset.level_up)
        machine_moves = enrich_moves(learnset.machine)

        abilities =
          Enum.map(detail.abilities, fn a ->
            ability_detail = Pokedex.AbilityStore.get(a.name)

            %{
              name: a.name,
              hidden: a.hidden,
              effect: (ability_detail && ability_detail.effect) || ""
            }
          end)

        %{
          id: id,
          name: detail.name,
          generation: detail.generation,
          cry_url: detail.cry_url,
          types: detail.types,
          height_dm: detail.height_dm,
          weight_hg: detail.weight_hg,
          abilities: abilities,
          stats: detail.stats,
          moves: level_up_moves,
          machine_moves: machine_moves,
          version_group: target_vg,
          available_version_groups: detail.available_version_groups,
          flavor_text: detail.flavor_text
        }
    end
  end

  defp enrich_moves(move_refs) do
    Enum.map(move_refs, fn m ->
      move_detail = Pokedex.MoveStore.get(m.name) || %{}
      Map.merge(m, move_detail)
    end)
  end

  defp format_name(name) do
    name |> String.split("-") |> Enum.map(&String.capitalize/1) |> Enum.join(" ")
  end

  defp format_stat_name(name) do
    name |> String.split("-") |> Enum.map(&String.capitalize/1) |> Enum.join(" ")
  end

  defp format_move_name(name) do
    name |> String.split("-") |> Enum.map(&String.capitalize/1) |> Enum.join(" ")
  end

  defp format_height(dm) when is_integer(dm), do: "#{Float.round(dm / 10.0, 1)} m"
  defp format_weight(hg) when is_integer(hg), do: "#{Float.round(hg / 10.0, 1)} kg"

  defp stat_bar_pct(value) when is_integer(value), do: min(100, round(value * 100 / 255))

  defp calc_stat("hp", base, level), do: div(2 * base * level, 100) + level + 10
  defp calc_stat(_name, base, level), do: div(2 * base * level, 100) + 5

  defp known_moves(moves, level) do
    Enum.filter(moves, fn m -> m.level > 0 and m.level <= level end)
  end

  defp upcoming_moves(moves, level) do
    Enum.filter(moves, fn m -> m.level == 0 or m.level > level end)
  end

  defp type_btn_active("fire"), do: "btn-error text-error-content"
  defp type_btn_active("water"), do: "btn-info text-info-content"
  defp type_btn_active("grass"), do: "btn-success text-success-content"
  defp type_btn_active("electric"), do: "btn-warning text-warning-content"
  defp type_btn_active("psychic"), do: "btn-secondary text-secondary-content"
  defp type_btn_active("ice"), do: "btn-info text-info-content"
  defp type_btn_active("dragon"), do: "btn-accent text-accent-content"
  defp type_btn_active("dark"), do: "btn-neutral text-neutral-content"
  defp type_btn_active("fairy"), do: "btn-secondary text-secondary-content"
  defp type_btn_active("fighting"), do: "btn-warning text-warning-content"
  defp type_btn_active("poison"), do: "btn-secondary text-secondary-content"
  defp type_btn_active("ground"), do: "btn-warning text-warning-content"
  defp type_btn_active("flying"), do: "btn-info text-info-content"
  defp type_btn_active("bug"), do: "btn-success text-success-content"
  defp type_btn_active("rock"), do: "btn-neutral text-neutral-content"
  defp type_btn_active("ghost"), do: "btn-neutral text-neutral-content"
  defp type_btn_active("steel"), do: "btn-neutral text-neutral-content"
  defp type_btn_active(_), do: "btn-primary"

  defp type_dot_color("fire"), do: "bg-red-500"
  defp type_dot_color("water"), do: "bg-blue-500"
  defp type_dot_color("grass"), do: "bg-green-500"
  defp type_dot_color("electric"), do: "bg-yellow-400"
  defp type_dot_color("psychic"), do: "bg-pink-400"
  defp type_dot_color("ice"), do: "bg-cyan-300"
  defp type_dot_color("dragon"), do: "bg-indigo-600"
  defp type_dot_color("dark"), do: "bg-gray-700"
  defp type_dot_color("fairy"), do: "bg-pink-300"
  defp type_dot_color("fighting"), do: "bg-orange-600"
  defp type_dot_color("poison"), do: "bg-purple-500"
  defp type_dot_color("ground"), do: "bg-amber-600"
  defp type_dot_color("flying"), do: "bg-sky-400"
  defp type_dot_color("bug"), do: "bg-lime-500"
  defp type_dot_color("rock"), do: "bg-stone-500"
  defp type_dot_color("ghost"), do: "bg-purple-700"
  defp type_dot_color("steel"), do: "bg-slate-400"
  defp type_dot_color("normal"), do: "bg-gray-400"
  defp type_dot_color(_), do: "bg-gray-400"

  defp type_badge_class("fire"), do: "badge-error text-error-content"
  defp type_badge_class("water"), do: "badge-info text-info-content"
  defp type_badge_class("grass"), do: "badge-success text-success-content"
  defp type_badge_class("electric"), do: "badge-warning text-warning-content"
  defp type_badge_class("psychic"), do: "badge-secondary"
  defp type_badge_class("ice"), do: "badge-info badge-outline"
  defp type_badge_class("dragon"), do: "badge-accent"
  defp type_badge_class("dark"), do: "badge-neutral"
  defp type_badge_class("fairy"), do: "badge-secondary badge-outline"
  defp type_badge_class("fighting"), do: "badge-warning"
  defp type_badge_class("poison"), do: "badge-secondary"
  defp type_badge_class("ground"), do: "badge-warning badge-outline"
  defp type_badge_class("flying"), do: "badge-info badge-outline"
  defp type_badge_class("bug"), do: "badge-success badge-outline"
  defp type_badge_class("rock"), do: "badge-neutral badge-outline"
  defp type_badge_class("ghost"), do: "badge-neutral"
  defp type_badge_class("steel"), do: "badge-neutral badge-outline"
  defp type_badge_class("normal"), do: "badge-ghost"
  defp type_badge_class(_), do: "badge-ghost"

  defp version_group_label(vg) do
    Map.get(@version_group_labels, vg, format_name(vg))
  end

  defp type_color_class(type) do
    case type do
      "normal" -> "bg-gray-400"
      "fire" -> "bg-red-500"
      "water" -> "bg-blue-500"
      "grass" -> "bg-green-500"
      "electric" -> "bg-yellow-400"
      "ice" -> "bg-cyan-300"
      "fighting" -> "bg-orange-600"
      "poison" -> "bg-purple-500"
      "ground" -> "bg-amber-600"
      "flying" -> "bg-sky-400"
      "psychic" -> "bg-pink-400"
      "bug" -> "bg-lime-500"
      "rock" -> "bg-stone-500"
      "ghost" -> "bg-purple-700"
      "dragon" -> "bg-indigo-600"
      "dark" -> "bg-gray-700"
      "steel" -> "bg-slate-400"
      "fairy" -> "bg-pink-300"
      _ -> "bg-gray-400"
    end
  end

  defp category_label("physical"), do: "Phys"
  defp category_label("special"), do: "Spec"
  defp category_label("status"), do: "Stat"
  defp category_label(_), do: "—"
end
