## Fixed-size result dialog: title, scrollable ranked player list, a
## consensus "weiter"-button with a live "(n/N)" vote counter, and an
## optional "Zurück zur Lobby" button. The format every game in this
## family uses - ranking logic, score text, and extra buttons (e.g. "view
## board") stay with the caller, since those genuinely differ per game.
##
## Centered on the screen by default (set `position` yourself afterward -
## e.g. centered on a game board instead - if a game needs that, see
## Color Party's _position_result_box for the pattern: re-run on resize).
##
## Usage:
##   var dialog := EndGameDialog.new()
##   parent.add_child(dialog)
##   dialog.setup(
##       "Rundenergebnis",
##       [{"name": "Alice", "color": c1, "score_text": "3 Miese"}, ...],  # already in display order
##       "Nächste Runde (%d/%d)", total_players,
##       true, "Zurück zur Lobby"
##   )
##   dialog.advance_pressed.connect(func(): controller.start_next_round())
##   dialog.back_to_lobby_pressed.connect(func(): ...)
##   # later, as other players vote:
##   dialog.update_advance_votes(count, total)
class_name EndGameDialog
extends Control

signal advance_pressed
signal back_to_lobby_pressed

const BUTTON_GAP := 8
## The vote counter inside an advance button format - left out while a
## single person decides (see _advance_text()).
const VOTE_COUNTER := "(%d/%d)"

@export var width: int = 410
@export var height: int = 536
@export var margin: int = 22
@export var background_alpha: float = 0.97
@export var corner_radius: int = 20
@export var title_font_size: int = 28
@export var line_separation: int = 10
## One line of the ranking: place, name (shown in the player's color),
## score text - "1. Alice (3 Miese)". The same for every game; what the
## score is called ("3 Miese", "2 Gruppen") is the game's own score_text.
@export var line_format: String = "%d. %s (%s)"

## The dialog panel itself - exposed so a caller can reposition it
## (default: screen-centered) or add extra buttons to `button_box` before
## the user interacts with it.
var box: Panel
## VBoxContainer holding title/list/buttons - append additional
## game-specific buttons here (e.g. "Spielfeld ansehen") if needed, before
## or after calling setup().
var button_box: VBoxContainer

var _advance_button: Button
var _advance_format: String = ""
## This player has cast their vote - the button stays disabled.
var _voted := false
## Enough players left for another game - see set_advance_possible().
var _advance_possible := true

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

