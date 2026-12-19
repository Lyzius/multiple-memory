class_name GameStartedEvent
extends MemoryEvent

var starting_player_id: int

func _init(p_starting_player_id: int) -> void:
	starting_player_id = p_starting_player_id

func to_dict() -> Dictionary:
	return {"type": "game_started", "starting_player_id": starting_player_id}

static func from_dict(data: Dictionary) -> GameStartedEvent:
	return GameStartedEvent.new(data["starting_player_id"])
