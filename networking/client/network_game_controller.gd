## Online counterpart to LocalGameController - same shape where the game
## screen is concerned (state, event_emitted, flip_card()), so client/main.gd
## drives its board/player bar/end dialog off either without caring which
## one it has. The difference: everything happens over the wire instead of
## calling MemoryRules directly.
##
## Connecting and the lobby (creating/joining a room, who is in it) are the
## shared LobbyClient's (addons/shared); this adds Holiday Memory's own
## requests and what the server answers to them.
##
## flip_card() can only ever answer asynchronously here (server
## round-trip): a rejection arrives later via action_rejected.
class_name MemoryNetworkController
extends LobbyClient

## A fresh Partie began - state is already set; its start events follow via
## event_emitted right after.
signal game_started
signal event_emitted(event: MemoryEvent)
## Progress of the consensus "Noch ein Spiel" vote on the end dialog.
signal advance_votes_updated(count: int, total: int)
signal end_votes_updated(count: int, total: int)

## null while no Partie is running (lobby stage). Hidden cards carry no
## content here - the server strips it (HolidayMemoryStateFilter).
var state: MemoryGameState
## The pictures of the set in play (ContentSet.images) - sent by the server
## once, right before a Partie starts.
var images: Dictionary = {}

## Host-only, pre-game. The server re-broadcasts the lobby so everyone
## sees the current choice. custom_set: a set of the host's own
## (ContentSet.to_dict()), sent along instead of picking one the server
## already has - used for this lobby only.
func configure_game(content_set_id: String, active_role_ids: Array, group_selection: Dictionary, custom_set: Dictionary = {}) -> void:
	var message := {"type": "configure_game", "content_set_id": content_set_id, "active_role_ids": active_role_ids, "group_selection": group_selection}
	if not custom_set.is_empty():
		message["content_set"] = custom_set
	send(message)

func start_game() -> void:
	send({"type": "start_game"})

## player_id is ignored - the server knows who this connection is. Kept in
## the signature so it matches LocalGameController.flip_card().
func flip_card(_player_id: int, position: int) -> String:
	send({"type": "action", "position": position})
	return ""

func play_again() -> void:
	send({"type": "play_again"})

## This player's vote to end the running Partie - it ends once everyone
## has cast theirs.
func end_game() -> void:
	send({"type": "end_game"})

func return_to_lobby() -> void:
	send({"type": "return_to_lobby"})

## A lobby update is also how the server ends a Partie for everyone (the
## host chose "Zurück zur Lobby", or a player left).
func _on_lobby_update(_data: Dictionary) -> void:
	state = null

func _on_game_message(message_type: String, data: Dictionary) -> void:
	match message_type:
		"game_assets":
			images = data.get("images", {})
		"game_started":
			state = MemoryGameState.from_dict(data["state"])
			game_started.emit()
			_emit_events(data["events"])
		"state_update":
			state = MemoryGameState.from_dict(data["state"])
			_emit_events(data["events"])
		"advance_update":
			advance_votes_updated.emit(int(data["count"]), int(data["total"]))
		"end_update":
			end_votes_updated.emit(int(data["count"]), int(data["total"]))

func _emit_events(events_data: Array) -> void:
	for e in events_data:
		event_emitted.emit(MemoryEvent.from_dict(e))