## ranked_players: Array of {"name": String, "color": Color, "score_text": String},
##   already in the order to display (rank 1 = first entry) - sorting
##   direction/criteria is game-specific, this just renders the order given.
## advance_button_format: a string with exactly two %d placeholders, e.g.
##   "Nächste Runde (%d/%d)" - filled with (0, total_players) initially.
##   With fewer than two players to agree (a local game) the counter is
##   left out: the button then just reads "Nächste Runde".
## show_back_to_lobby: usually true only once a whole match (not just one
##   round of a multi-round match) has ended.
func setup(title: String, ranked_players: Array, advance_button_format: String, total_players: int, show_back_to_lobby: bool, back_to_lobby_label: String = "Zurück zur Lobby") -> void:
	for c in get_children():
		c.queue_free()

	box = Panel.new()
	box.size = Vector2(width, height)
	box.custom_minimum_size = Vector2(width, height)
	add_child(box)
	# Screen-centered default via the anchor system (not a manual
	# get_viewport_rect() read) - that call fails if this dialog is
	# positioned the same frame it's added to the tree, before layout has
	# run once (see Color Party's _position_result_box, which defers for
	# the same reason). PRESET_CENTER recomputes from `box.size` whenever
	# the parent resizes, no deferred call needed. Caller may reposition
	# afterward (e.g. centered on a game board instead).
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	# The preset only accounts for a control's intrinsic minimum size (zero
	# for a Panel), not custom_minimum_size - without growing in both
	# directions the box would hang off the center point by its top-left
	# corner instead of being centered on it.
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH

	var base_style: StyleBox = box.get_theme_stylebox("panel", "Panel")
	if base_style is StyleBoxFlat:
		var style: StyleBoxFlat = (base_style as StyleBoxFlat).duplicate()
		style.bg_color.a = background_alpha
		style.set_corner_radius_all(corner_radius)
		box.add_theme_stylebox_override("panel", style)

	var margin_container := MarginContainer.new()
	margin_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin_container.add_theme_constant_override("margin_%s" % side, margin)
	box.add_child(margin_container)

	button_box = VBoxContainer.new()
	margin_container.add_child(button_box)

	var title_label := Label.new()
	title_label.text = title
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.add_theme_font_size_override("font_size", title_font_size)
	button_box.add_child(title_label)
	_spacer(button_box, 24)

	# Standings in a ScrollContainer that eats the remaining vertical space,
	# so the buttons stay pinned to the bottom and a long list scrolls
	# instead of resizing the (fixed) dialog.
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	button_box.add_child(scroll)
	var lines_box := VBoxContainer.new()
	lines_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lines_box.add_theme_constant_override("separation", line_separation)
	scroll.add_child(lines_box)

	for i in range(ranked_players.size()):
		var p: Dictionary = ranked_players[i]
		var color: Color = p.get("color", Color.WHITE)
		var colored_name: String = "[color=#%s]%s[/color]" % [color.to_html(false), str(p.get("name", "")).xml_escape()]
		var line := RichTextLabel.new()
		line.bbcode_enabled = true
		line.fit_content = true
		line.scroll_active = false
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.text = "[center]%s[/center]" % (line_format % [i + 1, colored_name, str(p.get("score_text", ""))])
		lines_box.add_child(line)

	_spacer(button_box, 14)

	_advance_format = advance_button_format
	_advance_button = DialogButton.create(_advance_text(0, total_players))
	_voted = false
	_advance_possible = true
	_advance_button.pressed.connect(func():
		_voted = true
		advance_pressed.emit()
		_advance_button.disabled = true
	)
	button_box.add_child(_advance_button)

	if show_back_to_lobby:
		_spacer(button_box, BUTTON_GAP)
		var back_button := DialogButton.create(back_to_lobby_label)
		back_button.pressed.connect(func(): back_to_lobby_pressed.emit())
		button_box.add_child(back_button)

## Adds one more button of the dialog's own kind right above the "weiter"
## button (e.g. "Spielfeld ansehen"). Call after setup(); what it does is
## the caller's business.
func add_button_above_advance(text: String) -> Button:
	var button := DialogButton.create(text)
	var index: int = _advance_button.get_index()
	button_box.add_child(button)
	button_box.move_child(button, index)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, BUTTON_GAP)
	button_box.add_child(gap)
	button_box.move_child(gap, index + 1)
	return button

func _spacer(parent: Control, height: int) -> void:
	var s := Control.new()
	s.custom_minimum_size = Vector2(0, height)
	parent.add_child(s)

## Refreshes the "(n/N)" counter on the advance button as other players
## vote - the label text itself does not otherwise change after this
## player's own click, only the counter (and `disabled`, set by the caller
## if desired).
func update_advance_votes(count: int, total: int) -> void:
	if is_instance_valid(_advance_button) and _advance_format != "":
		_advance_button.text = _advance_text(count, total)

## Too few players left at the result for another game (the others went
## back to the waiting room): the button is greyed out until that changes.
func set_advance_possible(possible: bool) -> void:
	_advance_possible = possible
	if is_instance_valid(_advance_button):
		_advance_button.disabled = _voted or not possible

func is_advance_possible() -> bool:
	return _advance_possible

## "(n/N)" says how many of several people have agreed so far - where one
## click decides, there is nothing to count.
func _advance_text(count: int, total: int) -> String:
	if total < 2:
		return _advance_format.replace(VOTE_COUNTER, "").strip_edges()
	return _advance_format % [count, total]
