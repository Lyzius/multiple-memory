## Entry point for the local (hotseat) game - no network, no server. Owns
## the one LocalGameController for the app's whole lifetime, switches
## between the setup screen, the game screen and the content-set editor,
## and reflects Game Core events onto the board, the HUD and the
## game-over panel. No rule knowledge here beyond which event type maps to
## which UI update.
extends Control

const PLAYER_COLOR_NAMES := ["Rot", "Blau", "Grün", "Gelb", "Lila", "Orange"]
const PLAYER_COLOR_VALUES := {
	"Rot": Color(0.9, 0.25, 0.25),
	"Blau": Color(0.3, 0.5, 0.95),
	"Grün": Color(0.25, 0.75, 0.3),
	"Gelb": Color(0.85, 0.75, 0.1),
	"Lila": Color(0.65, 0.35, 0.85),
	"Orange": Color(0.95, 0.55, 0.15),
}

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
@onready var _hud_box: HBoxContainer = $GamePanel/HudBox
@onready var _last_event_label: Label = $GamePanel/LastEventLabel
@onready var _board_view: BoardView = $GamePanel/BoardView
@onready var _back_to_setup_button: Button = $GamePanel/BackToSetupButton
@onready var _game_over_box: VBoxContainer = $GamePanel/GameOverBox
@onready var _results_label: Label = $GamePanel/GameOverBox/ResultsLabel
@onready var _play_again_button: Button = $GamePanel/GameOverBox/PlayAgainButton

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
var _hud_labels: Dictionary = {}  # player_id -> Label
var _player_colors: Dictionary = {}  # player_id -> color name, set at game start
var _player_rows: Array = []  # [{name: LineEdit, color: OptionButton}, ...]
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
	_play_again_button.pressed.connect(_on_play_again_pressed)
	_editor_unlock_button.pressed.connect(_show_set_editor)
	_editor_add_group_button.pressed.connect(_on_add_group_row_pressed)
	_editor_save_button.pressed.connect(_on_editor_save_pressed)
	_editor_back_button.pressed.connect(_show_setup)

	_refresh_available_sets()
	_rebuild_player_name_fields(int(_player_count_spinbox.value))
	_show_setup()

func _refresh_available_sets() -> void:
	_available_sets = ContentLoader.load_all()
	_content_set_option.clear()
	for set in _available_sets:
		_content_set_option.add_item(set.name)

func _show_setup() -> void:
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
		var color_option := OptionButton.new()
		for color_name in PLAYER_COLOR_NAMES:
			color_option.add_item(color_name)
		color_option.selected = i % PLAYER_COLOR_NAMES.size()
		color_option.item_selected.connect(func(_i): _check_editor_unlock())
		row.add_child(name_field)
		row.add_child(color_option)
		_player_names_box.add_child(row)
		_player_rows.append({"name": name_field, "color": color_option})
	_check_editor_unlock()

func _check_editor_unlock() -> void:
	if _editor_unlock_button.visible:
		return
	for row in _player_rows:
		var name_field: LineEdit = row["name"]
		var color_option: OptionButton = row["color"]
		var color_name: String = PLAYER_COLOR_NAMES[color_option.selected]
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
		var color_option: OptionButton = row["color"]
		var id := i + 1
		player_ids.append(id)
		player_names[id] = name_field.text if name_field.text != "" else name_field.placeholder_text
		player_colors[id] = PLAYER_COLOR_NAMES[color_option.selected]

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
	_game_over_box.visible = false

	var card_count: int = _controller.state.cards.size()
	_board_view.build(card_count, _columns_for(card_count))
	# _update_hud() already ran once via the GameStartedEvent handler above.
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
		_rebuild_hud_labels()
		return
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
		_refresh_hud()
		return

	_refresh_hud()

## Called exactly once per game start (via GameStartedEvent) - creates one
## persistent Label per player. Every other event only calls _refresh_hud()
## below, which updates those same Labels in place: a single flip can emit
## several events back to back within one frame, and recreating nodes on
## each of them would leave stale queue_free()'d siblings around until the
## next frame actually processes them.
func _rebuild_hud_labels() -> void:
	for child in _hud_box.get_children():
		child.free()
	_hud_labels.clear()
	for player in _controller.state.players:
		var label := Label.new()
		_hud_box.add_child(label)
		_hud_labels[player.id] = label
	_refresh_hud()

func _refresh_hud() -> void:
	var current_id: int = _controller.state.current_player_id() if _controller.state.phase == GameState.Phase.PLAYING else -1
	for player in _controller.state.players:
		var label: Label = _hud_labels[player.id]
		var marker: String = "▶ " if player.id == current_id else ""
		label.text = "%s%s: %d" % [marker, player.display_name, player.score]
		var color_name: String = _player_colors.get(player.id, "")
		label.add_theme_color_override("font_color", PLAYER_COLOR_VALUES.get(color_name, Color.WHITE))

func _show_game_finished(event: GameFinishedEvent) -> void:
	var lines: Array = []
	for player in _controller.state.players:
		lines.append("%s: %d" % [player.display_name, player.score])
	var result_text := "\n".join(lines)

	if event.winner_ids.size() == 1:
		var winner: PlayerState = _controller.state.get_player(event.winner_ids[0])
		result_text += "\n\n%s gewinnt!" % winner.display_name
	else:
		var names: Array = []
		for pid in event.winner_ids:
			names.append(_controller.state.get_player(pid).display_name)
		result_text += "\n\nUnentschieden zwischen %s" % ", ".join(names)

	_results_label.text = result_text
	_last_event_label.text = "Spiel beendet."
	_game_over_box.visible = true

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
