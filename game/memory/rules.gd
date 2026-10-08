## Central rule engine for Holiday Memory. Pure data in, data out - no Node,
## no scene, no network dependency, so it runs identically in a local game,
## on the server, and in headless tests.
##
## Flow: Rules.start_game() creates the initial GameState from a chosen
## ContentSet. Afterwards each turn is
## GameState + FlipCardAction -> Rules.validate() -> Rules.apply() ->
## same GameState (mutated) + Events.
class_name Rules
extends RefCounted

const MIN_PLAYERS := 2
const MAX_PLAYERS := 6
const MIN_GROUP_SIZE := 2

const MODE_ALL := "all"
const MODE_RANDOM_COUNT := "random_count"
const MODE_MANUAL := "manual"

## group_selection is one of:
##   {"mode": "all"}
##   {"mode": "random_count", "count": int}
##   {"mode": "manual", "group_ids": Array[String]}
##
## Returns {"state": GameState, "events": Array[GameEvent]} on success, or
## {"error": String} if the requested configuration is invalid. Never
## partially mutates anything on error.
static func start_game(set: ContentSet, active_role_ids: Array, group_selection: Dictionary, player_ids: Array, player_names: Dictionary, seed: int) -> Dictionary:
	if player_ids.size() < MIN_PLAYERS or player_ids.size() > MAX_PLAYERS:
		return {"error": "invalid_player_count"}

	var group_size: int = active_role_ids.size()
	if group_size < MIN_GROUP_SIZE:
		return {"error": "group_size_too_small"}

	var has_image := false
	var has_text := false
	for role_id in active_role_ids:
		var role: ContentRole = set.find_role(role_id)
		if role == null:
			return {"error": "unknown_role"}
		if role.content_type == ContentRole.TYPE_IMAGE:
			has_image = true
		elif role.content_type == ContentRole.TYPE_TEXT:
			has_text = true
	if not (has_image and has_text):
		return {"error": "content_mix_required"}

	var rng := SeededRng.new(seed)

	var chosen_groups_result: Dictionary = _resolve_groups(set, group_selection, rng)
	if chosen_groups_result.has("error"):
		return chosen_groups_result
	var chosen_groups: Array[ContentGroup] = chosen_groups_result["groups"]

	var cards_result: Dictionary = _build_cards(chosen_groups, active_role_ids, set)
	if cards_result.has("error"):
		return cards_result
	var cards: Array[Card] = cards_result["cards"]

	var shuffled_cards: Array = rng.shuffled(cards)
	var positioned_cards: Array[Card] = []
	for i in range(shuffled_cards.size()):
		var card: Card = shuffled_cards[i]
		card.position = i
		positioned_cards.append(card)

	var state := GameState.new()
	state.rng = rng
	state.group_size = group_size
	state.cards = positioned_cards

	for pid in player_ids:
		var pname: String = player_names.get(pid, str(pid))
		state.players.append(PlayerState.new(pid, pname))

	var starting_index: int = rng.randi_range(0, player_ids.size() - 1)
	var turn_order: Array[int] = []
	for pid in _rotate(player_ids, starting_index):
		turn_order.append(int(pid))
	state.turn_order = turn_order
	state.current_player_index = 0

	var events: Array[GameEvent] = [GameStartedEvent.new(state.current_player_id())]
	return {"state": state, "events": events}

## Returns "" if the action is legal, otherwise a machine-readable reason
## code. Never mutates state.
static func validate(state: GameState, action: FlipCardAction) -> String:
	if state.phase != GameState.Phase.PLAYING:
		return "game_not_playing"
	if action.player_id != state.current_player_id():
		return "not_your_turn"
	var card: Card = state.get_card(action.position)
	if card == null:
		return "invalid_position"
	if card.state == Card.STATE_MATCHED:
		return "card_already_matched"
	if card.state == Card.STATE_REVEALED:
		return "card_already_revealed"
	return ""

