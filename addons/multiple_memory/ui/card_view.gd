## One card on the board. Cards never move once dealt, so board_position
## is a stable identifier for the whole game - deliberately not named
## "position", which Control already uses for on-screen placement.
##
## A card shows either a text or a picture, depending on the role it was
## dealt for (ContentRole.TYPE_TEXT / TYPE_IMAGE).
##
## The flip is purely cosmetic (Entwicklungsauftrag §15): it runs on a Tween
## after the Game Core has already resolved the turn, and never delays or
## blocks any subsequent action.
class_name MemoryCardView
extends Button

## A click on a card that already lies open (`pressed` is only for the
## ones face down).
signal open_card_pressed

const CARD_SIZE := Vector2(96, 96)
## Text on a card shrinks along with a card smaller than CARD_SIZE, down
## to this.
const MIN_FONT_SIZE := 8
const PICTURE_MARGIN := 6
const FLIP_HALF_DURATION := 0.08
const HIDDEN_TEXT := "?"
const BASE_FONT_SIZE := 16
## Room a text keeps to the card's edge, on a card of CARD_SIZE.
const TEXT_MARGIN := 7
const REMOVE_DURATION := 0.2
const OUTLINE_WIDTH := 4
## How far the outline reaches beyond the card, into the gap around it.
const OUTLINE_OVERLAP := 2

var board_position: int = -1

var _picture: TextureRect
var _removed := false
## What the card says - `text` is this, arranged to fit (CardTextFitter).
var _content: String = HIDDEN_TEXT
var _edge: float = CARD_SIZE.x
var _fade: Tween
var _flip: Tween
var _outline: Panel
## The click going on began on the open card - the one that turned it over
## does not count.
var _open_click := false

func _init() -> void:
	custom_minimum_size = CARD_SIZE
	text = HIDDEN_TEXT
	clip_text = true

	_picture = TextureRect.new()
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	# Without this the node refuses to be smaller than its texture and
	# would blow the card open.
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_picture.offset_left = PICTURE_MARGIN
	_picture.offset_top = PICTURE_MARGIN
	_picture.offset_right = -PICTURE_MARGIN
	_picture.offset_bottom = -PICTURE_MARGIN
	add_child(_picture)

	_outline = Panel.new()
	_outline.visible = false
	_outline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_outline.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, -OUTLINE_OVERLAP)
	add_child(_outline)
	gui_input.connect(_on_gui_input)

	# The flip squashes the card around its own center, wherever the grid
	# ends up placing it.
	resized.connect(func(): pivot_offset = size / 2.0)

## A card of another size than CARD_SIZE - smaller for a board with more
## cards than fit, larger where there is room to spare: what is on it
## shrinks or grows along.
func set_edge(edge: float) -> void:
	custom_minimum_size = Vector2(edge, edge)
	_edge = edge
	var factor: float = edge / CARD_SIZE.x
	_layout_text()
	var margin: float = roundf(PICTURE_MARGIN * minf(factor, 1.0))
	_picture.offset_left = margin
	_picture.offset_top = margin
	_picture.offset_right = -margin
	_picture.offset_bottom = -margin

func setup(p_board_position: int) -> void:
	board_position = p_board_position

## True while the card lies face down.
func is_hidden() -> bool:
	return _content == HIDDEN_TEXT

## True while the card lies face up on the board.
func is_open() -> bool:
	return disabled and not _removed and not is_hidden()

## A frame in this color around the card; a transparent one for none.
func set_outline(color: Color) -> void:
	_outline.visible = color.a > 0.0
	var style := StyleBoxFlat.new()
	style.draw_center = false
	style.border_color = color
	style.set_border_width_all(OUTLINE_WIDTH)
	style.set_corner_radius_all(OUTLINE_WIDTH + OUTLINE_OVERLAP)
	_outline.add_theme_stylebox_override("panel", style)

func is_outlined() -> bool:
	return _outline.visible

## The same card, open, in another size - for looking at it closely.
func enlarged_copy(edge: float) -> MemoryCardView:
	var copy := MemoryCardView.new()
	copy.setup(board_position)
	copy.disabled = true
	copy._content = _content
	copy._picture.texture = _picture.texture
	copy._edge = edge
	copy.ready.connect(func(): copy.set_edge(edge))
	return copy

func _on_gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click == null or click.button_index != MOUSE_BUTTON_LEFT:
		return
	if click.pressed:
		_open_click = is_open()
	elif _open_click and is_open() and Rect2(Vector2.ZERO, size).has_point(click.position):
		open_card_pressed.emit()

## What the card says, as one line - `text` may show it on several, and
## in a smaller size, so that all of it fits.
func content_text() -> String:
	return _content

func _show_text(content: String) -> void:
	_content = content
	_layout_text()

## A text is always shown whole: on several lines if need be, smaller if
## that is not enough, and a word too long for the card is split at a
## syllable - see CardTextFitter.
func _layout_text() -> void:
	var factor: float = _edge / CARD_SIZE.x
	var base_size: int = maxi(MIN_FONT_SIZE, roundi(BASE_FONT_SIZE * factor))
	var room: float = _edge - 2.0 * roundf(TEXT_MARGIN * factor)
	var fitted: Dictionary = CardTextFitter.fit(_content, get_theme_font("font"), base_size, mini(MIN_FONT_SIZE, base_size), room, room)
	text = fitted["text"]
	add_theme_font_size_override("font_size", fitted["font_size"])

## True once the card was taken off the board (see remove()).
func is_removed() -> bool:
	return _removed

## The picture currently shown, or null for a text card / a hidden card.
func picture() -> Texture2D:
	return _picture.texture

func show_hidden() -> void:
	_flip_to(HIDDEN_TEXT, null, false)

## Exactly one of the two is shown: `picture` if given, else `content_text`.
func show_revealed(content_text: String, picture: Texture2D = null) -> void:
	_flip_to("" if picture != null else content_text, picture, true)

## Takes a found card off the board: it fades away, its place stays
## empty, so every other card stays where it is.
func remove() -> void:
	_removed = true
	disabled = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	_fade_to(0.0)

## Puts a removed card back in its place, face up as it was found - for
## looking at the whole board once the game is over.
func restore() -> void:
	_removed = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_fade_to(1.0)

func _fade_to(alpha: float) -> void:
	if _fade != null:
		_fade.kill()
	_fade = create_tween()
	_fade.tween_property(self, "modulate:a", alpha, REMOVE_DURATION)

func _flip_to(new_text: String, new_picture: Texture2D, make_disabled: bool) -> void:
	if _flip != null:
		_flip.kill()
	var tween := create_tween()
	_flip = tween
	tween.tween_property(self, "scale:x", 0.05, FLIP_HALF_DURATION)
	tween.tween_callback(func() -> void:
		_show_text(new_text)
		_picture.texture = new_picture
		disabled = make_disabled
	)
	tween.tween_property(self, "scale:x", 1.0, FLIP_HALF_DURATION)
