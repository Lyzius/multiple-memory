## Fixture content for rule tests. Deliberately tiny and hard-coded so test
## expectations can be reasoned about by hand - unrelated to the real
## project-bundled content sets added in a later phase.
class_name MemoryTestHelpers
extends RefCounted

## 4 groups, 2 active roles (1 image + 1 text) -> group_size 2.
static func animal_set_pairs() -> ContentSet:
	var roles: Array[ContentRole] = [
		ContentRole.new("image_1", ContentRole.TYPE_IMAGE, "Bild"),
		ContentRole.new("text_de", ContentRole.TYPE_TEXT, "Text"),
	]
	var groups: Array[ContentGroup] = [
		ContentGroup.new("dog", "Hund", {"image_1": "res://dog.png", "text_de": "Hund"}),
		ContentGroup.new("cat", "Katze", {"image_1": "res://cat.png", "text_de": "Katze"}),
		ContentGroup.new("bird", "Vogel", {"image_1": "res://bird.png", "text_de": "Vogel"}),
		ContentGroup.new("fish", "Fisch", {"image_1": "res://fish.png", "text_de": "Fisch"}),
	]
	return ContentSet.new("animals_pairs", "Tiere (Paare)", roles, groups)

## 3 groups, 3 active roles (2 image + 1 text) -> group_size 3.
static func animal_set_triples() -> ContentSet:
	var roles: Array[ContentRole] = [
		ContentRole.new("image_1", ContentRole.TYPE_IMAGE, "Bild 1"),
		ContentRole.new("image_2", ContentRole.TYPE_IMAGE, "Bild 2"),
		ContentRole.new("text_de", ContentRole.TYPE_TEXT, "Text"),
	]
	var groups: Array[ContentGroup] = [
		ContentGroup.new("dog", "Hund", {"image_1": "res://dog_1.png", "image_2": "res://dog_2.png", "text_de": "Hund"}),
		ContentGroup.new("cat", "Katze", {"image_1": "res://cat_1.png", "image_2": "res://cat_2.png", "text_de": "Katze"}),
		ContentGroup.new("bird", "Vogel", {"image_1": "res://bird_1.png", "image_2": "res://bird_2.png", "text_de": "Vogel"}),
	]
	return ContentSet.new("animals_triples", "Tiere (Tripel)", roles, groups)

## Only image roles - a group needs no particular mix of pictures and texts.
static func image_only_set() -> ContentSet:
	var roles: Array[ContentRole] = [
		ContentRole.new("image_1", ContentRole.TYPE_IMAGE, "Bild 1"),
		ContentRole.new("image_2", ContentRole.TYPE_IMAGE, "Bild 2"),
	]
	var groups: Array[ContentGroup] = [
		ContentGroup.new("dog", "Hund", {"image_1": "res://dog_1.png", "image_2": "res://dog_2.png"}),
	]
	return ContentSet.new("images_only", "Nur Bilder", roles, groups)

## Starts a 2-player pairs game with a fixed seed, for tests that need a
## ready-to-play state without exercising start_game() itself.
static func start_pairs_game(seed: int = 1) -> MemoryGameState:
	var set := animal_set_pairs()
	var result: Dictionary = MemoryRules.start_game(set, ["image_1", "text_de"], {"mode": "all"}, [1, 2], {1: "Alice", 2: "Bob"}, seed)
	return result["state"]

## Finds the single pending-free turn needed to flip a specific group_id's
## cards together, regardless of where the shuffle put them. Returns the
## positions of the cards that belong to `group_id`.
static func positions_of_group(state: MemoryGameState, group_id: String) -> Array[int]:
	var positions: Array[int] = []
	for c in state.cards:
		if c.group_id == group_id:
			positions.append(c.position)
	return positions

## The first role names the groups and is no card: 2 groups, 2 card roles
## (1 image + 1 text) -> group_size 2. "fox" has no name yet.
static func named_groups_set() -> ContentSet:
	var roles: Array[ContentRole] = [
		ContentRole.new("text_1", ContentRole.TYPE_TEXT, "Name"),
		ContentRole.new("image_1", ContentRole.TYPE_IMAGE, "Bild"),
		ContentRole.new("text_2", ContentRole.TYPE_TEXT, "Englisch"),
	]
	var groups: Array[ContentGroup] = [
		ContentGroup.new("dog", "Hund", {"text_1": "Hund", "image_1": "res://dog.png", "text_2": "dog"}),
		ContentGroup.new("fox", "", {"image_1": "res://fox.png", "text_2": "fox"}),
	]
	var set := ContentSet.new("named", "Benannte Gruppen", roles, groups)
	set.first_role_is_group_name = true
	return set
