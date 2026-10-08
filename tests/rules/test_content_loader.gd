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
