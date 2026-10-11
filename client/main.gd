## Entry point for the local (hotseat) game - no network, no server. Owns
## the one LocalGameController for the app's whole lifetime, switches
## between the setup screen, the game screen and the content-set editor,
## and reflects Game Core events onto the board, the HUD and the
## end-of-game dialog. No rule knowledge here beyond which event type maps
## to which UI update.
##
## Everything that should look the same across all games comes from
## addons/shared (GameColors, BlinkingTitle, PlayerColorPicker, PlayerBar,
## EndGameDialog) - this script only feeds those components with Holiday
## Memory's own data (names, scores, who is on turn).
extends Control

const TITLE_TEXT := "Holiday Memory"

# Undocumented access to the content-set editor: enter this name with this
# color on any player row in the setup screen.
const EDITOR_UNLOCK_NAME := "Lyzius"
const EDITOR_UNLOCK_COLOR := "Gelb"

# How long a missed set of cards stays face-up before flipping back, so the
# last-flipped card is actually readable rather than vanishing instantly.
const MISS_REVEAL_DELAY := 0.9

@onready var _setup_panel: Control = $SetupPanel
@onready var _player_count_spinbox: SpinBox = $SetupPanel/PlayerCountSpinBox
@onready var _player_names_box: VBoxContainer = $SetupPanel/PlayerNamesBox
@onready var _content_set_option: OptionButton = $SetupPanel/ContentSetOption
@onready var _setup_error_label: Label = $SetupPanel/ErrorLabel
@onready var _start_button: Button = $SetupPanel/StartButton
@onready var _editor_unlock_button: Button = $SetupPanel/EditorUnlockButton

@onready var _game_panel: Control = $GamePanel
@onready var _last_event_label: Label = $GamePanel/LastEventLabel
@onready var _board_view: BoardView = $GamePanel/BoardView
@onready var _back_to_setup_button: Button = $GamePanel/BackToSetupButton

@onready var _set_editor_panel: Control = $SetEditorPanel
@onready var _editor_set_id_field: LineEdit = $SetEditorPanel/IdAndName/SetIdField
@onready var _editor_set_name_field: LineEdit = $SetEditorPanel/IdAndName/SetNameField
@onready var _editor_groups_box: VBoxContainer = $SetEditorPanel/GroupsBox
@onready var _editor_add_group_button: Button = $SetEditorPanel/AddGroupButton
@onready var _editor_save_button: Button = $SetEditorPanel/SaveButton
@onready var _editor_back_button: Button = $SetEditorPanel/BackButton
@onready var _editor_status_label: Label = $SetEditorPanel/StatusLabel

var _controller: LocalGameController
var _available_sets: Array[ContentSet] = []
var _title: BlinkingTitle
var _player_bar: PlayerBar
var _end_dialog: EndGameDialog  # null while no end-of-game dialog is showing
var _player_colors: Dictionary = {}  # player_id -> GameColors.PLAYER_COLORS index, set at game start
var _player_rows: Array = []  # [{name: LineEdit, color: PlayerColorPicker}, ...]
var _game_generation := 0  # bumped on every _start_game(), guards delayed hides below

# Remembered from the last successful start, so "Play again" can reuse the
# exact same configuration with a fresh shuffle.
var _last_set: ContentSet
var _last_player_ids: Array = []
var _last_player_names: Dictionary = {}
var _last_player_colors: Dictionary = {}

func _ready() -> void:
	_controller = LocalGameController.new()
	_controller.event_emitted.connect(_on_event)
	_board_view.card_pressed.connect(_on_card_pressed)
	_player_count_spinbox.value_changed.connect(_on_player_count_changed)
	_start_button.pressed.connect(_on_start_pressed)
	_back_to_setup_button.pressed.connect(_show_setup)
	_editor_unlock_button.pressed.connect(_show_set_editor)
	_editor_add_group_button.pressed.connect(_on_add_group_row_pressed)
	_editor_save_button.pressed.connect(_on_editor_save_pressed)
	_editor_back_button.pressed.connect(_show_setup)

	_title = BlinkingTitle.new()
	_title.setup(TITLE_TEXT, GameColors.PLAYER_COLORS)
	# A plain Control doesn't report its letters' size to the surrounding
	# VBoxContainer - reserve the title's row explicitly.
	_title.custom_minimum_size = Vector2(0, _title.font_size * 1.5)
	_setup_panel.add_child(_title)
	_setup_panel.move_child(_title, 0)

	_player_bar = PlayerBar.new()
	_player_bar.alignment = FlowContainer.ALIGNMENT_CENTER
	_game_panel.add_child(_player_bar)
	_game_panel.move_child(_player_bar, 0)

	_refresh_available_sets()
	_rebuild_player_name_fields(int(_player_count_spinbox.value))
	_show_setup()

