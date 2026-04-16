defmodule Mix.Tasks.Pokemon.Seed do
  @shortdoc "Fetch pokemon catalog and sprites to priv/"
  @moduledoc "Run at build time so the release ships with a pre-built catalog and local sprites."

  use Mix.Task
  require Logger

  @sprite_base "https://projectpokemon.org/images"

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

  @pokeapi_base Application.compile_env(:pokedex, :pokeapi_url, "https://pokeapi.co/api/v2")

  @impl Mix.Task
  def run(_args) do
    Mix.Task.run("app.start")

    IO.puts("Fetching catalog from PokeAPI...")

    catalog =
      case Pokedex.PokeAPI.full_catalog() do
        {:ok, catalog} ->
          Pokedex.Catalog.write_to_disk(catalog)
          IO.puts("Catalog: #{length(catalog)} pokemon written")

          IO.puts("Downloading sprites...")
          download_sprites(catalog)
          IO.puts("Sprites done")
          catalog

        {:error, reason} ->
          Mix.raise("Failed to fetch catalog: #{inspect(reason)}")
      end

    IO.puts("Fetching TM/machine data from PokeAPI...")
    machines = fetch_all_machines()
    Pokedex.Machines.write_to_disk(machines)

    total_entries = machines |> Map.values() |> Enum.map(&length/1) |> Enum.sum()
    IO.puts("Machines: #{total_entries} entries across #{map_size(machines)} version groups")

    IO.puts("Fetching full pokemon details for all #{length(catalog)} pokemon...")
    {all_details, all_move_names, all_ability_names} = fetch_all_pokemon_details(catalog)
    Pokedex.PokemonDetails.write_to_disk(all_details)
    IO.puts("Pokemon details: #{map_size(all_details)} pokemon written")

    IO.puts("Fetching #{length(all_move_names)} unique move details...")
    moves = fetch_all_move_details(all_move_names)
    Pokedex.MoveStore.write_to_disk(moves)
    IO.puts("Moves: #{map_size(moves)} moves written")

    IO.puts("Fetching #{length(all_ability_names)} unique ability details...")
    abilities = fetch_all_ability_details(all_ability_names)
    Pokedex.AbilityStore.write_to_disk(abilities)
    IO.puts("Abilities: #{map_size(abilities)} abilities written")

    IO.puts("Done — all data seeded")
  end

  defp fetch_all_machines do
    urls = fetch_all_machine_urls()
    IO.puts("  Found #{length(urls)} machine entries, fetching details...")

    counter = :counters.new(1, [:atomics])
    total = length(urls)

    results =
      urls
      |> Task.async_stream(
        fn url ->
          data = request_json!(url)
          :counters.add(counter, 1, 1)
          done = :counters.get(counter, 1)

          if rem(done, 200) == 0 do
            IO.puts("  #{done}/#{total} machines")
          end

          item = data["item"] || %{}
          item_name = item["name"] || ""
          move = data["move"] || %{}
          vg = get_in(data, ["version_group", "name"]) || "unknown"

          tm_number = extract_tm_number(item_name)

          %{
            "tm_number" => tm_number,
            "move_name" => move["name"] || "",
            "version_group" => vg
          }
        end,
        max_concurrency: 15,
        timeout: 60_000,
        ordered: false
      )
      |> Enum.reduce([], fn
        {:ok, entry}, acc -> [entry | acc]
        _, acc -> acc
      end)

    IO.puts("  #{total}/#{total} machines complete")

    results
    |> Enum.group_by(& &1["version_group"])
    |> Map.new(fn {vg, entries} ->
      sorted =
        entries
        |> Enum.map(fn e -> %{"tm_number" => e["tm_number"], "move_name" => e["move_name"]} end)
        |> Enum.sort_by(& &1["tm_number"])

      {vg, sorted}
    end)
  end

  defp fetch_all_machine_urls do
    fetch_machine_page("#{@pokeapi_base}/machine/?limit=100", [])
  end

  defp fetch_machine_page(nil, acc), do: acc

  defp fetch_machine_page(url, acc) do
    data = request_json!(url)
    urls = Enum.map(data["results"] || [], & &1["url"])
    next = data["next"]
    fetch_machine_page(next, acc ++ urls)
  end

  defp extract_tm_number(item_name) do
    case Regex.run(~r/^(tm|hm)(\d+)$/, item_name) do
      [_, prefix, num] -> "#{String.upcase(prefix)}#{String.pad_leading(num, 2, "0")}"
      _ -> String.upcase(item_name)
    end
  end

  defp request_json!(url) do
    case Req.get(url, receive_timeout: 60_000, max_retries: 3) do
      {:ok, %{status: 200, body: body}} when is_map(body) -> body
      {:ok, %{status: 200, body: body}} when is_binary(body) -> Jason.decode!(body)
      {:ok, %{status: status}} -> raise "HTTP #{status} for #{url}"
      {:error, err} -> raise "Request failed: #{inspect(err)}"
    end
  end

  defp fetch_all_pokemon_details(catalog) do
    counter = :counters.new(1, [:atomics])
    total = length(catalog)

    results =
      catalog
      |> Task.async_stream(
        fn p ->
          pokemon = request_json!("#{@pokeapi_base}/pokemon/#{p.id}/")
          species = request_json!(pokemon["species"]["url"])

          :counters.add(counter, 1, 1)
          done = :counters.get(counter, 1)
          if rem(done, 100) == 0, do: IO.puts("  #{done}/#{total} pokemon details")

          gen = parse_generation(species)
          raw_moves = pokemon["moves"] || []

          available_vgs =
            raw_moves
            |> Enum.flat_map(fn m ->
              (m["version_group_details"] || [])
              |> Enum.map(&get_in(&1, ["version_group", "name"]))
            end)
            |> Enum.uniq()
            |> Enum.sort()

          learnsets =
            Map.new(available_vgs, fn vg ->
              level_up = extract_vg_moves(raw_moves, vg, "level-up")
              machine = extract_vg_moves(raw_moves, vg, "machine")
              {vg, %{"level_up" => level_up, "machine" => machine}}
            end)

          move_names =
            raw_moves
            |> Enum.map(&get_in(&1, ["move", "name"]))
            |> Enum.reject(&is_nil/1)

          ability_names =
            (pokemon["abilities"] || [])
            |> Enum.map(&get_in(&1, ["ability", "name"]))
            |> Enum.reject(&is_nil/1)

          abilities =
            Enum.map(pokemon["abilities"] || [], fn a ->
              %{"name" => a["ability"]["name"], "hidden" => a["is_hidden"]}
            end)

          flavor_text =
            (species["flavor_text_entries"] || [])
            |> Enum.find_value("", fn e ->
              if get_in(e, ["language", "name"]) == "en" do
                e["flavor_text"] |> String.replace(~r/\s+/, " ") |> String.trim()
              end
            end)

          detail = %{
            "name" => p.name,
            "height_dm" => pokemon["height"],
            "weight_hg" => pokemon["weight"],
            "cry_url" => get_in(pokemon, ["cries", "latest"]),
            "flavor_text" => flavor_text,
            "generation" => gen,
            "types" => Enum.map(pokemon["types"] || [], fn t -> t["type"]["name"] end),
            "stats" =>
              Enum.map(pokemon["stats"] || [], fn s ->
                %{"name" => s["stat"]["name"], "base" => s["base_stat"]}
              end),
            "abilities" => abilities,
            "available_version_groups" => available_vgs,
            "learnsets" => learnsets
          }

          {p.id, detail, move_names, ability_names}
        end,
        max_concurrency: 10,
        timeout: 120_000,
        ordered: false
      )
      |> Enum.reduce({%{}, MapSet.new(), MapSet.new()}, fn
        {:ok, {id, detail, moves, abilities}}, {details_acc, moves_acc, abilities_acc} ->
          {
            Map.put(details_acc, Integer.to_string(id), detail),
            MapSet.union(moves_acc, MapSet.new(moves)),
            MapSet.union(abilities_acc, MapSet.new(abilities))
          }

        _, acc ->
          acc
      end)

    IO.puts("  #{total}/#{total} pokemon details complete")

    {all_details, all_moves, all_abilities} = results

    {all_details, MapSet.to_list(all_moves) |> Enum.sort(),
     MapSet.to_list(all_abilities) |> Enum.sort()}
  end

  defp extract_vg_moves(raw_moves, vg, method) do
    raw_moves
    |> Enum.flat_map(fn m ->
      move_name = get_in(m, ["move", "name"]) || ""

      (m["version_group_details"] || [])
      |> Enum.filter(fn vgd ->
        get_in(vgd, ["version_group", "name"]) == vg &&
          get_in(vgd, ["move_learn_method", "name"]) == method
      end)
      |> Enum.map(fn vgd ->
        %{"name" => move_name, "level" => vgd["level_learned_at"] || 0}
      end)
    end)
    |> Enum.uniq_by(& &1["name"])
    |> Enum.sort_by(& &1["level"])
  end

  defp fetch_all_move_details(move_names) do
    counter = :counters.new(1, [:atomics])
    total = length(move_names)

    move_names
    |> Task.async_stream(
      fn name ->
        data = request_json!("#{@pokeapi_base}/move/#{name}/")

        :counters.add(counter, 1, 1)
        done = :counters.get(counter, 1)
        if rem(done, 100) == 0, do: IO.puts("  #{done}/#{total} moves")

        chance = data["effect_chance"]

        effect =
          (data["effect_entries"] || [])
          |> Enum.find_value("", fn e ->
            if get_in(e, ["language", "name"]) == "en", do: e["short_effect"]
          end)
          |> resolve_effect_chance(chance)

        long_effect =
          (data["effect_entries"] || [])
          |> Enum.find_value("", fn e ->
            if get_in(e, ["language", "name"]) == "en", do: e["effect"]
          end)
          |> resolve_effect_chance(chance)

        flavor_texts =
          (data["flavor_text_entries"] || [])
          |> Enum.filter(fn e -> get_in(e, ["language", "name"]) == "en" end)
          |> Map.new(fn e ->
            vg = get_in(e, ["version_group", "name"]) || "unknown"
            text = e["flavor_text"] |> String.replace(~r/\s+/, " ") |> String.trim()
            {vg, text}
          end)

        meta = data["meta"] || %{}

        stat_changes =
          (data["stat_changes"] || [])
          |> Enum.map(fn sc ->
            %{"stat" => get_in(sc, ["stat", "name"]), "change" => sc["change"]}
          end)

        learners =
          (data["learned_by_pokemon"] || [])
          |> Enum.map(fn p -> p["name"] end)
          |> Enum.reject(&is_nil/1)
          |> Enum.sort()

        target_name = get_in(data, ["target", "name"])

        detail = %{
          "type" => get_in(data, ["type", "name"]),
          "category" => get_in(data, ["damage_class", "name"]),
          "power" => data["power"],
          "accuracy" => data["accuracy"],
          "pp" => data["pp"],
          "effect" => effect,
          "long_effect" => long_effect,
          "effect_chance" => chance,
          "priority" => data["priority"] || 0,
          "target" => target_name,
          "meta" => %{
            "ailment" => get_in(meta, ["ailment", "name"]),
            "ailment_chance" => meta["ailment_chance"] || 0,
            "flinch_chance" => meta["flinch_chance"] || 0,
            "crit_rate" => meta["crit_rate"] || 0,
            "drain" => meta["drain"] || 0,
            "healing" => meta["healing"] || 0,
            "min_hits" => meta["min_hits"],
            "max_hits" => meta["max_hits"],
            "min_turns" => meta["min_turns"],
            "max_turns" => meta["max_turns"]
          },
          "stat_changes" => stat_changes,
          "flavor_texts" => flavor_texts,
          "learners" => learners
        }

        {name, detail}
      end,
      max_concurrency: 15,
      timeout: 60_000,
      ordered: false
    )
    |> Enum.reduce(%{}, fn
      {:ok, {name, detail}}, acc -> Map.put(acc, name, detail)
      _, acc -> acc
    end)
  end

  defp fetch_all_ability_details(ability_names) do
    counter = :counters.new(1, [:atomics])
    total = length(ability_names)

    ability_names
    |> Task.async_stream(
      fn name ->
        data = request_json!("#{@pokeapi_base}/ability/#{name}/")

        :counters.add(counter, 1, 1)
        done = :counters.get(counter, 1)
        if rem(done, 50) == 0, do: IO.puts("  #{done}/#{total} abilities")

        effect =
          (data["effect_entries"] || [])
          |> Enum.find_value("", fn e ->
            if get_in(e, ["language", "name"]) == "en", do: e["short_effect"]
          end)
          |> resolve_effect_chance(nil)

        {name, %{"effect" => effect}}
      end,
      max_concurrency: 10,
      timeout: 30_000,
      ordered: false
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
        text
        |> String.replace("$effect_chance", "")
        |> String.replace("% chance", " chance")
        |> String.replace("  ", " ")

      true ->
        text
    end
  end

  defp resolve_effect_chance(text, _), do: text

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

  defp parse_generation(species) do
    gen_name = get_in(species, ["generation", "name"]) || "generation-i"
    Map.get(@gen_roman, gen_name, 1)
  end

  defp download_sprites(catalog) do
    sprites_dir = Path.join(:code.priv_dir(:pokedex), "static/sprites")

    for sub <- ~w(artwork artwork/shiny dreamworld animated animated/shiny) do
      File.mkdir_p!(Path.join(sprites_dir, sub))
    end

    jobs =
      Enum.flat_map(catalog, fn p ->
        sprite_name = Map.get(@sprite_name_map, p.name, p.name)

        [
          {:direct, p.artwork, Path.join(sprites_dir, "artwork/#{p.id}.png")},
          {:direct, Map.get(p, :artwork_shiny),
           Path.join(sprites_dir, "artwork/shiny/#{p.id}.png")},
          {:direct, Map.get(p, :dream_world), Path.join(sprites_dir, "dreamworld/#{p.id}.svg")},
          {:animated, sprite_name, "normal-sprite",
           Path.join(sprites_dir, "animated/#{sprite_name}.gif")},
          {:animated, sprite_name, "shiny-sprite",
           Path.join(sprites_dir, "animated/shiny/#{sprite_name}.gif")}
        ]
        |> Enum.reject(fn
          {:direct, nil, _} -> true
          _ -> false
        end)
      end)

    total = length(jobs)
    counter = :counters.new(1, [:atomics])

    jobs
    |> Task.async_stream(
      fn job ->
        case job do
          {:direct, url, dest} ->
            download_file(url, dest)

          {:animated, name, prefix, dest} ->
            download_animated(name, prefix, dest)
        end

        :counters.add(counter, 1, 1)
        done = :counters.get(counter, 1)

        if rem(done, 200) == 0 do
          IO.puts("  #{done}/#{total} sprites")
        end
      end,
      max_concurrency: 20,
      timeout: 60_000,
      ordered: false
    )
    |> Stream.run()

    IO.puts("  #{total}/#{total} sprites complete")
  end

  defp download_file(url, dest) do
    unless File.exists?(dest) do
      case Req.get(url, receive_timeout: 30_000, max_retries: 2) do
        {:ok, %{status: 200, body: body}} when is_binary(body) ->
          File.write!(dest, body)

        _ ->
          :skip
      end
    end
  end

  defp download_animated(name, prefix, dest) do
    unless File.exists?(dest) do
      url = "#{@sprite_base}/#{prefix}/#{name}.gif"

      case Req.get(url, receive_timeout: 30_000, max_retries: 2) do
        {:ok, %{status: 200, body: body}} when is_binary(body) ->
          File.write!(dest, body)

        _ ->
          try_shorter_names(String.split(name, "-"), prefix, dest)
      end
    end
  end

  defp try_shorter_names(parts, _prefix, _dest) when length(parts) <= 1, do: :skip

  defp try_shorter_names(parts, prefix, dest) do
    shorter = Enum.drop(parts, -1)
    base = Enum.join(shorter, "-")
    url = "#{@sprite_base}/#{prefix}/#{base}.gif"

    case Req.get(url, receive_timeout: 30_000, max_retries: 1) do
      {:ok, %{status: 200, body: body}} when is_binary(body) ->
        File.write!(dest, body)

      _ ->
        try_shorter_names(shorter, prefix, dest)
    end
  end
end
