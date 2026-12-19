## A difficulty as dots: one blue, two yellow, three red - or an empty
## ring while none is given. Only drawn, never clickable itself.
class_name DifficultyDots
extends Control

const RADIUS := 4.0
const GAP := 4.0

var level: int = GroupDifficulty.NONE:
	set(value):
		level = value
		queue_redraw()

func _init(p_level: int = GroupDifficulty.NONE) -> void:
	level = p_level
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var most := GroupDifficulty.LEVELS.size()
	custom_minimum_size = Vector2(most * RADIUS * 2.0 + (most - 1) * GAP, RADIUS * 2.0)

func _draw() -> void:
	var color: Color = GroupDifficulty.COLORS[level]
	if level == GroupDifficulty.NONE:
		draw_arc(size / 2.0, RADIUS, 0.0, TAU, 24, color, 1.0, true)
		return
	var step := RADIUS * 2.0 + GAP
	for i in range(level):
		var x := size.x / 2.0 + (i - (level - 1) / 2.0) * step
		draw_circle(Vector2(x, size.y / 2.0), RADIUS, color, true, -1.0, true)
