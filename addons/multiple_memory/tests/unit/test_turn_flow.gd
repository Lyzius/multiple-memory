extends RefCounted

func test_flip_reveals_card_and_emits_event(t) -> void:
	var state := MemoryTestHelpers.start_pairs_game()
	var starter := state.current_player_id()
	var action := FlipCardAction.new(starter, 0)
	var events: Array[MemoryEvent] = MemoryRules.apply(state, action)
	t.expect_eq(state.get_card(0).state, MemoryCard.STATE_REVEALED, "flipping a card must reveal it")
	t.expect_eq(events.size(), 1, "a single flip below group_size must emit exactly one event")
	t.expect_true(events[0] is CardFlippedEvent, "the emitted event must be a CardFlippedEvent")

func test_rejects_flip_from_wrong_player(t) -> void:
	var state := MemoryTestHelpers.start_pairs_game()
	var starter := state.current_player_id()
	var other := 2 if starter == 1 else 1
	var action := FlipCardAction.new(other, 0)
	t.expect_eq(MemoryRules.validate(state, action), "not_your_turn", "a player out of turn must be rejected")

func test_rejects_flip_of_invalid_position(t) -> void:
	var state := MemoryTestHelpers.start_pairs_game()
	var action := FlipCardAction.new(state.current_player_id(), 999)
	t.expect_eq(MemoryRules.validate(state, action), "invalid_position", "an out-of-range position must be rejected")

func test_rejects_flip_of_already_revealed_card(t) -> void:
	var state := MemoryTestHelpers.start_pairs_game()
	var starter := state.current_player_id()
	MemoryRules.apply(state, FlipCardAction.new(starter, 0))
	var action := FlipCardAction.new(starter, 0)
	t.expect_eq(MemoryRules.validate(state, action), "card_already_revealed", "flipping the same card twice in one turn must be rejected")

func test_invalid_action_does_not_mutate_state(t) -> void:
	var state := MemoryTestHelpers.start_pairs_game()
	var starter := state.current_player_id()
	var other := 2 if starter == 1 else 1
	var before: Dictionary = state.to_dict()
	var error := MemoryRules.validate(state, FlipCardAction.new(other, 0))
	t.expect_true(error != "", "the action must be rejected")
	t.expect_eq(state.to_dict(), before, "a rejected action must never change the MemoryGameState")

func test_match_keeps_cards_and_same_player_continues(t) -> void:
	var state := MemoryTestHelpers.start_pairs_game()
	var starter := state.current_player_id()
	var positions := MemoryTestHelpers.positions_of_group(state, "dog")

	MemoryRules.apply(state, FlipCardAction.new(starter, positions[0]))
	var events: Array[MemoryEvent] = MemoryRules.apply(state, FlipCardAction.new(starter, positions[1]))

	var saw_group_completed := false
	var saw_turn_changed := false
	for e in events:
		if e is GroupCompletedEvent:
			saw_group_completed = true
		if e is MemoryTurnChangedEvent:
			saw_turn_changed = true
	t.expect_true(saw_group_completed, "completing a group must emit GroupCompletedEvent")
	t.expect_true(not saw_turn_changed, "a match must not change whose turn it is")
	t.expect_eq(state.current_player_id(), starter, "the same player keeps their turn after a match")
	t.expect_eq(state.get_card(positions[0]).state, MemoryCard.STATE_MATCHED, "matched cards must be marked matched")
	t.expect_eq(state.get_card(positions[1]).state, MemoryCard.STATE_MATCHED, "matched cards must be marked matched")
	t.expect_eq(state.pending_positions.size(), 0, "pending positions must be cleared after resolution")

func test_miss_hides_cards_and_advances_turn(t) -> void:
	var state := MemoryTestHelpers.start_pairs_game()
	var starter := state.current_player_id()
	var dog_positions := MemoryTestHelpers.positions_of_group(state, "dog")
	var cat_positions := MemoryTestHelpers.positions_of_group(state, "cat")

	MemoryRules.apply(state, FlipCardAction.new(starter, dog_positions[0]))
	var events: Array[MemoryEvent] = MemoryRules.apply(state, FlipCardAction.new(starter, cat_positions[0]))

	var saw_hidden_again := false
	for e in events:
		if e is CardsHiddenAgainEvent:
			saw_hidden_again = true
	t.expect_true(saw_hidden_again, "a mismatch must emit CardsHiddenAgainEvent")
	t.expect_eq(state.get_card(dog_positions[0]).state, MemoryCard.STATE_HIDDEN, "a missed card must be hidden again")
	t.expect_eq(state.get_card(cat_positions[0]).state, MemoryCard.STATE_HIDDEN, "a missed card must be hidden again")
	t.expect_true(state.current_player_id() != starter, "a miss must pass the turn to the next player")

func test_three_member_group_partial_match_is_still_a_miss(t) -> void:
	var set := MemoryTestHelpers.animal_set_triples()
	var result: Dictionary = MemoryRules.start_game(set, ["image_1", "image_2", "text_de"], {"mode": "all"}, [1, 2], {1: "Alice", 2: "Bob"}, 7)
	var state: MemoryGameState = result["state"]
	var starter := state.current_player_id()
	var dog_positions := MemoryTestHelpers.positions_of_group(state, "dog")
	var cat_positions := MemoryTestHelpers.positions_of_group(state, "cat")

	MemoryRules.apply(state, FlipCardAction.new(starter, dog_positions[0]))
	MemoryRules.apply(state, FlipCardAction.new(starter, dog_positions[1]))
	var events: Array[MemoryEvent] = MemoryRules.apply(state, FlipCardAction.new(starter, cat_positions[0]))

	var saw_hidden_again := false
	var saw_group_completed := false
	for e in events:
		if e is CardsHiddenAgainEvent:
			saw_hidden_again = true
		if e is GroupCompletedEvent:
			saw_group_completed = true
	t.expect_true(saw_hidden_again, "2 of 3 correct members plus one wrong card must resolve as a miss")
	t.expect_true(not saw_group_completed, "no group was actually completed")
	t.expect_eq(state.get_card(dog_positions[0]).state, MemoryCard.STATE_HIDDEN, "a correctly-matching partial member must still be hidden again")
	t.expect_eq(state.get_card(dog_positions[1]).state, MemoryCard.STATE_HIDDEN, "a correctly-matching partial member must still be hidden again")
	t.expect_eq(state.get_card(cat_positions[0]).state, MemoryCard.STATE_HIDDEN, "")
	t.expect_true(state.current_player_id() != starter, "turn must pass to the next player after the miss")
