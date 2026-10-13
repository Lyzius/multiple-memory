## Root of the client. Starts on the online start screen (MemoryLobbyView)
## and switches between it, the game screen, and - for hotseat play on one
## device - the local setup screen and the content-set editor.
##
## This app only connects two things it does not own: the shared design
## from addons/shared (LobbyScreen, GameScreen with its PlayerBar and
## EndGameDialog, GameColors, PlayerColorPicker, ...) and the game from
## addons/holiday_memory (MemoryRules, events, and BoardView - the board is the
## one part of the playing screen that is the game's own). What lives here
## is the wiring: which Game Core event leads to which update, and what
## Holiday Memory writes into the shared components' blanks (the score
## line, the ranking).
##
## The game screen is the same for both ways to play - it talks to
## whichever controller is active (LocalGameController calls MemoryRules
## directly, MemoryNetworkController asks the server; same events either way).
extends Control

# How long a complete turn's cards stay face-up before they flip back (a
# miss) or leave the board (a found group), so the last-flipped card is
# actually readable rather than vanishing instantly.
const REVEAL_DELAY := 1.0
# Space the board keeps to the left and right screen edge.
const BOARD_SIDE_MARGIN := 16

@onready var _setup_panel: Control = $SetupPanel
@onready var _player_names_box: VBoxContainer = $SetupPanel/PlayerNamesBox
@onready var _content_set_option: OptionButton = $SetupPanel/ContentSetOption
@onready var _setup_error_label: Label = $SetupPanel/ErrorLabel
@onready var _start_button: Button = $SetupPanel/StartButton
@onready var _setup_back_button: Button = $SetupPanel/BackToLobbyButton

## Whichever controller the current/last game runs on - _local_controller
## or _online. Both offer state, event_emitted and flip_card().
var _controller
var _local_controller: LocalGameController
## null while playing locally.
var _online: MemoryNetworkController
var _lobby: MemoryLobbyView
var _game_screen: GameScreen
var _board_view: BoardView
var _set_editor: SetEditorView
var _player_count_control: SegmentedControl
## What the local setup offers, parallel to _content_set_option's items:
## {"name": String, "set": ContentSet or null, "server_id": String,
## "groups": [{"id", "name"}], "group_size": int}. A server set (server_id
## != "") has no "set" until it was fetched once.
var _set_choices_list: Array = []
var _group_box: GroupSelectionBox
var _last_group_selection: Dictionary = {}
## Server sets fetched in full so far: id -> ContentSet.
var _server_sets: Dictionary = {}
var _player_colors: Dictionary = {}  # player_id -> GameColors.PLAYER_COLORS index, set at game start
var _player_rows: Array = []  # [{name: LineEdit, color: PlayerColorPicker}, ...]
## While a missed turn's cards still lie open: nobody flips anything, and
## the player bar keeps showing whose turn that was (_turn_shown_id) - the
## next player is on only once the cards are face down again.
## What the start screen had entered when "Lokal" was clicked: the first
## local player starts out with that name and color.
var _first_player_name := ""
var _first_color_index := 0
var _miss_open := false
var _turn_shown_id := -1
var _game_generation := 0  # bumped whenever a game starts or is left, guards delayed updates below

# Remembered from the last successful start, so "Play again" can reuse the
# exact same configuration with a fresh shuffle.
var _last_set: ContentSet
var _last_player_ids: Array = []
var _last_player_names: Dictionary = {}
var _last_player_colors: Dictionary = {}

