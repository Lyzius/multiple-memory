## Server-side tests without sockets - HolidayMemoryRoom wraps Rules.start_game()/
## validate()/apply() directly, no GameServer/WebSocket involved.
extends RefCounted

## HolidayMemoryRoom's constructor does not add the host as a player - only
## HolidayMemoryRoomManager.create_room() does that, via its own explicit add_player()
## call. Tests that build a HolidayMemoryRoom directly must do the same.
func _room() -> HolidayMemoryRoom:
	var room := HolidayMemoryRoom.new("ABCDE", 1, [TestHelpers.animal_set_pairs()])
	room.add_player(1, "Alice", 0)
	return room

func test_add_player_rejects_once_started(t) -> void:
	var room := _room()
	room.add_player(2, "Bob", 1)
	room.start(1, 1)
	var error := room.add_player(3, "Carol", 4)
	t.expect_eq(error, "room_already_started", "joining after start must be rejected")

func test_add_player_rejects_duplicate_peer(t) -> void:
	var room := _room()
	room.add_player(2, "Bob", 1)
	var error := room.add_player(2, "Bob again", 3)
	t.expect_eq(error, "already_in_room", "the same peer joining twice must be rejected")

func test_configure_rejects_non_host(t) -> void:
	var room := _room()
	room.add_player(2, "Bob", 1)
	var error := room.configure(2, "animals_pairs", ["image_1", "text_de"], {"mode": "all"})
	t.expect_eq(error, "not_host", "only the host may configure the match")

func test_configure_rejects_unknown_content_set(t) -> void:
	var room := _room()
	var error := room.configure(1, "does_not_exist", ["image_1"], {"mode": "all"})
	t.expect_eq(error, "unknown_content_set", "configuring an unknown set must be rejected")

func test_configure_updates_pending_config(t) -> void:
	var room := _room()
	var error := room.configure(1, "animals_pairs", ["image_1"], {"mode": "random_count", "count": 2})
	t.expect_eq(error, "", "a valid host configuration must be accepted")
	var config := room.lobby_config()
	t.expect_eq(config["content_set_id"], "animals_pairs", "")
	t.expect_eq(config["active_role_ids"], ["image_1"], "")
	t.expect_eq(config["group_selection"], {"mode": "random_count", "count": 2}, "")

func test_start_rejects_non_host(t) -> void:
	var room := _room()
	room.add_player(2, "Bob", 1)
	var result := room.start(2, 1)
	t.expect_eq(result.get("error"), "not_host", "only the host may start the game")

func test_start_uses_the_default_config_and_builds_a_game_state(t) -> void:
	var room := _room()
	room.add_player(2, "Bob", 1)
	var result := room.start(1, 42)
	t.expect_true(result.has("state"), "starting with the default (first set, all roles/groups) config must succeed")
	t.expect_true(room.started, "the room must be marked started")
	t.expect_eq(room.game_state, result["state"], "the room must keep the started GameState")

func test_try_flip_card_before_start_is_rejected(t) -> void:
	var room := _room()
	room.add_player(2, "Bob", 1)
	var result := room.try_flip_card(1, 0)
	t.expect_eq(result.get("error"), "game_not_playing", "flipping before the game started must be rejected")

func test_try_flip_card_wraps_rules_validate_and_apply(t) -> void:
	var room := _room()
	room.add_player(2, "Bob", 1)
	room.start(1, 1)
	var starter: int = room.game_state.current_player_id()
	var other: int = 2 if starter == 1 else 1

	var wrong_player_result := room.try_flip_card(other, 0)
	t.expect_eq(wrong_player_result.get("error"), "not_your_turn", "HolidayMemoryRoom must surface Rules.validate()'s rejection reason")

	var ok_result := room.try_flip_card(starter, 0)
	t.expect_true(ok_result.has("events"), "a legal flip must succeed and return events")

func test_play_again_resets_scores_with_a_fresh_shuffle(t) -> void:
	var room := _room()
	room.add_player(2, "Bob", 1)
	room.start(1, 1)
	var starter: int = room.game_state.current_player_id()
	room.try_flip_card(starter, 0)  # leave some non-trivial state behind

	var result := room.play_again(1, 2)
	t.expect_true(result.has("state"), "play_again must successfully restart the game")
	for p in room.game_state.players:
		t.expect_eq(p.score, 0, "every player's score must reset to 0 for the new Partie")
	t.expect_eq(room.game_state.pending_positions.size(), 0, "a fresh game must have no pending flips")

func test_return_to_lobby_resets_started_flag_and_keeps_players(t) -> void:
	var room := _room()
	room.add_player(2, "Bob", 1)
	room.start(1, 1)
	var error := room.return_to_lobby(1)
	t.expect_eq(error, "", "the host must be able to return the room to the lobby")
	t.expect_true(not room.started, "the room must no longer be marked started")
	t.expect_eq(room.game_state, null, "the finished game's state must be cleared")
	t.expect_eq(room.player_order, [1, 2], "returning to the lobby must keep every player")
