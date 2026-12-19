## The start screen and waiting room of a GameApp: OnlineLobby with a
## GameClient. What the host sets before starting comes from the app (see
## GameApp._build_lobby_options()); everything else - starting, noticing
## that a game began, remembering the seat for a reconnect - is here.
class_name GameLobby
extends OnlineLobby

## Refusals every game's server can answer with (see GameRoom).
const GAME_ERROR_MESSAGES := {
	"not_enough_players": "Es sind noch nicht genug Spieler da.",
	"game_already_started": "Das Spiel läuft schon.",
}

## func(options_box: VBoxContainer, host: bool) - see OnlineLobby._build_options().
var build_options_callable: Callable
## func(lobby_update: Dictionary)
var update_options_callable: Callable
## Where the seat is remembered for a reconnect (SessionStorage).
var session_key: String = ""
## What the server is told this lobby is for (see LobbyClient.game_id).
var game_id: String = ""

var game_client: GameClient:
	get:
		return client as GameClient

func build(title_text: String, footer_text: String = "", create_alternatives: Array = [], accent_colors: Array = GameColors.PLAYER_COLORS) -> void:
	super(title_text, footer_text, create_alternatives, accent_colors)
	screen.error_messages.merge(GAME_ERROR_MESSAGES)
	# Unlike a dropped connection, "Lobby verlassen" means done: the seat
	# must not be resumed on the next visit.
	screen.leave_requested.connect(func(): SessionStorage.clear(session_key))

func _create_client() -> LobbyClient:
	var new_client := GameClient.new()
	new_client.game_id = game_id
	return new_client

func _wire_client() -> void:
	super()
	game_client.game_started.connect(_on_client_game_started)

func _on_room_entered(room_id: String, player_id: int, host: bool) -> void:
	super(room_id, player_id, host)
	SessionStorage.save(session_key, game_client.reconnect_token, server_url)

## A game's first message is the step from the waiting room into it; the
## game screen follows every later one itself.
func _on_client_game_started(_data: Dictionary) -> void:
	if not in_game:
		notify_game_started()

func _request_start() -> void:
	game_client.start_game()

func _build_options(options_box: VBoxContainer, host: bool) -> void:
	if build_options_callable.is_valid():
		build_options_callable.call(options_box, host)

func _update_options(data: Dictionary) -> void:
	if update_options_callable.is_valid():
		update_options_callable.call(data)
