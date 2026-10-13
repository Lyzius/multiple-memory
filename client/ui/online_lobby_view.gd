## Holiday Memory's start screen and waiting room. How it looks and how it
## works - connecting, the waiting room, the player list - is all the
## shared OnlineLobby's (addons/shared). This only supplies what is this
## game's own: its title and server, which memory set the host picks
## before starting, and the two extra ways off the start screen (playing
## locally, editing sets).
class_name MemoryLobbyView
extends OnlineLobby

## "Lokal" next to "Lobby erstellen": play hotseat on this device instead.
signal local_requested
## "Sets bearbeiten" below everything else on the start screen - only
## offered where the set editor exists (see SetEditorView.is_available()).
signal edit_sets_requested

const TITLE_TEXT := "Holiday Memory"
## wss:// through the nginx reverse proxy in front of the hosted server
## (TLS via Let's Encrypt, domain via DuckDNS - see tools/deploy/). The
## web build needs it: an https page may not open a plain ws:// socket.
## For a server on this machine or in the LAN start the client with
## `-- --server=ws://localhost:9081`.
const DEFAULT_SERVER_URL := "wss://holiday-memory.duckdns.org/ws"
## Only for the small line at the bottom of the start screen - the
## readable address, without the protocol/path detail of the socket.
const DISPLAY_SERVER_URL := "https://holiday-memory.duckdns.org/"

const MODE_LOCAL := "local"
const LOCAL_BUTTON := "Lokal"
const EDIT_SETS_BUTTON := "Sets bearbeiten"
const MEMORY_SET_LABEL := "Memory-Set"
## What a guest reads when the host plays only part of a set.
const GUEST_GROUPS_FORMAT := "%s (%d Gruppen)"
const SET_OPTION_WIDTH := 280
const GAME_ERROR_MESSAGES := {
	"invalid_player_count": "Für ein Spiel werden mindestens 2 Spieler gebraucht.",
	"unknown_content_set": "Dieses Memory-Set gibt es nicht.",
}

## null where the set editor is not available.
var edit_sets_button: Button

var _available_sets: Array = []
## Parallel to _set_option's items: {"id", "name", "role_ids", "groups"
## ([{"id", "name"}], the playable ones), "custom_set"} - custom_set is
## the full set for one of this device's private sets, {} for a public
## one.
var _host_choices: Array = []
var _private_selected: bool = false
var _set_option: OptionButton
var _set_display_label: Label
var _group_box: GroupSelectionBox

## Called explicitly right after .new(), before this is added to the tree.
func build_ui() -> void:
	min_players = MemoryRules.MIN_PLAYERS
	max_players = MemoryRules.MAX_PLAYERS
	var on_default_server: bool = use_server(DEFAULT_SERVER_URL)
	build(TITLE_TEXT, DISPLAY_SERVER_URL if on_default_server else server_url, [
		{"id": MODE_LOCAL, "label": LOCAL_BUTTON},
	])
	screen.error_messages.merge(GAME_ERROR_MESSAGES)
	alternative_requested.connect(func(_id): local_requested.emit())
	if SetEditorView.is_available():
		edit_sets_button = Button.new()
		edit_sets_button.text = EDIT_SETS_BUTTON
		edit_sets_button.custom_minimum_size = Vector2(LobbyScreen.CONTROL_WIDTH, 0)
		edit_sets_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		edit_sets_button.pressed.connect(func(): edit_sets_requested.emit())
		screen.add_connect_extra(edit_sets_button)

func _create_client() -> LobbyClient:
	var controller := MemoryNetworkController.new()
	controller.game_started.connect(notify_game_started)
	return controller

func _request_start() -> void:
	(client as MemoryNetworkController).start_game()

## The host picks the memory set and which of its groups are played;
## a guest sees the host's current choice, live.
func _build_options(options_box: VBoxContainer, host: bool) -> void:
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
		_group_box.changed.connect(_send_config)
		options_box.add_child(_group_box)
	else:
		_set_display_label = Label.new()
		_set_display_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		options_box.add_child(_set_display_label)

## What the host can pick: every public set the server offers, then this
## device's own private sets - as far as they have a complete group to
## play with. Guests only see the name of the choice.
func _update_options(data: Dictionary) -> void:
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
		for role in set_meta["roles"]:
			role_ids.append(role["id"])
		_host_choices.append({"id": str(set_meta["id"]), "name": str(set_meta["name"]), "role_ids": role_ids, "groups": set_meta.get("groups", []), "custom_set": {}})
	for set in ContentLibrary.load_local():
		# A set that is on the server too is listed once, as the server's.
		if not set.is_playable() or server_ids.has(set.id):
			continue
		var role_ids: Array = []
		for role in set.roles:
			role_ids.append(role.id)
		_host_choices.append({"id": set.id, "name": set.name, "role_ids": role_ids, "groups": groups_of(set), "custom_set": set.to_dict()})

	_set_option.clear()
	for i in range(_host_choices.size()):
		_set_option.add_item(_host_choices[i]["name"])
		# A private set is what is selected only if this host sent it -
		# a public set that happens to share its id comes first in the list.
		if _host_choices[i]["id"] == selected_set_id and _host_choices[i]["custom_set"].is_empty() != _private_selected:
			_set_option.select(i)
			_group_box.set_groups(_host_choices[i]["groups"], _host_choices[i]["role_ids"].size())
			_group_box.apply_selection(selection)

## A set's playable groups as GroupSelectionBox takes them.
static func groups_of(set: ContentSet) -> Array:
	var groups: Array = []
	for group in set.playable_groups():
		groups.append({"id": group.id, "name": group.name})
	return groups

## How many groups the host's choice comes to, for a guest to read - 0 if
## that is simply the whole set (or can't be told: a host's private set
## is not in the server's list).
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
	_group_box.set_groups(choice["groups"], choice["role_ids"].size())
	_send_config()

## Every role of the chosen set takes part, with as many of its groups as
## chosen - the same configuration the local setup screen starts with.
func _send_config() -> void:
	if _set_option.selected < 0 or _set_option.selected >= _host_choices.size():
		return
	var choice: Dictionary = _host_choices[_set_option.selected]
	(client as MemoryNetworkController).configure_game(choice["id"], choice["role_ids"], _group_box.group_selection(), choice["custom_set"])
