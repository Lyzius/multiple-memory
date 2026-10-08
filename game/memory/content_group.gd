## One semantic "thing" a set of cards can belong to (e.g. "dog"). Not every
## member needs to be used in a given match - Rules.start_game() only turns
## the currently active roles into actual Card instances.
class_name ContentGroup
extends RefCounted

var id: String
var name: String        # host-facing label only, never sent while hidden
var members: Dictionary  # role_id (String) -> content_ref (String)

func _init(p_id: String, p_name: String, p_members: Dictionary) -> void:
	id = p_id
	name = p_name
	members = p_members

func to_dict() -> Dictionary:
	return {"id": id, "name": name, "members": members.duplicate()}

static func from_dict(data: Dictionary) -> ContentGroup:
	return ContentGroup.new(data["id"], data["name"], data["members"])
