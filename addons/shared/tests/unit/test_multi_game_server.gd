## A server with more than one game: rooms by game, one join code space,
## the absent rule of each game. Handlers called directly, no sockets (see
## test_game_server.gd).
extends RefCounted

## A second game for the server, told apart from FrameTestGame by its id.
class OtherGame extends FrameTestGame:
	func _init() -> void:
		super()
		id = "other_game"

func _manager() -> MultiGameRoomManager:
	var manager := MultiGameRoomManager.new()
	manager.add_game(FrameTestGame.new())
	manager.add_game(OtherGame.new())
	return manager

func test_a_room_is_of_the_game_its_creator_named(t) -> void:
	var manager := _manager()
	t.expect_eq(manager.create_room(1, "A", 0, "frame_test").game_id, "frame_test", "first game")
	t.expect_eq(manager.create_room(2, "B", 0, "other_game").game_id, "other_game", "second game")

func test_only_known_games_can_be_created(t) -> void:
	var manager := _manager()
	t.expect_true(manager.has_game("other_game"), "a registered game")
	t.expect_true(not manager.has_game("chess"), "an unknown game")
	t.expect_true(not manager.has_game(""), "no game at all")

func test_a_create_for_an_unknown_game_opens_no_room(t) -> void:
	var server := GameServer.new(_manager())
	server._handle_create_room(1, {"player_name": "A", "game": "chess"})
	t.expect_true(server.room_manager.rooms.is_empty(), "nothing was created")

func test_joining_another_games_code_is_refused(t) -> void:
	var manager := _manager()
	var room := manager.create_room(1, "A", 0, "frame_test")
	t.expect_eq(manager.join_room(room.id, 2, "B", 0, "other_game").get("error"), "wrong_game", "the other game's client")
	t.expect_true(manager.join_room(room.id, 2, "B", 0, "frame_test").has("room"), "this game's client")

func test_each_game_has_its_own_absent_rule(t) -> void:
	var server := GameServer.new(_manager())
	server.afk_by_game = {"other_game": GameServer.Afk.SKIP_TURN}
	var plain := server.room_manager.create_room(1, "A", 0, "frame_test") as GameRoom
	var other := server.room_manager.create_room(2, "B", 0, "other_game") as GameRoom
	t.expect_eq(server._afk_of(plain), GameServer.Afk.NONE, "not listed: the server's own")
	t.expect_eq(server._afk_of(other), GameServer.Afk.SKIP_TURN, "listed")
