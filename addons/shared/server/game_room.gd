## One room's game, as far as it runs the same for every game: who plays,
## whether a game is running or its result is up, the votes on what comes
## next ("Noch ein Spiel"/"Nächste Runde") and on ending a game early
## ("Beenden"), who has lost their connection mid-game. GameServer drives
## this from the network, LocalSession on a single device - the same calls
## either way, so local and online play can't drift apart.
##
## What the game itself does is left to a subclass (see games/<spiel>/
## server/), through the hooks at the bottom: start a game, apply a move,
## say whether it is over, what a player may see of it, ...
##
## Lifecycle:
##   LOBBY     waiting room. The host configures and starts; everyone in
##             the room plays.
##   PLAYING   a game runs. Only its participants are in it - whoever
##             joined or went back to the waiting room since waits there.
##   FINISHED  its result is up. Each participant votes on what comes next
##             or goes back to the waiting room on their own; the next
##             game is played by those still at the result.
class_name GameRoom
extends Room

enum Phase { LOBBY, PLAYING, FINISHED }

var phase: Phase = Phase.LOBBY
var min_players: int
## Who plays the running game, or played the one whose result is up.
## Smaller whenever one of them goes back to the waiting room from the
## result.
var participants: Array[int] = []
## peer_id -> true: voted for what comes after the result.
var advance_votes: Dictionary = {}
## peer_id -> true: voted to end the running game.
var end_votes: Dictionary = {}
## peer_id -> true while that participant's connection is down. Their seat
## is kept for a reconnect (see GameServer); until then, the server deals
## with their turns (see GameServer.afk_mode).
var disconnected_peers: Dictionary = {}
## peer_id -> true once the server has had to act for them in this game -
## from then on they only get the shorter grace period.
var afk_players: Dictionary = {}

func _init(p_id: String, p_host_peer_id: int, p_min_players: int, p_max_players: int) -> void:
	super(p_id, p_host_peer_id, p_max_players)
	min_players = p_min_players

## Whether this player is in the running game or at its result - as
## opposed to the waiting room.
func is_in_game(peer_id: int) -> bool:
	return phase != Phase.LOBBY and participants.has(peer_id)

## Whether a game is under way that a dropped player should be able to
## come back to: one that is running, or a match between two of its
## rounds. A final result is not - whoever drops there has left.
func match_running() -> bool:
	return phase == Phase.PLAYING or (phase == Phase.FINISHED and _has_next_round())

## The participants that can vote - everyone but those whose connection is
## down, who would otherwise hold everybody else up.
func voters() -> Array[int]:
	var result: Array[int] = []
	for pid in participants:
		if not disconnected_peers.has(pid):
			result.append(pid)
	return result

# ---------------------------------------------------------------------------
# Waiting room
# ---------------------------------------------------------------------------

## Host only, never while a game runs. Returns "" or a reason code.
func configure(peer_id: int, config: Dictionary) -> String:
	if peer_id != host_peer_id:
		return "not_host"
	if phase == Phase.PLAYING:
		return "game_already_started"
	return _configure(config)

## What the waiting room shows besides the players (see LobbyServer.
## _lobby_extras()): the game's own settings, and whether a game is
## running right now - nobody can start another one until it is over.
func lobby_info() -> Dictionary:
	var info := _lobby_info()
	info["game_running"] = phase == Phase.PLAYING
	return info

## Host only, from the waiting room: everyone in the room plays, also
## whoever is still looking at the last result. Returns the game's
## {"events": Array} or {"error": String}.
func start(peer_id: int, seed: int) -> Dictionary:
	if peer_id != host_peer_id:
		return {"error": "not_host"}
	if phase == Phase.PLAYING:
		return {"error": "game_already_started"}
	if player_order.size() < min_players:
		return {"error": "not_enough_players"}
	var players: Array[int] = player_order.duplicate()
	return _begin(players, _start_game(players, seed), true)

# ---------------------------------------------------------------------------
# During a game
# ---------------------------------------------------------------------------

## A participant's move. Returns {"events": Array} or {"error": String} -
## the game validates it, nobody's client is trusted with that.
func apply_action(peer_id: int, action: Dictionary) -> Dictionary:
	if phase != Phase.PLAYING:
		return {"error": "game_not_playing"}
	if not participants.has(peer_id):
		return {"error": "not_in_game"}
	var result := _apply_action(peer_id, action)
	if not result.has("error"):
		_check_finished()
	return result

## Whose turn the server would have to take if their connection is down;
## -1 if nobody's in particular.
func current_player_id() -> int:
	if phase != Phase.PLAYING:
		return -1
	return _current_player_id()

## The server acting for a player who is away: a move of the game's
## choosing (auto_play true) or simply passing their turn on.
func act_for_absent(peer_id: int, auto_play: bool) -> Dictionary:
	if phase != Phase.PLAYING:
		return {"error": "game_not_playing"}
	var result := _auto_play(peer_id) if auto_play else _skip_turn(peer_id)
	if not result.has("error"):
		afk_players[peer_id] = true
		_check_finished()
	return result

func mark_disconnected(peer_id: int) -> void:
	disconnected_peers[peer_id] = true
	advance_votes.erase(peer_id)
	end_votes.erase(peer_id)

## A reconnect is a clean slate: the full grace period again.
func mark_reconnected(peer_id: int) -> void:
	disconnected_peers.erase(peer_id)
	afk_players.erase(peer_id)

## "Beenden": one vote. Once every voter agreed, the caller calls
## end_game(). Returns "" or a reason code.
func vote_end(peer_id: int) -> String:
	if phase != Phase.PLAYING:
		return "game_not_playing"
	if not participants.has(peer_id):
		return "not_in_game"
	end_votes[peer_id] = true
	return ""

