## Holiday Memory's side of the shared start screen/waiting room: the look
## and flow are LobbyScreen's (addons/shared), this only connects it to
## the NetworkGameController and supplies the one thing that is specific
## to this game - which content set the host picks before starting.
##
## Owns the controller for as long as the player is online. During a
## Partie this view is merely hidden (see client/main.gd), so the waiting
## room and its live connection are still there when everyone returns.
class_name OnlineLobbyView
extends Control

## The server started a Partie - controller.state is set, its start events
## follow right after via controller.event_emitted. player_colors is
## peer_id -> GameColors.PLAYER_COLORS index.
signal game_started(controller: NetworkGameController, player_colors: Dictionary)
## A running Partie is over for everyone (host chose "Zurück zur Lobby", a
## player left, or the connection dropped) - show this view again.
signal back_in_lobby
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
const COPY_ICON := preload("res://client/ui/icons/copy-icon.svg")
## An unreachable server never answers at all - give up after this long
## instead of showing "Verbinde..." forever.
const CONNECT_TIMEOUT_SECONDS := 5.0

const MODE_LOCAL := "local"
const LOCAL_BUTTON := "Lokal"
const EDIT_SETS_BUTTON := "Sets bearbeiten"
const CONTENT_SET_LABEL := "Content-Set"
const SET_OPTION_WIDTH := 280
const SERVER_UNREACHABLE_FORMAT := "Server nicht erreichbar (%s)."
const PLAYER_LEFT_STATUS := "Das Spiel wurde beendet."
const ERROR_MESSAGES := {
	"invalid_player_name": "Bitte einen Namen eingeben.",
	"invalid_player_count": "Für ein Spiel werden mindestens 2 Spieler gebraucht.",
	"not_host": "Das darf nur der Host.",
	"unknown_content_set": "Dieses Content-Set gibt es nicht.",
}

var controller: NetworkGameController
var screen: LobbyScreen
## null where the set editor is not available.
var edit_sets_button: Button

var server_url: String = DEFAULT_SERVER_URL
var _my_player_id: int = -1
var _is_host: bool = false
var _in_game: bool = false
var _player_colors: Dictionary = {}
var _available_sets: Array = []
## Parallel to _set_option's items: {"id", "name", "role_ids", "custom_set"}
## - custom_set is the full set for one of this device's private sets, {}
## for a public one.
var _host_choices: Array = []
var _private_selected: bool = false
var _set_option: OptionButton
var _set_display_label: Label
## Bumped on every connect attempt, so a stale timeout can't fire against
## a newer one.
var _connect_seq: int = 0

func _init() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--server="):
			server_url = arg.substr("--server=".length())

## Called explicitly right after .new(), before this is added to the tree.
func build_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen = LobbyScreen.new()
	var footer: String = DISPLAY_SERVER_URL if server_url == DEFAULT_SERVER_URL else server_url
	screen.setup(TITLE_TEXT, GameColors.PLAYER_COLORS, footer, COPY_ICON, [
		{"id": MODE_LOCAL, "label": LOCAL_BUTTON},
	])
	screen.error_messages.merge(ERROR_MESSAGES)
	screen.create_requested.connect(func(player_name: String, color_index: int):
		_connect_then(func(): controller.create_room(player_name, color_index))
	)
	screen.join_requested.connect(func(room_code: String, player_name: String, color_index: int):
		_connect_then(func(): controller.join_room(room_code, player_name, color_index))
	)
	screen.alternative_requested.connect(func(_id): local_requested.emit())
	screen.start_requested.connect(func(): controller.start_game())
	screen.leave_requested.connect(leave)
	if SetEditorView.is_available():
		edit_sets_button = Button.new()
		edit_sets_button.text = EDIT_SETS_BUTTON
		edit_sets_button.custom_minimum_size = Vector2(LobbyScreen.CONTROL_WIDTH, 0)
		edit_sets_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		edit_sets_button.pressed.connect(func(): edit_sets_requested.emit())
		screen.add_connect_extra(edit_sets_button)
	add_child(screen)

## Closes the connection and goes back to the connect stage - "Lobby
## verlassen", and also how client/main.gd leaves a running Partie.
func leave() -> void:
	_drop_controller()
	_in_game = false
	screen.show_connect_stage()

func _drop_controller() -> void:
	_connect_seq += 1
	if controller != null:
		controller.disconnect_from_server()
		controller.queue_free()
		controller = null
	_my_player_id = -1

