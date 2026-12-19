## The start screen and waiting room every game in this family shares:
## title, name + color, an "Erstellen"/"Beitreten" switch with one confirm
## button, then - once in a room - the lobby code with a copy button, the
## player list, and the start/leave buttons. Layout, spacing and texts are
## Color Party's online lobby (where this design originated), assembled
## from this package's own building blocks (BlinkingTitle,
## PlayerColorPicker, SegmentedControl, CopyButton, FooterLabel).
##
## Pure UI: knows nothing about sockets, protocols or any game's rules.
## The caller reacts to the *_requested signals (typically by talking to
## its own network controller) and reports back via enter_waiting_room()/
## update_players()/show_error()/... Whatever a game lets the host
## configure before starting (Color Party: the match mode, Multiple Memory:
## the content set) goes into `options_box`, which this screen only places.
## The start screen has two such blanks of its own: `create_alternatives`
## (buttons next to "Lobby erstellen") and add_connect_extra() (anything
## else a game offers from there, set apart below).
##
## Usage:
##   var screen := LobbyScreen.new()
##   screen.setup("Color Party", GameColors.PLAYER_COLORS, "https://...", COPY_ICON)
##   parent.add_child(screen)
##   screen.create_requested.connect(func(name, color): ...)
##   screen.join_requested.connect(func(code, name, color): ...)
##   # server answered:
##   screen.enter_waiting_room(room_id, is_host)
##   screen.options_box.add_child(my_mode_dropdown)
##   screen.update_players(players, my_id, min_players, max_players)
class_name LobbyScreen
extends Control

signal create_requested(player_name: String, color_index: int)
signal join_requested(room_code: String, player_name: String, color_index: int)
## One of the create_alternatives passed to setup() was pressed (e.g. a
## local, offline mode) - nothing else happens here, the caller takes over.
signal alternative_requested(id)
## Host pressed "Spiel starten". The title is already in its loading state;
## call finish_loading() before switching away, or show_error() on failure.
signal start_requested
signal leave_requested

const MODE_CREATE := "create"
const MODE_JOIN := "join"

# --- Sizes and spacing, in the order things appear on screen ---
const BOX_WIDTH := 360
## Fixed minimum height so the title sits the same distance from the top in
## every sub-view (connect / waiting as host / as guest) instead of being
## re-centered along with differently tall content below it.
const BOX_MIN_HEIGHT := 420
## Buttons in the waiting room - deliberately narrower than the box.
const CONTROL_WIDTH := 220
## Width of the confirm button when it sits next to the code field.
const JOIN_BUTTON_WIDTH := 105
const ALTERNATIVE_BUTTON_PADDING := 12
const CODE_FONT_SIZE := 20
const FOOTER_BOTTOM_MARGIN := 14
const SPACER_AFTER_TITLE := 20
const SPACER_BETWEEN_NAME_AND_COLOR := 8
const SPACER_BEFORE_TABS := 24
const SPACER_BEFORE_JOIN_ROW := 18
const SPACER_BETWEEN_CODE_AND_JOIN_BUTTON := 10
const SPACER_BEFORE_CONNECT_EXTRAS := 32
const SPACER_BEFORE_STATUS_LABEL := 12
const SPACER_AFTER_CODE_LABEL := 8
const SPACER_AFTER_CODE_ROW := 16
const SPACER_AFTER_OPTIONS := 16
const SPACER_AFTER_PLAYERS_LIST := 6
const BUTTON_GAP := 8

# --- Texts ---
const NAME_PLACEHOLDER := "Dein Name"
const COLOR_BUTTON_LABEL := "Farbe"
const TAB_CREATE := "Erstellen"
const TAB_JOIN := "Beitreten"
const CREATE_BUTTON := "Lobby erstellen"
const JOIN_BUTTON := "Beitreten"
const CODE_PLACEHOLDER := "Lobby-Code"
const CONNECTING_STATUS := "Verbinde..."
const CODE_LABEL_FORMAT := "Lobby-Code: %s"
const WAITING_FOR_HOST := "Warte auf den Host..."
const PLAYERS_LIST_FORMAT := "Spieler (%d/%d): %s"
const START_BUTTON := "Spiel starten"
const LEAVE_BUTTON := "Lobby verlassen"
const ERROR_PREFIX_FORMAT := "Fehler: %s"
const DISCONNECTED_STATUS := "Verbindung verloren."
const GAME_RUNNING_STATUS := "Gerade läuft noch ein Spiel."

