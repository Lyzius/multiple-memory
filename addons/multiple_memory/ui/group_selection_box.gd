## Which of a set's members and groups a Partie is played with - the part
## of setting up a game that is the same locally and in the host's
## waiting room:
##
##   "Mitglieder auswählen"  which members are dealt as cards - all of
##                         them, or some (at least two, a group needs two
##                         cards). A member that only names the groups is
##                         never offered: it is no card.
##   Leicht/Mittel/Schwer  which levels of difficulty take part - offered
##                         only for a set whose groups have different ones;
##                         groups without a level always take part
##   "Gruppenanzahl"       all groups, or a fixed number of them drawn at
##                         random for every Partie (GroupCountPicker)
##   "Gruppen auswählen"   which groups are left out altogether
##                         (GroupExclusionDialog); the number above is then
##                         drawn from the rest
##
## What it stands for is MemoryRules' group selection, see
## group_selection(), and its active roles, see active_role_ids().
## `changed` is emitted when the player changes something, not when it is
## set from outside.
class_name GroupSelectionBox
extends VBoxContainer

signal changed

const LABEL := "Gruppenanzahl"
const CHOOSE_BUTTON := "Gruppen auswählen"
const CHOOSE_BUTTON_FORMAT := "Gruppen auswählen (%d von %d)"
const SPACER_ABOVE_BUTTON := 4
const MEMBERS_BUTTON := "Mitglieder auswählen"
const MEMBERS_BUTTON_FORMAT := "Mitglieder auswählen (%d von %d)"
const MEMBERS_TITLE := "Mitglieder auswählen"
const UNNAMED_MEMBER_FORMAT := "Mitglied %d"
## Between the members' button and "Gruppenanzahl".
const SPACER_BELOW_MEMBERS := 8
const SPACER_BELOW_DIFFICULTIES := 8
## In a group selection: the levels that take part, if not all do. Only
## says what to show - the groups of the other levels are among those left
## out (MemoryRules.EXCLUDED_KEY), which is what the rules go by.
const DIFFICULTIES_KEY := "difficulties"

var members_button: Button
var picker: GroupCountPicker
var choose_button: Button

var difficulty_switches: DifficultySwitches

var _groups: Array = []  # [{"id": String, "name": String, "difficulty": int}]
var _group_size: int = 0
## Left out one by one, whatever their level.
var _excluded: Array = []
var _levels_off: Array = []
var _difficulty_spacer: Control
var _members: Array = []  # [{"id": String, "name": String}] - the card roles
var _excluded_members: Array = []

func _init() -> void:
	members_button = Button.new()
	members_button.custom_minimum_size = Vector2(GroupCountPicker.WIDTH, 0)
	members_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	members_button.pressed.connect(_open_members_dialog)
	add_child(members_button)
	var members_spacer := Control.new()
	members_spacer.custom_minimum_size = Vector2(0, SPACER_BELOW_MEMBERS)
	add_child(members_spacer)

	difficulty_switches = DifficultySwitches.new()
	difficulty_switches.custom_minimum_size = Vector2(GroupCountPicker.WIDTH, 0)
	difficulty_switches.toggled.connect(_toggle_level)
	add_child(difficulty_switches)
	_difficulty_spacer = Control.new()
	_difficulty_spacer.custom_minimum_size = Vector2(0, SPACER_BELOW_DIFFICULTIES)
	add_child(_difficulty_spacer)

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

## The chosen set's members that are cards ([{"id", "name"}], in the
## set's order). A different set starts with all of them. Call before
## set_groups(): how many cards a group has then follows from them.
func set_members(members: Array) -> void:
	if _ids_of(members) != _ids_of(_members):
		_excluded_members = []
	_members = members
	_refresh()

## The roles that are dealt, as MemoryRules.start_game() takes them.
func active_role_ids() -> Array:
	var ids: Array = []
	for member_id in _ids_of(_members):
		if not _excluded_members.has(member_id):
			ids.append(member_id)
	return ids

## Shows the roles a room is configured with (an unknown id is ignored).
func apply_active_roles(role_ids: Array) -> void:
	if role_ids.is_empty():
		return
	var excluded: Array = []
	for member_id in _ids_of(_members):
		if not role_ids.has(member_id):
			excluded.append(member_id)
	_excluded_members = excluded
	_refresh()

## The playable groups of the chosen set ([{"id", "name"}], "difficulty"
## if given) and how many cards each has - unless set_members() said which
## members there are. A different set starts without anything left out.
func set_groups(groups: Array, group_size: int) -> void:
	var cleaned: Array = []
	for group in groups:
		cleaned.append({"id": group["id"], "name": str(group.get("name", "")), "difficulty": GroupDifficulty.from_value(group.get("difficulty", GroupDifficulty.NONE))})
	# Compared in full: the groups of different sets are often numbered alike.
	if cleaned != _groups:
		_excluded = []
		_levels_off = []
	_groups = cleaned
	_group_size = group_size
	_refresh()

