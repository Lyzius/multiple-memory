## FrameTestRoom's game as a GameModule - its state stays plain data.
class_name FrameTestGame
extends GameModule

func _init() -> void:
	id = "frame_test"
	name = "Frame Test"
	min_players = 2
	max_players = 4

func create_room(room_id: String, host_peer_id: int, _context = null) -> GameRoom:
	return FrameTestRoom.new(room_id, host_peer_id)

func decode_state(data: Dictionary):
	return data

func decode_event(_data: Dictionary) -> GameEvent:
	return GameEvent.new()

func current_player_id(state) -> int:
	return int(state.get("turn", -1))

func create_view() -> GameView:
	return GameView.new()
