## The frame every game's playing screen shares, taken from Color Party's
## game screen: the player bar at the top, the game's own board centered
## in everything below it, and the end-of-game dialog on top. This screen
## owns the layout only - the blanks are filled by the game:
##
##   player_bar   what each player's entry says (see PlayerBar.update())
##   top_slot     optional line(s) between the player bar and the board
##                (Color Party: why a move was refused). Empty takes no
##                space.
##   board_slot   the board itself - the one part of a playing screen that
##                is specific to a game (Color Party: the pyramid, Multiple
##                Memory: the card grid). Add exactly one Control; it is
##                kept centered and scrolls if it outgrows the window.
##   bottom_slot  optional row pinned below the board (Color Party: the
##                hand of cards). Empty takes no space.
##
## Usage:
##   var screen := GameScreen.new()
##   parent.add_child(screen)
##   screen.board_slot.add_child(my_board)
##   screen.player_bar.update([...])
##   # once the game is over:
##   screen.show_end_dialog("Spielende", ranked, "Noch ein Spiel (%d/%d)", total, true)
##   screen.advance_pressed.connect(...)
class_name GameScreen
extends Control

## Relayed from the end dialog, so callers connect once instead of to
## every freshly built dialog.
## board_area() changed - the window was resized, the player bar wrapped
## to another row, ...
signal board_area_changed
## "Beenden" was clicked - and, where one person decides, confirmed. Where
## several have to agree this is one vote; see enable_quit().
signal quit_requested
signal advance_pressed
signal back_to_lobby_pressed

const TOP_PADDING := 20
const BOTTOM_PADDING := 20
const VIEW_BOARD_BUTTON := "Spielfeld ansehen"
const SHOW_RESULT_BUTTON := "Ergebnis anzeigen"
## Extra width (left + right together) of the "Ergebnis anzeigen" button
## beyond its text - the theme button is very tight around it.
const SHOW_RESULT_BUTTON_EXTRA_WIDTH := 44
## Minimum distance that button keeps to whatever is below the board.
const SHOW_RESULT_BUTTON_BOTTOM_GAP := 6

## How the end dialog writes one line of its ranking - see
## EndGameDialog.line_format. Set before show_end_dialog().
var end_dialog_line_format: String = "%d. %s (%s)"

var _board_scroll: ScrollContainer

const QUIT_BUTTON := "Beenden"
const QUIT_VOTE_FORMAT := "Beenden (%d/%d)"
const QUIT_QUESTION := "Spiel wirklich beenden?"
## Distance of the "Beenden" button from the top right corner.
const QUIT_MARGIN := 20
const QUIT_BUTTON_MIN_SIZE := Vector2(104, 38)

## "Beenden", top right. Hidden until a game asks for it (enable_quit()).
var quit_button: Button
var _quit_enabled := false
var _quit_voters := 1

var player_bar: PlayerBar
var top_slot: VBoxContainer
var board_slot: CenterContainer
var bottom_slot: VBoxContainer
## null while no end-of-game dialog is showing.
var end_dialog: EndGameDialog

## "Ergebnis anzeigen" - brings the dialog back after "Spielfeld ansehen"
## hid it. An overlay, not part of the layout: showing or hiding it must
## not move the board.
var _show_result_button: Button

