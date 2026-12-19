## "Mithilfe von KI füllen": fills the set editor's groups with the help of any AI
## chat, in three steps the dialog explains - copy a prompt, let a chat
## answer it, paste the answer. The topic is the set's name; the dialog
## only collects the number of groups and an optional contact for
## Wikimedia; what the buttons do is up to whoever opened it
## (SetEditorView), via the signals.
## Looks like GroupExclusionDialog.
class_name AiFillDialog
extends Control

## "Prompt kopieren": the number of new groups as entered (0: only
## complete the unfinished ones) - or AiSetPrompt.ALL when "Alle" is on.
signal copy_requested(count: int)
## "Antwort einfügen".
signal paste_requested()
## The contact for Wikimedia was changed.
signal contact_changed(contact: String)

const TITLE := "Mithilfe von KI füllen"
const STEPS := "Prompt kopieren, in einen KI-Chat einfügen, dessen Antwort kopieren und hier einfügen."
const DEFAULT_COUNT := 15
const WIDTH := 520
const COUNT_WIDTH := 80
const MARGIN := 28
## Between the dialog's parts.
const SEPARATION := 20
const NOTHING_TO_DO := "Keine Gruppe hat leere Felder - gib an, wie viele neue Gruppen die KI erstellen soll."
const NO_NAME := "Gib dem Set zuerst oben einen Namen - er ist das Thema für die KI."
const CONTACT_LABEL := "E-Mail-Adresse für Wikimedia (optional)"
const FOLDED := "▸ "
const UNFOLDED := "▾ "
const CONTACT_HINT := "Die Bilder kommen von Wikimedia Commons. Ohne Kontaktangabe lässt Wikimedia nur etwa 10 Anfragen pro Minute zu, ein großes Set braucht dann einige Minuten. Mit E-Mail-Adresse sind es bis zu 200 pro Minute. Die Adresse wird nur an Wikimedia geschickt und auf diesem Gerät gespeichert."

const CORNER_RADIUS := 20
const BACKGROUND_ALPHA := 0.97
const DIM_COLOR := Color(0, 0, 0, 0.5)

## The dialog currently on screen, or null.
static var open_dialog: AiFillDialog

var _topic := ""
## Groups with empty fields the chat could complete.
var _incomplete := 0
var _count_spin: SpinBox
var _all_check: Button
var _contact_edit: LineEdit
var _status_label: Label
var _copy_button: Button
var _paste_button: Button

## incomplete: how many groups have empty fields - with some, no new
## groups are asked for at first, only those completed.
static func open(anchor: Node, topic: String, contact: String, incomplete: int = 0) -> AiFillDialog:
	if is_instance_valid(open_dialog):
		open_dialog.close()
	var dialog := AiFillDialog.new()
	dialog._incomplete = incomplete
	dialog._build(topic, contact)
	anchor.get_window().add_child(dialog)
	open_dialog = dialog
	return dialog

func topic() -> String:
	return _topic

func count() -> int:
	return AiSetPrompt.ALL if _all_check.button_pressed else int(_count_spin.value)

func set_status(text: String) -> void:
	_status_label.text = text
	# No empty line taking up room while there is nothing to say.
	_status_label.visible = text != ""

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
	content.add_theme_constant_override("separation", SEPARATION)
	box.add_child(content)

	var title := Label.new()
	title.text = TITLE
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(title)

	content.add_child(_hint(STEPS))

	_topic = topic_text.strip_edges()
	var count_row := HBoxContainer.new()
	count_row.alignment = BoxContainer.ALIGNMENT_CENTER
	count_row.add_theme_constant_override("separation", 10)
	content.add_child(count_row)
	var count_label := Label.new()
	count_label.text = "Neue Gruppen"
	count_row.add_child(count_label)
	_count_spin = SpinBox.new()
	_count_spin.min_value = AiSetPrompt.NONE
	_count_spin.max_value = AiSetPrompt.MAX_COUNT
	_count_spin.value = AiSetPrompt.NONE if _incomplete > 0 else DEFAULT_COUNT
	_count_spin.value_changed.connect(func(_value: float): _update_copy_enabled())
	_count_spin.custom_minimum_size.x = COUNT_WIDTH
	count_row.add_child(_count_spin)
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
	_all_check.toggled.connect(func(on: bool):
		_count_spin.editable = not on
		_update_copy_enabled())
	count_row.add_child(_all_check)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	content.add_child(buttons)
	_copy_button = DialogButton.create("Prompt kopieren")
	_copy_button.pressed.connect(func(): copy_requested.emit(count()))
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
	_status_label.visible = false
	content.add_child(_status_label)

	# The e-mail part: folded away at first, its heading unfolds it.
	var contact_toggle := Button.new()
	contact_toggle.flat = true
	contact_toggle.alignment = HORIZONTAL_ALIGNMENT_LEFT
	contact_toggle.text = FOLDED + CONTACT_LABEL
	content.add_child(contact_toggle)
	var contact_part := VBoxContainer.new()
	contact_part.add_theme_constant_override("separation", 8)
	contact_part.visible = false
	content.add_child(contact_part)
	contact_toggle.pressed.connect(func():
		contact_part.visible = not contact_part.visible
		contact_toggle.text = (UNFOLDED if contact_part.visible else FOLDED) + CONTACT_LABEL)
	_contact_edit = LineEdit.new()
	_contact_edit.placeholder_text = "name@beispiel.de"
	_contact_edit.text = contact
	_contact_edit.text_changed.connect(func(text: String): contact_changed.emit(text.strip_edges()))
	contact_part.add_child(_contact_edit)
	contact_part.add_child(_hint(CONTACT_HINT))
	_update_copy_enabled()

func _hint(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD
	label.custom_minimum_size.x = WIDTH - 2 * MARGIN
	label.add_theme_color_override("font_color", GameColors.FOOTER_TEXT)
	return label

func _update_copy_enabled() -> void:
	if _copy_button == null or _status_label == null:
		return
	var problem := ""
	if _topic == "":
		problem = NO_NAME
	elif count() == AiSetPrompt.NONE and _incomplete == 0:
		problem = NOTHING_TO_DO
	_copy_button.disabled = problem != ""
	if problem != "" or _status_label.text in [NO_NAME, NOTHING_TO_DO]:
		set_status(problem)

func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
