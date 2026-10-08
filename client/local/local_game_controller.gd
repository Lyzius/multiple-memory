## Drives the Game Core directly, with no network involved - the local
## hotseat/testing path required by Entwicklungsauftrag §13. Uses the exact
## same Rules.start_game()/validate()/apply() calls the future server will
## use, so local and online play can never diverge in behavior.
class_name LocalGameController
extends RefCounted

signal event_emitted(event: GameEvent)

var state: GameState

## Returns "" on success, or the error code from Rules.start_game().
func start_game(set: ContentSet, active_role_ids: Array, group_selection: Dictionary, player_ids: Array, player_names: Dictionary, seed: int) -> String:
	var result: Dictionary = Rules.start_game(set, active_role_ids, group_selection, player_ids, player_names, seed)
	if result.has("error"):
		return result["error"]
	state = result["state"]
	for event in result["events"]:
		event_emitted.emit(event)
	return ""

## Returns "" on success, or the rejection code from Rules.validate().
func flip_card(player_id: int, position: int) -> String:
	var action := FlipCardAction.new(player_id, position)
	var error := Rules.validate(state, action)
	if error != "":
		return error
	for event in Rules.apply(state, action):
		event_emitted.emit(event)
	return ""
