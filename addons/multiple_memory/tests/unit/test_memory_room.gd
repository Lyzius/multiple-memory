## MultipleMemoryRoom - what Multiple Memory itself adds to GameRoom (the
## lifecycle around it is tested with the frame). No sockets involved.
extends RefCounted

func _room(catalog_sets: Array[ContentSet] = [MemoryTestHelpers.animal_set_pairs()]) -> MultipleMemoryRoom:
	var room := MultipleMemoryRoom.new("ABCDE", 1, ContentCatalog.new(catalog_sets))
	room.add_player(1, "Alice", 0)
	return room

## A host's own set as it would come over the wire - texts only, so it is
## valid without any pictures.
func _own_set() -> ContentSet:
	var roles: Array[ContentRole] = [
		ContentRole.new("de", ContentRole.TYPE_TEXT, "Deutsch"),
		ContentRole.new("en", ContentRole.TYPE_TEXT, "Englisch"),
	]
	var groups: Array[ContentGroup] = [
		ContentGroup.new("dog", "Hund", {"de": "Hund", "en": "dog"}),
		ContentGroup.new("cat", "Katze", {"de": "Katze", "en": "cat"}),
	]
	return ContentSet.new("words", "Wörter", roles, groups)

func _config(set_id: String, role_ids: Array, selection: Dictionary = {"mode": "all"}) -> Dictionary:
	return {"content_set_id": set_id, "active_role_ids": role_ids, "group_selection": selection}

func test_configure_rejects_non_host(t) -> void:
	var room := _room()
	room.add_player(2, "Bob", 1)
	t.expect_eq(room.configure(2, _config("animals_pairs", ["image_1", "text_de"])), "not_host", "only the host may configure the match")

func test_configure_rejects_unknown_content_set(t) -> void:
	var room := _room()
	t.expect_eq(room.configure(1, _config("does_not_exist", ["image_1"])), "unknown_content_set", "configuring an unknown set must be rejected")

func test_configure_updates_what_the_waiting_room_shows(t) -> void:
	var room := _room()
	t.expect_eq(room.configure(1, _config("animals_pairs", ["image_1"], {"mode": "random_count", "count": 2})), "", "a valid host configuration must be accepted")
	var info := room.lobby_info()
	var config: Dictionary = info["config"]
	t.expect_eq(config["content_set_id"], "animals_pairs", "")
	t.expect_eq(config["active_role_ids"], ["image_1"], "")
	t.expect_eq(config["group_selection"], {"mode": "random_count", "count": 2}, "")
	t.expect_eq(info["available_sets"].size(), 1, "the catalog is offered to pick from")
	t.expect_eq(info["available_sets"][0]["group_count"], 4, "with how many groups each set has")

func test_start_uses_the_default_config_and_builds_a_game_state(t) -> void:
	var room := _room()
	room.add_player(2, "Bob", 1)
	var result := room.start(1, 42)
	t.expect_true(result.has("events"), "starting with the default (first set, all roles/groups) config must succeed")
	t.expect_true(room.game_state != null, "the room must keep the started MemoryGameState")
	t.expect_eq(room.game_state.cards.size(), 8, "4 pairs make 8 cards")

func test_flips_go_through_the_rules(t) -> void:
	var room := _room()
	room.add_player(2, "Bob", 1)
	room.start(1, 1)
	var current := room.current_player_id()
	var other: int = 2 if current == 1 else 1
	t.expect_eq(room.apply_action(other, {"position": 0}).get("error"), "not_your_turn", "the rules validate the turn")
	t.expect_eq(room.apply_action(current, {"position": "x"}).get("error"), "invalid_position", "a position must be a number")
	var result := room.apply_action(current, {"position": 0})
	t.expect_true(result.has("events"), "a legal flip is applied")
	t.expect_eq(room.game_state.cards[0].state, MemoryCard.STATE_REVEALED, "and turns the card over")

func test_hidden_cards_travel_without_their_content(t) -> void:
	var room := _room()
	room.add_player(2, "Bob", 1)
	room.start(1, 1)
	room.apply_action(room.current_player_id(), {"position": 0})
	var cards: Array = room.state_for(1)["cards"]
	t.expect_true(cards[0].has("content_ref"), "a face-up card shows its content")
	t.expect_true(not cards[1].has("content_ref") and not cards[1].has("group_id"), "a face-down card must not give anything away")

func test_skipping_an_absent_players_turn(t) -> void:
	var room := _room()
	room.add_player(2, "Bob", 1)
	room.start(1, 1)
	var current := room.current_player_id()
	room.apply_action(current, {"position": 0})
	var result := room.act_for_absent(current, false)
	t.expect_true(not result.has("error"), "a turn can be skipped")
	t.expect_true(room.current_player_id() != current, "the turn passes on")
	t.expect_eq(room.game_state.cards[0].state, MemoryCard.STATE_HIDDEN, "a card turned over in the skipped turn goes face down again")
	t.expect_true(room.game_state.pending_positions.is_empty(), "and the turn is clean for the next player")
	var hidden_again := false
	for event in result["events"]:
		if event is CardsHiddenAgainEvent:
			hidden_again = true
	t.expect_true(hidden_again, "the screens are told the card went face down")

