## GameServer without sockets: the message handlers called directly (a
## send() to a peer without a socket simply goes nowhere), and the absent-
## player clock faked rather than waited out.
extends RefCounted

func _server(afk_mode: GameServer.Afk = GameServer.Afk.NONE) -> GameServer:
	return GameServer.new(GameRoomManager.new(func(room_id: String, host: int) -> GameRoom:
		return FrameTestRoom.new(room_id, host)
	), afk_mode)

func _room_with(server: GameServer, players: int) -> FrameTestRoom:
	var room: FrameTestRoom = server.room_manager.create_room(1, "P1")
	for pid in range(2, players + 1):
		server.room_manager.join_room(room.id, pid, "P%d" % pid)
	return room

func _finish(server: GameServer, room: FrameTestRoom) -> void:
	while room.phase == GameRoom.Phase.PLAYING:
		server._handle_action(room.current_player_id(), {"action": {"add": 1}})

func test_a_full_game_through_the_handlers(t) -> void:
	var server := _server()
	var room := _room_with(server, 2)
	server._handle_configure(1, {"config": {"target": 2}})
	server._handle_start_game(1)
	t.expect_eq(room.phase, GameRoom.Phase.PLAYING, "start_game starts")
	_finish(server, room)
	t.expect_eq(room.phase, GameRoom.Phase.FINISHED, "moves reach the game")
	server._handle_advance(1)
	t.expect_eq(room.phase, GameRoom.Phase.FINISHED, "one vote isn't enough")
	server._handle_advance(2)
	t.expect_eq(room.phase, GameRoom.Phase.PLAYING, "the last vote starts the next game")

func test_last_remaining_vote_after_someone_left(t) -> void:
	var server := _server()
	var room := _room_with(server, 3)
	server._handle_start_game(1)
	_finish(server, room)
	server._handle_advance(1)
	server._handle_advance(2)
	server._handle_return_to_lobby(3)
	t.expect_eq(room.phase, GameRoom.Phase.PLAYING, "once the third left, the two votes there are all it takes")
	t.expect_eq(room.participants, [1, 2] as Array[int], "and the third waits in the waiting room")

func test_end_game_vote(t) -> void:
	var server := _server()
	var room := _room_with(server, 2)
	server._handle_start_game(1)
	server._handle_end_game(1)
	t.expect_eq(room.phase, GameRoom.Phase.PLAYING, "one vote isn't enough")
	server._handle_end_game(2)
	t.expect_eq(room.phase, GameRoom.Phase.LOBBY, "everyone agreed - back to the waiting room")

func test_disconnect_mid_game_keeps_the_seat(t) -> void:
	var server := _server()
	var room := _room_with(server, 2)
	server._handle_start_game(1)
	server._on_peer_disconnected(2)
	t.expect_true(room.player_order.has(2), "the seat stays")
	t.expect_true(room.disconnected_peers.has(2), "marked as away")

func test_disconnect_at_the_final_result_is_leaving(t) -> void:
	var server := _server()
	var room := _room_with(server, 3)
	server._handle_start_game(1)
	_finish(server, room)
	server._on_peer_disconnected(3)
	t.expect_true(not room.player_order.has(3), "nothing to come back to - the player is gone")
	t.expect_eq(room.participants, [1, 2] as Array[int], "and out of the next game")

func test_absent_player_is_skipped_after_the_grace_period(t) -> void:
	var server := _server(GameServer.Afk.SKIP_TURN)
	var room := _room_with(server, 2)
	server._handle_start_game(1)
	var current := room.current_player_id()
	server._on_peer_disconnected(current)

	server._turn_timers[room.id] = {"player_id": current, "started_ms": Time.get_ticks_msec()}
	server._process_absent_turns()
	t.expect_eq(room.current_player_id(), current, "not before the grace period is over")

	server._turn_timers[room.id] = {"player_id": current, "started_ms": Time.get_ticks_msec() - server.afk_initial_ms - 1000}
	server._process_absent_turns()
	t.expect_true(room.current_player_id() != current, "then the turn passes on")
	t.expect_eq(room.total, 0, "without a move")
	t.expect_true(room.afk_players.has(current), "and the shorter grace period applies from now on")

func test_absent_player_gets_a_move_with_auto_play(t) -> void:
	var server := _server(GameServer.Afk.AUTO_PLAY)
	var room := _room_with(server, 2)
	server._handle_start_game(1)
	var current := room.current_player_id()
	server._on_peer_disconnected(current)
	server._turn_timers[room.id] = {"player_id": current, "started_ms": Time.get_ticks_msec() - server.afk_initial_ms - 1000}
	server._process_absent_turns()
	t.expect_eq(room.total, 1, "the game made a move for them")

func test_no_acting_without_an_afk_mode(t) -> void:
	var server := _server(GameServer.Afk.NONE)
	var room := _room_with(server, 2)
	server._handle_start_game(1)
	var current := room.current_player_id()
	server._on_peer_disconnected(current)
	server._turn_timers[room.id] = {"player_id": current, "started_ms": Time.get_ticks_msec() - 999999}
	server._process_absent_turns()
	t.expect_eq(room.current_player_id(), current, "the game waits for them")