func _ready() -> void:
	add_child(ContentScaler.new())
	GameTheme.apply(get_window())
	_local_controller = LocalGameController.new()
	_local_controller.event_emitted.connect(_on_event)
	_controller = _local_controller
	_start_button.pressed.connect(_on_start_pressed)
	_setup_back_button.pressed.connect(_show_lobby)

	_game_screen = GameScreen.new()
	_game_screen.advance_pressed.connect(_on_play_again_pressed)
	_game_screen.quit_requested.connect(_on_quit_requested)
	_game_screen.back_to_lobby_pressed.connect(_on_back_from_end_dialog)
	add_child(_game_screen)
	_board_view = BoardView.new()
	_board_view.card_pressed.connect(_on_card_pressed)
	_game_screen.board_slot.add_child(_board_view)
	# The board arranges itself within the room it has: fewer columns on
	# a narrow, upright screen, smaller cards for a big set.
	_game_screen.resized.connect(_fit_board)
	_game_screen.board_area_changed.connect(_fit_board)

	_lobby = MemoryLobbyView.new()
	_lobby.build_ui()
	_lobby.game_started.connect(_on_online_game_started)
	_lobby.back_in_lobby.connect(_show_lobby)
	_lobby.local_requested.connect(_on_local_requested)
	_lobby.edit_sets_requested.connect(_show_set_editor)
	add_child(_lobby)

	_set_editor = SetEditorView.new()
	_set_editor.build_ui()
	_set_editor.closed.connect(_show_lobby)
	add_child(_set_editor)

	_build_setup_header()
	DropdownStyle.apply(_content_set_option)
	_rebuild_player_name_fields(MemoryRules.MIN_PLAYERS)
	# Whatever changes the height of what is in it - a first set in the
	# dropdown, another player - is followed, so the box stays centered.
	_setup_panel.minimum_size_changed.connect(_center_setup_panel)
	_center_setup_panel()
	_show_lobby()

## Exactly one of the four screens is visible at any time.
func _show_only(screen: Control) -> void:
	for candidate in [_lobby, _setup_panel, _game_screen, _set_editor]:
		candidate.visible = candidate == screen

## The online start screen / waiting room. Does not touch the connection:
## after a Partie the waiting room is still there, with everyone in it.
func _show_lobby() -> void:
	_game_generation += 1
	_game_screen.close_end_dialog()
	_show_only(_lobby)

# ---------------------------------------------------------------------------
# Local (hotseat) setup
# ---------------------------------------------------------------------------

## "Lokal" on the start screen. Which sets there are to play has to be
## asked from the server first; until that is known the start screen stays
## up with its title in the loading state - the same moment a click on
## "Lobby erstellen"/"Beitreten" gets - instead of showing a setup screen
## that is still empty.
func _on_local_requested() -> void:
	_game_generation += 1
	var generation := _game_generation
	_lobby.screen.begin_loading()
	var choices: Array = await _load_set_choices()
	await _lobby.screen.finish_loading()
	if generation != _game_generation:
		return
	_set_choices(choices)
	_first_player_name = _lobby.screen.player_name()
	_first_color_index = _lobby.screen.color_index()
	_rebuild_player_name_fields(maxi(_player_rows.size(), MemoryRules.MIN_PLAYERS))
	_show_setup()

## The local setup, with the sets as they were last loaded.
func _show_setup() -> void:
	_game_generation += 1
	_controller = _local_controller
	_online = null
	_game_screen.close_end_dialog()
	_show_only(_setup_panel)
	_setup_error_label.text = ""

## What can be played here: the server's public sets, then this device's
## own private ones - a set that is on the server too is listed once, as
## the server's. While the server can't be reached, every set on this
## device is offered. Sets saved unfinished, without a single complete
## group, are left out.
func _load_set_choices() -> Array:
	var choices: Array = []
	var server_ids: Dictionary = {}
	for set_meta in await ServerCatalog.list_sets(get_tree(), _lobby.server_url):
		server_ids[set_meta["id"]] = true
		if not set_meta["playable"]:
			continue
		choices.append({"name": set_meta["name"], "set": _server_sets.get(set_meta["id"]), "server_id": set_meta["id"], "groups": set_meta["groups"], "group_size": set_meta["group_size"]})
	for set in ContentLibrary.load_local():
		if not set.is_playable() or server_ids.has(set.id):
			continue
		choices.append({"name": set.name, "set": set, "server_id": "", "groups": MemoryLobbyView.groups_of(set), "group_size": set.roles.size()})
	return choices

## Keeps whatever was selected selected, as far as it is still there.
## Without any set there is simply nothing to start.
func _set_choices(choices: Array) -> void:
	var selected_name: String = ""
	if _content_set_option.selected >= 0 and _content_set_option.selected < _set_choices_list.size():
		selected_name = _set_choices_list[_content_set_option.selected]["name"]
	_set_choices_list = choices
	_content_set_option.clear()
	for i in range(choices.size()):
		_content_set_option.add_item(choices[i]["name"])
		if choices[i]["name"] == selected_name:
			_content_set_option.select(i)
	_start_button.disabled = choices.is_empty()
	_update_group_box()