func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_PASS

	# PASS on every pure-layout wrapper (and on this screen itself), so a
	# click into empty space reaches whoever owns or extends this screen
	# (Color Party deselects a card on it).
	var root_box := VBoxContainer.new()
	root_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_box.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(root_box)

	_add_spacer(root_box, TOP_PADDING)

	player_bar = PlayerBar.new()
	root_box.add_child(player_bar)

	top_slot = VBoxContainer.new()
	top_slot.mouse_filter = Control.MOUSE_FILTER_PASS
	root_box.add_child(top_slot)

	# ScrollContainer so a board taller than the window scrolls instead of
	# pushing the bottom row off screen; the CenterContainer inside keeps
	# it centered (a ScrollContainer alone would left-align it).
	var board_scroll := ScrollContainer.new()
	board_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	board_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	root_box.add_child(board_scroll)
	_board_scroll = board_scroll
	board_scroll.resized.connect(func(): board_area_changed.emit())

	board_slot = CenterContainer.new()
	board_slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	board_slot.size_flags_vertical = Control.SIZE_EXPAND_FILL
	board_slot.mouse_filter = Control.MOUSE_FILTER_PASS
	board_scroll.add_child(board_slot)

	bottom_slot = VBoxContainer.new()
	bottom_slot.mouse_filter = Control.MOUSE_FILTER_PASS
	root_box.add_child(bottom_slot)

	_add_spacer(root_box, BOTTOM_PADDING)

	quit_button = Button.new()
	quit_button.visible = false
	quit_button.custom_minimum_size = QUIT_BUTTON_MIN_SIZE
	quit_button.anchor_left = 1.0
	quit_button.anchor_right = 1.0
	quit_button.offset_left = -QUIT_MARGIN
	quit_button.offset_right = -QUIT_MARGIN
	quit_button.offset_top = QUIT_MARGIN
	quit_button.offset_bottom = QUIT_MARGIN
	quit_button.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	quit_button.pressed.connect(_on_quit_pressed)
	add_child(quit_button)

	_show_result_button = Button.new()
	_show_result_button.text = SHOW_RESULT_BUTTON
	_show_result_button.visible = false
	_show_result_button.pressed.connect(func():
		_show_result_button.visible = false
		if end_dialog != null:
			end_dialog.box.visible = true
	)
	add_child(_show_result_button)

	# The dialog sits on the board, wherever layout puts that: the player
	# bar may wrap to two rows and push the board down, the board itself
	# grows as a game fills it. Re-placed every time either settles.
	resized.connect(_place_end_dialog)
	board_slot.child_entered_tree.connect(func(child: Node):
		if child is Control:
			(child as Control).item_rect_changed.connect(_place_end_dialog)
	)

## The game is over and the result is out of the way: "Spielfeld ansehen".
func is_viewing_board() -> bool:
	return end_dialog != null and not end_dialog.box.visible

## Replaces any dialog already showing. Parameters are EndGameDialog.setup()'s.
## The dialog covers the board; "Spielfeld ansehen" in it hides it again so
## the final board can be looked at, "Ergebnis anzeigen" brings it back.
func show_end_dialog(title: String, ranked_players: Array, advance_button_format: String, total_players: int, show_back_to_lobby: bool, back_to_lobby_label: String = "Zurück zur Lobby") -> void:
	close_end_dialog()
	quit_button.visible = false
	end_dialog = EndGameDialog.new()
	end_dialog.line_format = end_dialog_line_format
	add_child(end_dialog)
	end_dialog.setup(title, ranked_players, advance_button_format, total_players, show_back_to_lobby, back_to_lobby_label)
	end_dialog.advance_pressed.connect(func(): advance_pressed.emit())
	end_dialog.back_to_lobby_pressed.connect(func(): back_to_lobby_pressed.emit())

	var dialog := end_dialog
	dialog.add_button_above_advance(VIEW_BOARD_BUTTON).pressed.connect(func():
		dialog.box.visible = false
		_show_result_button.visible = true
		_place_show_result_button()
	)
	# Placed by hand from here on (see _place_end_dialog) - and only after
	# this frame's layout pass, when the board's rect is final.
	dialog.box.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_place_end_dialog.call_deferred()

## queue_free() rather than free(): this is typically reached from inside
## the dialog's own button handlers, which still touch it after emitting.
func close_end_dialog() -> void:
	_show_result_button.visible = false
	if end_dialog != null:
		end_dialog.visible = false
		end_dialog.queue_free()
		end_dialog = null
	quit_button.visible = _quit_enabled

