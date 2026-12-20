## The setup of a game on one device: how many play, each one's name and
## color, the app's own settings (options_box), start and back. Same title
## and the same measures as LobbyScreen's waiting room, so it reads as part
## of the same start screen.
##
## Two columns - who plays on the left, the app's settings on the right -
## or one below the other where the screen is too narrow for that.
##
## The first player is whoever sat at the start screen - open() takes
## their name and color; the others get the colors following that one.
class_name LocalSetupScreen
extends Control

## players: [{"id": int, "name": String, "color": int}] in seating order.
signal start_requested(players: Array)
signal back_requested

const PLAYER_COUNT_LABEL := "Spieler"
const PLAYER_PLACEHOLDER_FORMAT := "Spieler %d"
const START_BUTTON := "Spiel starten"
const BACK_BUTTON := "Zurück"
const SPACER_AFTER_PLAYER_COUNT := 12
const SPACER_BEFORE_START := 28
const COLUMN_GAP := 56
## Between the two blocks when they are stacked.
const STACKED_GAP := 24
## Kept free left and right of the two columns.
const SIDE_MARGIN := 20
const ROW_SEPARATION := 8

## The app's settings for a local game (e.g. which set) go here - next to
## the players.
var options_box: VBoxContainer
var start_button: Button
var back_button: Button
## Below everything - the app's messages ("Lädt...") and refusals.
var error_label: Label

var _panel: VBoxContainer
var _columns: BoxContainer
var _player_count_control: SegmentedControl
var _player_names_box: VBoxContainer
var _player_rows: Array = []  # [{"name": LineEdit, "color": PlayerColorPicker}]
var _min_players: int
var _max_players: int
var _first_player_name := ""
var _first_color_index := 0

func setup(title_text: String, min_players: int, max_players: int) -> void:
	_min_players = min_players
	_max_players = max_players
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_panel = VBoxContainer.new()
	_panel.custom_minimum_size = Vector2(LobbyScreen.BOX_WIDTH, LobbyScreen.BOX_MIN_HEIGHT)
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.offset_left = -LobbyScreen.BOX_WIDTH / 2.0
	_panel.offset_right = LobbyScreen.BOX_WIDTH / 2.0
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	add_child(_panel)

	var title := BlinkingTitle.new()
	title.setup(title_text, GameColors.PLAYER_COLORS)
	_panel.add_child(title)
	_add_spacer(_panel, LobbyScreen.SPACER_AFTER_TITLE)

	_columns = BoxContainer.new()
	_columns.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_panel.add_child(_columns)
	var players_column := VBoxContainer.new()
	players_column.custom_minimum_size = Vector2(LobbyScreen.BOX_WIDTH, 0)
	_columns.add_child(players_column)

	var count_label := Label.new()
	count_label.text = PLAYER_COUNT_LABEL
	count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	players_column.add_child(count_label)

	var count_options: Array = []
	for count in range(min_players, max_players + 1):
		count_options.append({"id": count, "label": str(count)})
	_player_count_control = SegmentedControl.new()
	_player_count_control.setup(count_options)
	_player_count_control.selected.connect(_rebuild_player_rows)
	players_column.add_child(_player_count_control)
	_add_spacer(players_column, SPACER_AFTER_PLAYER_COUNT)

	_player_names_box = VBoxContainer.new()
	_player_names_box.add_theme_constant_override("separation", ROW_SEPARATION)
	players_column.add_child(_player_names_box)

	options_box = VBoxContainer.new()
	options_box.custom_minimum_size = Vector2(LobbyScreen.BOX_WIDTH, 0)
	_columns.add_child(options_box)
	_add_spacer(_panel, SPACER_BEFORE_START)

	back_button = Button.new()
	back_button.text = BACK_BUTTON
	back_button.pressed.connect(func(): back_requested.emit())
	start_button = Button.new()
	start_button.text = START_BUTTON
	start_button.pressed.connect(func(): start_requested.emit(players()))
	_panel.add_child(LobbyScreen.button_row(back_button, start_button))
	_add_spacer(_panel, LobbyScreen.SPACER_BEFORE_STATUS_LABEL)

	error_label = Label.new()
	error_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	error_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	_panel.add_child(error_label)

	_rebuild_player_rows(min_players)
	resized.connect(_arrange_columns)
	_arrange_columns()
	# Whatever changes the height of what is in it - a first set in a
	# dropdown, another player - is followed, so the box stays in place.
	_panel.minimum_size_changed.connect(_center_panel)
	_center_panel()

