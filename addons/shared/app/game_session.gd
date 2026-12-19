## One game as a playing screen (GameView) sees it, whichever way it is
## played: online (OnlineSession, over a GameClient) or on one device
## (LocalSession, with the game's room right here). The screen only ever
## talks to this - so a game's screen is written once for both.
##
## Also keeps track of who is away mid-game and how long until the server
## acts for them (afk_seconds_left()), for whatever shows that.
class_name GameSession
extends Node

## A fresh game or round - state is already set.
signal game_started(state, events: Array)
signal state_updated(state, events: Array)
## A move was refused (reason code).
signal action_rejected(reason: String)
## Votes on the result; possible: enough players left for another game.
signal advance_votes_updated(count: int, total: int, possible: bool)
signal end_votes_updated(count: int, total: int)
## A countdown of an absent player changed - redraw whatever shows it.
signal afk_changed
## The game is over for this player - back to where they came from.
signal ended

var module: GameModule
## The game's own state object (see GameModule.decode_state()); null
## until a game began.
var state
## What came along with the state: the game's progress data, plus
## "voters" and "can_advance" (see GameRoom.update_info()).
var info: Dictionary = {}
## The seat this screen belongs to; -1 where everyone shares one device.
var my_player_id: int = -1
## peer_id -> GameColors.PLAYER_COLORS index.
var player_colors: Dictionary = {}

var _away: Dictionary = {}           # player_id -> true while their connection is down
var _acted_for: Dictionary = {}      # player_id -> true once the server had to act for them
var _grace_seconds: Dictionary = {}  # player_id -> [initial, repeat]
var _countdown: Dictionary = {}      # player_id -> seconds left (only whoever is on turn)
var _tracked_turn: int = -1
var _countdown_timer: Timer

func _ready() -> void:
	_countdown_timer = Timer.new()
	_countdown_timer.wait_time = 1.0
	_countdown_timer.autostart = true
	_countdown_timer.timeout.connect(_on_countdown_tick)
	add_child(_countdown_timer)

## Everyone at one screen, taking turns.
func is_local() -> bool:
	return false

## How many decide on "Noch ein Spiel" and "Beenden".
func voter_count() -> int:
	return int(info.get("voters", 1))

## Whether enough players are left for another game.
func can_advance() -> bool:
	return bool(info.get("can_advance", true))

func player_color(player_id: int) -> Color:
	var colors: Array = GameColors.PLAYER_COLORS
	return colors[int(player_colors.get(player_id, 0)) % colors.size()]

## A move. player_id: who makes it - only needed on one device, online the
## server knows who this connection is.
func send_action(_action: Dictionary, _player_id: int = -1) -> void:
	pass

func vote_advance() -> void:
	pass

func vote_end() -> void:
	pass

## "Zurück zur Lobby" on the result.
func leave_to_lobby() -> void:
	pass

# ---------------------------------------------------------------------------
# Absent players
# ---------------------------------------------------------------------------

## Seconds until the server acts for this player, or -1 if nobody waits on
## them right now.
func afk_seconds_left(player_id: int) -> int:
	return int(_countdown.get(player_id, -1))

func is_away(player_id: int) -> bool:
	return _away.has(player_id)

func _note_away(player_id: int, initial_ms: int, repeat_ms: int) -> void:
	_away[player_id] = true
	_grace_seconds[player_id] = [roundi(initial_ms / 1000.0), roundi(repeat_ms / 1000.0)]
	if state != null and player_id == module.current_player_id(state):
		_start_countdown(player_id)
	afk_changed.emit()

func _note_back(player_id: int) -> void:
	_away.erase(player_id)
	_acted_for.erase(player_id)
	_countdown.erase(player_id)
	afk_changed.emit()

## A turn change restarts the clock. If the turn moved away from someone
## who is away, the server must have acted for them - from now on they
## only get the shorter grace period.
func _note_state() -> void:
	var current: int = module.current_player_id(state) if state != null else -1
	if current == _tracked_turn:
		return
	if _tracked_turn != -1 and _away.has(_tracked_turn):
		_acted_for[_tracked_turn] = true
	_countdown.clear()
	_tracked_turn = current
	if current != -1 and _away.has(current):
		_start_countdown(current)

func _start_countdown(player_id: int) -> void:
	var grace: Array = _grace_seconds.get(player_id, [0, 0])
	var seconds: int = grace[1] if _acted_for.has(player_id) else grace[0]
	if seconds > 0:
		_countdown[player_id] = seconds

func _on_countdown_tick() -> void:
	if _countdown.is_empty():
		return
	for pid in _countdown.keys():
		_countdown[pid] = maxi(0, int(_countdown[pid]) - 1)
	afk_changed.emit()
