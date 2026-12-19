## Create, change and delete content sets. Every set is a file on this
## device (ContentLibrary.LOCAL_DIR); per set it is decided whether it is
## on the game server as well:
##
##   "Lokal"   on this device only. Private: playable locally and in
##             lobbies this player hosts, never listed for anyone else.
##   "Server"  additionally uploaded to the game server. Public: every
##             lobby's host can pick it. Needs the server's password.
##
## Switching between the two never makes a second set of it: saving then
## only puts the set on the server, or takes it off again.
##
## Reached from the start screen, in the Windows app only (see
## is_available()) - whoever runs it curates what is public; the web build
## just plays.
##
## A set is a table. Its columns are the members every group consists of
## (ContentRole): each has a name of its own choosing - "Flagge",
## "Hauptstadt" - and is either a picture or a text. Its rows are the
## groups. A plain pairs game has two members; add more and every group
## needs that many cards found together. The rules ask for at least one
## picture and one text member. Pictures are chosen from files on this computer and
## stored shrunk inside the set (see ContentImages).
##
## The top member is always a text, and its switch says what it is: "Name"
## - no card, but each group's name (ContentSet.first_role_is_group_name),
## on top of the card members - or "Text", a card like the others. Any
## member can be duplicated, along with what the groups entered for it.
class_name SetEditorView
extends Control

signal closed

const STORAGE_LOCAL := "local"
const STORAGE_SERVER := "server"

## Width of the controls above and below the two lists (set picker, name,
## storage, buttons).
const BOX_WIDTH := 640
## The members (left) and the groups (right) side by side: their total
## width, the members' share of it and the gap between them.
const LISTS_WIDTH := 1200
const MEMBERS_WIDTH := 480
const LISTS_GAP := 40
## Room above and below the two lists, "hinzufügen" buttons included.
const LISTS_SPACING := 36
## The group list never gets lower than this, however little room is left.
const MIN_GROUPS_HEIGHT := 120
const PICKER_WIDTH := 280
## A picture cell's button is always PICTURE_SIZE wide. With a picture it
## is a square of that size; empty it is only as high as a text field, so
## rows without pictures stay compact.
const PICTURE_SIZE := 80
const EMPTY_PICTURE_HEIGHT := 31
const EMPTY_PICTURE_TEXT := "+"
const REMOVE_BUTTON_WIDTH := 32
const DIFFICULTY_WIDTH := 52
const DIFFICULTY_HEADING := "Stufe"
## Room around the copy glyph on a member's "duplizieren" button.
const COPY_GLYPH_PADDING := 8
## Its bold strokes look as grey as the thin ✕ next to it at this share
## of the buttons' text color.
const COPY_GLYPH_DIM := 0.8
## Room around the group list inside its scroll area: a focused field's
## outline is drawn slightly outside the field, and the scroll area cuts
## off whatever touches its edge.
const FOCUS_MARGIN := 3
## Extra distance between the groups and the scroll bar, once there is one.
const SCROLLBAR_GAP := 10
const COPY_NAME_FORMAT := "%s Kopie"
const DELETE_QUESTION := "Set wirklich löschen?"
const MEMBER_TYPE_WIDTH := 150
## Height of a member's line - set by its Text/Bild switch
## (SegmentedControl: tab height plus the track's padding on both sides).
## The set name's field is given the same.
const MEMBER_ROW_HEIGHT := 36
const SPACER_BEFORE_ADD_BUTTON := 10
const MEMBER_NAME_MAX_LENGTH := 30
## Card members at most - a group's name, if any, comes on top.
const MAX_COLUMNS := 6
const NAME_COLUMN_LABEL := "Name"
## The top member's switch option for "names the groups".
const TOP_NAME := "name"
## Empty rows a new set starts with.
const INITIAL_GROUPS := 2

const NEW_SET_ITEM := "Neues Set"
const SERVER_NAME_FORMAT := "%s (Server)"
const LOCAL_NAME_FORMAT := "%s (Lokal)"
const COLUMN_NAMES := {ContentRole.TYPE_IMAGE: "Bild", ContentRole.TYPE_TEXT: "Text"}
const NAME_WIDTH := 360
## Below each list's "hinzufügen" button: how many it holds, one / several.
const MEMBER_COUNT_FORMATS := ["%d Mitglied", "%d Mitglieder"]
const GROUP_COUNT_FORMATS := ["%d Gruppe", "%d Gruppen"]
const SPACER_BEFORE_COUNT := 4
## Filling the groups with the help of an AI chat (AiFillDialog).
const AI_FILL_BUTTON := "Mithilfe von KI füllen"
const CANCEL_PICTURES_BUTTON := "Bildsuche abbrechen"
const AI_ERRORS := {
	AiSetPrompt.ERROR_NO_JSON: "In der Zwischenablage ist keine passende Antwort - bitte die Antwort des Chats komplett kopieren.",
	AiSetPrompt.ERROR_NO_GROUPS: "Die Antwort enthält keine Gruppen.",
}
## Headings above the member list, like those above the groups.
const MEMBERS_HEADING := "Gruppenmitglieder"
const TYPE_HEADING := "Typ"
const PICTURES_TOO_LARGE := "set_images_too_large"
const ERROR_MESSAGES := {
	"uploads_disabled": "Server nimmt keine Sets an.",
	"invalid_token": "Falsches Passwort.",
	"file_not_found": "Set fehlt.",
	"image_not_readable": "Kein Bild.",
	"image_too_large": "Bild zu groß.",
	"set_images_too_large": "Bilder zu groß.",
}

var server_url: String = ""
## Where the accepted server password is remembered - see _save_password().
var settings_path: String = "user://settings.cfg"

## Every set that can be edited here: {"set": ContentSet, "local": bool,
## "on_server": bool, "complete": bool}. A set that so far is on the
## server only (local = false) starts out without its pictures (complete
## = false) and is fetched in full when picked.
## Index i is item i + 1 of _picker (item 0 is "Neues Set").
var _entries: Array = []
## The entry being edited, or {} for a new set.
var _current: Dictionary = {}
## The set's members, i.e. the table's columns, left to right:
## {"id": String, "type": String, "name": String}. Column i is child i of
## every group row, of _header_row and of _members_box.
var _columns: Array = []
## Whether column 0 is the groups' names rather than cards.
var _first_is_name := false

var _picker: OptionButton
var _name_edit: LineEdit
var _members_box: VBoxContainer
var _add_member_button: Button
var _header_row: HBoxContainer
var _groups_box: VBoxContainer
var _storage: SegmentedControl
var _storage_id: String = STORAGE_LOCAL
var _password_edit: LineEdit
var _save_button: Button
var _duplicate_button: Button
var _delete_button: Button
var _header_margin: MarginContainer
var _groups_scroll: ScrollContainer
var _groups_margin: MarginContainer
var _box: VBoxContainer
var _lists: HBoxContainer
var _groups_column: VBoxContainer
var _fit_pending := false
var _wikimedia: WikimediaImages
## Counts up whenever another set is opened: pictures still being fetched
## for the one before are then dropped.
var _fill_generation := 0
## "Mithilfe von KI füllen" - "Bildsuche abbrechen" while pictures are
## being fetched.
var _ai_button: Button
var _fetching_pictures := false
## Of the pictures being fetched: how many there are, how many came.
var _pictures_total := 0
var _pictures_found := 0
## For tests: term -> {"image"} or {"error"}, instead of asking Wikimedia.
var image_fetcher: Callable
var _status_label: Label
var _member_count_label: Label
var _group_count_label: Label
var _file_dialog: FileDialog
## The picture cell the open file dialog is choosing a file for.
var _picture_cell: Control

