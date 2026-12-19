## How hard a group is: not given (0), or one of three levels. Given in
## the set editor, chosen from when a game is set up (GroupSelectionBox).
class_name GroupDifficulty
extends RefCounted

const NONE := 0
const EASY := 1
const MEDIUM := 2
const HARD := 3
const LEVELS := [EASY, MEDIUM, HARD]
## By level; shown as that many dots in that color.
const NAMES := ["Ohne Stufe", "Leicht", "Mittel", "Schwer"]
const COLORS := [Color(0.5, 0.5, 0.5), Color(0.35, 0.6, 1.0), Color(0.95, 0.8, 0.2), Color(0.95, 0.3, 0.27)]

## The level a stored, received or typed value stands for - a number or a
## level's name - or NONE.
static func from_value(value) -> int:
	if value is String:
		var text: String = value.strip_edges()
		for level in LEVELS:
			if text.to_lower() == NAMES[level].to_lower():
				return level
		value = text.to_float()
	if (value is int or value is float) and LEVELS.has(int(value)) and float(value) == floorf(value):
		return int(value)
	return NONE

## Whether a set's data may hold this as a group's level.
static func is_valid(value) -> bool:
	return (value is int or value is float) and (value == NONE or from_value(value) != NONE)
