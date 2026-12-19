class_name CardsHiddenAgainEvent
extends MemoryEvent

var positions: Array[int]

func _init(p_positions: Array[int]) -> void:
	positions = p_positions

func to_dict() -> Dictionary:
	return {"type": "cards_hidden_again", "positions": positions.duplicate()}

static func from_dict(data: Dictionary) -> CardsHiddenAgainEvent:
	var positions: Array[int] = []
	for p in data["positions"]:
		positions.append(int(p))
	return CardsHiddenAgainEvent.new(positions)