static func is_available() -> bool:
	return OS.has_feature("windows")

## Called explicitly right after .new(), before this is added to the tree.
## Same building blocks and spacing as LobbyScreen, but the title sits at
## the very top and the two lists - the members on the left, the groups on
## the right - take all the height that is left: this page is for working
## on long lists, not for a few centered controls.
## title_text: the app's title, as on the start screen.
func build_ui(title_text: String) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var box := VBoxContainer.new()
	_box = box
	box.anchor_left = 0.5
	box.anchor_right = 0.5
	box.anchor_bottom = 1.0
	box.offset_left = -LISTS_WIDTH / 2.0
	box.offset_right = LISTS_WIDTH / 2.0
	box.offset_top = GameScreen.TOP_PADDING
	box.offset_bottom = -GameScreen.BOTTOM_PADDING
	add_child(box)

	var title := BlinkingTitle.new()
	title.setup(title_text, GameColors.PLAYER_COLORS)
	box.add_child(title)
	_add_spacer(box, LobbyScreen.SPACER_BEFORE_STATUS_LABEL)

	_picker = OptionButton.new()
	_picker.custom_minimum_size = Vector2(PICKER_WIDTH, 0)
	_picker.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_picker.item_selected.connect(_on_picked)
	box.add_child(_picker)
	DropdownStyle.apply(_picker)
	_add_spacer(box, LobbyScreen.SPACER_BEFORE_STATUS_LABEL)

	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "Set-Name"
	_name_edit.custom_minimum_size = Vector2(NAME_WIDTH, MEMBER_ROW_HEIGHT)
	_name_edit.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_name_edit.text_changed.connect(func(_new_text: String): _update_save_enabled())
	box.add_child(_name_edit)
	_add_spacer(box, LISTS_SPACING)

	# The lists take the height between the name and the storage switch and
	# sit vertically centered in it - each column on its own, as high as
	# its content; a long group list scrolls (see _fit_groups_scroll).
	var lists := HBoxContainer.new()
	_lists = lists
	lists.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lists.add_theme_constant_override("separation", LISTS_GAP)
	box.add_child(lists)

	var members_column := VBoxContainer.new()
	members_column.custom_minimum_size = Vector2(MEMBERS_WIDTH, 0)
	members_column.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lists.add_child(members_column)
	members_column.add_child(_build_members_header())
	_members_box = VBoxContainer.new()
	members_column.add_child(_members_box)
	_add_spacer(members_column, SPACER_BEFORE_ADD_BUTTON)
	_add_member_button = Button.new()
	_add_member_button.text = "Mitglied hinzufügen"
	_add_member_button.custom_minimum_size = Vector2(LobbyScreen.CONTROL_WIDTH, 0)
	_add_member_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_add_member_button.pressed.connect(_add_member)
	members_column.add_child(_add_member_button)
	_member_count_label = _add_count_label(members_column)

	var groups_column := VBoxContainer.new()
	_groups_column = groups_column
	groups_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	groups_column.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lists.add_child(groups_column)
	# The headings get the same side margins as the group list below (see
	# _update_scroll_margins), so they stay above their columns.
	_header_margin = MarginContainer.new()
	groups_column.add_child(_header_margin)
	_header_row = HBoxContainer.new()
	_header_row.add_theme_constant_override("separation", LobbyScreen.SPACER_BETWEEN_NAME_AND_COLOR)
	_header_margin.add_child(_header_row)

	_groups_scroll = ScrollContainer.new()
	_groups_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# A field reached by keyboard (Tab, Enter) is scrolled into view.
	_groups_scroll.follow_focus = true
	groups_column.add_child(_groups_scroll)
	_groups_margin = MarginContainer.new()
	_groups_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_groups_margin.add_theme_constant_override("margin_top", FOCUS_MARGIN)
	_groups_margin.add_theme_constant_override("margin_bottom", FOCUS_MARGIN)
	_groups_scroll.add_child(_groups_margin)
	_groups_box = VBoxContainer.new()
	_groups_margin.add_child(_groups_box)
	_groups_scroll.get_v_scroll_bar().visibility_changed.connect(_update_scroll_margins)
	_update_scroll_margins()
	resized.connect(_queue_fit_groups_scroll)
	box.resized.connect(_queue_fit_groups_scroll)
	box.minimum_size_changed.connect(_queue_fit_groups_scroll)
	_groups_margin.minimum_size_changed.connect(_queue_fit_groups_scroll)

	_add_spacer(groups_column, SPACER_BEFORE_ADD_BUTTON)
	var add_group_button := Button.new()
	add_group_button.text = "Gruppe hinzufügen"
	add_group_button.custom_minimum_size = Vector2(LobbyScreen.CONTROL_WIDTH, 0)
	add_group_button.pressed.connect(func(): _add_group())
	var group_buttons := HBoxContainer.new()
	group_buttons.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	group_buttons.add_theme_constant_override("separation", LobbyScreen.SPACER_BETWEEN_CODE_AND_JOIN_BUTTON)
	groups_column.add_child(group_buttons)
	group_buttons.add_child(add_group_button)
	var ai_button := Button.new()
	ai_button.text = AI_FILL_BUTTON
	ai_button.custom_minimum_size = Vector2(LobbyScreen.CONTROL_WIDTH, 0)
	# While pictures are fetched it cancels that instead.
	ai_button.pressed.connect(func():
		if _fetching_pictures:
			_cancel_pictures()
		else:
			_open_ai_dialog())
	_ai_button = ai_button
	group_buttons.add_child(ai_button)
	_wikimedia = WikimediaImages.new()
	add_child(_wikimedia)
	_wikimedia.waiting.connect(func(seconds: float):
		_status_label.text = "Wikimedia bremst - weiter in %d s ..." % ceili(seconds))
	_group_count_label = _add_count_label(groups_column)
	_add_spacer(box, LISTS_SPACING)

	_storage = SegmentedControl.new()
	_storage.setup([
		{"id": STORAGE_LOCAL, "label": "Lokal"},
		{"id": STORAGE_SERVER, "label": "Server"},
	])
	_storage.selected.connect(_on_storage_selected)
	_storage.custom_minimum_size.x = BOX_WIDTH
	_storage.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(_storage)

	_password_edit = LineEdit.new()
	_password_edit.placeholder_text = "Passwort"
	_password_edit.secret = true
	_password_edit.text_changed.connect(func(_new_text: String): _update_save_enabled())
	_password_edit.visible = false
	_password_edit.custom_minimum_size.x = BOX_WIDTH
	_password_edit.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(_password_edit)
	_add_spacer(box, LobbyScreen.SPACER_BEFORE_STATUS_LABEL)

	var button_row := HBoxContainer.new()
	button_row.custom_minimum_size.x = BOX_WIDTH
	button_row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button_row.add_theme_constant_override("separation", LobbyScreen.SPACER_BETWEEN_CODE_AND_JOIN_BUTTON)
	box.add_child(button_row)
	_save_button = Button.new()
	_save_button.text = "Speichern"
	_save_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_save_button.pressed.connect(func(): _save())
	button_row.add_child(_save_button)
	_duplicate_button = Button.new()
	_duplicate_button.text = "Duplizieren"
	_duplicate_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_duplicate_button.pressed.connect(_duplicate)
	button_row.add_child(_duplicate_button)
	_delete_button = Button.new()
	_delete_button.text = "Löschen"
	_delete_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ConfirmDialog.guard(_delete_button, DELETE_QUESTION, func(): _delete())
	button_row.add_child(_delete_button)
	var back_button := Button.new()
	back_button.text = "Zurück"
	back_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	back_button.pressed.connect(func(): closed.emit())
	button_row.add_child(back_button)

	_status_label = Label.new()
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	_status_label.custom_minimum_size.x = BOX_WIDTH
	_status_label.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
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
		if is_instance_valid(_picture_cell):
			_set_cell_picture_from_file(_picture_cell, path)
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

