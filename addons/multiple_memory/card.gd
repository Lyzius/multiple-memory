## A single tile on the board. Cards never move once dealt - `position` is
## therefore a stable identifier for the whole game, not just a placement.
##
## content_type/content_ref/group_id are the secret payload: MemoryRules.to_dict()
## always includes them in full. It is the network layer's job (not this
## class') to strip them from any card still in STATE_HIDDEN before a state
## is sent to a client (Entwicklungsauftrag §26).
class_name MemoryCard
extends RefCounted

const STATE_HIDDEN := "hidden"
const STATE_REVEALED := "revealed"
const STATE_MATCHED := "matched"

var position: int
var content_type: String  # ContentRole.TYPE_IMAGE | ContentRole.TYPE_TEXT
var content_ref: String
var group_id: String
var state: String = STATE_HIDDEN

func _init(p_position: int, p_content_type: String, p_content_ref: String, p_group_id: String) -> void:
	position = p_position
	content_type = p_content_type
	content_ref = p_content_ref
	group_id = p_group_id

func to_dict() -> Dictionary:
	return {
		"position": position,
		"content_type": content_type,
		"content_ref": content_ref,
		"group_id": group_id,
		"state": state,
	}

## The secret payload may be missing: that is exactly what a client
## receives for a card still face-down (see MultipleMemoryStateFilter).
static func from_dict(data: Dictionary) -> MemoryCard:
	var card := MemoryCard.new(data["position"], data.get("content_type", ""), data.get("content_ref", ""), data.get("group_id", ""))
	card.state = data["state"]
	return card
