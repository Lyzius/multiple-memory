## Real smoke test for the hidden content-set editor: enters the unlock
## name/color combo, opens the editor, fills in one group, saves, and
## verifies the file actually landed on disk and the set becomes
## selectable - then cleans the test file back up.
##   godot --headless --path . --script res://tests/integration/set_editor_smoke_test.gd
extends SceneTree

const TEST_SET_ID := "test_editor_set_tmp"

func _initialize() -> void:
	var ok := true
	var test_file_path := "res://assets/content/%s.json" % TEST_SET_ID

	var scene: PackedScene = load("res://client/scenes/main.tscn")
	var main: Control = scene.instantiate()
	get_root().add_child(main)
	await process_frame

	var unlock_button: Button = main.get_node("SetupPanel/EditorUnlockButton")
	if unlock_button.visible:
		print("FAIL: the editor unlock button must be hidden by default")
		ok = false

	var first_row: Dictionary = main._player_rows[0]
	var name_field: LineEdit = first_row["name"]
	var color_picker: PlayerColorPicker = first_row["color"]
	name_field.text = "Lyzius"
	var yellow_index: int = GameColors.PLAYER_COLOR_NAMES.find("Gelb")
	# Pick the color the way a click on the picker's list entry would.
	var color_list: VBoxContainer = color_picker._list_panel.get_child(0)
	(color_list.get_child(yellow_index) as Button).pressed.emit()

	if not unlock_button.visible:
		print("FAIL: entering the unlock name+color combo must reveal the editor button")
		ok = false

	unlock_button.pressed.emit()

	var editor_panel: Control = main.get_node("SetEditorPanel")
	var setup_panel: Control = main.get_node("SetupPanel")
	if not editor_panel.visible or setup_panel.visible:
		print("FAIL: pressing the unlock button must switch to the set editor panel")
		ok = false

	var add_group_button: Button = main.get_node("SetEditorPanel/AddGroupButton")
	add_group_button.pressed.emit()

	var groups_box: VBoxContainer = main.get_node("SetEditorPanel/GroupsBox")
	if groups_box.get_child_count() != 1:
		print("FAIL: adding a group must create exactly one row")
		ok = false
	else:
		var row: HBoxContainer = groups_box.get_child(0)
		(row.get_meta("id_field") as LineEdit).text = "testgroup"
		(row.get_meta("name_field") as LineEdit).text = "Testgruppe"
		(row.get_meta("image_field") as LineEdit).text = "🧪"
		(row.get_meta("text_field") as LineEdit).text = "Test"

	main.get_node("SetEditorPanel/IdAndName/SetIdField").text = TEST_SET_ID
	main.get_node("SetEditorPanel/IdAndName/SetNameField").text = "Test-Editor-Set"

	var save_button: Button = main.get_node("SetEditorPanel/SaveButton")
	save_button.pressed.emit()

	if not FileAccess.file_exists(test_file_path):
		print("FAIL: saving must write %s" % test_file_path)
		ok = false
	else:
		var loaded: Dictionary = ContentLoader.load_from_file(test_file_path)
		if not loaded.has("set"):
			print("FAIL: the saved file must itself be loadable by ContentLoader: %s" % loaded.get("error"))
			ok = false
		else:
			var set: ContentSet = loaded["set"]
			if set.groups.size() != 1 or set.groups[0].id != "testgroup":
				print("FAIL: the saved set must contain exactly the one group that was filled in")
				ok = false

	var found_in_dropdown := false
	for s in main._available_sets:
		if s.id == TEST_SET_ID:
			found_in_dropdown = true
	if not found_in_dropdown:
		print("FAIL: after saving, the new set must be among the available sets")
		ok = false

	# Clean up so repeated runs don't accumulate files in the project.
	if FileAccess.file_exists(test_file_path):
		DirAccess.open("res://assets/content/").remove("%s.json" % TEST_SET_ID)

	print("PASS" if ok else "FAIL: see above")
	quit(0 if ok else 1)
