## The server every game runs: LobbyServer's rooms and waiting room, plus
## everything around a game that is the same for all of them - starting
## it, passing moves to the room's game, sending each participant what
## they may see, the votes on what comes next and on ending early, players
## going back to the waiting room on their own, reconnecting after a
## dropped connection, and dealing with the turns of someone who is away.
## What a game does is its GameRoom's (see games/<spiel>/server/).
##
## Messages from a client, besides the lobby's:
##   configure        {"config"}   host, waiting room: the game's settings
##   start_game                     host, waiting room
##   action           {"action"}   a move, validated by the game
##   advance                        vote on the result: next round/game
##   end_game                       vote to end the running game
##   return_to_lobby                leave the result for the waiting room
##   reconnect        {"token"}    resume a seat after a dropped connection
## To clients:
##   game_started     {"state", "events", "info"}  a fresh game/round, also
##                                  after a reconnect ("resumed": true)
##   game_updated     {"state", "events", "info"}
##   advance_update   {"count", "total", "possible"}
##   end_update       {"count", "total"}
##   game_ended                     the game was ended for everyone in it
##   player_disconnected {"player_id", "afk_initial_ms", "afk_repeat_ms"}
##   player_reconnected  {"player_id"}
##   reconnected      {"room_id", "player_id", "is_host", "players"}
##
## Anything else goes to _on_extra_message() - for an app that offers more
## than games (Multiple Memory: its set catalog).
##
## poll() must be called every frame/tick by whatever embeds this.
class_name GameServer
extends LobbyServer

## What happens to the turn of a player whose connection is down, once
## their grace period is over.
enum Afk {
	NONE,       ## nothing - the game waits for them
	AUTO_PLAY,  ## the game makes a move for them (GameRoom._auto_play())
	SKIP_TURN,  ## their turn passes on (GameRoom._skip_turn())
}

var afk_mode: Afk = Afk.NONE
## game id -> Afk, for a server with more than one game; a game not listed
## goes by afk_mode.
var afk_by_game: Dictionary = {}
## Grace period of an absent player's turn...
var afk_initial_ms: int = 30000
## ...and of every further one, once the server had to act for them.
var afk_repeat_ms: int = 5000

## token -> {"room_id", "player_id"}: proves which seat a reconnecting
## client resumes, without trusting a client-supplied id. Handed out on
## entering a room, never rotated; a stale one can't do anything (see
## _handle_reconnect()).
var _reconnect_tokens: Dictionary = {}
## room_id -> {"player_id", "started_ms"}: when the current turn began.
var _turn_timers: Dictionary = {}

func _init(p_room_manager: RoomManager, p_afk_mode: Afk = Afk.NONE) -> void:
	super(p_room_manager)
	afk_mode = p_afk_mode

## The usual way to build one: rooms of `module`'s game, each handed
## `context` (see GameModule.create_room()).
static func rooms_of(module: GameModule, context = null) -> GameRoomManager:
	return GameRoomManager.new(func(room_id: String, host_peer_id: int) -> GameRoom:
		return module.create_room(room_id, host_peer_id, context)
	)

func poll() -> void:
	super()
	_process_absent_turns()

func _on_game_message(peer_id: int, message_type: String, data: Dictionary) -> void:
	match message_type:
		"configure":
			_handle_configure(peer_id, data)
		"start_game":
			_handle_start_game(peer_id)
		"action":
			_handle_action(peer_id, data)
		"advance":
			_handle_advance(peer_id)
		"end_game":
			_handle_end_game(peer_id)
		"return_to_lobby":
			_handle_return_to_lobby(peer_id)
		"reconnect":
			_handle_reconnect(peer_id, data)
		_:
			_on_extra_message(peer_id, message_type, data)

## Override: a message that is neither the lobby's nor a game's.
func _on_extra_message(peer_id: int, _message_type: String, _data: Dictionary) -> void:
	send_error(peer_id, "unknown_message_type")

func _room_entered_extras(room: Room, peer_id: int) -> Dictionary:
	return {"reconnect_token": _issue_reconnect_token(room.id, peer_id)}

func _lobby_extras(room: Room) -> Dictionary:
	return (room as GameRoom).lobby_info()

## The room the peer is in, as a GameRoom - null after telling the peer it
## is in none.
func _game_room_of(peer_id: int) -> GameRoom:
	return _room_of(peer_id) as GameRoom

# ---------------------------------------------------------------------------
# Waiting room
# ---------------------------------------------------------------------------

