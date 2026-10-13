extends RefCounted

func test_single_player_completes_whole_game_and_wins(t) -> void:
	var state := MemoryTestHelpers.start_pairs_game()
	var starter := state.current_player_id()
	var group_ids := ["dog", "cat", "bird", "fish"]
	var finished_event: GameFinishedEvent = null

	for gid in group_ids:
		var positions := MemoryTestHelpers.positions_of_group(state, gid)
		MemoryRules.apply(state, FlipCardAction.new(starter, positions[0]))
		var events: Array[MemoryEvent] = MemoryRules.apply(state, FlipCardAction.new(starter, positions[1]))
		for e in events:
			if e is GameFinishedEvent:
				finished_event = e

	t.expect_eq(state.phase, MemoryGameState.Phase.FINISHED, "the game must finish once every group is matched")
	t.expect_true(finished_event != null, "GameFinishedEvent must be emitted when the last group completes")
	t.expect_eq(state.get_player(starter).score, 4, "the player must have scored every one of the 4 groups")
	t.expect_eq(finished_event.winner_ids, [starter], "the sole scorer must be the sole winner")

func test_tie_produces_multiple_winners(t) -> void:
	var state := MemoryTestHelpers.start_pairs_game(5)
	var player_a := state.current_player_id()
	var player_b := 2 if player_a == 1 else 1

	var dog := MemoryTestHelpers.positions_of_group(state, "dog")
	var cat := MemoryTestHelpers.positions_of_group(state, "cat")
	var bird := MemoryTestHelpers.positions_of_group(state, "bird")
	var fish := MemoryTestHelpers.positions_of_group(state, "fish")

	MemoryRules.apply(state, FlipCardAction.new(player_a, dog[0]))
	MemoryRules.apply(state, FlipCardAction.new(player_a, dog[1]))  # A matches dog, continues

	MemoryRules.apply(state, FlipCardAction.new(player_a, cat[0]))
	MemoryRules.apply(state, FlipCardAction.new(player_a, cat[1]))  # A matches cat, continues

	MemoryRules.apply(state, FlipCardAction.new(player_a, bird[0]))
	MemoryRules.apply(state, FlipCardAction.new(player_a, fish[0]))  # A deliberately mismatches, turn passes

	t.expect_eq(state.current_player_id(), player_b, "turn must have passed to player B")

	MemoryRules.apply(state, FlipCardAction.new(player_b, bird[0]))
	MemoryRules.apply(state, FlipCardAction.new(player_b, bird[1]))  # B matches bird, continues

	var events: Array[MemoryEvent] = []
	events.append_array(MemoryRules.apply(state, FlipCardAction.new(player_b, fish[0])))
	events.append_array(MemoryRules.apply(state, FlipCardAction.new(player_b, fish[1])))  # B matches fish -> game finished

	var finished_event: GameFinishedEvent = null
	for e in events:
		if e is GameFinishedEvent:
			finished_event = e

	t.expect_true(finished_event != null, "the game must finish once the last group is matched")
	t.expect_eq(state.get_player(player_a).score, 2, "player A must have found exactly 2 groups")
	t.expect_eq(state.get_player(player_b).score, 2, "player B must have found exactly 2 groups")
	t.expect_eq(finished_event.winner_ids.size(), 2, "a tie must produce two winners")
	t.expect_true(player_a in finished_event.winner_ids and player_b in finished_event.winner_ids, "both tied players must be listed as winners")

func test_card_state_is_always_one_of_the_three_valid_values(t) -> void:
	var state := MemoryTestHelpers.start_pairs_game()
	for c in state.cards:
		t.expect_true(c.state == MemoryCard.STATE_HIDDEN or c.state == MemoryCard.STATE_REVEALED or c.state == MemoryCard.STATE_MATCHED, "card state must be one of the three defined states")
