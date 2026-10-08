## Real smoke test for the local client wiring - instantiates the actual
## main.tscn (no mocking) in a headless SceneTree, simulates a card click,
## and checks the board actually reacted. Its own entry point because each
## integration test needs a fresh SceneTree:
##   godot --headless --path . --script res://tests/integration/main_local_smoke_test.gd
extends SceneTree

func _initialize() -> void:
	var ok := true

	var scene: PackedScene = load("res://client/scenes/main.tscn")
	var main: Control = scene.instantiate()
	get_root().add_child(main)
	# _ready() only fires once the tree processes a frame, not synchronously
	# on add_child(), in this bare-SceneTree --script entry point.
	await process_frame

	var board_view: BoardView = main.get_node("VBoxContainer/BoardView")
	var status_label: Label = main.get_node("VBoxContainer/StatusLabel")

	if board_view.get_child_count() == 0:
		print("FAIL: board_view has no card views after starting a game")
		ok = false
	if status_label.text == "" or status_label.text == "Status":
		print("FAIL: status label was never updated after starting a game")
		ok = false

	var first_card: CardView = board_view.get_child(0)
	if first_card.text != "?":
		print("FAIL: a freshly dealt card must start face down")
		ok = false

	first_card.pressed.emit()
	if first_card.text == "?":
		print("FAIL: clicking a hidden card must reveal its content")
		ok = false
	if not first_card.disabled:
		print("FAIL: a revealed, unresolved card must not be clickable again this turn")
		ok = false

	print("PASS" if ok else "FAIL: see above")
	quit(0 if ok else 1)
