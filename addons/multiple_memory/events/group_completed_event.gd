class_name GroupCompletedEvent
extends MemoryEvent

var player_id: int
var group_id: String
var positions: Array[int]

func _init(p_player_id: int, p_group_id: String, p_positions: Array[int]) -> void:
	player_id = p_player_id
	group_id = p_group_id
	positions = p_positions

func to_dict() -> Dictionary:
	return {"type": "group_completed", "player_id": player_id, "group_id": group_id, "positions": positions.duplicate()}

static func from_dict(data: Dictionary) -> GroupCompletedEvent:
	var positions: Array[int] = []
	for p in data["positions"]:
		positions.append(int(p))
	return GroupCompletedEvent.new(data["player_id"], data["group_id"], positions)
