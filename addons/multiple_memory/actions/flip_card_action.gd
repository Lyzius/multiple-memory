## Reveal one still-hidden card at `position`. The only in-turn action;
## whether a full group just got completed or missed is derived
## automatically in MemoryRules.apply(), not chosen by the player (see
## Entwicklungsauftrag analysis: Gruppenauflösung ist automatisch).
class_name FlipCardAction
extends GameAction

var position: int

func _init(p_player_id: int, p_position: int) -> void:
	super._init(p_player_id)
	position = p_position
