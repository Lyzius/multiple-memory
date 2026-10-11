## The only place in this project with real socket code. Low-level
## TCPServer + WebSocketPeer per connection (no Godot high-level RPC),
## same approach Color Party proved out. Dispatches raw {"type": ...}
## messages to HolidayMemoryRoom/HolidayMemoryRoomManager, which know nothing about sockets.
class_name GameServer
extends RefCounted

var room_manager: HolidayMemoryRoomManager

## Shared secret for changing the public set catalog (save_content_set/
## delete_content_set). Empty = nobody can.
var _admin_token: String
## Where uploaded sets are kept so they survive a restart; "" = nowhere.
var _upload_dir: String
## Sets that came with the project - never replaced or deleted remotely.
var _bundled_ids: Dictionary = {}

var _tcp := TCPServer.new()
var _peers: Dictionary = {}  # peer_id -> WebSocketPeer
var _next_peer_id := 1

## bundled_sets: the sets shipped with the project. Sets uploaded earlier
## are loaded from upload_dir on top of them.
func _init(bundled_sets: Array[ContentSet], admin_token: String = "", upload_dir: String = "") -> void:
	_admin_token = admin_token
	_upload_dir = upload_dir
	room_manager = HolidayMemoryRoomManager.new(bundled_sets)
	for set in bundled_sets:
		_bundled_ids[set.id] = true
	if upload_dir != "":
		for set in ContentLoader.load_all(upload_dir):
			if not _bundled_ids.has(set.id):
				room_manager.upsert_content_set(set)

func start(port: int, bind_address: String = "*") -> int:
	return _tcp.listen(port, bind_address)

func stop() -> void:
	_tcp.stop()
	for peer in _peers.values():
		peer.close()
	_peers.clear()

## Call once per server tick. Accepts new connections, pumps every peer's
## WebSocket state machine, and dispatches any complete incoming packets.
func poll() -> void:
	while _tcp.is_connection_available():
		var stream := _tcp.take_connection()
		var ws := WebSocketPeer.new()
		ws.inbound_buffer_size = NetworkProtocol.MAX_MESSAGE_BYTES
		ws.outbound_buffer_size = NetworkProtocol.MAX_MESSAGE_BYTES
		ws.accept_stream(stream)
		var peer_id := _next_peer_id
		_next_peer_id += 1
		_peers[peer_id] = ws

	for peer_id in _peers.keys().duplicate():
		var ws: WebSocketPeer = _peers[peer_id]
		ws.poll()
		var state := ws.get_ready_state()
		if state == WebSocketPeer.STATE_OPEN:
			while ws.get_available_packet_count() > 0:
				_handle_message(peer_id, ws.get_packet().get_string_from_utf8())
		elif state == WebSocketPeer.STATE_CLOSED:
			_handle_disconnect(peer_id)
			_peers.erase(peer_id)

func peer_count() -> int:
	return _peers.size()

func _send(peer_id: int, message: Dictionary) -> void:
	if not _peers.has(peer_id):
		return
	var ws: WebSocketPeer = _peers[peer_id]
	if ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		ws.send_text(NetworkProtocol.encode(message))

func _broadcast_room(room: HolidayMemoryRoom, message: Dictionary) -> void:
	for pid in room.player_order:
		_send(pid, message)

func _handle_message(peer_id: int, raw: String) -> void:
	var data := NetworkProtocol.decode(raw)
	if data.is_empty():
		return
	match data.get("type"):
		"create_room":
			_handle_create_room(peer_id, data)
		"join_room":
			_handle_join_room(peer_id, data)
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
		"list_content_sets":
			_handle_list_content_sets(peer_id)
		"get_content_set":
			_handle_get_content_set(peer_id, data)
		"save_content_set":
			_handle_save_content_set(peer_id, data)
		"delete_content_set":
			_handle_delete_content_set(peer_id, data)
		_:
			_send(peer_id, {"type": "error", "reason": "unknown_message_type"})

func _handle_create_room(peer_id: int, data: Dictionary) -> void:
	var name: String = str(data.get("player_name", "")).strip_edges()
	if name == "":
		_send(peer_id, {"type": "error", "reason": "invalid_player_name"})
		return
	var color_index: int = int(data.get("color", 0))
	var room: HolidayMemoryRoom = room_manager.create_room(peer_id, name, color_index)
	_send(peer_id, {"type": "room_created", "room_id": room.id, "player_id": peer_id, "protocol_version": NetworkProtocol.PROTOCOL_VERSION})
	_broadcast_lobby(room)

