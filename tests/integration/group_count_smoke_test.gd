## Covers playing with only part of a set and what goes with a big one:
##   - GroupSelectionBox offers a few fixed sizes below the set's total plus
##     "Alle", each with the number of cards it makes, lets groups be left
##     out, and turns all that into MemoryRules' group selection
##   - a game started with such a selection is dealt from exactly those
##     groups
##   - BoardView arranges even a very large board within the area it is
##     given, by making the cards smaller
##   - a card always shows its whole text (CardTextFitter)
## Run with:
##   godot --headless --path . --script res://tests/integration/group_count_smoke_test.gd
extends SceneTree

func _initialize() -> void:
	var ok: bool = await _run()
	print("---- Group Count Smoke Test Result ----")
	print("PASS" if ok else "FAIL")
	quit(0 if ok else 1)

func _fail(reason: String) -> bool:
	print("FAIL: %s" % reason)
	return false

func _item_texts(option: OptionButton) -> Array:
	var texts: Array = []
	for i in range(option.item_count):
		texts.append(option.get_item_text(i))
	return texts

func _run() -> bool:
	var roles: Array[ContentRole] = [
		ContentRole.new("a", ContentRole.TYPE_TEXT, "A"),
		ContentRole.new("b", ContentRole.TYPE_TEXT, "B"),
		ContentRole.new("c", ContentRole.TYPE_TEXT, "C"),
	]
	var groups: Array[ContentGroup] = []
	for i in range(28):
		groups.append(ContentGroup.new("g%d" % i, "G%d" % i, {"a": "a%d" % i, "b": "b%d" % i, "c": "c%d" % i}))
	var set := ContentSet.new("gross", "Gross", roles, groups)

	# --- The count: benchmarks below the total, then all, with card counts ---
	var box := GroupSelectionBox.new()
	root.add_child(box)
	await process_frame
	box.set_groups(MultipleMemoryRoom.groups_meta(set), set.roles.size())
	var expected := ["6 Gruppen (18 Karten)", "12 Gruppen (36 Karten)", "20 Gruppen (60 Karten)", "Alle 28 Gruppen (84 Karten)"]
	if _item_texts(box.picker) != expected:
		return _fail("28 groups of 3 must offer %s, got %s" % [expected, _item_texts(box.picker)])
	if box.picker.selected_count() != 0 or box.group_selection() != {"mode": MemoryRules.MODE_ALL}:
		return _fail("the box must start on all groups")
	box.picker.select_count(12)
	if box.group_selection() != {"mode": MemoryRules.MODE_RANDOM_COUNT, "count": 12}:
		return _fail("a chosen size must stand for that many groups drawn at random")

	# --- Leaving groups out: asked in a dialog, the count then refers to the rest ---
	var changes := [0]
	box.changed.connect(func(): changes[0] += 1)
	box.choose_button.pressed.emit()
	var dialog := GroupExclusionDialog.open_dialog
	if dialog == null:
		return _fail("'Gruppen auswählen' must open the list of groups")
	for i in range(10):
		dialog.set_included("g%d" % i, false)
	dialog.apply()
	if changes[0] != 1 or box.remaining_count() != 18:
		return _fail("leaving 10 of 28 groups out must leave 18 and report one change")
	if _item_texts(box.picker) != ["6 Gruppen (18 Karten)", "12 Gruppen (36 Karten)", "Alle 18 Gruppen (54 Karten)"]:
		return _fail("the sizes must refer to the groups that are left, got %s" % [_item_texts(box.picker)])
	var selection: Dictionary = box.group_selection()
	if selection.get("count") != 12 or selection.get(MemoryRules.EXCLUDED_KEY, []).size() != 10:
		return _fail("the selection must carry the count and the groups left out, got %s" % selection)
	if not box.choose_button.text.contains("18 von 28"):
		return _fail("the button must say how many groups are still in, got '%s'" % box.choose_button.text)

	# What a waiting room shows is what the room is configured with.
	var mirror := GroupSelectionBox.new()
	root.add_child(mirror)
	mirror.set_groups(MultipleMemoryRoom.groups_meta(set), set.roles.size())
	mirror.apply_selection(selection)
	if mirror.group_selection() != selection:
		return _fail("a selection must be shown again exactly as it was made")

	# --- A game is dealt from exactly the groups chosen ---
	var result: Dictionary = MemoryRules.start_game(set, ["a", "b", "c"], selection, [1, 2], {1: "A", 2: "B"}, 7)
	if result.has("error") or result["state"].cards.size() != 36:
		return _fail("12 groups of 3 must deal 36 cards (error '%s')" % result.get("error", ""))
	for card in result["state"].cards:
		if selection[MemoryRules.EXCLUDED_KEY].has(card.group_id):
			return _fail("a group that was left out must not be dealt (%s)" % card.group_id)
	result = MemoryRules.start_game(set, ["a", "b", "c"], {"mode": MemoryRules.MODE_ALL, MemoryRules.EXCLUDED_KEY: selection[MemoryRules.EXCLUDED_KEY]}, [1, 2], {1: "A", 2: "B"}, 7)
	if result.has("error") or result["state"].cards.size() != 54:
		return _fail("'Alle' with 10 groups left out must deal the other 18 (error '%s')" % result.get("error", ""))

	# --- Members: some of them can be left out, at least two stay ---
	var members: Array = [{"id": "a", "name": "A"}, {"id": "b", "name": "B"}, {"id": "c", "name": "C"}]
	box.set_members(members)
	if box.active_role_ids() != ["a", "b", "c"] or box.members_button.disabled:
		return _fail("a set with three members must start with all of them, and offer to choose")
	box.members_button.pressed.emit()
	var members_dialog := GroupExclusionDialog.open_dialog
	if members_dialog == null:
		return _fail("'Mitglieder auswählen' must open the list of members")
	members_dialog.set_included("b", false)
	members_dialog.set_included("c", false)
	if not members_dialog._apply_button.disabled:
		return _fail("a group needs two cards: one member alone must not be applicable")
	members_dialog.set_included("c", true)
	members_dialog.apply()
	if changes[0] != 2 or box.active_role_ids() != ["a", "c"]:
		return _fail("leaving a member out must report one change and keep the others, got %s" % [box.active_role_ids()])
	if not box.members_button.text.contains("2 von 3") or not _item_texts(box.picker).has("Alle 18 Gruppen (36 Karten)"):
		return _fail("button and card counts must follow the members, got '%s' / %s" % [box.members_button.text, _item_texts(box.picker)])
	result = MemoryRules.start_game(set, box.active_role_ids(), box.group_selection(), [1, 2], {1: "A", 2: "B"}, 7)
	if result.has("error") or result["state"].group_size != 2 or result["state"].cards.size() != 24:
		return _fail("12 groups of the 2 chosen members must deal 24 cards (error '%s')" % result.get("error", ""))
	for card in result["state"].cards:
		if card.content_ref.begins_with("b"):
			return _fail("a member that was left out must not be dealt")
	mirror.set_members(members)
	mirror.apply_active_roles(box.active_role_ids())
	if mirror.active_role_ids() != ["a", "c"]:
		return _fail("the members a room is configured with must be shown again")
	box.set_members([{"id": "x", "name": ""}, {"id": "y", "name": ""}])
	if not box.members_button.disabled or box.active_role_ids() != ["x", "y"]:
		return _fail("another set starts with all members; with only two there is nothing to choose")

	# --- Levels: offered only where groups differ, groups without one
	# always take part, and the room deals exactly what is shown ---
	if box.difficulty_switches.visible:
		return _fail("a set without levels must not offer any")
	for i in range(28):
		groups[i].difficulty = [GroupDifficulty.EASY, GroupDifficulty.MEDIUM, GroupDifficulty.HARD, GroupDifficulty.NONE][i % 4]
	var meta: Array = MultipleMemoryRoom.groups_meta(set)
	box.set_members(members)
	box.set_groups(meta, 3)
	box.picker.select_count(0)
	if not box.difficulty_switches.visible or box.group_selection() != {"mode": MemoryRules.MODE_ALL}:
		return _fail("a set with levels must offer them, all on")
	box.choose_button.pressed.emit()
	for i in range(4):  # easy, medium, hard, none
		var dots: Array = GroupExclusionDialog.open_dialog._boxes["g%d" % i].find_children("*", "DifficultyDots", true, false)
		if (dots[0].level if not dots.is_empty() else GroupDifficulty.NONE) != groups[i].difficulty:
			return _fail("the list of groups must show each one's level")
	GroupExclusionDialog.open_dialog.set_included("g2", false)  # a hard one
	GroupExclusionDialog.open_dialog.apply()
	box.difficulty_switches.button_of(GroupDifficulty.HARD).pressed.emit()
	if box.remaining_count() != 21 or not _item_texts(box.picker).has("Alle 21 Gruppen (63 Karten)") or box.choose_button.text != GroupSelectionBox.CHOOSE_BUTTON:
		return _fail("without the hard ones 21 groups must be left, got %d / %s / %s" % [box.remaining_count(), _item_texts(box.picker), box.choose_button.text])
	selection = box.group_selection()
	result = MemoryRules.start_game(set, ["a", "b", "c"], selection, [1, 2], {1: "A", 2: "B"}, 7)
	if result.has("error") or result["state"].cards.size() != 63:
		return _fail("21 groups of 3 must deal 63 cards (error '%s')" % result.get("error", ""))
	for card in result["state"].cards:
		if set.find_group(card.group_id).difficulty == GroupDifficulty.HARD:
			return _fail("a level that is off must not be dealt")
	# As it comes back from a room, over the network.
	var over_network: Dictionary = JSON.parse_string(JSON.stringify(selection))
	mirror.set_members(members)
	mirror.set_groups(JSON.parse_string(JSON.stringify(meta)), 3)
	mirror.apply_selection(over_network)
	if mirror.group_selection() != selection:
		return _fail("levels must be shown again as chosen: %s instead of %s" % [mirror.group_selection(), selection])
	box.apply_selection(over_network)
	box.difficulty_switches.button_of(GroupDifficulty.HARD).pressed.emit()
	if box.remaining_count() != 27:
		return _fail("switched on again, the hard ones are back - except the one left out by itself, got %d" % box.remaining_count())
	# The last level can't go when nothing else is left.
	box.set_groups([{"id": "x", "name": "X", "difficulty": 1}, {"id": "y", "name": "Y", "difficulty": 3}], 3)
	box.difficulty_switches.button_of(GroupDifficulty.EASY).pressed.emit()
	box.difficulty_switches.button_of(GroupDifficulty.HARD).pressed.emit()
	if box.remaining_count() != 1:
		return _fail("something must be left to play with, got %d" % box.remaining_count())

	# A different set starts without anything left out.
	box.set_groups([{"id": "x", "name": "X"}, {"id": "y", "name": "Y"}], 2)
	if box.remaining_count() != 2 or box.group_selection() != {"mode": MemoryRules.MODE_ALL}:
		return _fail("another set must start with all of its groups")

	# --- The whole board stays within the area it is given ---
	var board := BoardView.new()
	root.add_child(board)
	board.available_width = 1000.0
	board.available_height = 600.0
	board.build(200)
	await process_frame
	await process_frame
	var needed: Vector2 = board.get_combined_minimum_size()
	if needed.x > 1000.0 or needed.y > 600.0:
		return _fail("200 cards must be arranged within 1000x600, need %s" % needed)
	if board.card_at(0).custom_minimum_size.x < BoardView.MIN_CARD_EDGE:
		return _fail("cards must not get smaller than the minimum")
	board.build(16)
	await process_frame
	if board.columns != 4 or board.card_at(0).custom_minimum_size.x != BoardView.MAX_CARD_EDGE:
		return _fail("a small board must stay a square of full-size cards, is %d columns of %s" % [board.columns, board.card_at(0).custom_minimum_size])
	# Where there is room, a board is a full rectangle, wider than high
	# and as close to a square as the card count allows.
	board.available_width = 1248.0
	board.available_height = 760.0
	for expectation in [[24, 6], [40, 8], [12, 4], [36, 6], [18, 6]]:
		board.build(expectation[0])
		if board.columns != expectation[1] or board.card_at(0).custom_minimum_size.x < MemoryCardView.CARD_SIZE.x:
			return _fail("%d cards must be laid out in %d columns of large cards, got %d columns of %s" % [expectation[0], expectation[1], board.columns, board.card_at(0).custom_minimum_size])
	board.build(24)
	if board.card_at(0).custom_minimum_size.x != BoardView.MAX_CARD_EDGE:
		return _fail("with room to spare the cards must grow to their largest size, are %s" % board.card_at(0).custom_minimum_size)

	# --- A card always shows its whole text ---
	var font: Font = ThemeDB.fallback_font
	var room := 82.0
	for content in ["Kreis", "Vereinigte Arabische Emirate", "Donaudampfschifffahrtsgesellschaft", "Sankt Kitts und Nevis", "Baden-Württemberg"]:
		var fitted: Dictionary = CardTextFitter.fit(content, font, 16, 8, room, room)
		var lines: PackedStringArray = fitted["text"].split("\n")
		for line in lines:
			if font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, fitted["font_size"]).x > room:
				return _fail("'%s': the line '%s' is wider than the card" % [content, line])
		if lines.size() * font.get_height(fitted["font_size"]) > room:
			return _fail("'%s' must fit the card's height, needs %d lines at size %d" % [content, lines.size(), fitted["font_size"]])
		var joined: String = fitted["text"].replace("-\n", "").replace("\n", " ")
		if joined.replace(" ", "").replace("-", "") != content.replace(" ", "").replace("-", ""):
			return _fail("'%s' must be shown whole, got '%s'" % [content, fitted["text"]])
	if CardTextFitter.fit("Kreis", font, 16, 8, room, room) != {"text": "Kreis", "font_size": 16}:
		return _fail("a short text must stay as it is, at full size")
	if CardTextFitter.break_points("Donaudampfschiff") != [2, 5, 10]:
		return _fail("words must be split at syllables (Do-nau-dampf-schiff), got %s" % [CardTextFitter.break_points("Donaudampfschiff")])
	if CardTextFitter.break_points("Hauptstadt") != [5]:
		return _fail("letters spoken together must stay together (Haupt-stadt), got %s" % [CardTextFitter.break_points("Hauptstadt")])

	# On an actual card: all of it, on several lines.
	var card := MemoryCardView.new()
	root.add_child(card)
	card.show_revealed("Vereinigte Arabische Emirate")
	await create_timer(0.3).timeout
	if card.content_text() != "Vereinigte Arabische Emirate" or not card.text.contains("\n") or card.is_hidden():
		return _fail("a long text must be shown on several lines, got '%s'" % card.text)
	return true
