## Renders the board as a grid of CardView instances and translates clicks
## into a single board_position signal. Knows nothing about Rules/GameState
## directly - the owning controller script (client/main.gd) is the only
## place that talks to the Game Core, this just reflects what it's told.
class_name BoardView
extends GridContainer

signal card_pressed(board_position: int)

const CardViewScene: PackedScene = preload("res://client/scenes/card_view.tscn")

var _card_views: Dictionary = {}

func build(card_count: int, grid_columns: int) -> void:
	for child in get_children():
		child.queue_free()
	_card_views.clear()
	columns = grid_columns
	for i in range(card_count):
		var view: CardView = CardViewScene.instantiate()
		view.setup(i)
		view.pressed.connect(_on_card_pressed.bind(i))
		add_child(view)
		_card_views[i] = view

## board_position lookups are guarded because a caller may hold a delayed
## update (client/main.gd's miss-reveal timer) scheduled against a board
## that gets rebuilt for a new game before that delay elapses.
func show_hidden(board_position: int) -> void:
	if _card_views.has(board_position):
		_card_views[board_position].show_hidden()

func show_revealed(board_position: int, content_type: String, content_ref: String) -> void:
	if _card_views.has(board_position):
		_card_views[board_position].show_revealed(content_type, content_ref)

func show_matched(board_position: int, content_ref: String) -> void:
	if _card_views.has(board_position):
		_card_views[board_position].show_matched(content_ref)

func _on_card_pressed(board_position: int) -> void:
	card_pressed.emit(board_position)
