## Plain JSON encode/decode for the client<->server wire format. Pure data
## transform, no socket/Node dependency - every consuming game's own
## server-side state-filtering (hiding information a given player must not
## see) stays in that game's own project, since what counts as "secret"
## differs per game. Messages are JSON-encoded text frames over
## WebSocketPeer, not Godot's high-level RPC/MultiplayerAPI.
class_name NetworkProtocol
extends RefCounted

const PROTOCOL_VERSION := 1

## Upper bound for one encoded message. Godot's WebSocketPeer keeps a
## fixed-size buffer per direction per connection (default 64 KiB) and
## drops anything larger - both ends size theirs with this so the odd big
## message (a game sending its picture set once at game start) fits.
## Deliberately not generous: a server pays this twice per connection -
## sized for a memory set of ~70 photos (1.5 MiB of pictures) plus the
## rest of its message.
const MAX_MESSAGE_BYTES := 3 * 1024 * 1024

static func encode(message: Dictionary) -> String:
	return JSON.stringify(message)

## Returns {} for anything that isn't valid JSON encoding a Dictionary -
## never trust client input to be well-formed.
static func decode(text: String) -> Dictionary:
	var result = JSON.parse_string(text)
	if typeof(result) != TYPE_DICTIONARY:
		return {}
	return result
