## Small, unobtrusive label for the bottom of a start screen (e.g. which
## server the client connects to) - styling only. Positioning is the
## caller's job (depends on the surrounding layout), not this component's -
## typically anchored full-width at the bottom of the screen with
## horizontal_alignment CENTER already set here.
class_name FooterLabel
extends Label

@export var font_size: int = 11

func setup(p_text: String) -> void:
	text = p_text
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_theme_font_size_override("font_size", font_size)
	add_theme_color_override("font_color", GameColors.FOOTER_TEXT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