func test_another_game_resets_scores_with_a_fresh_shuffle(t) -> void:
	var room := _room()
	room.add_player(2, "Bob", 1)
	room.start(1, 1)
	room.game_state.players[0].score = 3
	# As if the last group had just been found.
	room.game_state.phase = MemoryGameState.Phase.FINISHED
	room._check_finished()
	t.expect_eq(room.phase, GameRoom.Phase.FINISHED, "the room notices the Partie is over")
	room.advance(2)
	t.expect_eq(room.game_state.players[0].score, 0, "another Partie starts everyone at 0")
	t.expect_eq(room.game_state.phase, MemoryGameState.Phase.PLAYING, "and is running")

func test_ending_the_game_clears_it_and_keeps_the_players(t) -> void:
	var room := _room()
	room.add_player(2, "Bob", 1)
	room.start(1, 1)
	room.end_game()
	t.expect_eq(room.game_state, null, "the dropped game's state must be cleared")
	t.expect_eq(room.player_order, [1, 2] as Array[int], "everyone stays in the room")

func test_a_host_can_bring_a_set_of_their_own_for_this_room_only(t) -> void:
	var catalog_sets: Array[ContentSet] = [MemoryTestHelpers.animal_set_pairs()]
	var room := _room(catalog_sets)
	room.add_player(2, "Bob", 1)
	var own_set := _own_set()
	var config := _config("", ["de", "en"])
	config["content_set"] = own_set.to_dict()
	t.expect_eq(room.configure(1, config), "", "a host-supplied set must be accepted without being in the catalog")
	t.expect_eq(room.lobby_info()["config"]["content_set_id"], own_set.id, "")
	t.expect_eq(room.lobby_info()["config"]["content_set_name"], own_set.name, "guests must be able to see the set's name")
	t.expect_eq(catalog_sets.size(), 1, "a host-supplied set must not join the shared catalog")
	t.expect_true(room.start(1, 1).has("events"), "the room must start with the host-supplied set")

func test_a_hosts_own_set_must_be_valid(t) -> void:
	var room := _room()
	var config := _config("", ["a"])
	config["content_set"] = {"id": "Not Valid!", "name": "X", "roles": [], "groups": []}
	t.expect_true(room.configure(1, config) != "", "a malformed set is refused")

func test_picking_a_catalog_set_again_drops_the_hosts_own_set(t) -> void:
	var room := _room()
	var own := _config("", ["de", "en"])
	own["content_set"] = _own_set().to_dict()
	t.expect_eq(room.configure(1, own), "", "the host's own set is taken")
	room.configure(1, _config("animals_pairs", ["image_1", "text_de"]))
	t.expect_eq(room.lobby_info()["config"]["content_set_id"], "animals_pairs", "")
	t.expect_eq(room.configure(1, _config("words", ["de", "en"])), "unknown_content_set", "the dropped set must no longer be selectable by id")

func test_the_sets_pictures_come_with_the_start(t) -> void:
	var room := _room()
	room.add_player(2, "Bob", 1)
	room.start(1, 1)
	t.expect_true(room.start_info().has("images"), "the set's pictures go out with a game's start")

func test_ranking_is_most_groups_first(t) -> void:
	var room := _room()
	room.add_player(2, "Bob", 1)
	room.start(1, 1)
	room.game_state.players[0].score = 1
	room.game_state.players[1].score = 3
	var game := MultipleMemoryGame.new()
	var ranking: Array = game.ranking(room.game_state)
	t.expect_eq(ranking[0]["score"], 3, "most groups win")
	t.expect_eq(game.score_text(1), "1 Gruppe", "")
	t.expect_eq(game.score_text(2), "2 Gruppen", "")

func test_a_name_role_is_not_offered_and_not_dealt(t) -> void:
	var room := _room([MemoryTestHelpers.named_groups_set()])
	room.add_player(2, "Bob", 1)
	var set_meta: Dictionary = room.lobby_info()["available_sets"][0]
	t.expect_eq(set_meta["roles"].size(), 2, "only the card roles must be listed")
	t.expect_eq(set_meta["groups"][0]["name"], "Hund", "groups must be listed by their names")
	t.expect_eq(room.lobby_info()["config"]["active_role_ids"], ["image_1", "text_2"], "the name role must not be active by default")
	t.expect_true(room.start(1, 1).has("events"), "the room must start without the name role")
	t.expect_eq(room.game_state.cards.size(), 4, "two groups of two cards each")
