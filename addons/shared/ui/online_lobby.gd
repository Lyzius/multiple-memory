## The start screen and waiting room of an online game, working: LobbyScreen
## (the look) connected to a LobbyClient (the connection). Everything here
## is the same for every game - connect on "Lobby erstellen"/"Beitreten",
## give up on a server that never answers, enter the waiting room, keep the
## player list current, take over as host when the host leaves, show the
## server's refusals, come back when a game is over.
##
## A game extends this and fills in what is its own:
##   _create_client()   its LobbyClient subclass
##   _build_options()   what the host can set before starting (and what
##                      guests see of it) - goes into the waiting room
##   _update_options()  ... kept current from each lobby update
##   _request_start()   what "Spiel starten" sends
## and calls notify_game_started() once its client reports that a game
## began.
##
## Owns the client for as long as the player is online. During a game the
## owner merely hides this view, so the waiting room and its live
## connection are still there when everyone returns.
class_name OnlineLobby
extends Control

## A game began - `client` already holds whatever the server sent with it.
## player_colors is peer_id -> accent color index.
signal game_started(client: LobbyClient, player_colors: Dictionary)
## The connection dropped during a game - show this view again. Leaving a
## game the regular way is the owner's business (it calls leave_game()).
signal back_in_lobby
## One of the create_alternatives passed to build() was pressed.
signal alternative_requested(id)

## Start the client with `-- --server=ws://host:port` to use another
## server than the game's default, e.g. one on this machine.
const SERVER_ARGUMENT := "--server="
## An unreachable server never answers at all - give up after this long
## instead of showing "Verbinde..." forever.
const CONNECT_TIMEOUT_SECONDS := 5.0
const SERVER_UNREACHABLE_FORMAT := "Server nicht erreichbar (%s)."
const ERROR_MESSAGES := {
	"invalid_player_name": "Bitte einen Namen eingeben.",
	"not_host": "Das darf nur der Host.",
}

var client: LobbyClient
var screen: LobbyScreen
var server_url: String = ""
var my_player_id: int = -1
var is_host: bool = false
var in_game: bool = false
## peer_id -> accent color index, as of the last lobby update.
var player_colors: Dictionary = {}
## Start unlocks once this many players are in the room; shown as "n/max".
var min_players: int = 2
var max_players: int = 2

## Bumped on every connect attempt, so a stale timeout can't fire against
## a newer one.
var _connect_seq: int = 0

## default_server_url unless the command line names another (see
## SERVER_ARGUMENT). Returns true if the default is in use.
func use_server(default_server_url: String) -> bool:
	server_url = server_from_arguments(default_server_url)
	return server_url == default_server_url

## default_server_url unless the command line names another.
static func server_from_arguments(default_server_url: String) -> String:
	var url := default_server_url
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(SERVER_ARGUMENT):
			url = arg.substr(SERVER_ARGUMENT.length())
	return url

## Builds the screen. Call once, before this is added to the tree; the
## parameters are LobbyScreen.setup()'s.
func build(title_text: String, footer_text: String = "", create_alternatives: Array = [], accent_colors: Array = GameColors.PLAYER_COLORS) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen = LobbyScreen.new()
	screen.setup(title_text, accent_colors, footer_text, null, create_alternatives)
	screen.error_messages.merge(ERROR_MESSAGES)
	screen.create_requested.connect(func(player_name: String, color_index: int):
		_connect_then(func(): client.create_room(player_name, color_index))
	)
	screen.join_requested.connect(func(room_code: String, player_name: String, color_index: int):
		_connect_then(func(): client.join_room(room_code, player_name, color_index))
	)
	screen.alternative_requested.connect(func(id): alternative_requested.emit(id))
	screen.start_requested.connect(_request_start)
	screen.leave_requested.connect(leave)
	add_child(screen)

## Closes the connection and goes back to the connect stage - "Lobby
## verlassen", and also how an owner leaves a running game.
func leave() -> void:
	_drop_client()
	in_game = false
	screen.show_connect_stage()

