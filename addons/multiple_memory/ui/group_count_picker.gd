## How many of a set's groups a Partie is played with: all of them, or one
## of a few fixed sizes drawn from them. Every choice says how many cards
## that makes - "6 (18 Karten)", "Alle 28 (84 Karten)".
##
## Only the dropdown; GroupSelectionBox puts it together with the choice
## of which groups take part at all.
class_name GroupCountPicker
extends OptionButton

const COUNT_FORMAT := "%d (%d Karten)"
const ALL_FORMAT := "Alle %d (%d Karten)"
const ALL_TEXT := "Alle"
const WIDTH := 280
## The sizes offered, as far as there are more groups than that.
const STEPS := [6, 12, 20]

func _init() -> void:
	custom_minimum_size = Vector2(WIDTH, 0)
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	set_total(0, 0)

## total: how many groups there are to play with (0 = not known).
## group_size: cards per group. Keeps the current choice if there are
## still enough groups for it.
func set_total(total: int, group_size: int) -> void:
	var previous := selected_count()
	clear()
	for step in STEPS:
		if step < total:
			add_item(COUNT_FORMAT % [step, step * group_size], step)
	add_item(ALL_FORMAT % [total, total * group_size] if total > 0 else ALL_TEXT, 0)
	select_count(previous)

## 0 = all groups.
func selected_count() -> int:
	return maxi(get_selected_id(), 0)

func select_count(count: int) -> void:
	var index := get_item_index(count)
	select(index if index != -1 else get_item_index(0))
