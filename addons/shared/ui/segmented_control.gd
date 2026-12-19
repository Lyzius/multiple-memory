## "Pille auf Spur" (wie iOS-Einstellungen/Airbnb-Toggle): eine sichtbar
## abgesetzte TRACK-Fläche umschließt N Tabs mit etwas Innenabstand, die
## aktive Option ist eine helle, klar vom Track abgesetzte PILLE statt nur
## ein dunkleres Grau - Form- UND Farbkontrast statt reinem
## Grauton-Vergleich. Entstanden in Color Partys Lobby ("Erstellen"/
## "Beitreten"), hier spielübergreifend: beliebig viele Optionen statt
## fest zwei, keine Icons (siehe shared/design/colors.gd für die Farben).
##
## Usage:
##   var control := SegmentedControl.new()
##   control.setup([{"id": "create", "label": "Erstellen"},
##                  {"id": "join", "label": "Beitreten"}])
##   control.selected.connect(func(id): ...)
##   parent.add_child(control)
class_name SegmentedControl
extends PanelContainer

## Emitted whenever the active option changes - both from a user click and
## from a programmatic select(id) call (not from the initial setup()).
signal selected(id)

@export var tab_height: int = 30
@export var tab_corner_radius: int = 5
@export var track_corner_radius: int = 6
@export var track_padding: int = 3
@export var gap: int = 4

var _buttons: Dictionary = {}  # id -> Button
var _group: ButtonGroup

## options: Array of {"id": Variant, "label": String}. The first option is
## selected by default. Call once; setup() again to replace all options.
func setup(options: Array) -> void:
	for c in get_children():
		c.queue_free()
	_buttons.clear()
	_group = ButtonGroup.new()

	var track_style := StyleBoxFlat.new()
	track_style.bg_color = GameColors.TAB_TRACK_BG
	track_style.set_corner_radius_all(track_corner_radius)
	track_style.content_margin_left = track_padding
	track_style.content_margin_right = track_padding
	track_style.content_margin_top = track_padding
	track_style.content_margin_bottom = track_padding
	add_theme_stylebox_override("panel", track_style)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", gap)
	add_child(row)

	for i in range(options.size()):
		var option: Dictionary = options[i]
		var button := _make_tab_button(option["label"])
		button.button_group = _group
		if i == 0:
			button.button_pressed = true
		var id = option["id"]
		button.toggled.connect(func(pressed: bool):
			if pressed:
				selected.emit(id)
		)
		row.add_child(button)
		_buttons[id] = button

## Programmatically activates the option with this id (no-op if unknown or
## already active). Fires `selected` like a user click would.
func select(id) -> void:
	if _buttons.has(id):
		_buttons[id].button_pressed = true

func _make_tab_button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.toggle_mode = true
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size = Vector2(0, tab_height)
	button.focus_mode = Control.FOCUS_NONE

	var active := StyleBoxFlat.new()
	active.bg_color = GameColors.TAB_PILL_BG
	active.set_corner_radius_all(tab_corner_radius)
	var active_hover := StyleBoxFlat.new()
	active_hover.bg_color = GameColors.TAB_PILL_BG_HOVER
	active_hover.set_corner_radius_all(tab_corner_radius)
	var inactive := StyleBoxFlat.new()
	inactive.bg_color = Color(0, 0, 0, 0)
	inactive.set_corner_radius_all(tab_corner_radius)
	var inactive_hover := StyleBoxFlat.new()
	inactive_hover.bg_color = GameColors.TAB_INACTIVE_BG_HOVER
	inactive_hover.set_corner_radius_all(tab_corner_radius)

	button.add_theme_stylebox_override("normal", inactive)
	button.add_theme_stylebox_override("hover", inactive_hover)
	button.add_theme_stylebox_override("pressed", active)
	button.add_theme_stylebox_override("hover_pressed", active_hover)
	button.add_theme_stylebox_override("focus", active)

	button.add_theme_color_override("font_color", GameColors.TAB_INACTIVE_FONT_COLOR)
	button.add_theme_color_override("font_hover_color", GameColors.TAB_INACTIVE_FONT_COLOR_HOVER)
	button.add_theme_color_override("font_pressed_color", GameColors.TAB_ACTIVE_FONT_COLOR)
	button.add_theme_color_override("font_hover_pressed_color", GameColors.TAB_ACTIVE_FONT_COLOR)
	button.add_theme_color_override("font_focus_color", GameColors.TAB_ACTIVE_FONT_COLOR)
	return button
