## Loads a ContentSet authored as plain JSON from disk - the format a human
## edits directly in assets/content/*.json (see assets/content/README.md).
## This is purely an authoring convenience around the exact structure
## ContentSet.to_dict()/from_dict() already define; Rules/ContentSet
## themselves know nothing about files.
##
## Never throws or crashes on malformed input (Entwicklungsauftrag §25) -
## every method returns a machine-readable error instead.
class_name ContentLoader
extends RefCounted

## Returns {"set": ContentSet} on success, or {"error": String}.
static func load_from_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"error": "file_not_found"}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"error": "file_not_readable"}
	var parsed = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return {"error": "invalid_json"}
	var schema_error := _validate_schema(parsed)
	if schema_error != "":
		return {"error": schema_error}
	return {"set": ContentSet.from_dict(parsed)}

## Loads every *.json file directly under `directory`. A malformed file is
## skipped with a warning instead of aborting the whole scan, so one typo
## in one set can't take every other set down with it.
static func load_all(directory: String = "res://assets/content/") -> Array[ContentSet]:
	var sets: Array[ContentSet] = []
	var dir := DirAccess.open(directory)
	if dir == null:
		return sets
	for file_name in dir.get_files():
		if not file_name.ends_with(".json"):
			continue
		var result := load_from_file(directory.path_join(file_name))
		if result.has("set"):
			sets.append(result["set"])
		else:
			push_warning("Content-Set '%s' konnte nicht geladen werden: %s" % [file_name, result["error"]])
	return sets

static func _validate_schema(data: Dictionary) -> String:
	for key in ["id", "name", "roles", "groups"]:
		if not data.has(key):
			return "missing_field_%s" % key
	if typeof(data["roles"]) != TYPE_ARRAY or data["roles"].is_empty():
		return "roles_must_be_a_non_empty_list"
	if typeof(data["groups"]) != TYPE_ARRAY or data["groups"].is_empty():
		return "groups_must_be_a_non_empty_list"

	var role_ids: Array = []
	for role in data["roles"]:
		if typeof(role) != TYPE_DICTIONARY or not (role.has("id") and role.has("content_type") and role.has("label")):
			return "malformed_role"
		if role["content_type"] != ContentRole.TYPE_IMAGE and role["content_type"] != ContentRole.TYPE_TEXT:
			return "role_content_type_must_be_image_or_text"
		role_ids.append(role["id"])

	for group in data["groups"]:
		if typeof(group) != TYPE_DICTIONARY or not (group.has("id") and group.has("name") and group.has("members")):
			return "malformed_group"
		for role_id in role_ids:
			if not group["members"].has(role_id):
				return "group_missing_role_member"
	return ""
