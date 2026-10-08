## Base class for all player-triggered actions in the Game Core. Holds only
## plain data (no Node/UI references), so an action can cross the network
## boundary as JSON and be validated headlessly.
class_name GameAction
extends RefCounted

var player_id: int

func _init(p_player_id: int) -> void:
	player_id = p_player_id
