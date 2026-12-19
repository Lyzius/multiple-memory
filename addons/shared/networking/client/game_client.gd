## A client's connection to a GameServer: LobbyClient's lobby, plus the
## messages every game shares (see GameServer for the protocol). Hands the
## game's own data on as it came - turning it into the game's state and
## events is OnlineSession's job, with the game's GameModule.
class_name GameClient
extends LobbyClient

## A fresh game or round. data: {"state", "events", "info"} - "resumed":
## true when it is the running game sent again after a reconnect.
signal game_started(data: Dictionary)
signal game_updated(data: Dictionary)
## The game was ended for everyone in it ("Beenden").
signal game_ended
signal advance_votes_updated(count: int, total: int, possible: bool)
signal end_votes_updated(count: int, total: int)
## Someone in the game lost their connection; the afk_* values say how
## long the server waits on their turn (0: it doesn't act for them).
signal player_disconnected(player_id: int, afk_initial_ms: int, afk_repeat_ms: int)
signal player_reconnected(player_id: int)
## reconnect() worked. player_colors: peer_id -> color index.
signal reconnected(room_id: String, player_id: int, is_host: bool, player_colors: Dictionary)
signal reconnect_failed(reason: String)

## Reason codes only a reconnect() answer has - an error carrying one is
## reconnect_failed, not a refused move.
const RECONNECT_ERROR_REASONS := ["invalid_reconnect_token", "not_in_room"]

## Proves this seat after a dropped connection (see reconnect()).
var reconnect_token: String = ""
## The last game_started/game_updated, so whoever starts listening late
## (a game screen built right after a game began) still gets the state.
var last_game_data: Dictionary = {}

## Host only, waiting room: the game's settings, live for everyone.
func configure(config: Dictionary) -> void:
	send({"type": "configure", "config": config})

func start_game() -> void:
	send({"type": "start_game"})

## A move - the game decides what it looks like and whether it is legal.
func send_action(action: Dictionary) -> void:
	send({"type": "action", "action": action})

func vote_advance() -> void:
	send({"type": "advance"})

func vote_end() -> void:
	send({"type": "end_game"})

func return_to_lobby() -> void:
	last_game_data = {}
	send({"type": "return_to_lobby"})

func reconnect(token: String) -> void:
	send({"type": "reconnect", "token": token})

func _on_room_entered(data: Dictionary) -> void:
	reconnect_token = str(data.get("reconnect_token", ""))

func _on_message(data: Dictionary) -> void:
	if data.get("type") == "error" and RECONNECT_ERROR_REASONS.has(str(data.get("reason", ""))):
		reconnect_failed.emit(str(data["reason"]))
		return
	super(data)

func _on_game_message(message_type: String, data: Dictionary) -> void:
	match message_type:
		"game_started":
			last_game_data = data
			game_started.emit(data)
		"game_updated":
			last_game_data = data
			game_updated.emit(data)
		"game_ended":
			last_game_data = {}
			game_ended.emit()
		"advance_update":
			advance_votes_updated.emit(int(data["count"]), int(data["total"]), bool(data.get("possible", true)))
		"end_update":
			end_votes_updated.emit(int(data["count"]), int(data["total"]))
		"player_disconnected":
			player_disconnected.emit(int(data["player_id"]), int(data.get("afk_initial_ms", 0)), int(data.get("afk_repeat_ms", 0)))
		"player_reconnected":
			player_reconnected.emit(int(data["player_id"]))
		"reconnected":
			my_player_id = int(data["player_id"])
			var colors: Dictionary = {}
			for p in data.get("players", []):
				colors[int(p["id"])] = int(p.get("color", 0))
			reconnected.emit(str(data["room_id"]), my_player_id, bool(data["is_host"]), colors)
