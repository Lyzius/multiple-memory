## Base server-side registry of open Rooms, keyed by a short, human-
## typeable join code (not a UUID) - the alphabet excludes 0/O and 1/I so a
## spoken or typed code is never ambiguous. No socket/Node dependency.
##
## A game-specific subclass overrides _make_room() to construct its own
## Room subtype (see games/<spiel>/server/) - everything else (join-code
## generation, peer bookkeeping) is identical across games and lives here
## once instead of being copy-pasted per game.
class_name RoomManager
extends RefCounted

const ROOM_ID_CHARS := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const ROOM_ID_LENGTH := 5

var rooms: Dictionary = {}  # room_id -> Room

var _rng := RandomNumberGenerator.new()

## Must be overridden by a game-specific subclass to construct that game's
## own Room subtype (passing along whatever extra setup the subclass's own
## constructor was given, e.g. a content catalog).
func _make_room(_room_id: String, _host_peer_id: int, _game_id: String = "") -> Room:
	push_error("RoomManager._make_room() must be overridden by a game-specific subclass")
	return null

## Whether rooms of this game can be made here. A server with one game
## doesn't care what a client calls it.
func has_game(_game_id: String) -> bool:
	return true

func create_room(host_peer_id: int, host_name: String, color_index: int = 0, game_id: String = "") -> Room:
	var room_id := _generate_room_id()
	var room := _make_room(room_id, host_peer_id, game_id)
	room.game_id = game_id
	room.add_player(host_peer_id, host_name, color_index)
	rooms[room_id] = room
	return room

## Returns {"room": Room} on success, or {"error": String}. game_id: which
## game the player means to join - a code of another game is refused
## rather than opening a room their screen can't play.
func join_room(room_id: String, peer_id: int, player_name: String, color_index: int = 0, game_id: String = "") -> Dictionary:
	if not rooms.has(room_id):
		return {"error": "room_not_found"}
	var room: Room = rooms[room_id]
	if game_id != "" and room.game_id != "" and game_id != room.game_id:
		return {"error": "wrong_game"}
	var error := room.add_player(peer_id, player_name, color_index)
	if error != "":
		return {"error": error}
	return {"room": room}

func find_room_for_peer(peer_id: int) -> Room:
	for room in rooms.values():
		if room.player_order.has(peer_id):
			return room
	return null

func remove_peer(peer_id: int) -> void:
	var room := find_room_for_peer(peer_id)
	if room == null:
		return
	room.remove_player(peer_id)
	if room.is_empty():
		rooms.erase(room.id)

func _generate_room_id() -> String:
	var id := ""
	while true:
		id = ""
		for i in range(ROOM_ID_LENGTH):
			id += ROOM_ID_CHARS[_rng.randi_range(0, ROOM_ID_CHARS.length() - 1)]
		if not rooms.has(id):
			break
	return id
