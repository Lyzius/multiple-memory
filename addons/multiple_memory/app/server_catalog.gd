## Asks the game server about its memory sets without being in a lobby
## (each question a NetworkRequest of its own). Used where sets are needed
## outside of online play: the local setup offers the server's sets, the
## set editor changes them.
class_name ServerCatalog
extends RefCounted

static func request(tree: SceneTree, server_url: String, message: Dictionary) -> Dictionary:
	return await NetworkRequest.send(tree, server_url, message)

## The server's sets as [{"id": String, "name": String, "playable":
## bool, "members": [{"id", "name"}] (the roles that are cards), "groups":
## [{"id", "name"}] (the playable ones), "group_size": int (cards per
## group)}], or [] if it can't be reached. Names only - get_set() fetches
## one in full. A set saved unfinished is not playable yet.
static func list_sets(tree: SceneTree, server_url: String) -> Array:
	var reply: Dictionary = await request(tree, server_url, {"type": "list_content_sets"})
	var sets: Array = []
	if reply.get("type") == "content_sets":
		for set_data in reply["sets"]:
			var groups = set_data.get("playable_groups", [])
			var roles = set_data.get("roles", [])
			# A role that names the groups is no card.
			var name_roles: int = 1 if set_data.get("first_role_is_group_name", false) == true else 0
			var members: Array = []
			if typeof(roles) == TYPE_ARRAY:
				for i in range(name_roles, roles.size()):
					members.append({"id": str(roles[i].get("id", "")), "name": str(roles[i].get("label", ""))})
			sets.append({
				"id": str(set_data.get("id", "")),
				"name": str(set_data.get("name", "")),
				"playable": bool(set_data.get("playable", true)),
				"members": members,
				"groups": groups if typeof(groups) == TYPE_ARRAY else [],
				"group_size": roles.size() - name_roles if typeof(roles) == TYPE_ARRAY else 0,
			})
	return sets

## One of the server's sets in full, pictures included; null if it can't
## be fetched or is not a valid set.
static func get_set(tree: SceneTree, server_url: String, set_id: String) -> ContentSet:
	var reply: Dictionary = await request(tree, server_url, {"type": "get_content_set", "id": set_id})
	if reply.get("type") != "content_set" or typeof(reply.get("set")) != TYPE_DICTIONARY:
		return null
	if ContentLoader.validate(reply["set"]) != "":
		return null
	return ContentSet.from_dict(reply["set"])