func end_vote_count() -> int:
	return end_votes.size()

func all_voted_end() -> bool:
	return _all_voted(end_votes)

## Drops the running game (or the result that is up); everyone who was in
## it is back in the waiting room.
func end_game() -> void:
	phase = Phase.LOBBY
	started = false
	participants.clear()
	advance_votes.clear()
	end_votes.clear()
	disconnected_peers.clear()
	afk_players.clear()
	_abort()

# ---------------------------------------------------------------------------
# At the result
# ---------------------------------------------------------------------------

## Enough participants left at the result for another game.
func can_advance() -> bool:
	return participants.size() >= min_players

## "Noch ein Spiel"/"Nächste Runde": one vote. Once every voter agreed the
## caller calls advance(). Returns "" or a reason code.
func vote_advance(peer_id: int) -> String:
	if phase != Phase.FINISHED:
		return "game_not_finished"
	if not participants.has(peer_id):
		return "not_in_game"
	if not can_advance():
		return "not_enough_players"
	advance_votes[peer_id] = true
	return ""

func advance_vote_count() -> int:
	return advance_votes.size()

func all_voted_advance() -> bool:
	return can_advance() and _all_voted(advance_votes)

## The match's next round, or else a new game for everyone still at the
## result. Votes are the caller's business - a game on one device simply
## goes on.
func advance(seed: int) -> Dictionary:
	if phase != Phase.FINISHED:
		return {"error": "game_not_finished"}
	if _has_next_round():
		return _begin(participants, _next_round(seed), false)
	if not can_advance():
		return {"error": "not_enough_players"}
	var players: Array[int] = participants.duplicate()
	return _begin(players, _start_game(players, seed), true)

## "Zurück zur Lobby" on the result: this player is out of whatever comes
## next; the others play on without them. Returns "" or a reason code.
func leave_to_lobby(peer_id: int) -> String:
	if phase == Phase.PLAYING and participants.has(peer_id):
		return "game_running"
	_drop_participant(peer_id)
	return ""

func remove_player(peer_id: int) -> void:
	super(peer_id)
	_drop_participant(peer_id)
	disconnected_peers.erase(peer_id)
	afk_players.erase(peer_id)

# ---------------------------------------------------------------------------
# What every participant gets to see
# ---------------------------------------------------------------------------

## The game state as `peer_id` may see it (secrets of others removed), as
## plain data for the wire.
func state_for(peer_id: int) -> Dictionary:
	return _state_for(peer_id)

## Sent once with every fresh game/round (e.g. a game's pictures) - and
## again to whoever reconnects.
func start_info() -> Dictionary:
	return _start_info()

## Sent with every update, start included: the game's own progress data
## plus who decides on advancing and ending.
func update_info() -> Dictionary:
	var info := _update_info()
	info["voters"] = voters().size()
	info["can_advance"] = can_advance()
	return info

# ---------------------------------------------------------------------------
# Internals
# ---------------------------------------------------------------------------

func _begin(players: Array[int], result: Dictionary, new_game: bool) -> Dictionary:
	if result.has("error"):
		return result
	participants = players
	phase = Phase.PLAYING
	started = true
	advance_votes.clear()
	end_votes.clear()
	if new_game:
		afk_players.clear()
	_check_finished()
	return result

func _check_finished() -> void:
	if phase == Phase.PLAYING and _is_finished():
		phase = Phase.FINISHED
		started = false
		advance_votes.clear()
		end_votes.clear()

func _drop_participant(peer_id: int) -> void:
	participants.erase(peer_id)
	advance_votes.erase(peer_id)
	end_votes.erase(peer_id)
	if phase != Phase.LOBBY and participants.is_empty():
		end_game()

func _all_voted(votes: Dictionary) -> bool:
	var who := voters()
	if who.is_empty():
		return false
	for pid in who:
		if not votes.has(pid):
			return false
	return true

# ---------------------------------------------------------------------------
# Hooks - what a game fills in
# ---------------------------------------------------------------------------

## The host changed a setting in the waiting room. Returns "" or a reason
## code. config is whatever the app's waiting room sends.
func _configure(_config: Dictionary) -> String:
	return ""

## The game's settings as the waiting room shows them.
func _lobby_info() -> Dictionary:
	return {}

## A fresh game for `players` (seat order is the game's business). Returns
## {"events": Array[GameEvent]} or {"error": String}.
func _start_game(_players: Array[int], _seed: int) -> Dictionary:
	return {"error": "not_implemented"}

## A match of several rounds with one still to come.
func _has_next_round() -> bool:
	return false

## The match's next round, same players. Same result shape as _start_game().
func _next_round(_seed: int) -> Dictionary:
	return {"error": "not_implemented"}

## Validate and apply. Same result shape as _start_game().
func _apply_action(_peer_id: int, _action: Dictionary) -> Dictionary:
	return {"error": "not_implemented"}

## The running game (or round) is over.
func _is_finished() -> bool:
	return false

## The game was dropped - forget it.
func _abort() -> void:
	pass

func _state_for(_peer_id: int) -> Dictionary:
	return {}

func _start_info() -> Dictionary:
	return {}

func _update_info() -> Dictionary:
	return {}

func _current_player_id() -> int:
	return -1

## A move of the game's choosing for an absent player.
func _auto_play(_peer_id: int) -> Dictionary:
	return {"error": "not_implemented"}

## Passes an absent player's turn on.
func _skip_turn(_peer_id: int) -> Dictionary:
	return {"error": "not_implemented"}
