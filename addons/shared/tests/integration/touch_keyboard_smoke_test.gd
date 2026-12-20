## TouchKeyboard without a browser: the taps, the typing and how far the
## screen moves - what the page reports is fed in by hand.
##
## Run with:
##   godot --headless --path . --script res://addons/shared/tests/integration/touch_keyboard_smoke_test.gd
extends SceneTree

var _ok := true

func _initialize() -> void:
	await _run()
	print("PASS" if _ok else "FAIL")
	quit(0 if _ok else 1)

func _expect(condition: bool, message: String) -> void:
	if not condition:
		print("FAIL: " + message)
		_ok = false

func _tap(at: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = at
		event.global_position = at
		root.push_input(event, true)
	await process_frame

func _run() -> void:
	root.size = Vector2i(1280, 900)
	var screen := Control.new()
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(screen)
	var keyboard := TouchKeyboard.new()
	screen.add_child(keyboard)
	await process_frame
	keyboard.enable()
	var fields: Array = []
	for y in [100, 600, 660]:
		var field := LineEdit.new()
		field.position = Vector2(100, y)
		field.size = Vector2(300, 40)
		screen.add_child(field)
		fields.append(field)
	await process_frame

	await _tap(Vector2(200, 620))
	_expect(keyboard.field == fields[1], "a tap on a field must open the keyboard for it")
	_expect(not fields[1].is_editing(), "Godot must not edit the field itself")

	# The keyboard leaves the upper 450 pixels: field and the one below it
	# (bottom edge 700) have to be in there.
	var covered: float = 1.0 - 450.0 / root.get_visible_rect().size.y
	_expect(is_equal_approx(keyboard.shift_for(covered), 700.0 + TouchKeyboard.MARGIN - 450.0), "the field below must be visible too, moved by %s" % keyboard.shift_for(covered))
	_expect(keyboard.shift_for(0.0) == 0.0, "without a keyboard on screen nothing moves")
	_expect(keyboard.shift_for(0.95) <= 600.0, "the field itself must never leave the screen")

	var typed: Array = []
	fields[1].text_changed.connect(func(text: String): typed.append(text))
	keyboard.handle_page_event("input", "Nina", 4)
	_expect(fields[1].text == "Nina" and typed == ["Nina"], "typing must reach the field")
	keyboard.handle_page_event("next", "Nina", 4)
	_expect(keyboard.field == fields[2], "Tab must lead to the next field")

	await _tap(Vector2(200, 120))
	_expect(keyboard.field == fields[0], "a tap on another field must change over to it")
	_expect(keyboard.shift_for(0.5) == 0.0 or fields[0].position.y - keyboard.shift_for(0.5) >= 0.0, "a field at the top stays in view")
	await _tap(Vector2(900, 400))
	_expect(keyboard.field == null, "a tap elsewhere must close the keyboard")

	var submitted: Array = []
	fields[0].text_submitted.connect(func(text: String): submitted.append(text))
	keyboard.open(fields[0])
	keyboard.handle_page_event("enter", "", 0)
	_expect(submitted.size() == 1 and keyboard.field == null, "Enter must submit and close")

	keyboard.open(fields[0])
	keyboard.handle_page_event("blur", "", 0)
	await process_frame
	await process_frame
	_expect(keyboard.field == null, "the keyboard's own hide key must end the typing")
