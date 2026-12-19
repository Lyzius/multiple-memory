## The RoomManager of a server with more than one game: each room is of the
## game its creator named, and a join code is unique across all of them.
class_name MultiGameRoomManager
extends RoomManager

## game id -> {"module": GameModule, "context": whatever its rooms get}
var _games: Dictionary = {}

func add_game(module: GameModule, context = null) -> void:
	_games[module.id] = {"module": module, "context": context}

func has_game(game_id: String) -> bool:
	return _games.has(game_id)

func _make_room(room_id: String, host_peer_id: int, game_id: String = "") -> Room:
	var game: Dictionary = _games[game_id]
	return game["module"].create_room(room_id, host_peer_id, game["context"])
