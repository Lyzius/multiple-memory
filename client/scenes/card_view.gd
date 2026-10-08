## One card button on the board. Cards never move once dealt, so
## board_position is a stable identifier for the whole game - deliberately
## not named "position", which Control already uses for on-screen placement.
##
## The flip is purely cosmetic (Entwicklungsauftrag §15): it runs on a Tween
## after the Game Core has already resolved the turn, and never delays or
## blocks any subsequent action.
class_name CardView
extends Button

const FLIP_HALF_DURATION := 0.08

var board_position: int = -1

func _ready() -> void:
	pivot_offset = size / 2.0

func setup(p_board_position: int) -> void:
	board_position = p_board_position
	text = "?"
	disabled = false
	modulate = Color.WHITE
	scale = Vector2.ONE

func show_hidden() -> void:
	_flip_to("?", Color.WHITE, false)

## content_type is unused today (both roles render as plain text until real
## image textures are added) but kept in the signature so callers don't
## need to change when that happens.
func show_revealed(_content_type: String, content_ref: String) -> void:
	_flip_to(content_ref, Color.WHITE, true)

func show_matched(content_ref: String) -> void:
	_flip_to(content_ref, Color(0.65, 1.0, 0.65), true)

func _flip_to(new_text: String, new_modulate: Color, make_disabled: bool) -> void:
	var tween := create_tween()
	tween.tween_property(self, "scale:x", 0.05, FLIP_HALF_DURATION)
	tween.tween_callback(func() -> void:
		text = new_text
		modulate = new_modulate
		disabled = make_disabled
	)
	tween.tween_property(self, "scale:x", 1.0, FLIP_HALF_DURATION)
