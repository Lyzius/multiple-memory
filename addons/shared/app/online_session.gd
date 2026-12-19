## A game played online: GameClient's messages turned into the game's own
## state and events (with the game's GameModule), and the screen's wishes
## turned into messages. The client stays the lobby's - this only listens
## and sends for as long as the game screen is up.
class_name OnlineSession
extends GameSession

var client: GameClient

func _init(p_module: GameModule, p_client: GameClient, p_player_colors: Dictionary) -> void:
	module = p_module
	client = p_client
	my_player_id = client.my_player_id
	player_colors = p_player_colors
	client.game_started.connect(_on_game_started)
	client.game_updated.connect(_on_game_updated)
	client.game_ended.connect(func(): ended.emit())
	client.action_rejected.connect(func(reason: String): action_rejected.emit(reason))
	client.advance_votes_updated.connect(func(count: int, total: int, possible: bool):
		info["voters"] = total
		info["can_advance"] = possible
		advance_votes_updated.emit(count, total, possible)
	)
	client.end_votes_updated.connect(func(count: int, total: int):
		info["voters"] = total
		end_votes_updated.emit(count, total)
	)
	client.player_disconnected.connect(_note_away)
	client.player_reconnected.connect(_note_back)
	# A game that began before anyone listened (the screen is built right
	# after the first game_started).
	if not client.last_game_data.is_empty():
		_take(client.last_game_data)

func send_action(action: Dictionary, _player_id: int = -1) -> void:
	client.send_action(action)

func vote_advance() -> void:
	client.vote_advance()

func vote_end() -> void:
	client.vote_end()

func leave_to_lobby() -> void:
	client.return_to_lobby()
	ended.emit()

func _on_game_started(data: Dictionary) -> void:
	var events := _take(data)
	game_started.emit(state, events)

func _on_game_updated(data: Dictionary) -> void:
	var events := _take(data)
	state_updated.emit(state, events)

func _take(data: Dictionary) -> Array:
	state = module.decode_state(data.get("state", {}))
	var new_info: Dictionary = data.get("info", {})
	# Start-only data (e.g. a game's pictures) stays until the next start.
	if data.get("type") == "game_started":
		info = new_info.duplicate()
	else:
		info.merge(new_info, true)
	var events: Array = []
	for e in data.get("events", []):
		events.append(module.decode_event(e))
	_note_state()
	return events
