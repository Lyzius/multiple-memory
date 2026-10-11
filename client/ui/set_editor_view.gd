## Create, change and delete content sets - and decide per set where it
## lives:
##
##   "Nur lokal"       a file on this device (ContentLibrary.LOCAL_DIR).
##                     Private: playable locally and in lobbies this
##                     player hosts, never listed for anyone else.
##   "Auf dem Server"  uploaded to the game server. Public: every lobby's
##                     host can pick it. Needs the server's password.
##
## Offered in the Windows app only (see is_available()) - whoever runs it
## curates what is public; the web build just plays.
##
## Edits the common shape of a set: every group is one picture (chosen
## from a file on this computer, stored shrunk inside the set - see
## ContentImages) plus one text. Sets with other roles still play fine,
## they just can't be changed here - see assets/content/README.md for the
## JSON format.
class_name SetEditorView
extends Control

signal closed

const STORAGE_LOCAL := "local"
const STORAGE_SERVER := "server"

const BOX_WIDTH := 480
const GROUPS_HEIGHT := 150
const PICKER_WIDTH := 280
const PICTURE_BUTTON_SIZE := Vector2(64, 48)
const PICTURE_BUTTON_TEXT := "Bild..."
const MIN_GROUPS := 2
const REQUEST_TIMEOUT_SECONDS := 5.0
const ROLE_IMAGE := "image_1"
const ROLE_TEXT := "text_de"

const NEW_SET_ITEM := "Neues Set"
const SERVER_NAME_FORMAT := "%s (Server)"
const ERROR_MESSAGES := {
	"uploads_disabled": "Auf diesem Server ist kein Passwort eingerichtet - er nimmt keine Sets an.",
	"invalid_token": "Falsches Server-Passwort.",
	"set_id_reserved": "Ein mitgeliefertes Set heißt bereits so - bitte einen anderen Namen wählen.",
	"file_not_found": "Dieses Set gibt es nicht mehr.",
	"image_not_readable": "Diese Datei lässt sich nicht als Bild lesen.",
	"image_too_large": "Dieses Bild ist auch verkleinert noch zu groß.",
	"set_images_too_large": "Die Bilder dieses Sets sind zusammen zu groß - bitte weniger Gruppen.",
}

var server_url: String = ""
## Where the accepted server password is remembered - see _save_password().
var settings_path: String = "user://settings.cfg"

## Every set that can be edited here: {"set": ContentSet, "storage":
## String, "complete": bool}. A server set starts out without its pictures
## (complete = false) and is fetched in full when picked.
## Index i is item i + 1 of _picker (item 0 is "Neues Set").
var _entries: Array = []
## The entry being edited, or {} for a new set.
var _current: Dictionary = {}

var _picker: OptionButton
var _name_edit: LineEdit
var _groups_box: VBoxContainer
var _storage: SegmentedControl
var _storage_id: String = STORAGE_LOCAL
var _password_edit: LineEdit
var _save_button: Button
var _delete_button: Button
var _status_label: Label
var _file_dialog: FileDialog
## The group row the open file dialog is choosing a picture for.
var _picture_row: Control

static func is_available() -> bool:
	return OS.has_feature("windows")

