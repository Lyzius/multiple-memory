## Server-side tests without sockets - RoomManager is plain RefCounted,
## no GameServer/WebSocket involved.
extends RefCounted

func _manager() -> RoomManager:
	return RoomManager.new([TestHelpers.animal_set_pairs()])

func test_create_room_generates_a_valid_join_code(t) -> void:
	var manager := _manager()
	var room := manager.create_room(1, "Alice", "Rot")
	t.expect_eq(room.id.length(), RoomManager.ROOM_ID_LENGTH, "a join code must have the fixed length")
	for c in room.id:
		t.expect_true(RoomManager.ROOM_ID_CHARS.contains(c), "every character must come from the allowed alphabet")

func test_create_room_adds_the_host_as_first_player(t) -> void:
	var manager := _manager()
	var room := manager.create_room(1, "Alice", "Rot")
	t.expect_eq(room.player_order, [1], "the host must be the room's first player")
	t.expect_eq(room.host_peer_id, 1, "the creator must be the host")

func test_join_room_adds_a_player(t) -> void:
	var manager := _manager()
	var room := manager.create_room(1, "Alice", "Rot")
	var result := manager.join_room(room.id, 2, "Bob", "Blau")
	t.expect_true(result.has("room"), "joining an existing room must succeed")
	t.expect_eq(room.player_order, [1, 2], "the joining player must be added")

func test_join_room_rejects_unknown_room(t) -> void:
	var manager := _manager()
	var result := manager.join_room("ZZZZZ", 2, "Bob", "Blau")
	t.expect_eq(result.get("error"), "room_not_found", "joining a non-existent room must fail")

func test_join_room_rejects_when_full(t) -> void:
	var manager := _manager()
	var room := manager.create_room(1, "Alice", "Rot")
	for i in range(2, Rules.MAX_PLAYERS + 1):
		manager.join_room(room.id, i, "Player%d" % i, "Blau")
	var result := manager.join_room(room.id, 999, "OneTooMany", "Lila")
	t.expect_eq(result.get("error"), "room_full", "joining a full room must fail")

func test_find_room_for_peer(t) -> void:
	var manager := _manager()
	var room := manager.create_room(1, "Alice", "Rot")
	manager.join_room(room.id, 2, "Bob", "Blau")
	t.expect_eq(manager.find_room_for_peer(2), room, "a joined peer must be found in their room")
	t.expect_eq(manager.find_room_for_peer(999), null, "an unknown peer must not resolve to any room")

func test_remove_peer_deletes_an_empty_room(t) -> void:
	var manager := _manager()
	var room := manager.create_room(1, "Alice", "Rot")
	manager.remove_peer(1)
	t.expect_true(not manager.rooms.has(room.id), "a room with no players left must be removed")

func test_remove_peer_promotes_a_new_host(t) -> void:
	var manager := _manager()
	var room := manager.create_room(1, "Alice", "Rot")
	manager.join_room(room.id, 2, "Bob", "Blau")
	manager.remove_peer(1)
	t.expect_eq(room.host_peer_id, 2, "removing the host must promote the next player")
