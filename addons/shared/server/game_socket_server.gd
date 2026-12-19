## The socket half of a game server: accepts raw WebSocket connections
## (TCPServer + WebSocketPeer.accept_stream, not Godot's high-level
## MultiplayerAPI - see networking/protocol.gd), gives every connection a
## peer id, and turns incoming text frames into decoded messages. Knows
## nothing about rooms or games - a subclass decides what a message means
## (see LobbyServer for the lobby layer every game shares).
##
## Not a Node: poll() must be called every frame/tick by whatever embeds
## this, which also lets a test drive it by hand without a running loop.
class_name GameSocketServer
extends RefCounted

var _tcp := TCPServer.new()
var _peers: Dictionary = {}  # peer_id (int) -> WebSocketPeer
var _next_peer_id := 1

## bind_address "*" = all network interfaces, so the server is reachable
## from other devices without a code change; "127.0.0.1" keeps it private
## to this machine (e.g. behind a reverse proxy).
func start(port: int, bind_address: String = "*") -> int:
	return _tcp.listen(port, bind_address)

func stop() -> void:
	_tcp.stop()
	for peer in _peers.values():
		peer.close()
	_peers.clear()

## Accepts new connections, pumps every connection's WebSocket state
## machine, and hands every complete incoming message to _on_message().
func poll() -> void:
	while _tcp.is_connection_available():
		var stream := _tcp.take_connection()
		var ws := WebSocketPeer.new()
		ws.inbound_buffer_size = NetworkProtocol.MAX_MESSAGE_BYTES
		ws.outbound_buffer_size = NetworkProtocol.MAX_MESSAGE_BYTES
		ws.accept_stream(stream)
		_peers[_next_peer_id] = ws
		_next_peer_id += 1

	for peer_id in _peers.keys().duplicate():
		var ws: WebSocketPeer = _peers[peer_id]
		ws.poll()
		var state := ws.get_ready_state()
		if state == WebSocketPeer.STATE_OPEN:
			while ws.get_available_packet_count() > 0:
				# Never trust client input to be well-formed: anything that
				# is not a JSON object decodes to {} and is dropped.
				var data := NetworkProtocol.decode(ws.get_packet().get_string_from_utf8())
				if not data.is_empty():
					_on_message(peer_id, data)
		elif state == WebSocketPeer.STATE_CLOSED:
			_on_peer_disconnected(peer_id)
			_peers.erase(peer_id)

func peer_count() -> int:
	return _peers.size()

## A peer can still be listed while its socket has already left
## STATE_OPEN (it is only cleaned up at the end of its own poll step), so
## the state is checked here rather than relying on the peer id alone.
func send(peer_id: int, message: Dictionary) -> void:
	if not _peers.has(peer_id):
		return
	var ws: WebSocketPeer = _peers[peer_id]
	if ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		ws.send_text(NetworkProtocol.encode(message))

func broadcast(peer_ids: Array, message: Dictionary) -> void:
	for peer_id in peer_ids:
		send(peer_id, message)

## The one shape every refusal has: {"type": "error", "reason": <code>}.
func send_error(peer_id: int, reason: String) -> void:
	send(peer_id, {"type": "error", "reason": reason})

## Override: a decoded message from this peer.
func _on_message(_peer_id: int, _data: Dictionary) -> void:
	pass

## Override: this peer's connection is gone. Called before the peer id is
## forgotten.
func _on_peer_disconnected(_peer_id: int) -> void:
	pass
