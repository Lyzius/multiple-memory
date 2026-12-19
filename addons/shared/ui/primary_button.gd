## The look of the one button a screen is there for ("Spiel starten"):
## light with dark text, set apart from the dark ones around it. Greyed out
## like any other button while it is disabled.
##
## Usage: PrimaryButton.apply(my_button)
class_name PrimaryButton
extends RefCounted

static func apply(button: Button) -> void:
	var colors := {
		"normal": GameColors.TAB_PILL_BG,
		"hover": GameColors.TAB_PILL_BG_HOVER,
		"pressed": GameColors.TAB_PILL_BG,
	}
	for state in colors:
		var base: StyleBox = ThemeDB.get_default_theme().get_stylebox(state, "Button")
		if base is StyleBoxFlat:
			var style: StyleBoxFlat = base.duplicate()
			style.bg_color = colors[state]
			button.add_theme_stylebox_override(state, style)
	for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(color_name, GameColors.TAB_ACTIVE_FONT_COLOR)