## Local sets are there immediately; which of them are on the server too,
## and what else the server has, follows once it answers. An unreachable
## server only means that nothing can be changed there right now.
func _reload_entries(select_id: String = "") -> void:
	# What was known about the server so far holds until it answers again.
	var known_on_server: Dictionary = {}
	for entry in _entries:
		if entry["on_server"]:
			known_on_server[entry["set"].id] = true
	if not _current.is_empty() and _current["on_server"]:
		known_on_server[_current["set"].id] = true

	_entries.clear()
	for set in ContentLibrary.load_local():
		_entries.append({"set": set, "local": true, "on_server": known_on_server.has(set.id), "complete": true})
	_rebuild_picker(select_id)

	var reply: Dictionary = await _server_request({"type": "list_content_sets"})
	if reply.get("type") != "content_sets":
		return
	var server_sets: Dictionary = {}
	for set_data in reply["sets"]:
		server_sets[str(set_data.get("id", ""))] = set_data
	for entry in _entries:
		entry["on_server"] = server_sets.erase(entry["set"].id)
	for set_id in server_sets:
		_entries.append({"set": ContentSet.from_dict(server_sets[set_id]), "local": false, "on_server": true, "complete": false})
	_rebuild_picker(select_id)

func _listed_name(entry: Dictionary) -> String:
	return (SERVER_NAME_FORMAT if entry["on_server"] else LOCAL_NAME_FORMAT) % entry["set"].name

func _rebuild_picker(select_id: String) -> void:
	if select_id == "" and not _current.is_empty():
		select_id = _current["set"].id
	_picker.clear()
	_picker.add_item(NEW_SET_ITEM)
	for i in range(_entries.size()):
		var entry: Dictionary = _entries[i]
		_picker.add_item(_listed_name(entry))
		if entry["set"].id != select_id:
			continue
		_picker.select(i + 1)
		if _current.is_empty() or not _current.get("complete", false):
			_current = entry
			continue
		# Keeps the set as it is being edited, pictures and all, rather
		# than the listing's copy of it - but the listing knows best where
		# it is stored. If that turns out different from what was assumed
		# and the switch was not touched since, the switch follows.
		var was_on_server: bool = _current["on_server"]
		_current["local"] = entry["local"]
		_current["on_server"] = entry["on_server"]
		_entries[i] = _current
		if was_on_server != _current["on_server"] and (_storage_id == STORAGE_SERVER) == was_on_server:
			_storage.select(_storage_of(_current))
	_delete_button.disabled = _current.is_empty()
	_duplicate_button.disabled = _current.is_empty()
	_update_password_visible()
	_update_save_enabled()

func _storage_of(entry: Dictionary) -> String:
	return STORAGE_SERVER if entry["on_server"] else STORAGE_LOCAL

func _on_picked(index: int) -> void:
	_status_label.text = ""
	if index == 0:
		_start_new_set()
		return
	var entry: Dictionary = _entries[index - 1]
	if not entry["complete"]:
		_status_label.text = "Lädt..."
		var reply: Dictionary = await _server_request({"type": "get_content_set", "id": entry["set"].id})
		if reply.get("type") != "content_set" or ContentLoader.validate(reply["set"]) != "":
			_status_label.text = _reply_error(reply)
			return
		entry["set"] = ContentSet.from_dict(reply["set"])
		entry["complete"] = true
		_status_label.text = ""
	_load_entry(entry)

func _queue_fit_groups_scroll() -> void:
	if _fit_pending:
		return
	_fit_pending = true
	_fit_groups_scroll.call_deferred()

## The group list is as high as its groups, as long as they fit between
## the name and the storage switch; beyond that it scrolls. Measured
## against the page itself, whose height the window decides - not against
## the box in it, which grows past the window when its content (the
## password field appearing under a full list) needs more.
func _fit_groups_scroll() -> void:
	_fit_pending = false
	var others_in_box: float = _box.get_combined_minimum_size().y - _lists.get_combined_minimum_size().y
	var others_in_column: float = _groups_column.get_combined_minimum_size().y - _groups_scroll.custom_minimum_size.y
	var page_height: float = size.y - GameScreen.TOP_PADDING - GameScreen.BOTTOM_PADDING
	var room: float = page_height - others_in_box - others_in_column
	var content: float = _groups_margin.get_combined_minimum_size().y
	var height: float = maxf(minf(content, room), minf(content, MIN_GROUPS_HEIGHT))
	if absf(height - _groups_scroll.custom_minimum_size.y) > 0.5:
		_groups_scroll.custom_minimum_size.y = height

## Left and right of the group list: always room for a focused field's
## outline, and once the list is long enough to scroll, a gap to the
## scroll bar. The headings above follow, scroll bar included, so they
## stay above their columns.
func _update_scroll_margins() -> void:
	var bar := _groups_scroll.get_v_scroll_bar()
	var gap: int = SCROLLBAR_GAP if bar.visible else 0
	var bar_width: int = int(bar.get_combined_minimum_size().x) if bar.visible else 0
	_groups_margin.add_theme_constant_override("margin_left", FOCUS_MARGIN)
	_groups_margin.add_theme_constant_override("margin_right", FOCUS_MARGIN + gap)
	_header_margin.add_theme_constant_override("margin_left", FOCUS_MARGIN)
	_header_margin.add_theme_constant_override("margin_right", FOCUS_MARGIN + gap + bar_width)

## Turns what is in the form into a new set of its own: nothing is saved
## yet, the set it came from stays as it is, and "Speichern" stores the
## copy under its own name.
func _duplicate() -> void:
	if _current.is_empty():
		return
	_current = {}
	_picker.select(0)
	_name_edit.text = COPY_NAME_FORMAT % _name_edit.text.strip_edges()
	_duplicate_button.disabled = true
	_delete_button.disabled = true
	_status_label.text = ""
	_update_save_enabled()

## The plain pairs game: one picture and one text per group.
func _start_new_set() -> void:
	_stop_pictures()
	_current = {}
	if _picker.item_count > 0:
		_picker.select(0)
	_name_edit.text = ""
	_storage.select(STORAGE_LOCAL)
	_update_password_visible()
	_first_is_name = false
	_set_columns([
		{"id": "text_1", "type": ContentRole.TYPE_TEXT, "name": ""},
		{"id": "image_1", "type": ContentRole.TYPE_IMAGE, "name": ""},
	])
	for i in range(INITIAL_GROUPS):
		_add_group()
	_delete_button.disabled = true
	_duplicate_button.disabled = true

