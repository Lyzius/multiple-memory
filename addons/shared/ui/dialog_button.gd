## Factory for a button styled to stand out against a dark dialog
## background (e.g. an end-of-game result dialog) - border + rounded
## corners + generous padding, distinct normal/hover/pressed/disabled
## fills. Just a Button factory function, not a dialog itself - the
## dialog's actual content/layout stays per-game (score display, "Miese"
## breakdown, etc. are not generic).
class_name DialogButton
extends RefCounted

const CORNER_RADIUS := 8
const MARGIN_X := 16
const MARGIN_Y := 8

static func create(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bg := {
		"normal": GameColors.DIALOG_BUTTON_BG,
		"hover": GameColors.DIALOG_BUTTON_BG_HOVER,
		"pressed": GameColors.DIALOG_BUTTON_BG_PRESSED,
		"disabled": GameColors.DIALOG_BUTTON_BG_DISABLED,
		"focus": GameColors.DIALOG_BUTTON_BG,
	}
	for state_name in bg:
		var sb := StyleBoxFlat.new()
		sb.bg_color = bg[state_name]
		sb.set_border_width_all(1)
		sb.border_color = GameColors.DIALOG_BUTTON_BORDER
		sb.set_corner_radius_all(CORNER_RADIUS)
		sb.content_margin_left = MARGIN_X
		sb.content_margin_right = MARGIN_X
		sb.content_margin_top = MARGIN_Y
		sb.content_margin_bottom = MARGIN_Y
		button.add_theme_stylebox_override(state_name, sb)
	return button
