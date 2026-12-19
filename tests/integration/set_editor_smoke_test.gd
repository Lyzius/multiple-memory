## Real smoke test for the set editor, through the actual main.tscn and a
## real MultipleMemoryServer on a local port: a set saved "Lokal" lands on this
## device only, a set saved to the "Server" needs the server's password
## and then shows up in the server's public catalog, saving leads straight
## back to the start screen, and both kinds can be deleted again. Cleans
## up everything it writes.
##   godot --headless --path . --script res://tests/integration/set_editor_smoke_test.gd
extends SceneTree

const PORT := 9097
const TEST_SET_NAME := "Test Editor Set Tmp"
const TEST_SET_ID := "test_editor_set_tmp"
const SERVER_PASSWORD := "smoke-test-password"
const SERVER_DIR := "user://test_server_content/"
const SETTINGS_PATH := "user://test_settings.cfg"
const PICTURE_PATH := "user://test_picture.png"
const WAIT_TIMEOUT_MS := 8000

var server: MultipleMemoryServer
var main: GameApp
var editor: SetEditorView

func _initialize() -> void:
	var ok: bool = await _run()
	_clean_up()
	print("PASS" if ok else "FAIL: see above")
	quit(0 if ok else 1)

func _process(_delta: float) -> bool:
	if server != null:
		server.poll()
	return false

func _fail(message: String) -> bool:
	print("FAIL: %s" % message)
	return false