func _handle_join_room(peer_id: int, data: Dictionary) -> void:
	var room_id: String = str(data.get("room_id", "")).strip_edges().to_upper()
	var name: String = str(data.get("player_name", "")).strip_edges()
	if name == "":
		_send(peer_id, {"type": "error", "reason": "invalid_player_name"})
		return
	var color_index: int = int(data.get("color", 0))
	var result := room_manager.join_room(room_id, peer_id, name, color_index)
	if result.has("error"):
		_send(peer_id, {"type": "error", "reason": result["error"]})
		return
	var room: HolidayMemoryRoom = result["room"]
	_send(peer_id, {"type": "room_joined", "room_id": room.id, "player_id": peer_id, "protocol_version": NetworkProtocol.PROTOCOL_VERSION})
	_broadcast_lobby(room)

func _handle_configure_game(peer_id: int, data: Dictionary) -> void:
	var room: HolidayMemoryRoom = room_manager.find_room_for_peer(peer_id)
	if room == null:
		_send(peer_id, {"type": "error", "reason": "room_not_found"})
		return
	# A host may bring a set of their own instead of picking a public one;
	# it then exists for this room only (see HolidayMemoryRoom.configure()).
	var custom_set: ContentSet = null
	var custom_data = data.get("content_set")
	if typeof(custom_data) == TYPE_DICTIONARY:
		var set_error := ContentLoader.validate(custom_data)
		if set_error != "":
			_send(peer_id, {"type": "error", "reason": set_error})
			return
		custom_set = ContentSet.from_dict(custom_data)
	var error := room.configure(peer_id, str(data.get("content_set_id", "")), data.get("active_role_ids", []), data.get("group_selection", {}), custom_set)
	if error != "":
		_send(peer_id, {"type": "error", "reason": error})
		return
	_broadcast_lobby(room)

func _handle_start_game(peer_id: int) -> void:
	var room: HolidayMemoryRoom = room_manager.find_room_for_peer(peer_id)
	if room == null:
		_send(peer_id, {"type": "error", "reason": "room_not_found"})
		return
	var result := room.start(peer_id, randi())
	if result.has("error"):
		_send(peer_id, {"type": "error", "reason": result["error"]})
		return
	# The set's pictures go out once, ahead of the first state - cards then
	# only ever refer to them by id. Which pictures a set has is no secret;
	# where they lie is (see HolidayMemoryStateFilter).
	_broadcast_room(room, {"type": "game_assets", "images": room.active_set().images})
	_broadcast_state(room, "game_started", result["events"])

func _handle_action(peer_id: int, data: Dictionary) -> void:
	var room: HolidayMemoryRoom = room_manager.find_room_for_peer(peer_id)
	if room == null:
		_send(peer_id, {"type": "error", "reason": "room_not_found"})
		return
	var position = data.get("position")
	if typeof(position) != TYPE_INT and typeof(position) != TYPE_FLOAT:
		_send(peer_id, {"type": "error", "reason": "invalid_position"})
		return
	var result := room.try_flip_card(peer_id, int(position))
	if result.has("error"):
		_send(peer_id, {"type": "error", "reason": result["error"]})
		return
	_broadcast_state(room, "state_update", result["events"])

func _handle_play_again(peer_id: int) -> void:
	var room: HolidayMemoryRoom = room_manager.find_room_for_peer(peer_id)
	if room == null:
		_send(peer_id, {"type": "error", "reason": "room_not_found"})
		return
	var error := room.vote_play_again(peer_id)
	if error != "":
		_send(peer_id, {"type": "error", "reason": error})
		return
	# Every vote is broadcast so each end dialog can show the "(n/N)" counter.
	_broadcast_room(room, {"type": "advance_update", "count": room.play_again_count(), "total": room.player_order.size()})
	if not room.all_voted_play_again():
		return
	var result := room.play_again(randi())
	if result.has("error"):
		_broadcast_room(room, {"type": "error", "reason": result["error"]})
		return
	_broadcast_state(room, "game_started", result["events"])

func _handle_return_to_lobby(peer_id: int) -> void:
	var room: HolidayMemoryRoom = room_manager.find_room_for_peer(peer_id)
	if room == null:
		_send(peer_id, {"type": "error", "reason": "room_not_found"})
		return
	var error := room.return_to_lobby(peer_id)
	if error != "":
		_send(peer_id, {"type": "error", "reason": error})
		return
	_broadcast_lobby(room)

