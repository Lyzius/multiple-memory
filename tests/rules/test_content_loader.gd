## Uses Godot's writable user:// directory as scratch space for fixture
## files - real FileAccess/DirAccess calls, no mocking.
extends RefCounted

const VALID_JSON := '{"id":"s","name":"S","roles":[{"id":"image_1","content_type":"image","label":"Bild"},{"id":"text_de","content_type":"text","label":"Text"}],"groups":[{"id":"dog","name":"Hund","members":{"image_1":"🐶","text_de":"Hund"}}]}'

func _write(path: String, content: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(content)
	file.close()

func test_loads_a_well_formed_set(t) -> void:
	_write("user://test_valid.json", VALID_JSON)
	var result: Dictionary = ContentLoader.load_from_file("user://test_valid.json")
	t.expect_true(result.has("set"), "a well-formed file must load successfully")
	var set: ContentSet = result["set"]
	t.expect_eq(set.id, "s", "the set id must round-trip from the file")
	t.expect_eq(set.groups.size(), 1, "the set must contain exactly the groups defined in the file")

func test_rejects_missing_file(t) -> void:
	var result: Dictionary = ContentLoader.load_from_file("user://does_not_exist.json")
	t.expect_eq(result.get("error"), "file_not_found", "a missing file must be reported, not crash")

func test_rejects_invalid_json(t) -> void:
	_write("user://test_invalid.json", "{not valid json")
	var result: Dictionary = ContentLoader.load_from_file("user://test_invalid.json")
	t.expect_eq(result.get("error"), "invalid_json", "malformed JSON must be reported, not crash")

func test_rejects_missing_required_field(t) -> void:
	_write("user://test_missing_field.json", '{"id":"s","name":"S","roles":[]}')
	var result: Dictionary = ContentLoader.load_from_file("user://test_missing_field.json")
	t.expect_eq(result.get("error"), "missing_field_groups", "a missing top-level field must be reported")

func test_rejects_bad_role_content_type(t) -> void:
	_write("user://test_bad_role.json", '{"id":"s","name":"S","roles":[{"id":"r1","content_type":"video","label":"X"}],"groups":[{"id":"g","name":"G","members":{"r1":"x"}}]}')
	var result: Dictionary = ContentLoader.load_from_file("user://test_bad_role.json")
	t.expect_eq(result.get("error"), "role_content_type_must_be_image_or_text", "an unknown content_type must be rejected")

func test_rejects_group_missing_a_role_member(t) -> void:
	_write("user://test_missing_member.json", '{"id":"s","name":"S","roles":[{"id":"image_1","content_type":"image","label":"Bild"},{"id":"text_de","content_type":"text","label":"Text"}],"groups":[{"id":"dog","name":"Hund","members":{"image_1":"🐶"}}]}')
	var result: Dictionary = ContentLoader.load_from_file("user://test_missing_member.json")
	t.expect_eq(result.get("error"), "group_missing_role_member", "a group without a member for every declared role must be rejected")

func test_load_all_skips_malformed_files_without_failing_the_others(t) -> void:
	var dir_path := "user://content_fixture"
	DirAccess.make_dir_recursive_absolute(dir_path)
	_write(dir_path + "/good.json", VALID_JSON)
	_write(dir_path + "/bad.json", "{not valid json")
	var sets: Array[ContentSet] = ContentLoader.load_all(dir_path + "/")
	t.expect_eq(sets.size(), 1, "exactly the one well-formed file must load")
	t.expect_eq(sets[0].id, "s", "the loaded set must be the well-formed one")

func _valid_data() -> Dictionary:
	return JSON.parse_string(VALID_JSON)

func test_validate_accepts_a_well_formed_set(t) -> void:
	t.expect_eq(ContentLoader.validate(_valid_data()), "", "")

func test_validate_rejects_ids_that_are_not_safe_file_names(t) -> void:
	for bad_id in ["../evil", "a/b", "Has Spaces", "", "ä"]:
		var data := _valid_data()
		data["id"] = bad_id
		t.expect_eq(ContentLoader.validate(data), "invalid_set_id", "id '%s' must be rejected" % bad_id)

func test_validate_rejects_oversized_and_malformed_content(t) -> void:
	var data := _valid_data()
	data["groups"][0]["members"]["text_de"] = "x".repeat(ContentLoader.MAX_TEXT_LENGTH + 1)
	t.expect_eq(ContentLoader.validate(data), "invalid_group_member", "an overlong text must be rejected")
	data = _valid_data()
	data["groups"][0]["members"] = "not a dictionary"
	t.expect_eq(ContentLoader.validate(data), "malformed_group", "members must be a dictionary")
	data = _valid_data()
	data["name"] = "   "
	t.expect_eq(ContentLoader.validate(data), "invalid_set_name", "a blank name must be rejected")

func test_make_id_turns_a_typed_name_into_a_valid_id(t) -> void:
	t.expect_eq(ContentLoader.make_id("Meine Tiere!"), "meine_tiere", "")
	t.expect_eq(ContentLoader.make_id("  ÄÖÜ  "), "set", "a name without any usable character still needs an id")
	t.expect_true(ContentLoader.is_valid_id(ContentLoader.make_id("x".repeat(300))), "an overlong name must still give a valid id")

func test_save_and_delete_round_trip(t) -> void:
	var set := ContentSet.from_dict(_valid_data())
	t.expect_eq(ContentLoader.save_to_directory(set, "user://test_sets/"), "", "saving must create the directory if needed")
	var loaded: Dictionary = ContentLoader.load_from_file("user://test_sets/s.json")
	t.expect_true(loaded.has("set"), "a saved set must load again")
	t.expect_eq(ContentLoader.delete_from_directory("s", "user://test_sets/"), "", "")
	t.expect_eq(ContentLoader.delete_from_directory("s", "user://test_sets/"), "file_not_found", "deleting twice must report it")
	DirAccess.remove_absolute("user://test_sets/")