func _wait_until(predicate: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + WAIT_TIMEOUT_MS
	while Time.get_ticks_msec() < deadline:
		if predicate.call():
			return true
		await process_frame
	return predicate.call()

func _clean_up() -> void:
	ContentLoader.delete_from_directory(TEST_SET_ID, ContentLibrary.LOCAL_DIR)
	for file_name in [TEST_SET_ID + ".json", "beispiel.json", ContentLibrary.SEEDED_MARKER]:
		DirAccess.remove_absolute(SERVER_DIR.path_join(file_name))
	DirAccess.remove_absolute(SERVER_DIR)
	DirAccess.remove_absolute(SETTINGS_PATH)
	DirAccess.remove_absolute(PICTURE_PATH)

func _server_has_set(set_id: String = TEST_SET_ID) -> bool:
	for set in server.catalog.get_sets():
		if set.id == set_id:
			return true
	return false

func _picker_index(item_text: String) -> int:
	for i in range(editor._picker.item_count):
		if editor._picker.get_item_text(i) == item_text:
			return i
	return -1

func _pick(item_text: String) -> void:
	var index := _picker_index(item_text)
	editor._picker.select(index)
	editor._picker.item_selected.emit(index)

## From the start screen into the editor, the way a click does it.
func _open_editor() -> bool:
	main.edit_sets_button.pressed.emit()
	return editor.visible and not main.lobby.visible

func _back_on_start_screen() -> bool:
	return main.lobby.visible and not editor.visible

## Text into a field the way typing does it - with the change signal a
## plain assignment would not send.
func _type(field: LineEdit, text: String) -> void:
	field.text = text
	field.text_changed.emit(text)

## Two picture files as a user would pick them in the file dialog (which
## itself is the operating system's and can't be driven from here).
func _fill_form() -> void:
	_type(editor._name_edit, TEST_SET_NAME)
	var rows: Array = editor._groups_box.get_children()
	var texts := ["Test", "Mikroskop"]
	for i in range(2):
		var picture := Image.create_empty(400, 300, false, Image.FORMAT_RGB8)
		picture.fill(Color(0.3 + 0.4 * i, 0.5, 0.7))
		picture.save_png(PICTURE_PATH)
		editor._set_cell_picture_from_file(rows[i].get_child(1), PICTURE_PATH)
		_type(rows[i].get_child(0), texts[i])

func _run() -> bool:
	_clean_up()
	ContentLibrary.seed_examples(SERVER_DIR)
	var no_sets: Array[ContentSet] = []
	server = MultipleMemoryServer.new(no_sets, SERVER_PASSWORD, SERVER_DIR)
	if server.start(PORT) != OK:
		return _fail("the test server could not listen on port %d" % PORT)
	var example: ContentSet = ContentLoader.load_all(ContentLibrary.EXAMPLES_DIR)[0]
	if not _server_has_set(example.id):
		return _fail("a server starting for the first time must offer the example set")

	main = load("res://client/scenes/main.tscn").instantiate()
	get_root().add_child(main)
	await process_frame
	main.lobby.server_url = "ws://127.0.0.1:%d" % PORT
	editor = main.set_editor
	editor.settings_path = SETTINGS_PATH

	var edit_button: Button = main.edit_sets_button
	if edit_button == null or not edit_button.is_visible_in_tree():
		return _fail("the Windows app must offer 'Sets bearbeiten' on the start screen")
	if not _open_editor():
		return _fail("'Sets bearbeiten' must switch to the set editor")
	if editor._groups_box.get_child_count() != SetEditorView.INITIAL_GROUPS:
		return _fail("a new set must start with a few empty group rows")

	if editor._picker.get_item_text(editor._picker.selected) != "Neues Set":
		return _fail("while creating a set the picker must read 'Neues Set'")

	# --- The top member: the groups' name or a text card, never a picture ---
	if editor._columns[0]["type"] != ContentRole.TYPE_TEXT or editor._columns[1]["type"] != ContentRole.TYPE_IMAGE:
		return _fail("a new set must start with a text on top and a picture below it")
	(editor._members_box.get_child(0).get_child(1) as SegmentedControl).select(SetEditorView.TOP_NAME)
	if editor._columns.size() != 3:
		return _fail("naming the groups must add a card member, so a group still has two cards")
	var named_row: Node = editor._groups_box.get_child(0)
	if named_row.get_child_count() != 5:
		return _fail("every group must get a cell for the added member")
	var member_fields: Array = []
	for member_row in editor._members_box.get_children():
		member_fields.append(member_row.get_child(0))
	for field in member_fields:
		if field.placeholder_text != "":
			return _fail("member name fields have no placeholder - the heading above says what they are")
	# Tab in a member's name field leads to the next member's, Shift+Tab back.
	var member_tab := InputEventKey.new()
	member_tab.keycode = KEY_TAB
	member_tab.pressed = true
	member_fields[0].grab_focus()
	member_fields[0].gui_input.emit(member_tab)
	if root.gui_get_focus_owner() != member_fields[1]:
		return _fail("Tab in a member's name field must lead to the next member's name field")
	member_tab.shift_pressed = true
	member_fields[1].gui_input.emit(member_tab)
	if root.gui_get_focus_owner() != member_fields[0]:
		return _fail("Shift+Tab must lead back to the member above")
	# Enter in the last member's name adds a member and goes on in its name;
	# anywhere above it does nothing of the kind.
	member_fields[0].text_submitted.emit("")
	if editor._columns.size() != 3:
		return _fail("Enter must only add a member from the last one")
	member_fields[2].text_submitted.emit("")
	var last_member: Node = editor._members_box.get_child(editor._members_box.get_child_count() - 1)
	if editor._columns.size() != 4 or root.gui_get_focus_owner() != last_member.get_child(0):
		return _fail("Enter in the last member's name must add a member and focus its name field")
	(last_member.get_child(5) as Button).pressed.emit()
	if editor._columns.size() != 3:
		return _fail("the member added by Enter must be removable again")
	_type(editor._name_edit, TEST_SET_NAME)
	_type(named_row.get_child(0), "Mikroskop")
	var named_picture := Image.create_empty(400, 300, false, Image.FORMAT_RGB8)
	named_picture.fill(Color(0.3, 0.5, 0.7))
	named_picture.save_png(PICTURE_PATH)
	editor._set_cell_picture_from_file(named_row.get_child(1), PICTURE_PATH)
	_type(named_row.get_child(2), "Vergrößerung")
	var named_set: ContentSet = editor._build_set()["set"]
	if not named_set.first_role_is_group_name or named_set.groups[0].name != "Mikroskop":
		return _fail("the name member's entry must name the group")
	var named_game: Dictionary = MemoryRules.start_game(named_set, named_set.card_role_ids(), {"mode": "all"}, [1, 2], {}, 1)
	if not named_game.has("state") or named_game["state"].cards.size() != 2:
		return _fail("the name member must not be dealt as a card")
	# Duplicating a member: a copy right below it, entries included.
	(editor._members_box.get_child(1).get_child(4) as Button).pressed.emit()
	if editor._columns.size() != 4 or editor._columns[2]["type"] != ContentRole.TYPE_IMAGE \
			or editor._picture_button(named_row.get_child(2)).icon == null or (named_row.get_child(3) as LineEdit).text != "Vergrößerung":
		return _fail("duplicating a member must add a copy right below it, with what the groups entered")
	(editor._members_box.get_child(0).get_child(1) as SegmentedControl).select(ContentRole.TYPE_TEXT)
	if editor._build_set()["set"].first_role_is_group_name or editor._columns.size() != 4:
		return _fail("switched to 'Text', the top member must be a card member like any other again")
	if not (editor._members_box.get_child(1).get_child(2) as Button).disabled or not (editor._members_box.get_child(0).get_child(3) as Button).disabled:
		return _fail("no picture may move up to the top")
	editor._start_new_set()
	if editor._columns.size() != 2 or editor._first_is_name:
		return _fail("a new set must start without a name member")

	# --- The example is one of the server's sets, like any other there ---
	var example_item := SetEditorView.SERVER_NAME_FORMAT % example.name
	if not await _wait_until(func(): return _picker_index(example_item) != -1):
		return _fail("the example set must be listed among the server's sets")
	_pick(example_item)
	if not await _wait_until(func(): return editor._groups_box.get_child_count() == example.groups.size() \
			and editor._picture_button(editor._groups_box.get_child(0).get_child(1)).icon != null):
		return _fail("opening the example set must show its groups with their pictures, below the text on top")
	if editor._group_count_label.text != "%d Gruppen" % example.groups.size():
		return _fail("below 'Gruppe hinzufügen' the number of groups must be shown, is '%s'" % editor._group_count_label.text)
	if editor._member_count_label.text != "%d Mitglieder" % editor._columns.size():
		return _fail("below 'Mitglied hinzufügen' the number of members must be shown, is '%s'" % editor._member_count_label.text)
	editor._add_group()
	if editor._group_count_label.text != "%d Gruppen" % (example.groups.size() + 1):
		return _fail("an added group must count at once")
	var counted_row: Node = editor._groups_box.get_child(editor._groups_box.get_child_count() - 1)
	(counted_row.get_child(counted_row.get_child_count() - 1) as Button).pressed.emit()
	if editor._group_count_label.text != "%d Gruppen" % example.groups.size():
		return _fail("a removed group must no longer count")
	if editor._delete_button.disabled:
		return _fail("the example set must be deletable like any other")
	# Nothing changed yet, nothing to save: the button is greyed out until
	# the form differs from what is stored - and again once it no longer does.
	if not editor._save_button.disabled:
		return _fail("an opened, unchanged set must grey out 'Speichern'")
	_type(editor._name_edit, example.name + "!")
	if editor._save_button.disabled:
		return _fail("the example set must be changeable like any other")
	_type(editor._name_edit, example.name)
	if not editor._save_button.disabled:
		return _fail("a change taken back must grey out 'Speichern' again")
	_pick(SetEditorView.NEW_SET_ITEM)

	# --- A form without a name can't be saved: the button is greyed out,
	# nothing pops up. The name is all that is asked for. ---
	var local_path := ContentLibrary.LOCAL_DIR.path_join(TEST_SET_ID + ".json")
	if not editor._save_button.disabled or editor._status_label.text != "" or editor._save_button.tooltip_text != "":
		return _fail("an empty form must grey out 'Speichern' without any message or tooltip")
	editor._save_button.pressed.emit()
	if FileAccess.file_exists(local_path) or not editor.visible:
		return _fail("a form without a name must not be saved")
	_type(editor._name_edit, TEST_SET_NAME)
	if editor._save_button.disabled:
		return _fail("a name alone must be enough to save")
	var name_only: Dictionary = editor._build_set()
	if not name_only.has("set") or ContentLoader.validate(name_only["set"].to_dict()) != "" or name_only["set"].is_playable():
		return _fail("a set with nothing but a name must be storable, and not playable yet")
	await process_frame
	await process_frame
	var member_name_field: LineEdit = editor._members_box.get_child(0).get_child(0)
	if absf(editor._name_edit.size.y - member_name_field.size.y) > 0.5:
		return _fail("the set name's field must be as high as a member's name field (%.1f vs %.1f)" % [editor._name_edit.size.y, member_name_field.size.y])

	# --- "Lokal": a private file on this device, nothing on the server,
	# and saving stays in the editor, the form now being the saved set ---
	_fill_form()
	if editor._save_button.disabled:
		return _fail("a complete form must enable 'Speichern'")
	editor._save_button.pressed.emit()
	if not FileAccess.file_exists(local_path):
		return _fail("saving locally must write %s (status: '%s')" % [local_path, editor._status_label.text])
	if not editor.visible or editor._picker.get_item_text(editor._picker.selected) != SetEditorView.LOCAL_NAME_FORMAT % TEST_SET_NAME:
		return _fail("saving must stay in the editor, with the saved set selected")
	if editor._delete_button.disabled or editor._duplicate_button.disabled or editor._status_label.text != "":
		return _fail("a set just saved must be deletable and duplicable, without any message")
	if not editor._save_button.disabled:
		return _fail("right after saving there is nothing left to save: 'Speichern' must be greyed out")
	editor.closed.emit()
	if not _back_on_start_screen():
		return _fail("'Zurück' must lead back to the start screen")
	var loaded: Dictionary = ContentLoader.load_from_file(local_path)
	if not loaded.has("set") or loaded["set"].groups.size() != 2 or loaded["set"].name != TEST_SET_NAME:
		return _fail("the saved file must be loadable and contain exactly what was entered (%s)" % loaded.get("error", ""))
	if loaded["set"].images.size() != 2:
		return _fail("each group's picture must be stored in the set")
	if _server_has_set():
		return _fail("a set saved 'Lokal' must not reach the server")

	# --- Local play offers the server's sets plus this device's private ones ---
	main.lobby.screen._alternative_buttons[GameApp.LOCAL_MODE_ID].pressed.emit()
	var content_set_option: OptionButton = main._local_set_option
	var option_index := func(item_text: String) -> int:
		for i in range(content_set_option.item_count):
			if content_set_option.get_item_text(i) == item_text:
				return i
		return -1
	if not await _wait_until(func(): return main.local_setup.visible):
		return _fail("'Lokal' must lead to the local setup once the sets are loaded")
	if option_index.call(TEST_SET_NAME) == -1:
		return _fail("a privately saved set must be selectable in the local setup, under its plain name")
	if option_index.call(example.name) == -1:
		return _fail("the local setup must offer the server's sets as soon as it appears")
	# A server set is fetched in full when the game starts.
	content_set_option.select(option_index.call(example.name))
	main.local_setup.start_button.pressed.emit()
	if not await _wait_until(func(): return main.view != null and main.view.visible):
		return _fail("starting a local game with a server set must work (status: '%s')" % main.local_setup.error_label.text)
	var local_state: MemoryGameState = (main.session as LocalSession)._room.game_state
	if local_state.cards.size() != example.groups.size() * example.roles.size():
		return _fail("the local game must be dealt from the server's set")
	main.view._board_view.card_at(0).pressed.emit()
	await create_timer(0.3).timeout
	var first_card_state: MemoryCard = local_state.cards[0]
	if first_card_state.content_type == ContentRole.TYPE_IMAGE and main.view._board_view.card_at(0).picture() == null:
		return _fail("a server set played locally must show its pictures")
	main.show_lobby()

	# --- Reopening it: rows show their pictures ---
	var local_item := SetEditorView.LOCAL_NAME_FORMAT % TEST_SET_NAME
	_open_editor()
	_pick(local_item)
	var first_row: Control = editor._groups_box.get_child(0)
	if editor._groups_box.get_child_count() != 2 or editor._picture_button(first_row.get_child(1)).icon == null:
		return _fail("reopening a saved set must show its groups with their pictures")

	# Unfinished groups don't block saving: they are stored along with
	# the rest, just not played.
	var kept_picture: Dictionary = first_row.get_child(1).get_meta("picture")
	editor._set_cell_picture(first_row.get_child(1), {})
	if editor._save_button.disabled:
		return _fail("one complete group must be enough to save, whatever the other rows look like")
	var second_row: Control = editor._groups_box.get_child(1)
	var second_picture: Dictionary = second_row.get_child(1).get_meta("picture")
	editor._set_cell_picture(second_row.get_child(1), {})
	if editor._save_button.disabled or editor._status_label.text != "":
		return _fail("unfinished groups must not block 'Speichern'")
	var draft: Dictionary = editor._build_set()
	if not draft.has("set") or draft["set"].groups.size() != 2 or draft["set"].is_playable():
		return _fail("unfinished groups must be kept in the set, without being playable")
	if ContentLoader.validate(draft["set"].to_dict()) != "" or draft["set"].groups[0].members.values() != ["Test"]:
		return _fail("an unfinished group must be stored with the entries it has")
	editor._set_cell_picture(second_row.get_child(1), second_picture)

	# --- Row layout: compact while empty, a chosen picture makes the row
	# taller without stretching what stands next to it ---
	await process_frame
	await process_frame
	var text_field: LineEdit = first_row.get_child(0)
	var compact_height: float = first_row.size.y
	if absf(compact_height - text_field.size.y) > 2.0:
		return _fail("a row without a picture must be no taller than its text field (%.0f vs %.0f)" % [compact_height, text_field.size.y])
	var empty_button: Button = editor._picture_button(first_row.get_child(1))
	if absf(empty_button.size.x - SetEditorView.PICTURE_SIZE) > 0.5:
		return _fail("an empty picture button must be as wide as one with a picture, is %s" % empty_button.size)
	if (editor._header_row.get_child(0) as Label).text != "Text" or (editor._header_row.get_child(1) as Label).text != "Bild":
		return _fail("unnamed members must be headed 'Text' / 'Bild'")
	editor._set_cell_picture(first_row.get_child(1), kept_picture)
	if not editor._save_button.disabled:
		return _fail("with the picture back the set is as it was saved: 'Speichern' must be greyed out")
	await process_frame
	await process_frame
	if absf(empty_button.size.x - empty_button.size.y) > 0.5 or empty_button.size.y < SetEditorView.PICTURE_SIZE:
		return _fail("a picture button with a picture must be a square of the same width, is %s" % empty_button.size)
	if first_row.size.y < SetEditorView.PICTURE_SIZE or absf(text_field.size.y - compact_height) > 2.0:
		return _fail("a chosen picture must make the row taller (%.0f) but leave the text field as it was (%.0f, before %.0f)" % [first_row.size.y, text_field.size.y, compact_height])
	if absf(text_field.position.y + text_field.size.y / 2.0 - first_row.size.y / 2.0) > 1.0:
		return _fail("the text field must sit vertically centered in the taller row")
	# The group list keeps room around itself, so a focused field's outline
	# is not cut off at the scroll area's top or left edge.
	var list_origin: Vector2 = editor._groups_scroll.get_global_rect().position
	var first_cell_origin: Vector2 = first_row.get_child(0).get_global_rect().position
	if first_cell_origin.x - list_origin.x < SetEditorView.FOCUS_MARGIN or first_cell_origin.y - list_origin.y < SetEditorView.FOCUS_MARGIN:
		return _fail("the first group must not touch the scroll area's top/left edge")
	if absf(editor._header_row.get_global_rect().position.x - first_cell_origin.x) > 0.5:
		return _fail("the headings must stay above their columns")
	if editor._lists.size.y < 250.0:
		return _fail("title and controls must leave most of the height to the two lists")
	var lists_middle: float = editor._lists.get_global_rect().get_center().y
	for column in [editor._members_box.get_parent(), editor._groups_column]:
		if absf((column as Control).get_global_rect().get_center().y - lists_middle) > 1.0:
			return _fail("both lists must sit vertically centered in their room")
	if absf(editor._groups_scroll.size.y - editor._groups_margin.size.y) > 1.0:
		return _fail("a short group list must be as high as its groups, not stretched")

	# --- Members: named per set, each a picture or a text, any number ---
	var members: VBoxContainer = editor._members_box
	if members.get_child_count() != 2 or not (members.get_child(0).get_child(5) as Button).disabled:
		return _fail("a pairs set must have two members, neither of them removable")
	editor._add_member_button.pressed.emit()
	if members.get_child_count() != 3 or (members.get_child(1).get_child(5) as Button).disabled:
		return _fail("adding a member must add its line and make members removable")
	for row in editor._groups_box.get_children():
		if row.get_child_count() != 5 or not row.get_child(2) is LineEdit:
			return _fail("a new member must give every group a text cell for it")
	var new_member: Control = members.get_child(2)
	(new_member.get_child(0) as LineEdit).text = "Flagge"
	(new_member.get_child(0) as LineEdit).text_changed.emit("Flagge")
	if (new_member.get_child(0) as LineEdit).placeholder_text != "" or editor._name_edit.placeholder_text != "Set-Name":
		return _fail("the set name's field says 'Set-Name', a member's name field nothing")
	if (editor._header_row.get_child(2) as Label).text != "Flagge":
		return _fail("a member's name must show as the heading above its cells")
	(new_member.get_child(1) as SegmentedControl).select(ContentRole.TYPE_IMAGE)
	for row in editor._groups_box.get_children():
		if row.get_child(2) is LineEdit or editor._picture_button(row.get_child(2)).text != SetEditorView.EMPTY_PICTURE_TEXT:
			return _fail("switching a member to 'Bild' must turn its cells into empty picture cells")
		editor._set_cell_picture_from_file(row.get_child(2), PICTURE_PATH)
	editor._save_button.pressed.emit()
	if not editor.visible or editor._status_label.text != "":
		return _fail("saving the changed set must stay in the editor (status: '%s')" % editor._status_label.text)
	editor.closed.emit()
	loaded = ContentLoader.load_from_file(local_path)
	if not loaded.has("set") or loaded["set"].roles.size() != 3 or loaded["set"].images.size() != 4:
		return _fail("a set with three members must save three roles and one picture per picture cell (%s)" % loaded.get("error", ""))
	var triple_set: ContentSet = loaded["set"]
	if triple_set.roles[2].label != "Flagge" or triple_set.roles[2].content_type != ContentRole.TYPE_IMAGE:
		return _fail("the member's name and kind must be saved with the set")
	var role_ids: Array = []
	for role in triple_set.roles:
		role_ids.append(role.id)
	var started: Dictionary = MemoryRules.start_game(triple_set, role_ids, {"mode": "all"}, [1, 2], {1: "A", 2: "B"}, 1)
	if not started.has("state") or started["state"].group_size != 3 or started["state"].cards.size() != 6:
		return _fail("the three-member set must be playable as groups of three (%s)" % started.get("error", ""))

	# Reopening it brings all three members back, and one can be removed again.
	_open_editor()
	_pick(local_item)
	if editor._columns.size() != 3 or editor._picture_button(editor._groups_box.get_child(0).get_child(2)).icon == null:
		return _fail("reopening the set must restore its third member with its pictures")
	if (editor._members_box.get_child(2).get_child(0) as LineEdit).text != "Flagge":
		return _fail("reopening the set must restore the member's name")

	# Switching members to text empties their cells; the set can still
	# be saved as it is.
	(editor._members_box.get_child(1).get_child(1) as SegmentedControl).select(ContentRole.TYPE_TEXT)
	(editor._members_box.get_child(2).get_child(1) as SegmentedControl).select(ContentRole.TYPE_TEXT)
	if editor._save_button.disabled or editor._status_label.text != "":
		return _fail("groups missing entries must not block 'Speichern'")
	for i in [1, 2]:
		_type(editor._groups_box.get_child(0).get_child(i), "nur Text")
	if editor._save_button.disabled:
		return _fail("which kinds of members a set has must not matter for saving")
	# Members can be moved: the third one up to second place, its column
	# and what the groups entered for it along with it.
	_type(editor._groups_box.get_child(0).get_child(2), "wandert mit")
	# Tab in a text field leads down its column, Shift+Tab back up.
	var upper_field: LineEdit = editor._groups_box.get_child(0).get_child(2)
	var lower_field: LineEdit = editor._groups_box.get_child(1).get_child(2)
	var tab := InputEventKey.new()
	tab.keycode = KEY_TAB
	tab.pressed = true
	upper_field.grab_focus()
	upper_field.gui_input.emit(tab)
	if root.gui_get_focus_owner() != lower_field:
		return _fail("Tab in a group's text field must lead to the same member's field in the next group")
	tab.shift_pressed = true
	lower_field.gui_input.emit(tab)
	if root.gui_get_focus_owner() != upper_field:
		return _fail("Shift+Tab must lead back up the column")
	# Enter in the last group's text field adds a group and goes on there;
	# anywhere above it does nothing of the kind.
	var groups_before: int = editor._groups_box.get_child_count()
	upper_field.text_submitted.emit(upper_field.text)
	if editor._groups_box.get_child_count() != groups_before:
		return _fail("Enter must only add a group from the last one")
	var last_field: LineEdit = editor._groups_box.get_child(groups_before - 1).get_child(2)
	last_field.text_submitted.emit(last_field.text)
	if editor._groups_box.get_child_count() != groups_before + 1 or root.gui_get_focus_owner() != editor._groups_box.get_child(groups_before).get_child(2):
		return _fail("Enter in the last group's text field must add a group and focus the same member's field in it")
	var added_row: Node = editor._groups_box.get_child(groups_before)
	editor._groups_box.remove_child(added_row)
	added_row.free()
	(editor._members_box.get_child(2).get_child(2) as Button).pressed.emit()
	if editor._columns[1]["name"] != "Flagge" or (editor._members_box.get_child(1).get_child(0) as LineEdit).text != "Flagge":
		return _fail("moving a member up must swap it with the one above")
	if (editor._groups_box.get_child(0).get_child(1) as LineEdit).text != "wandert mit" or (editor._header_row.get_child(1) as Label).text != "Flagge":
		return _fail("a moved member must take its column - heading and entries - with it")
	if not (editor._members_box.get_child(0).get_child(2) as Button).disabled or not (editor._members_box.get_child(2).get_child(3) as Button).disabled:
		return _fail("the first member can't move up, the last one can't move down")

	(editor._members_box.get_child(1).get_child(5) as Button).pressed.emit()
	if editor._columns.size() != 2 or editor._groups_box.get_child(0).get_child_count() != 4:
		return _fail("removing a member must remove its cell from every group")

	# --- Duplicating: the form becomes a new, unsaved set under its own name ---
	if editor._duplicate_button.disabled:
		return _fail("an opened set must be duplicable")
	editor._duplicate_button.pressed.emit()
	if editor._picker.selected != 0 or editor._name_edit.text != TEST_SET_NAME + " Kopie":
		return _fail("duplicating must turn the form into a new set named '... Kopie', got '%s'" % editor._name_edit.text)
	if not editor._duplicate_button.disabled or not editor._delete_button.disabled:
		return _fail("an unsaved copy can be neither duplicated nor deleted")
	if editor._id_for(editor._name_edit.text) == TEST_SET_ID or not FileAccess.file_exists(local_path):
		return _fail("the copy must get an id of its own and leave the original untouched")

	# --- "Server": the set stays on this device and is put on the server
	# as well - which needs the right password ---
	_pick(local_item)
	if editor._password_edit.visible:
		return _fail("a set that is on this device only must not ask for the server password")
	editor._storage.select(SetEditorView.STORAGE_SERVER)
	if not editor._password_edit.visible:
		return _fail("choosing 'Server' must ask for the server password")
	if editor._save_button.disabled:
		return _fail("choosing 'Server' for a local set must leave something to save")
	_type(editor._password_edit, "wrong")
	editor._save_button.pressed.emit()
	if not await _wait_until(func(): return editor._status_label.text == SetEditorView.ERROR_MESSAGES["invalid_token"]):
		return _fail("a wrong password must be reported, got '%s'" % editor._status_label.text)
	if _server_has_set() or not editor.visible:
		return _fail("a wrong password must not change the server's catalog or leave the editor")

	_type(editor._password_edit, SERVER_PASSWORD)
	editor._save_button.pressed.emit()
	if not await _wait_until(func(): return _server_has_set()):
		return _fail("with the right password the set must appear in the server's catalog (status: '%s')" % editor._status_label.text)
	if not await _wait_until(func(): return editor._picker.get_item_text(editor._picker.selected) == SetEditorView.SERVER_NAME_FORMAT % TEST_SET_NAME):
		return _fail("after a successful upload the editor must stay open with the set selected, listed as the server's")
	if not editor.visible or editor._status_label.text != "":
		return _fail("a successful upload must stay in the editor, without a message (status: '%s')" % editor._status_label.text)
	if not FileAccess.file_exists(local_path) or _picker_index(local_item) != -1:
		return _fail("a set put on the server must stay on this device, and be listed once - not as a second set")
	if not await _wait_until(func(): return editor._save_button.disabled):
		return _fail("right after the upload there is nothing left to save")
	# Where sets are offered for play it appears once too, as the server's.
	var play_names: Array = []
	for choice in await main._load_set_choices():
		play_names.append(choice["name"])
	if play_names.count(TEST_SET_NAME) != 1:
		return _fail("a set that is on the server too must be offered for play once, got %s" % [play_names])
	editor.closed.emit()
	if not FileAccess.file_exists(SERVER_DIR.path_join(TEST_SET_ID + ".json")):
		return _fail("the server must persist an uploaded set so it survives a restart")
	var restarted := MultipleMemoryServer.new(no_sets, SERVER_PASSWORD, SERVER_DIR)
	var survived := false
	for set in restarted.catalog.get_sets():
		if set.id == TEST_SET_ID:
			survived = true
	if not survived:
		return _fail("a freshly started server must load the uploaded set again")

	# --- Server sets, the example among them, are listed for editing ---
	var server_item := SetEditorView.SERVER_NAME_FORMAT % TEST_SET_NAME
	_open_editor()
	if not await _wait_until(func(): return _picker_index(server_item) != -1):
		return _fail("the editor must list the uploaded set as '%s'" % server_item)
	# Picking a server set fetches it in full, pictures included.
	_pick(server_item)
	if not await _wait_until(func(): return editor._groups_box.get_child_count() == 2 \
			and editor._picture_button(editor._groups_box.get_child(1).get_child(1)).icon != null):
		return _fail("picking a server set must load its groups with their pictures (status: '%s')" % editor._status_label.text)

	# --- "Lokal" again takes the set off the server, and only that ---
	if not editor._password_edit.visible:
		return _fail("a set that is on the server must ask for the password, whatever the switch says")
	editor._storage.select(SetEditorView.STORAGE_LOCAL)
	if editor._save_button.disabled or not editor._password_edit.visible:
		return _fail("switching a server set to 'Lokal' must leave something to save, and still need the password")
	editor._save_button.pressed.emit()
	if not await _wait_until(func(): return not _server_has_set()):
		return _fail("saving a server set as 'Lokal' must take it off the server (status: '%s')" % editor._status_label.text)
	if FileAccess.file_exists(SERVER_DIR.path_join(TEST_SET_ID + ".json")):
		return _fail("taking a set off the server must also remove its file there")
	if not await _wait_until(func(): return editor._picker.get_item_text(editor._picker.selected) == local_item):
		return _fail("a set taken off the server must be listed as private again")
	if not FileAccess.file_exists(local_path) or _picker_index(server_item) != -1:
		return _fail("taking a set off the server must leave it on this device, listed once")

	# --- Deleting: asked about first, nothing happens unless that is
	# confirmed - and then the set is gone everywhere it was stored ---
	editor._storage.select(SetEditorView.STORAGE_SERVER)
	editor._save_button.pressed.emit()
	if not await _wait_until(func(): return _server_has_set() and editor._save_button.disabled):
		return _fail("the set must be on the server again (status: '%s')" % editor._status_label.text)
	editor._delete_button.pressed.emit()
	if ConfirmDialog.open_dialog == null:
		return _fail("'Löschen' must ask before it deletes")
	ConfirmDialog.open_dialog.cancel()
	await create_timer(0.3).timeout
	if ConfirmDialog.open_dialog != null or not _server_has_set() or not FileAccess.file_exists(local_path):
		return _fail("cancelling the question must close it and delete nothing")
	editor._delete_button.pressed.emit()
	ConfirmDialog.open_dialog.confirm()
	if not await _wait_until(func(): return not _server_has_set() and not FileAccess.file_exists(local_path)):
		return _fail("deleting must remove the set from the server and from this device (status: '%s')" % editor._status_label.text)
	if editor._status_label.text != "":
		return _fail("a deleted set must not be announced, got '%s'" % editor._status_label.text)

	# A set saved without any group opens with empty rows, like a new one.
	var no_groups: Array[ContentGroup] = []
	editor._load_entry({"set": ContentSet.new("leer", "Leer", example.roles, no_groups), "local": true, "on_server": false, "complete": true})
	if editor._groups_box.get_child_count() != SetEditorView.INITIAL_GROUPS or editor._build_set()["set"].groups.size() != 0:
		return _fail("a set without groups must open with %d empty rows" % SetEditorView.INITIAL_GROUPS)

	# --- Filling with an AI chat's answer: the empty rows go, the answer's
	# groups come in, and their pictures follow one by one ---
	var a_picture: Dictionary = example.images.values()[0]
	editor.image_fetcher = func(term: String) -> Dictionary:
		return {"image": a_picture} if term != "nichts" else {"error": WikimediaImages.ERROR_NOT_FOUND}
	var keys := AiSetPrompt.member_keys(editor._columns, editor._first_is_name)
	var image_column := -1
	for i in range(editor._columns.size()):
		if editor._columns[i]["type"] == ContentRole.TYPE_IMAGE:
			image_column = i
			break
	var answer_groups: Array = []
	for group_name in ["Eins", "Zwei"]:
		var entry := {}
		for i in range(keys.size()):
			entry[keys[i]] = (("nichts" if group_name == "Zwei" else "etwas") if i == image_column else "%s %d" % [group_name, i])
		entry["Schwierigkeit"] = 1 if group_name == "Eins" else 3
		answer_groups.append(entry)
	if editor.fill_from_answer("Kein JSON hier") == "":
		return _fail("an answer without JSON must be reported")
	var fill_error := editor.fill_from_answer("Hier:\n```json\n%s\n```" % JSON.stringify({"gruppen": answer_groups}))
	if fill_error != "":
		return _fail("a well-formed answer must be taken, got '%s'" % fill_error)
	await process_frame
	if editor._groups_box.get_child_count() != 2:
		return _fail("the answer's groups must replace the empty rows, got %d rows" % editor._groups_box.get_child_count())
	var first_filled: Node = editor._groups_box.get_child(0)
	var text_column := 1 if image_column == 0 else 0
	if (first_filled.get_child(text_column) as LineEdit).text != "Eins %d" % text_column:
		return _fail("the answer's texts must be in the rows")
	if not await _wait_until(func(): return editor._status_label.text.contains("1 von 2 Bildern")):
		return _fail("the pictures must be fetched and counted, status: '%s'" % editor._status_label.text)
	if (first_filled.get_child(image_column).get_meta("picture") as Dictionary).is_empty():
		return _fail("a found picture must be in its cell")
	var second_filled: Node = editor._groups_box.get_child(1)
	if not (second_filled.get_child(image_column).get_meta("picture") as Dictionary).is_empty():
		return _fail("a picture not found must leave its cell empty")

	# --- An answer naming a group the form has completes that group's
	# empty fields, and leaves what is filled in as it is ---
	var known: Dictionary = editor._known_groups()
	if known["complete"] != ["Eins 0"] or known["incomplete"].size() != 1 or known["incomplete"][0][0] != "Zwei 0":
		return _fail("the chat must be told which groups are complete and which are not: %s" % known)
	# The level came along; a click goes on to the next, and it is saved.
	if editor._difficulty_of(first_filled) != GroupDifficulty.EASY or editor._difficulty_of(second_filled) != GroupDifficulty.HARD:
		return _fail("the answer's levels must be in the rows")
	editor._difficulty_button(first_filled).pressed.emit()
	editor._name_edit.text = "Stufen"
	if editor._build_set()["set"].groups[0].difficulty != GroupDifficulty.MEDIUM:
		return _fail("a click must raise the level, and the set must hold it")
	var completion := {"Schwierigkeit": 1}
	for i in range(keys.size()):
		completion[keys[i]] = ("anders" if i == image_column else ("zwei 0" if i == 0 else "geändert"))
	if editor.fill_from_answer(JSON.stringify({"gruppen": [completion]})) != "":
		return _fail("a completing answer must be taken")
	if editor._groups_box.get_child_count() != 2:
		return _fail("completing a group must not add a row for it, got %d rows" % editor._groups_box.get_child_count())
	if not await _wait_until(func(): return not (second_filled.get_child(image_column).get_meta("picture") as Dictionary).is_empty()):
		return _fail("the missing picture must be fetched for the group, status: '%s'" % editor._status_label.text)
	if editor._status_label.text != "":
		return _fail("when everything worked nothing is to be said, got '%s'" % editor._status_label.text)

	if editor._difficulty_of(second_filled) != GroupDifficulty.HARD:
		return _fail("a level given before must stay as it was")

	# --- "Bildsuche abbrechen": nothing more comes, and it says what came ---
	editor.image_fetcher = func(_term: String) -> Dictionary:
		await create_timer(0.5).timeout
		return {"image": a_picture}
	var slow_groups: Array = []
	for group_name in ["Drei", "Vier"]:
		var slow := {}
		for i in range(keys.size()):
			slow[keys[i]] = ("etwas" if i == image_column else "%s %d" % [group_name, i])
		slow_groups.append(slow)
	if editor.fill_from_answer(JSON.stringify({"gruppen": slow_groups})) != "":
		return _fail("a second answer must be taken")
	await process_frame
	if editor._ai_button.text != SetEditorView.CANCEL_PICTURES_BUTTON:
		return _fail("while pictures are fetched they must be cancellable")
	editor._ai_button.pressed.emit()
	await create_timer(1.2).timeout
	if editor._ai_button.text != SetEditorView.AI_FILL_BUTTON or not editor._status_label.text.begins_with("Bildsuche abgebrochen. 0 von 2 Bildern"):
		return _fail("cancelling must end the search and say so, status: '%s'" % editor._status_label.text)
	var last_row: Node = editor._groups_box.get_child(editor._groups_box.get_child_count() - 1)
	if not (last_row.get_child(image_column).get_meta("picture", {}) as Dictionary).is_empty():
		return _fail("no picture may come after cancelling")
	if (second_filled.get_child(image_column).get_meta("picture") as Dictionary).is_empty():
		return _fail("the completed group must have its picture now")
	if (second_filled.get_child(0) as LineEdit).text != "Zwei 0":
		return _fail("a field filled in before must stay as it was")

	# --- Nothing in the app shows a hint on hovering ---
	for control in root.find_children("*", "Control", true, false):
		if (control as Control).tooltip_text != "":
			return _fail("no field may show a hint on hovering, '%s' does" % control.tooltip_text)

	# --- A full group list gives way to the password field and to messages:
	# the buttons move up, nothing is pushed out of the window ---
	editor._on_storage_selected(SetEditorView.STORAGE_LOCAL)
	for i in range(40):
		editor._add_group()
	for i in range(5):
		await process_frame
	var page_bottom: float = editor.size.y - GameScreen.BOTTOM_PADDING
	var buttons_before: float = editor._save_button.global_position.y
	var list_before: float = editor._groups_scroll.size.y
	editor._on_storage_selected(SetEditorView.STORAGE_SERVER)
	for i in range(5):
		await process_frame
	if not editor._password_edit.visible:
		return _fail("a set for the server must ask for the password")
	if editor._save_button.global_position.y > buttons_before + 1.0:
		return _fail("the password field must not push the buttons down: %s -> %s" % [buttons_before, editor._save_button.global_position.y])
	if editor._groups_scroll.size.y >= list_before:
		return _fail("a full list must make room for the password field")
	editor._status_label.text = "Eine Meldung\nmit zwei Zeilen"
	for i in range(5):
		await process_frame
	if editor._status_label.get_rect().end.y + editor._box.position.y > page_bottom + 1.0:
		return _fail("a message under the buttons must stay in the window")
	return true
