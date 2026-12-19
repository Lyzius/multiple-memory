## What a server offers around Multiple Memory besides playing: its catalog
## of memory sets, asked about and changed from outside of any room (the
## local setup lists the sets, the set editor uploads and deletes them).
## Whichever GameServer runs the game hands it the messages it doesn't know
## (see GameServer._on_extra_message()).
class_name MemoryCatalogService
extends RefCounted

var catalog: ContentCatalog

var _server: GameServer
## Shared secret for changing the public catalog (save_content_set/
## delete_content_set). Empty = nobody can.
var _admin_token: String
## Where this server's sets live, so they survive a restart; "" = nowhere.
var _upload_dir: String

func _init(p_catalog: ContentCatalog, admin_token: String = "", upload_dir: String = "") -> void:
	catalog = p_catalog
	_admin_token = admin_token
	_upload_dir = upload_dir
	if upload_dir != "":
		for set in ContentLoader.load_all(upload_dir):
			catalog.upsert(set)

## Set once the server exists - it is built with the catalog in its rooms.
func attach(server: GameServer) -> void:
	_server = server

## Returns false if this message is none of the catalog's.
func handle(peer_id: int, message_type: String, data: Dictionary) -> bool:
	match message_type:
		"list_content_sets":
			_handle_list_content_sets(peer_id)
		"get_content_set":
			_handle_get_content_set(peer_id, data)
		"save_content_set":
			_handle_save_content_set(peer_id, data)
		"delete_content_set":
			_handle_delete_content_set(peer_id, data)
		_:
			return false
	return true

## The public catalog - set content is no secret, only where a card lies
## during a Partie is. Without the pictures, which would make this one
## message grow with every set; get_content_set fetches one set in full.
func _handle_list_content_sets(peer_id: int) -> void:
	var sets: Array = []
	for set in catalog.get_sets():
		var set_data := set.to_dict()
		set_data.erase("images")
		set_data["playable"] = set.is_playable()
		set_data["playable_groups"] = MultipleMemoryRoom.groups_meta(set)
		sets.append(set_data)
	_server.send(peer_id, {"type": "content_sets", "sets": sets})

func _handle_get_content_set(peer_id: int, data: Dictionary) -> void:
	var set := catalog.find(str(data.get("id", "")))
	if set == null:
		_server.send_error(peer_id, "file_not_found")
		return
	_server.send(peer_id, {"type": "content_set", "set": set.to_dict()})

func _is_admin(peer_id: int, data: Dictionary) -> bool:
	if _admin_token == "":
		_server.send_error(peer_id, "uploads_disabled")
		return false
	if str(data.get("token", "")) != _admin_token:
		_server.send_error(peer_id, "invalid_token")
		return false
	return true

## Adds a set to the public catalog (or replaces the one with the same id)
## - open waiting rooms can pick it right away.
func _handle_save_content_set(peer_id: int, data: Dictionary) -> void:
	if not _is_admin(peer_id, data):
		return
	var set_data = data.get("set")
	if typeof(set_data) != TYPE_DICTIONARY:
		_server.send_error(peer_id, "invalid_content_set")
		return
	var error := ContentLoader.validate(set_data)
	if error != "":
		_server.send_error(peer_id, error)
		return
	var set := ContentSet.from_dict(set_data)
	if _upload_dir != "":
		error = ContentLoader.save_to_directory(set, _upload_dir)
		if error != "":
			_server.send_error(peer_id, error)
			return
	catalog.upsert(set)
	_server.send(peer_id, {"type": "content_set_saved", "id": set.id})

func _handle_delete_content_set(peer_id: int, data: Dictionary) -> void:
	if not _is_admin(peer_id, data):
		return
	var set_id: String = str(data.get("id", ""))
	if not catalog.remove(set_id):
		_server.send_error(peer_id, "file_not_found")
		return
	if _upload_dir != "":
		ContentLoader.delete_from_directory(set_id, _upload_dir)
	_server.send(peer_id, {"type": "content_set_deleted", "id": set_id})
