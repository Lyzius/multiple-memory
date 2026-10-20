## Multiple Memory as an app: the frame (GameApp, addons/shared) with the
## game (MultipleMemoryGame, addons/multiple_memory) in it. What is decided
## here is the app's own: which server it plays on, that there is a local
## mode and "Beenden", which memory set the host picks (in the waiting
## room, and on the local setup), and the set editor - a screen of this
## app's own, reached from the start screen.
##
## Sets come from two places (see ContentLibrary): the server's public
## catalog, and this device's private sets.
extends GameApp

## wss:// through the nginx reverse proxy in front of the hosted server
## (TLS via Let's Encrypt, domain via DuckDNS - see tools/deploy/). The
## web build needs it: an https page may not open a plain ws:// socket.
## For a server on this machine or in the LAN start the client with
## `-- --server=ws://localhost:9081`.
const DEFAULT_SERVER_URL := "wss://multiple-memory.duckdns.org/ws"
## Only for the small line at the bottom of the start screen.
const DISPLAY_SERVER_URL := "https://multiple-memory.duckdns.org/"

const EDIT_SETS_BUTTON := "Sets bearbeiten"
const MEMORY_SET_LABEL := "Memory-Set"
## What a guest reads when the host plays only part of a set.
const GUEST_GROUPS_FORMAT := "%s (%d Gruppen)"
const SET_OPTION_WIDTH := 280
const LOADING_TEXT := "Lädt..."
const SET_NOT_LOADED := "Set konnte nicht geladen werden."
const GAME_ERROR_MESSAGES := {
	"invalid_player_count": "Für ein Spiel werden mindestens 2 Spieler gebraucht.",
	"unknown_content_set": "Dieses Memory-Set gibt es nicht.",
}

## null where the set editor is not available.
var edit_sets_button: Button
var set_editor: SetEditorView

# --- Waiting room ---
var _available_sets: Array = []
## Parallel to _set_option's items: {"id", "name", "role_ids", "members"
## ([{"id", "name"}], the card roles), "groups" ([{"id", "name"}], the
## playable ones), "custom_set"} - custom_set is
## the full set for one of this device's private sets, {} for a public one.
var _host_choices: Array = []
var _private_selected: bool = false
var _set_option: OptionButton
var _set_display_label: Label
var _group_box: GroupSelectionBox

# --- Local setup ---
var _local_set_option: OptionButton
var _local_group_box: GroupSelectionBox
## Parallel to _local_set_option's items: {"name", "set" (ContentSet or
## null), "server_id", "members", "groups", "group_size"}. A server set has no "set"
## until it was fetched once.
var _local_choices: Array = []
## Server sets fetched in full so far: id -> ContentSet.
var _server_sets: Dictionary = {}

func _configure() -> void:
	module = MultipleMemoryGame.new()
	default_server_url = DEFAULT_SERVER_URL
	display_server_url = DISPLAY_SERVER_URL
	local_mode = true
	quit_enabled = true

func _on_lobby_built() -> void:
	lobby.screen.error_messages.merge(GAME_ERROR_MESSAGES)
	set_editor = SetEditorView.new()
	set_editor.build_ui(title_text)
	set_editor.closed.connect(show_lobby)
	add_screen(set_editor)
	if SetEditorView.is_available():
		edit_sets_button = Button.new()
		edit_sets_button.text = EDIT_SETS_BUTTON
		edit_sets_button.custom_minimum_size = Vector2(LobbyScreen.CONTROL_WIDTH, 0)
		edit_sets_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		edit_sets_button.pressed.connect(show_set_editor)
		lobby.screen.add_connect_extra(edit_sets_button)

func show_set_editor() -> void:
	set_editor.open(lobby.server_url)
	show_screen(set_editor)

## A set's playable groups as GroupSelectionBox takes them.
static func groups_of(set: ContentSet) -> Array:
	return MultipleMemoryRoom.groups_meta(set)

## A set's members that are cards, as GroupSelectionBox takes them.
static func members_of(set: ContentSet) -> Array:
	var members: Array = []
	for role in set.card_roles():
		members.append({"id": role.id, "name": role.label})
	return members

# ---------------------------------------------------------------------------
# Waiting room: the host picks the set and which of its groups are played;
# a guest sees the host's current choice, live.
# ---------------------------------------------------------------------------

