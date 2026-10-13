## Real smoke test for the local client wiring - instantiates the actual
## main.tscn (no mocking) in a headless SceneTree, goes from the start
## screen to the hotseat setup, starts a game, simulates card clicks, and
## checks the board/player bar/end dialog actually reacted. Its own entry
## point because each integration test needs a fresh SceneTree:
##   godot --headless --path . --script res://tests/integration/main_local_smoke_test.gd
extends SceneTree

const MISS_REVEAL_WAIT := 1.1  # a bit more than main.gd's MISS_REVEAL_DELAY
const TEST_SET_ID := "test_local_smoke_tmp"
const TEST_SET_NAME := "Test Local Smoke Tmp"

## Runs without any server: the set it plays is a private one on this
## device, put there for the test and removed again afterwards.
func _initialize() -> void:
	var example: ContentSet = ContentLoader.load_all(ContentLibrary.EXAMPLES_DIR)[0]
	var test_set := ContentSet.new(TEST_SET_ID, TEST_SET_NAME, example.roles, example.groups, example.images)
	ContentLoader.save_to_directory(test_set, ContentLibrary.LOCAL_DIR)
	var ok: bool = await _run()
	ContentLoader.delete_from_directory(TEST_SET_ID, ContentLibrary.LOCAL_DIR)
	print("PASS" if ok else "FAIL: see above")
	quit(0 if ok else 1)