func _handle_configure(peer_id: int, data: Dictionary) -> void:
	var room := _game_room_of(peer_id)
	if room == null:
		return
	var config = data.get("config", {})
	var error := room.configure(peer_id, config if typeof(config) == TYPE_DICTIONARY else {})
	if error != "":
		send_error(peer_id, error)
		return
	broadcast_lobby(room)

func _handle_start_game(peer_id: int) -> void:
	var room := _game_room_of(peer_id)
	if room == null:
		return
	var result := room.start(peer_id, randi())
	if result.has("error"):
		send_error(peer_id, result["error"])
		return
	_send_game(room, "game_started", result["events"])
	# The waiting room learns that a game runs now.
	broadcast_lobby(room)

# ---------------------------------------------------------------------------
# During a game
# ---------------------------------------------------------------------------

func _handle_action(peer_id: int, data: Dictionary) -> void:
	var room := _game_room_of(peer_id)
	if room == null:
		return
	var action = data.get("action", {})
	if typeof(action) != TYPE_DICTIONARY:
		send_error(peer_id, "invalid_action")
		return
	var result := room.apply_action(peer_id, action)
	if result.has("error"):
		send_error(peer_id, result["error"])
		return
	_after_move(room, result["events"])

func _after_move(room: GameRoom, events: Array) -> void:
	_send_game(room, "game_updated", events)
	if room.phase == GameRoom.Phase.FINISHED:
		broadcast_lobby(room)

func _handle_end_game(peer_id: int) -> void:
	var room := _game_room_of(peer_id)
	if room == null:
		return
	var error := room.vote_end(peer_id)
	if error != "":
		send_error(peer_id, error)
		return
	_update_end_votes(room)

## Every vote is broadcast, so each "Beenden" button can show "(n/N)";
## once all agreed, everyone in the game goes back to the waiting room.
func _update_end_votes(room: GameRoom) -> void:
	broadcast(room.participants, {"type": "end_update", "count": room.end_vote_count(), "total": room.voters().size()})
	if not room.all_voted_end():
		return
	var players: Array[int] = room.participants.duplicate()
	room.end_game()
	broadcast(players, {"type": "game_ended"})
	broadcast_lobby(room)

# ---------------------------------------------------------------------------
# At the result
# ---------------------------------------------------------------------------

func _handle_advance(peer_id: int) -> void:
	var room := _game_room_of(peer_id)
	if room == null:
		return
	var error := room.vote_advance(peer_id)
	if error != "":
		send_error(peer_id, error)
		return
	_update_advance_votes(room)

## Every vote, and every change in who is left to vote, is broadcast so
## each result can show "(n/N)" - and grey its button out once too few are
## left for another game. Once all agreed the next round/game starts.
func _update_advance_votes(room: GameRoom) -> void:
	if room.phase != GameRoom.Phase.FINISHED:
		return
	broadcast(room.participants, {
		"type": "advance_update",
		"count": room.advance_vote_count(),
		"total": room.voters().size(),
		"possible": room.can_advance(),
	})
	if not room.all_voted_advance():
		return
	var result := room.advance(randi())
	if result.has("error"):
		broadcast(room.participants, {"type": "error", "reason": result["error"]})
		return
	_send_game(room, "game_started", result["events"])
	broadcast_lobby(room)

## Each player leaves the result on their own; whoever is still there
## plays the next game without them.
func _handle_return_to_lobby(peer_id: int) -> void:
	var room := _game_room_of(peer_id)
	if room == null:
		return
	var error := room.leave_to_lobby(peer_id)
	if error != "":
		send_error(peer_id, error)
		return
	_update_advance_votes(room)
	broadcast_lobby(room)

# ---------------------------------------------------------------------------
# Sending a game
# ---------------------------------------------------------------------------

## Each participant gets the state as they may see it.
func _send_game(room: GameRoom, message_type: String, events: Array) -> void:
	var events_data: Array = []
	for e in events:
		events_data.append(e.to_dict())
	var info := room.update_info()
	if message_type == "game_started":
		info.merge(room.start_info())
	for pid in room.participants:
		send(pid, {"type": message_type, "state": room.state_for(pid), "events": events_data, "info": info})

# ---------------------------------------------------------------------------
# Dropped connections
# ---------------------------------------------------------------------------

func _issue_reconnect_token(room_id: String, player_id: int) -> String:
	var token: String = Crypto.new().generate_random_bytes(16).hex_encode()
	_reconnect_tokens[token] = {"room_id": room_id, "player_id": player_id}
	return token

