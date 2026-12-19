## Which of a set's groups - or of its members - take part: a list with
## a tick per entry, in front of everything else. Ticked = takes part.
## "Übernehmen" reports the entries left out (applied); "Abbrechen" or
## Escape changes nothing. At least min_included entries have to stay
## (one group; two members, as a group needs two cards).
##
## Usage:
##   var dialog := GroupExclusionDialog.open(anchor, groups, excluded_ids)
##   dialog.applied.connect(func(excluded_ids: Array): ...)
class_name GroupExclusionDialog
extends Control

signal applied(excluded_ids: Array)

const TITLE := "Gruppen auswählen"
const APPLY_BUTTON := "Übernehmen"
const CANCEL_BUTTON := "Abbrechen"
const UNNAMED_FORMAT := "Gruppe %d"
const WIDTH := 360
const LIST_HEIGHT := 380
const ROW_HEIGHT := 34
## Between a group's name and the dots of its level.
const DOTS_GAP := 6.0
const MARGIN := 22
const CORNER_RADIUS := 20
const BACKGROUND_ALPHA := 0.97
const DIM_COLOR := Color(0, 0, 0, 0.5)

## The dialog currently on screen, or null.
static var open_dialog: GroupExclusionDialog

var _boxes: Dictionary = {}  # group id -> CheckBox
var _apply_button: Button
var _min_included := 1

## groups: [{"id": String, "name": String}], in the set's order; one with a
## "difficulty" shows it as dots behind its name.
## title, unnamed_format: for a list of something else than groups.
static func open(anchor: Node, groups: Array, excluded: Array, title: String = TITLE, min_included: int = 1, unnamed_format: String = UNNAMED_FORMAT) -> GroupExclusionDialog:
	if is_instance_valid(open_dialog):
		open_dialog.cancel()
	var dialog := GroupExclusionDialog.new()
	dialog._min_included = min_included
	dialog._build(groups, excluded, title, unnamed_format)
	anchor.get_window().add_child(dialog)
	open_dialog = dialog
	return dialog

func excluded_ids() -> Array:
	var ids: Array = []
	for group_id in _boxes:
		if not _boxes[group_id].button_pressed:
			ids.append(group_id)
	return ids

## Ticks or unticks one group, as a click on it would.
func set_included(group_id: String, included: bool) -> void:
	if _boxes.has(group_id):
		_boxes[group_id].button_pressed = included

func apply() -> void:
	var ids := excluded_ids()
	_close()
	applied.emit(ids)

func cancel() -> void:
	_close()

func _close() -> void:
	if open_dialog == self:
		open_dialog = null
	visible = false
	queue_free()

func _build(groups: Array, excluded: Array, title_text: String, unnamed_format: String) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# Swallows every click next to the dialog.
	var dim := ColorRect.new()
	dim.color = DIM_COLOR
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var box := PanelContainer.new()
	box.custom_minimum_size = Vector2(WIDTH, 0)
	var base_style: StyleBox = ThemeDB.get_default_theme().get_stylebox("panel", "Panel")
	if base_style is StyleBoxFlat:
		var style: StyleBoxFlat = (base_style as StyleBoxFlat).duplicate()
		style.bg_color.a = BACKGROUND_ALPHA
		style.set_corner_radius_all(CORNER_RADIUS)
		style.set_content_margin_all(MARGIN)
		box.add_theme_stylebox_override("panel", style)
	center.add_child(box)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	box.add_child(content)

	var title := Label.new()
	title.text = title_text
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(title)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, mini(LIST_HEIGHT, ROW_HEIGHT * groups.size()))
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	for i in range(groups.size()):
		var group: Dictionary = groups[i]
		var check := CheckBox.new()
		var group_name: String = str(group.get("name", ""))
		check.text = group_name if group_name != "" else unnamed_format % (i + 1)
		check.button_pressed = not excluded.has(group["id"])
		check.toggled.connect(func(_on: bool): _update_apply_enabled())
		_add_dots(check, int(group.get("difficulty", GroupDifficulty.NONE)))
		list.add_child(check)
		_boxes[group["id"]] = check

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	content.add_child(buttons)
	_apply_button = DialogButton.create(APPLY_BUTTON)
	_apply_button.pressed.connect(apply)
	buttons.add_child(_apply_button)
	var cancel_button := DialogButton.create(CANCEL_BUTTON)
	cancel_button.pressed.connect(cancel)
	buttons.add_child(cancel_button)
	_update_apply_enabled()

## Inside the check box, right behind its text, so the whole row stays
## clickable. How wide the text is, is known once the theme is.
func _add_dots(check: CheckBox, level: int) -> void:
	if level == GroupDifficulty.NONE:
		return
	var dots := DifficultyDots.new(level)
	dots.custom_minimum_size.x = DifficultyDots.width_of(level)
	dots.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	check.add_child(dots)
	check.ready.connect(func():
		var text_end := check.get_minimum_size().x
		dots.offset_left = text_end + DOTS_GAP
		dots.offset_right = dots.offset_left + dots.custom_minimum_size.x
		check.custom_minimum_size.x = dots.offset_right)

func _update_apply_enabled() -> void:
	_apply_button.disabled = _boxes.size() - excluded_ids().size() < _min_included

func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		cancel()
