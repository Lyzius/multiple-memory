## End-to-end test of the online mode: a real MultipleMemoryServer on a local
## port and two instances of the actual main.tscn talking to it over real
## WebSockets, driven only through the UI (start screen -> waiting room ->
## game -> end dialog vote -> next Partie -> "Beenden" -> one player's
## connection dropping mid-game). Runs on
## the engine's own frame loop, so the lobby's timed transitions and the
## controllers' _process() polling behave as in the real app.
##   godot --headless --path . --script res://tests/integration/main_online_smoke_test.gd
extends SceneTree

const PORT := 9098
const WAIT_TIMEOUT_MS := 5000

var server: MultipleMemoryServer
var main_a: GameApp
var main_b: GameApp

func _initialize() -> void:
	var ok: bool = await _run()
	print("PASS" if ok else "FAIL: see above")
	quit(0 if ok else 1)

## SceneTree's per-frame hook; returning false keeps the loop running.
func _process(_delta: float) -> bool:
	if server != null:
		server.poll()
	return false

func _wait_until(predicate: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + WAIT_TIMEOUT_MS
	while Time.get_ticks_msec() < deadline:
		if predicate.call():
			return true
		await process_frame
	return predicate.call()

func _fail(message: String) -> bool:
	print("FAIL: %s" % message)
	return false

func _enter_name(main: GameApp, player_name: String) -> void:
	var name_edit: LineEdit = main.lobby.screen._name_edit
	name_edit.text = player_name
	name_edit.text_changed.emit(player_name)

func _run() -> bool:
	server = MultipleMemoryServer.new(ContentLoader.load_all())
	if server.start(PORT) != OK:
		return _fail("the test server could not listen on port %d" % PORT)

	var scene: PackedScene = load("res://client/scenes/main.tscn")
	main_a = scene.instantiate()
	main_b = scene.instantiate()
	get_root().add_child(main_a)
	get_root().add_child(main_b)
	await process_frame
	var url := "ws://127.0.0.1:%d" % PORT
	main_a.lobby.server_url = url
	main_b.lobby.server_url = url
	var screen_a: LobbyScreen = main_a.lobby.screen
	var screen_b: LobbyScreen = main_b.lobby.screen

	# --- Start screen: Alice creates a lobby ---
	if not screen_a._confirm_button.disabled:
		return _fail("creating a lobby must be blocked until a name is entered")
	_enter_name(main_a, "Alice")
	screen_a._confirm_button.pressed.emit()
	if not await _wait_until(func(): return screen_a.is_in_waiting_room()):
		return _fail("the host never reached the waiting room")
	var room_id: String = screen_a.room_id
	if room_id.length() != RoomManager.ROOM_ID_LENGTH:
		return _fail("the waiting room must know its lobby code, got '%s'" % room_id)
	if screen_a._start_button == null or not screen_a._start_button.disabled:
		return _fail("the host's start button must exist and stay disabled while alone")

	# --- Bob joins by code ---
	_enter_name(main_b, "Bob")
	screen_b._segments.select(LobbyScreen.MODE_JOIN)
	screen_b._room_code_edit.text = room_id
	screen_b._confirm_button.pressed.emit()
	if not await _wait_until(func(): return screen_b.is_in_waiting_room()):
		return _fail("the joining player never reached the waiting room")
	if screen_b._start_button != null:
		return _fail("only the host may get a start button")
	if not await _wait_until(func(): return not screen_a._start_button.disabled):
		return _fail("the host's start button must unlock once a second player joined")
	if not screen_a._players_list_label.text.contains("Bob") or not screen_b._players_list_label.text.contains("Alice"):
		return _fail("both waiting rooms must list both players")
	if main_b._set_display_label.text == "":
		return _fail("a guest must see which content set the host has selected")

	# --- Host starts ---
	screen_a._start_button.pressed.emit()
	if not await _wait_until(func(): return _in_game(main_a) and _in_game(main_b)):
		return _fail("both clients must switch to the game screen after the host starts")
	if main_a.lobby.visible or main_b.lobby.visible:
		return _fail("the lobby must be hidden while a Partie runs")

	var room: MultipleMemoryRoom = server.room_manager.rooms[room_id]
	if not await _play_all_groups(room):
		return false

	# --- End dialog: the next Partie needs both votes ---
	if not await _wait_until(func(): return main_a.view.end_dialog != null and main_b.view.end_dialog != null):
		return _fail("both clients must show the end-of-game dialog")
	main_a.view.end_dialog._advance_button.pressed.emit()
	if not await _wait_until(func(): return main_b.view.end_dialog._advance_button.text.contains("(1/2)")):
		return _fail("a vote must show up as (1/2) on the other player's dialog")
	if room.game_state.phase != MemoryGameState.Phase.FINISHED:
		return _fail("one vote alone must not start the next Partie")
	main_b.view.end_dialog._advance_button.pressed.emit()
	if not await _wait_until(func(): return main_a.view.end_dialog == null and main_b.view.end_dialog == null \
			and main_a.view.session.state.phase == MemoryGameState.Phase.PLAYING and main_b.view.session.state.phase == MemoryGameState.Phase.PLAYING):
		return _fail("once everyone voted, a fresh Partie must start for both clients")
	if main_a.view._board_view.card_at(0).text != "?":
		return _fail("the new Partie must start with a fully face-down board")

	# --- "Beenden" during a Partie needs both votes too, then everyone is
	# back in the waiting room ---
	var quit_a: Button = main_a.view.quit_button
	var quit_b: Button = main_b.view.quit_button
	if not quit_a.visible or quit_a.text != "Beenden (0/2)":
		return _fail("a running online Partie must offer 'Beenden (0/2)', got '%s'" % quit_a.text)
	quit_a.pressed.emit()
	if ConfirmDialog.open_dialog != null:
		return _fail("where everyone has to agree, 'Beenden' is a vote - no extra question")
	if not await _wait_until(func(): return quit_b.text == "Beenden (1/2)"):
		return _fail("a vote to end must show up as (1/2) on the other player's button")
	if room.phase != GameRoom.Phase.PLAYING or not _in_game(main_a):
		return _fail("one vote alone must not end the Partie")
	quit_b.pressed.emit()
	if not await _wait_until(func(): return main_a.lobby.visible and main_b.lobby.visible and main_a.view == null and main_b.view == null 			and screen_a.is_in_waiting_room() and screen_b.is_in_waiting_room()):
		return _fail("once everyone voted to end, both clients must be back in the waiting room")
	if room.phase != GameRoom.Phase.LOBBY or room.game_state != null:
		return _fail("the ended Partie must be gone on the server")
	screen_a._start_button.pressed.emit()
	if not await _wait_until(func(): return _in_game(main_a) and _in_game(main_b)):
		return _fail("after ending a Partie the host must be able to start the next one")
	quit_a = main_a.view.quit_button
	quit_b = main_b.view.quit_button
	if quit_a.disabled or quit_a.text != "Beenden (0/2)":
		return _fail("a new Partie must start with a fresh 'Beenden' vote")

	# --- Bob's connection drops mid-game: he lands on the start screen, his
	# seat is kept for a reconnect, and Alice plays on - his turns pass on
	# once he has been away for a while ---
	var bob_id: int = main_b.lobby.my_player_id
	main_b.lobby.client.disconnect_from_server()
	if not await _wait_until(func(): return main_b.lobby.visible and not screen_b.is_in_waiting_room() and main_b.view == null):
		return _fail("a player whose connection ends must land back on the start screen")
	if not await _wait_until(func(): return room.disconnected_peers.has(bob_id)):
		return _fail("the server must notice the dropped connection")
	if not room.player_order.has(bob_id) or room.phase != GameRoom.Phase.PLAYING:
		return _fail("a dropped player keeps their seat and the Partie goes on")
	if not _in_game(main_a) or not main_a.view.session.is_away(bob_id):
		return _fail("the remaining player stays in the game and sees who is away")
	# Bob on turn: the server skips him after the grace period (faked here
	# instead of waited out).
	if room.current_player_id() != bob_id:
		room.act_for_absent(room.current_player_id(), false)
	server._turn_timers[room.id] = {"player_id": bob_id, "started_ms": Time.get_ticks_msec() - server.afk_initial_ms - 1000}
	if not await _wait_until(func(): return room.current_player_id() != bob_id):
		return _fail("an absent player's turn must pass on")
	return true

func _in_game(main: GameApp) -> bool:
	return main.view != null and main.view.visible and not main.lobby.visible

## The first player on turn finds every group (a match keeps the turn), all
## through real clicks on that client's board. Hidden cards carry no group
## on the clients, so which positions belong together comes from the
## server's own state.
func _play_all_groups(room: MultipleMemoryRoom) -> bool:
	var acting_id: int = room.game_state.current_player_id()
	var acting: GameApp = main_a if main_a.view.session.my_player_id == acting_id else main_b
	var watching: GameApp = main_b if acting == main_a else main_a

	var before: String = JSON.stringify(room.game_state.to_dict())
	watching.view._board_view.card_at(0).pressed.emit()
	for i in range(10):
		await process_frame
	if JSON.stringify(room.game_state.to_dict()) != before:
		return _fail("a click by the player who is not on turn must not change the game")

	var positions_by_group: Dictionary = {}
	for card in room.game_state.cards:
		if not positions_by_group.has(card.group_id):
			positions_by_group[card.group_id] = []
		positions_by_group[card.group_id].append(card.position)

	for group_id in positions_by_group:
		for pos in positions_by_group[group_id]:
			acting.view._board_view.card_at(pos).pressed.emit()
			var revealed := func(): return main_a.view.session.state.cards[pos].state != MemoryCard.STATE_HIDDEN \
					and main_b.view.session.state.cards[pos].state != MemoryCard.STATE_HIDDEN
			if not await _wait_until(revealed):
				return _fail("a flip must reach both clients (position %d)" % pos)

	await create_timer(0.3).timeout  # let the flip animations finish
	var pictures := 0
	for card_view in watching.view._board_view.get_children():
		if (card_view as MemoryCardView).is_hidden():
			return _fail("the watching player's board must show every matched card face-up")
		if (card_view as MemoryCardView).picture() != null:
			pictures += 1
	if pictures != positions_by_group.size():
		return _fail("the set's pictures must reach the other client: %d of %d image cards show one" % [pictures, positions_by_group.size()])
	var acting_index := 0
	for i in range(room.player_order.size()):
		if room.player_order[i] == acting_id:
			acting_index = i
	var status: Label = watching.view.player_bar.status_label_at(acting_index)
	if not status.text.begins_with(str(positions_by_group.size())):
		return _fail("the watching player's bar must show the finder's score, got '%s'" % status.text)
	return true
