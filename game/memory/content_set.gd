## A themed bundle of card groups the host can pick in the lobby (e.g.
## "Animals"). Fixed, project-bundled content for the MVP (Entwicklungsauftrag
## §3: feste Beispiel-Sets) - not loaded from user-supplied files.
class_name ContentSet
extends RefCounted

var id: String
var name: String
var roles: Array[ContentRole] = []
var groups: Array[ContentGroup] = []

func _init(p_id: String, p_name: String, p_roles: Array[ContentRole], p_groups: Array[ContentGroup]) -> void:
	id = p_id
	name = p_name
	roles = p_roles
	groups = p_groups

func find_role(role_id: String) -> ContentRole:
	for r in roles:
		if r.id == role_id:
			return r
	return null

func find_group(group_id: String) -> ContentGroup:
	for g in groups:
		if g.id == group_id:
			return g
	return null

func to_dict() -> Dictionary:
	var roles_data: Array = []
	for r in roles:
		roles_data.append(r.to_dict())
	var groups_data: Array = []
	for g in groups:
		groups_data.append(g.to_dict())
	return {"id": id, "name": name, "roles": roles_data, "groups": groups_data}

static func from_dict(data: Dictionary) -> ContentSet:
	var roles: Array[ContentRole] = []
	for r in data["roles"]:
		roles.append(ContentRole.from_dict(r))
	var groups: Array[ContentGroup] = []
	for g in data["groups"]:
		groups.append(ContentGroup.from_dict(g))
	return ContentSet.new(data["id"], data["name"], roles, groups)