## Reason code -> readable text for show_error(). Covers what Room/
## RoomManager themselves can answer; a game adds its own codes here
## before use. Anything not listed is shown as the raw code, so an
## unexpected error is never silently hidden.
var error_messages: Dictionary = {
	"room_not_found": "Lobby-Code nicht gefunden.",
	"room_full": "Lobby ist bereits voll.",
	"room_already_started": "Diese Runde hat schon begonnen.",
	"already_in_room": "Du bist bereits in dieser Lobby.",
	"name_taken": "Dieser Name ist in dieser Lobby schon vergeben.",
	"wrong_game": "Dieser Code gehört zu einem anderen Spiel.",
	"unknown_game": "Dieses Spiel gibt es auf dem Server nicht.",
}

## Game-specific pre-game controls (mode dropdown, content choice, ...) go
## here - rebuilt empty on every enter_waiting_room(), available as soon as
## that call returns.
var options_box: VBoxContainer
var room_id: String = ""
var is_host: bool = false

## static, not per-instance: leaving a lobby usually rebuilds the whole
## screen, and the typed name/picked color should still be there afterward.
static var _last_entered_name: String = ""
static var _last_color_index: int = GameColors.DEFAULT_PLAYER_COLOR_INDEX

var _title: BlinkingTitle
var _accent_colors: Array = []
var _copy_icon: Texture2D
var _alternative_buttons: Dictionary = {}  # id -> Button
## The alternative buttons plus the gaps before them - shown only next to
## "Lobby erstellen", see _set_mode().
var _create_row_extras: Array = []
var _connect_extras_spacer: Control
var _connect_extras: VBoxContainer

var _connect_box: VBoxContainer
var _waiting_box: VBoxContainer
var _name_edit: LineEdit
var _color_picker: PlayerColorPicker
var _segments: SegmentedControl
var _room_code_edit: LineEdit
var _join_row_spacer: Control
var _confirm_button: Button
var _status_label: Label
var _players_list_label: RichTextLabel
var _start_button: Button

var _mode = MODE_CREATE
var _loading_started_ms: int = 0
## Bumped whenever a pending "hold the loading title a moment longer" wait
## is superseded (new connect, back to the connect stage) - see
## _wait_for_loading_minimum().
var _seq: int = 0

## Builds the whole screen. accent_colors drive both the title animation
## and the color picker (index into it is what *_requested reports).
## footer_text: e.g. the server address, shown small at the bottom edge -
## native builds only, in the browser the address bar already says it.
## copy_icon: a game's own glyph for the "copy lobby code" button; null
## for CopyButton's built-in one.
## create_alternatives: other ways to play, offered as buttons right next
## to "Lobby erstellen", each {"id": Variant, "label": String} - pressing
## one only emits alternative_requested(id) and needs no name.
func setup(title_text: String, accent_colors: Array = GameColors.PLAYER_COLORS, footer_text: String = "", copy_icon: Texture2D = null, create_alternatives: Array = []) -> void:
	_accent_colors = accent_colors
	_copy_icon = copy_icon
	for c in get_children():
		c.queue_free()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(BOX_WIDTH, BOX_MIN_HEIGHT)
	center.add_child(box)

	_title = BlinkingTitle.new()
	_title.setup(title_text, accent_colors)
	box.add_child(_title)

	_add_spacer(box, SPACER_AFTER_TITLE)

	_connect_box = VBoxContainer.new()
	box.add_child(_connect_box)
	_build_connect_stage(create_alternatives)

	_waiting_box = VBoxContainer.new()
	_waiting_box.visible = false
	_waiting_box.custom_minimum_size = Vector2(BOX_WIDTH, 0)
	_waiting_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(_waiting_box)

	_add_spacer(box, SPACER_BEFORE_STATUS_LABEL)

	_status_label = Label.new()
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	box.add_child(_status_label)

	if footer_text != "" and not OS.has_feature("web"):
		var footer := FooterLabel.new()
		footer.setup(footer_text)
		# Full width at the bottom edge, independent of the centered box.
		footer.anchor_left = 0.0
		footer.anchor_right = 1.0
		footer.anchor_top = 1.0
		footer.anchor_bottom = 1.0
		footer.offset_top = -FOOTER_BOTTOM_MARGIN - 18.0
		footer.offset_bottom = -FOOTER_BOTTOM_MARGIN
		add_child(footer)

	_set_mode(MODE_CREATE)

