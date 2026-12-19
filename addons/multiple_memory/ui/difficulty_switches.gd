## One switch per level of difficulty side by side, each showing its dots
## and switched on or off by itself: which levels take part. Levels nothing has are not offered.
class_name DifficultySwitches
extends HBoxContainer

## A switch was clicked; whoever shows this decides whether it counts and
## says what is on with show_levels().
signal toggled(level: int)

const HEIGHT := 34
const GAP := 6
const OFF_ALPHA := 0.4

var _buttons: Dictionary = {}  # level -> Button

func _init() -> void:
	add_theme_constant_override("separation", GAP)
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	for level in GroupDifficulty.LEVELS:
		var button := Button.new()
		button.custom_minimum_size = Vector2(0, HEIGHT)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(func(): toggled.emit(level))
		var dots := DifficultyDots.new(level)
		dots.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		button.add_child(dots)
		add_child(button)
		_buttons[level] = button

func show_levels(offered: Array, on: Array) -> void:
	for level in _buttons:
		var button: Button = _buttons[level]
		button.visible = offered.has(level)
		var style := StyleBoxFlat.new()
		style.set_corner_radius_all(5)
		style.set_border_width_all(1)
		style.bg_color = GameColors.TAB_TRACK_BG if on.has(level) else Color.TRANSPARENT
		style.border_color = GameColors.TAB_PILL_BG if on.has(level) else GameColors.DIALOG_BUTTON_BORDER
		for state in ["normal", "hover", "pressed"]:
			button.add_theme_stylebox_override(state, style)
		(button.get_child(0) as Control).modulate.a = 1.0 if on.has(level) else OFF_ALPHA

func button_of(level: int) -> Button:
	return _buttons[level]
