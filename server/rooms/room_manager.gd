## Owns every Room on the server, keyed by a short, human-typeable join
## code (not a UUID) - same alphabet-exclusion trick as Color Party, so
## 0/O and 1/I can never be confused when read aloud or typed.
class_name RoomManager
extends RefCounted

const ROOM_ID_CHARS := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const ROOM_ID_LENGTH := 5

var rooms: Dictionary = {}  # room_id -> Room

var _content_sets: Array[ContentSet]
var _rng := RandomNumberGenerator.new()

func _init(content_sets: Array[ContentSet]) -> void:
	_content_sets = content_sets

func get_content_sets() -> Array[ContentSet]:
	return _content_sets

func create_room(host_peer_id: int, host_name: String, color_name: String) -> Room:
	var room_id := _generate_room_id()
	var room := Room.new(room_id, host_peer_id, _content_sets)
	room.add_player(host_peer_id, host_name, color_name)
	rooms[room_id] = room
	return room

## Returns {"room": Room} on success, or {"error": String}.
func join_room(room_id: String, peer_id: int, player_name: String, color_name: String) -> Dictionary:
	if not rooms.has(room_id):
		return {"error": "room_not_found"}
	var room: Room = rooms[room_id]
	var error := room.add_player(peer_id, player_name, color_name)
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
