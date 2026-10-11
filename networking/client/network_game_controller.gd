## Online counterpart to LocalGameController - same shape where the game
## screen is concerned (state, event_emitted, flip_card()), so client/main.gd
## drives its board/player bar/end dialog off either without caring which
## one it has. The difference: everything happens over the wire via
## NetworkClient/NetworkProtocol instead of calling Rules directly, and
## there are extra signals for the lobby stage.
##
## flip_card() can only ever answer asynchronously here (server
## round-trip): a rejection arrives later via action_rejected.
class_name NetworkGameController
extends Node

signal connected
signal room_created(room_id: String, player_id: int)
signal room_joined(room_id: String, player_id: int)
## players: [{"id", "name", "color"}], available_sets: [{"id", "name",
## "group_count", "roles"}], config: HolidayMemoryRoom.lobby_config().
## Also what the server sends when a running Partie is over for everyone
## (host chose "Zurück zur Lobby", or a player left) - see state.
signal lobby_updated(players: Array, host_id: int, available_sets: Array, config: Dictionary)
## A fresh Partie began - state is already set; its start events follow via
## event_emitted right after.
signal game_started
signal event_emitted(event: GameEvent)
signal action_rejected(reason: String)
signal disconnected
## Progress of the consensus "Noch ein Spiel" vote on the end dialog.
signal advance_votes_updated(count: int, total: int)

## null while no Partie is running (lobby stage). Hidden cards carry no
## content here - the server strips it (HolidayMemoryStateFilter).
var state: GameState
var my_player_id: int = -1
## The pictures of the set in play (ContentSet.images) - sent by the server
## once, right before a Partie starts.
var images: Dictionary = {}

var _client := NetworkClient.new()

func _init() -> void:
	_client.connected.connect(func(): connected.emit())
	_client.message_received.connect(_on_message)
	_client.disconnected.connect(func(): disconnected.emit())

func _process(_delta: float) -> void:
	_client.poll()

func connect_to_server(url: String) -> void:
	_client.connect_to_url(url)

func disconnect_from_server() -> void:
	_client.close()

func is_connected_to_server() -> bool:
	return _client.is_open()

func create_room(player_name: String, color_index: int = 0) -> void:
	_client.send({"type": "create_room", "player_name": player_name, "color": color_index})

func join_room(room_id: String, player_name: String, color_index: int = 0) -> void:
	_client.send({"type": "join_room", "room_id": room_id, "player_name": player_name, "color": color_index})

## Host-only, pre-game. The server re-broadcasts the lobby so everyone
## sees the current choice. custom_set: a set of the host's own
## (ContentSet.to_dict()), sent along instead of picking one the server
## already has - used for this lobby only.
func configure_game(content_set_id: String, active_role_ids: Array, group_selection: Dictionary, custom_set: Dictionary = {}) -> void:
	var message := {"type": "configure_game", "content_set_id": content_set_id, "active_role_ids": active_role_ids, "group_selection": group_selection}
	if not custom_set.is_empty():
		message["content_set"] = custom_set
	_client.send(message)

func start_game() -> void:
	_client.send({"type": "start_game"})

## player_id is ignored - the server knows who this connection is. Kept in
## the signature so it matches LocalGameController.flip_card().
func flip_card(_player_id: int, position: int) -> String:
	_client.send({"type": "action", "position": position})
	return ""

func play_again() -> void:
	_client.send({"type": "play_again"})

func return_to_lobby() -> void:
	_client.send({"type": "return_to_lobby"})

func _on_message(data: Dictionary) -> void:
	match data.get("type"):
		"room_created":
			my_player_id = int(data["player_id"])
			room_created.emit(str(data["room_id"]), my_player_id)
		"room_joined":
			my_player_id = int(data["player_id"])
			room_joined.emit(str(data["room_id"]), my_player_id)
		"lobby_update":
			state = null
			lobby_updated.emit(data["players"], int(data["host_id"]), data.get("available_sets", []), data.get("config", {}))
		"game_assets":
			images = data.get("images", {})
		"game_started":
			state = GameState.from_dict(data["state"])
			game_started.emit()
			_emit_events(data["events"])
		"state_update":
			state = GameState.from_dict(data["state"])
			_emit_events(data["events"])
		"advance_update":
			advance_votes_updated.emit(int(data["count"]), int(data["total"]))
		"error":
			action_rejected.emit(str(data.get("reason", "")))

func _emit_events(events_data: Array) -> void:
	for e in events_data:
		event_emitted.emit(GameEvent.from_dict(e))