## Mid-game a dropped connection is not leaving: the seat is kept for a
## reconnect, and the turns are dealt with in the meantime (afk_mode).
## Anywhere else - waiting room, a final result - the player is simply
## gone, as LobbyServer handles it.
func _on_peer_disconnected(peer_id: int) -> void:
	var room := room_manager.find_room_for_peer(peer_id) as GameRoom
	if room == null:
		return
	if room.is_in_game(peer_id) and room.match_running():
		room.mark_disconnected(peer_id)
		broadcast(room.participants, {
			"type": "player_disconnected",
			"player_id": peer_id,
			"afk_initial_ms": afk_initial_ms if _afk_of(room) != Afk.NONE else 0,
			"afk_repeat_ms": afk_repeat_ms if _afk_of(room) != Afk.NONE else 0,
		})
		_on_voters_changed(room)
		return
	super(peer_id)

## The player is gone from the room - one voter less.
func _on_player_left(room: Room, _peer_id: int) -> void:
	_on_voters_changed(room as GameRoom)

func _on_voters_changed(room: GameRoom) -> void:
	if room.phase == GameRoom.Phase.PLAYING:
		_update_end_votes(room)
	elif room.phase == GameRoom.Phase.FINISHED:
		_update_advance_votes(room)

## Rebinds a known seat (room + player id from an issued token) to this new
## socket: the seat keeps its place, hand and score; only which connection
## its messages go to changes.
func _handle_reconnect(peer_id: int, data: Dictionary) -> void:
	var token: String = str(data.get("token", ""))
	if not _reconnect_tokens.has(token):
		send_error(peer_id, "invalid_reconnect_token")
		return
	var seat: Dictionary = _reconnect_tokens[token]
	var room_id: String = seat["room_id"]
	var player_id: int = seat["player_id"]
	if not room_manager.rooms.has(room_id) or not room_manager.rooms[room_id].player_order.has(player_id):
		send_error(peer_id, "not_in_room")
		return
	var room: GameRoom = room_manager.rooms[room_id]

	var socket: WebSocketPeer = _peers[peer_id]
	_peers.erase(peer_id)
	if _peers.has(player_id):
		_peers[player_id].close()
	_peers[player_id] = socket
	room.mark_reconnected(player_id)

	var players: Array = []
	for pid in room.player_order:
		players.append({"id": pid, "name": room.player_names[pid], "color": room.player_colors.get(pid, 0)})
	send(player_id, {
		"type": "reconnected",
		"room_id": room.id,
		"player_id": player_id,
		"is_host": room.host_peer_id == player_id,
		"players": players,
	})
	broadcast(room.player_order, {"type": "player_reconnected", "player_id": player_id})

	if room.is_in_game(player_id):
		var info := room.update_info()
		info.merge(room.start_info())
		send(player_id, {"type": "game_started", "resumed": true, "state": room.state_for(player_id), "events": [], "info": info})
		_on_voters_changed(room)
	broadcast_lobby(room)

## Whose turn it is decides, not the disconnect itself: a turn change
## restarts the clock, so coming back and later being on turn again still
## gets a full grace period.
func _process_absent_turns() -> void:
	for room_id in room_manager.rooms.keys():
		var room := room_manager.rooms[room_id] as GameRoom
		if _afk_of(room) == Afk.NONE:
			continue
		var current_id: int = room.current_player_id()
		if current_id == -1:
			_turn_timers.erase(room_id)
			continue
		var timer: Dictionary = _turn_timers.get(room_id, {})
		if timer.get("player_id", -1) != current_id:
			timer = {"player_id": current_id, "started_ms": Time.get_ticks_msec()}
			_turn_timers[room_id] = timer
		if not room.disconnected_peers.has(current_id):
			continue
		var threshold: int = afk_repeat_ms if room.afk_players.has(current_id) else afk_initial_ms
		if Time.get_ticks_msec() - int(timer["started_ms"]) < threshold:
			continue
		# Restart the clock either way: a turn that stays with this player
		# is retried after another full threshold, not every tick.
		timer["started_ms"] = Time.get_ticks_msec()
		var result := room.act_for_absent(current_id, _afk_of(room) == Afk.AUTO_PLAY)
		if not result.has("error"):
			_after_move(room, result["events"])

func _afk_of(room: GameRoom) -> Afk:
	return afk_by_game.get(room.game_id, afk_mode)
