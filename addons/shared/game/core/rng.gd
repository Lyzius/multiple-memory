## Deterministic, seedable random number source. Used everywhere the Game
## Core needs randomness (shuffling, choosing a starting player) so that a
## given seed always reproduces the exact same game.
class_name SeededRng
extends RefCounted

var _rng := RandomNumberGenerator.new()

func _init(seed_value: int) -> void:
	_rng.seed = seed_value

func randi_range(from: int, to: int) -> int:
	return _rng.randi_range(from, to)

## Fisher-Yates shuffle using this generator's own seeded state, so the
## result only depends on the seed, never on global engine randomness.
func shuffled(array: Array) -> Array:
	var result := array.duplicate()
	var n := result.size()
	for i in range(n - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var tmp = result[i]
		result[i] = result[j]
		result[j] = tmp
	return result
