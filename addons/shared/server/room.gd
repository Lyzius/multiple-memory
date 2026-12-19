## Base server-side lifecycle for a single room: a short join code, a
## host, and the connected player list (name + accent color index). No
## socket/Node dependency - the game server owns the actual connections
## and only calls into this. Game-specific behavior (reconnect/AFK
## tracking, consensus voting, pre-game content configuration, an
## authoritative GameState/GameMatch, ...) belongs in a subclass that
## extends this - see games/<spiel>/server/ for the concrete per-game Room.
##
## player_colors values are always an int index into
## GameColors.PLAYER_COLORS (design/colors.gd) - the one, game-neutral
## representation every game in this family uses. Purely cosmetic
## (display only), never touches actual game rules.
class_name Room
extends RefCounted

var id: String
## Which game this room plays, where a server runs more than one (see
## MultiGameRoomManager); what the client said otherwise.
var game_id: String = ""
var host_peer_id: int
var player_order: Array[int] = []
var player_names: Dictionary = {}   # peer_id -> String
var player_colors: Dictionary = {}  # peer_id -> int (GameColors.PLAYER_COLORS index)
var started: bool = false
var max_players: int

func _init(p_id: String, p_host_peer_id: int, p_max_players: int) -> void:
	id = p_id
	host_peer_id = p_host_peer_id
	max_players = p_max_players

## Returns "" on success, otherwise a machine-readable reason code.
## Case-insensitive name uniqueness: "Bob" and "bob" in the same room
## would be confusing to tell apart in a player list that shows names,
## not ids.
func add_player(peer_id: int, display_name: String, color_index: int = 0) -> String:
	if started:
		return "room_already_started"
	if player_order.has(peer_id):
		return "already_in_room"
	if player_order.size() >= max_players:
		return "room_full"
	for existing_name in player_names.values():
		if existing_name.to_lower() == display_name.to_lower():
			return "name_taken"
	player_order.append(peer_id)
	player_names[peer_id] = display_name
	player_colors[peer_id] = color_index
	return ""

## Subclasses that track extra per-player state (AFK flags, votes, ...)
## should override this, call super(peer_id) first, then clear their own
## dictionaries for peer_id too.
func remove_player(peer_id: int) -> void:
	player_order.erase(peer_id)
	player_names.erase(peer_id)
	player_colors.erase(peer_id)
	if peer_id == host_peer_id and not player_order.is_empty():
		host_peer_id = player_order[0]

func is_empty() -> bool:
	return player_order.is_empty()