func _refresh_available_sets() -> void:
	_available_sets = ContentLoader.load_all()
	_content_set_option.clear()
	for set in _available_sets:
		_content_set_option.add_item(set.name)

func _show_setup() -> void:
	_close_end_dialog()
	_set_editor_panel.visible = false
	_game_panel.visible = false
	_setup_panel.visible = true
	_setup_error_label.text = ""
	_start_button.disabled = _available_sets.is_empty()
	if _available_sets.is_empty():
		_setup_error_label.text = "Kein Content-Set gefunden (assets/content/*.json)"

func _on_player_count_changed(new_count: float) -> void:
	_rebuild_player_name_fields(int(new_count))

func _rebuild_player_name_fields(count: int) -> void:
	for child in _player_names_box.get_children():
		child.free()
	_player_rows.clear()
	for i in range(count):
		var row := HBoxContainer.new()
		var name_field := LineEdit.new()
		name_field.placeholder_text = "Spieler %d" % (i + 1)
		name_field.size_flags_horizontal = SIZE_EXPAND_FILL
		name_field.text_changed.connect(func(_t): _check_editor_unlock())
		var color_picker := PlayerColorPicker.new()
		color_picker.setup("Farbe", i % GameColors.PLAYER_COLORS.size())
		color_picker.color_selected.connect(func(_i): _check_editor_unlock())
		row.add_child(name_field)
		row.add_child(color_picker)
		_player_names_box.add_child(row)
		_player_rows.append({"name": name_field, "color": color_picker})
	_check_editor_unlock()

func _check_editor_unlock() -> void:
	if _editor_unlock_button.visible:
		return
	for row in _player_rows:
		var name_field: LineEdit = row["name"]
		var color_picker: PlayerColorPicker = row["color"]
		var color_name: String = GameColors.PLAYER_COLOR_NAMES[color_picker.selected_index()]
		if name_field.text.strip_edges() == EDITOR_UNLOCK_NAME and color_name == EDITOR_UNLOCK_COLOR:
			_editor_unlock_button.visible = true
			return

func _on_start_pressed() -> void:
	if _available_sets.is_empty():
		return
	var set: ContentSet = _available_sets[_content_set_option.selected]
	var player_ids: Array = []
	var player_names: Dictionary = {}
	var player_colors: Dictionary = {}
	for i in range(_player_rows.size()):
		var row: Dictionary = _player_rows[i]
		var name_field: LineEdit = row["name"]
		var color_picker: PlayerColorPicker = row["color"]
		var id := i + 1
		player_ids.append(id)
		player_names[id] = name_field.text if name_field.text != "" else name_field.placeholder_text
		player_colors[id] = color_picker.selected_index()

	var error := _start_game(set, player_ids, player_names, player_colors)
	if error != "":
		_setup_error_label.text = "Fehler beim Start: %s" % error

func _on_play_again_pressed() -> void:
	_start_game(_last_set, _last_player_ids, _last_player_names, _last_player_colors)

func _start_game(set: ContentSet, player_ids: Array, player_names: Dictionary, player_colors: Dictionary) -> String:
	var active_role_ids: Array = []
	for role in set.roles:
		active_role_ids.append(role.id)

	var error := _controller.start_game(set, active_role_ids, {"mode": "all"}, player_ids, player_names, randi())
	if error != "":
		return error

	_game_generation += 1
	_last_set = set
	_last_player_ids = player_ids
	_last_player_names = player_names
	_last_player_colors = player_colors
	_player_colors = player_colors

	_setup_panel.visible = false
	_set_editor_panel.visible = false
	_game_panel.visible = true
	_close_end_dialog()

	var card_count: int = _controller.state.cards.size()
	_board_view.build(card_count, _columns_for(card_count))
	# The GameStartedEvent handler already filled the player bar once, but
	# before this game's colors were known - redo it with them.
	_refresh_player_bar()
	return ""

