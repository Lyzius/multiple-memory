## Holiday Memory's server. Sockets, rooms and the lobby are the shared
## LobbyServer's (addons/shared); what a room does with a game is
## HolidayMemoryRoom's (addons/holiday_memory). This is what lies between:
## which message leads to which call on a room, what goes back to whom,
## and the server's catalog of memory sets.
class_name MemoryGameServer
extends LobbyServer

## room_manager, as what it is here.
var memory_rooms: HolidayMemoryRoomManager

## Shared secret for changing the public set catalog (save_content_set/
## delete_content_set). Empty = nobody can.
var _admin_token: String
## Where this server's sets live, so they survive a restart; "" = nowhere.
var _upload_dir: String

## initial_sets: sets to offer besides whatever upload_dir holds - what a
## test hands in; the real server keeps all of its sets in upload_dir.
func _init(initial_sets: Array[ContentSet], admin_token: String = "", upload_dir: String = "") -> void:
	memory_rooms = HolidayMemoryRoomManager.new(initial_sets)
	super(memory_rooms)
	_admin_token = admin_token
	_upload_dir = upload_dir
	if upload_dir != "":
		for set in ContentLoader.load_all(upload_dir):
			memory_rooms.upsert_content_set(set)

func _on_game_message(peer_id: int, message_type: String, data: Dictionary) -> void:
	match message_type:
		"configure_game":
			_handle_configure_game(peer_id, data)
		"start_game":
			_handle_start_game(peer_id)
		"action":
			_handle_action(peer_id, data)
		"play_again":
			_handle_play_again(peer_id)
		"return_to_lobby":
			_handle_return_to_lobby(peer_id)
		"end_game":
			_handle_end_game(peer_id)
		"list_content_sets":
			_handle_list_content_sets(peer_id)
		"get_content_set":
			_handle_get_content_set(peer_id, data)
		"save_content_set":
			_handle_save_content_set(peer_id, data)
		"delete_content_set":
			_handle_delete_content_set(peer_id, data)
		_:
			send_error(peer_id, "unknown_message_type")

## What the waiting room needs besides the player list: which sets the
## host can pick, and what is currently picked.
func _lobby_extras(room: Room) -> Dictionary:
	var sets_meta: Array = []
	for set in memory_rooms.get_content_sets():
		var roles_meta: Array = []
		for role in set.roles:
			roles_meta.append({"id": role.id, "content_type": role.content_type, "label": role.label})
		sets_meta.append({"id": set.id, "name": set.name, "group_count": set.playable_groups().size(), "groups": _groups_meta(set), "roles": roles_meta})
	return {"available_sets": sets_meta, "config": (room as HolidayMemoryRoom).lobby_config()}

## The groups a Partie can be dealt from, by id and name - what a host
## needs to choose which of them take part.
func _groups_meta(set: ContentSet) -> Array:
	var groups: Array = []
	for group in set.playable_groups():
		groups.append({"id": group.id, "name": group.name})
	return groups

## No reconnect in this MVP: a Partie that lost a player can't be finished,
## so everyone left goes back to the waiting room together.
func _on_player_left(room: Room, _peer_id: int) -> void:
	if room.started:
		(room as HolidayMemoryRoom).abort_game()

func _handle_configure_game(peer_id: int, data: Dictionary) -> void:
	var room: HolidayMemoryRoom = _room_of(peer_id)
	if room == null:
		return
	# A host may bring a set of their own instead of picking a public one;
	# it then exists for this room only (see HolidayMemoryRoom.configure()).
	var custom_set: ContentSet = null
	var custom_data = data.get("content_set")
	if typeof(custom_data) == TYPE_DICTIONARY:
		var set_error := ContentLoader.validate(custom_data)
		if set_error != "":
			send_error(peer_id, set_error)
			return
		custom_set = ContentSet.from_dict(custom_data)
	var error := room.configure(peer_id, str(data.get("content_set_id", "")), data.get("active_role_ids", []), data.get("group_selection", {}), custom_set)
	if error != "":
		send_error(peer_id, error)
		return
	broadcast_lobby(room)

func _handle_start_game(peer_id: int) -> void:
	var room: HolidayMemoryRoom = _room_of(peer_id)
	if room == null:
		return
	var result := room.start(peer_id, randi())
	if result.has("error"):
		send_error(peer_id, result["error"])
		return
	# The set's pictures go out once, ahead of the first state - cards then
	# only ever refer to them by id. Which pictures a set has is no secret;
	# where they lie is (see HolidayMemoryStateFilter).
	broadcast(room.player_order, {"type": "game_assets", "images": room.active_set().images})
	_broadcast_state(room, "game_started", result["events"])

