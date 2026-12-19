## The frame's protocol end to end, over real WebSockets on 127.0.0.1, with
## the tiny FrameTestRoom game: three players start a game and finish it,
## vote on the next one while one of them goes back to the waiting room on
## their own, the "Noch ein Spiel" count shrinks and greys out once too
## few are left, the host starts again from the waiting room, everyone
## votes to end a game, and a dropped player takes their seat back. Run
## from an app's project root with:
##   godot --headless --path . --script res://addons/shared/tests/integration/frame_online_smoke_test.gd
extends SceneTree

const PORT := 9120

var net: FrameTestNet

func _initialize() -> void:
	var ok: bool = _run()
	print("---- Frame Online Smoke Test Result ----")
	print("PASS" if ok else "FAIL")
	quit(0 if ok else 1)

func _run() -> bool:
	net = FrameTestNet.new(GameServer.new(GameServer.rooms_of(FrameTestGame.new()), GameServer.Afk.SKIP_TURN), PORT, root)
	if not net.open(3) or not net.enter_room(["Alice", "Bob", "Carol"]):
		return false
	var a := net.clients[0]
	var b := net.clients[1]
	var c := net.clients[2]

	var lobby := {"game_running": false}
	c.lobby_updated.connect(func(_players, _host, data: Dictionary): lobby["game_running"] = bool(data.get("game_running", false)))
	if not net.start_game({"target": 2}):
		return false
	if not net.wait_until(func(): return lobby["game_running"]):
		print("the waiting room never heard that a game runs")
		return false

	# --- finish, then vote while one goes back to the waiting room ---
	if not _finish():
		return false
	var votes := {"count": -1, "total": -1, "possible": true}
	a.advance_votes_updated.connect(func(count: int, total: int, possible: bool):
		votes["count"] = count
		votes["total"] = total
		votes["possible"] = possible
	)
	a.vote_advance()
	if not net.wait_until(func(): return votes["count"] == 1 and votes["total"] == 3):
		print("expected a 1/3 vote count, got %d/%d" % [votes["count"], votes["total"]])
		return false
	c.return_to_lobby()
	if not net.wait_until(func(): return votes["total"] == 2):
		print("leaving the result should shrink the count to 2, got %d" % votes["total"])
		return false
	var c_starts: int = net.starts[2]
	var a_starts: int = net.starts[0]
	b.vote_advance()
	if not net.wait_until(func(): return net.starts[0] > a_starts):
		print("the last vote of those still at the result should start the next game")
		return false
	net.settle()
	if net.starts[2] != c_starts:
		print("the player who went back to the waiting room must not be pulled into the next game")
		return false
	if net.room().participants.size() != 2:
		print("the next game should have 2 players, has %d" % net.room().participants.size())
		return false

	# --- too few left: the button greys out ---
	if not _finish([0, 1]):
		return false
	b.return_to_lobby()
	if not net.wait_until(func(): return votes["total"] == 1 and not votes["possible"]):
		print("with one player left, another game must no longer be possible")
		return false

	# --- the host starts from the waiting room: everyone plays ---
	a.return_to_lobby()
	if not net.wait_until(func(): return net.room().phase == GameRoom.Phase.LOBBY):
		print("with everyone gone from the result, the room should be back in the waiting room")
		return false
	if not net.start_game():
		return false

	# --- everyone votes to end it ---
	var ended := {"count": 0}
	for client in net.clients:
		client.game_ended.connect(func(): ended["count"] += 1)
	for client in net.clients:
		client.vote_end()
	if not net.wait_until(func(): return ended["count"] == 3):
		print("all three should have been told the game ended, got %d" % ended["count"])
		return false

	return _reconnect()

## Plays the running game to its end: whoever is on turn adds 1.
func _finish(players: Array = [0, 1, 2]) -> bool:
	for i in range(20):
		var data: Dictionary = net.clients[players[0]].last_game_data
		var state: Dictionary = data.get("state", {})
		var turn := int(state.get("turn", -1))
		if turn == -1:
			return true
		var before: int = net.updates[players[0]]
		for index in players:
			if net.clients[index].my_player_id == turn:
				net.clients[index].send_action({"add": 1})
		if not net.wait_until(func(): return net.updates[players[0]] > before):
			print("no update after a move")
			return false
	print("the game did not finish")
	return false

func _reconnect() -> bool:
	if not net.start_game():
		return false
	var b := net.clients[1]
	var token := b.reconnect_token
	var b_id := b.my_player_id
	var seen := {"gone": -1, "back": -1}
	net.clients[0].player_disconnected.connect(func(pid: int, _i: int, _r: int): seen["gone"] = pid)
	net.clients[0].player_reconnected.connect(func(pid: int): seen["back"] = pid)
	b.disconnect_from_server()
	if not net.wait_until(func(): return seen["gone"] == b_id):
		print("the others were never told the player dropped")
		return false
	if not net.room().player_order.has(b_id):
		print("a player who dropped mid-game must keep their seat")
		return false

	var b2 := net.add_client()
	if not net.wait_until(func(): return b2.is_connected_to_server()):
		print("the returning player could not connect")
		return false
	var back := {"done": false, "resumed": false}
	b2.reconnected.connect(func(_rid, pid: int, _host, _colors): back["done"] = pid == b_id)
	b2.game_started.connect(func(data: Dictionary): back["resumed"] = bool(data.get("resumed", false)))
	b2.reconnect(token)
	if not net.wait_until(func(): return back["done"] and back["resumed"] and seen["back"] == b_id):
		print("reconnecting should give the seat back, with the running game (done=%s resumed=%s)" % [back["done"], back["resumed"]])
		return false
	if net.room().disconnected_peers.has(b_id):
		print("the seat should no longer count as away")
		return false
	return true