func _load_entry(entry: Dictionary) -> void:
	_stop_pictures()
	_current = entry
	var set: ContentSet = entry["set"]
	_name_edit.text = set.name
	_storage.select(_storage_of(entry))
	_update_password_visible()
	_delete_button.disabled = false
	_duplicate_button.disabled = false

	set = _as_shown(set)
	_first_is_name = set.first_role_is_group_name
	var columns: Array = []
	for role in set.roles:
		columns.append({"id": role.id, "type": role.content_type, "name": role.label})
	_set_columns(columns)
	for group in set.groups:
		var values: Array = []
		for role in set.roles:
			var member: String = str(group.members.get(role.id, ""))
			values.append(set.images.get(member, {}) if role.content_type == ContentRole.TYPE_IMAGE else member)
		_add_group(values, group.difficulty)
	# A set saved without any group opens like a new one: with empty rows
	# to start filling in.
	if set.groups.is_empty():
		for i in range(INITIAL_GROUPS):
			_add_group()

## The set the way the form shows it: the top member is always a text. A
## set with a picture on top (made before that rule) gets its first text
## member moved up; one without any text member gets an empty name member
## on top - an empty card would keep every group from being played. Only
## the order of the members changes, and how they are numbered; the
## stored set itself stays as it is until it is saved.
func _as_shown(set: ContentSet) -> ContentSet:
	if set.roles.is_empty() or set.roles[0].content_type == ContentRole.TYPE_TEXT:
		return set
	var roles: Array[ContentRole] = set.roles.duplicate()
	var shown := ContentSet.new(set.id, set.name, roles, set.groups, set.images)
	for i in range(roles.size()):
		if roles[i].content_type == ContentRole.TYPE_TEXT:
			roles.push_front(roles.pop_at(i))
			return shown
	var role_ids: Array = []
	for role in roles:
		role_ids.append(role.id)
	var name_id := "text_1"
	var number := 1
	while role_ids.has(name_id):
		number += 1
		name_id = "text_%d" % number
	roles.push_front(ContentRole.new(name_id, ContentRole.TYPE_TEXT, ""))
	shown.first_role_is_group_name = true
	return shown

# ---------------------------------------------------------------------------
# Members (the table's columns)
# ---------------------------------------------------------------------------

## Replaces the whole table: these members, no groups yet.
func _set_columns(columns: Array) -> void:
	for row in _groups_box.get_children():
		_groups_box.remove_child(row)
		row.queue_free()
	_columns = columns
	_rebuild_members()

func _add_member() -> void:
	if _columns.size() >= _max_columns():
		return
	_insert_column(_columns.size())
	_rebuild_members()

## A new, empty text member at `index`, with a cell for it in every group.
func _insert_column(index: int) -> void:
	var column := {"id": _free_column_id(ContentRole.TYPE_TEXT), "type": ContentRole.TYPE_TEXT, "name": ""}
	_columns.insert(index, column)
	for row in _groups_box.get_children():
		var cell := _make_cell(column)
		row.add_child(cell)
		row.move_child(cell, index)  # in front of the remove button at the latest

## With a name member there is one column more than there are cards.
func _max_columns() -> int:
	return MAX_COLUMNS + (1 if _first_is_name else 0)

func _min_columns() -> int:
	return MemoryRules.MIN_GROUP_SIZE + (1 if _first_is_name else 0)

func _is_name_column(index: int) -> bool:
	return _first_is_name and index == 0

## The top member's switch. "Name": its entries name the groups and are
## no cards - enough card members are added for a group to be found.
## "Text": a card like any other again; not while that would make more
## card members than allowed (the switch then stays on "Name").
func _set_first_is_name(on: bool) -> void:
	if on == _first_is_name:
		return
	if on or _columns.size() <= MAX_COLUMNS:
		_first_is_name = on
	while _columns.size() < _min_columns():
		_insert_column(_columns.size())
	_rebuild_members()

## The top member is always a text: no picture may move up there, and the
## top one can only make way for a text. A name member stays on top.
func _can_move(index: int, target: int) -> bool:
	if target < 0 or target >= _columns.size() or _is_name_column(index) or _is_name_column(target):
		return false
	if target == 0:
		return _columns[index]["type"] == ContentRole.TYPE_TEXT
	if index == 0:
		return _columns[target]["type"] == ContentRole.TYPE_TEXT
	return true

func _can_remove(index: int) -> bool:
	if _columns.size() <= _min_columns() or _is_name_column(index):
		return false
	return index != 0 or _columns[1]["type"] == ContentRole.TYPE_TEXT

## A copy right below the member, with what every group entered for it.
## A copy of the name member is a text card member.
func _duplicate_member(column: Dictionary) -> void:
	var index: int = _columns.find(column)
	if index == -1 or _columns.size() >= _max_columns():
		return
	var copy_type: String = ContentRole.TYPE_TEXT if _is_name_column(index) else column["type"]
	var given: String = str(column["name"]).strip_edges()
	var copy := {"id": _free_column_id(copy_type), "type": copy_type, "name": COPY_NAME_FORMAT % given if given != "" else ""}
	_columns.insert(index + 1, copy)
	for row in _groups_box.get_children():
		var source: Control = row.get_child(index)
		var cell := _make_cell(copy)
		row.add_child(cell)
		row.move_child(cell, index + 1)
		if copy_type == ContentRole.TYPE_IMAGE:
			_set_cell_picture(cell, source.get_meta("picture"))
		else:
			(cell as LineEdit).text = (source as LineEdit).text
	_rebuild_members()

func _remove_member(column: Dictionary) -> void:
	var index: int = _columns.find(column)
	if index == -1 or not _can_remove(index):
		return
	_columns.remove_at(index)
	for row in _groups_box.get_children():
		var cell: Control = row.get_child(index)
		row.remove_child(cell)
		cell.queue_free()
	_rebuild_members()

## One place up (-1) or down (+1) in the list - and with it one column to
## the left or right in every group, entries included.
func _move_member(column: Dictionary, direction: int) -> void:
	var index: int = _columns.find(column)
	var target: int = index + direction
	if index == -1 or not _can_move(index, target):
		return
	_columns.remove_at(index)
	_columns.insert(target, column)
	for row in _groups_box.get_children():
		row.move_child(row.get_child(index), target)
	_rebuild_members()

## Picture <-> text. What the groups had entered for this member can't be
## carried over, so their cells start empty again.
func _set_member_type(column: Dictionary, content_type: String) -> void:
	var index: int = _columns.find(column)
	if index == -1 or column["type"] == content_type or index == 0:
		return
	column["type"] = content_type
	column["id"] = _free_column_id(content_type)
	for row in _groups_box.get_children():
		var old_cell: Control = row.get_child(index)
		row.remove_child(old_cell)
		old_cell.queue_free()
		var cell := _make_cell(column)
		row.add_child(cell)
		row.move_child(cell, index)
	_rebuild_header()
	_update_save_enabled()

func _free_column_id(content_type: String) -> String:
	var prefix: String = "image" if content_type == ContentRole.TYPE_IMAGE else "text"
	var number := 1
	while true:
		var candidate := "%s_%d" % [prefix, number]
		var taken := false
		for column in _columns:
			if column["id"] == candidate:
				taken = true
		if not taken:
			return candidate
		number += 1
	return ""

