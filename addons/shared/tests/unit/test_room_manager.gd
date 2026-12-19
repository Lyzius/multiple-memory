## RoomManager's registry (via GameRoomManager) in isolation, no sockets.
extends RefCounted

func _manager() -> GameRoomManager:
	return GameRoomManager.new(func(room_id: String, host: int) -> GameRoom:
		return FrameTestRoom.new(room_id, host)
	)

func test_create_room_registers_it_with_a_join_code(t) -> void:
	var manager := _manager()
	var room: GameRoom = manager.create_room(1, "Host")
	t.expect_eq(room.id.length(), RoomManager.ROOM_ID_LENGTH, "generated room id should have the expected length")
	t.expect_true(manager.rooms.has(room.id), "the room should be registered under its own id")
	t.expect_eq(room.player_order, [1] as Array[int], "the host should already be in the room")
	t.expect_true(room is FrameTestRoom, "the room is the game's own kind")

func test_join_room_unknown_id_fails(t) -> void:
	var manager := _manager()
	var result: Dictionary = manager.join_room("ZZZZZ", 2, "P2")
	t.expect_eq(result.get("error"), "room_not_found", "joining a nonexistent room id should fail with room_not_found")

func test_join_room_success_adds_player(t) -> void:
	var manager := _manager()
	var room: GameRoom = manager.create_room(1, "Host")
	var result: Dictionary = manager.join_room(room.id, 2, "P2")
	t.expect_true(not result.has("error"), "joining an open room should succeed")
	t.expect_eq(room.player_order, [1, 2] as Array[int], "the joining player should be added in join order")

func test_join_rejects_duplicate_name_case_insensitive(t) -> void:
	var manager := _manager()
	var room: GameRoom = manager.create_room(1, "Host")
	t.expect_eq(manager.join_room(room.id, 2, "host").get("error"), "name_taken", "names are unique regardless of case")

func test_find_room_for_peer(t) -> void:
	var manager := _manager()
	var room: GameRoom = manager.create_room(1, "Host")
	manager.join_room(room.id, 2, "P2")
	t.expect_eq(manager.find_room_for_peer(2), room, "find_room_for_peer should locate the room a peer joined")
	t.expect_true(manager.find_room_for_peer(999) == null, "find_room_for_peer should return null for an unknown peer")

func test_remove_peer_deletes_empty_room(t) -> void:
	var manager := _manager()
	var room: GameRoom = manager.create_room(1, "Host")
	manager.remove_peer(1)
	t.expect_true(not manager.rooms.has(room.id), "a room with no players left should be removed")

func test_remove_peer_keeps_nonempty_room_and_passes_host_on(t) -> void:
	var manager := _manager()
	var room: GameRoom = manager.create_room(1, "Host")
	manager.join_room(room.id, 2, "P2")
	manager.remove_peer(1)
	t.expect_true(manager.rooms.has(room.id), "a room with remaining players should stay registered")
	t.expect_eq(room.player_order, [2] as Array[int], "the departed peer should be removed from the room")
	t.expect_eq(room.host_peer_id, 2, "the next player becomes host")
