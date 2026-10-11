## Real smoke test for the set editor, through the actual main.tscn and a
## real GameServer on a local port: a set saved "Nur lokal" lands on this
## device only, a set saved "Auf dem Server" needs the server's password
## and then shows up in the server's public catalog, and both can be
## deleted again. Cleans up everything it writes.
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

var server: GameServer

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
	ContentLoader.delete_from_directory(TEST_SET_ID, SERVER_DIR)
	DirAccess.remove_absolute(SERVER_DIR)
	DirAccess.remove_absolute(SETTINGS_PATH)
	DirAccess.remove_absolute(PICTURE_PATH)

func _server_has_set() -> bool:
	for set in server.room_manager.get_content_sets():
		if set.id == TEST_SET_ID:
			return true
	return false

func _picker_index(editor: SetEditorView, item_text: String) -> int:
	for i in range(editor._picker.item_count):
		if editor._picker.get_item_text(i) == item_text:
			return i
	return -1

func _pick(editor: SetEditorView, item_text: String) -> void:
	var index := _picker_index(editor, item_text)
	editor._picker.select(index)
	editor._picker.item_selected.emit(index)

## Two picture files as a user would pick them in the file dialog (which
## itself is the operating system's and can't be driven from here).
func _fill_form(editor: SetEditorView) -> void:
	editor._name_edit.text = TEST_SET_NAME
	var rows: Array = editor._groups_box.get_children()
	var texts := ["Test", "Mikroskop"]
	for i in range(2):
		var picture := Image.create_empty(400, 300, false, Image.FORMAT_RGB8)
		picture.fill(Color(0.3 + 0.4 * i, 0.5, 0.7))
		picture.save_png(PICTURE_PATH)
		editor._set_row_picture_from_file(rows[i], PICTURE_PATH)
		(rows[i].get_child(1) as LineEdit).text = texts[i]

