extends RefCounted

func test_game_state_round_trip(t) -> void:
	var state := MemoryTestHelpers.start_pairs_game()
	var starter := state.current_player_id()
	MemoryRules.apply(state, FlipCardAction.new(starter, 0))  # leaves one card revealed and pending
	var data := state.to_dict()
	var restored := MemoryGameState.from_dict(data)
	t.expect_eq(restored.to_dict(), data, "a MemoryGameState must round-trip through to_dict/from_dict unchanged")

func test_card_round_trip(t) -> void:
	var card := MemoryCard.new(3, ContentRole.TYPE_IMAGE, "res://dog.png", "dog")
	card.state = MemoryCard.STATE_MATCHED
	var restored := MemoryCard.from_dict(card.to_dict())
	t.expect_eq(restored.to_dict(), card.to_dict(), "a MemoryCard must round-trip through to_dict/from_dict unchanged")

func test_player_state_round_trip(t) -> void:
	var player := MemoryPlayerState.new(1, "Alice")
	player.score = 3
	player.found_group_ids = ["dog", "cat"]
	var restored := MemoryPlayerState.from_dict(player.to_dict())
	t.expect_eq(restored.to_dict(), player.to_dict(), "a MemoryPlayerState must round-trip through to_dict/from_dict unchanged")

func test_content_set_round_trip(t) -> void:
	var set := MemoryTestHelpers.animal_set_pairs()
	var restored := ContentSet.from_dict(set.to_dict())
	t.expect_eq(restored.to_dict(), set.to_dict(), "a ContentSet must round-trip through to_dict/from_dict unchanged")
