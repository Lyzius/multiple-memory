## Base class for all player-triggered actions in the Game Core.
## Contains no engine/UI objects, only plain data, so it can cross the
## network boundary and be validated headlessly.
class_name GameAction
extends RefCounted

var player_id: int

func _init(p_player_id: int) -> void:
	player_id = p_player_id
