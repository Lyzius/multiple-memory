## The device's own on-screen keyboard for every LineEdit, in the web build
## on phones and tablets.
##
## Godot's own support for it is not reliable there: it asks for the
## keyboard a frame after the tap, which iOS refuses (only code running
## inside the tap itself may open it), and its input method helper takes
## the focus back every 100 ms, which closes the keyboard again. So here a
## LineEdit is never edited by Godot: a tap on it focuses one hidden
## <input> in the page, still inside the tap, and whatever is typed there
## is written into the LineEdit. With an external keyboard connected the
## device simply shows none, and typing works the same way.
##
## While the keyboard covers the field - or the one below it - the whole
## screen moves up as far as needed.
##
## Usage: add one instance, before the screens with the fields (GameApp
## does). Anywhere but on a touch device in a browser it does nothing.
class_name TouchKeyboard
extends Node

## Kept free between the field and the keyboard, or the screen's top.
const MARGIN := 16.0
const MOVE_DURATION := 0.18

const PAGE_SCRIPT := """
(function () {
	if (window.touchKeyboard) return;
	var canvas = document.getElementById('canvas');
	var el = document.createElement('input');
	el.type = 'text';
	el.setAttribute('enterkeyhint', 'done');
	// At the top, so the browser never scrolls the page to show it; 16px,
	// so iOS does not zoom in.
	el.style.cssText = 'position:fixed;top:0;left:0;width:100%;height:20px;font-size:16px;border:0;padding:0;margin:0;outline:none;opacity:0;pointer-events:none;z-index:-1;';
	document.body.appendChild(el);
	var kb = { active: false, callback: null };
	function send(what) {
		if (kb.active && kb.callback) kb.callback(what, el.value, el.selectionEnd === null ? el.value.length : el.selectionEnd);
	}
	// Godot focuses the canvas on every touch, which would close the
	// keyboard between two fields.
	canvas.focus = function (options) {
		if (!kb.active) HTMLElement.prototype.focus.call(canvas, options);
	};
	el.addEventListener('input', function () { send('input'); });
	el.addEventListener('keyup', function () { send('caret'); });
	el.addEventListener('blur', function () { send('blur'); });
	el.addEventListener('keydown', function (event) {
		if (event.isComposing) return;
		if (event.key === 'Enter') { event.preventDefault(); send('enter'); }
		if (event.key === 'Tab') { event.preventDefault(); send(event.shiftKey ? 'previous' : 'next'); }
	});
	kb.open = function (text, caret, maxLength) {
		// Closed with Android's back key, the keyboard is gone but the focus
		// is not - and only a new focus brings it back.
		if (document.activeElement === el && kb.covered() < 0.05) {
			kb.active = false;
			el.blur();
		}
		kb.active = true;
		if (maxLength > 0) el.maxLength = maxLength; else el.removeAttribute('maxlength');
		el.value = text;
		el.focus({ preventScroll: true });
		el.setSelectionRange(caret, caret);
	};
	kb.setText = function (text, caret) {
		el.value = text;
		el.setSelectionRange(caret, caret);
	};
	kb.close = function () {
		kb.active = false;
		el.blur();
		canvas.focus();
	};
	// How much of the canvas the keyboard covers, 0 to 1.
	kb.covered = function () {
		var view = window.visualViewport;
		if (!view) return 0;
		var rect = canvas.getBoundingClientRect();
		return rect.height > 0 ? Math.max(0, (rect.bottom - view.offsetTop - view.height) / rect.height) : 0;
	};
	window.touchKeyboard = kb;
})();
"""

## Phones and tablets: the main pointer is a finger. An iPad says it is a
## Mac, and with a trackpad connected not even that its pointer is coarse.
const DETECT_SCRIPT := """
(('ontouchstart' in window) && (window.matchMedia('(pointer: coarse)').matches
	|| ((navigator.maxTouchPoints || 0) > 1 && /Mac|iPad|iPhone|iPod/.test(navigator.platform)))) ? 1 : 0
"""

