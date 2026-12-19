## "Mithilfe von KI füllen": fills the set editor's groups with the help of any AI
## chat, in three steps the dialog explains - copy a prompt, let a chat
## answer it, paste the answer. The dialog only collects the topic, the
## number of groups and an optional contact for Wikimedia; what the
## buttons do is up to whoever opened it (SetEditorView), via the signals.
## Looks like GroupExclusionDialog.
class_name AiFillDialog
extends Control

## "Prompt kopieren": topic and number of groups as entered - or
## AiSetPrompt.ALL when "Alle" is ticked.
signal copy_requested(topic: String, count: int)
## "Antwort einfügen".
signal paste_requested()
## The contact for Wikimedia was changed.
signal contact_changed(contact: String)

const TITLE := "Mithilfe von KI füllen"
const STEPS := "Prompt kopieren, in einen KI-Chat einfügen, dessen Antwort kopieren und hier einfügen."
const DEFAULT_COUNT := 15
const WIDTH := 520
const COUNT_WIDTH := 80
const MARGIN := 22
const CORNER_RADIUS := 20
const BACKGROUND_ALPHA := 0.97
const DIM_COLOR := Color(0, 0, 0, 0.5)

## The dialog currently on screen, or null.
static var open_dialog: AiFillDialog

var _topic_edit: LineEdit
var _count_spin: SpinBox
var _all_check: Button
var _contact_edit: LineEdit
var _status_label: Label
var _copy_button: Button
var _paste_button: Button

static func open(anchor: Node, topic: String, contact: String) -> AiFillDialog:
	if is_instance_valid(open_dialog):
		open_dialog.close()
	var dialog := AiFillDialog.new()
	dialog._build(topic, contact)
	anchor.get_window().add_child(dialog)
	open_dialog = dialog
	dialog._topic_edit.grab_focus.call_deferred()
	return dialog

func topic() -> String:
	return _topic_edit.text.strip_edges()

func count() -> int:
	return AiSetPrompt.ALL if _all_check.button_pressed else int(_count_spin.value)

func set_status(text: String) -> void:
	_status_label.text = text

func close() -> void:
	if open_dialog == self:
		open_dialog = null
	visible = false
	queue_free()

func _build(topic_text: String, contact: String) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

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
	title.text = TITLE
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(title)

	content.add_child(_hint(STEPS))

	var topic_row := HBoxContainer.new()
	topic_row.add_theme_constant_override("separation", 8)
	content.add_child(topic_row)
	_topic_edit = LineEdit.new()
	_topic_edit.placeholder_text = "Thema, z. B. Bäume"
	_topic_edit.text = topic_text
	_topic_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_topic_edit.text_changed.connect(func(_text: String): _update_copy_enabled())
	topic_row.add_child(_topic_edit)
	_count_spin = SpinBox.new()
	_count_spin.min_value = 1
	_count_spin.max_value = AiSetPrompt.MAX_COUNT
	_count_spin.value = DEFAULT_COUNT
	_count_spin.custom_minimum_size.x = COUNT_WIDTH
	topic_row.add_child(_count_spin)
	var count_label := Label.new()
	count_label.text = "Gruppen"
	topic_row.add_child(count_label)
	# "Alle": every group there is on the topic - for fixed sets such as
	# the EU countries. A toggle button, plainly visible as on or off.
	_all_check = DialogButton.create("Alle")
	_all_check.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_all_check.toggle_mode = true
	for state_name in ["pressed", "hover_pressed"]:
		var on_style: StyleBoxFlat = (_all_check.get_theme_stylebox("pressed") as StyleBoxFlat).duplicate()
		on_style.bg_color = GameColors.TAB_PILL_BG if state_name == "pressed" else GameColors.TAB_PILL_BG_HOVER
		_all_check.add_theme_stylebox_override(state_name, on_style)
	# Switched on it looks like the chosen side of the editor's toggles.
	for font_state in ["font_pressed_color", "font_hover_pressed_color"]:
		_all_check.add_theme_color_override(font_state, GameColors.TAB_ACTIVE_FONT_COLOR)
	_all_check.toggled.connect(func(on: bool): _count_spin.editable = not on)
	topic_row.add_child(_all_check)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	content.add_child(buttons)
	_copy_button = DialogButton.create("Prompt kopieren")
	_copy_button.pressed.connect(func(): copy_requested.emit(topic(), count()))
	buttons.add_child(_copy_button)
	_paste_button = DialogButton.create("Antwort einfügen")
	_paste_button.pressed.connect(func(): paste_requested.emit())
	buttons.add_child(_paste_button)
	var close_button := DialogButton.create("Schließen")
	close_button.pressed.connect(close)
	buttons.add_child(close_button)

	_status_label = Label.new()
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	content.add_child(_status_label)

	_contact_edit = LineEdit.new()
	_contact_edit.placeholder_text = "E-Mail für schnellere Bildsuche (optional)"
	_contact_edit.text = contact
	_contact_edit.text_changed.connect(func(text: String): contact_changed.emit(text.strip_edges()))
	content.add_child(_contact_edit)
	_update_copy_enabled()

func _hint(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD
	label.custom_minimum_size.x = WIDTH - 2 * MARGIN
	label.add_theme_color_override("font_color", GameColors.FOOTER_TEXT)
	return label

func _update_copy_enabled() -> void:
	_copy_button.disabled = topic() == ""

func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