## The choice in the form MemoryRules.start_game() takes.
func group_selection() -> Dictionary:
	var count := picker.selected_count()
	var selection := {"mode": MemoryRules.MODE_ALL}
	if count > 0:
		selection = {"mode": MemoryRules.MODE_RANDOM_COUNT, "count": count}
	var left_out: Array = []
	for group in _groups:
		if not _takes_part(group):
			left_out.append(group["id"])
	if not left_out.is_empty():
		selection[MemoryRules.EXCLUDED_KEY] = left_out
	if not _levels_off.is_empty():
		selection[DIFFICULTIES_KEY] = _levels_on()
	return selection

## Shows a selection made elsewhere (the room's current configuration).
func apply_selection(selection: Dictionary) -> void:
	var on = selection.get(DIFFICULTIES_KEY)
	_levels_off = []
	if typeof(on) == TYPE_ARRAY:
		var levels_on: Array = on.map(func(level): return GroupDifficulty.from_value(level))
		_levels_off = _offered_levels().filter(func(level): return not levels_on.has(level))
	var left_out := excluded_of(selection)
	var excluded: Array = []
	for group in _groups:
		# A group whose level is off is left out because of that - unless
		# it is known here to have been left out by itself before.
		if left_out.has(group["id"]) and (not _levels_off.has(group["difficulty"]) or _excluded.has(group["id"])):
			excluded.append(group["id"])
	_excluded = excluded
	_refresh()
	picker.select_count(count_of(selection))

## How many groups are left to play with.
func remaining_count() -> int:
	return _groups.filter(_takes_part).size()

func _takes_part(group: Dictionary) -> bool:
	return not _excluded.has(group["id"]) and not _levels_off.has(group["difficulty"])

## The groups of the levels that are on.
func _groups_to_choose_from() -> Array:
	return _groups.filter(func(group): return not _levels_off.has(group["difficulty"]))

## The levels the set's groups have - none if they are all alike, as there
## is nothing to choose then.
func _offered_levels() -> Array:
	var found: Dictionary = {}
	for group in _groups:
		found[group["difficulty"]] = true
	if found.size() < 2:
		return []
	return GroupDifficulty.LEVELS.filter(func(level): return found.has(level))

func _levels_on() -> Array:
	return _offered_levels().filter(func(level): return not _levels_off.has(level))

## Something has to be left to play with: the last level stays on, and if
## all groups of the levels now on were left out one by one, they are back.
func _toggle_level(level: int) -> void:
	var before := _levels_off.duplicate()
	if _levels_off.has(level):
		_levels_off.erase(level)
	else:
		_levels_off.append(level)
	if _groups_to_choose_from().is_empty():
		_levels_off = before
		return
	if remaining_count() == 0:
		for group in _groups_to_choose_from():
			_excluded.erase(group["id"])
	_refresh()
	changed.emit()

## The count a group selection stands for (0 = all that are not left out).
static func count_of(selection: Dictionary) -> int:
	if selection.get("mode", "") != MemoryRules.MODE_RANDOM_COUNT:
		return 0
	return int(selection.get("count", 0))

static func excluded_of(selection: Dictionary) -> Array:
	var excluded = selection.get(MemoryRules.EXCLUDED_KEY, [])
	return excluded if typeof(excluded) == TYPE_ARRAY else []

## Cards per group: the members taking part, if they are known.
func cards_per_group() -> int:
	return active_role_ids().size() if not _members.is_empty() else _group_size

func _refresh() -> void:
	picker.set_total(remaining_count(), cards_per_group())
	# Nothing to choose with only as many members as a group needs.
	members_button.disabled = _members.size() <= MemoryRules.MIN_GROUP_SIZE
	members_button.text = MEMBERS_BUTTON if _excluded_members.is_empty() else MEMBERS_BUTTON_FORMAT % [active_role_ids().size(), _members.size()]
	var offered := _offered_levels()
	difficulty_switches.show_levels(offered, _levels_on())
	difficulty_switches.visible = not offered.is_empty()
	_difficulty_spacer.visible = difficulty_switches.visible
	var choosable := _groups_to_choose_from().size()
	choose_button.disabled = choosable < 2
	choose_button.text = CHOOSE_BUTTON if remaining_count() == choosable else CHOOSE_BUTTON_FORMAT % [remaining_count(), choosable]

func _open_dialog() -> void:
	var choosable := _groups_to_choose_from()
	var dialog := GroupExclusionDialog.open(self, choosable, _excluded)
	dialog.applied.connect(func(excluded_ids: Array):
		# What was left out of the levels that are off stays left out.
		var shown := _ids_of(choosable)
		_excluded = _excluded.filter(func(id): return not shown.has(id)) + excluded_ids
		_refresh()
		changed.emit()
	)

func _open_members_dialog() -> void:
	var dialog := GroupExclusionDialog.open(self, _members, _excluded_members, MEMBERS_TITLE, MemoryRules.MIN_GROUP_SIZE, UNNAMED_MEMBER_FORMAT)
	dialog.applied.connect(func(excluded_ids: Array):
		_excluded_members = excluded_ids
		_refresh()
		changed.emit()
	)

func _ids_of(groups: Array) -> Array:
	var ids: Array = []
	for group in groups:
		ids.append(group["id"])
	return ids
