## One room's lifecycle: Lobby -> Playing -> Finished -> (play_again |
## return_to_lobby) -> Lobby ... Mirrors Color Party's Room/RoomManager
## split (see ARCHITECTURE.md), but Memory has no multi-round GameMatch
## layer on top - every Partie is independent and always starts every
## player's score at 0 (Entwicklungsauftrag analysis: "immer nur ein
## Durchgang pro Partie").
##
## peer_id doubles as player_id, same simplification Color Party made -
## fine for the same reason: a small, trusted set of players per room.
class_name Room
extends RefCounted

var id: String
var host_peer_id: int
var player_order: Array[int] = []
var player_names: Dictionary = {}   # peer_id -> String
var player_colors: Dictionary = {}  # peer_id -> String (display-only, no rule meaning)
var started: bool = false
var game_state: GameState

var _content_sets: Array[ContentSet]
var _content_set_id: String = ""
var _active_role_ids: Array = []
var _group_selection: Dictionary = {"mode": "all"}

func _init(p_id: String, p_host_peer_id: int, content_sets: Array[ContentSet]) -> void:
	id = p_id
	host_peer_id = p_host_peer_id
	_content_sets = content_sets
	if not content_sets.is_empty():
		_apply_default_config(content_sets[0])

func _apply_default_config(set: ContentSet) -> void:
	_content_set_id = set.id
	var role_ids: Array = []
	for role in set.roles:
		role_ids.append(role.id)
	_active_role_ids = role_ids
	_group_selection = {"mode": "all"}

func add_player(peer_id: int, name: String, color_name: String) -> String:
	if started:
		return "game_already_started"
	if player_order.has(peer_id):
		return "already_in_room"
	if player_order.size() >= Rules.MAX_PLAYERS:
		return "room_full"
	player_order.append(peer_id)
	player_names[peer_id] = name
	player_colors[peer_id] = color_name
	return ""

func remove_player(peer_id: int) -> void:
	player_order.erase(peer_id)
	player_names.erase(peer_id)
	player_colors.erase(peer_id)
	if peer_id == host_peer_id and not player_order.is_empty():
		host_peer_id = player_order[0]

func is_empty() -> bool:
	return player_order.is_empty()

## Host-only pre-game configuration. Broadcasting the result to every
## player is the caller's (GameServer's) job, not this class'.
func configure(peer_id: int, content_set_id: String, active_role_ids: Array, group_selection: Dictionary) -> String:
	if started:
		return "game_already_started"
	if peer_id != host_peer_id:
		return "not_host"
	if _find_set(content_set_id) == null:
		return "unknown_content_set"
	_content_set_id = content_set_id
	_active_role_ids = active_role_ids.duplicate()
	_group_selection = group_selection.duplicate()
	return ""

func lobby_config() -> Dictionary:
	return {
		"content_set_id": _content_set_id,
		"active_role_ids": _active_role_ids.duplicate(),
		"group_selection": _group_selection.duplicate(),
	}

## Returns {"state":..., "events":...} on success (same shape as
## Rules.start_game()) or {"error": String}.
func start(peer_id: int, seed: int) -> Dictionary:
	if started:
		return {"error": "game_already_started"}
	if peer_id != host_peer_id:
		return {"error": "not_host"}
	var set := _find_set(_content_set_id)
	if set == null:
		return {"error": "unknown_content_set"}
	var result: Dictionary = Rules.start_game(set, _active_role_ids, _group_selection, player_order, player_names, seed)
	if result.has("error"):
		return result
	game_state = result["state"]
	started = true
	return result

## Returns {"events":...} on success or {"error": String}.
func try_flip_card(peer_id: int, position: int) -> Dictionary:
	if not started:
		return {"error": "game_not_playing"}
	var action := FlipCardAction.new(peer_id, position)
	var error := Rules.validate(game_state, action)
	if error != "":
		return {"error": error}
	return {"events": Rules.apply(game_state, action)}

## Same configuration, fresh shuffle, scores back to 0 (a new GameState).
func play_again(peer_id: int, seed: int) -> Dictionary:
	if peer_id != host_peer_id:
		return {"error": "not_host"}
	started = false
	return start(peer_id, seed)

func return_to_lobby(peer_id: int) -> String:
	if peer_id != host_peer_id:
		return "not_host"
	started = false
	game_state = null
	return ""

func _find_set(set_id: String) -> ContentSet:
	for s in _content_sets:
		if s.id == set_id:
			return s
	return null
