## Base class for all Game Core events. A concrete event describes *what
## happened* as a result of an applied action, so Client/UI/network code can
## react (animation, broadcast, logging, replay) without re-deriving it from
## the rules.
class_name MemoryEvent
extends GameEvent

## Dispatches to the right concrete event's from_dict() based on the "type"
## tag each concrete event writes in its own to_dict(). Used to reconstruct
## events after they cross the network or a savegame boundary.
static func from_dict(data: Dictionary) -> MemoryEvent:
	match data["type"]:
		"game_started":
			return GameStartedEvent.from_dict(data)
		"card_flipped":
			return CardFlippedEvent.from_dict(data)
		"group_completed":
			return GroupCompletedEvent.from_dict(data)
		"cards_hidden_again":
			return CardsHiddenAgainEvent.from_dict(data)
		"turn_changed":
			return MemoryTurnChangedEvent.from_dict(data)
		"score_changed":
			return ScoreChangedEvent.from_dict(data)
		"game_finished":
			return GameFinishedEvent.from_dict(data)
	push_error("Unknown event type in from_dict: %s" % str(data.get("type")))
	return null