## Applies an already-validated action, mutates state in place, and returns
## the events that resulted from it. A turn always resolves definitively
## once group_size cards have been revealed in it: either every one of them
## shares the same group_id (match, kept, same player continues) or it
## doesn't (all of them hidden again, next player's turn) - there is no
## partial match that survives past its own turn.
static func apply(state: GameState, action: FlipCardAction) -> Array[GameEvent]:
	var events: Array[GameEvent] = []

	var card: Card = state.get_card(action.position)
	card.state = Card.STATE_REVEALED
	state.pending_positions.append(action.position)
	events.append(CardFlippedEvent.new(action.player_id, card.position, card.content_type, card.content_ref, card.group_id))

	if state.pending_positions.size() < state.group_size:
		return events

	var first_group_id: String = state.get_card(state.pending_positions[0]).group_id
	var is_match := true
	for pos in state.pending_positions:
		if state.get_card(pos).group_id != first_group_id:
			is_match = false
			break

	if is_match:
		for pos in state.pending_positions:
			state.get_card(pos).state = Card.STATE_MATCHED
		var player: PlayerState = state.get_player(action.player_id)
		player.score += 1
		player.found_group_ids.append(first_group_id)
		events.append(GroupCompletedEvent.new(action.player_id, first_group_id, state.pending_positions.duplicate()))
		events.append(ScoreChangedEvent.new(action.player_id, player.score))
		state.pending_positions.clear()

		if state.is_fully_matched():
			state.phase = GameState.Phase.FINISHED
			events.append(_build_game_finished_event(state))
		# else: the same player continues, so there is no TurnChanged.
	else:
		for pos in state.pending_positions:
			state.get_card(pos).state = Card.STATE_HIDDEN
		events.append(CardsHiddenAgainEvent.new(state.pending_positions.duplicate()))
		state.pending_positions.clear()
		state.current_player_index = (state.current_player_index + 1) % state.turn_order.size()
		events.append(TurnChangedEvent.new(state.current_player_id()))

	return events

static func _resolve_groups(set: ContentSet, group_selection: Dictionary, rng: SeededRng) -> Dictionary:
	var mode: String = group_selection.get("mode", "")
	match mode:
		MODE_ALL:
			if set.groups.is_empty():
				return {"error": "invalid_group_selection"}
			return {"groups": set.groups.duplicate()}
		MODE_RANDOM_COUNT:
			var count: int = group_selection.get("count", 0)
			if count < 1 or count > set.groups.size():
				return {"error": "invalid_group_count"}
			var drawn: Array = rng.sample(set.groups, count)
			var result: Array[ContentGroup] = []
			for g in drawn:
				result.append(g)
			return {"groups": result}
		MODE_MANUAL:
			var group_ids: Array = group_selection.get("group_ids", [])
			if group_ids.is_empty():
				return {"error": "invalid_group_selection"}
			var manual_groups: Array[ContentGroup] = []
			for gid in group_ids:
				var group: ContentGroup = set.find_group(gid)
				if group == null:
					return {"error": "unknown_group"}
				manual_groups.append(group)
			return {"groups": manual_groups}
		_:
			return {"error": "invalid_group_selection_mode"}

static func _build_cards(groups: Array[ContentGroup], active_role_ids: Array, set: ContentSet) -> Dictionary:
	var cards: Array[Card] = []
	for group in groups:
		for role_id in active_role_ids:
			if not group.members.has(role_id):
				return {"error": "group_missing_role_member"}
			var role: ContentRole = set.find_role(role_id)
			var content_ref: String = group.members[role_id]
			cards.append(Card.new(-1, role.content_type, content_ref, group.id))
	return {"cards": cards}

static func _build_game_finished_event(state: GameState) -> GameFinishedEvent:
	var results: Dictionary = {}
	var max_score := -1
	for p in state.players:
		results[p.id] = p.score
		if p.score > max_score:
			max_score = p.score
	var winner_ids: Array[int] = []
	for p in state.players:
		if p.score == max_score:
			winner_ids.append(p.id)
	return GameFinishedEvent.new(results, winner_ids)

static func _rotate(arr: Array, index: int) -> Array:
	return arr.slice(index, arr.size()) + arr.slice(0, index)
