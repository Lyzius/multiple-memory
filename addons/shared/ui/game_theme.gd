## The adjustments all games make to Godot's default look, in one place -
## applied once to a window, from where every control in it (popups and
## dialogs included) inherits them. Components with a look of their own
## (SegmentedControl, DialogButton, ...) keep it; this is only what should
## hold for every control of a kind.
##
## Currently one thing: text on buttons sits a little lower. Godot centers
## a label by the font's full line height, which leaves it looking slightly
## too high inside a button - a small baseline shift evens that out.
##
## Usage, once at start:
##   GameTheme.apply(get_window())
class_name GameTheme
extends RefCounted

## How far button labels are moved down, as a fraction of the font's height.
const BUTTON_LABEL_OFFSET := 0.05
## Every kind of button that draws a label with a font of its own type.
const BUTTON_TYPES := ["Button", "OptionButton", "MenuButton"]

static func apply(window: Window) -> void:
	var theme := Theme.new()
	var lowered := FontVariation.new()
	lowered.base_font = ThemeDB.fallback_font
	lowered.baseline_offset = BUTTON_LABEL_OFFSET
	for button_type in BUTTON_TYPES:
		theme.set_font("font", button_type, lowered)
	window.theme = theme
