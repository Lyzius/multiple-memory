class_name MemoryTurnChangedEvent
extends MemoryEvent

var next_player_id: int

func _init(p_next_player_id: int) -> void:
	next_player_id = p_next_player_id

func to_dict() -> Dictionary:
	return {"type": "turn_changed", "next_player_id": next_player_id}

static func from_dict(data: Dictionary) -> MemoryTurnChangedEvent:
	return MemoryTurnChangedEvent.new(data["next_player_id"])
