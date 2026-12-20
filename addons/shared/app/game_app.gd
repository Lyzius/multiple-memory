## The frame every app is: the root of its client. It switches between the
## start screen/waiting room (GameLobby), the playing screen (the game's
## GameView), the local setup and whatever screens the app adds, and
## brings a player whose connection dropped back into their game.
##
## An app's main script extends this and decides only what is the app's
## own (see the hooks below):
##   _configure()             which game (GameModule), its server, and
##                            which of the frame's options it uses -
##                            local_mode, quit_enabled
##   _build_lobby_options()   what the host sets in the waiting room ...
##   _update_lobby_options()  ... and keeps current from the lobby updates
##   _on_lobby_built()        anything extra on the start screen (buttons
##                            to the app's own screens, error texts)
## and with local_mode:
##   _build_local_options()   the app's settings on the local setup screen
##   _prepare_local()         before that screen shows (e.g. load content)
##   _local_config()          the settings a local game starts with
##   _local_context()         what the game's room gets locally (see
##                            GameModule.create_room())
class_name GameApp
extends Control

## The player pressed the exit button (exit_text) on the start screen.
signal exit_requested

const LOCAL_MODE_ID := "local"
const LOCAL_BUTTON := "Lokal"
const LOCAL_START_ERROR_FORMAT := "Fehler beim Start: %s"

# --- What the app sets in _configure() ---
var module: GameModule
## The title on the start screen; the game's name if left empty.
var title_text: String = ""
## wss:// for the web build (an https page may not open a plain ws://).
## The command line overrides it: `-- --server=ws://localhost:9080`.
var default_server_url: String = ""
## The readable address shown small at the bottom of the start screen.
var display_server_url: String = ""
## Offer "Lokal" next to "Lobby erstellen": everyone at one device.
var local_mode: bool = false
## Offer "Beenden" during a game.
var quit_enabled: bool = false

# --- What whoever hosts this app sets before adding it to the tree ---
## Non-empty: a button with this text on the start screen, away from this
## app - for one game among several in a bigger app.
var exit_text: String = ""
## Non-empty: the start screen comes up ready to join this lobby.
var join_code: String = ""

var lobby: GameLobby
## null unless local_mode.
var local_setup: LocalSetupScreen
## The running game's screen and session - null while there is none.
var view: GameView
var session: GameSession

var _screens: Array[Control] = []
## Bumped whenever what is shown changes for another reason, so a switch
## still waiting on the loading title does not happen late.
var _view_generation := 0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# One UI for every screen shape, upright phones included.
	add_child(ContentScaler.new())
	GameTheme.apply(get_window())
	# Before any screen: it looks after every input field added from here on.
	add_child(TouchKeyboard.new())
	_configure()
	if title_text == "":
		title_text = module.name
	_build_lobby()
	if local_mode:
		_build_local_setup()
	_on_lobby_built()
	_build_exit_button()
	if join_code != "":
		lobby.screen.prepare_join(join_code)
	# A phone's locked screen kills the WebSocket while the page stays - it
	# comes back with the focus. A reloaded page is covered right below.
	get_window().focus_entered.connect(_on_window_focus_entered)
	if not _try_resume_session():
		show_lobby()

# ---------------------------------------------------------------------------
# Screens
# ---------------------------------------------------------------------------

## Adds one of the app's own screens (e.g. an editor); show it with
## show_screen(), come back with show_lobby().
func add_screen(screen: Control) -> void:
	screen.visible = false
	add_child(screen)
	_screens.append(screen)

func show_screen(screen: Control) -> void:
	for candidate in _screens:
		candidate.visible = candidate == screen
	if view != null:
		view.visible = view == screen

## The start screen or waiting room, as it currently is. Never touches the
## connection: after a game the waiting room is still there.
func show_lobby() -> void:
	_view_generation += 1
	_discard_game()
	show_screen(lobby)

## For the app's waiting-room controls: the host's settings, live to all.
func send_lobby_config(config: Dictionary) -> void:
	if lobby.game_client != null:
		lobby.game_client.configure(config)

func _build_lobby() -> void:
	lobby = GameLobby.new()
	lobby.session_key = module.id
	lobby.game_id = module.id
	lobby.min_players = module.min_players
	lobby.max_players = module.max_players
	lobby.build_options_callable = _build_lobby_options
	lobby.update_options_callable = _update_lobby_options
	var on_default_server: bool = lobby.use_server(default_server_url)
	var alternatives: Array = [{"id": LOCAL_MODE_ID, "label": LOCAL_BUTTON}] if local_mode else []
	lobby.build(title_text, display_server_url if on_default_server else lobby.server_url, alternatives)
	lobby.game_started.connect(_on_online_game_started)
	lobby.back_in_lobby.connect(show_lobby)
	lobby.alternative_requested.connect(func(id):
		if id == LOCAL_MODE_ID:
			_on_local_requested()
	)
	add_screen(lobby)

func _build_exit_button() -> void:
	if exit_text == "":
		return
	var exit_button := Button.new()
	exit_button.text = exit_text
	exit_button.custom_minimum_size = Vector2(LobbyScreen.CONTROL_WIDTH, 0)
	exit_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	exit_button.pressed.connect(func(): exit_requested.emit())
	lobby.screen.add_connect_extra(exit_button)

# ---------------------------------------------------------------------------
# A game
# ---------------------------------------------------------------------------

