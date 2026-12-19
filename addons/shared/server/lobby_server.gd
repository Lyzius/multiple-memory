## The lobby layer every game's server shares, on top of GameSocketServer:
## creating a room, joining one by its code, telling everyone in a room who
## is there, and cleaning up when someone's connection ends. It is the
## server side of what LobbyClient/LobbyScreen do on the client.
##
## Messages handled here:
##   -> {"type": "create_room", "player_name", "color", "game"}
##   -> {"type": "join_room", "room_id", "player_name", "color", "game"}
##   -> {"type": "find_room", "room_id"}   which game a code belongs to
##   <- {"type": "room_created" | "room_joined", "room_id", "player_id", ...}
##   <- {"type": "room_found", "room_id", "game"}
##   <- {"type": "lobby_update", "host_id", "players": [{"id", "name", "color"}], ...}
##   <- {"type": "error", "reason"}
##
## Everything else is the game's: a subclass handles its own message types
## in _on_game_message() and adds what its lobby needs to know (the chosen
## mode, the available content, ...) through _lobby_extras().
class_name LobbyServer
extends GameSocketServer

var room_manager: RoomManager

func _init(p_room_manager: RoomManager) -> void:
	room_manager = p_room_manager

func _on_message(peer_id: int, data: Dictionary) -> void:
	var message_type: String = str(data.get("type", ""))
	match message_type:
		"create_room":
			_handle_create_room(peer_id, data)
		"join_room":
			_handle_join_room(peer_id, data)
		"find_room":
			_handle_find_room(peer_id, data)
		_:
			_on_game_message(peer_id, message_type, data)

## A player without a name can't be told apart in the player list - refused
## here even though the client already keeps its button disabled for it.
func _player_name(peer_id: int, data: Dictionary) -> String:
	var player_name: String = str(data.get("player_name", "")).strip_edges()
	if player_name == "":
		send_error(peer_id, "invalid_player_name")
	return player_name

func _handle_create_room(peer_id: int, data: Dictionary) -> void:
	var player_name := _player_name(peer_id, data)
	if player_name == "":
		return
	var game_id: String = str(data.get("game", ""))
	if not room_manager.has_game(game_id):
		send_error(peer_id, "unknown_game")
		return
	var room := room_manager.create_room(peer_id, player_name, int(data.get("color", 0)), game_id)
	_send_room_entered(peer_id, "room_created", room)

func _handle_join_room(peer_id: int, data: Dictionary) -> void:
	var player_name := _player_name(peer_id, data)
	if player_name == "":
		return
	var result := room_manager.join_room(_room_code(data), peer_id, player_name, int(data.get("color", 0)), str(data.get("game", "")))
	if result.has("error"):
		send_error(peer_id, result["error"])
		return
	_send_room_entered(peer_id, "room_joined", result["room"])

## Asked from outside of any room - the code is all a player has before
## they know which game they are joining.
func _handle_find_room(peer_id: int, data: Dictionary) -> void:
	var room_id := _room_code(data)
	if not room_manager.rooms.has(room_id):
		send_error(peer_id, "room_not_found")
		return
	send(peer_id, {"type": "room_found", "room_id": room_id, "game": room_manager.rooms[room_id].game_id})

## Codes are uppercase-only; whatever was typed is taken as meant.
func _room_code(data: Dictionary) -> String:
	return str(data.get("room_id", "")).strip_edges().to_upper()

func _send_room_entered(peer_id: int, message_type: String, room: Room) -> void:
	var message := {
		"type": message_type,
		"room_id": room.id,
		"player_id": peer_id,
		"protocol_version": NetworkProtocol.PROTOCOL_VERSION,
	}
	message.merge(_room_entered_extras(room, peer_id))
	send(peer_id, message)
	broadcast_lobby(room)

## Tells everyone in the room who is in it and who hosts - after every
## change to that, and whenever a game wants its clients back in the
## waiting room.
func broadcast_lobby(room: Room) -> void:
	var players: Array = []
	for pid in room.player_order:
		players.append({"id": pid, "name": room.player_names[pid], "color": room.player_colors.get(pid, 0)})
	var message := {"type": "lobby_update", "host_id": room.host_peer_id, "players": players}
	message.merge(_lobby_extras(room))
	broadcast(room.player_order, message)

## The room the peer is in, or null after telling the peer it is in none.
func _room_of(peer_id: int) -> Room:
	var room := room_manager.find_room_for_peer(peer_id)
	if room == null:
		send_error(peer_id, "room_not_found")
	return room

## Default: the player is simply gone from the room, and the others are
## told. A game that keeps a seat for a reconnecting player overrides this
## entirely.
func _on_peer_disconnected(peer_id: int) -> void:
	var room := room_manager.find_room_for_peer(peer_id)
	if room == null:
		return
	room_manager.remove_peer(peer_id)
	if room.is_empty():
		return
	_on_player_left(room, peer_id)
	broadcast_lobby(room)

## Override: any message type other than the lobby ones above.
func _on_game_message(peer_id: int, _message_type: String, _data: Dictionary) -> void:
	send_error(peer_id, "unknown_message_type")

## Override: additional fields for a room's lobby_update.
func _lobby_extras(_room: Room) -> Dictionary:
	return {}

## Override: additional fields for the room_created/room_joined answer
## (e.g. a reconnect token).
func _room_entered_extras(_room: Room, _peer_id: int) -> Dictionary:
	return {}

## Override: a player's connection ended and they were removed from this
## (still non-empty) room; the lobby broadcast follows right after.
func _on_player_left(_room: Room, _peer_id: int) -> void:
	pass
