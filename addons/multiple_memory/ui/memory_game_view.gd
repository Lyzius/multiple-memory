## Multiple Memory's playing screen: the board (BoardView) in GameView's
## frame, and what the player bar and the result say. The same screen for a
## game on one device and online - the session decides who may flip.
##
## Every turn is already resolved when its events arrive; what this adds is
## only how it is seen: a complete turn's cards stay face up for a moment
## (REVEAL_DELAY) before they flip back (a miss) or leave the board (a
## found group), and the player bar moves on to the next player only once
## a miss is face down again.
##
## A click on an open picture card shows it enlarged until the next click
## (a text can be read as it is); cards
## about to leave or flip back wait for that. Once the game is over and the
## board is looked at, clicks frame cards instead: a card its whole group,
## a player everything they found.
class_name MemoryGameView
extends GameView

const REVEAL_DELAY := 1.0
## Space the board keeps to the left and right screen edge.
const BOARD_SIDE_MARGIN := 16
const ZOOM_FACTOR := 2.5
const ZOOM_DURATION := 0.15
## What an enlarged card keeps to the screen's edges.
const ZOOM_MARGIN := 12.0
const RESULT_TITLE := "Spielende"

var _board_view: BoardView
## While a missed turn's cards still lie open: nobody flips anything, and
## the player bar keeps showing whose turn that was (_turn_shown_id).
var _miss_open := false
var _turn_shown_id := -1
## The enlarged card, above everything else - null while there is none.
var _zoomed: MemoryCardView
## Cards whose time is up, but one of them is enlarged: they flip back or
## leave once it no longer is.
var _waiting_for_zoom := false
## What is framed right now ("card:<group>", "player:<id>" or "") - the
## same click again takes the frames away.
var _outlined_key := ""
## Bumped with every new Partie - guards the delayed updates below.
var _generation := 0

signal _zoom_closed

func _build() -> void:
	_board_view = BoardView.new()
	_board_view.card_pressed.connect(_on_card_pressed)
	_board_view.open_card_pressed.connect(_on_open_card_pressed)
	player_bar.player_pressed.connect(_on_player_pressed)
	board_slot.add_child(_board_view)
	# The board arranges itself within the room it has: fewer columns on a
	# narrow, upright screen, smaller cards for a big set.
	resized.connect(_fit_board)
	resized.connect(_close_zoom)
	board_area_changed.connect(_fit_board)

## A fresh, fully face-down board - or, after a reconnect, the board as it
## stands.
func _on_game_started(state, events: Array) -> void:
	var memory_state := state as MemoryGameState
	_generation += 1
	_close_zoom()
	_outlined_key = ""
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
		# The game goes on (online): what waited is settled first.
		if _waiting_for_zoom:
			_close_zoom()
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
	_close_zoom()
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
	await _cards_were_seen(positions)
	if generation != _generation:
		return
	for pos in positions:
		_board_view.show_hidden(pos)
	_miss_open = false
	_refresh_player_bar()

## A found group is not marked in any way: its cards lie open for as long
## as missed ones do, then leave the board.
func _remove_positions_after_delay(positions: Array[int], generation: int) -> void:
	await _cards_were_seen(positions)
	if generation != _generation:
		return
	for pos in positions:
		_board_view.remove_card(pos)

## REVEAL_DELAY - and as long as one of the cards is enlarged.
func _cards_were_seen(positions: Array[int]) -> void:
	await get_tree().create_timer(REVEAL_DELAY).timeout
	if _zoomed != null and positions.has(_zoomed.board_position):
		_waiting_for_zoom = true
		await _zoom_closed

## The last group gets its moment too before the result covers the board.
func _show_game_finished_after_delay(generation: int) -> void:
	await get_tree().create_timer(REVEAL_DELAY).timeout
	if generation != _generation:
		return
	_show_game_finished()

## The result above the whole board again, every card back and face up.
func _show_game_finished() -> void:
	_close_zoom()
	_clear_outlines()
	_board_view.restore_cards()
	show_result(RESULT_TITLE)

func _on_open_card_pressed(board_position: int) -> void:
	if is_viewing_board():
		var group_id: String = session.state.get_card(board_position).group_id
		_toggle_outlines("card:" + group_id, [group_id], Color.WHITE)
	elif session.state.phase == MemoryGameState.Phase.PLAYING and _board_view.card_at(board_position).picture() != null:
		_zoom(board_position)

func _on_player_pressed(index: int) -> void:
	if is_viewing_board():
		var player: MemoryPlayerState = session.state.players[index]
		_toggle_outlines("player:%d" % player.id, player.found_group_ids, player_color(player.id))

func _toggle_outlines(key: String, group_ids: Array, color: Color) -> void:
	if key == _outlined_key:
		_clear_outlines()
		return
	_outlined_key = key
	var positions: Array = []
	for card in session.state.cards:
		if group_ids.has(card.group_id):
			positions.append(card.position)
	_board_view.set_outlined(positions, color)

func _clear_outlines() -> void:
	_outlined_key = ""
	_board_view.set_outlined([])

## Shows the card ZOOM_FACTOR times as large, above where it lies - moved
## as far as it takes to be all on screen (and smaller only if the screen
## has no room for it). It lies above the board instead of growing in it:
## there it would be cut off at the board's edges.
func _zoom(board_position: int) -> void:
	_close_zoom()
	var card: MemoryCardView = _board_view.card_at(board_position)
	var edge: float = minf(card.size.x * ZOOM_FACTOR, minf(size.x, size.y) - 2 * ZOOM_MARGIN)
	var center: Vector2 = card.get_global_rect().get_center() - global_position
	_zoomed = card.enlarged_copy(edge)
	_zoomed.open_card_pressed.connect(_close_zoom)
	add_child(_zoomed)
	_zoomed.size = Vector2(edge, edge)
	var margin := Vector2(ZOOM_MARGIN, ZOOM_MARGIN)
	_zoomed.position = (center - _zoomed.size / 2.0).clamp(margin, size - _zoomed.size - margin)
	# Grows out of the card it belongs to.
	_zoomed.pivot_offset = _zoomed.size / 2.0
	var target: Vector2 = _zoomed.position
	_zoomed.scale = card.size / edge
	_zoomed.position = center - _zoomed.size / 2.0
	var tween := _zoomed.create_tween().set_parallel()
	tween.tween_property(_zoomed, "scale", Vector2.ONE, ZOOM_DURATION)
	tween.tween_property(_zoomed, "position", target, ZOOM_DURATION)

func _close_zoom() -> void:
	if _zoomed == null:
		return
	var closing := _zoomed
	_zoomed = null
	_waiting_for_zoom = false
	closing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var card: MemoryCardView = _board_view.card_at(closing.board_position)
	if card == null:
		closing.queue_free()
	else:
		var tween := closing.create_tween().set_parallel()
		tween.tween_property(closing, "scale", card.size / closing.size, ZOOM_DURATION)
		tween.tween_property(closing, "position", card.get_global_rect().get_center() - global_position - closing.size / 2.0, ZOOM_DURATION)
		tween.chain().tween_callback(closing.queue_free)
	_zoom_closed.emit()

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