## The first game in a room (and the first after coming back to the
## waiting room). The screen is built right away, so nothing the server
## sends is missed; it only shows once the lobby's loading title is done.
func _on_online_game_started(client: LobbyClient, player_colors: Dictionary) -> void:
	_view_generation += 1
	var generation := _view_generation
	_start_game(OnlineSession.new(module, client as GameClient, player_colors))
	await lobby.screen.finish_loading()
	if generation == _view_generation and view != null:
		show_screen(view)

func _start_game(new_session: GameSession) -> void:
	_discard_game()
	session = new_session
	add_child(session)
	session.ended.connect(_on_game_ended)
	view = module.create_view()
	view.visible = false
	add_child(view)
	view.attach(session, quit_enabled)

func _discard_game() -> void:
	if view != null:
		view.queue_free()
		view = null
	if session != null:
		session.queue_free()
		session = null

## Back to where the player came from: the waiting room, or the local setup.
func _on_game_ended() -> void:
	if session != null and session.is_local():
		show_local_setup()
		return
	lobby.leave_game()
	show_lobby()

# ---------------------------------------------------------------------------
# Local games
# ---------------------------------------------------------------------------

func _build_local_setup() -> void:
	local_setup = LocalSetupScreen.new()
	local_setup.setup(title_text, module.min_players, module.max_players)
	_build_local_options(local_setup.options_box)
	local_setup.start_requested.connect(_on_local_start_requested)
	local_setup.back_requested.connect(show_lobby)
	add_screen(local_setup)

## "Lokal" on the start screen. Whatever the app prepares first (e.g.
## asking the server which sets there are) happens with the title in its
## loading state - the same moment "Lobby erstellen" gets.
func _on_local_requested() -> void:
	_view_generation += 1
	var generation := _view_generation
	lobby.screen.begin_loading()
	await _prepare_local()
	await lobby.screen.finish_loading()
	if generation != _view_generation:
		return
	local_setup.open(lobby.screen.player_name(), lobby.screen.color_index())
	show_local_setup()

## The local setup as it was last left.
func show_local_setup() -> void:
	_view_generation += 1
	_discard_game()
	local_setup.set_error("")
	show_screen(local_setup)

func _on_local_start_requested(players: Array) -> void:
	var generation := _view_generation
	var config: Dictionary = await _local_config()
	if generation != _view_generation or config.is_empty():
		return
	var local_session := LocalSession.new(module, players, _local_context())
	var error := local_session.configure(config)
	if error == "":
		_start_game(local_session)
		error = local_session.start()
	if error != "":
		_discard_game()
		local_setup.set_error(LOCAL_START_ERROR_FORMAT % error)
		return
	show_screen(view)

# ---------------------------------------------------------------------------
# Coming back after a dropped connection
# ---------------------------------------------------------------------------

func _on_window_focus_entered() -> void:
	if lobby.client != null and lobby.client.is_connected_to_server():
		return
	_try_resume_session()

## Silently takes the remembered seat again (see SessionStorage). Returns
## true if an attempt started - its outcome arrives later; false if there
## is nothing to resume.
func _try_resume_session() -> bool:
	var saved: Dictionary = SessionStorage.load(module.id)
	if saved.is_empty():
		return false
	show_lobby()
	lobby.leave()
	var client := GameClient.new()
	add_child(client)
	client.connected.connect(func(): client.reconnect(saved["token"]))
	client.reconnected.connect(func(room_id: String, player_id: int, is_host: bool, player_colors: Dictionary):
		_on_reconnected(client, room_id, player_id, is_host, player_colors)
	)
	client.reconnect_failed.connect(func(_reason: String):
		client.queue_free()
		SessionStorage.clear(module.id)
		show_lobby()
	)
	client.connect_to_server(saved["server_url"])
	return true

## The seat is back, and the lobby owns the connection again as if the
## room had just been entered. The running game follows right after and
## leads into the game screen like any game start.
func _on_reconnected(client: GameClient, room_id: String, player_id: int, is_host: bool, player_colors: Dictionary) -> void:
	lobby.adopt_client(client, room_id, player_id, is_host)
	lobby.player_colors = player_colors
	# No game to go back to after all: rather than a waiting room whose
	# player list only fills in with the next change, a fresh start screen.
	for i in range(2):
		await get_tree().process_frame
	if not lobby.in_game and lobby.client == client:
		lobby.leave()

# ---------------------------------------------------------------------------
# Hooks - what an app fills in
# ---------------------------------------------------------------------------

## Set module and the options above.
func _configure() -> void:
	pass

## The host's controls (and a guest's read-only view of them) for the
## waiting room; send changes with send_lobby_config().
func _build_lobby_options(_options_box: VBoxContainer, _host: bool) -> void:
	pass

## data: the whole lobby update, the game's settings included.
func _update_lobby_options(_data: Dictionary) -> void:
	pass

## The start screen exists (lobby.screen) - add to it here.
func _on_lobby_built() -> void:
	pass

func _build_local_options(_options_box: VBoxContainer) -> void:
	pass

## May await.
func _prepare_local() -> void:
	pass

## The settings a local game starts with, as the game's room takes them
## (see GameRoom.configure()). May await; {} means not now - the app has
## told the player why on the setup screen.
func _local_config() -> Dictionary:
	return {}

func _local_context():
	return null
