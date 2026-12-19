## The RoomManager every game uses: rooms are whatever `make_room` builds
## (typically a GameModule's create_room()), everything else - join codes,
## finding a peer's room - is RoomManager's.
class_name GameRoomManager
extends RoomManager

var _make_room_callable: Callable

## make_room: func(room_id: String, host_peer_id: int) -> GameRoom
func _init(make_room: Callable) -> void:
	_make_room_callable = make_room

func _make_room(room_id: String, host_peer_id: int, _game_id: String = "") -> Room:
	return _make_room_callable.call(room_id, host_peer_id)