## To be called by the game's subclass when its client reports that a game
## began (the first one in a room, and every one after it).
func notify_game_started() -> void:
	in_game = true
	# The host's title is already in its loading state from clicking
	# "Spiel starten" - give everyone else the same moment.
	if visible and not screen.is_loading():
		screen.begin_loading()
	game_started.emit(client, player_colors.duplicate())

## The player has left a game, but not the room: the waiting room (kept
## current all along) is what they return to.
func leave_game() -> void:
	in_game = false

## Takes over a client that is already connected and already in a room -
## e.g. after resuming a dropped connection - instead of going through
## "Lobby erstellen"/"Beitreten". The waiting room is shown as if the room
## had just been entered; a lobby update fills in the players.
func adopt_client(existing_client: LobbyClient, room_id: String, player_id: int, host: bool) -> void:
	_drop_client()
	client = existing_client
	if client.get_parent() != null:
		client.get_parent().remove_child(client)
	add_child(client)
	_wire_client()
	my_player_id = player_id
	_enter_waiting_room(room_id, host)

func _drop_client() -> void:
	_connect_seq += 1
	if client != null:
		client.disconnect_from_server()
		client.queue_free()
		client = null
	my_player_id = -1

## Every create/join starts from a fresh connection, then sends `request`
## once it is open.
func _connect_then(request: Callable) -> void:
	_drop_client()
	client = _create_client()
	add_child(client)
	client.connected.connect(request)
	_wire_client()
	client.connect_to_server(server_url)

	var seq := _connect_seq
	if not is_inside_tree():
		return
	await get_tree().create_timer(CONNECT_TIMEOUT_SECONDS).timeout
	if seq == _connect_seq and client != null and not client.is_connected_to_server():
		_drop_client()
		screen.show_connect_stage()
		screen.set_status(SERVER_UNREACHABLE_FORMAT % server_url)

func _wire_client() -> void:
	client.room_created.connect(func(room_id: String, player_id: int): _on_room_entered(room_id, player_id, true))
	client.room_joined.connect(func(room_id: String, player_id: int): _on_room_entered(room_id, player_id, false))
	client.lobby_updated.connect(_on_lobby_updated)
	client.action_rejected.connect(_on_action_rejected)
	client.disconnected.connect(_on_disconnected)

func _on_room_entered(room_id: String, player_id: int, host: bool) -> void:
	my_player_id = player_id
	_enter_waiting_room(room_id, host)

func _enter_waiting_room(room_id: String, host: bool) -> void:
	is_host = host
	screen.enter_waiting_room(room_id, host)
	_build_options(screen.options_box, host)

func _on_lobby_updated(players: Array, host_id: int, data: Dictionary) -> void:
	player_colors.clear()
	for p in players:
		player_colors[int(p["id"])] = int(p.get("color", 0))

	# The host left and the server passed the role on to this player.
	if (host_id == my_player_id) != is_host:
		_enter_waiting_room(screen.room_id, host_id == my_player_id)
	_update_options(data)
	screen.update_players(players, my_player_id, min_players, max_players, bool(data.get("game_running", false)))

## While a game runs, its own screen deals with refusals.
func _on_action_rejected(reason: String) -> void:
	if not in_game:
		screen.show_error(reason)

func _on_disconnected() -> void:
	var was_in_game := in_game
	_drop_client()
	in_game = false
	screen.show_disconnected()
	if was_in_game:
		back_in_lobby.emit()

## Override: the game's own LobbyClient subclass, with its signals wired.
func _create_client() -> LobbyClient:
	return LobbyClient.new()

## Override: fill the freshly built waiting room's options_box - controls
## for the host, a read-only view of the same for everyone else.
func _build_options(_options_box: VBoxContainer, _host: bool) -> void:
	pass

## Override: bring those controls up to date. data: the whole lobby_update.
func _update_options(_data: Dictionary) -> void:
	pass

## Override: the host pressed "Spiel starten".
func _request_start() -> void:
	pass
