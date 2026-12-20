## Multiple Memory's board: a grid of MemoryCardView instances that translates
## clicks into a single card_pressed signal. The one piece of a playing
## screen that is this game's own - everything around it (player bar, end
## dialog, layout) is the shared GameScreen from addons/shared, which
## centers this in its board_slot.
##
## Knows nothing about MemoryRules/MemoryGameState directly - whoever owns it is the
## only place that talks to the Game Core, this just reflects what it's
## told.
class_name BoardView
extends GridContainer

signal card_pressed(board_position: int)
## A card that already lies open was clicked.
signal open_card_pressed(board_position: int)

const CARD_GAP := 8
## Cards never get smaller than this; a board that still doesn't fit then
## has to be scrolled by whoever shows it.
const MIN_CARD_EDGE := 40.0
## ...and where there is room to spare, they grow up to this.
const MAX_CARD_EDGE := 140.0
## A nicely shaped board may cost some card size: a layout is considered
## as long as its cards are at least this fraction of the largest possible.
const SHAPE_TOLERANCE := 0.8

## How wide and how high the board may get, in pixels (0 = no limit). The
## grid arranges itself within that: on a narrow, upright screen with
## fewer columns and more rows, and with more cards than fit at full size
## with smaller cards - so the whole board stays in view.
var available_width: float = 0.0:
	set(value):
		available_width = value
		_update_layout()
var available_height: float = 0.0:
	set(value):
		available_height = value
		_update_layout()

var _card_views: Dictionary = {}  # board_position -> MemoryCardView
var _textures: Dictionary = {}    # image id -> Texture2D

func _init() -> void:
	add_theme_constant_override("h_separation", CARD_GAP)
	add_theme_constant_override("v_separation", CARD_GAP)

## The pictures of the set in play (ContentSet.images) - call before the
## first card of a game is revealed.
func set_images(images: Dictionary) -> void:
	_textures = ContentImages.to_textures(images)

## A fresh, fully face-down board.
func build(card_count: int) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_card_views.clear()
	for i in range(card_count):
		var view := MemoryCardView.new()
		view.setup(i)
		view.pressed.connect(func(): card_pressed.emit(i))
		view.open_card_pressed.connect(func(): open_card_pressed.emit(i))
		add_child(view)
		_card_views[i] = view
	_update_layout()

## Cards as large as the available area allows (never larger than
## MAX_CARD_EDGE) - and among the layouts that come close to that
## (SHAPE_TOLERANCE), the best shaped one: a full rectangle, at least as
## wide as high and as close to a square as the card count allows - 24
## cards as 6 x 4, 40 as 8 x 5. Only if there is no such rectangle, the
## last row stays partly empty.
func _update_layout() -> void:
	var count: int = _card_views.size()
	if count == 0:
		return
	var best_edge := -1.0
	for candidate in range(1, count + 1):
		best_edge = maxf(best_edge, _edge_for(candidate, count))
	var best_columns := 1
	var best_rank: Array = []
	for candidate in range(1, count + 1):
		var edge: float = _edge_for(candidate, count)
		if edge < best_edge * SHAPE_TOLERANCE:
			continue
		var rank: Array = _shape_rank(candidate, count)
		rank.append(-edge)
		if best_rank.is_empty() or rank < best_rank:
			best_columns = candidate
			best_rank = rank
	columns = best_columns
	var chosen_edge: float = _edge_for(best_columns, count)
	for view in _card_views.values():
		view.set_edge(chosen_edge)

## How good a board of this many columns looks - smaller is better.
func _shape_rank(column_count: int, card_count: int) -> Array:
	var rows: int = int(ceil(float(card_count) / column_count))
	var full: bool = card_count % column_count == 0
	if full and column_count >= rows:
		return [0, column_count - rows]
	var square: int = int(ceil(sqrt(card_count)))
	return [1 if full else 2, absi(column_count - square)]

## How large a card can be with this many columns.
func _edge_for(column_count: int, card_count: int) -> float:
	var rows: int = int(ceil(float(card_count) / column_count))
	var edge: float = MAX_CARD_EDGE
	if available_width > 0.0:
		edge = minf(edge, (available_width + CARD_GAP) / column_count - CARD_GAP)
	if available_height > 0.0:
		edge = minf(edge, (available_height + CARD_GAP) / rows - CARD_GAP)
	return maxf(floorf(edge), MIN_CARD_EDGE)

func card_at(board_position: int) -> MemoryCardView:
	return _card_views.get(board_position)

## board_position lookups are guarded because a caller may hold a delayed
## update (a miss-reveal timer) scheduled against a board that gets
## rebuilt for a new game before that delay elapses.
func show_hidden(board_position: int) -> void:
	if _card_views.has(board_position):
		_card_views[board_position].show_hidden()

## content_ref is the text itself for a text card, the id of one of the
## set's pictures for an image card.
func show_revealed(board_position: int, content_type: String, content_ref: String) -> void:
	if _card_views.has(board_position):
		_card_views[board_position].show_revealed(content_ref, _picture_for(content_type, content_ref))

## A found card leaves the board; its place stays empty.
func remove_card(board_position: int) -> void:
	if _card_views.has(board_position):
		_card_views[board_position].remove()

## Every removed card back in its place, face up - the whole board, as it
## is shown once the game is over.
func restore_cards() -> void:
	for view in _card_views.values():
		view.restore()

## Frames exactly these cards, in this color - [] for none.
func set_outlined(positions: Array, color: Color = Color.WHITE) -> void:
	for board_position in _card_views:
		_card_views[board_position].set_outline(color if positions.has(board_position) else Color.TRANSPARENT)

func _picture_for(content_type: String, content_ref: String) -> Texture2D:
	if content_type != ContentRole.TYPE_IMAGE:
		return null
	return _textures.get(content_ref)
