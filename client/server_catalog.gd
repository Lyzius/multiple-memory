## Asks the game server about its content sets without being in a lobby -
## one request, one answer, over a short-lived connection of its own. Used
## where sets are needed outside of online play: the local setup offers
## the server's sets, the set editor changes them.
class_name ServerCatalog
extends RefCounted

const REQUEST_TIMEOUT_SECONDS := 5.0

## Sends `message` and returns the server's first answer. {} if there is
## no server to ask (empty url) or it did not answer in time. `tree` only
## serves to wait frame by frame.
static func request(tree: SceneTree, server_url: String, message: Dictionary) -> Dictionary:
	var reply: Dictionary = {}
	if server_url == "" or tree == null:
		return reply
	var client := NetworkClient.new()
	client.connected.connect(func(): client.send(message))
	client.message_received.connect(func(data: Dictionary):
		if reply.is_empty():
			reply.merge(data)
	)
	client.connect_to_url(server_url)
	var deadline: float = Time.get_ticks_msec() + REQUEST_TIMEOUT_SECONDS * 1000.0
	while reply.is_empty() and Time.get_ticks_msec() < deadline:
		client.poll()
		await tree.process_frame
	client.close()
	return reply

## The server's sets as [{"id": String, "name": String}], or [] if it
## can't be reached. Names only - get_set() fetches one in full.
static func list_sets(tree: SceneTree, server_url: String) -> Array:
	var reply: Dictionary = await request(tree, server_url, {"type": "list_content_sets"})
	var sets: Array = []
	if reply.get("type") == "content_sets":
		for set_data in reply["sets"]:
			sets.append({"id": str(set_data.get("id", "")), "name": str(set_data.get("name", ""))})
	return sets

## One of the server's sets in full, pictures included; null if it can't
## be fetched or is not a valid set.
static func get_set(tree: SceneTree, server_url: String, set_id: String) -> ContentSet:
	var reply: Dictionary = await request(tree, server_url, {"type": "get_content_set", "id": set_id})
	if reply.get("type") != "content_set" or typeof(reply.get("set")) != TYPE_DICTIONARY:
		return null
	if ContentLoader.validate(reply["set"]) != "":
		return null
	return ContentSet.from_dict(reply["set"])