## Which groups there are to choose from depends on the chosen set.
func _update_group_box(_index: int = 0) -> void:
	var groups: Array = []
	var group_size := 0
	if _content_set_option.selected >= 0 and _content_set_option.selected < _set_choices_list.size():
		var choice: Dictionary = _set_choices_list[_content_set_option.selected]
		groups = choice.get("groups", [])
		group_size = int(choice.get("group_size", 0))
	_group_box.set_groups(groups, group_size)

## The parts of the local setup screen that are shared components rather
## than plain scene nodes: the same title as on the start screen, and the
## player count as a segmented control. Sizes and spacing of the rest of
## SetupPanel (client/scenes/main.tscn) mirror LobbyScreen's waiting room.
func _build_setup_header() -> void:
	var title := BlinkingTitle.new()
	title.setup(MemoryLobbyView.TITLE_TEXT, GameColors.PLAYER_COLORS)
	_setup_panel.add_child(title)
	_setup_panel.move_child(title, 0)

	var count_options: Array = []
	for count in range(MemoryRules.MIN_PLAYERS, MemoryRules.MAX_PLAYERS + 1):
		count_options.append({"id": count, "label": str(count)})
	_player_count_control = SegmentedControl.new()
	_player_count_control.setup(count_options)
	_player_count_control.selected.connect(_rebuild_player_name_fields)
	$SetupPanel/PlayerCountLabel.add_sibling(_player_count_control)

	# Below the set: which and how many of its groups to play with.
	var group_spacer := Control.new()
	group_spacer.custom_minimum_size = Vector2(0, LobbyScreen.SPACER_BETWEEN_NAME_AND_COLOR)
	_content_set_option.add_sibling(group_spacer)
	_group_box = GroupSelectionBox.new()
	group_spacer.add_sibling(_group_box)
	_content_set_option.item_selected.connect(_update_group_box)

## The same rule as LobbyScreen's box - a box centered on the screen, the
## title its first line - but sized for the most this screen can ever
## hold: the box counts as high as it gets with every player seat taken,
## and what is in it grows downward only. So the title stays where it is
## whatever the player count, and the fullest setup is the one that sits
## exactly centered.
func _center_setup_panel() -> void:
	var max_height: float = _setup_panel.get_minimum_size().y
	if not _player_rows.is_empty():
		var row: Control = _player_names_box.get_child(0)
		var row_step: float = row.get_combined_minimum_size().y + _player_names_box.get_theme_constant("separation")
		max_height += (MemoryRules.MAX_PLAYERS - _player_rows.size()) * row_step
	max_height = maxf(max_height, LobbyScreen.BOX_MIN_HEIGHT)
	_setup_panel.anchor_top = 0.5
	_setup_panel.anchor_bottom = 0.5
	_setup_panel.grow_vertical = Control.GROW_DIRECTION_END
	_setup_panel.offset_top = -max_height / 2.0
	_setup_panel.offset_bottom = -max_height / 2.0 + _setup_panel.get_combined_minimum_size().y

## The first player is whoever sat at the start screen (name and color
## from there); the others get the colors following that one, in order.
func _rebuild_player_name_fields(count: int) -> void:
	for child in _player_names_box.get_children():
		child.free()
	_player_rows.clear()
	for i in range(count):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", LobbyScreen.SPACER_BETWEEN_NAME_AND_COLOR)
		var name_field := LineEdit.new()
		name_field.placeholder_text = "Spieler %d" % (i + 1)
		if i == 0:
			name_field.text = _first_player_name
		name_field.size_flags_horizontal = SIZE_EXPAND_FILL
		var color_picker := PlayerColorPicker.new()
		color_picker.setup(LobbyScreen.COLOR_BUTTON_LABEL, (_first_color_index + i) % GameColors.PLAYER_COLORS.size())
		row.add_child(name_field)
		row.add_child(color_picker)
		_player_names_box.add_child(row)
		_player_rows.append({"name": name_field, "color": color_picker})

