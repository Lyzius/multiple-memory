## The smallest game there is, to test the frame without a real one:
## players take turns adding to a counter, a round is over once it reaches
## `target`, a match has `rounds` rounds.
class_name FrameTestRoom
extends GameRoom

var target: int = 3
var rounds: int = 1
var round_number: int = 0
var total: int = 0
var turn_order: Array[int] = []
var turn_index: int = 0
var finished: bool = false

func _init(p_id: String, p_host_peer_id: int) -> void:
	super(p_id, p_host_peer_id, 2, 4)

func _configure(config: Dictionary) -> String:
	if int(config.get("target", target)) < 1:
		return "invalid_target"
	target = int(config.get("target", target))
	rounds = int(config.get("rounds", rounds))
	return ""

func _lobby_info() -> Dictionary:
	return {"target": target}

func _start_game(players: Array[int], seed: int) -> Dictionary:
	round_number = 0
	turn_order = players.duplicate()
	return _next_round(seed)

func _has_next_round() -> bool:
	return round_number < rounds

func _next_round(_seed: int) -> Dictionary:
	round_number += 1
	total = 0
	turn_index = 0
	finished = false
	return {"events": []}

## action: {"add": int}
func _apply_action(peer_id: int, action: Dictionary) -> Dictionary:
	if peer_id != _current_player_id():
		return {"error": "not_your_turn"}
	total += int(action.get("add", 1))
	turn_index = (turn_index + 1) % turn_order.size()
	finished = total >= target
	return {"events": []}

func _is_finished() -> bool:
	return finished

func _abort() -> void:
	turn_order.clear()

func _state_for(_peer_id: int) -> Dictionary:
	return {"total": total, "turn": _current_player_id()}

func _update_info() -> Dictionary:
	return {"round_number": round_number}

func _current_player_id() -> int:
	if finished or turn_order.is_empty():
		return -1
	return turn_order[turn_index]

func _auto_play(peer_id: int) -> Dictionary:
	return _apply_action(peer_id, {"add": 1})

func _skip_turn(_peer_id: int) -> Dictionary:
	turn_index = (turn_index + 1) % turn_order.size()
	return {"events": []}
