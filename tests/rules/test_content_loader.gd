## Uses Godot's writable user:// directory as scratch space for fixture
## files - real FileAccess/DirAccess calls, no mocking.
extends RefCounted

const VALID_JSON := '{"id":"s","name":"S","roles":[{"id":"image_1","content_type":"image","label":"Bild"},{"id":"text_de","content_type":"text","label":"Text"}],"groups":[{"id":"dog","name":"Hund","members":{"image_1":"dog_picture","text_de":"Hund"}}],"images":{"dog_picture":{"format":"png","data":"AAAA"}}}'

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

func test_a_picture_must_be_one_of_the_sets_own_pictures(t) -> void:
	for stand_in in ["🐶", "res://dog.png", "Hund"]:
		var data := _valid_data()
		data["groups"][0]["members"]["image_1"] = stand_in
		t.expect_eq(ContentLoader.validate(data), "image_member_must_reference_an_image", "'%s' must not pass as a picture" % stand_in)

func test_validate_rejects_broken_or_oversized_pictures(t) -> void:
	var data := _valid_data()
	data["images"]["dog_picture"]["format"] = "gif"
	t.expect_eq(ContentLoader.validate(data), "malformed_image", "only jpg and png are stored")
	data = _valid_data()
	data["images"]["dog_picture"]["data"] = "A".repeat(ContentLoader.MAX_IMAGE_BASE64 + 1)
	t.expect_eq(ContentLoader.validate(data), "image_too_large", "")
	data = _valid_data()
	for i in range(9):
		data["images"]["extra_%d" % i] = {"format": "jpg", "data": "A".repeat(ContentLoader.MAX_IMAGE_BASE64)}
	t.expect_eq(ContentLoader.validate(data), "set_images_too_large", "all pictures of a set together are limited too")

func test_pictures_are_shrunk_and_survive_the_round_trip(t) -> void:
	var big := Image.create_empty(800, 400, false, Image.FORMAT_RGB8)
	big.fill(Color(0.2, 0.6, 0.9))
	var encoded: Dictionary = ContentImages.from_image(big)
	t.expect_true(encoded.has("image"), "a plain picture must encode")
	t.expect_eq(encoded["image"]["format"], ContentImages.FORMAT_JPG, "a picture without transparency is stored as JPEG")
	var texture := ContentImages.to_texture(encoded["image"])
	t.expect_true(texture != null, "an encoded picture must decode again")
	t.expect_eq(texture.get_width(), ContentImages.MAX_EDGE, "the longer edge is shrunk to the maximum")
	t.expect_eq(texture.get_height(), ContentImages.MAX_EDGE / 2, "the aspect ratio is kept")

	var see_through := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	see_through.fill(Color(1, 0, 0, 0.5))
	t.expect_eq(ContentImages.from_image(see_through)["image"]["format"], ContentImages.FORMAT_PNG, "transparency is kept as PNG")
	t.expect_eq(ContentImages.to_texture({"format": "jpg", "data": "not a picture"}), null, "broken data must give null, not crash")

func test_a_set_keeps_its_pictures_through_to_dict_and_from_dict(t) -> void:
	var set := ContentSet.from_dict(_valid_data())
	t.expect_true(set.images.has("dog_picture"), "")
	t.expect_eq(ContentSet.from_dict(set.to_dict()).images, set.images, "")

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