## Called explicitly right after .new(), before this is added to the tree.
## Sizes and spacing follow LobbyScreen, so this reads as one more page of
## the same start screen.
func build_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# Anchored where LobbyScreen's box starts and growing downward only, so
	# the title sits at the same height as on the start screen.
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(BOX_WIDTH, LobbyScreen.BOX_MIN_HEIGHT)
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_END
	box.offset_top = -LobbyScreen.BOX_MIN_HEIGHT / 2.0
	add_child(box)

	var title := BlinkingTitle.new()
	title.setup(OnlineLobbyView.TITLE_TEXT, GameColors.PLAYER_COLORS)
	box.add_child(title)
	_add_spacer(box, LobbyScreen.SPACER_AFTER_TITLE)

	_picker = OptionButton.new()
	_picker.custom_minimum_size = Vector2(PICKER_WIDTH, 0)
	_picker.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_picker.item_selected.connect(_on_picked)
	box.add_child(_picker)
	_add_spacer(box, LobbyScreen.SPACER_AFTER_OPTIONS)

	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "Name des Sets"
	box.add_child(_name_edit)
	_add_spacer(box, LobbyScreen.SPACER_BEFORE_STATUS_LABEL)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, GROUPS_HEIGHT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_groups_box = VBoxContainer.new()
	_groups_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_groups_box)

	var add_group_button := _make_button("Gruppe hinzufügen")
	add_group_button.pressed.connect(func(): _add_group())
	box.add_child(add_group_button)
	_add_spacer(box, LobbyScreen.SPACER_AFTER_OPTIONS)

	_storage = SegmentedControl.new()
	_storage.setup([
		{"id": STORAGE_LOCAL, "label": "Nur lokal"},
		{"id": STORAGE_SERVER, "label": "Auf dem Server"},
	])
	_storage.selected.connect(_on_storage_selected)
	box.add_child(_storage)

	_password_edit = LineEdit.new()
	_password_edit.placeholder_text = "Server-Passwort"
	_password_edit.secret = true
	_password_edit.visible = false
	box.add_child(_password_edit)
	_add_spacer(box, LobbyScreen.SPACER_AFTER_OPTIONS)

	var button_row := HBoxContainer.new()
	button_row.add_theme_constant_override("separation", LobbyScreen.SPACER_BETWEEN_CODE_AND_JOIN_BUTTON)
	box.add_child(button_row)
	_save_button = Button.new()
	_save_button.text = "Speichern"
	_save_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_save_button.pressed.connect(func(): _save())
	button_row.add_child(_save_button)
	_delete_button = Button.new()
	_delete_button.text = "Löschen"
	_delete_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_delete_button.pressed.connect(func(): _delete())
	button_row.add_child(_delete_button)
	var back_button := Button.new()
	back_button.text = "Zurück"
	back_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	back_button.pressed.connect(func(): closed.emit())
	button_row.add_child(back_button)

	_add_spacer(box, LobbyScreen.SPACER_BEFORE_STATUS_LABEL)
	_status_label = Label.new()
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	box.add_child(_status_label)

	_file_dialog = FileDialog.new()
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_file_dialog.use_native_dialog = true
	_file_dialog.title = "Bild wählen"
	var patterns: Array = []
	for extension in ContentImages.FILE_EXTENSIONS:
		patterns.append("*.%s" % extension)
	_file_dialog.add_filter(", ".join(patterns), "Bilder")
	_file_dialog.file_selected.connect(func(path: String):
		if is_instance_valid(_picture_row):
			_set_row_picture_from_file(_picture_row, path)
	)
	add_child(_file_dialog)

## p_server_url: the game server uploads go to - the same one the lobby
## connects to.
func open(p_server_url: String) -> void:
	server_url = p_server_url
	_password_edit.text = _load_password()
	_status_label.text = ""
	_start_new_set()
	await _reload_entries()

# ---------------------------------------------------------------------------
# Which sets exist
# ---------------------------------------------------------------------------

## Local sets are there immediately; the server's follow once it answers.
## An unreachable server only means its sets can't be edited right now.
func _reload_entries(select_id: String = "", select_storage: String = "") -> void:
	_entries.clear()
	for set in ContentLibrary.load_local():
		_entries.append({"set": set, "storage": STORAGE_LOCAL, "complete": true})
	_rebuild_picker(select_id, select_storage)

	var reply: Dictionary = await _server_request({"type": "list_content_sets"})
	if reply.get("type") != "content_sets":
		return
	for set_data in reply["sets"]:
		# Sets shipped with the server are not for editing.
		if set_data.get("editable", false):
			_entries.append({"set": ContentSet.from_dict(set_data), "storage": STORAGE_SERVER, "complete": false})
	_rebuild_picker(select_id, select_storage)

func _rebuild_picker(select_id: String, select_storage: String) -> void:
	if select_id == "" and not _current.is_empty():
		select_id = _current["set"].id
		select_storage = _current["storage"]
	_picker.clear()
	_picker.add_item(NEW_SET_ITEM)
	for i in range(_entries.size()):
		var entry: Dictionary = _entries[i]
		var format: String = SERVER_NAME_FORMAT if entry["storage"] == STORAGE_SERVER else ContentLibrary.PRIVATE_NAME_FORMAT
		_picker.add_item(format % entry["set"].name)
		if entry["set"].id == select_id and entry["storage"] == select_storage:
			_picker.select(i + 1)
			_current = entry
	_delete_button.disabled = _current.is_empty()

func _on_picked(index: int) -> void:
	_status_label.text = ""
	if index == 0:
		_start_new_set()
		return
	var entry: Dictionary = _entries[index - 1]
	if not entry["complete"]:
		_status_label.text = "Lade Set vom Server..."
		var reply: Dictionary = await _server_request({"type": "get_content_set", "id": entry["set"].id})
		if reply.get("type") != "content_set" or ContentLoader.validate(reply["set"]) != "":
			_status_label.text = _reply_error(reply)
			return
		entry["set"] = ContentSet.from_dict(reply["set"])
		entry["complete"] = true
		_status_label.text = ""
	_load_entry(entry)

