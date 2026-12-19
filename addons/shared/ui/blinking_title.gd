## Reusable start-screen title: idle state blinks one random letter at a
## time in a random accent color; begin_loading()/clear_loading() hold the
## whole title in accent-color order while a connect/join is in flight (see
## Color Party's online_lobby_view.gd, where this pattern originated).
## Game-agnostic - caller supplies the text and the accent color list
## (e.g. a game's card/piece colors) via setup(), nothing here knows what
## game it's for.
##
## One plain Label per character (not a single RichTextLabel with BBCode
## color tags) - BBCode splits a colored letter into its own shaping run,
## which drops kerning against its neighbors and visibly shifts the
## surrounding letters. Separate Labels each keep a fixed box regardless of
## which one is currently colored, so nothing ever reflows.
class_name BlinkingTitle
extends Control

@export var font_size: int = 48
## Kept free left and right: on a screen too narrow for font_size (an
## upright phone) the title gets smaller instead of running off it.
@export var side_margin: int = 20
## Zusätzlicher Abstand zwischen den Buchstaben-Labels (Laufweite/Tracking) -
## ohne das sitzen sie zu eng.
@export var letter_spacing: int = 3
@export var blink_interval_seconds: float = 2.0
## Wie lange ein geblinkter Buchstabe eingefärbt bleibt, bevor er wieder
## normal wird.
@export var blink_duration_seconds: float = 0.5
## Ein Buchstabe, der gerade dran war, kommt erst nach so vielen anderen
## Buchstaben wieder infrage.
@export var recent_letters_excluded: int = 3
## Eine Farbe, die gerade dran war, kommt erst nach so vielen anderen
## Farben wieder infrage.
@export var recent_colors_excluded: int = 2
## Mindestdauer, die begin_loading() den Titel in Akzentfarben-Reihenfolge
## hält, auch wenn clear_loading() früher aufgerufen wird (verhindert
## Geflacker bei sehr schnellen Verbindungen).
@export var loading_min_seconds: float = 0.5
## Nach dem Loading-Zustand bleibt der Titel noch so lange schlicht weiß,
## bevor das Einzelbuchstaben-Blinken wieder einsetzt.
@export var white_hold_seconds: float = 1.0

var _text: String = ""
var _accent_colors: Array = []
var _letters: Array = []
var _row: HBoxContainer
var _recent_letters: Array = []
var _recent_colors: Array = []
var _loading: bool = false
var _white_hold: bool = false
var _seq: int = 0
var _loading_started_ms: int = 0
var _blink_timer: Timer

## Must be called once before/after adding this node to the tree, before
## any blinking is expected. accent_colors should have at least 2 entries
## (a single color makes "avoid the recent color" degenerate).
func setup(p_text: String, accent_colors: Array) -> void:
	_text = p_text
	_accent_colors = accent_colors
	_rebuild()

func _ready() -> void:
	get_viewport().size_changed.connect(_fit_to_screen)
	_fit_to_screen()

func _fit_to_screen() -> void:
	if not is_inside_tree() or _letters.is_empty():
		return
	var full_width := 0.0
	for letter: Label in _letters:
		full_width += letter.get_theme_font("font").get_string_size(letter.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + letter_spacing
	var room: float = get_viewport_rect().size.x - 2.0 * side_margin
	var fitting := mini(font_size, floori(font_size * room / full_width))
	for letter: Label in _letters:
		if letter.get_theme_font_size("font_size") != fitting:
			letter.add_theme_font_size_override("font_size", maxi(fitting, 1))
	update_minimum_size()

func _get_minimum_size() -> Vector2:
	return _row.get_combined_minimum_size() if is_instance_valid(_row) else Vector2.ZERO

func _rebuild() -> void:
	for c in get_children():
		c.queue_free()
	_letters.clear()

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", letter_spacing)
	# Full rect + _get_minimum_size() below: the letters end up centered in
	# whatever width a surrounding container hands this title, and that
	# container reserves the title's real height.
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(row)
	_row = row

	for ch in _text:
		var letter := Label.new()
		letter.text = ch
		letter.add_theme_font_size_override("font_size", font_size)
		row.add_child(letter)
		_letters.append(letter)
	update_minimum_size()
	_fit_to_screen()

	_blink_timer = Timer.new()
	_blink_timer.wait_time = blink_interval_seconds
	_blink_timer.autostart = true
	_blink_timer.timeout.connect(_on_blink_timer)
	add_child(_blink_timer)

## Picks a random (non-space) letter and a random accent color, each
## avoiding recent repeats, and briefly recolors just that one letter -
## a small bit of visual life, not a functional cue.
func _on_blink_timer() -> void:
	if _loading or _white_hold or _letters.is_empty():
		return

	var idx := _pick_letter_index()
	var color := _pick_color()

	_recent_letters.append(idx)
	if _recent_letters.size() > recent_letters_excluded:
		_recent_letters.pop_front()
	_recent_colors.append(color)
	if _recent_colors.size() > recent_colors_excluded:
		_recent_colors.pop_front()

	var letter_label: Label = _letters[idx]
	letter_label.add_theme_color_override("font_color", color)

	await get_tree().create_timer(blink_duration_seconds).timeout
	# A loading/white-hold state may have begun during the await - it owns
	# every letter's color now, so this stale blink must not clear one.
	if not _loading and not _white_hold and is_instance_valid(letter_label):
		letter_label.remove_theme_color_override("font_color")

func _pick_letter_index() -> int:
	var candidates: Array = []
	for i in range(_text.length()):
		if _text[i] != " " and not _recent_letters.has(i):
			candidates.append(i)
	return candidates[randi() % candidates.size()]

func _pick_color() -> Color:
	var candidates: Array = []
	for c in _accent_colors:
		if not _recent_colors.has(c):
			candidates.append(c)
	return candidates[randi() % candidates.size()]

## Connect/join has started - hold the whole title in accent-color order.
func begin_loading() -> void:
	_seq += 1
	_loading = true
	_white_hold = false
	_loading_started_ms = Time.get_ticks_msec()
	var color_index := 0
	for i in range(_letters.size()):
		if _text[i] == " ":
			continue
		var color: Color = _accent_colors[color_index % _accent_colors.size()]
		_letters[i].add_theme_color_override("font_color", color)
		color_index += 1

## Connect/join resolved (success or failure). Keeps the accent-color
## coloring up for at least loading_min_seconds, then holds the title plain
## white for white_hold_seconds before letting the idle blink resume. A
## no-op if no loading state is active.
func clear_loading() -> void:
	if not _loading and not _white_hold:
		return
	var seq := _seq
	# null when the node isn't in the tree (headless tests, teardown) - then
	# the timed phases are skipped and the title just resets immediately.
	var tree: SceneTree = get_tree() if is_inside_tree() else null

	if _loading:
		var shown_for: float = (Time.get_ticks_msec() - _loading_started_ms) / 1000.0
		var remaining: float = loading_min_seconds - shown_for
		if remaining > 0.0 and tree != null:
			await tree.create_timer(remaining).timeout
			if seq != _seq:
				return
		_loading = false
		_white_hold = true
		for letter in _letters:
			letter.remove_theme_color_override("font_color")

	if tree != null:
		await tree.create_timer(white_hold_seconds).timeout
		if seq != _seq:
			return
	_white_hold = false

## True while begin_loading() is in effect (including its min-seconds hold)
## or the white-hold afterward - callers can use this to e.g. delay
## switching screens until the title settles (see Color Party's
## _enter_waiting_room).
func is_loading_or_holding() -> bool:
	return _loading or _white_hold
