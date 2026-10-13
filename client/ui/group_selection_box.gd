## Which of a set's groups a Partie is played with - the part of setting
## up a game that is the same locally and in the host's waiting room:
##
##   "Gruppenanzahl"       all groups, or a fixed number of them drawn at
##                         random for every Partie (GroupCountPicker)
##   "Gruppen auswählen"   which groups are left out altogether
##                         (GroupExclusionDialog); the number above is then
##                         drawn from the rest
##
## What it stands for is MemoryRules' group selection, see
## group_selection(). `changed` is emitted when the player changes
## something, not when it is set from outside.
class_name GroupSelectionBox
extends VBoxContainer

signal changed

const LABEL := "Gruppenanzahl"
const CHOOSE_BUTTON := "Gruppen auswählen"
const CHOOSE_BUTTON_FORMAT := "Gruppen auswählen (%d von %d)"
const SPACER_ABOVE_BUTTON := 4

var picker: GroupCountPicker
var choose_button: Button

var _groups: Array = []  # [{"id": String, "name": String}]
var _group_size: int = 0
var _excluded: Array = []

func _init() -> void:
	var label := Label.new()
	label.text = LABEL
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(label)

	picker = GroupCountPicker.new()
	picker.item_selected.connect(func(_index: int): changed.emit())
	add_child(picker)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, SPACER_ABOVE_BUTTON)
	add_child(spacer)

	choose_button = Button.new()
	choose_button.custom_minimum_size = Vector2(GroupCountPicker.WIDTH, 0)
	choose_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	choose_button.pressed.connect(_open_dialog)
	add_child(choose_button)
	_refresh()

func _ready() -> void:
	DropdownStyle.apply(picker)

## The playable groups of the chosen set ([{"id", "name"}]) and how many
## cards each has. A different set starts without anything left out.
func set_groups(groups: Array, group_size: int) -> void:
	if _ids_of(groups) != _ids_of(_groups):
		_excluded = []
	_groups = groups
	_group_size = group_size
	_refresh()

## The choice in the form MemoryRules.start_game() takes.
func group_selection() -> Dictionary:
	var count := picker.selected_count()
	var selection := {"mode": MemoryRules.MODE_ALL}
	if count > 0:
		selection = {"mode": MemoryRules.MODE_RANDOM_COUNT, "count": count}
	if not _excluded.is_empty():
		selection[MemoryRules.EXCLUDED_KEY] = _excluded.duplicate()
	return selection

## Shows a selection made elsewhere (the room's current configuration).
func apply_selection(selection: Dictionary) -> void:
	var excluded: Array = []
	var known := _ids_of(_groups)
	for group_id in excluded_of(selection):
		if known.has(group_id):
			excluded.append(group_id)
	_excluded = excluded
	_refresh()
	picker.select_count(count_of(selection))

## How many groups are left to play with.
func remaining_count() -> int:
	return _groups.size() - _excluded.size()

## The count a group selection stands for (0 = all that are not left out).
static func count_of(selection: Dictionary) -> int:
	if selection.get("mode", "") != MemoryRules.MODE_RANDOM_COUNT:
		return 0
	return int(selection.get("count", 0))

static func excluded_of(selection: Dictionary) -> Array:
	var excluded = selection.get(MemoryRules.EXCLUDED_KEY, [])
	return excluded if typeof(excluded) == TYPE_ARRAY else []

func _refresh() -> void:
	picker.set_total(remaining_count(), _group_size)
	choose_button.disabled = _groups.size() < 2
	choose_button.text = CHOOSE_BUTTON if _excluded.is_empty() else CHOOSE_BUTTON_FORMAT % [remaining_count(), _groups.size()]

func _open_dialog() -> void:
	var dialog := GroupExclusionDialog.open(self, _groups, _excluded)
	dialog.applied.connect(func(excluded_ids: Array):
		_excluded = excluded_ids
		_refresh()
		changed.emit()
	)

func _ids_of(groups: Array) -> Array:
	var ids: Array = []
	for group in groups:
		ids.append(group["id"])
	return ids