## The public catalog - set content is no secret, only where a card lies
## during a Partie is. Without the pictures, which would make this one
## message grow with every set; get_content_set fetches one set in full.
## "editable" marks what save/delete accept.
func _handle_list_content_sets(peer_id: int) -> void:
	var sets: Array = []
	for set in room_manager.get_content_sets():
		var set_data := set.to_dict()
		set_data.erase("images")
		set_data["editable"] = not _bundled_ids.has(set.id)
		sets.append(set_data)
	_send(peer_id, {"type": "content_sets", "sets": sets})

func _handle_get_content_set(peer_id: int, data: Dictionary) -> void:
	var set_id: String = str(data.get("id", ""))
	for set in room_manager.get_content_sets():
		if set.id == set_id:
			_send(peer_id, {"type": "content_set", "set": set.to_dict()})
			return
	_send(peer_id, {"type": "error", "reason": "file_not_found"})

func _is_admin(peer_id: int, data: Dictionary) -> bool:
	if _admin_token == "":
		_send(peer_id, {"type": "error", "reason": "uploads_disabled"})
		return false
	if str(data.get("token", "")) != _admin_token:
		_send(peer_id, {"type": "error", "reason": "invalid_token"})
		return false
	return true

## Adds a set to the public catalog (or replaces the uploaded set with the
## same id) - open lobbies can pick it right away.
func _handle_save_content_set(peer_id: int, data: Dictionary) -> void:
	if not _is_admin(peer_id, data):
		return
	var set_data = data.get("set")
	if typeof(set_data) != TYPE_DICTIONARY:
		_send(peer_id, {"type": "error", "reason": "invalid_content_set"})
		return
	var error := ContentLoader.validate(set_data)
	if error == "" and _bundled_ids.has(set_data["id"]):
		error = "set_id_reserved"
	if error != "":
		_send(peer_id, {"type": "error", "reason": error})
		return
	var set := ContentSet.from_dict(set_data)
	if _upload_dir != "":
		error = ContentLoader.save_to_directory(set, _upload_dir)
		if error != "":
			_send(peer_id, {"type": "error", "reason": error})
			return
	room_manager.upsert_content_set(set)
	_send(peer_id, {"type": "content_set_saved", "id": set.id})

func _handle_delete_content_set(peer_id: int, data: Dictionary) -> void:
	if not _is_admin(peer_id, data):
		return
	var set_id: String = str(data.get("id", ""))
	if _bundled_ids.has(set_id) or not room_manager.remove_content_set(set_id):
		_send(peer_id, {"type": "error", "reason": "file_not_found"})
		return
	if _upload_dir != "":
		ContentLoader.delete_from_directory(set_id, _upload_dir)
	_send(peer_id, {"type": "content_set_deleted", "id": set_id})

func _handle_disconnect(peer_id: int) -> void:
	var room: HolidayMemoryRoom = room_manager.find_room_for_peer(peer_id)
	if room == null:
		return
	room_manager.remove_peer(peer_id)
	if room.is_empty():
		return
	# No reconnect in this MVP: a Partie that lost a player can't be
	# finished, so everyone left goes back to the waiting room together.
	if room.started:
		room.abort_game()
	_broadcast_lobby(room)

func _broadcast_lobby(room: HolidayMemoryRoom) -> void:
	var players: Array = []
	for pid in room.player_order:
		players.append({"id": pid, "name": room.player_names[pid], "color": room.player_colors[pid]})
	var sets_meta: Array = []
	for s in room_manager.get_content_sets():
		var roles_meta: Array = []
		for r in s.roles:
			roles_meta.append({"id": r.id, "content_type": r.content_type, "label": r.label})
		sets_meta.append({"id": s.id, "name": s.name, "group_count": s.groups.size(), "roles": roles_meta})
	_broadcast_room(room, {
		"type": "lobby_update",
		"host_id": room.host_peer_id,
		"players": players,
		"available_sets": sets_meta,
		"config": room.lobby_config(),
	})

func _broadcast_state(room: HolidayMemoryRoom, message_type: String, events: Array) -> void:
	var filtered := HolidayMemoryStateFilter.filter_hidden_cards(room.game_state.to_dict())
	var events_data: Array = []
	for e in events:
		events_data.append(e.to_dict())
	_broadcast_room(room, {"type": message_type, "state": filtered, "events": events_data})
