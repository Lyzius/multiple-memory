## results is player_id -> score for every player. winner_ids has more than
## one entry when the Partie ends in a tie (geteilter Sieg).
class_name GameFinishedEvent
extends MemoryEvent

var results: Dictionary
var winner_ids: Array[int]

func _init(p_results: Dictionary, p_winner_ids: Array[int]) -> void:
	results = p_results
	winner_ids = p_winner_ids

func to_dict() -> Dictionary:
	return {"type": "game_finished", "results": results.duplicate(), "winner_ids": winner_ids.duplicate()}

static func from_dict(data: Dictionary) -> GameFinishedEvent:
	var winner_ids: Array[int] = []
	for pid in data["winner_ids"]:
		winner_ids.append(int(pid))
	return GameFinishedEvent.new(data["results"], winner_ids)
