## Complete state of a single Memory Partie (one full board, start to finish -
## Entwicklungsauftrag §1a: immer genau ein Durchgang pro Partie). MemoryRules.
## start_game() creates it; afterwards each turn is
## MemoryGameState + FlipCardAction -> MemoryRules.validate() -> MemoryRules.apply() -> same
## MemoryGameState (mutated) + Events.
class_name MemoryGameState
extends RefCounted

enum Phase { PLAYING, FINISHED }

var phase: int = Phase.PLAYING
var group_size: int = 2
var cards: Array[MemoryCard] = []        # index == MemoryCard.position
var pending_positions: Array[int] = []  # revealed, not yet resolved this turn
var players: Array[MemoryPlayerState] = []
var turn_order: Array[int] = []     # player ids, index 0 = current starting order
var current_player_index: int = 0
var rng: SeededRng                   # never read again after start_game(); not serialized

func current_player_id() -> int:
	return turn_order[current_player_index]

func get_player(player_id: int) -> MemoryPlayerState:
	for p in players:
		if p.id == player_id:
			return p
	return null

func get_card(position: int) -> MemoryCard:
	if position < 0 or position >= cards.size():
		return null
	return cards[position]

func is_fully_matched() -> bool:
	for c in cards:
		if c.state != MemoryCard.STATE_MATCHED:
			return false
	return true

## Full-fidelity serialization, including every card's hidden content. Never
## send this as-is while any card.state is still "hidden" - see the
## network-layer filter that strips it (Entwicklungsauftrag §26).
func to_dict() -> Dictionary:
	var cards_data: Array = []
	for c in cards:
		cards_data.append(c.to_dict())
	var players_data: Array = []
	for p in players:
		players_data.append(p.to_dict())
	return {
		"phase": phase,
		"group_size": group_size,
		"cards": cards_data,
		"pending_positions": pending_positions.duplicate(),
		"players": players_data,
		"turn_order": turn_order.duplicate(),
		"current_player_index": current_player_index,
	}

static func from_dict(data: Dictionary) -> MemoryGameState:
	var state := MemoryGameState.new()
	state.phase = data["phase"]
	state.group_size = data["group_size"]
	var cards: Array[MemoryCard] = []
	for cd in data["cards"]:
		cards.append(MemoryCard.from_dict(cd))
	state.cards = cards
	var pending: Array[int] = []
	for pos in data["pending_positions"]:
		pending.append(int(pos))
	state.pending_positions = pending
	var players: Array[MemoryPlayerState] = []
	for pd in data["players"]:
		players.append(MemoryPlayerState.from_dict(pd))
	state.players = players
	var turn_order: Array[int] = []
	for pid in data["turn_order"]:
		turn_order.append(int(pid))
	state.turn_order = turn_order
	state.current_player_index = data["current_player_index"]
	return state