func _run() -> bool:
	var ok := true

	var scene: PackedScene = load("res://client/scenes/main.tscn")
	var main: Control = scene.instantiate()
	get_root().add_child(main)
	# _ready() only fires once the tree processes a frame, not synchronously
	# on add_child(), in this bare-SceneTree --script entry point.
	await process_frame
	main._lobby.server_url = ""

	var setup_panel: Control = main.get_node("SetupPanel")
	var game_screen: GameScreen = main._game_screen
	var content_set_option: OptionButton = main.get_node("SetupPanel/ContentSetOption")
	var start_button: Button = main.get_node("SetupPanel/StartButton")

	if not main._lobby.visible or setup_panel.visible or game_screen.visible:
		print("FAIL: the app must start on the online start screen")
		ok = false
	if main._lobby.screen.color_index() != GameColors.PLAYER_COLOR_NAMES.find("Gelb"):
		print("FAIL: the start screen's color picker must start on Gelb")
		ok = false

	# "Lokal" next to "Lobby erstellen" leads to the hotseat setup.
	var local_button: Button = main._lobby.screen._alternative_buttons[MemoryLobbyView.MODE_LOCAL]
	if not local_button.visible:
		print("FAIL: 'Lokal' must be offered next to 'Lobby erstellen'")
		ok = false
	local_button.pressed.emit()

	# The start screen stays up for a moment, its title in the loading
	# state, while the sets to choose from are fetched - then the setup
	# appears, already filled.
	if not main._lobby.visible or setup_panel.visible or not main._lobby.screen.is_loading():
		print("FAIL: after 'Lokal' the start screen must stay up with its title in the loading state")
		ok = false
	var deadline := Time.get_ticks_msec() + 5000
	while not setup_panel.visible and Time.get_ticks_msec() < deadline:
		await process_frame
	if main._lobby.visible or not setup_panel.visible or game_screen.visible:
		print("FAIL: 'Lokal' must lead to the setup panel")
		ok = false
	if main.get_node("SetupPanel/ErrorLabel").text != "":
		print("FAIL: the setup must not open with a message, got '%s'" % main.get_node("SetupPanel/ErrorLabel").text)
		ok = false
	# Labels on buttons sit a little lower, for every game (GameTheme).
	var button_font: Font = start_button.get_theme_font("font")
	if not (button_font is FontVariation) or (button_font as FontVariation).baseline_offset <= 0.0:
		print("FAIL: button labels must use the shared, slightly lowered font")
		ok = false
	await process_frame
	# The setup is a box centered on the screen, as high as it gets with
	# every seat taken: the title does not move with the player count.
	var title_top: float = setup_panel.get_global_rect().position.y
	main._player_count_control.select(MemoryRules.MAX_PLAYERS)
	await process_frame
	await process_frame
	var full_rect: Rect2 = setup_panel.get_global_rect()
	var screen_height: float = main.get_viewport_rect().size.y
	if absf(full_rect.get_center().y - screen_height / 2.0) > 1.0:
		print("FAIL: with every seat taken the local setup must sit centered, is at y=%.0f..%.0f" % [full_rect.position.y, full_rect.end.y])
		ok = false
	if absf(full_rect.position.y - title_top) > 0.5 or title_top < 20.0:
		print("FAIL: the local setup's title must stay put whatever the player count (%.0f vs %.0f)" % [title_top, full_rect.position.y])
		ok = false
	main._player_count_control.select(MemoryRules.MIN_PLAYERS)
	await process_frame
	var test_item := -1
	for i in range(content_set_option.item_count):
		if content_set_option.get_item_text(i) == ContentLibrary.PRIVATE_NAME_FORMAT % TEST_SET_NAME:
			test_item = i
	if test_item == -1:
		print("FAIL: this device's private sets must appear in the setup screen even without a server")
		return false
	content_set_option.select(test_item)

	start_button.pressed.emit()

	var board_view: BoardView = main._board_view
	var player_bar: PlayerBar = game_screen.player_bar

	if setup_panel.visible or not game_screen.visible:
		print("FAIL: starting a game must switch from the setup panel to the game screen")
		ok = false
	if board_view.get_child_count() == 0:
		print("FAIL: board_view has no card views after starting a game")
		ok = false
	if player_bar.status_label_at(1) == null or player_bar.status_label_at(2) != null:
		print("FAIL: the player bar must show exactly one entry per player (default 2)")
		ok = false

	# The board is the game's part of the screen and belongs in the middle
	# of it, below the player bar.
	await process_frame
	await process_frame
	var board_center: Vector2 = board_view.get_global_rect().get_center()
	var screen_size: Vector2 = game_screen.size
	if absf(board_center.x - screen_size.x / 2.0) > 2.0:
		print("FAIL: the board must be horizontally centered, its center is at x=%.0f of %.0f" % [board_center.x, screen_size.x])
		ok = false
	if board_view.get_global_rect().position.y < player_bar.get_global_rect().end.y:
		print("FAIL: the board must sit below the player bar")
		ok = false

	var controller: LocalGameController = main._controller
	var state: MemoryGameState = controller.state

	var first_card: MemoryCardView = board_view.card_at(0)
	if first_card.text != "?":
		print("FAIL: a freshly dealt card must start face down")
		ok = false

	first_card.pressed.emit()
	# The flip is animated (Entwicklungsauftrag §15) - give the Tween time
	# to actually swap the text before asserting on it.
	await create_timer(0.3).timeout

	if first_card.text == "?":
		print("FAIL: clicking a hidden card must reveal its content")
		ok = false
	if not first_card.disabled:
		print("FAIL: a revealed, unresolved card must not be clickable again this turn")
		ok = false

	# Deliberately mismatch, to check the "last card stays visible for a
	# moment" requirement: it must NOT snap back to hidden immediately.
	var mismatch_group: String = state.cards[0].group_id
	var mismatch_position := -1
	for card in state.cards:
		if card.group_id != mismatch_group:
			mismatch_position = card.position
			break
	var second_card: MemoryCardView = board_view.card_at(mismatch_position)
	second_card.pressed.emit()
	await create_timer(0.3).timeout  # let its own flip animation finish

	if first_card.text == "?" or second_card.text == "?":
		print("FAIL: a missed pair must stay face-up right after the second flip, not snap back instantly")
		ok = false

	await create_timer(MISS_REVEAL_WAIT).timeout
	if first_card.text != "?" or second_card.text != "?":
		print("FAIL: a missed pair must flip back face-down after the reveal delay")
		ok = false

	# Play the rest of the game through the real UI (click -> signal ->
	# MemoryRules -> event -> board/player bar), not through the Game Core API
	# directly. Whoever is on turn now (the miss above already passed it to
	# the other player) sweeps every group, since a match always keeps the
	# turn with the same player.
	var sweeper: int = state.current_player_id()
	var positions_by_group: Dictionary = {}
	for card in state.cards:
		if not positions_by_group.has(card.group_id):
			positions_by_group[card.group_id] = []
		positions_by_group[card.group_id].append(card.position)

	for group_id in positions_by_group:
		for pos in positions_by_group[group_id]:
			var card_view: MemoryCardView = board_view.card_at(pos)
			if not card_view.disabled:
				card_view.pressed.emit()
				await create_timer(0.3).timeout

	# The example set has one picture and one text per group.
	var pictures := 0
	var texts := 0
	for card in state.cards:
		var shown: MemoryCardView = board_view.card_at(card.position)
		if card.content_type == ContentRole.TYPE_IMAGE:
			pictures += 1 if shown.picture() != null and shown.text == "" else 0
		else:
			texts += 1 if shown.picture() == null and shown.text == card.content_ref else 0
	if pictures != positions_by_group.size() or texts != positions_by_group.size():
		print("FAIL: every image card must show its picture and every text card its text (%d pictures, %d texts of %d each)" % [pictures, texts, positions_by_group.size()])
		ok = false

	if game_screen.end_dialog == null or not game_screen.end_dialog.visible:
		print("FAIL: the end-of-game dialog must appear once every group is matched")
		ok = false
	var sweeper_index := -1
	for i in range(state.players.size()):
		if state.players[i].id == sweeper:
			sweeper_index = i
	var finisher_status: Label = player_bar.status_label_at(sweeper_index)
	if not finisher_status.text.begins_with(str(positions_by_group.size())):
		print("FAIL: the player bar score must reflect every group the sweeping player found (expected %d), got '%s'" % [positions_by_group.size(), finisher_status.text])
		ok = false

	if game_screen.end_dialog != null:
		game_screen.end_dialog._advance_button.pressed.emit()
	if game_screen.end_dialog != null:
		print("FAIL: 'play again' must close the end-of-game dialog and start a fresh game")
		ok = false
	if main._controller.state.phase != MemoryGameState.Phase.PLAYING:
		print("FAIL: 'play again' must leave the game in the PLAYING phase")
		ok = false
	if board_view.card_at(0).text != "?":
		print("FAIL: 'play again' must deal a fresh, face-down board")
		ok = false

	return ok