func _build_connect_stage(create_alternatives: Array) -> void:
	var name_row := HBoxContainer.new()
	_connect_box.add_child(name_row)

	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = NAME_PLACEHOLDER
	_name_edit.text = _last_entered_name
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_edit.text_changed.connect(_on_name_text_changed)
	name_row.add_child(_name_edit)

	_add_spacer_horizontal(name_row, SPACER_BETWEEN_NAME_AND_COLOR)

	# Purely cosmetic (see Room.player_colors) - only decides which color
	# the player's own name is later shown in.
	_color_picker = PlayerColorPicker.new()
	var names: Array = GameColors.PLAYER_COLOR_NAMES if _accent_colors == GameColors.PLAYER_COLORS else _color_names_fallback()
	_color_picker.setup(COLOR_BUTTON_LABEL, mini(_last_color_index, _accent_colors.size() - 1), _accent_colors, names)
	_color_picker.color_selected.connect(func(index: int): _last_color_index = index)
	name_row.add_child(_color_picker)

	_add_spacer(_connect_box, SPACER_BEFORE_TABS)

	# One switch + ONE confirm button instead of two buttons side by side:
	# clicking "create" when meaning "join" is structurally impossible, not
	# just less likely.
	_segments = SegmentedControl.new()
	_segments.setup([
		{"id": MODE_CREATE, "label": TAB_CREATE},
		{"id": MODE_JOIN, "label": TAB_JOIN},
	])
	_segments.selected.connect(_set_mode)
	_connect_box.add_child(_segments)

	_add_spacer(_connect_box, SPACER_BEFORE_JOIN_ROW)

	# Code field and confirm button share one row. In the create tab the
	# field is hidden, the button fills the row instead, and any
	# alternatives sit to its right (see _set_mode).
	var join_row := HBoxContainer.new()
	_connect_box.add_child(join_row)

	_room_code_edit = LineEdit.new()
	_room_code_edit.placeholder_text = CODE_PLACEHOLDER
	_room_code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_room_code_edit.text_changed.connect(_on_room_code_text_changed)
	# Enter in the code field = click on the confirm button. Via gui_input
	# rather than text_submitted, which did not arrive reliably in the Web
	# export; accept_event() keeps the built-in one from firing as well.
	_room_code_edit.gui_input.connect(func(event: InputEvent):
		if event is InputEventKey and event.is_pressed() and not event.is_echo() \
				and (event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER):
			_room_code_edit.accept_event()
			if not _confirm_button.disabled:
				_on_confirm_pressed()
	)
	join_row.add_child(_room_code_edit)

	_join_row_spacer = Control.new()
	_join_row_spacer.custom_minimum_size = Vector2(SPACER_BETWEEN_CODE_AND_JOIN_BUTTON, 0)
	join_row.add_child(_join_row_spacer)

	_confirm_button = Button.new()
	_confirm_button.pressed.connect(_on_confirm_pressed)
	join_row.add_child(_confirm_button)

	_alternative_buttons.clear()
	_create_row_extras.clear()
	for alternative in create_alternatives:
		var gap := Control.new()
		gap.custom_minimum_size = Vector2(SPACER_BETWEEN_CODE_AND_JOIN_BUTTON, 0)
		join_row.add_child(gap)
		var button := Button.new()
		button.text = alternative["label"]
		# At least as wide as the join button it takes the place of, but
		# never so tight that a longer label touches the button's edges.
		var text_width: float = button.get_theme_font("font").get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, button.get_theme_font_size("font_size")).x
		button.custom_minimum_size = Vector2(maxf(JOIN_BUTTON_WIDTH, text_width + 2 * ALTERNATIVE_BUTTON_PADDING), 0)
		var id = alternative["id"]
		button.pressed.connect(func(): alternative_requested.emit(id))
		join_row.add_child(button)
		_alternative_buttons[id] = button
		_create_row_extras.append(gap)
		_create_row_extras.append(button)

	# Takes no space at all until add_connect_extra() puts something in.
	_connect_extras_spacer = Control.new()
	_connect_extras_spacer.custom_minimum_size = Vector2(0, SPACER_BEFORE_CONNECT_EXTRAS)
	_connect_extras_spacer.visible = false
	_connect_box.add_child(_connect_extras_spacer)
	_connect_extras = VBoxContainer.new()
	_connect_box.add_child(_connect_extras)

## Places `control` on the start screen, set apart below name/color and
## create-or-join - for whatever a game offers there besides entering a
## lobby (Multiple Memory: its set editor). Shown in the connect stage
## only; call after setup(). What the control does is the caller's business.
func add_connect_extra(control: Control) -> void:
	_connect_extras_spacer.visible = true
	_connect_extras.add_child(control)

