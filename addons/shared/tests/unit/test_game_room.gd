## GameRoom's lifecycle - who plays, votes, going back to the waiting room
## on one's own - with the tiny FrameTestRoom game, no sockets involved.
extends RefCounted

func _room(players: int = 2) -> FrameTestRoom:
	var room := FrameTestRoom.new("ABCDE", 1)
	for pid in range(1, players + 1):
		room.add_player(pid, "P%d" % pid)
	return room

## Plays the running round to its end.
func _finish(room: FrameTestRoom) -> void:
	while room.phase == GameRoom.Phase.PLAYING:
		room.apply_action(room.current_player_id(), {"add": 1})

func test_start_needs_host_and_enough_players(t) -> void:
	var room := _room(1)
	t.expect_eq(room.start(1, 1).get("error"), "not_enough_players", "one player is too few")
	room.add_player(2, "P2")
	t.expect_eq(room.start(2, 1).get("error"), "not_host", "only the host starts")
	t.expect_true(not room.start(1, 1).has("error"), "the host starts with enough players")
	t.expect_eq(room.phase, GameRoom.Phase.PLAYING, "a game runs")
	t.expect_eq(room.participants, [1, 2] as Array[int], "everyone in the room plays")
	t.expect_eq(room.start(1, 1).get("error"), "game_already_started", "no second start while one runs")
	t.expect_eq(room.add_player(3, "Late"), "room_already_started", "nobody joins a running game")

func test_configure_is_host_only_and_not_while_playing(t) -> void:
	var room := _room()
	t.expect_eq(room.configure(2, {"target": 5}), "not_host", "a guest can't configure")
	t.expect_eq(room.configure(1, {"target": 5}), "", "the host can")
	t.expect_eq(room.lobby_info()["target"], 5, "the waiting room shows the setting")
	t.expect_eq(room.configure(1, {"target": 0}), "invalid_target", "the game refuses what it can't use")
	room.start(1, 1)
	t.expect_eq(room.configure(1, {"target": 9}), "game_already_started", "not while a game runs")
	t.expect_eq(room.lobby_info()["game_running"], true, "the waiting room knows a game runs")

func test_moves_only_from_participants(t) -> void:
	var room := _room()
	room.start(1, 1)
	var other: int = 2 if room.current_player_id() == 1 else 1
	t.expect_eq(room.apply_action(other, {}).get("error"), "not_your_turn", "the game validates turns")
	t.expect_eq(room.apply_action(99, {}).get("error"), "not_in_game", "a stranger can't move")

func test_finish_then_everyone_votes_for_another_game(t) -> void:
	var room := _room(3)
	room.start(1, 1)
	_finish(room)
	t.expect_eq(room.phase, GameRoom.Phase.FINISHED, "the result is up")
	t.expect_true(not room.started, "joining is possible again at the result")
	room.vote_advance(1)
	room.vote_advance(1)
	t.expect_eq(room.advance_vote_count(), 1, "a double vote counts once")
	room.vote_advance(2)
	t.expect_true(not room.all_voted_advance(), "two of three isn't everyone")
	room.vote_advance(3)
	t.expect_true(room.all_voted_advance(), "everyone voted")
	t.expect_true(not room.advance(1).has("error"), "the next game starts")
	t.expect_eq(room.phase, GameRoom.Phase.PLAYING, "and runs")
	t.expect_eq(room.advance_vote_count(), 0, "with fresh votes")

func test_leaving_the_result_shrinks_the_next_game(t) -> void:
	var room := _room(3)
	room.start(1, 1)
	_finish(room)
	room.vote_advance(1)
	room.vote_advance(2)
	t.expect_eq(room.leave_to_lobby(3), "", "a player goes back to the waiting room")
	t.expect_eq(room.participants, [1, 2] as Array[int], "without them")
	t.expect_true(room.player_order.has(3), "they are still in the room")
	t.expect_true(room.all_voted_advance(), "the two left have voted")
	room.advance(1)
	t.expect_eq(room.participants, [1, 2] as Array[int], "the next game is theirs")
	t.expect_true(not room.is_in_game(3), "the one who left waits")

func test_too_few_left_for_another_game(t) -> void:
	var room := _room(2)
	room.start(1, 1)
	_finish(room)
	room.leave_to_lobby(2)
	t.expect_true(not room.can_advance(), "one player is too few for another game")
	t.expect_eq(room.vote_advance(1), "not_enough_players", "so the vote is refused")
	t.expect_true(not room.all_voted_advance(), "and never completes")
	room.leave_to_lobby(1)
	t.expect_eq(room.phase, GameRoom.Phase.LOBBY, "with everyone gone from the result, the room is back in the waiting room")

func test_no_leaving_a_running_game_this_way(t) -> void:
	var room := _room()
	room.start(1, 1)
	t.expect_eq(room.leave_to_lobby(1), "game_running", "mid-game it's \"Beenden\", not \"Zurück zur Lobby\"")

func test_host_start_pulls_in_whoever_is_at_the_result(t) -> void:
	var room := _room(3)
	room.start(1, 1)
	_finish(room)
	room.leave_to_lobby(1)
	room.add_player(4, "Newcomer")
	t.expect_true(not room.start(1, 1).has("error"), "the host starts from the waiting room")
	t.expect_eq(room.participants, [1, 2, 3, 4] as Array[int], "everyone in the room plays, those at the result too")

func test_rounds_of_a_match(t) -> void:
	var room := _room()
	room.configure(1, {"rounds": 2})
	room.start(1, 1)
	_finish(room)
	t.expect_true(room.match_running(), "between rounds the match still runs")
	room.advance(1)
	t.expect_eq(room.round_number, 2, "advancing is the next round")
	_finish(room)
	t.expect_true(not room.match_running(), "after the last round it doesn't")
	room.advance(1)
	t.expect_eq(room.round_number, 1, "and advancing is a new match")

func test_absent_players_do_not_vote(t) -> void:
	var room := _room(3)
	room.start(1, 1)
	room.mark_disconnected(3)
	t.expect_eq(room.voters(), [1, 2] as Array[int], "an absent player is no voter")
	room.vote_end(1)
	t.expect_true(not room.all_voted_end(), "one of two")
	room.vote_end(2)
	t.expect_true(room.all_voted_end(), "the absent one doesn't hold the others up")
	room.end_game()
	t.expect_eq(room.phase, GameRoom.Phase.LOBBY, "ending puts the room back in the waiting room")
	t.expect_true(room.participants.is_empty(), "with nobody in a game")
	t.expect_true(room.disconnected_peers.is_empty(), "and no one waited for any more")

func test_acting_for_an_absent_player(t) -> void:
	var room := _room()
	room.start(1, 1)
	var current := room.current_player_id()
	room.mark_disconnected(current)
	room.act_for_absent(current, false)
	t.expect_true(room.current_player_id() != current, "skipping passes the turn on")
	t.expect_eq(room.total, 0, "without a move")
	t.expect_true(room.afk_players.has(current), "and remembers the server had to act")
	room.mark_reconnected(current)
	t.expect_true(not room.afk_players.has(current), "a reconnect is a clean slate")
	var next := room.current_player_id()
	room.act_for_absent(next, true)
	t.expect_eq(room.total, 1, "auto-play makes a move")

func test_update_info_says_who_decides(t) -> void:
	var room := _room(3)
	room.start(1, 1)
	room.mark_disconnected(2)
	var info := room.update_info()
	t.expect_eq(info["voters"], 2, "voters counts who is there")
	t.expect_eq(info["can_advance"], true, "three participants are enough")
	t.expect_eq(info["round_number"], 1, "the game's own data comes along")