## One line per member: what it is called, whether it is a picture or a
## text (the top one: the groups' name or a text), and buttons to move,
## duplicate and drop it.
func _rebuild_members() -> void:
	for child in _members_box.get_children():
		_members_box.remove_child(child)
		child.queue_free()
	for i in range(_columns.size()):
		var column: Dictionary = _columns[i]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", LobbyScreen.SPACER_BETWEEN_NAME_AND_COLOR)

		var name_field := LineEdit.new()
		name_field.text = column["name"]
		name_field.max_length = MEMBER_NAME_MAX_LENGTH
		name_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_field.text_changed.connect(func(new_text: String):
			column["name"] = new_text
			_rebuild_header()
			_update_save_enabled()
		)
		name_field.gui_input.connect(func(event: InputEvent): _on_field_input(name_field, event, _members_box))
		name_field.text_submitted.connect(func(_text: String): _on_member_name_submitted(name_field))
		row.add_child(name_field)

		var type_switch := SegmentedControl.new()
		type_switch.custom_minimum_size = Vector2(MEMBER_TYPE_WIDTH, 0)
		# "Text" is always the left option, on every member's switch.
		# setup() starts on its first option without announcing it; the
		# member's actual kind is then one explicit select() away.
		if i == 0:
			type_switch.setup([
				{"id": ContentRole.TYPE_TEXT, "label": COLUMN_NAMES[ContentRole.TYPE_TEXT]},
				{"id": TOP_NAME, "label": NAME_COLUMN_LABEL},
			])
			type_switch.select(TOP_NAME if _first_is_name else ContentRole.TYPE_TEXT)
			type_switch.selected.connect(func(id): _set_first_is_name(id == TOP_NAME))
		else:
			type_switch.setup([
				{"id": ContentRole.TYPE_TEXT, "label": COLUMN_NAMES[ContentRole.TYPE_TEXT]},
				{"id": ContentRole.TYPE_IMAGE, "label": COLUMN_NAMES[ContentRole.TYPE_IMAGE]},
			])
			type_switch.select(column["type"])
			type_switch.selected.connect(func(content_type): _set_member_type(column, content_type))
		row.add_child(type_switch)

		for direction in [-1, 1]:
			var move_button := Button.new()
			move_button.text = "▲" if direction < 0 else "▼"
			move_button.tooltip_text = "Nach oben" if direction < 0 else "Nach unten"
			move_button.custom_minimum_size = Vector2(REMOVE_BUTTON_WIDTH, 0)
			move_button.disabled = not _can_move(i, i + direction)
			move_button.pressed.connect(func(): _move_member(column, direction))
			row.add_child(move_button)

		var duplicate_button := Button.new()
		duplicate_button.tooltip_text = "Mitglied duplizieren"
		duplicate_button.custom_minimum_size = Vector2(REMOVE_BUTTON_WIDTH, 0)
		duplicate_button.disabled = _columns.size() >= _max_columns()
		duplicate_button.pressed.connect(func(): _duplicate_member(column))
		_add_copy_glyph(duplicate_button)
		row.add_child(duplicate_button)

		var remove_button := Button.new()
		remove_button.text = "✕"
		remove_button.tooltip_text = "Mitglied entfernen"
		remove_button.custom_minimum_size = Vector2(REMOVE_BUTTON_WIDTH, 0)
		remove_button.disabled = not _can_remove(i)
		remove_button.pressed.connect(func(): _remove_member(column))
		row.add_child(remove_button)
		_members_box.add_child(row)

	_add_member_button.disabled = _columns.size() >= _max_columns()
	for row in _groups_box.get_children():
		for i in range(mini(_columns.size(), row.get_child_count())):
			var field := row.get_child(i) as LineEdit
			if field != null:
				field.placeholder_text = _cell_placeholder(i)
	_rebuild_header()
	_update_save_enabled()

## The "copy" glyph of the lobby code's CopyButton, centered on a plain
## button - the same sign for copying here. A separate TextureRect, as in
## CopyButton: Button.icon would not keep it centered. The glyph itself is
## white; it takes the color the buttons next to it give their ▲ ▼ ✕ -
## known once the button is in the tree and has its theme - a little
## dimmed, as its strokes are bolder than theirs.
func _add_copy_glyph(button: Button) -> void:
	var glyph := TextureRect.new()
	glyph.texture = CopyButton.default_icon()
	glyph.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	glyph.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glyph.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		glyph.set_offset(side, COPY_GLYPH_PADDING if side in [SIDE_LEFT, SIDE_TOP] else -COPY_GLYPH_PADDING)
	glyph.ready.connect(func():
		var color: Color = button.get_theme_color("font_disabled_color" if button.disabled else "font_color")
		glyph.modulate = Color(color.r * COPY_GLYPH_DIM, color.g * COPY_GLYPH_DIM, color.b * COPY_GLYPH_DIM, color.a)
	)
	button.add_child(glyph)

## The member names once more, as headings right above the groups' cells.
func _rebuild_header() -> void:
	for child in _header_row.get_children():
		_header_row.remove_child(child)
		child.queue_free()
	for i in range(_columns.size()):
		# A picture column is narrow: an unnamed member shows as what it
		# is there ("Bild"/"Text"), a long name is cut off with an ellipsis.
		var given: String = str(_columns[i]["name"]).strip_edges()
		var label := Label.new()
		label.text = given if given != "" else (NAME_COLUMN_LABEL if _is_name_column(i) else COLUMN_NAMES[_columns[i]["type"]])
		# The full name, for when it is cut off.
		label.tooltip_text = given
		label.mouse_filter = Control.MOUSE_FILTER_PASS
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.add_theme_color_override("font_color", GameColors.FOOTER_TEXT)
		_size_like_cell(label, _columns[i])
		_header_row.add_child(label)
	var level_label := Label.new()
	level_label.text = DIFFICULTY_HEADING
	level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	level_label.add_theme_color_override("font_color", GameColors.FOOTER_TEXT)
	level_label.custom_minimum_size = Vector2(DIFFICULTY_WIDTH, 0)
	_header_row.add_child(level_label)
	var corner := Control.new()
	corner.custom_minimum_size = Vector2(REMOVE_BUTTON_WIDTH, 0)
	_header_row.add_child(corner)

## What an empty text cell of the column at `index` shows.
func _cell_placeholder(index: int) -> String:
	return NAME_COLUMN_LABEL if _is_name_column(index) else "Text"

# ---------------------------------------------------------------------------
# Groups
# ---------------------------------------------------------------------------

## A row is one cell per column, then the difficulty, then a remove button.
## values: what each cell starts with - a picture ({"format", "data"}) or
## a text, in column order; missing entries start empty.
func _add_group(values: Array = [], difficulty: int = GroupDifficulty.NONE) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", LobbyScreen.SPACER_BETWEEN_NAME_AND_COLOR)
	for i in range(_columns.size()):
		var cell := _make_cell(_columns[i])
		row.add_child(cell)
		if i < values.size():
			if _columns[i]["type"] == ContentRole.TYPE_IMAGE:
				_set_cell_picture(cell, values[i])
			else:
				(cell as LineEdit).text = values[i]
	row.add_child(_make_difficulty_button(difficulty))
	var remove_button := Button.new()
	remove_button.text = "✕"
	remove_button.tooltip_text = "Gruppe entfernen"
	remove_button.custom_minimum_size = Vector2(REMOVE_BUTTON_WIDTH, 0)
	remove_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	remove_button.pressed.connect(func():
		_groups_box.remove_child(row)
		row.queue_free()
		_update_save_enabled()
	)
	row.add_child(remove_button)
	_groups_box.add_child(row)
	_update_save_enabled()