func _build_lobby_options(options_box: VBoxContainer, host: bool) -> void:
	_private_selected = false
	_set_option = null
	_set_display_label = null
	_group_box = null

	var label := Label.new()
	label.text = MEMORY_SET_LABEL
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	options_box.add_child(label)
	if host:
		_set_option = OptionButton.new()
		_set_option.custom_minimum_size = Vector2(SET_OPTION_WIDTH, 0)
		_set_option.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_set_option.item_selected.connect(_on_set_selected)
		options_box.add_child(_set_option)
		DropdownStyle.apply(_set_option)

		var group_spacer := Control.new()
		group_spacer.custom_minimum_size = Vector2(0, LobbyScreen.SPACER_BETWEEN_NAME_AND_COLOR)
		options_box.add_child(group_spacer)
		_group_box = GroupSelectionBox.new()
		_group_box.picker.custom_minimum_size = Vector2(SET_OPTION_WIDTH, 0)
		_group_box.choose_button.custom_minimum_size = Vector2(SET_OPTION_WIDTH, 0)
		_group_box.members_button.custom_minimum_size = Vector2(SET_OPTION_WIDTH, 0)
		_group_box.changed.connect(_send_config)
		options_box.add_child(_group_box)
	else:
		_set_display_label = Label.new()
		_set_display_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		options_box.add_child(_set_display_label)

## What the host can pick: every public set the server offers, then this
## device's own private sets - as far as they have a complete group to
## play with. Guests only see the name of the choice.
func _update_lobby_options(data: Dictionary) -> void:
	_available_sets = data.get("available_sets", [])
	var config: Dictionary = data.get("config", {})
	var selected_set_id: String = str(config.get("content_set_id", ""))
	var selection: Dictionary = config.get("group_selection", {})
	if _set_display_label != null:
		_set_display_label.text = str(config.get("content_set_name", ""))
		var played: int = _played_group_count(selected_set_id, selection)
		if played > 0:
			_set_display_label.text = GUEST_GROUPS_FORMAT % [_set_display_label.text, played]
	if _set_option == null:
		return

	_host_choices.clear()
	var server_ids: Dictionary = {}
	for set_meta in _available_sets:
		server_ids[str(set_meta["id"])] = true
		if int(set_meta.get("group_count", 1)) == 0:
			continue
		var role_ids: Array = []
		var members: Array = []
		for role in set_meta["roles"]:
			role_ids.append(role["id"])
			members.append({"id": role["id"], "name": str(role.get("label", ""))})
		_host_choices.append({"id": str(set_meta["id"]), "name": str(set_meta["name"]), "role_ids": role_ids, "members": members, "groups": set_meta.get("groups", []), "custom_set": {}})
	for set in ContentLibrary.load_local():
		# A set that is on the server too is listed once, as the server's.
		if not set.is_playable() or server_ids.has(set.id):
			continue
		_host_choices.append({"id": set.id, "name": set.name, "role_ids": set.card_role_ids(), "members": members_of(set), "groups": groups_of(set), "custom_set": set.to_dict()})

	_set_option.clear()
	for i in range(_host_choices.size()):
		_set_option.add_item(_host_choices[i]["name"])
		# A private set is what is selected only if this host sent it - a
		# public set that happens to share its id comes first in the list.
		if _host_choices[i]["id"] == selected_set_id and _host_choices[i]["custom_set"].is_empty() != _private_selected:
			_set_option.select(i)
			_group_box.set_members(_host_choices[i]["members"])
			_group_box.set_groups(_host_choices[i]["groups"], _host_choices[i]["role_ids"].size())
			_group_box.apply_active_roles(config.get("active_role_ids", []))
			_group_box.apply_selection(selection)

## How many groups the host's choice comes to, for a guest to read - 0 if
## that is simply the whole set (or can't be told: a host's private set is
## not in the server's list).
func _played_group_count(set_id: String, selection: Dictionary) -> int:
	var count: int = GroupSelectionBox.count_of(selection)
	if count > 0:
		return count
	var excluded: Array = GroupSelectionBox.excluded_of(selection)
	if excluded.is_empty():
		return 0
	for set_meta in _available_sets:
		if str(set_meta["id"]) == set_id:
			return maxi(int(set_meta.get("group_count", 0)) - excluded.size(), 0)
	return 0

## A different set has different groups to choose from: nothing is left
## out any more, and a count the new set is too small for falls back to
## "Alle".
func _on_set_selected(index: int) -> void:
	var choice: Dictionary = _host_choices[index]
	_private_selected = not choice["custom_set"].is_empty()
	_group_box.set_members(choice["members"])
	_group_box.set_groups(choice["groups"], choice["role_ids"].size())
	_send_config()

