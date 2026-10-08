## One card button on the board. Cards never move once dealt, so
## board_position is a stable identifier for the whole game - deliberately
## not named "position", which Control already uses for on-screen placement.
class_name CardView
extends Button

var board_position: int = -1

func setup(p_board_position: int) -> void:
	board_position = p_board_position
	show_hidden()

func show_hidden() -> void:
	text = "?"
	disabled = false
	modulate = Color.WHITE

## content_type is unused today (both roles render as plain text until
## Phase 4 adds real image textures) but kept in the signature so callers
## don't need to change when that happens.
func show_revealed(_content_type: String, content_ref: String) -> void:
	text = content_ref
	disabled = true

func show_matched(content_ref: String) -> void:
	text = content_ref
	disabled = true
	modulate = Color(0.65, 1.0, 0.65)