## Only reached with a custom palette - plain numbering, since this screen
## cannot know what a game calls its own colors.
func _color_names_fallback() -> Array:
	var names: Array = []
	for i in range(_accent_colors.size()):
		names.append("Farbe %d" % (i + 1))
	return names

## The "Beitreten" tab with this code filled in - the player only adds
## their name.
func prepare_join(room_code: String) -> void:
	_segments.select(MODE_JOIN)
	_room_code_edit.text = room_code

func _set_mode(mode) -> void:
	_mode = mode
	var is_join: bool = mode == MODE_JOIN
	_room_code_edit.visible = is_join
	_join_row_spacer.visible = is_join
	if is_join:
		_confirm_button.custom_minimum_size = Vector2(JOIN_BUTTON_WIDTH, 0)
		_confirm_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	else:
		_confirm_button.custom_minimum_size = Vector2.ZERO
		_confirm_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_confirm_button.text = JOIN_BUTTON if is_join else CREATE_BUTTON
	for extra in _create_row_extras:
		extra.visible = not is_join
	# A leftover message from the previous tab (e.g. "Lobby-Code nicht
	# gefunden") must not linger after switching.
	_status_label.text = ""
	_update_confirm_enabled()

func _on_name_text_changed(new_text: String) -> void:
	_last_entered_name = new_text
	_status_label.text = ""
	_update_confirm_enabled()

## Creating/joining without a name is pointless - blocked here already
## instead of after a server round-trip.
func _update_confirm_enabled() -> void:
	_confirm_button.disabled = player_name() == ""

## Lobby codes are uppercase-only (see RoomManager) - enforced while
## typing. Deferred, not done right here: reassigning .text inside its own
## text_changed handler collides with a paste still in progress.
func _on_room_code_text_changed(new_text: String) -> void:
	if new_text.to_upper() != new_text:
		_force_room_code_uppercase.call_deferred()

func _force_room_code_uppercase() -> void:
	var caret := _room_code_edit.caret_column
	_room_code_edit.text = _room_code_edit.text.to_upper()
	_room_code_edit.caret_column = caret

func _on_confirm_pressed() -> void:
	_status_label.text = CONNECTING_STATUS
	begin_loading()
	if _mode == MODE_CREATE:
		create_requested.emit(player_name(), color_index())
	else:
		join_requested.emit(_room_code_edit.text.strip_edges().to_upper(), player_name(), color_index())

func player_name() -> String:
	return _name_edit.text.strip_edges()

func color_index() -> int:
	return _color_picker.selected_index()

func is_in_waiting_room() -> bool:
	return _waiting_box.visible

func is_loading() -> bool:
	return _title.is_loading_or_holding()

## Holds the title in accent-color order - click feedback while a
## connect/join/start is in flight.
func begin_loading() -> void:
	_seq += 1
	_loading_started_ms = Time.get_ticks_msec()
	_title.begin_loading()

## Lets the loading title stay up for its minimum time, then releases it.
## Await this before switching to another screen so a fast server never
## makes the view flicker.
func finish_loading() -> void:
	await _wait_for_loading_minimum()
	_title.clear_loading()

func set_status(text: String) -> void:
	_status_label.text = text

func show_error(reason: String) -> void:
	_title.clear_loading()
	_status_label.text = ERROR_PREFIX_FORMAT % error_messages.get(reason, reason)
	if _start_button != null:
		_start_button.disabled = false

func show_disconnected() -> void:
	show_connect_stage()
	_status_label.text = DISCONNECTED_STATUS

## Back to name/color/create-or-join, e.g. after leaving a lobby.
func show_connect_stage() -> void:
	_seq += 1
	_title.clear_loading()
	_waiting_box.visible = false
	_connect_box.visible = true
	_status_label.text = ""
	room_id = ""