func _columns_for(card_count: int) -> int:
	return int(ceil(sqrt(card_count)))

## Lets a missed set of cards stay face-up for a moment before flipping
## them back (purely cosmetic, Entwicklungsauftrag §15 - the Game Core
## already resolved the turn synchronously; this only delays what the
## player sees). Deliberately not awaited by the caller, so it runs
## alongside the rest of _on_event instead of stalling it. Guarded by the
## game generation in case a new game starts before the delay elapses.
func _hide_positions_after_delay(positions: Array[int], generation: int) -> void:
	await get_tree().create_timer(MISS_REVEAL_DELAY).timeout
	if generation != _game_generation:
		return
	for pos in positions:
		_board_view.show_hidden(pos)

func _on_card_pressed(position: int) -> void:
	if _controller.state.phase != GameState.Phase.PLAYING:
		return
	var error := _controller.flip_card(_controller.state.current_player_id(), position)
	if error != "":
		_last_event_label.text = "Ungültiger Zug (%s)" % error

func _on_event(event: GameEvent) -> void:
	if event is GameStartedEvent:
		var starter: PlayerState = _controller.state.get_player(event.starting_player_id)
		_last_event_label.text = "%s beginnt." % starter.display_name
	elif event is CardFlippedEvent:
		_board_view.show_revealed(event.position, event.content_type, event.content_ref)
	elif event is CardsHiddenAgainEvent:
		_last_event_label.text = "Kein Treffer."
		_hide_positions_after_delay(event.positions.duplicate(), _game_generation)
	elif event is GroupCompletedEvent:
		for pos in event.positions:
			var card: Card = _controller.state.get_card(pos)
			_board_view.show_matched(pos, card.content_ref)
		var finder: PlayerState = _controller.state.get_player(event.player_id)
		_last_event_label.text = "%s hat eine Gruppe gefunden und ist weiter am Zug." % finder.display_name
	elif event is TurnChangedEvent:
		var next: PlayerState = _controller.state.get_player(event.next_player_id)
		_last_event_label.text += " %s ist am Zug." % next.display_name
	elif event is GameFinishedEvent:
		_show_game_finished(event)

	_refresh_player_bar()

## Who is on turn shows in their own color, everyone else neutral; once
## the game is over, everyone does. The score line below each name is the
## only Holiday-Memory-specific part - the format is PlayerBar's.
func _refresh_player_bar() -> void:
	var state: GameState = _controller.state
	var playing: bool = state.phase == GameState.Phase.PLAYING
	var current_id: int = state.current_player_id() if playing else -1
	var entries: Array = []
	for player in state.players:
		entries.append({
			"name": player.display_name,
			"color": _player_color(player.id),
			"highlighted": not playing or player.id == current_id,
			"status_text": _score_text(player.score),
		})
	_player_bar.update(entries)

func _player_color(player_id: int) -> Color:
	return GameColors.PLAYER_COLORS[_player_colors.get(player_id, 0)]

func _score_text(score: int) -> String:
	return "1 Gruppe" if score == 1 else "%d Gruppen" % score

func _show_game_finished(event: GameFinishedEvent) -> void:
	if event.winner_ids.size() == 1:
		var winner: PlayerState = _controller.state.get_player(event.winner_ids[0])
		_last_event_label.text = "Spiel beendet. %s gewinnt!" % winner.display_name
	else:
		var names: Array = []
		for pid in event.winner_ids:
			names.append(_controller.state.get_player(pid).display_name)
		_last_event_label.text = "Spiel beendet. Unentschieden zwischen %s." % ", ".join(names)

	# Most groups first; equal scores keep their seating order.
	var players: Array = _controller.state.players
	var order: Array = range(players.size())
	order.sort_custom(func(a: int, b: int) -> bool:
		if players[a].score != players[b].score:
			return players[a].score > players[b].score
		return a < b
	)
	var ranked: Array = []
	for i in order:
		var player: PlayerState = players[i]
		ranked.append({"name": player.display_name, "color": _player_color(player.id), "score_text": _score_text(player.score)})

	_close_end_dialog()
	_end_dialog = EndGameDialog.new()
	add_child(_end_dialog)
	# Hotseat: everyone shares this one screen, so the consensus vote the
	# dialog is built around is a single click here.
	_end_dialog.setup("Spielende", ranked, "Noch ein Spiel (%d/%d)", 1, true, "Zurück zum Setup")
	_end_dialog.advance_pressed.connect(_on_play_again_pressed)
	_end_dialog.back_to_lobby_pressed.connect(_show_setup)

