class_name TurnChangedEvent
extends GameEvent

var next_player_id: int

func _init(p_next_player_id: int) -> void:
	next_player_id = p_next_player_id

func to_dict() -> Dictionary:
	return {"type": "turn_changed", "next_player_id": next_player_id}

static func from_dict(data: Dictionary) -> TurnChangedEvent:
	return TurnChangedEvent.new(data["next_player_id"])
