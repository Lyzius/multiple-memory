## One semantic "thing" a set of cards can belong to (e.g. "dog"). Not every
## member needs to be used in a given match - MemoryRules.start_game() only turns
## the currently active roles into actual MemoryCard instances.
class_name ContentGroup
extends RefCounted

var id: String
var name: String        # host-facing label only, never sent while hidden
var members: Dictionary  # role_id (String) -> content_ref (String)
var difficulty: int = GroupDifficulty.NONE

func _init(p_id: String, p_name: String, p_members: Dictionary, p_difficulty: int = GroupDifficulty.NONE) -> void:
	difficulty = p_difficulty
	id = p_id
	name = p_name
	members = p_members

## Whether there is an entry for each of these roles. A set may hold
## groups that are still being worked on; only complete ones are played.
func is_complete(role_ids: Array) -> bool:
	for role_id in role_ids:
		if str(members.get(role_id, "")) == "":
			return false
	return true

func to_dict() -> Dictionary:
	var data := {"id": id, "name": name, "members": members.duplicate()}
	if difficulty != GroupDifficulty.NONE:
		data["difficulty"] = difficulty
	return data

static func from_dict(data: Dictionary) -> ContentGroup:
	return ContentGroup.new(data["id"], data["name"], data["members"], GroupDifficulty.from_value(data.get("difficulty", GroupDifficulty.NONE)))
