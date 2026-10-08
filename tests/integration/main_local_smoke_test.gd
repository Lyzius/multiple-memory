## Real smoke test for the local client wiring - instantiates the actual
## main.tscn (no mocking) in a headless SceneTree, walks through setup,
## starts a game, simulates card clicks, and checks the board/HUD
## actually reacted. Its own entry point because each integration test
## needs a fresh SceneTree:
##   godot --headless --path . --script res://tests/integration/main_local_smoke_test.gd
extends SceneTree

const MISS_REVEAL_WAIT := 1.1  # a bit more than main.gd's MISS_REVEAL_DELAY

func _initialize() -> void:
	var ok := true

	var scene: PackedScene = load("res://client/scenes/main.tscn")
	var main: Control = scene.instantiate()
	get_root().add_child(main)
	# _ready() only fires once the tree processes a frame, not synchronously
	# on add_child(), in this bare-SceneTree --script entry point.
	await process_frame

	var setup_panel: Control = main.get_node("SetupPanel")
	var game_panel: Control = main.get_node("GamePanel")
	var content_set_option: OptionButton = main.get_node("SetupPanel/ContentSetOption")
	var start_button: Button = main.get_node("SetupPanel/StartButton")

	if not setup_panel.visible or game_panel.visible:
		print("FAIL: setup panel must be shown and the game panel hidden before starting")
		ok = false
	if content_set_option.item_count == 0:
		print("FAIL: the bundled assets/content/beispiel.json set must appear in the setup screen")
		ok = false

	start_button.pressed.emit()

	var board_view: BoardView = main.get_node("GamePanel/BoardView")
	var hud_box: HBoxContainer = main.get_node("GamePanel/HudBox")

	if setup_panel.visible or not game_panel.visible:
		print("FAIL: starting a game must switch from the setup panel to the game panel")
		ok = false
	if board_view.get_child_count() == 0:
		print("FAIL: board_view has no card views after starting a game")
		ok = false
	if hud_box.get_child_count() != 2:
		print("FAIL: the HUD must show exactly one entry per player (default 2)")
		ok = false

	var controller: LocalGameController = main._controller
	var state: GameState = controller.state

	var first_card: CardView = board_view.get_child(0)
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
	var second_card: CardView = board_view.get_child(mismatch_position)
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
	# Rules -> event -> board/HUD), not through the Game Core API
	# directly, so this actually covers the wiring Phase 4 added: score
	# updates and the game-over panel. Whoever is on turn now (the miss
	# above already passed it to the other player) sweeps every group,
	# since a match always keeps the turn with the same player.
	var sweeper: int = state.current_player_id()
	var positions_by_group: Dictionary = {}
	for card in state.cards:
		if not positions_by_group.has(card.group_id):
			positions_by_group[card.group_id] = []
		positions_by_group[card.group_id].append(card.position)

	for group_id in positions_by_group:
		for pos in positions_by_group[group_id]:
			var card_view: CardView = board_view.get_child(pos)
			if not card_view.disabled:
				card_view.pressed.emit()
				await create_timer(0.3).timeout

	if not main._game_over_box.visible:
		print("FAIL: the game-over panel must appear once every group is matched")
		ok = false
	var finisher_label: Label = main._hud_labels[sweeper]
	if not finisher_label.text.ends_with(str(positions_by_group.size())):
		print("FAIL: the HUD score must reflect every group the sweeping player found (expected %d), got '%s'" % [positions_by_group.size(), finisher_label.text])
		ok = false

	var play_again_button: Button = main.get_node("GamePanel/GameOverBox/PlayAgainButton")
	play_again_button.pressed.emit()
	if main._game_over_box.visible:
		print("FAIL: 'play again' must hide the game-over panel and start a fresh game")
		ok = false
	if main._controller.state.phase != GameState.Phase.PLAYING:
		print("FAIL: 'play again' must leave the game in the PLAYING phase")
		ok = false

	print("PASS" if ok else "FAIL: see above")
	quit(0 if ok else 1)