## A group's level as dots; every click goes on to the next one, after
## "schwer" back to none.
func _make_difficulty_button(difficulty: int) -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(DIFFICULTY_WIDTH, EMPTY_PICTURE_HEIGHT)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var dots := DifficultyDots.new()
	dots.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	button.add_child(dots)
	button.pressed.connect(func():
		_set_difficulty(button.get_parent(), (dots.level + 1) % GroupDifficulty.NAMES.size())
		_update_save_enabled())
	_show_difficulty(button, difficulty)
	return button

func _show_difficulty(button: Button, difficulty: int) -> void:
	(button.get_child(0) as DifficultyDots).level = difficulty
	button.tooltip_text = "Schwierigkeit: %s" % GroupDifficulty.NAMES[difficulty]

## The row's difficulty button sits right before its remove button.
func _difficulty_button(row: Node) -> Button:
	return row.get_child(row.get_child_count() - 2)

func _set_difficulty(row: Node, difficulty: int) -> void:
	_show_difficulty(_difficulty_button(row), difficulty)

func _difficulty_of(row: Node) -> int:
	return (_difficulty_button(row).get_child(0) as DifficultyDots).level

## A picture cell is a button (its picture, {} while none is chosen, sits
## in its "picture" meta), a text cell a LineEdit. Both keep their own
## height and sit vertically centered: a chosen picture makes its cell -
## and with it the row - taller, without stretching what is next to it.
func _make_cell(column: Dictionary) -> Control:
	var cell: Control
	if column["type"] == ContentRole.TYPE_IMAGE:
		# The button sits in a holder as wide as the column, so the
		# columns line up across rows with and without a picture.
		var holder := CenterContainer.new()
		var button := Button.new()
		button.tooltip_text = "Bilddatei wählen"
		button.expand_icon = true
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.pressed.connect(func():
			_picture_cell = holder
			_file_dialog.popup_centered()
		)
		holder.add_child(button)
		cell = holder
		_set_cell_picture(holder, {})
	else:
		var field := LineEdit.new()
		field.placeholder_text = _cell_placeholder(_columns.find(column))
		field.text_changed.connect(func(_new_text: String): _update_save_enabled())
		field.gui_input.connect(func(event: InputEvent): _on_field_input(field, event))
		field.text_submitted.connect(func(_text: String): _on_field_submitted(field))
		cell = field
	_size_like_cell(cell, column)
	cell.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return cell

## Tab in a group's text field leads down its column - to the same
## member's field in the next group (Shift+Tab: the previous one) - the
## way such a list is typically filled in. From the last group on, Tab
## moves on as it does everywhere else. The members' name fields work the
## same way, from one member to the next.
func _on_field_input(field: LineEdit, event: InputEvent, rows: Container = null) -> void:
	if rows == null:
		rows = _groups_box
	var key := event as InputEventKey
	if key == null or not key.pressed or key.keycode != KEY_TAB:
		return
	var row: Node = field.get_parent()
	var target_row: int = row.get_index() + (-1 if key.shift_pressed else 1)
	if target_row < 0 or target_row >= rows.get_child_count():
		return
	var target := rows.get_child(target_row).get_child(field.get_index()) as LineEdit
	if target == null:
		return
	target.grab_focus()
	field.accept_event()

## Enter in a text field of the last group adds the next group and goes
## on in it, same member - a list can be typed in without the mouse.
func _on_field_submitted(field: LineEdit) -> void:
	var row: Node = field.get_parent()
	if row.get_index() != _groups_box.get_child_count() - 1:
		return
	var column_index: int = field.get_index()
	_add_group()
	var next := _groups_box.get_child(_groups_box.get_child_count() - 1).get_child(column_index) as LineEdit
	if next != null:
		next.grab_focus()

## The same for the members: Enter in the last member's name adds the
## next member and goes on in its name - while there is room for one.
func _on_member_name_submitted(field: LineEdit) -> void:
	if field.get_parent().get_index() != _members_box.get_child_count() - 1 or _columns.size() >= _max_columns():
		return
	_add_member()
	# The member lines were built anew; the new one is the last.
	(_members_box.get_child(_members_box.get_child_count() - 1).get_child(0) as LineEdit).grab_focus()

## Picture columns are fixed-width, text columns share what is left.
func _size_like_cell(control: Control, column: Dictionary) -> void:
	if column["type"] == ContentRole.TYPE_IMAGE:
		control.custom_minimum_size.x = PICTURE_SIZE
	else:
		control.size_flags_horizontal = Control.SIZE_EXPAND_FILL

## The button inside a picture cell.
func _picture_button(cell: Control) -> Button:
	return cell.get_child(0)

func _set_cell_picture_from_file(cell: Control, path: String) -> void:
	var result := ContentImages.from_file(path)
	if result.has("error"):
		_status_label.text = _readable(result["error"])
		return
	_status_label.text = ""
	_set_cell_picture(cell, result["image"])

## The picture itself ({} while none is chosen) sits in the cell's
## "picture" meta. An empty cell is a flat "+" button, as low as a text
## field; a chosen picture makes it a square showing the picture.
func _set_cell_picture(cell: Control, picture: Dictionary) -> void:
	cell.set_meta("picture", picture)
	var button := _picture_button(cell)
	var texture: Texture2D = null if picture.is_empty() else ContentImages.to_texture(picture)
	button.icon = texture
	button.text = "" if texture != null else EMPTY_PICTURE_TEXT
	button.custom_minimum_size = Vector2(PICTURE_SIZE, PICTURE_SIZE if texture != null else EMPTY_PICTURE_HEIGHT)
	_update_save_enabled()

func _on_storage_selected(id) -> void:
	_storage_id = id
	_update_password_visible()
	_update_save_enabled()

## The server's password is needed for everything that changes something
## there: putting a set on it, changing one that is on it, taking it off.
func _update_password_visible() -> void:
	_password_edit.visible = _storage_id == STORAGE_SERVER or (not _current.is_empty() and _current["on_server"])

## "Speichern" is clickable as soon as the set has a name - nothing else
## is asked for, a set can be saved at any stage and finished later - and
## there is something to save: while the form is exactly the set as it is
## stored, the button is greyed out. That is also how a save shows that
## it worked. No
## message, no tooltip; the greyed-out button is the whole feedback. The
## one other thing that blocks saving is a technical limit nobody could
## guess, and that is spelled out the moment it is crossed: pictures that
## together are too large to store.
func _update_save_enabled() -> void:
	_update_counts()
	if _save_button == null:
		return
	# While a member is being added, removed or switched, the rows are for
	# a moment out of step with the members - the change in progress
	# checks again once it is done.
	for row in _groups_box.get_children():
		if row.get_child_count() != _columns.size() + 2:
			return
	var built := _build_set()
	_save_button.disabled = built.has("error") or _is_as_saved(built["set"])
	if built.get("error", "") == PICTURES_TOO_LARGE:
		_status_label.text = _readable(PICTURES_TOO_LARGE)
	elif _status_label.text == _readable(PICTURES_TOO_LARGE):
		_status_label.text = ""

## Whether `set` - the form - is what is stored already: the opened set,
## on the server or not as the switch says, with nothing changed.
func _is_as_saved(set: ContentSet) -> bool:
	if _current.is_empty() or not _current.get("complete", false) or _storage_of(_current) != _storage_id:
		return false
	# Compared as the form shows it: opening a set is no change.
	return _content_of(set) == _content_of(_as_shown(_current["set"]))