func _on_start_pressed() -> void:
	if _set_choices_list.is_empty():
		return
	var choice: Dictionary = _set_choices_list[_content_set_option.selected]
	# A server set is listed by name only and fetched in full - pictures
	# included - the first time it is played.
	if choice["set"] == null:
		var generation := _game_generation
		_start_button.disabled = true
		_setup_error_label.text = "Lädt..."
		var fetched: ContentSet = await ServerCatalog.get_set(get_tree(), _lobby.server_url, choice["server_id"])
		if generation != _game_generation:
			return
		_start_button.disabled = false
		if fetched == null:
			_setup_error_label.text = "Set konnte nicht geladen werden."
			return
		_setup_error_label.text = ""
		_server_sets[choice["server_id"]] = fetched
		choice["set"] = fetched
	var set: ContentSet = choice["set"]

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

	var error := _start_game(set, _group_box.group_selection(), player_ids, player_names, player_colors)
	if error != "":
		_setup_error_label.text = "Fehler beim Start: %s" % error

func _start_game(set: ContentSet, group_selection: Dictionary, player_ids: Array, player_names: Dictionary, player_colors: Dictionary) -> String:
	var active_role_ids: Array = []
	for role in set.roles:
		active_role_ids.append(role.id)

	var error := _local_controller.start_game(set, active_role_ids, group_selection, player_ids, player_names, randi())
	if error != "":
		return error

	_last_set = set
	_last_group_selection = group_selection
	_last_player_ids = player_ids
	_last_player_names = player_names
	_last_player_colors = player_colors
	_player_colors = player_colors

	_prepare_game_screen(set.images)
	_show_only(_game_screen)
	return ""

func _show_set_editor() -> void:
	_set_editor.open(_lobby.server_url)
	_show_only(_set_editor)

# ---------------------------------------------------------------------------
# Game screen (local and online)
# ---------------------------------------------------------------------------

## Fires for the first Partie in a room and for every "Noch ein Spiel"
## after it. The controller emits the Partie's start events right after
## this returns to it, so the board has to exist by then - only the switch
## away from the lobby waits for its loading title to finish.
func _on_online_game_started(controller: MemoryNetworkController, player_colors: Dictionary) -> void:
	if controller != _online:
		controller.event_emitted.connect(_on_event)
		controller.advance_votes_updated.connect(_game_screen.update_advance_votes)
		controller.end_votes_updated.connect(_game_screen.update_quit_votes)
	_online = controller
	_controller = controller
	_player_colors = player_colors

	_prepare_game_screen(controller.images)
	var generation := _game_generation
	await _lobby.screen.finish_loading()
	if generation == _game_generation:
		_show_only(_game_screen)

## A fresh, fully face-down board for the state the active controller now
## holds. images: the pictures of the set in play (ContentSet.images).
func _prepare_game_screen(images: Dictionary) -> void:
	_game_generation += 1
	_miss_open = false
	_game_screen.close_end_dialog()
	_board_view.set_images(images)
	_board_view.build(_controller.state.cards.size())
	# "Beenden": online everyone has to agree, locally one click (and a
	# "really?") is enough.
	_game_screen.enable_quit(_controller.state.players.size() if _online != null else 1)
	_fit_board()
	# A local start's GameStartedEvent handler already filled the player
	# bar, but before this game's colors were known - redo it with them.
	_refresh_player_bar()

func _fit_board() -> void:
	_board_view.available_width = _game_screen.size.x - 2 * BOARD_SIDE_MARGIN
	_board_view.available_height = _game_screen.board_area().y

## Online only the player on turn may flip; whatever the server still
## rejects simply does not happen.
func _on_card_pressed(position: int) -> void:
	var state: MemoryGameState = _controller.state
	if state == null or state.phase != MemoryGameState.Phase.PLAYING or _miss_open:
		return
	var current_id: int = state.current_player_id()
	if _online != null and current_id != _online.my_player_id:
		return
	_controller.flip_card(current_id, position)

## Online this is only this player's vote - the server starts the next
## Partie once everyone has cast theirs (the dialog's "(n/N)" counter).
func _on_play_again_pressed() -> void:
	if _online != null:
		_online.play_again()
	else:
		_start_game(_last_set, _last_group_selection, _last_player_ids, _last_player_names, _last_player_colors)