## The field being typed into, or null.
var field: LineEdit

var _enabled := false
## window.touchKeyboard, and the callback it reports to - which only lives
## as long as it is referenced here. Both null in tests.
var _page: JavaScriptObject
var _callback: JavaScriptObject
## The tap being handled went to a field.
var _tapped_field := false
## The browser closed the keyboard (its "hide" key, another app, ...).
var _dismissed := false
var _shift := 0.0
var _move: Tween

func _ready() -> void:
	if OS.has_feature("web") and int(JavaScriptBridge.eval(DETECT_SCRIPT, true)) == 1:
		JavaScriptBridge.eval(PAGE_SCRIPT, true)
		_page = JavaScriptBridge.get_interface("touchKeyboard")
		_callback = JavaScriptBridge.create_callback(_on_page_event)
		_page.callback = _callback
		# Events are handled at once instead of with the next frame: still
		# inside the tap.
		Input.use_accumulated_input = false
		enable()

## Takes over every LineEdit that enters the tree from now on.
func enable() -> void:
	_enabled = true
	get_tree().node_added.connect(_on_node_added)

func _exit_tree() -> void:
	if _enabled:
		close()

func _on_node_added(node: Node) -> void:
	var added := node as LineEdit
	if added == null or added.gui_input.is_connected(_on_field_input.bind(added)):
		return
	added.virtual_keyboard_enabled = false
	# Never focused, so Godot never starts editing it itself.
	added.focus_mode = Control.FOCUS_NONE
	added.gui_input.connect(_on_field_input.bind(added))
	added.draw.connect(_draw_focus.bind(added))

## Opens on the release, not on the touch: only that counts as a tap for
## the browser.
func _on_field_input(event: InputEvent, target: LineEdit) -> void:
	if event is InputEventMouseMotion:
		target.accept_event()
		return
	var click := event as InputEventMouseButton
	if click == null or click.button_index != MOUSE_BUTTON_LEFT:
		return
	target.accept_event()
	if not click.pressed and target.editable and Rect2(Vector2.ZERO, target.size).has_point(click.position):
		_tapped_field = true
		open(target, _caret_at(target, click.position.x))

## A tap anywhere else closes the keyboard - once whatever was tapped has
## handled it, so nothing moves away under the finger.
func _input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if field == null or click == null or click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	_tapped_field = false
	(func():
		if not _tapped_field:
			close()
	).call_deferred()

func open(target: LineEdit, caret: int = -1) -> void:
	if field != null and field != target:
		_release_field()
	field = target
	_dismissed = false
	field.caret_force_displayed = true
	field.caret_column = field.text.length() if caret < 0 else caret
	field.queue_redraw()
	if _page != null:
		_page.open(field.text, field.caret_column, field.max_length)

func close() -> void:
	if field == null:
		return
	_release_field()
	if _page != null:
		_page.close()
	_move_to(0.0)

func _release_field() -> void:
	if is_instance_valid(field):
		field.caret_force_displayed = false
		field.queue_redraw()
	field = null

func _draw_focus(target: LineEdit) -> void:
	if target == field:
		target.draw_style_box(target.get_theme_stylebox("focus"), Rect2(Vector2.ZERO, target.size))

func _on_page_event(args: Array) -> void:
	handle_page_event(str(args[0]), str(args[1]), int(args[2]))

## what: "input"/"caret" (typed, caret moved), "enter", "next"/"previous"
## (Tab on an external keyboard), "blur" (the keyboard was closed).
func handle_page_event(what: String, text: String, caret: int) -> void:
	if not is_instance_valid(field):
		return
	match what:
		"input", "caret":
			if field.text != text:
				field.text = text
				field.caret_column = caret
				field.text_changed.emit(text)
				# The field's owner may have its own idea of the text (a
				# lobby code is uppercase) - once it had its say.
				_send_back_text.call_deferred()
			field.caret_column = caret
		"enter":
			_submit()
		"next", "previous":
			var next: LineEdit = neighbour(field, what == "next")
			if next != null:
				open(next)
		"blur":
			_dismissed = true