## Everything about a set that the form shows, in a comparable shape -
## without what it doesn't (how groups and pictures are numbered inside).
func _content_of(set: ContentSet) -> Array:
	var roles: Array = []
	for role in set.roles:
		roles.append([role.id, role.content_type, role.label])
	var groups: Array = []
	for group in set.groups:
		var values: Array = []
		for role in set.roles:
			var member: String = str(group.members.get(role.id, ""))
			if role.content_type == ContentRole.TYPE_IMAGE:
				member = str(set.images.get(member, {}).get("data", ""))
			values.append(member)
		values.append(group.difficulty)
		groups.append(values)
	return [set.name, set.first_role_is_group_name, roles, groups]

## The set as the form describes it: every group with at least one entry,
## unfinished ones included (those are kept, but not played - see
## ContentSet.playable_groups()); rows left completely empty are dropped.
## Returns {"set": ContentSet} or {"error": String} if it can't be saved.
func _build_set() -> Dictionary:
	var set_name: String = _name_edit.text.strip_edges()

	var groups: Array[ContentGroup] = []
	var images: Dictionary = {}
	var images_size := 0
	for row in _groups_box.get_children():
		var group_id := "g%d" % (groups.size() + 1)
		var members: Dictionary = {}
		var group_images: Dictionary = {}
		var group_name := ""
		var filled := 0
		for i in range(_columns.size()):
			var column: Dictionary = _columns[i]
			if column["type"] == ContentRole.TYPE_IMAGE:
				var picture: Dictionary = row.get_child(i).get_meta("picture")
				if picture.is_empty():
					continue
				var image_id := "%s_%s" % [group_id, column["id"]]
				group_images[image_id] = picture
				members[column["id"]] = image_id
			else:
				var text_value: String = (row.get_child(i) as LineEdit).text.strip_edges()
				if text_value == "":
					continue
				members[column["id"]] = text_value
				# The name member names the group; without one, its first text.
				if _is_name_column(i) or (not _first_is_name and group_name == ""):
					group_name = text_value
			filled += 1
		if filled == 0:
			continue  # an untouched row is not part of the set
		for image_id in group_images:
			images[image_id] = group_images[image_id]
			images_size += str(group_images[image_id]["data"]).length()
		groups.append(ContentGroup.new(group_id, group_name, members, _difficulty_of(row)))
	# Checked before the name: how many pictures fit should show while
	# they are being added, named set or not.
	if images_size > ContentLoader.MAX_SET_IMAGES_BASE64:
		return {"error": PICTURES_TOO_LARGE}
	if set_name == "":
		return {"error": "name_missing"}

	var roles: Array[ContentRole] = []
	for i in range(_columns.size()):
		# An unnamed member stays unnamed in the set.
		roles.append(ContentRole.new(_columns[i]["id"], _columns[i]["type"], str(_columns[i]["name"]).strip_edges()))
	var set := ContentSet.new(_id_for(set_name), set_name, roles, groups, images)
	set.first_role_is_group_name = _first_is_name
	return {"set": set}

## An edited set keeps its id (and so replaces itself, here and on the
## server); a new one gets a fresh id that no listed set has yet.
func _id_for(set_name: String) -> String:
	if not _current.is_empty():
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
		if entry["set"].id == id:
			return true
	return false

# ---------------------------------------------------------------------------
# Saving and deleting
# ---------------------------------------------------------------------------

## Saving stays in the editor: the form is now the saved set - listed and
## selected in the picker, so it can be changed further, duplicated or
## deleted. A form that can't be saved can't get here through the button
## (see _update_save_enabled()); what can still go wrong is the server
## refusing, which is shown as the reason.
##
## The set is always stored on this device. "Server" puts it on the
## server as well; "Lokal" takes it off there again if it was on it. The
## server comes first: if it refuses, nothing has changed anywhere.
func _save() -> void:
	var built := _build_set()
	if built.has("error"):
		return
	var set: ContentSet = built["set"]
	var on_server: bool = _storage_id == STORAGE_SERVER

	if on_server:
		_status_label.text = "Lädt hoch..."
		var reply: Dictionary = await _server_request({"type": "save_content_set", "token": _password(), "set": set.to_dict()})
		if reply.get("type") != "content_set_saved":
			_status_label.text = _reply_error(reply)
			return
		_save_password(_password())
	elif not _current.is_empty() and _current["on_server"]:
		if not await _delete_on_server(set.id):
			return

	var error := ContentLoader.save_to_directory(set, ContentLibrary.LOCAL_DIR)
	if error != "":
		_status_label.text = _readable(error)
		return
	_status_label.text = ""
	_current = {"set": set, "local": true, "on_server": on_server, "complete": true}
	await _reload_entries(set.id)

## Deletes the set everywhere it is stored.
func _delete() -> void:
	if _current.is_empty():
		return
	var set: ContentSet = _current["set"]
	if _current["on_server"] and not await _delete_on_server(set.id):
		return
	if _current["local"]:
		var error := ContentLoader.delete_from_directory(set.id, ContentLibrary.LOCAL_DIR)
		if error != "":
			_status_label.text = _readable(error)
			return
	_start_new_set()
	await _reload_entries()

## False, with the reason shown, if the server refused. A set the server
## no longer has counts as taken off.
func _delete_on_server(set_id: String) -> bool:
	var reply: Dictionary = await _server_request({"type": "delete_content_set", "token": _password(), "id": set_id})
	if reply.get("type") != "content_set_deleted" and reply.get("reason") != "file_not_found":
		_status_label.text = _reply_error(reply)
		return false
	_save_password(_password())
	return true

func _reply_error(reply: Dictionary) -> String:
	if reply.is_empty():
		return "Server nicht erreichbar."
	return _readable(str(reply.get("reason", "unbekannter Fehler")))

func _readable(reason: String) -> String:
	return ERROR_MESSAGES.get(reason, "Fehler: %s" % reason)

func _server_request(message: Dictionary) -> Dictionary:
	return await ServerCatalog.request(get_tree() if is_inside_tree() else null, server_url, message)

# The server password is remembered on this device after it was accepted
# once, in plain text next to the private sets - convenience for the one
# person curating a hobby server, not a vault.
## As typed, minus the blanks or line break a pasted password tends to
## bring along.
func _password() -> String:
	return _password_edit.text.strip_edges()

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

# ---------------------------------------------------------------------------
# Filling the groups with an AI chat
# ---------------------------------------------------------------------------

func _open_ai_dialog() -> void:
	var known := _known_groups()
	var dialog := AiFillDialog.open(self, _name_edit.text.strip_edges(), _load_setting("wikimedia", "contact"), known["incomplete"].size())
	dialog.copy_requested.connect(func(count: int):
		var groups_now := _known_groups()
		DisplayServer.clipboard_set(AiSetPrompt.build(dialog.topic(), count, _columns, _first_is_name, groups_now["complete"], groups_now["incomplete"])))
	dialog.paste_requested.connect(func():
		var error := fill_from_answer(DisplayServer.clipboard_get())
		if error == "":
			dialog.close()
		else:
			dialog.set_status(error))
	dialog.contact_changed.connect(func(contact: String): _save_setting("wikimedia", "contact", contact))

