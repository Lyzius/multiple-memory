## Multiple Memory in a room: which set the host picked (from the server's
## catalog, or one of their own for this room only) and which of its
## groups are played, then one Partie at a time - every Partie stands on
## its own and starts everyone at 0. Everything around it - who plays,
## the votes, absent players, reconnecting - is GameRoom's (addons/shared/
## server/game_room.gd).
class_name MultipleMemoryRoom
extends GameRoom

var game_state: MemoryGameState

var _catalog: ContentCatalog
var _content_set_id: String = ""
## A set the host brought along for this room only (see _configure()) -
## never part of the catalog, gone with the room.
var _custom_set: ContentSet
var _active_role_ids: Array = []
var _group_selection: Dictionary = {"mode": MemoryRules.MODE_ALL}

func _init(p_id: String, p_host_peer_id: int, catalog: ContentCatalog) -> void:
	super(p_id, p_host_peer_id, MemoryRules.MIN_PLAYERS, MemoryRules.MAX_PLAYERS)
	_catalog = catalog if catalog != null else ContentCatalog.new()
	for set in _catalog.get_sets():
		if set.is_playable():
			_apply_default_config(set)
			break

## A set's playable groups by id, name and difficulty (if given) - what a
## host chooses from.
static func groups_meta(set: ContentSet) -> Array:
	var groups: Array = []
	for group in set.playable_groups():
		var meta := {"id": group.id, "name": group.name}
		if group.difficulty != GroupDifficulty.NONE:
			meta["difficulty"] = group.difficulty
		groups.append(meta)
	return groups

## The set the next/current Partie is played with, or null.
func active_set() -> ContentSet:
	if _custom_set != null and _custom_set.id == _content_set_id:
		return _custom_set
	return _catalog.find(_content_set_id)

func _apply_default_config(set: ContentSet) -> void:
	_content_set_id = set.id
	_active_role_ids = set.card_role_ids()
	_group_selection = {"mode": MemoryRules.MODE_ALL}

## config: {"content_set_id", "active_role_ids", "group_selection"} - or,
## instead of picking from the catalog, "content_set": a set of the host's
## own (ContentSet.to_dict()), used for this room alone.
func _configure(config: Dictionary) -> String:
	var custom_set: ContentSet = null
	var content_set_id := str(config.get("content_set_id", ""))
	var custom_data = config.get("content_set")
	if typeof(custom_data) == TYPE_DICTIONARY:
		var error := ContentLoader.validate(custom_data)
		if error != "":
			return error
		custom_set = ContentSet.from_dict(custom_data)
		content_set_id = custom_set.id
	elif _catalog.find(content_set_id) == null:
		return "unknown_content_set"
	var roles = config.get("active_role_ids", [])
	var selection = config.get("group_selection", {})
	_custom_set = custom_set
	_content_set_id = content_set_id
	_active_role_ids = roles.duplicate() if typeof(roles) == TYPE_ARRAY else []
	_group_selection = selection.duplicate() if typeof(selection) == TYPE_DICTIONARY else {}
	return ""

## The catalog to pick from (without pictures - names, groups, members)
## and what the host picked.
func _lobby_info() -> Dictionary:
	var sets_meta: Array = []
	for set in _catalog.get_sets():
		var roles_meta: Array = []
		# The roles that are cards - a name role is no choice of the host.
		for role in set.card_roles():
			roles_meta.append({"id": role.id, "content_type": role.content_type, "label": role.label})
		sets_meta.append({"id": set.id, "name": set.name, "group_count": set.playable_groups().size(), "groups": groups_meta(set), "roles": roles_meta})
	var set := active_set()
	return {
		"available_sets": sets_meta,
		"config": {
			"content_set_id": _content_set_id,
			"content_set_name": set.name if set != null else "",
			"active_role_ids": _active_role_ids.duplicate(),
			"group_selection": _group_selection.duplicate(),
		},
	}

func _start_game(players: Array[int], seed: int) -> Dictionary:
	var set := active_set()
	if set == null:
		return {"error": "unknown_content_set"}
	var result: Dictionary = MemoryRules.start_game(set, _active_role_ids, _group_selection, players, player_names, seed)
	if not result.has("error"):
		game_state = result["state"]
	return result

## action: {"position": int}
func _apply_action(peer_id: int, action: Dictionary) -> Dictionary:
	var position = action.get("position")
	if typeof(position) != TYPE_INT and typeof(position) != TYPE_FLOAT:
		return {"error": "invalid_position"}
	var flip := FlipCardAction.new(peer_id, int(position))
	var error := MemoryRules.validate(game_state, flip)
	if error != "":
		return {"error": error}
	return {"events": MemoryRules.apply(game_state, flip)}

func _is_finished() -> bool:
	return game_state.phase == MemoryGameState.Phase.FINISHED

func _abort() -> void:
	game_state = null

## Hidden cards travel without their content - the same for everyone.
func _state_for(_peer_id: int) -> Dictionary:
	return MultipleMemoryStateFilter.filter_hidden_cards(game_state.to_dict())

## The set's pictures go out once per Partie, ahead of the cards - which
## pictures a set has is no secret, where they lie is.
func _start_info() -> Dictionary:
	var set := active_set()
	return {"images": set.images if set != null else {}}

func _current_player_id() -> int:
	return game_state.current_player_id()

func _skip_turn(_peer_id: int) -> Dictionary:
	return {"events": MemoryRules.skip_turn(game_state)}