func _start_new_set() -> void:
	_current = {}
	if _picker.item_count > 0:
		_picker.select(0)
	_name_edit.text = ""
	_clear_groups()
	for i in range(MIN_GROUPS):
		_add_group()
	_save_button.disabled = false
	_delete_button.disabled = true

func _load_entry(entry: Dictionary) -> void:
	_current = entry
	var set: ContentSet = entry["set"]
	_name_edit.text = set.name
	_storage.select(entry["storage"])
	_clear_groups()
	_delete_button.disabled = false

	var image_role := _single_role(set, ContentRole.TYPE_IMAGE)
	var text_role := _single_role(set, ContentRole.TYPE_TEXT)
	_save_button.disabled = image_role == "" or text_role == ""
	if _save_button.disabled:
		_status_label.text = "Dieses Set hat ein anderes Format und kann hier nicht bearbeitet werden."
		return
	for group in set.groups:
		_add_group(set.images.get(group.members.get(image_role, ""), {}), str(group.members.get(text_role, "")))

## The id of the set's only role of this type, or "" if it has none or
## several - the two-column form can't represent those.
func _single_role(set: ContentSet, content_type: String) -> String:
	var found := ""
	for role in set.roles:
		if role.content_type == content_type:
			if found != "":
				return ""
			found = role.id
	return found

# ---------------------------------------------------------------------------
# The form
# ---------------------------------------------------------------------------

func _clear_groups() -> void:
	for row in _groups_box.get_children():
		_groups_box.remove_child(row)
		row.queue_free()

## A row is [picture button] [text field] [remove button]; the chosen
## picture ({"format", "data"}, see ContentImages) sits in the row's
## "picture" meta, {} while none is chosen.
func _add_group(picture: Dictionary = {}, text_value: String = "") -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", LobbyScreen.SPACER_BETWEEN_NAME_AND_COLOR)
	var picture_button := Button.new()
	picture_button.custom_minimum_size = PICTURE_BUTTON_SIZE
	picture_button.tooltip_text = "Bilddatei wählen"
	picture_button.expand_icon = true
	picture_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	picture_button.pressed.connect(func():
		_picture_row = row
		_file_dialog.popup_centered()
	)
	var text_field := LineEdit.new()
	text_field.placeholder_text = "Text"
	text_field.text = text_value
	text_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var remove_button := Button.new()
	remove_button.text = "✕"
	remove_button.tooltip_text = "Gruppe entfernen"
	remove_button.pressed.connect(func():
		_groups_box.remove_child(row)
		row.queue_free()
	)
	row.add_child(picture_button)
	row.add_child(text_field)
	row.add_child(remove_button)
	_groups_box.add_child(row)
	_set_row_picture(row, picture)

func _set_row_picture_from_file(row: Control, path: String) -> void:
	var result := ContentImages.from_file(path)
	if result.has("error"):
		_status_label.text = _readable(result["error"])
		return
	_status_label.text = ""
	_set_row_picture(row, result["image"])

func _set_row_picture(row: Control, picture: Dictionary) -> void:
	row.set_meta("picture", picture)
	var button: Button = row.get_child(0)
	var texture: Texture2D = null if picture.is_empty() else ContentImages.to_texture(picture)
	button.icon = texture
	button.text = "" if texture != null else PICTURE_BUTTON_TEXT

func _on_storage_selected(id) -> void:
	_storage_id = id
	_password_edit.visible = id == STORAGE_SERVER

## Returns {"set": ContentSet} or {"error": String (already readable)}.
func _build_set() -> Dictionary:
	var set_name: String = _name_edit.text.strip_edges()
	if set_name == "":
		return {"error": "Das Set braucht einen Namen."}

	var groups: Array[ContentGroup] = []
	var images: Dictionary = {}
	var images_size := 0
	for row in _groups_box.get_children():
		var picture: Dictionary = row.get_meta("picture")
		var text_value: String = (row.get_child(1) as LineEdit).text.strip_edges()
		if picture.is_empty() and text_value == "":
			continue  # an untouched row is simply not part of the set
		if picture.is_empty() or text_value == "":
			return {"error": "Jede Gruppe braucht ein Bild und einen Text."}
		var group_id := "g%d" % (groups.size() + 1)
		images[group_id] = picture
		images_size += str(picture["data"]).length()
		groups.append(ContentGroup.new(group_id, text_value, {ROLE_IMAGE: group_id, ROLE_TEXT: text_value}))
	if groups.size() < MIN_GROUPS:
		return {"error": "Ein Set braucht mindestens %d Gruppen." % MIN_GROUPS}
	if images_size > ContentLoader.MAX_SET_IMAGES_BASE64:
		return {"error": _readable("set_images_too_large")}

	var roles: Array[ContentRole] = [
		ContentRole.new(ROLE_IMAGE, ContentRole.TYPE_IMAGE, "Bild"),
		ContentRole.new(ROLE_TEXT, ContentRole.TYPE_TEXT, "Text"),
	]
	return {"set": ContentSet.new(_id_for(set_name), set_name, roles, groups, images)}