## What the chat is told about the groups there are, by the top member's
## text (rows without one can't be told apart and are left out):
## {"complete": [their names], "incomplete": [per column a text, or for a
## picture member whether it has its picture; last the level]}. A group
## without a level is incomplete too - so the chat can rate a whole set.
func _known_groups() -> Dictionary:
	var complete: Array = []
	var incomplete: Array = []
	for row in _groups_box.get_children():
		var name_field := row.get_child(0) as LineEdit
		if name_field == null or name_field.text.strip_edges() == "":
			continue
		var values: Array = []
		var is_complete := true
		for i in range(_columns.size()):
			var cell := row.get_child(i)
			if cell is LineEdit:
				values.append((cell as LineEdit).text.strip_edges())
				is_complete = is_complete and values[i] != ""
			else:
				values.append(not (cell.get_meta("picture", {}) as Dictionary).is_empty())
				is_complete = is_complete and values[i]
		values.append(_difficulty_of(row))
		is_complete = is_complete and values[-1] != GroupDifficulty.NONE
		if is_complete:
			complete.append(values[0])
		else:
			incomplete.append(values)
	return {"complete": complete, "incomplete": incomplete}

## Takes an AI chat's answer (AiSetPrompt.parse). A group the form has
## already - same top member's text - gets only its empty fields filled;
## any other becomes a new row, in place of the empty rows. Pictures are
## then fetched one after another. Returns "" or what went wrong, for the
## player.
func fill_from_answer(answer: String) -> String:
	var parsed := AiSetPrompt.parse(answer, _columns, _first_is_name)
	if parsed.has("error"):
		return AI_ERRORS.get(parsed["error"], _readable(parsed["error"]))
	for row in _groups_box.get_children():
		if _row_is_empty(row):
			_groups_box.remove_child(row)
			row.queue_free()
	var rows_by_name := {}
	for row in _groups_box.get_children():
		var name_field := row.get_child(0) as LineEdit
		if name_field != null and name_field.text.strip_edges() != "":
			rows_by_name[name_field.text.strip_edges().to_lower()] = row
	var pending: Array = []
	for group_index in range(parsed["groups"].size()):
		var values: Array = parsed["groups"][group_index]
		var difficulty: int = parsed["difficulties"][group_index]
		var key: String = str(values[0]).to_lower()
		var row: Node = rows_by_name.get(key)
		if row == null:
			var row_values: Array = []
			for i in range(_columns.size()):
				row_values.append({} if _columns[i]["type"] == ContentRole.TYPE_IMAGE else values[i])
			_add_group(row_values)
			row = _groups_box.get_child(_groups_box.get_child_count() - 1)
			if key != "":
				rows_by_name[key] = row
		if _difficulty_of(row) == GroupDifficulty.NONE:
			_set_difficulty(row, difficulty)
		for i in range(_columns.size()):
			if values[i] == "":
				continue
			var cell := row.get_child(i)
			if cell is LineEdit:
				if (cell as LineEdit).text.strip_edges() == "":
					(cell as LineEdit).text = values[i]
			elif (cell.get_meta("picture", {}) as Dictionary).is_empty():
				pending.append({"cell": cell, "term": values[i]})
	_update_save_enabled()
	# Nothing to say when it worked - the rows show it.
	_status_label.text = ""
	_load_pictures(pending)
	return ""

func _row_is_empty(row: Node) -> bool:
	for i in range(mini(_columns.size(), row.get_child_count())):
		var cell := row.get_child(i)
		if cell is LineEdit and (cell as LineEdit).text.strip_edges() != "":
			return false
		if cell.has_meta("picture") and not (cell.get_meta("picture") as Dictionary).is_empty():
			return false
	return true

## One picture after another, each into its cell as soon as it is there.
## A term without a picture leaves its cell empty.
func _load_pictures(pending: Array) -> void:
	_stop_pictures()
	if pending.is_empty():
		return
	var generation := _fill_generation
	_pictures_total = pending.size()
	_pictures_found = 0
	_set_fetching(true)
	_wikimedia.contact = _load_setting("wikimedia", "contact")
	if not image_fetcher.is_valid():
		# Pictures given by file name all at once, before the one by one.
		_status_label.text = "Bilder von Wikimedia: 0 von %d ..." % pending.size()
		var terms: Array = []
		for item in pending:
			terms.append(item["term"])
		await _wikimedia.prefetch(terms)
		if generation != _fill_generation:
			return
	for k in range(pending.size()):
		_status_label.text = "Bilder von Wikimedia: %d von %d ..." % [k + 1, pending.size()]
		var term: String = pending[k]["term"]
		var result: Dictionary
		if image_fetcher.is_valid():
			result = await image_fetcher.call(term)
		else:
			result = await _wikimedia.fetch(term)
		if generation != _fill_generation:
			return
		var cell: Control = pending[k]["cell"]
		if not is_instance_valid(cell) or not cell.is_inside_tree():
			continue
		if result.has("image"):
			_set_cell_picture(cell, result["image"])
			_pictures_found += 1
	_set_fetching(false)
	# Said only when pictures are missing.
	_status_label.text = ""
	if _pictures_found < _pictures_total:
		_status_label.text = _missing_pictures_text()

func _missing_pictures_text() -> String:
	return "%d von %d Bildern gefunden. Die übrigen über „+“ wählen." % [_pictures_found, _pictures_total]

## Ends fetching pictures, if it is on: what came stays, nothing more comes.
func _stop_pictures() -> void:
	_fill_generation += 1
	if _wikimedia != null:
		_wikimedia.cancel()
	_set_fetching(false)

func _set_fetching(on: bool) -> void:
	_fetching_pictures = on
	if _ai_button != null:
		_ai_button.text = CANCEL_PICTURES_BUTTON if on else AI_FILL_BUTTON

## "Bildsuche abbrechen".
func _cancel_pictures() -> void:
	_stop_pictures()
	_status_label.text = "Bildsuche abgebrochen. " + _missing_pictures_text()

func _load_setting(section: String, key: String) -> String:
	var config := ConfigFile.new()
	if config.load(settings_path) != OK:
		return ""
	return str(config.get_value(section, key, ""))

func _save_setting(section: String, key: String, value: String) -> void:
	var config := ConfigFile.new()
	config.load(settings_path)
	config.set_value(section, key, value)
	config.save(settings_path)

func _update_counts() -> void:
	if _group_count_label == null:
		return
	_member_count_label.text = _counted(MEMBER_COUNT_FORMATS, _columns.size())
	_group_count_label.text = _counted(GROUP_COUNT_FORMATS, _groups_box.get_child_count())

func _counted(formats: Array, count: int) -> String:
	return formats[0 if count == 1 else 1] % count

func _add_count_label(column: VBoxContainer) -> Label:
	_add_spacer(column, SPACER_BEFORE_COUNT)
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color", GameColors.FOOTER_TEXT)
	column.add_child(label)
	return label

## "Gruppenmitglieder" above the name fields and "Typ" above the Text/Bild
## switches, in the style of the headings above the groups; nothing above
## the buttons, as above the groups' ✕.
func _build_members_header() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", LobbyScreen.SPACER_BETWEEN_NAME_AND_COLOR)
	for heading in [[MEMBERS_HEADING, 0], [TYPE_HEADING, MEMBER_TYPE_WIDTH]]:
		var label := Label.new()
		label.text = heading[0]
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_color_override("font_color", GameColors.FOOTER_TEXT)
		if heading[1] == 0:
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		else:
			label.custom_minimum_size.x = heading[1]
		row.add_child(label)
	# The member's four buttons: ▲ ▼, duplicate, remove.
	var corner := Control.new()
	corner.custom_minimum_size.x = 4 * REMOVE_BUTTON_WIDTH + 3 * LobbyScreen.SPACER_BETWEEN_NAME_AND_COLOR
	row.add_child(corner)
	return row

func _add_spacer(parent: Control, height: int) -> void:
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, height)
	parent.add_child(spacer)
