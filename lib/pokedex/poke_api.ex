defmodule Pokedex.PokeAPI do
  @moduledoc false

  @base Application.compile_env(:pokedex, :pokeapi_url, "https://pokeapi.co/api/v2")

  @max_generation 9

  def max_generation, do: @max_generation

  @gen_default_version_group %{
    1 => "red-blue",
    2 => "gold-silver",
    3 => "ruby-sapphire",
    4 => "diamond-pearl",
    5 => "black-white",
    6 => "x-y",
    7 => "sun-moon",
    8 => "sword-shield",
    9 => "scarlet-violet"
  }

  @gen_roman %{
    "generation-i" => 1,
    "generation-ii" => 2,
    "generation-iii" => 3,
    "generation-iv" => 4,
    "generation-v" => 5,
    "generation-vi" => 6,
    "generation-vii" => 7,
    "generation-viii" => 8,
    "generation-ix" => 9
  }

  def default_version_group(gen), do: Map.get(@gen_default_version_group, gen, "red-blue")

  def generation_grid(generation_id)
      when is_integer(generation_id) and generation_id >= 1 and generation_id <= @max_generation do
    species_urls = generation_species_urls(generation_id)

    results =
      species_urls
      |> Task.async_stream(
        fn url ->
          species = get_json_url(url)
          purl = default_pokemon_url(species)
          pokemon_summary(purl)
        end,
        max_concurrency: 8,
        timeout: 120_000,
        ordered: true
      )
      |> Enum.map(fn
        {:ok, item} -> item
        {:exit, reason} -> raise "species fetch failed: #{inspect(reason)}"
      end)
      |> Enum.sort_by(& &1.id)

    {:ok, results}
  rescue
    e -> {:error, Exception.message(e)}
  end

  def generation_grid(_), do: {:error, "invalid generation"}

  def full_catalog do
    results =
      1..@max_generation
      |> Task.async_stream(
        fn gen ->
          case generation_grid(gen) do
            {:ok, list} -> Enum.map(list, &Map.put(&1, :generation, gen))
            {:error, e} -> raise "generation #{gen}: #{inspect(e)}"
          end
        end,
        max_concurrency: 3,
        timeout: 300_000,
        ordered: true
      )
      |> Enum.flat_map(fn
        {:ok, items} -> items
        {:exit, reason} -> raise "catalog task failed: #{inspect(reason)}"
      end)
      |> Enum.sort_by(& &1.id)

    {:ok, results}
  rescue
    e -> {:error, Exception.message(e)}
  end

  defp generation_species_urls(generation_id) do
    data = get_path("/generation/#{generation_id}/")
    Enum.map(data["pokemon_species"] || [], & &1["url"])
  end

  defp default_pokemon_url(species) do
    varieties = species["varieties"] || []

    default =
      Enum.find(varieties, & &1["is_default"]) || List.first(varieties) ||
        raise "no varieties for species"

    default["pokemon"]["url"] ||
      raise "missing default pokemon url"
  end

  defp pokemon_summary(pokemon_url) do
    p = get_json_url(pokemon_url)
    other = (p["sprites"] || %{})["other"] || %{}

    artwork =
      get_in(other, ["official-artwork", "front_default"]) ||
        p["sprites"]["front_default"]

    %{
      id: p["id"],
      name: p["name"],
      artwork: artwork,
      artwork_shiny: get_in(other, ["official-artwork", "front_shiny"]),
      dream_world: get_in(other, ["dream_world", "front_default"]),
      types: Enum.map(p["types"] || [], fn t -> t["type"]["name"] end)
    }
  end

  def pokemon_detail(id) when is_integer(id) do
    pokemon_detail(Integer.to_string(id))
  end

  def pokemon_detail(name) when is_binary(name) do
    pokemon_detail(name, nil)
  end

  def pokemon_detail(name, version_group) when is_binary(name) do
    p = get_path("/pokemon/#{name}/")
    species = get_json_url(p["species"]["url"])
    sprites = p["sprites"] || %{}
    other = sprites["other"] || %{}

    gen = parse_generation(species)
    raw_moves = p["moves"] || []
    available_vgs = extract_available_version_groups(raw_moves)

    target_vg = version_group || default_version_group(gen)

    target_vg =
      if target_vg in available_vgs, do: target_vg, else: List.first(available_vgs) || target_vg

    level_up_moves = extract_moves_for_vg(raw_moves, target_vg, "level-up")
    machine_moves = extract_moves_for_vg(raw_moves, target_vg, "machine")

    move_names =
      (Enum.map(level_up_moves, & &1.name) ++ Enum.map(machine_moves, & &1.name))
      |> Enum.uniq()

    move_details_map = fetch_move_details(move_names)

    enriched_level_up =
      Enum.map(level_up_moves, fn m -> Map.merge(m, Map.get(move_details_map, m.name, %{})) end)

    enriched_machine =
      Enum.map(machine_moves, fn m -> Map.merge(m, Map.get(move_details_map, m.name, %{})) end)

    raw_abilities = p["abilities"] || []
    ability_names = Enum.map(raw_abilities, fn a -> a["ability"]["name"] end)
    ability_details_map = fetch_ability_details(ability_names)

    abilities =
      Enum.map(raw_abilities, fn a ->
        aname = a["ability"]["name"]
        detail = Map.get(ability_details_map, aname, %{})

        %{
          name: aname,
          hidden: a["is_hidden"],
          effect: Map.get(detail, :effect, "")
        }
      end)

    %{
      id: p["id"],
      name: p["name"],
      generation: gen,
      artwork:
        get_in(other, ["official-artwork", "front_default"]) ||
          sprites["front_default"],
      artwork_shiny: get_in(other, ["official-artwork", "front_shiny"]),
      dream_world: get_in(other, ["dream_world", "front_default"]),
      cry_url: get_in(p, ["cries", "latest"]),
      types: Enum.map(p["types"] || [], fn t -> t["type"]["name"] end),
      height_dm: p["height"],
      weight_hg: p["weight"],
      abilities: abilities,
      stats:
        Enum.map(p["stats"] || [], fn s ->
          %{name: s["stat"]["name"], base: s["base_stat"]}
        end),
      moves: enriched_level_up,
      machine_moves: enriched_machine,
      version_group: target_vg,
      available_version_groups: available_vgs,
      flavor_text: flavor_text_en(species)
    }
  end

  def pokemon_detail(id, version_group) when is_integer(id) do
    pokemon_detail(Integer.to_string(id), version_group)
  end

  defp parse_generation(species) do
    gen_name = get_in(species, ["generation", "name"]) || "generation-i"
    Map.get(@gen_roman, gen_name, 1)
  end

  defp extract_available_version_groups(raw_moves) do
    raw_moves
    |> Enum.flat_map(fn m ->
      (m["version_group_details"] || [])
      |> Enum.map(&get_in(&1, ["version_group", "name"]))
    end)
    |> Enum.uniq()
    |> Enum.sort()
  end

  defp extract_moves_for_vg(raw_moves, version_group, method) do
    raw_moves
    |> Enum.flat_map(fn m ->
      move_name = get_in(m, ["move", "name"]) || ""

      (m["version_group_details"] || [])
      |> Enum.filter(fn vgd ->
        get_in(vgd, ["version_group", "name"]) == version_group &&
          get_in(vgd, ["move_learn_method", "name"]) == method
      end)
      |> Enum.map(fn vgd ->
        %{name: move_name, level: vgd["level_learned_at"] || 0}
      end)
    end)
    |> Enum.uniq_by(& &1.name)
    |> Enum.sort_by(& &1.level)
  end

  defp fetch_move_details(move_names) do
    move_names
    |> Task.async_stream(
      fn name ->
        data = get_path("/move/#{name}/")
        chance = data["effect_chance"]

        effect =
          (data["effect_entries"] || [])
          |> Enum.find_value("", fn e ->
            if get_in(e, ["language", "name"]) == "en", do: e["short_effect"]
          end)
          |> resolve_effect_chance(chance)

        detail = %{
          type: get_in(data, ["type", "name"]),
          category: get_in(data, ["damage_class", "name"]),
          power: data["power"],
          accuracy: data["accuracy"],
          pp: data["pp"],
          effect: effect
        }

        {name, detail}
      end,
      max_concurrency: 10,
      timeout: 30_000
    )
    |> Enum.reduce(%{}, fn
      {:ok, {name, detail}}, acc -> Map.put(acc, name, detail)
      _, acc -> acc
    end)
  end

  defp fetch_ability_details(ability_names) do
    ability_names
    |> Enum.uniq()
    |> Task.async_stream(
      fn name ->
        data = get_path("/ability/#{name}/")

        effect =
          (data["effect_entries"] || [])
          |> Enum.find_value("", fn e ->
            if get_in(e, ["language", "name"]) == "en", do: e["short_effect"]
          end)
          |> resolve_effect_chance(nil)

        {name, %{effect: effect}}
      end,
      max_concurrency: 5,
      timeout: 30_000
    )
    |> Enum.reduce(%{}, fn
      {:ok, {name, detail}}, acc -> Map.put(acc, name, detail)
      _, acc -> acc
    end)
  end

  defp resolve_effect_chance(text, chance) when is_binary(text) do
    cond do
      is_integer(chance) ->
        String.replace(text, "$effect_chance", Integer.to_string(chance))

      String.contains?(text, "$effect_chance") ->
        String.replace(text, "$effect_chance", "")
        |> String.replace("% chance", " chance")
        |> String.replace("  ", " ")

      true ->
        text
    end
  end

  defp resolve_effect_chance(text, _), do: text

  defp flavor_text_en(species) do
    species
    |> Map.get("flavor_text_entries", [])
    |> Enum.find_value("", fn e ->
      if get_in(e, ["language", "name"]) == "en" do
        e["flavor_text"]
        |> String.replace(~r/\s+/, " ")
        |> String.trim()
      else
        false
      end
    end)
  end

  defp get_path(path) do
    Pokedex.PokeCache.fetch({:path, path}, fn ->
      request_json!(@base <> path)
    end)
  end

  defp get_json_url(url) do
    Pokedex.PokeCache.fetch({:url, url}, fn -> request_json!(url) end)
  end

  defp request_json!(url) do
    case Req.get(url, receive_timeout: 60_000) do
      {:ok, %{status: 200, body: body}} when is_map(body) ->
        body

      {:ok, %{status: 200, body: body}} when is_binary(body) ->
        Jason.decode!(body)

      {:ok, %{status: status}} ->
        raise "PokeAPI HTTP #{status} for #{url}"

      {:error, err} ->
        raise "PokeAPI request failed: #{inspect(err)}"
    end
  end
end