## queue_free() rather than free(): this runs from inside the dialog's own
## button handlers, which still touch the dialog after emitting.
func _close_end_dialog() -> void:
	if _end_dialog != null:
		_end_dialog.visible = false
		_end_dialog.queue_free()
		_end_dialog = null

# ---------------------------------------------------------------------------
# Content-set editor (hidden feature, see EDITOR_UNLOCK_NAME/_COLOR above).
# Builds a ContentSet with exactly one image role and one text role - the
# common case - and writes it as JSON to assets/content/, using the same
# ContentSet.to_dict() the JSON loader already round-trips through. Anyone
# needing more than two roles per group still has the hand-written JSON
# path documented in assets/content/README.md.
# ---------------------------------------------------------------------------

func _show_set_editor() -> void:
	_setup_panel.visible = false
	_set_editor_panel.visible = true
	_editor_status_label.text = ""

func _on_add_group_row_pressed() -> void:
	var row := HBoxContainer.new()
	var id_field := LineEdit.new()
	id_field.placeholder_text = "Gruppen-ID"
	var name_field := LineEdit.new()
	name_field.placeholder_text = "Name"
	var image_field := LineEdit.new()
	image_field.placeholder_text = "Bild (Emoji oder res://... Pfad)"
	var text_field := LineEdit.new()
	text_field.placeholder_text = "Text"
	for field in [id_field, name_field, image_field, text_field]:
		field.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(field)
	var remove_button := Button.new()
	remove_button.text = "Entfernen"
	remove_button.pressed.connect(func(): row.free())
	row.add_child(remove_button)
	row.set_meta("id_field", id_field)
	row.set_meta("name_field", name_field)
	row.set_meta("image_field", image_field)
	row.set_meta("text_field", text_field)
	_editor_groups_box.add_child(row)

func _on_editor_save_pressed() -> void:
	var set_id := _editor_set_id_field.text.strip_edges()
	var set_name := _editor_set_name_field.text.strip_edges()
	if set_id == "" or set_name == "":
		_editor_status_label.text = "Set-ID und Set-Name dürfen nicht leer sein."
		return
	if _editor_groups_box.get_child_count() == 0:
		_editor_status_label.text = "Mindestens eine Gruppe hinzufügen."
		return

	var roles: Array[ContentRole] = [
		ContentRole.new("image_1", ContentRole.TYPE_IMAGE, "Bild"),
		ContentRole.new("text_de", ContentRole.TYPE_TEXT, "Text"),
	]
	var groups: Array[ContentGroup] = []
	var seen_ids := {}
	for row in _editor_groups_box.get_children():
		var group_id: String = (row.get_meta("id_field") as LineEdit).text.strip_edges()
		var group_name: String = (row.get_meta("name_field") as LineEdit).text.strip_edges()
		var image_value: String = (row.get_meta("image_field") as LineEdit).text.strip_edges()
		var text_value: String = (row.get_meta("text_field") as LineEdit).text.strip_edges()
		if group_id == "" or group_name == "" or image_value == "" or text_value == "":
			_editor_status_label.text = "Jede Gruppe braucht ID, Name, Bild- und Text-Wert."
			return
		if seen_ids.has(group_id):
			_editor_status_label.text = "Gruppen-ID '%s' ist doppelt vergeben." % group_id
			return
		seen_ids[group_id] = true
		groups.append(ContentGroup.new(group_id, group_name, {"image_1": image_value, "text_de": text_value}))

	var set := ContentSet.new(set_id, set_name, roles, groups)
	var path := "res://assets/content/%s.json" % set_id
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_editor_status_label.text = "Datei konnte nicht geschrieben werden: %s" % path
		return
	file.store_string(JSON.stringify(set.to_dict(), "\t"))
	file.close()

	_editor_status_label.text = "Gespeichert: %s" % path
	_refresh_available_sets()
