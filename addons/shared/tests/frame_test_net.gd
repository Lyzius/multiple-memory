## A game server and its players on 127.0.0.1, driven by hand - every poll
## is the test's own, no frame loop involved - for integration tests of the
## frame and of games. Opens a room for all clients and starts a game in
## it; the rest is up to the test.
##
## Cross-lambda state in tests is always a Dictionary/Array: GDScript
## lambdas capture plain locals by value.
class_name FrameTestNet
extends RefCounted

const MAX_POLLS := 800

var server: GameServer
var port: int
var clients: Array[GameClient] = []
var room_id: String = ""
## Per client: how many game_started/game_updated it got so far.
var starts: Array = []
var updates: Array = []

var _root: Node

func _init(p_server: GameServer, p_port: int, root: Node) -> void:
	server = p_server
	port = p_port
	_root = root

func url() -> String:
	return "ws://127.0.0.1:%d" % port

## Starts the server and connects `count` clients. False on failure.
func open(count: int) -> bool:
	if server.start(port) != OK:
		print("server.start failed on port %d" % port)
		return false
	for i in range(count):
		add_client()
	if not wait_until(func():
		for c in clients:
			if not c.is_connected_to_server():
				return false
		return true
	):
		print("clients failed to connect")
		return false
	return true

func add_client() -> GameClient:
	var client := GameClient.new()
	_root.add_child(client)
	var index := clients.size()
	clients.append(client)
	starts.append(0)
	updates.append(0)
	client.game_started.connect(func(_data: Dictionary): starts[index] += 1)
	client.game_updated.connect(func(_data: Dictionary): updates[index] += 1)
	client.connect_to_server(url())
	return client

func poll() -> void:
	server.poll()
	for c in clients:
		if is_instance_valid(c):
			c._process(0.0)

func wait_until(predicate: Callable, max_polls: int = MAX_POLLS) -> bool:
	for i in range(max_polls):
		poll()
		if predicate.call():
			return true
		OS.delay_msec(5)
	return predicate.call()

## A few polls, for asserting that something does NOT happen.
func settle(polls: int = 20) -> void:
	for i in range(polls):
		poll()
		OS.delay_msec(5)

## The first client creates a room, all others join it. colors: one
## color index per client (optional).
func enter_room(names: Array, colors: Array = []) -> bool:
	var host := clients[0]
	var created := {"room_id": ""}
	host.room_created.connect(func(rid: String, _pid: int): created["room_id"] = rid, CONNECT_ONE_SHOT)
	host.create_room(names[0], colors[0] if colors.size() > 0 else 0)
	if not wait_until(func(): return created["room_id"] != ""):
		print("did not receive room_created")
		return false
	room_id = created["room_id"]
	for i in range(1, clients.size()):
		var client := clients[i]
		client.join_room(room_id, names[i], colors[i] if colors.size() > i else 0)
		if not wait_until(func(): return client.my_player_id != -1):
			print("client %d did not receive room_joined" % i)
			return false
	return true

## The host starts; waits until every client in `players` (indices, all
## by default) got the game.
func start_game(config: Dictionary = {}, players: Array = []) -> bool:
	if not config.is_empty():
		clients[0].configure(config)
	var before: Array = starts.duplicate()
	clients[0].start_game()
	var who: Array = players if not players.is_empty() else range(clients.size())
	if not wait_until(func():
		for i in who:
			if starts[i] == before[i]:
				return false
		return true
	):
		print("not every player received game_started")
		return false
	return true

## The server's room for this test's clients.
func room() -> GameRoom:
	return server.room_manager.rooms.get(room_id)
