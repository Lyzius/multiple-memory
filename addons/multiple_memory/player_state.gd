## Per-player state for the single Partie (Entwicklungsauftrag §1a: immer
## genau ein Durchgang, keine rundenübergreifende Verkettung).
class_name MemoryPlayerState
extends RefCounted

var id: int
var display_name: String
var score: int = 0
var found_group_ids: Array[String] = []

func _init(p_id: int, p_display_name: String) -> void:
	id = p_id
	display_name = p_display_name

func to_dict() -> Dictionary:
	return {
		"id": id,
		"display_name": display_name,
		"score": score,
		"found_group_ids": found_group_ids.duplicate(),
	}

static func from_dict(data: Dictionary) -> MemoryPlayerState:
	var player := MemoryPlayerState.new(data["id"], data["display_name"])
	player.score = data["score"]
	var found: Array[String] = []
	for gid in data["found_group_ids"]:
		found.append(String(gid))
	player.found_group_ids = found
	return player