func _send_back_text() -> void:
	if _page != null and is_instance_valid(field) and str(_page_text()) != field.text:
		_page.setText(field.text, field.caret_column)

func _page_text() -> Variant:
	return JavaScriptBridge.eval("document.activeElement ? document.activeElement.value : ''", true)

## Enter does what it does in a field Godot edits itself.
func _submit() -> void:
	var submitted := field
	close()
	var event := InputEventKey.new()
	event.keycode = KEY_ENTER
	event.pressed = true
	submitted.gui_input.emit(event)
	submitted.text_submitted.emit(submitted.text)

## The field Tab leads to: the one it names itself (focus_next), else the
## next one on the screen.
func neighbour(from: LineEdit, forward: bool) -> LineEdit:
	var path: NodePath = from.focus_next if forward else from.focus_previous
	if not path.is_empty():
		return from.get_node_or_null(path) as LineEdit
	var fields: Array = _visible_fields()
	var index: int = fields.find(from) + (1 if forward else -1)
	return fields[index] if index >= 0 and index < fields.size() else null

func _visible_fields() -> Array:
	return get_parent().find_children("*", "LineEdit", true, false).filter(func(candidate: LineEdit) -> bool:
		return candidate.is_visible_in_tree() and candidate.editable
	)

func _process(_delta: float) -> void:
	if not _enabled or field == null:
		return
	var gone: bool = not is_instance_valid(field) or not field.is_visible_in_tree()
	if gone or (_dismissed and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)):
		close()
		return
	if _page != null and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_move_to(shift_for(float(_page.covered())))

## How far the screen has to move up while the keyboard covers this part
## of it (0 to 1): until the field and the one below it are in view, but
## never so far that the field itself leaves it at the top.
func shift_for(covered: float) -> float:
	var height: float = get_viewport().get_visible_rect().size.y
	var rect: Rect2 = field.get_global_rect()
	var bottom: float = rect.end.y
	var below: LineEdit = _field_below()
	if below != null:
		bottom = below.get_global_rect().end.y
	var needed: float = bottom + MARGIN - height * (1.0 - covered)
	return maxf(minf(minf(needed, rect.position.y - MARGIN), height * covered), 0.0)

func _field_below() -> LineEdit:
	var rect: Rect2 = field.get_global_rect()
	var nearest: LineEdit = null
	for candidate in _visible_fields():
		var top: float = candidate.get_global_rect().position.y
		if top >= rect.end.y and (nearest == null or top < nearest.get_global_rect().position.y):
			nearest = candidate
	return nearest

## Moves everything on screen, whatever it is and however it is laid out -
## taps still land where they are seen.
func _move_to(shift: float) -> void:
	if is_equal_approx(shift, _shift):
		return
	_shift = shift
	if _move != null:
		_move.kill()
	var viewport := get_viewport()
	if not is_inside_tree() or is_queued_for_deletion():
		viewport.canvas_transform = Transform2D(0.0, Vector2(0.0, -shift))
		return
	_move = create_tween()
	_move.tween_method(func(y: float): viewport.canvas_transform = Transform2D(0.0, Vector2(0.0, y)), viewport.canvas_transform.origin.y, -shift, MOVE_DURATION)

## The caret position nearest to x, in the field's own coordinates.
func _caret_at(target: LineEdit, x: float) -> int:
	var font: Font = target.get_theme_font("font")
	var font_size: int = target.get_theme_font_size("font_size")
	var offset: float = x - target.get_theme_stylebox("normal").get_margin(SIDE_LEFT) - target.get_scroll_offset()
	var best := 0
	var best_distance := absf(offset)
	for i in range(1, target.text.length() + 1):
		var distance := absf(offset - font.get_string_size(target.text.substr(0, i), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)
		if distance < best_distance:
			best = i
			best_distance = distance
	return best
