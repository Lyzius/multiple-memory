## The memory sets a server (or a local game) offers to pick from - one
## list every room of the server shares, so a set added or removed shows
## in every open waiting room right away. Where the sets come from and are
## stored is the app's business; this only holds them.
class_name ContentCatalog
extends RefCounted

var _sets: Array[ContentSet] = []

func _init(sets: Array[ContentSet] = []) -> void:
	_sets = sets

func get_sets() -> Array[ContentSet]:
	return _sets

func find(set_id: String) -> ContentSet:
	for set in _sets:
		if set.id == set_id:
			return set
	return null

## Adds `set`, replacing one with the same id.
func upsert(set: ContentSet) -> void:
	for i in range(_sets.size()):
		if _sets[i].id == set.id:
			_sets[i] = set
			return
	_sets.append(set)

func remove(set_id: String) -> bool:
	for i in range(_sets.size()):
		if _sets[i].id == set_id:
			_sets.remove_at(i)
			return true
	return false
