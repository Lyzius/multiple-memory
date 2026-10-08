## One "slot" that every ContentGroup in a ContentSet fills with its own
## content. Which roles are active for a match determines the group size
## (every active group contributes exactly one card per active role) and
## must include at least one "image" and one "text" role (mandatory content
## type mix, see Rules.MIX_TYPES).
class_name ContentRole
extends RefCounted

const TYPE_IMAGE := "image"
const TYPE_TEXT := "text"

var id: String
var content_type: String  # TYPE_IMAGE | TYPE_TEXT
var label: String         # for the host's role picker UI

func _init(p_id: String, p_content_type: String, p_label: String) -> void:
	id = p_id
	content_type = p_content_type
	label = p_label

func to_dict() -> Dictionary:
	return {"id": id, "content_type": content_type, "label": label}

static func from_dict(data: Dictionary) -> ContentRole:
	return ContentRole.new(data["id"], data["content_type"], data["label"])
