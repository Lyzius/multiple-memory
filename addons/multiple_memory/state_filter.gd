## Multiple-Memory-specific addition to the shared NetworkProtocol (see
## addons/shared/networking/protocol.gd): what a client
## must never see depends on the game (here: still-hidden card content),
## so this lives in the game package instead of the shared one. Pure data
## transform, no socket/Node dependency, just like the shared
## NetworkProtocol it complements.
class_name MultipleMemoryStateFilter
extends RefCounted

## Strips the secret payload (content_type/content_ref/group_id) from
## every card still face-down, before a MemoryGameState.to_dict() ever reaches a
## client (Entwicklungsauftrag §26). Unlike a hand of cards, no card here
## belongs privately to one player, so this filtered view is identical for
## every recipient - one filtered broadcast per room update, not one per
## viewer.
static func filter_hidden_cards(state_dict: Dictionary) -> Dictionary:
	var filtered: Dictionary = state_dict.duplicate(true)
	var cards: Array = filtered.get("cards", [])
	for card_data in cards:
		if card_data.get("state") == MemoryCard.STATE_HIDDEN:
			card_data.erase("content_type")
			card_data.erase("content_ref")
			card_data.erase("group_id")
	return filtered
