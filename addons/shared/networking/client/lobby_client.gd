## A client's connection to a game server, as far as every game needs it:
## connect, create a room or join one by its code, and hear who is in it.
## The client side of LobbyServer's messages.
##
## A game extends this with its own requests (send()) and its own incoming
## message types (_on_game_message()) - typically ending up as the online
## counterpart of whatever drives the game locally.
##
## A Node only so it polls itself every frame. Closing the connection is
## deliberately not tied to leaving the tree: a view switch may re-parent
## this while the connection has to stay up. Call disconnect_from_server()
## where the player is really done with it.
class_name LobbyClient
extends Node

signal connected
signal room_created(room_id: String, player_id: int)
signal room_joined(room_id: String, player_id: int)
## players: [{"id", "name", "color"}] in seating order. data: the whole
## lobby_update message, for whatever a game adds to it (see
## LobbyServer._lobby_extras()). Also what a server sends to call everyone
## back to the waiting room.
signal lobby_updated(players: Array, host_id: int, data: Dictionary)
## The server refused something: {"type": "error", "reason"}.
signal action_rejected(reason: String)
signal disconnected

var my_player_id: int = -1
## Which game this client plays - a server with several needs to know.
var game_id: String = ""

var _client := NetworkClient.new()

func _init() -> void:
	_client.connected.connect(func(): connected.emit())
	_client.message_received.connect(_on_message)
	_client.disconnected.connect(func(): disconnected.emit())

func _process(_delta: float) -> void:
	_client.poll()

func connect_to_server(url: String) -> void:
	_client.connect_to_url(url)

func disconnect_from_server() -> void:
	_client.close()

func is_connected_to_server() -> bool:
	return _client.is_open()

func send(message: Dictionary) -> void:
	_client.send(message)

func create_room(player_name: String, color_index: int = 0) -> void:
	send({"type": "create_room", "player_name": player_name, "color": color_index, "game": game_id})

func join_room(room_id: String, player_name: String, color_index: int = 0) -> void:
	send({"type": "join_room", "room_id": room_id, "player_name": player_name, "color": color_index, "game": game_id})

func _on_message(data: Dictionary) -> void:
	var message_type: String = str(data.get("type", ""))
	match message_type:
		"room_created":
			my_player_id = int(data["player_id"])
			_on_room_entered(data)
			room_created.emit(str(data["room_id"]), my_player_id)
		"room_joined":
			my_player_id = int(data["player_id"])
			_on_room_entered(data)
			room_joined.emit(str(data["room_id"]), my_player_id)
		"lobby_update":
			_on_lobby_update(data)
			lobby_updated.emit(data["players"], int(data["host_id"]), data)
		"error":
			action_rejected.emit(str(data.get("reason", "")))
		_:
			_on_game_message(message_type, data)

## Override: the room_created/room_joined answer, before its signal fires -
## for extra fields a game puts there (e.g. a reconnect token).
func _on_room_entered(_data: Dictionary) -> void:
	pass

## Override: a lobby_update, before lobby_updated fires - e.g. to drop the
## state of a game that is now over.
func _on_lobby_update(_data: Dictionary) -> void:
	pass

## Override: any message type other than the lobby ones above.
func _on_game_message(_message_type: String, _data: Dictionary) -> void:
	pass
