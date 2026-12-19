## Base class for everything a Game Core reports as having happened - the
## counterpart to GameAction. A concrete event describes *what happened*
## as the result of an applied action, so client, UI and network code can
## react (animation, broadcast, logging) without re-deriving it from the
## rules.
##
## Like an action it is plain data, so it can cross the network boundary:
## every concrete event writes itself with to_dict(), including a "type"
## tag, and each game has one event base of its own that turns such a
## dictionary back into the right event (which types exist is the game's
## business, not this package's).
class_name GameEvent
extends RefCounted

func to_dict() -> Dictionary:
	return {}