## The chosen members of the chosen set take part, with as many of its
## groups as chosen - the same configuration the local setup starts with.
func _send_config() -> void:
	if _set_option.selected < 0 or _set_option.selected >= _host_choices.size():
		return
	var choice: Dictionary = _host_choices[_set_option.selected]
	var config := {"content_set_id": choice["id"], "active_role_ids": _group_box.active_role_ids(), "group_selection": _group_box.group_selection()}
	if not choice["custom_set"].is_empty():
		config["content_set"] = choice["custom_set"]
	send_lobby_config(config)

# ---------------------------------------------------------------------------
# Local setup: the set and its groups, below the players.
# ---------------------------------------------------------------------------

func _build_local_options(options_box: VBoxContainer) -> void:
	var label := Label.new()
	label.text = MEMORY_SET_LABEL
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	options_box.add_child(label)

	_local_set_option = OptionButton.new()
	_local_set_option.custom_minimum_size = Vector2(SET_OPTION_WIDTH, 0)
	_local_set_option.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	options_box.add_child(_local_set_option)
	DropdownStyle.apply(_local_set_option)

	var group_spacer := Control.new()
	group_spacer.custom_minimum_size = Vector2(0, LobbyScreen.SPACER_BETWEEN_NAME_AND_COLOR)
	options_box.add_child(group_spacer)
	_local_group_box = GroupSelectionBox.new()
	options_box.add_child(_local_group_box)
	_local_set_option.item_selected.connect(_update_local_group_box)

## Which sets there are to play has to be asked from the server first.
func _prepare_local() -> void:
	_set_local_choices(await _load_set_choices())

## What can be played here: the server's public sets, then this device's
## own private ones - a set that is on the server too is listed once, as
## the server's. While the server can't be reached, every set on this
## device is offered. Sets saved unfinished, without a single complete
## group, are left out.
func _load_set_choices() -> Array:
	var choices: Array = []
	var server_ids: Dictionary = {}
	for set_meta in await ServerCatalog.list_sets(get_tree(), lobby.server_url):
		server_ids[set_meta["id"]] = true
		if not set_meta["playable"]:
			continue
		choices.append({"name": set_meta["name"], "set": _server_sets.get(set_meta["id"]), "server_id": set_meta["id"], "members": set_meta["members"], "groups": set_meta["groups"], "group_size": set_meta["group_size"]})
	for set in ContentLibrary.load_local():
		if not set.is_playable() or server_ids.has(set.id):
			continue
		choices.append({"name": set.name, "set": set, "server_id": "", "members": members_of(set), "groups": groups_of(set), "group_size": set.card_roles().size()})
	return choices

## Keeps whatever was selected selected, as far as it is still there.
## Without any set there is simply nothing to start.
func _set_local_choices(choices: Array) -> void:
	var selected_name: String = ""
	if _local_set_option.selected >= 0 and _local_set_option.selected < _local_choices.size():
		selected_name = _local_choices[_local_set_option.selected]["name"]
	_local_choices = choices
	_local_set_option.clear()
	for i in range(choices.size()):
		_local_set_option.add_item(choices[i]["name"])
		if choices[i]["name"] == selected_name:
			_local_set_option.select(i)
	local_setup.start_button.disabled = choices.is_empty()
	_update_local_group_box()

## Which members and groups there are to choose from depends on the
## chosen set.
func _update_local_group_box(_index: int = 0) -> void:
	var members: Array = []
	var groups: Array = []
	var group_size := 0
	if _local_set_option.selected >= 0 and _local_set_option.selected < _local_choices.size():
		var choice: Dictionary = _local_choices[_local_set_option.selected]
		members = choice.get("members", [])
		groups = choice.get("groups", [])
		group_size = int(choice.get("group_size", 0))
	_local_group_box.set_members(members)
	_local_group_box.set_groups(groups, group_size)

## The chosen set comes along in full - a server set is listed by name
## only and fetched, pictures included, the first time it is played.
func _local_config() -> Dictionary:
	if _local_choices.is_empty():
		return {}
	# The members and groups offered must be the chosen set's, however it
	# was chosen; for the set they already belong to this changes nothing.
	_update_local_group_box()
	var choice: Dictionary = _local_choices[_local_set_option.selected]
	if choice["set"] == null:
		local_setup.start_button.disabled = true
		local_setup.set_error(LOADING_TEXT)
		var fetched: ContentSet = await ServerCatalog.get_set(get_tree(), lobby.server_url, choice["server_id"])
		local_setup.start_button.disabled = false
		if fetched == null:
			local_setup.set_error(SET_NOT_LOADED)
			return {}
		local_setup.set_error("")
		_server_sets[choice["server_id"]] = fetched
		choice["set"] = fetched
	var set: ContentSet = choice["set"]
	return {"content_set": set.to_dict(), "active_role_ids": _local_group_box.active_role_ids(), "group_selection": _local_group_box.group_selection()}