func _handle_action(peer_id: int, data: Dictionary) -> void:
	var room: HolidayMemoryRoom = _room_of(peer_id)
	if room == null:
		return
	var position = data.get("position")
	if typeof(position) != TYPE_INT and typeof(position) != TYPE_FLOAT:
		send_error(peer_id, "invalid_position")
		return
	var result := room.try_flip_card(peer_id, int(position))
	if result.has("error"):
		send_error(peer_id, result["error"])
		return
	_broadcast_state(room, "state_update", result["events"])

func _handle_play_again(peer_id: int) -> void:
	var room: HolidayMemoryRoom = _room_of(peer_id)
	if room == null:
		return
	var error := room.vote_play_again(peer_id)
	if error != "":
		send_error(peer_id, error)
		return
	# Every vote is broadcast so each end dialog can show the "(n/N)" counter.
	broadcast(room.player_order, {"type": "advance_update", "count": room.play_again_count(), "total": room.player_order.size()})
	if not room.all_voted_play_again():
		return
	var result := room.play_again(randi())
	if result.has("error"):
		broadcast(room.player_order, {"type": "error", "reason": result["error"]})
		return
	_broadcast_state(room, "game_started", result["events"])

## Every vote is broadcast so each "Beenden" button can show its "(n/N)"
## counter; once everyone agreed the Partie is dropped and the room is
## back in its waiting room, everyone still in it.
func _handle_end_game(peer_id: int) -> void:
	var room: HolidayMemoryRoom = _room_of(peer_id)
	if room == null:
		return
	var error := room.vote_end_game(peer_id)
	if error != "":
		send_error(peer_id, error)
		return
	broadcast(room.player_order, {"type": "end_update", "count": room.end_vote_count(), "total": room.player_order.size()})
	if not room.all_voted_end():
		return
	room.abort_game()
	broadcast_lobby(room)

func _handle_return_to_lobby(peer_id: int) -> void:
	var room: HolidayMemoryRoom = _room_of(peer_id)
	if room == null:
		return
	var error := room.return_to_lobby(peer_id)
	if error != "":
		send_error(peer_id, error)
		return
	broadcast_lobby(room)

func _broadcast_state(room: HolidayMemoryRoom, message_type: String, events: Array) -> void:
	var filtered := HolidayMemoryStateFilter.filter_hidden_cards(room.game_state.to_dict())
	var events_data: Array = []
	for e in events:
		events_data.append(e.to_dict())
	broadcast(room.player_order, {"type": message_type, "state": filtered, "events": events_data})

# ---------------------------------------------------------------------------
# The set catalog - asked about and changed from outside of any room
# ---------------------------------------------------------------------------

## The public catalog - set content is no secret, only where a card lies
## during a Partie is. Without the pictures, which would make this one
## message grow with every set; get_content_set fetches one set in full.
func _handle_list_content_sets(peer_id: int) -> void:
	var sets: Array = []
	for set in memory_rooms.get_content_sets():
		var set_data := set.to_dict()
		set_data.erase("images")
		set_data["playable"] = set.is_playable()
		set_data["playable_groups"] = _groups_meta(set)
		sets.append(set_data)
	send(peer_id, {"type": "content_sets", "sets": sets})

func _handle_get_content_set(peer_id: int, data: Dictionary) -> void:
	var set_id: String = str(data.get("id", ""))
	for set in memory_rooms.get_content_sets():
		if set.id == set_id:
			send(peer_id, {"type": "content_set", "set": set.to_dict()})
			return
	send_error(peer_id, "file_not_found")

func _is_admin(peer_id: int, data: Dictionary) -> bool:
	if _admin_token == "":
		send_error(peer_id, "uploads_disabled")
		return false
	if str(data.get("token", "")) != _admin_token:
		send_error(peer_id, "invalid_token")
		return false
	return true

## Adds a set to the public catalog (or replaces the one with the same id)
## - open lobbies can pick it right away.
func _handle_save_content_set(peer_id: int, data: Dictionary) -> void:
	if not _is_admin(peer_id, data):
		return
	var set_data = data.get("set")
	if typeof(set_data) != TYPE_DICTIONARY:
		send_error(peer_id, "invalid_content_set")
		return
	var error := ContentLoader.validate(set_data)
	if error != "":
		send_error(peer_id, error)
		return
	var set := ContentSet.from_dict(set_data)
	if _upload_dir != "":
		error = ContentLoader.save_to_directory(set, _upload_dir)
		if error != "":
			send_error(peer_id, error)
			return
	memory_rooms.upsert_content_set(set)
	send(peer_id, {"type": "content_set_saved", "id": set.id})

func _handle_delete_content_set(peer_id: int, data: Dictionary) -> void:
	if not _is_admin(peer_id, data):
		return
	var set_id: String = str(data.get("id", ""))
	if not memory_rooms.remove_content_set(set_id):
		send_error(peer_id, "file_not_found")
		return
	if _upload_dir != "":
		ContentLoader.delete_from_directory(set_id, _upload_dir)
	send(peer_id, {"type": "content_set_deleted", "id": set_id})