## Online this is only this player's vote - the server drops the Partie
## once everyone has cast theirs, and its lobby update brings every client
## back to the waiting room. Locally the click was confirmed already.
func _on_quit_requested() -> void:
	if _online != null:
		_online.end_game()
	else:
		_show_setup()

func _on_back_from_end_dialog() -> void:
	if _online != null:
		# The server answers with a lobby update for everyone, which is
		# what brings this client back to the waiting room too.
		_online.return_to_lobby()
	else:
		_show_setup()

func _on_event(event: MemoryEvent) -> void:
	if event is CardFlippedEvent:
		_board_view.show_revealed(event.position, event.content_type, event.content_ref)
	elif event is CardsHiddenAgainEvent:
		_hide_positions_after_delay(event.positions.duplicate(), _game_generation)
	elif event is GroupCompletedEvent:
		_remove_positions_after_delay(event.positions.duplicate(), _game_generation)
	elif event is GameFinishedEvent:
		_show_game_finished_after_delay(_game_generation)

	# The state is already the one after the whole turn; a flip alone
	# never passes the turn on in what is shown.
	_refresh_player_bar(event is CardFlippedEvent)

## Lets a missed set of cards stay face-up for a moment before flipping
## them back (purely cosmetic, Entwicklungsauftrag §15 - the Game Core
## already resolved the turn synchronously; this only delays what the
## player sees). Deliberately not awaited by the caller, so it runs
## alongside the rest of _on_event instead of stalling it. Guarded by the
## game generation in case a new game starts before the delay elapses.
func _hide_positions_after_delay(positions: Array[int], generation: int) -> void:
	_miss_open = true
	await get_tree().create_timer(REVEAL_DELAY).timeout
	if generation != _game_generation:
		return
	for pos in positions:
		_board_view.show_hidden(pos)
	_miss_open = false
	_refresh_player_bar()

## A found group is not marked in any way: its cards lie open for as long
## as missed ones do, then leave the board.
func _remove_positions_after_delay(positions: Array[int], generation: int) -> void:
	await get_tree().create_timer(REVEAL_DELAY).timeout
	if generation != _game_generation:
		return
	for pos in positions:
		_board_view.remove_card(pos)

## The last group gets its moment too before the result covers the
## board - which is then complete again, every card face up.
func _show_game_finished_after_delay(generation: int) -> void:
	await get_tree().create_timer(REVEAL_DELAY).timeout
	if generation != _game_generation:
		return
	_show_game_finished()

## Who is on turn shows in their own color, everyone else neutral; once
## the game is over, everyone does. The score line below each name is the
## only Holiday-Memory-specific part - the format is PlayerBar's.
func _refresh_player_bar(keep_turn: bool = false) -> void:
	var state: MemoryGameState = _controller.state
	if state == null:
		return
	var playing: bool = state.phase == MemoryGameState.Phase.PLAYING
	if playing and not _miss_open and not keep_turn:
		_turn_shown_id = state.current_player_id()
	var current_id: int = _turn_shown_id if playing else -1
	var entries: Array = []
	for player in state.players:
		entries.append({
			"name": player.display_name,
			"color": _player_color(player.id),
			"highlighted": not playing or player.id == current_id,
			"status_text": _score_text(player.score),
		})
	_game_screen.player_bar.update(entries)

func _player_color(player_id: int) -> Color:
	return GameColors.PLAYER_COLORS[_player_colors.get(player_id, 0)]

func _score_text(score: int) -> String:
	return "1 Gruppe" if score == 1 else "%d Gruppen" % score

func _show_game_finished() -> void:
	_board_view.restore_cards()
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
		var player: MemoryPlayerState = players[i]
		ranked.append({"name": player.display_name, "color": _player_color(player.id), "score_text": _score_text(player.score)})

	if _online != null:
		# Everyone votes on their own screen; sending the whole room back to
		# the lobby is the host's call.
		_game_screen.show_end_dialog("Spielende", ranked, "Noch ein Spiel (%d/%d)", players.size(), _lobby.screen.is_host, "Zurück zur Lobby")
	else:
		# Hotseat: everyone shares this one screen, so the consensus vote
		# the dialog is built around is a single click here.
		_game_screen.show_end_dialog("Spielende", ranked, "Noch ein Spiel (%d/%d)", 1, true, "Zurück zum Setup")
