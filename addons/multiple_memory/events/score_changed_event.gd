class_name ScoreChangedEvent
extends MemoryEvent

var player_id: int
var new_score: int

func _init(p_player_id: int, p_new_score: int) -> void:
	player_id = p_player_id
	new_score = p_new_score

func to_dict() -> Dictionary:
	return {"type": "score_changed", "player_id": player_id, "new_score": new_score}

static func from_dict(data: Dictionary) -> ScoreChangedEvent:
	return ScoreChangedEvent.new(data["player_id"], data["new_score"])
