defmodule PokedexWeb.TMLive do
  use PokedexWeb, :live_view

  alias PokedexWeb.Layouts

  @all_types ~w(normal fire water grass electric ice fighting poison ground flying
    psychic bug rock ghost dragon dark steel fairy)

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
    version_groups = Pokedex.Machines.version_groups()

    pokemon_ids =
      Pokedex.Catalog.all()
      |> Map.new(fn p -> {p.name, p.id} end)

    {:ok,
     socket
     |> assign(:page_title, "Machinedex")
     |> assign(:all_types, @all_types)
     |> assign(:version_groups, version_groups)
     |> assign(:selected_vg, nil)
     |> assign(:search, "")
     |> assign(:category_filter, :all)
     |> assign(:type_filter, [])
     |> assign(:sort_by, :tm_number)
     |> assign(:sort_dir, :asc)
     |> assign(:expanded_tm, nil)
     |> assign(:expanded_learners, nil)
     |> assign(:pokemon_ids, pokemon_ids)
     |> assign(:tm_data, [])}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    version_groups = socket.assigns.version_groups

    vg =
      cond do
        params["vg"] && params["vg"] in version_groups ->
          params["vg"]

        socket.assigns.selected_vg && socket.assigns.selected_vg in version_groups ->
          socket.assigns.selected_vg

        "scarlet-violet" in version_groups ->
          "scarlet-violet"

        version_groups != [] ->
          List.last(version_groups)

        true ->
          nil
      end

    search = params["move"] || socket.assigns.search

    socket =
      socket
      |> assign(:selected_vg, vg)
      |> assign(:search, search)

    socket = if vg, do: load_machines(socket, vg), else: socket

    {:noreply, socket}
  end

  @impl true
  def handle_event("set_version_group", %{"version_group" => vg}, socket) do
    {:noreply,
     socket
     |> assign(:selected_vg, vg)
     |> assign(:expanded_tm, nil)
     |> assign(:expanded_learners, nil)
     |> load_machines(vg)}
  end

  def handle_event("search", %{"search" => term}, socket) do
    {:noreply, assign(socket, :search, term)}
  end

  def handle_event("set_category", %{"category" => cat}, socket) do
    filter =
      case cat do
        "all" -> :all
        c -> if socket.assigns.category_filter == c, do: :all, else: c
      end

    {:noreply, assign(socket, :category_filter, filter)}
  end

  def handle_event("set_type", %{"type" => v}, socket) do
    current = socket.assigns.type_filter

    filter =
      case v do
        "all" -> []
        t -> if t in current, do: List.delete(current, t), else: current ++ [t]
      end

    {:noreply, assign(socket, :type_filter, filter)}
  end

  def handle_event("toggle_detail", %{"key" => key}, socket) do
    expanded = if socket.assigns.expanded_tm == key, do: nil, else: key
    {:noreply, socket |> assign(:expanded_tm, expanded) |> assign(:expanded_learners, nil)}
  end

  def handle_event("toggle_learners", %{"key" => key}, socket) do
    expanded = if socket.assigns.expanded_learners == key, do: nil, else: key
    {:noreply, assign(socket, :expanded_learners, expanded)}
  end

  def handle_event("sort", %{"col" => col}, socket) do
    col_atom = String.to_existing_atom(col)

    {sort_by, sort_dir} =
      if socket.assigns.sort_by == col_atom do
        {col_atom, if(socket.assigns.sort_dir == :asc, do: :desc, else: :asc)}
      else
        {col_atom, :asc}
      end

    {:noreply,
     socket
     |> assign(:sort_by, sort_by)
     |> assign(:sort_dir, sort_dir)}
  end

  defp load_machines(socket, vg) do
    machines = Pokedex.Machines.for_version_group(vg)
    catalog_names = Map.keys(socket.assigns.pokemon_ids) |> MapSet.new()

    enriched =
      Enum.map(machines, fn m ->
        move = Pokedex.MoveStore.get(m.move_name) || %{}

        flavor_text =
          case Map.get(move, :flavor_texts, %{}) do
            texts when is_map(texts) ->
              Map.get(texts, vg) || texts |> Map.values() |> List.last() || ""

            _ ->
              ""
          end

        learners =
          Map.get(move, :learners, [])
          |> Enum.filter(&MapSet.member?(catalog_names, &1))

        %{
          tm_number: m.tm_number,
          move_name: m.move_name,
          type: Map.get(move, :type),
          category: Map.get(move, :category),
          power: Map.get(move, :power),
          accuracy: Map.get(move, :accuracy),
          pp: Map.get(move, :pp),
          effect: Map.get(move, :effect, ""),
          long_effect: Map.get(move, :long_effect, ""),
          flavor_text: flavor_text,
          priority: Map.get(move, :priority, 0),
          target: format_target(Map.get(move, :target)),
          ailment: Map.get(move, :ailment),
          ailment_chance: Map.get(move, :ailment_chance, 0),
          flinch_chance: Map.get(move, :flinch_chance, 0),
          crit_rate: Map.get(move, :crit_rate, 0),
          drain: Map.get(move, :drain, 0),
          healing: Map.get(move, :healing, 0),
          min_hits: Map.get(move, :min_hits),
          max_hits: Map.get(move, :max_hits),
          min_turns: Map.get(move, :min_turns),
          max_turns: Map.get(move, :max_turns),
          stat_changes: Map.get(move, :stat_changes, []),
          learner_count: length(learners),
          learners: learners
        }
      end)

    assign(socket, :tm_data, enriched)
  end

  defp format_target(nil), do: "—"
  defp format_target("selected-pokemon"), do: "One target"
  defp format_target("user"), do: "Self"
  defp format_target("all-other-pokemon"), do: "All others"
  defp format_target("all-opponents"), do: "All opponents"
  defp format_target("all-pokemon"), do: "All Pokémon"
  defp format_target("all-allies"), do: "All allies"
  defp format_target("users-field"), do: "User's side"
  defp format_target("opponents-field"), do: "Opponent's side"
  defp format_target("entire-field"), do: "Entire field"
  defp format_target("user-and-allies"), do: "User & allies"
  defp format_target("user-or-ally"), do: "User or ally"
  defp format_target("specific-move"), do: "Specific move"
  defp format_target("random-opponent"), do: "Random opponent"
  defp format_target("selected-pokemon-me-first"), do: "One target"
  defp format_target("ally"), do: "One ally"
  defp format_target(other), do: other |> String.replace("-", " ") |> String.capitalize()

  defp filtered_and_sorted(machines, search, category_filter, type_filter, sort_by, sort_dir) do
    term = String.downcase(search)

    machines
    |> Enum.filter(fn m ->
      search_match =
        term == "" ||
          String.contains?(String.downcase(m.move_name), term) ||
          String.contains?(String.downcase(m.tm_number), term)

      cat_match = category_filter == :all || m.category == category_filter
      type_match = type_filter == [] || m.type in type_filter

      search_match and cat_match and type_match
    end)
    |> Enum.sort_by(
      fn m -> Map.get(m, sort_by) || "" end,
      if(sort_dir == :asc, do: :asc, else: :desc)
    )
  end

  defp version_group_label(vg) do
    Map.get(@version_group_labels, vg, format_move_name(vg))
  end

  defp format_move_name(name) do
    name |> String.split("-") |> Enum.map(&String.capitalize/1) |> Enum.join(" ")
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

  defp category_label("physical"), do: "Physical"
  defp category_label("special"), do: "Special"
  defp category_label("status"), do: "Status"
  defp category_label(_), do: "—"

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

  defp category_btn_active("physical"), do: "btn-warning text-warning-content"
  defp category_btn_active("special"), do: "btn-info text-info-content"
  defp category_btn_active("status"), do: "btn-neutral text-neutral-content"
  defp category_btn_active(_), do: "btn-primary"

  defp category_dot_color("physical"), do: "bg-orange-500"
  defp category_dot_color("special"), do: "bg-blue-500"
  defp category_dot_color("status"), do: "bg-gray-500"
  defp category_dot_color(_), do: "bg-gray-400"

  defp sort_indicator(col, col, :asc), do: " ▲"
  defp sort_indicator(col, col, :desc), do: " ▼"
  defp sort_indicator(_, _, _), do: ""

  defp format_stat_change(%{stat: stat, change: change}) do
    label = stat |> String.split("-") |> Enum.map(&String.capitalize/1) |> Enum.join(" ")
    sign = if change > 0, do: "+", else: ""
    "#{label} #{sign}#{change}"
  end

  defp format_ailment("none"), do: nil
  defp format_ailment(nil), do: nil
  defp format_ailment(name), do: name |> String.replace("-", " ") |> String.capitalize()

  defp tm_row_key(m), do: "#{m.tm_number}-#{m.move_name}"

  defp has_meta_details?(m) do
    m.priority != 0 ||
      (m.ailment not in [nil, "none"] and m.ailment_chance > 0) ||
      m.flinch_chance > 0 ||
      m.crit_rate > 0 ||
      m.drain != 0 ||
      m.healing != 0 ||
      m.min_hits != nil ||
      m.stat_changes != []
  end
end
