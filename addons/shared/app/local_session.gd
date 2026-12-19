## A game played on one device, everyone taking turns at the same screen:
## the game's own room runs right here, driven by the very calls the server
## makes - so local and online play are the same game. Whatever the server
## would put to a vote, one click decides here.
class_name LocalSession
extends GameSession

## The seat the room counts as host - the first local player.
var _host_id: int = -1
var _room: GameRoom

## players: [{"id": int, "name": String, "color": int}] in seating order.
## context: what the app hands every room of this game (see
## GameModule.create_room()).
func _init(p_module: GameModule, players: Array, context = null) -> void:
	module = p_module
	_host_id = int(players[0]["id"])
	_room = module.create_room("LOCAL", _host_id, context)
	for p in players:
		var pid := int(p["id"])
		_room.add_player(pid, str(p["name"]), int(p.get("color", 0)))
		player_colors[pid] = int(p.get("color", 0))

func is_local() -> bool:
	return true

## The game's settings, as an app's local setup chose them. Returns "" or
## a reason code.
func configure(config: Dictionary) -> String:
	return _room.configure(_host_id, config)

## Returns "" or a reason code.
func start(seed: int = randi()) -> String:
	return _emit_result(_room.start(_host_id, seed), true)

func send_action(action: Dictionary, player_id: int = -1) -> void:
	var result := _room.apply_action(player_id, action)
	if result.has("error"):
		action_rejected.emit(result["error"])
		return
	_emit_result(result, false)

## Next round, or the same game again with a fresh deal.
func vote_advance() -> void:
	_emit_result(_room.advance(randi()), true)

## "Beenden" - already confirmed on the screen.
func vote_end() -> void:
	_room.end_game()
	ended.emit()

func leave_to_lobby() -> void:
	ended.emit()

func _emit_result(result: Dictionary, new_game: bool) -> String:
	if result.has("error"):
		return result["error"]
	# Exactly what a client would receive - so a game's screen can't tell
	# the difference.
	state = module.decode_state(_room.state_for(_host_id))
	if new_game:
		info = _room.start_info()
	info.merge(_room.update_info(), true)
	info["voters"] = 1
	var events: Array = []
	for e in result["events"]:
		events.append(module.decode_event(e.to_dict()))
	if new_game:
		game_started.emit(state, events)
	else:
		state_updated.emit(state, events)
	return ""
