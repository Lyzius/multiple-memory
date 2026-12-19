## Thin WebSocketPeer wrapper for the client side of the protocol. Owns no
## game logic - NetworkGameController (the "Local Client -> Game Core"
## equivalent for the online mode, see ARCHITECTURE.md) is what
## interprets received messages.
##
## poll() must be called every frame/tick by whoever owns this - a Node
## wrapping it calls this from _process(delta); a headless test can call
## it manually in a loop.
class_name NetworkClient
extends RefCounted

signal connected
signal disconnected
signal message_received(data: Dictionary)

var _socket := WebSocketPeer.new()
var _was_open := false

func connect_to_url(url: String) -> Error:
	_was_open = false
	_socket.inbound_buffer_size = NetworkProtocol.MAX_MESSAGE_BYTES
	_socket.outbound_buffer_size = NetworkProtocol.MAX_MESSAGE_BYTES
	return _socket.connect_to_url(url)

func close() -> void:
	_socket.close()

func is_open() -> bool:
	return _socket.get_ready_state() == WebSocketPeer.STATE_OPEN

func send(message: Dictionary) -> void:
	_socket.send_text(NetworkProtocol.encode(message))

func poll() -> void:
	_socket.poll()
	var state: WebSocketPeer.State = _socket.get_ready_state()

	if state == WebSocketPeer.STATE_OPEN:
		if not _was_open:
			_was_open = true
			connected.emit()
		while _socket.get_available_packet_count() > 0:
			var packet: PackedByteArray = _socket.get_packet()
			var data: Dictionary = NetworkProtocol.decode(packet.get_string_from_utf8())
			if not data.is_empty():
				message_received.emit(data)
	elif state == WebSocketPeer.STATE_CLOSED and _was_open:
		_was_open = false
		disconnected.emit()
