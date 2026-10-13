## Drives the Game Core directly, with no network involved - the local
## hotseat/testing path required by Entwicklungsauftrag §13. Uses the exact
## same MemoryRules.start_game()/validate()/apply() calls the future server will
## use, so local and online play can never diverge in behavior.
class_name LocalGameController
extends RefCounted

signal event_emitted(event: MemoryEvent)

var state: MemoryGameState

## Returns "" on success, or the error code from MemoryRules.start_game().
func start_game(set: ContentSet, active_role_ids: Array, group_selection: Dictionary, player_ids: Array, player_names: Dictionary, seed: int) -> String:
	var result: Dictionary = MemoryRules.start_game(set, active_role_ids, group_selection, player_ids, player_names, seed)
	if result.has("error"):
		return result["error"]
	state = result["state"]
	for event in result["events"]:
		event_emitted.emit(event)
	return ""

## Returns "" on success, or the rejection code from MemoryRules.validate().
func flip_card(player_id: int, position: int) -> String:
	var action := FlipCardAction.new(player_id, position)
	var error := MemoryRules.validate(state, action)
	if error != "":
		return error
	for event in MemoryRules.apply(state, action):
		event_emitted.emit(event)
	return ""