## Builds the waiting room right away (so options_box and the player list
## exist as soon as this returns to the caller) but only swaps it in for
## the connect stage once the loading title has been up for its minimum
## time.
func enter_waiting_room(p_room_id: String, p_is_host: bool) -> void:
	room_id = p_room_id
	is_host = p_is_host
	_start_button = null
	for c in _waiting_box.get_children():
		_waiting_box.remove_child(c)
		c.queue_free()

	var code_row := HBoxContainer.new()
	code_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_waiting_box.add_child(code_row)

	var code_label := Label.new()
	code_label.text = CODE_LABEL_FORMAT % room_id
	code_label.add_theme_font_size_override("font_size", CODE_FONT_SIZE)
	code_row.add_child(code_label)

	_add_spacer_horizontal(code_row, SPACER_AFTER_CODE_LABEL)
	var copy_button := CopyButton.new()
	copy_button.setup(room_id, _copy_icon)
	code_row.add_child(copy_button)

	_add_spacer(_waiting_box, SPACER_AFTER_CODE_ROW)

	options_box = VBoxContainer.new()
	_waiting_box.add_child(options_box)

	_add_spacer(_waiting_box, SPACER_AFTER_OPTIONS)

	# RichTextLabel so the local player's own name can be colored in-line.
	_players_list_label = RichTextLabel.new()
	_players_list_label.bbcode_enabled = true
	_players_list_label.fit_content = true
	_players_list_label.scroll_active = false
	_players_list_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	_players_list_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_waiting_box.add_child(_players_list_label)

	_add_spacer(_waiting_box, SPACER_AFTER_PLAYERS_LIST)

	if is_host:
		_start_button = Button.new()
		_start_button.text = START_BUTTON
		_start_button.disabled = true
		_start_button.pressed.connect(_on_start_pressed)
	else:
		var waiting_label := Label.new()
		waiting_label.text = WAITING_FOR_HOST
		waiting_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_waiting_box.add_child(waiting_label)
		_add_spacer(_waiting_box, SPACER_AFTER_OPTIONS)

	var leave_button := Button.new()
	leave_button.text = LEAVE_BUTTON
	leave_button.pressed.connect(func(): leave_requested.emit())
	if is_host:
		_waiting_box.add_child(button_row(leave_button, _start_button))
	else:
		leave_button.custom_minimum_size = Vector2(CONTROL_WIDTH, 0)
		leave_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_waiting_box.add_child(leave_button)

	var seq := _seq
	await _wait_for_loading_minimum()
	if seq != _seq:
		return
	_title.clear_loading()
	_connect_box.visible = false
	_waiting_box.visible = true
	_status_label.text = ""

## The way back and the way on side by side, equally wide, the latter
## standing out - as wide as the box, also where there is more room.
static func button_row(back: Button, go: Button) -> HBoxContainer:
	PrimaryButton.apply(go)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", BUTTON_GAP)
	row.custom_minimum_size = Vector2(BOX_WIDTH, 0)
	row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	for button in [back, go]:
		button.custom_minimum_size = Vector2((BOX_WIDTH - BUTTON_GAP) / 2.0, 0)
		row.add_child(button)
	return row

## players: Array of {"id": int, "name": String, "color": int} in seating
## order. Only the local player's own name is shown in color. The start
## button (host only) unlocks once min_players are present - and no game
## is running: some players may still be in one while others already wait
## here.
func update_players(players: Array, my_player_id: int, min_players: int, max_players: int, game_running: bool = false) -> void:
	if _players_list_label == null:
		return
	var name_parts: Array = []
	for p in players:
		var shown_name: String = str(p["name"]).xml_escape()
		if int(p["id"]) == my_player_id:
			var color: Color = _accent_colors[int(p.get("color", 0)) % _accent_colors.size()]
			shown_name = "[color=#%s]%s[/color]" % [color.to_html(false), shown_name]
		name_parts.append(shown_name)
	_players_list_label.text = "[center]%s[/center]" % (PLAYERS_LIST_FORMAT % [players.size(), max_players, ", ".join(name_parts)])
	if _start_button != null:
		_start_button.disabled = players.size() < min_players or game_running
	if game_running:
		_status_label.text = GAME_RUNNING_STATUS
	elif _status_label.text == GAME_RUNNING_STATUS:
		_status_label.text = ""

func _on_start_pressed() -> void:
	_start_button.disabled = true
	begin_loading()
	start_requested.emit()

## Skipped entirely outside the tree (headless tests, teardown).
func _wait_for_loading_minimum() -> void:
	if not is_inside_tree():
		return
	var remaining: float = _title.loading_min_seconds - (Time.get_ticks_msec() - _loading_started_ms) / 1000.0
	if remaining > 0.0:
		await get_tree().create_timer(remaining).timeout

func _add_spacer(parent: Control, height: int) -> void:
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, height)
	parent.add_child(spacer)

func _add_spacer_horizontal(parent: Control, width: int) -> void:
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(width, 0)
	parent.add_child(spacer)
