## The player list at the top of the game screen, in the format Color
## Party's game screen established: fixed-width boxes centered in a row,
## at most 3 per row (4 -> 2+2, 5 -> 3+2, 6 -> 3+3), each with the name on
## top and exactly one status line below. Whoever is on turn (or, once a
## round is over, everyone) shows their name in their own accent color,
## everyone else neutral - no separate "it's X's turn" text needed.
##
## The format is fixed here; what goes into its blanks is the game's:
## `name_suffix` (Color Party: chip totals, a disconnect countdown) and
## `status_text` (Color Party: "5 Karten", Multiple Memory: "2 Gruppen").
##
## Usage:
##   var bar := PlayerBar.new()
##   parent.add_child(bar)
##   bar.update([
##       {"name": "Alice", "color": GameColors.PLAYER_COLORS[0], "highlighted": true, "status_text": "5 Karten"},
##       {"name": "Bob", "color": GameColors.PLAYER_COLORS[1], "highlighted": false, "name_suffix": " (3 M)", "status_text": "Fertig!"},
##   ])
class_name PlayerBar
extends VBoxContainer

## A player's entry was clicked; index in seating order.
signal player_pressed(index: int)

@export var max_per_row: int = 3
@export var box_width: int = 140
@export var box_separation: int = 48
@export var row_spacing: int = 20

func _init() -> void:
	add_theme_constant_override("separation", row_spacing)
	mouse_filter = Control.MOUSE_FILTER_PASS

## players: Array of Dictionary, in seating order:
##   "name": String
##   "color": Color - this player's accent color
##   "highlighted": bool - true shows the name in `color` (on turn, or
##       everyone at round end), false in the default text color
##   "name_suffix": String, optional - appended to the name, never colored
##   "status_text": String, optional - the line below the name. Always
##       rendered, even when empty, so the bar's height never changes and
##       nothing below it jumps.
func update(players: Array) -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()

	var index := 0
	for row_size in row_sizes(players.size()):
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", box_separation)
		row.mouse_filter = Control.MOUSE_FILTER_PASS
		add_child(row)
		for i in range(row_size):
			var box := _build_player_box(players[index])
			box.gui_input.connect(_on_box_input.bind(index))
			row.add_child(box)
			index += 1

func _on_box_input(event: InputEvent, index: int) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		player_pressed.emit(index)

## How many players go into each row. Beyond max_per_row they are split as
## evenly as possible across two rows, the first one getting the extra
## player when the count is odd.
func row_sizes(player_count: int) -> Array:
	if player_count <= max_per_row:
		return [player_count]
	var first_row: int = (player_count + 1) / 2
	return [first_row, player_count - first_row]

## The status label of the player at `index` (seating order) - for callers
## that want to read back what is shown, e.g. tests.
func status_label_at(index: int) -> Label:
	for row in get_children():
		if index < row.get_child_count():
			return row.get_child(index).get_child(1)
		index -= row.get_child_count()
	return null

func _build_player_box(p: Dictionary) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(box_width, 0)

	var name_text: String = str(p.get("name", "")).xml_escape()
	if p.get("highlighted", false):
		var color: Color = p.get("color", Color.WHITE)
		name_text = "[color=#%s]%s[/color]" % [color.to_html(false), name_text]
	name_text += str(p.get("name_suffix", "")).xml_escape()

	# RichTextLabel: the suffix stays uncolored next to a colored name,
	# which a plain Label cannot do.
	var name_label := RichTextLabel.new()
	name_label.bbcode_enabled = true
	name_label.fit_content = true
	name_label.scroll_active = false
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_label.text = "[center]%s[/center]" % name_text
	box.add_child(name_label)

	var status_label := Label.new()
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.text = str(p.get("status_text", ""))
	box.add_child(status_label)
	return box
