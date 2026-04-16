defmodule Pokedex.DataStoresTest do
  use ExUnit.Case, async: true

  setup_all do
    _ = :sys.get_state(Pokedex.Catalog)
    _ = :sys.get_state(Pokedex.PokemonDetails)
    _ = :sys.get_state(Pokedex.MoveStore)
    _ = :sys.get_state(Pokedex.AbilityStore)
    _ = :sys.get_state(Pokedex.Machines)
    :ok
  end

  describe "Catalog" do
    test "all/0 returns a non-empty list of pokemon" do
      catalog = Pokedex.Catalog.all()
      assert is_list(catalog)
      assert length(catalog) > 0
    end

    test "ready?/0 returns true when loaded" do
      assert Pokedex.Catalog.ready?()
    end

    test "catalog entries have required fields" do
      [first | _] = Pokedex.Catalog.all()
      assert is_integer(first.id)
      assert is_binary(first.name)
      assert is_list(first.types)
      assert is_integer(first.generation)
    end

    test "catalog contains known pokemon" do
      catalog = Pokedex.Catalog.all()
      names = Enum.map(catalog, & &1.name)

      assert "pikachu" in names
      assert "bulbasaur" in names
      assert "charizard" in names
    end

    test "catalog is sorted by ID" do
      ids = Pokedex.Catalog.all() |> Enum.map(& &1.id)
      assert ids == Enum.sort(ids)
    end
  end

  describe "PokemonDetails" do
    test "get/1 returns detail for a valid ID" do
      detail = Pokedex.PokemonDetails.get(25)
      assert detail != nil
      assert detail.name == "pikachu"
    end

    test "get/1 returns nil for an invalid ID" do
      assert Pokedex.PokemonDetails.get(999_999) == nil
    end

    test "detail has stats" do
      detail = Pokedex.PokemonDetails.get(25)
      assert is_list(detail.stats)
      assert length(detail.stats) == 6

      stat_names = Enum.map(detail.stats, & &1.name)
      assert "hp" in stat_names
      assert "attack" in stat_names
      assert "speed" in stat_names
    end

    test "detail has learnsets keyed by version group" do
      detail = Pokedex.PokemonDetails.get(25)
      assert is_map(detail.learnsets)
      assert map_size(detail.learnsets) > 0

      {_vg, learnset} = Enum.at(detail.learnsets, 0)
      assert is_list(learnset.level_up)
      assert is_list(learnset.machine)
    end

    test "level-up moves have name and level" do
      detail = Pokedex.PokemonDetails.get(25)
      {_vg, learnset} = Enum.at(detail.learnsets, 0)
      [first_move | _] = learnset.level_up

      assert is_binary(first_move.name)
      assert is_integer(first_move.level)
    end

    test "detail has abilities" do
      detail = Pokedex.PokemonDetails.get(25)
      assert is_list(detail.abilities)
      assert length(detail.abilities) > 0

      [first | _] = detail.abilities
      assert is_binary(first.name)
      assert is_boolean(first.hidden)
    end

    test "ready?/0 returns true when loaded" do
      assert Pokedex.PokemonDetails.ready?()
    end
  end

  describe "MoveStore" do
    test "get/1 returns move details" do
      move = Pokedex.MoveStore.get("thunderbolt")
      assert move != nil
      assert move.type == "electric"
      assert is_integer(move.power)
      assert is_integer(move.pp)
    end

    test "get/1 returns nil for unknown move" do
      assert Pokedex.MoveStore.get("nonexistent-move-xyz") == nil
    end

    test "get_many/1 returns multiple moves" do
      moves = Pokedex.MoveStore.get_many(["thunderbolt", "flamethrower"])
      assert is_map(moves)
      assert Map.has_key?(moves, "thunderbolt")
      assert Map.has_key?(moves, "flamethrower")
    end

    test "move has category field" do
      move = Pokedex.MoveStore.get("thunderbolt")
      assert move.category in ["physical", "special", "status"]
    end

    test "ready?/0 returns true when loaded" do
      assert Pokedex.MoveStore.ready?()
    end
  end

  describe "AbilityStore" do
    test "get/1 returns ability details" do
      ability = Pokedex.AbilityStore.get("static")
      assert ability != nil
      assert is_binary(ability.effect)
      assert String.length(ability.effect) > 0
    end

    test "get/1 returns nil for unknown ability" do
      assert Pokedex.AbilityStore.get("nonexistent-ability-xyz") == nil
    end

    test "ready?/0 returns true when loaded" do
      assert Pokedex.AbilityStore.ready?()
    end
  end

  describe "Machines" do
    test "version_groups/0 returns a non-empty list" do
      vgs = Pokedex.Machines.version_groups()
      assert is_list(vgs)
      assert length(vgs) > 0
    end

    test "for_version_group/1 returns machines for a valid group" do
      [vg | _] = Pokedex.Machines.version_groups()
      machines = Pokedex.Machines.for_version_group(vg)

      assert is_list(machines)
      assert length(machines) > 0
    end

    test "machine entries have required fields" do
      [vg | _] = Pokedex.Machines.version_groups()
      [first | _] = Pokedex.Machines.for_version_group(vg)

      assert is_binary(first.tm_number)
      assert is_binary(first.move_name)
    end

    test "for_version_group/1 returns empty list for unknown group" do
      assert Pokedex.Machines.for_version_group("nonexistent-group") == []
    end
  end
end
