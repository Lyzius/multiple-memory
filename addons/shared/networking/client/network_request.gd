## One question to a game server, one answer - over a short-lived
## connection of its own, for everything a client wants to know or change
## outside of a lobby (what content a server offers, uploading some, ...).
class_name NetworkRequest
extends RefCounted

const TIMEOUT_SECONDS := 5.0

## Sends `message` and returns the server's first answer. {} if there is
## no server to ask (empty url) or it did not answer in time. `tree` only
## serves to wait frame by frame.
static func send(tree: SceneTree, server_url: String, message: Dictionary) -> Dictionary:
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
	var deadline: float = Time.get_ticks_msec() + TIMEOUT_SECONDS * 1000.0
	while reply.is_empty() and Time.get_ticks_msec() < deadline:
		client.poll()
		await tree.process_frame
	client.close()
	return reply
