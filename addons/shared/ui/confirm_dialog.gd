## A small "really?" question in front of a button whose effect can't be
## taken back (deleting something, leaving a running game, ...). The button
## itself only opens the question; what it actually does happens once the
## player confirms.
##
## Usage - instead of connecting the button's `pressed` yourself:
##   ConfirmDialog.guard(delete_button, "Set wirklich löschen?", _delete)
##
## The dialog covers the whole window, dimmed, so nothing behind it can be
## clicked meanwhile; Escape or "Abbrechen" closes it without doing
## anything. The confirming button repeats the label of the button that
## was clicked ("Löschen") unless told otherwise.
class_name ConfirmDialog
extends Control

signal confirmed
signal cancelled

const WIDTH := 320
const MARGIN := 22
const CORNER_RADIUS := 20
const BACKGROUND_ALPHA := 0.97
const DIM_COLOR := Color(0, 0, 0, 0.5)
const SPACER_AFTER_QUESTION := 20
const BUTTON_GAP := 8
const CANCEL_LABEL := "Abbrechen"

## The question currently on screen, or null - there is never more than
## one.
static var open_dialog: ConfirmDialog

## From now on a click on `button` asks `question` first and calls
## `action` only if that is confirmed.
static func guard(button: Button, question: String, action: Callable, confirm_label: String = "", cancel_label: String = CANCEL_LABEL) -> void:
	button.pressed.connect(func():
		var dialog := ConfirmDialog.ask(button, question, confirm_label if confirm_label != "" else button.text, cancel_label)
		dialog.confirmed.connect(action)
	)

## Opens the question above everything in `anchor`'s window. Connect to
## `confirmed` (and `cancelled`, if that matters) on what is returned.
static func ask(anchor: Node, question: String, confirm_label: String, cancel_label: String = CANCEL_LABEL) -> ConfirmDialog:
	if is_instance_valid(open_dialog):
		open_dialog.cancel()
	var dialog := ConfirmDialog.new()
	dialog._build(question, confirm_label, cancel_label)
	anchor.get_window().add_child(dialog)
	open_dialog = dialog
	return dialog

func confirm() -> void:
	_close()
	confirmed.emit()

func cancel() -> void:
	_close()
	cancelled.emit()

func _close() -> void:
	if open_dialog == self:
		open_dialog = null
	visible = false
	queue_free()

func _build(question: String, confirm_label: String, cancel_label: String) -> void:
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
	box.add_child(content)

	var label := Label.new()
	label.text = question
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(label)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, SPACER_AFTER_QUESTION)
	content.add_child(spacer)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", BUTTON_GAP)
	content.add_child(buttons)
	var confirm_button := DialogButton.create(confirm_label)
	confirm_button.pressed.connect(confirm)
	buttons.add_child(confirm_button)
	var cancel_button := DialogButton.create(cancel_label)
	cancel_button.pressed.connect(cancel)
	buttons.add_child(cancel_button)

func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		cancel()