## An edited set keeps its id (and so replaces itself) as long as it stays
## where it is; anything else gets a fresh id that is not taken there yet.
func _id_for(set_name: String) -> String:
	if not _current.is_empty() and _current["storage"] == _storage_id:
		return _current["set"].id
	var base := ContentLoader.make_id(set_name)
	var id := base
	var suffix := 2
	while _is_id_taken(id):
		id = "%s_%d" % [base.left(ContentLoader.MAX_ID_LENGTH - 4), suffix]
		suffix += 1
	return id

func _is_id_taken(id: String) -> bool:
	for entry in _entries:
		if entry["storage"] == _storage_id and entry["set"].id == id:
			return true
	return false

# ---------------------------------------------------------------------------
# Saving and deleting
# ---------------------------------------------------------------------------

func _save() -> void:
	var built := _build_set()
	if built.has("error"):
		_status_label.text = built["error"]
		return
	var set: ContentSet = built["set"]

	if _storage_id == STORAGE_LOCAL:
		var error := ContentLoader.save_to_directory(set, ContentLibrary.LOCAL_DIR)
		if error != "":
			_status_label.text = _readable(error)
			return
		_status_label.text = "Lokal gespeichert - nur auf diesem Gerät."
	else:
		_status_label.text = "Speichere auf dem Server..."
		var reply: Dictionary = await _server_request({"type": "save_content_set", "token": _password_edit.text, "set": set.to_dict()})
		if reply.get("type") != "content_set_saved":
			_status_label.text = _reply_error(reply)
			return
		_save_password(_password_edit.text)
		_status_label.text = "Auf dem Server gespeichert - für alle Lobbys auswählbar."

	_current = {"set": set, "storage": _storage_id, "complete": true}
	await _reload_entries(set.id, _storage_id)

func _delete() -> void:
	if _current.is_empty():
		return
	var set: ContentSet = _current["set"]
	if _current["storage"] == STORAGE_LOCAL:
		var error := ContentLoader.delete_from_directory(set.id, ContentLibrary.LOCAL_DIR)
		if error != "":
			_status_label.text = _readable(error)
			return
	else:
		var reply: Dictionary = await _server_request({"type": "delete_content_set", "token": _password_edit.text, "id": set.id})
		if reply.get("type") != "content_set_deleted":
			_status_label.text = _reply_error(reply)
			return
		_save_password(_password_edit.text)
	_start_new_set()
	_status_label.text = "\"%s\" gelöscht." % set.name
	await _reload_entries()

func _reply_error(reply: Dictionary) -> String:
	if reply.is_empty():
		return "Server nicht erreichbar (%s)." % server_url
	return _readable(str(reply.get("reason", "unbekannter Fehler")))

func _readable(reason: String) -> String:
	return ERROR_MESSAGES.get(reason, "Fehler: %s" % reason)

## One request, one answer, over a short-lived connection of its own - the
## editor is not part of any lobby. Returns {} if the server did not
## answer in time.
func _server_request(message: Dictionary) -> Dictionary:
	var reply: Dictionary = {}
	if server_url == "" or not is_inside_tree():
		return reply
	var client := NetworkClient.new()
	client.connected.connect(func(): client.send(message))
	client.message_received.connect(func(data: Dictionary):
		if reply.is_empty():
			reply.merge(data)
	)
	client.connect_to_url(server_url)
	var deadline: float = Time.get_ticks_msec() + REQUEST_TIMEOUT_SECONDS * 1000.0
	while reply.is_empty() and Time.get_ticks_msec() < deadline:
		client.poll()
		await get_tree().process_frame
	client.close()
	return reply

# The server password is remembered on this device after it was accepted
# once, in plain text next to the private sets - convenience for the one
# person curating a hobby server, not a vault.
func _load_password() -> String:
	var config := ConfigFile.new()
	if config.load(settings_path) != OK:
		return ""
	return str(config.get_value("server", "password", ""))

func _save_password(password: String) -> void:
	var config := ConfigFile.new()
	config.load(settings_path)
	config.set_value("server", "password", password)
	config.save(settings_path)

func _make_button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(LobbyScreen.CONTROL_WIDTH, 0)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return button

func _add_spacer(parent: Control, height: int) -> void:
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, height)
	parent.add_child(spacer)
