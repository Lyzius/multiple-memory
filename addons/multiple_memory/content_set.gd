## A themed bundle of card groups the host can pick in the lobby (e.g.
## "Animals"). Fixed, project-bundled content for the MVP (Entwicklungsauftrag
## §3: feste Beispiel-Sets) - not loaded from user-supplied files.
class_name ContentSet
extends RefCounted

var id: String
var name: String
var roles: Array[ContentRole] = []
var groups: Array[ContentGroup] = []
## The set's pictures: image id -> {"format": "jpg"|"png", "data": base64}.
## What a group's member for an image role refers to (see ContentImages).
var images: Dictionary = {}
## Whether the first role is no card but the group's name: its entry in a
## group names the group (ContentGroup.name), and only the other roles
## are dealt as cards. Such a first role is always a text.
var first_role_is_group_name: bool = false

func _init(p_id: String, p_name: String, p_roles: Array[ContentRole], p_groups: Array[ContentGroup], p_images: Dictionary = {}) -> void:
	id = p_id
	name = p_name
	roles = p_roles
	groups = p_groups
	images = p_images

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

## The role that names the groups instead of being a card, or null.
func name_role() -> ContentRole:
	if first_role_is_group_name and not roles.is_empty():
		return roles[0]
	return null

## The roles that are dealt as cards - all of them, except a name role.
func card_roles() -> Array[ContentRole]:
	var result: Array[ContentRole] = []
	for r in roles:
		if r != name_role():
			result.append(r)
	return result

func card_role_ids() -> Array:
	var ids: Array = []
	for r in card_roles():
		ids.append(r.id)
	return ids

## The groups a Partie can be dealt from: those with an entry for every
## card role (a group's name may be missing). Unfinished groups stay part
## of the set, but are never played.
func playable_groups() -> Array[ContentGroup]:
	var role_ids: Array = card_role_ids()
	var result: Array[ContentGroup] = []
	for g in groups:
		if g.is_complete(role_ids):
			result.append(g)
	return result

func is_playable() -> bool:
	return not playable_groups().is_empty()

func to_dict() -> Dictionary:
	var roles_data: Array = []
	for r in roles:
		roles_data.append(r.to_dict())
	var groups_data: Array = []
	for g in groups:
		groups_data.append(g.to_dict())
	var data := {"id": id, "name": name, "roles": roles_data, "groups": groups_data, "images": images.duplicate(true)}
	if first_role_is_group_name:
		data["first_role_is_group_name"] = true
	return data

static func from_dict(data: Dictionary) -> ContentSet:
	var roles: Array[ContentRole] = []
	for r in data["roles"]:
		roles.append(ContentRole.from_dict(r))
	var groups: Array[ContentGroup] = []
	for g in data["groups"]:
		groups.append(ContentGroup.from_dict(g))
	var set := ContentSet.new(data["id"], data["name"], roles, groups, data.get("images", {}))
	set.first_role_is_group_name = data.get("first_role_is_group_name", false) == true
	return set