func _run() -> bool:
	_clean_up()
	server = GameServer.new(ContentLibrary.load_bundled(), SERVER_PASSWORD, SERVER_DIR)
	if server.start(PORT) != OK:
		return _fail("the test server could not listen on port %d" % PORT)

	var main: Control = load("res://client/scenes/main.tscn").instantiate()
	get_root().add_child(main)
	await process_frame
	main._lobby.server_url = "ws://127.0.0.1:%d" % PORT
	var editor: SetEditorView = main._set_editor
	editor.settings_path = SETTINGS_PATH

	main._show_setup()
	var edit_button: Button = main.get_node("SetupPanel/EditSetsButton")
	if not edit_button.visible:
		return _fail("the Windows app must offer 'Sets bearbeiten' on the local setup screen")
	edit_button.pressed.emit()
	if not editor.visible or main.get_node("SetupPanel").visible:
		return _fail("'Sets bearbeiten' must switch to the set editor")
	if editor._groups_box.get_child_count() != SetEditorView.MIN_GROUPS:
		return _fail("a new set must start with the minimum number of empty group rows")

	# --- Incomplete input is refused with a readable message ---
	var local_path := ContentLibrary.LOCAL_DIR.path_join(TEST_SET_ID + ".json")
	editor._save_button.pressed.emit()
	if editor._status_label.text == "" or FileAccess.file_exists(local_path):
		return _fail("saving an empty form must be refused, not write a file")

	# --- "Nur lokal": a private file on this device, nothing on the server ---
	_fill_form(editor)
	editor._save_button.pressed.emit()
	if not FileAccess.file_exists(local_path):
		return _fail("saving locally must write %s (status: '%s')" % [local_path, editor._status_label.text])
	var loaded: Dictionary = ContentLoader.load_from_file(local_path)
	if not loaded.has("set") or loaded["set"].groups.size() != 2 or loaded["set"].name != TEST_SET_NAME:
		return _fail("the saved file must be loadable and contain exactly what was entered (%s)" % loaded.get("error", ""))
	if loaded["set"].images.size() != 2 or (editor._groups_box.get_child(0).get_child(0) as Button).icon == null:
		return _fail("each group's picture must be stored in the set and shown in its row")

	# A group without a picture is refused - there is no text stand-in.
	var kept_picture: Dictionary = editor._groups_box.get_child(0).get_meta("picture")
	editor._set_row_picture(editor._groups_box.get_child(0), {})
	editor._save_button.pressed.emit()
	if editor._status_label.text != "Jede Gruppe braucht ein Bild und einen Text.":
		return _fail("a group without a picture must be refused, got '%s'" % editor._status_label.text)
	editor._set_row_picture(editor._groups_box.get_child(0), kept_picture)
	if _server_has_set():
		return _fail("a set saved 'Nur lokal' must not reach the server")

	# It is now playable locally, marked as private.
	var local_item := ContentLibrary.PRIVATE_NAME_FORMAT % TEST_SET_NAME
	editor.closed.emit()
	var content_set_option: OptionButton = main.get_node("SetupPanel/ContentSetOption")
	var listed := false
	for i in range(content_set_option.item_count):
		if content_set_option.get_item_text(i) == local_item:
			listed = true
	if not main.get_node("SetupPanel").visible or not listed:
		return _fail("after leaving the editor the private set must be selectable in the local setup")

	# --- "Auf dem Server": needs the right password ---
	edit_button.pressed.emit()
	_fill_form(editor)
	editor._storage.select(SetEditorView.STORAGE_SERVER)
	if not editor._password_edit.visible:
		return _fail("choosing 'Auf dem Server' must ask for the server password")
	editor._password_edit.text = "wrong"
	editor._save_button.pressed.emit()
	if not await _wait_until(func(): return editor._status_label.text == SetEditorView.ERROR_MESSAGES["invalid_token"]):
		return _fail("a wrong password must be reported, got '%s'" % editor._status_label.text)
	if _server_has_set():
		return _fail("a wrong password must not change the server's catalog")

	editor._password_edit.text = SERVER_PASSWORD
	editor._save_button.pressed.emit()
	if not await _wait_until(_server_has_set):
		return _fail("with the right password the set must appear in the server's catalog (status: '%s')" % editor._status_label.text)
	if not FileAccess.file_exists(SERVER_DIR.path_join(TEST_SET_ID + ".json")):
		return _fail("the server must persist an uploaded set so it survives a restart")
	var restarted := GameServer.new(ContentLibrary.load_bundled(), SERVER_PASSWORD, SERVER_DIR)
	var survived := false
	for set in restarted.room_manager.get_content_sets():
		if set.id == TEST_SET_ID:
			survived = true
	if not survived:
		return _fail("a freshly started server must load the uploaded set again")

	# The editor lists it as a server set once its own reload went through.
	var server_item := SetEditorView.SERVER_NAME_FORMAT % TEST_SET_NAME
	if not await _wait_until(func(): return _picker_index(editor, server_item) != -1):
		return _fail("the editor must list the uploaded set as '%s'" % server_item)

	# --- Deleting, on the server and locally ---
	# Picking a server set fetches it in full, pictures included.
	_pick(editor, server_item)
	if not await _wait_until(func(): return editor._groups_box.get_child_count() == 2 \
			and (editor._groups_box.get_child(1).get_child(0) as Button).icon != null):
		return _fail("picking a server set must load its groups with their pictures (status: '%s')" % editor._status_label.text)
	editor._delete_button.pressed.emit()
	if not await _wait_until(func(): return not _server_has_set()):
		return _fail("deleting a server set must remove it from the server's catalog (status: '%s')" % editor._status_label.text)
	if FileAccess.file_exists(SERVER_DIR.path_join(TEST_SET_ID + ".json")):
		return _fail("deleting a server set must also remove its file on the server")

	if not await _wait_until(func(): return _picker_index(editor, local_item) != -1 and _picker_index(editor, server_item) == -1):
		return _fail("after deleting the server set only the private copy must still be listed")
	_pick(editor, local_item)
	editor._delete_button.pressed.emit()
	if not await _wait_until(func(): return not FileAccess.file_exists(local_path)):
		return _fail("deleting a private set must remove its file")
	return true
