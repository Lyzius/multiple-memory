## Multiple Memory, as the frame sees it (see GameModule in addons/shared):
## the facts about the game and how to run it - its room, its state and
## events off the wire, its playing screen.
class_name MultipleMemoryGame
extends GameModule

func _init() -> void:
	id = "multiple_memory"
	name = "Multiple Memory"
	description = "Memory mit Gruppen statt Paaren: Bilder und Texte finden, die zusammengehören."
	min_players = MemoryRules.MIN_PLAYERS
	max_players = MemoryRules.MAX_PLAYERS

## context: the ContentCatalog every room of the server picks its set from
## (none for a local game - the set comes along with the configuration).
func create_room(room_id: String, host_peer_id: int, context = null) -> GameRoom:
	return MultipleMemoryRoom.new(room_id, host_peer_id, context as ContentCatalog)

func decode_state(data: Dictionary):
	return MemoryGameState.from_dict(data)

func decode_event(data: Dictionary) -> GameEvent:
	return MemoryEvent.from_dict(data)

func current_player_id(state) -> int:
	var memory_state := state as MemoryGameState
	if memory_state.phase != MemoryGameState.Phase.PLAYING:
		return -1
	return memory_state.current_player_id()

func create_view() -> GameView:
	return MemoryGameView.new()

## Most groups first; equal scores keep their seating order.
func ranking(state) -> Array:
	var players: Array = (state as MemoryGameState).players
	var order: Array = range(players.size())
	order.sort_custom(func(a: int, b: int) -> bool:
		if players[a].score != players[b].score:
			return players[a].score > players[b].score
		return a < b
	)
	var result: Array = []
	for i in order:
		result.append({"id": players[i].id, "name": players[i].display_name, "score": players[i].score})
	return result

func score_text(score: int) -> String:
	return "1 Gruppe" if score == 1 else "%d Gruppen" % score