## Every create/join starts from a fresh connection, then sends `request`
## once it is open.
func _connect_then(request: Callable) -> void:
	_drop_controller()
	controller = NetworkGameController.new()
	add_child(controller)
	controller.connected.connect(request)
	controller.room_created.connect(func(room_id: String, player_id: int): _on_room_entered(room_id, player_id, true))
	controller.room_joined.connect(func(room_id: String, player_id: int): _on_room_entered(room_id, player_id, false))
	controller.lobby_updated.connect(_on_lobby_updated)
	controller.game_started.connect(_on_game_started)
	controller.action_rejected.connect(_on_action_rejected)
	controller.disconnected.connect(_on_disconnected)
	controller.connect_to_server(server_url)

	var seq := _connect_seq
	if not is_inside_tree():
		return
	await get_tree().create_timer(CONNECT_TIMEOUT_SECONDS).timeout
	if seq == _connect_seq and controller != null and not controller.is_connected_to_server():
		_drop_controller()
		screen.show_connect_stage()
		screen.set_status(SERVER_UNREACHABLE_FORMAT % server_url)

func _on_room_entered(room_id: String, player_id: int, host: bool) -> void:
	_my_player_id = player_id
	_enter_waiting_room(room_id, host)

func _enter_waiting_room(room_id: String, host: bool) -> void:
	_is_host = host
	_private_selected = false
	_set_option = null
	_set_display_label = null
	screen.enter_waiting_room(room_id, host)

	var label := Label.new()
	label.text = CONTENT_SET_LABEL
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	screen.options_box.add_child(label)
	if host:
		_set_option = OptionButton.new()
		_set_option.custom_minimum_size = Vector2(SET_OPTION_WIDTH, 0)
		_set_option.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_set_option.item_selected.connect(_on_set_selected)
		screen.options_box.add_child(_set_option)
	else:
		# Read-only: a guest sees the host's current choice, live.
		_set_display_label = Label.new()
		_set_display_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		screen.options_box.add_child(_set_display_label)

func _on_lobby_updated(players: Array, host_id: int, available_sets: Array, config: Dictionary) -> void:
	_player_colors.clear()
	for p in players:
		_player_colors[int(p["id"])] = int(p.get("color", 0))
	_available_sets = available_sets

	# The host left and the server passed the role on to this player.
	if (host_id == _my_player_id) != _is_host:
		_enter_waiting_room(screen.room_id, host_id == _my_player_id)
	_refresh_content_set(config)
	screen.update_players(players, _my_player_id, Rules.MIN_PLAYERS, Rules.MAX_PLAYERS)

	if _in_game:
		_in_game = false
		screen.set_status(PLAYER_LEFT_STATUS if players.size() < Rules.MIN_PLAYERS else "")
		back_in_lobby.emit()

## What the host can pick: every public set the server offers, then this
## device's own private sets. Guests only see the name of the choice.
func _refresh_content_set(config: Dictionary) -> void:
	var selected_set_id: String = str(config.get("content_set_id", ""))
	if _set_display_label != null:
		_set_display_label.text = str(config.get("content_set_name", ""))
	if _set_option == null:
		return

	_host_choices.clear()
	for set_meta in _available_sets:
		var role_ids: Array = []
		for role in set_meta["roles"]:
			role_ids.append(role["id"])
		_host_choices.append({"id": str(set_meta["id"]), "name": str(set_meta["name"]), "role_ids": role_ids, "custom_set": {}})
	for set in ContentLibrary.load_local():
		var role_ids: Array = []
		for role in set.roles:
			role_ids.append(role.id)
		_host_choices.append({"id": set.id, "name": ContentLibrary.PRIVATE_NAME_FORMAT % set.name, "role_ids": role_ids, "custom_set": set.to_dict()})

	_set_option.clear()
	for i in range(_host_choices.size()):
		_set_option.add_item(_host_choices[i]["name"])
		# A private set is what is selected only if this host sent it -
		# a public set that happens to share its id comes first in the list.
		if _host_choices[i]["id"] == selected_set_id and _host_choices[i]["custom_set"].is_empty() != _private_selected:
			_set_option.select(i)

## Every role and every group of the chosen set take part - the same
## configuration the local setup screen starts with.
func _on_set_selected(index: int) -> void:
	var choice: Dictionary = _host_choices[index]
	_private_selected = not choice["custom_set"].is_empty()
	controller.configure_game(choice["id"], choice["role_ids"], {"mode": "all"}, choice["custom_set"])

func _on_game_started() -> void:
	_in_game = true
	# The host's title is already in its loading state from clicking
	# "Spiel starten" - give everyone else the same moment.
	if visible and not screen.is_loading():
		screen.begin_loading()
	game_started.emit(controller, _player_colors.duplicate())

## While a Partie runs, client/main.gd shows rejections itself.
func _on_action_rejected(reason: String) -> void:
	if not _in_game:
		screen.show_error(reason)

func _on_disconnected() -> void:
	var was_in_game := _in_game
	_drop_controller()
	_in_game = false
	screen.show_disconnected()
	if was_in_game:
		back_in_lobby.emit()