## Before showing the screen: the first player starts out with the name
## and color from the start screen. The player count stays as it was.
func open(first_player_name: String, first_color_index: int) -> void:
	_first_player_name = first_player_name
	_first_color_index = first_color_index
	error_label.text = ""
	_rebuild_player_rows(maxi(_player_rows.size(), _min_players))

## The players as entered; an empty name stays the placeholder.
func players() -> Array:
	var result: Array = []
	for i in range(_player_rows.size()):
		var row: Dictionary = _player_rows[i]
		var name_field: LineEdit = row["name"]
		var color_picker: PlayerColorPicker = row["color"]
		result.append({
			"id": i + 1,
			"name": name_field.text if name_field.text != "" else name_field.placeholder_text,
			"color": color_picker.selected_index(),
		})
	return result

func set_error(text: String) -> void:
	error_label.text = text

func _rebuild_player_rows(count: int) -> void:
	for child in _player_names_box.get_children():
		child.free()
	_player_rows.clear()
	for i in range(count):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", LobbyScreen.SPACER_BETWEEN_NAME_AND_COLOR)
		var name_field := LineEdit.new()
		name_field.placeholder_text = PLAYER_PLACEHOLDER_FORMAT % (i + 1)
		if i == 0:
			name_field.text = _first_player_name
		name_field.size_flags_horizontal = SIZE_EXPAND_FILL
		var color_picker := PlayerColorPicker.new()
		color_picker.setup(LobbyScreen.COLOR_BUTTON_LABEL, (_first_color_index + i) % GameColors.PLAYER_COLORS.size())
		row.add_child(name_field)
		row.add_child(color_picker)
		_player_names_box.add_child(row)
		_player_rows.append({"name": name_field, "color": color_picker})
	# Tab goes from name to name (and around), past the color buttons.
	for i in range(count):
		var name_field: LineEdit = _player_rows[i]["name"]
		name_field.focus_next = name_field.get_path_to(_player_rows[(i + 1) % count]["name"])
		name_field.focus_previous = name_field.get_path_to(_player_rows[(i - 1 + count) % count]["name"])

func _is_stacked() -> bool:
	return _columns.vertical

## Side by side, the players' column is always as high as with every seat
## taken, so the buttons below stay put as well. Stacked, that would only
## be a hole in the middle.
func _arrange_columns() -> void:
	_columns.vertical = size.x < 2 * LobbyScreen.BOX_WIDTH + COLUMN_GAP + 2 * SIDE_MARGIN
	_columns.add_theme_constant_override("separation", STACKED_GAP if _is_stacked() else COLUMN_GAP)
	_player_names_box.custom_minimum_size.y = 0.0 if _is_stacked() else _max_players * _row_step() - ROW_SEPARATION
	_center_panel()

## From one player's row to the next.
func _row_step() -> float:
	var row: Control = _player_names_box.get_child(0)
	return row.get_combined_minimum_size().y + ROW_SEPARATION

## The same rule as LobbyScreen's box - centered on the screen, the title
## its first line - but sized for the most this screen can ever hold: the
## box counts as high as it gets with every seat taken, and what is in it
## grows downward only. So the title stays put whatever the player count.
func _center_panel() -> void:
	var max_height: float = _panel.get_minimum_size().y
	if _is_stacked():
		max_height += (_max_players - _player_rows.size()) * _row_step()
	max_height = maxf(max_height, LobbyScreen.BOX_MIN_HEIGHT)
	_panel.anchor_top = 0.5
	_panel.anchor_bottom = 0.5
	_panel.grow_vertical = Control.GROW_DIRECTION_END
	_panel.offset_top = -max_height / 2.0
	_panel.offset_bottom = -max_height / 2.0 + _panel.get_combined_minimum_size().y

func _add_spacer(parent: Control, height: int) -> void:
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, height)
	parent.add_child(spacer)
