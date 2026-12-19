## A card was just revealed. Content is included on purpose - once a card
## is flipped it is, like on a real table, visible to every player at the
## board, not just the one who flipped it.
class_name CardFlippedEvent
extends MemoryEvent

var player_id: int
var position: int
var content_type: String
var content_ref: String
var group_id: String

func _init(p_player_id: int, p_position: int, p_content_type: String, p_content_ref: String, p_group_id: String) -> void:
	player_id = p_player_id
	position = p_position
	content_type = p_content_type
	content_ref = p_content_ref
	group_id = p_group_id

func to_dict() -> Dictionary:
	return {
		"type": "card_flipped",
		"player_id": player_id,
		"position": position,
		"content_type": content_type,
		"content_ref": content_ref,
		"group_id": group_id,
	}

static func from_dict(data: Dictionary) -> CardFlippedEvent:
	return CardFlippedEvent.new(data["player_id"], data["position"], data["content_type"], data["content_ref"], data["group_id"])