## Offers "Beenden" for the game that starts now. voters: how many people
## have to agree before it actually ends.
##   1 (a local game)  the click asks "really?" first (ConfirmDialog), then
##                     quit_requested is emitted.
##   2 or more         every click is a vote: quit_requested is emitted at
##                     once, the button shows "(n/N)" and waits - report
##                     the votes with update_quit_votes(). Ending the game
##                     once everyone agreed is the caller's (server's) job.
## Hidden while the end dialog is up - the game is over by then anyway.
func enable_quit(voters: int = 1) -> void:
	_quit_enabled = true
	_quit_voters = voters
	quit_button.disabled = false
	quit_button.visible = end_dialog == null
	_update_quit_text(0)

func update_quit_votes(count: int, total: int) -> void:
	_quit_voters = total
	_update_quit_text(count)

func _update_quit_text(count: int) -> void:
	quit_button.text = QUIT_VOTE_FORMAT % [count, _quit_voters] if _quit_voters >= 2 else QUIT_BUTTON

func _on_quit_pressed() -> void:
	if _quit_voters >= 2:
		quit_button.disabled = true
		quit_requested.emit()
		return
	ConfirmDialog.ask(self, QUIT_QUESTION, QUIT_BUTTON).confirmed.connect(func(): quit_requested.emit())

## The room the board has between the player bar (and top_slot) above and
## bottom_slot below - what a game sizes its board for if it wants all of
## it on screen without scrolling. See board_area_changed.
func board_area() -> Vector2:
	return _board_scroll.size

func update_advance_votes(count: int, total: int) -> void:
	if end_dialog != null:
		end_dialog.update_advance_votes(count, total)

## See EndGameDialog.set_advance_possible().
func set_advance_possible(possible: bool) -> void:
	if end_dialog != null:
		end_dialog.set_advance_possible(possible)

## The board's rect in this screen's own coordinates; empty while there is
## no board or it has not been laid out yet.
func _board_rect() -> Rect2:
	if board_slot.get_child_count() == 0:
		return Rect2()
	var board := board_slot.get_child(0) as Control
	if board == null or board.size.y <= 1.0:
		return Rect2()
	return Rect2(board.global_position - global_position, board.size)

## Centers the dialog on the board - on the screen while there is none.
func _place_end_dialog() -> void:
	if end_dialog == null or not is_instance_valid(end_dialog.box):
		return
	var center: Vector2 = size * 0.5
	var board := _board_rect()
	if board.size.y > 0.0:
		center = board.get_center()
	end_dialog.box.position = (center - end_dialog.box.size * 0.5).round()
	if _show_result_button.visible:
		_place_show_result_button()

## Horizontally centered, in the middle of the gap between the board's
## bottom edge and whatever follows below it - clamped to sit just above
## that if the gap is too small.
func _place_show_result_button() -> void:
	# Zero the width override first so this stays idempotent - otherwise
	# each call would read the already-widened size and widen it again.
	_show_result_button.custom_minimum_size.x = 0
	_show_result_button.reset_size()
	_show_result_button.custom_minimum_size.x = _show_result_button.size.x + SHOW_RESULT_BUTTON_EXTRA_WIDTH
	_show_result_button.reset_size()
	var button_height: float = _show_result_button.size.y
	var below_top: float = bottom_slot.global_position.y - global_position.y
	var board := _board_rect()
	var board_bottom: float = board.end.y if board.size.y > 0.0 else below_top
	var y: float = (board_bottom + below_top) * 0.5 - button_height * 0.5
	y = minf(y, below_top - button_height - SHOW_RESULT_BUTTON_BOTTOM_GAP)
	_show_result_button.position = Vector2((size.x - _show_result_button.size.x) * 0.5, y).round()

func _add_spacer(parent: Control, height: int) -> void:
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, height)
	spacer.mouse_filter = Control.MOUSE_FILTER_PASS
	parent.add_child(spacer)
