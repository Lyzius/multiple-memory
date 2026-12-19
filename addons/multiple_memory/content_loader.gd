## Loads a ContentSet authored as plain JSON from disk - the format a human
## edits directly in assets/content/*.json (see assets/content/README.md).
## This is purely an authoring convenience around the exact structure
## ContentSet.to_dict()/from_dict() already define; MemoryRules/ContentSet
## themselves know nothing about files.
##
## Never throws or crashes on malformed input (Entwicklungsauftrag §25) -
## every method returns a machine-readable error instead.
class_name ContentLoader
extends RefCounted

## Limits for sets that arrive as plain data from somewhere untrusted (a
## client sending one to the server) - see validate().
const MAX_ID_LENGTH := 64
const MAX_GROUPS := 200
const MAX_TEXT_LENGTH := 200
## Pictures are stored base64-encoded inside the set (see ContentImages).
## A whole set has to fit into one network message
## (NetworkProtocol.MAX_MESSAGE_BYTES) with room to spare.
const MAX_IMAGE_BASE64 := 64 * 1024
const MAX_SET_IMAGES_BASE64 := 1536 * 1024
const ID_CHARS := "abcdefghijklmnopqrstuvwxyz0123456789_-"

## Schema plus everything a file on disk gets for free from being
## hand-authored: an id that is safe to use as a file name, sane sizes.
## Returns "" or a machine-readable reason.
static func validate(data: Dictionary) -> String:
	var schema_error := _validate_schema(data)
	if schema_error != "":
		return schema_error
	if typeof(data["id"]) != TYPE_STRING or not is_valid_id(data["id"]):
		return "invalid_set_id"
	var set_name: String = str(data["name"]).strip_edges()
	if set_name == "" or set_name.length() > MAX_TEXT_LENGTH:
		return "invalid_set_name"
	if data["groups"].size() > MAX_GROUPS:
		return "too_many_groups"
	for role in data["roles"]:
		if typeof(role["id"]) != TYPE_STRING or typeof(role["label"]) != TYPE_STRING:
			return "malformed_role"
	for group in data["groups"]:
		if typeof(group["id"]) != TYPE_STRING or typeof(group["name"]) != TYPE_STRING:
			return "malformed_group"
		for value in group["members"].values():
			if typeof(value) != TYPE_STRING or value.length() > MAX_TEXT_LENGTH:
				return "invalid_group_member"
	return ""

## Lowercase letters, digits, "_" and "-" only - an id doubles as the
## set's file name, so nothing that could leave its directory.
static func is_valid_id(id: String) -> bool:
	if id == "" or id.length() > MAX_ID_LENGTH:
		return false
	for ch in id:
		if not ID_CHARS.contains(ch):
			return false
	return true

## A valid id derived from a human-typed name ("Meine Tiere!" ->
## "meine_tiere").
static func make_id(set_name: String) -> String:
	var id := ""
	for ch in set_name.strip_edges().to_lower():
		id += ch if ID_CHARS.contains(ch) else "_"
	while id.contains("__"):
		id = id.replace("__", "_")
	id = id.trim_prefix("_").trim_suffix("_").left(MAX_ID_LENGTH)
	return id if id != "" else "set"

## Writes `set` as <directory>/<id>.json, replacing a set with the same
## id. Returns "" or a machine-readable reason.
static func save_to_directory(set: ContentSet, directory: String) -> String:
	if not is_valid_id(set.id):
		return "invalid_set_id"
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		return "directory_not_writable"
	var file := FileAccess.open(directory.path_join(set.id + ".json"), FileAccess.WRITE)
	if file == null:
		return "file_not_writable"
	file.store_string(JSON.stringify(set.to_dict(), "\t"))
	file.close()
	return ""

static func delete_from_directory(set_id: String, directory: String) -> String:
	if not is_valid_id(set_id):
		return "invalid_set_id"
	var dir := DirAccess.open(directory)
	if dir == null or not dir.file_exists(set_id + ".json"):
		return "file_not_found"
	return "" if dir.remove(set_id + ".json") == OK else "file_not_writable"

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
static func load_all(directory: String = "res://addons/multiple_memory/assets/content/") -> Array[ContentSet]:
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
	# A set may be saved unfinished - without groups, or with groups still
	# missing entries (see ContentSet.playable_groups()).
	if typeof(data["groups"]) != TYPE_ARRAY:
		return "groups_must_be_a_list"

	var images = data.get("images", {})
	if typeof(images) != TYPE_DICTIONARY:
		return "malformed_images"
	var images_size := 0
	for image_id in images:
		var image = images[image_id]
		if typeof(image) != TYPE_DICTIONARY or typeof(image.get("data")) != TYPE_STRING \
				or (image.get("format") != ContentImages.FORMAT_JPG and image.get("format") != ContentImages.FORMAT_PNG):
			return "malformed_image"
		if image["data"].length() > MAX_IMAGE_BASE64:
			return "image_too_large"
		images_size += image["data"].length()
	if images_size > MAX_SET_IMAGES_BASE64:
		return "set_images_too_large"

	var role_ids: Array = []
	var image_role_ids: Array = []
	for role in data["roles"]:
		if typeof(role) != TYPE_DICTIONARY or not (role.has("id") and role.has("content_type") and role.has("label")):
			return "malformed_role"
		if role["content_type"] != ContentRole.TYPE_IMAGE and role["content_type"] != ContentRole.TYPE_TEXT:
			return "role_content_type_must_be_image_or_text"
		role_ids.append(role["id"])
		if role["content_type"] == ContentRole.TYPE_IMAGE:
			image_role_ids.append(role["id"])

	var name_role = data.get("first_role_is_group_name", false)
	if typeof(name_role) != TYPE_BOOL:
		return "malformed_first_role_is_group_name"
	if name_role and data["roles"][0]["content_type"] != ContentRole.TYPE_TEXT:
		return "group_name_role_must_be_text"

	for group in data["groups"]:
		if typeof(group) != TYPE_DICTIONARY or not (group.has("id") and group.has("name") and group.has("members")):
			return "malformed_group"
		if typeof(group["members"]) != TYPE_DICTIONARY:
			return "malformed_group"
		if not GroupDifficulty.is_valid(group.get("difficulty", GroupDifficulty.NONE)):
			return "invalid_group_difficulty"
		for role_id in group["members"]:
			if not role_ids.has(role_id):
				return "group_member_of_unknown_role"
		# A picture is always one of the set's own pictures - never a
		# file path, an emoji or any other stand-in text.
		for role_id in image_role_ids:
			if group["members"].has(role_id) and not images.has(group["members"][role_id]):
				return "image_member_must_reference_an_image"
	return ""
