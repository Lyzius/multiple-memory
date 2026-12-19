extends RefCounted

func test_rejects_too_few_players(t) -> void:
	var set := MemoryTestHelpers.animal_set_pairs()
	var result: Dictionary = MemoryRules.start_game(set, ["image_1", "text_de"], {"mode": "all"}, [1], {1: "Alice"}, 1)
	t.expect_eq(result.get("error"), "invalid_player_count", "a single player must be rejected")

func test_rejects_too_many_players(t) -> void:
	var set := MemoryTestHelpers.animal_set_pairs()
	var player_ids: Array = [1, 2, 3, 4, 5, 6, 7]
	var result: Dictionary = MemoryRules.start_game(set, ["image_1", "text_de"], {"mode": "all"}, player_ids, {}, 1)
	t.expect_eq(result.get("error"), "invalid_player_count", "more than MAX_PLAYERS must be rejected")

func test_rejects_group_size_too_small(t) -> void:
	var set := MemoryTestHelpers.animal_set_pairs()
	var result: Dictionary = MemoryRules.start_game(set, ["image_1"], {"mode": "all"}, [1, 2], {}, 1)
	t.expect_eq(result.get("error"), "group_size_too_small", "a single active role cannot form a group")

func test_a_group_may_consist_of_pictures_only(t) -> void:
	var set := MemoryTestHelpers.image_only_set()
	var result: Dictionary = MemoryRules.start_game(set, ["image_1", "image_2"], {"mode": "all"}, [1, 2], {1: "Alice", 2: "Bob"}, 1)
	t.expect_true(result.has("state"), "a set without any text role must be playable")
	t.expect_eq(result["state"].cards.size(), 2, "one group of two pictures makes two cards")

func test_rejects_unknown_role(t) -> void:
	var set := MemoryTestHelpers.animal_set_pairs()
	var result: Dictionary = MemoryRules.start_game(set, ["image_1", "does_not_exist"], {"mode": "all"}, [1, 2], {}, 1)
	t.expect_eq(result.get("error"), "unknown_role", "an unknown role id must be rejected")

func test_all_mode_uses_every_group_and_derives_group_size(t) -> void:
	var set := MemoryTestHelpers.animal_set_pairs()
	var result: Dictionary = MemoryRules.start_game(set, ["image_1", "text_de"], {"mode": "all"}, [1, 2], {1: "Alice", 2: "Bob"}, 1)
	var state: MemoryGameState = result["state"]
	t.expect_eq(state.group_size, 2, "group_size must equal the number of active roles")
	t.expect_eq(state.cards.size(), set.groups.size() * 2, "card count must be groups * group_size")

func test_all_cards_start_hidden(t) -> void:
	var state: MemoryGameState = MemoryTestHelpers.start_pairs_game()
	for c in state.cards:
		t.expect_eq(c.state, MemoryCard.STATE_HIDDEN, "every dealt card must start hidden")

func test_random_count_mode_selects_requested_number_of_groups(t) -> void:
	var set := MemoryTestHelpers.animal_set_pairs()
	var result: Dictionary = MemoryRules.start_game(set, ["image_1", "text_de"], {"mode": "random_count", "count": 2}, [1, 2], {}, 1)
	var state: MemoryGameState = result["state"]
	t.expect_eq(state.cards.size(), 2 * 2, "random_count must draw exactly the requested number of groups")

func test_random_count_mode_rejects_count_above_available_groups(t) -> void:
	var set := MemoryTestHelpers.animal_set_pairs()
	var result: Dictionary = MemoryRules.start_game(set, ["image_1", "text_de"], {"mode": "random_count", "count": 99}, [1, 2], {}, 1)
	t.expect_eq(result.get("error"), "invalid_group_count", "requesting more groups than the set has must be rejected")

func test_manual_mode_selects_exact_groups(t) -> void:
	var set := MemoryTestHelpers.animal_set_pairs()
	var result: Dictionary = MemoryRules.start_game(set, ["image_1", "text_de"], {"mode": "manual", "group_ids": ["dog", "cat"]}, [1, 2], {}, 1)
	var state: MemoryGameState = result["state"]
	var group_ids := {}
	for c in state.cards:
		group_ids[c.group_id] = true
	t.expect_eq(group_ids.keys().size(), 2, "manual selection must only include the requested groups")
	t.expect_true(group_ids.has("dog") and group_ids.has("cat"), "manual selection must include every requested group")

func test_manual_mode_rejects_unknown_group(t) -> void:
	var set := MemoryTestHelpers.animal_set_pairs()
	var result: Dictionary = MemoryRules.start_game(set, ["image_1", "text_de"], {"mode": "manual", "group_ids": ["does_not_exist"]}, [1, 2], {}, 1)
	t.expect_eq(result.get("error"), "unknown_group", "an unknown group id must be rejected")

func test_manual_mode_rejects_empty_selection(t) -> void:
	var set := MemoryTestHelpers.animal_set_pairs()
	var result: Dictionary = MemoryRules.start_game(set, ["image_1", "text_de"], {"mode": "manual", "group_ids": []}, [1, 2], {}, 1)
	t.expect_eq(result.get("error"), "invalid_group_selection", "an empty manual selection must be rejected")

func test_group_size_three_with_mixed_roles(t) -> void:
	var set := MemoryTestHelpers.animal_set_triples()
	var result: Dictionary = MemoryRules.start_game(set, ["image_1", "image_2", "text_de"], {"mode": "all"}, [1, 2], {}, 1)
	var state: MemoryGameState = result["state"]
	t.expect_eq(state.group_size, 3, "three active roles must produce group_size 3")
	t.expect_eq(state.cards.size(), set.groups.size() * 3, "card count must be groups * group_size")

func test_same_seed_produces_identical_deal(t) -> void:
	var set := MemoryTestHelpers.animal_set_pairs()
	var names := {1: "Alice", 2: "Bob"}
	var r1: Dictionary = MemoryRules.start_game(set, ["image_1", "text_de"], {"mode": "all"}, [1, 2], names, 42)
	var r2: Dictionary = MemoryRules.start_game(set, ["image_1", "text_de"], {"mode": "all"}, [1, 2], names, 42)
	var s1: MemoryGameState = r1["state"]
	var s2: MemoryGameState = r2["state"]
	t.expect_eq(s1.to_dict(), s2.to_dict(), "the same seed must always produce the identical deal and starting player")

func test_a_name_role_is_no_card(t) -> void:
	var set := MemoryTestHelpers.named_groups_set()
	t.expect_eq(set.card_role_ids(), ["image_1", "text_2"], "the name role must not be one of the card roles")
	t.expect_eq(set.playable_groups().size(), 2, "a group without a name must still be playable")
	var result: Dictionary = MemoryRules.start_game(set, set.card_role_ids(), {"mode": "all"}, [1, 2], {1: "Alice", 2: "Bob"}, 1)
	var state: MemoryGameState = result["state"]
	t.expect_eq(state.group_size, 2, "only the card roles count towards the group size")
	t.expect_eq(state.cards.size(), 4, "two groups of two cards each")
	for card in state.cards:
		t.expect_true(card.content_ref != "Hund", "the group's name must never be dealt as a card")

func test_rejects_the_name_role_as_a_card(t) -> void:
	var set := MemoryTestHelpers.named_groups_set()
	var result: Dictionary = MemoryRules.start_game(set, ["text_1", "image_1", "text_2"], {"mode": "all"}, [1, 2], {}, 1)
	t.expect_eq(result.get("error"), "name_role_is_not_a_card", "the name role must not be played as a card")
