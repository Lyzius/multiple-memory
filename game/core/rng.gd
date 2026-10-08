## Deterministic, seedable random source. Used everywhere the Game Core
## needs randomness (dealing/shuffling the board, picking the starting
## player, drawing a random subset of card groups) so a given seed always
## reproduces the exact same game.
class_name SeededRng
extends RefCounted

var _rng := RandomNumberGenerator.new()

func _init(seed_value: int) -> void:
	_rng.seed = seed_value

func randi_range(from: int, to: int) -> int:
	return _rng.randi_range(from, to)

## Fisher-Yates shuffle using this generator's own seeded state. Returns a
## new array; the input is never mutated.
func shuffled(array: Array) -> Array:
	var result := array.duplicate()
	for i in range(result.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var tmp = result[i]
		result[i] = result[j]
		result[j] = tmp
	return result

## Draws `count` distinct elements out of `array` without replacement,
## using the same shuffle (so it stays reproducible from the same seed).
func sample(array: Array, count: int) -> Array:
	return shuffled(array).slice(0, count)
