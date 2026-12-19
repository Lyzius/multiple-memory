## Multiple Memory's playing screen: the board (BoardView) in GameView's
## frame, and what the player bar and the result say. The same screen for a
## game on one device and online - the session decides who may flip.
##
## Every turn is already resolved when its events arrive; what this adds is
## only how it is seen: a complete turn's cards stay face up for a moment
## (REVEAL_DELAY) before they flip back (a miss) or leave the board (a
## found group), and the player bar moves on to the next player only once
## a miss is face down again.
class_name MemoryGameView
extends GameView

const REVEAL_DELAY := 1.0
## Space the board keeps to the left and right screen edge.
const BOARD_SIDE_MARGIN := 16
const RESULT_TITLE := "Spielende"

var _board_view: BoardView
## While a missed turn's cards still lie open: nobody flips anything, and
## the player bar keeps showing whose turn that was (_turn_shown_id).
var _miss_open := false
var _turn_shown_id := -1
## Bumped with every new Partie - guards the delayed updates below.
var _generation := 0

func _build() -> void:
	_board_view = BoardView.new()
	_board_view.card_pressed.connect(_on_card_pressed)
	board_slot.add_child(_board_view)
	# The board arranges itself within the room it has: fewer columns on a
	# narrow, upright screen, smaller cards for a big set.
	resized.connect(_fit_board)
	board_area_changed.connect(_fit_board)

## A fresh, fully face-down board - or, after a reconnect, the board as it
## stands.
func _on_game_started(state, events: Array) -> void:
	var memory_state := state as MemoryGameState
	_generation += 1
	_miss_open = false
	_turn_shown_id = -1
	_board_view.set_images(session.info.get("images", {}))
	_board_view.build(memory_state.cards.size())
	for card in memory_state.cards:
		if card.state == MemoryCard.STATE_MATCHED:
			_board_view.remove_card(card.position)
		elif card.state == MemoryCard.STATE_REVEALED:
			_board_view.show_revealed(card.position, card.content_type, card.content_ref)
	_fit_board()
	_refresh_player_bar()
	_on_state_updated(state, events)
	if memory_state.phase == MemoryGameState.Phase.FINISHED:
		_show_game_finished()

func _on_state_updated(_state, events: Array) -> void:
	for event in events:
		_on_event(event)

func _on_event(event: MemoryEvent) -> void:
	if event is CardFlippedEvent:
		_board_view.show_revealed(event.position, event.content_type, event.content_ref)
	elif event is CardsHiddenAgainEvent:
		_hide_positions_after_delay(event.positions.duplicate(), _generation)
	elif event is GroupCompletedEvent:
		_remove_positions_after_delay(event.positions.duplicate(), _generation)
	elif event is GameFinishedEvent:
		_show_game_finished_after_delay(_generation)
	# The state is already the one after the whole turn; a flip alone never
	# passes the turn on in what is shown.
	_update_player_bar(event is CardFlippedEvent)

func _fit_board() -> void:
	_board_view.available_width = size.x - 2 * BOARD_SIDE_MARGIN
	_board_view.available_height = board_area().y

## Only whoever may act on this screen flips - and nobody while a miss
## still lies open. Whatever the server still refuses simply doesn't happen.
func _on_card_pressed(position: int) -> void:
	var state: MemoryGameState = session.state
	if state == null or state.phase != MemoryGameState.Phase.PLAYING or _miss_open:
		return
	var current_id: int = state.current_player_id()
	if not can_act(current_id):
		return
	session.send_action({"position": position}, current_id)

## A missed set of cards stays face up for a moment before flipping back.
## Not awaited by the caller, so it runs alongside the rest.
func _hide_positions_after_delay(positions: Array[int], generation: int) -> void:
	_miss_open = true
	await get_tree().create_timer(REVEAL_DELAY).timeout
	if generation != _generation:
		return
	for pos in positions:
		_board_view.show_hidden(pos)
	_miss_open = false
	_refresh_player_bar()

## A found group is not marked in any way: its cards lie open for as long
## as missed ones do, then leave the board.
func _remove_positions_after_delay(positions: Array[int], generation: int) -> void:
	await get_tree().create_timer(REVEAL_DELAY).timeout
	if generation != _generation:
		return
	for pos in positions:
		_board_view.remove_card(pos)

## The last group gets its moment too before the result covers the board.
func _show_game_finished_after_delay(generation: int) -> void:
	await get_tree().create_timer(REVEAL_DELAY).timeout
	if generation != _generation:
		return
	_show_game_finished()

## The result above the whole board again, every card back and face up.
func _show_game_finished() -> void:
	_board_view.restore_cards()
	show_result(RESULT_TITLE)

func _refresh_player_bar() -> void:
	_update_player_bar(false)

## Who is on turn shows in their own color, everyone else neutral; once the
## game is over, everyone does. Below each name: their groups.
func _update_player_bar(keep_turn: bool) -> void:
	var state: MemoryGameState = session.state
	if state == null:
		return
	var playing: bool = state.phase == MemoryGameState.Phase.PLAYING
	if playing and not _miss_open and not keep_turn:
		_turn_shown_id = state.current_player_id()
	var current_id: int = _turn_shown_id if playing else -1
	var entries: Array = []
	for player in state.players:
		entries.append({
			"name": player.display_name,
			"color": player_color(player.id),
			"highlighted": not playing or player.id == current_id,
			"name_suffix": afk_suffix(player.id) if playing and player.id == state.current_player_id() else "",
			"status_text": module.score_text(player.score),
		})
	player_bar.update(entries)
