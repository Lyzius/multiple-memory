## The only place in this project with real socket code. Low-level
## TCPServer + WebSocketPeer per connection (no Godot high-level RPC),
## same approach Color Party proved out. Dispatches raw {"type": ...}
## messages to HolidayMemoryRoom/HolidayMemoryRoomManager, which know nothing about sockets.
class_name GameServer
extends RefCounted

var room_manager: HolidayMemoryRoomManager

var _tcp := TCPServer.new()
var _peers: Dictionary = {}  # peer_id -> WebSocketPeer
var _next_peer_id := 1

func _init(content_sets: Array[ContentSet]) -> void:
	room_manager = HolidayMemoryRoomManager.new(content_sets)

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
		_:
			_send(peer_id, {"type": "error", "reason": "unknown_message_type"})

func _handle_create_room(peer_id: int, data: Dictionary) -> void:
	var name: String = str(data.get("player_name", "")).strip_edges()
	if name == "":
		_send(peer_id, {"type": "error", "reason": "invalid_player_name"})
		return
	var color_index: int = int(data.get("color", 0))
	var room := room_manager.create_room(peer_id, name, color_index)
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
	var room := room_manager.find_room_for_peer(peer_id)
	if room == null:
		_send(peer_id, {"type": "error", "reason": "room_not_found"})
		return
	var error := room.configure(peer_id, str(data.get("content_set_id", "")), data.get("active_role_ids", []), data.get("group_selection", {}))
	if error != "":
		_send(peer_id, {"type": "error", "reason": error})
		return
	_broadcast_lobby(room)

func _handle_start_game(peer_id: int) -> void:
	var room := room_manager.find_room_for_peer(peer_id)
	if room == null:
		_send(peer_id, {"type": "error", "reason": "room_not_found"})
		return
	var result := room.start(peer_id, randi())
	if result.has("error"):
		_send(peer_id, {"type": "error", "reason": result["error"]})
		return
	_broadcast_state(room, "game_started", result["events"])

func _handle_action(peer_id: int, data: Dictionary) -> void:
	var room := room_manager.find_room_for_peer(peer_id)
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
	var room := room_manager.find_room_for_peer(peer_id)
	if room == null:
		_send(peer_id, {"type": "error", "reason": "room_not_found"})
		return
	var result := room.play_again(peer_id, randi())
	if result.has("error"):
		_send(peer_id, {"type": "error", "reason": result["error"]})
		return
	_broadcast_state(room, "game_started", result["events"])

func _handle_return_to_lobby(peer_id: int) -> void:
	var room := room_manager.find_room_for_peer(peer_id)
	if room == null:
		_send(peer_id, {"type": "error", "reason": "room_not_found"})
		return
	var error := room.return_to_lobby(peer_id)
	if error != "":
		_send(peer_id, {"type": "error", "reason": error})
		return
	_broadcast_lobby(room)

func _handle_disconnect(peer_id: int) -> void:
	var room := room_manager.find_room_for_peer(peer_id)
	room_manager.remove_peer(peer_id)
	if room != null and not room.is_empty():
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
