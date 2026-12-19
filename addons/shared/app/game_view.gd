## A game's playing screen, wired to its GameSession: GameScreen's layout
## (player bar, board, result dialog, "Beenden"), plus everything about
## playing that is the same for every game - the result's buttons and vote
## counters, "Beenden" as a vote or a confirmed click, greying out "Noch
## ein Spiel" once too few are left, the countdown of an absent player.
##
## A game's screen (games/<spiel>/ui/) extends this and only fills in its
## own part: the board, what the player bar says, and when the result is
## shown (show_result()). It works the same whether the session is online
## or local.
class_name GameView
extends GameScreen

## Behind an absent player's name while the server waits on their turn.
const AFK_COUNTDOWN_FORMAT := " (%ds)"
const NEXT_ROUND_FORMAT := "Nächste Runde (%d/%d)"
const PLAY_AGAIN_FORMAT := "Noch ein Spiel (%d/%d)"
const BACK_TO_LOBBY := "Zurück zur Lobby"
const BACK_TO_SETUP := "Zurück zum Setup"
const INVALID_MOVE_FORMAT := "Ungültiger Zug: %s"

var session: GameSession
var module: GameModule
## Offer "Beenden" during a game (the app decides).
var quit_enabled: bool = false

var _advance_possible: bool = true

## Call once, after this is in the tree. If the session already holds a
## running game (the screen was built right after it began, or after a
## reconnect), it is shown at once.
func attach(p_session: GameSession, p_quit_enabled: bool = false) -> void:
	session = p_session
	module = session.module
	quit_enabled = p_quit_enabled
	session.game_started.connect(_on_session_game_started)
	session.state_updated.connect(_on_session_state_updated)
	session.action_rejected.connect(_on_action_rejected)
	session.advance_votes_updated.connect(_on_advance_votes_updated)
	session.end_votes_updated.connect(update_quit_votes)
	session.afk_changed.connect(_on_afk_changed)
	advance_pressed.connect(func(): session.vote_advance())
	back_to_lobby_pressed.connect(func(): session.leave_to_lobby())
	quit_requested.connect(func(): session.vote_end())
	_build()
	if session.state != null:
		_on_session_game_started(session.state, [])

## The player whose screen this is may act now: on one device whoever is
## on turn, online only the seat this screen belongs to.
func can_act(player_id: int) -> bool:
	return session.is_local() or player_id == session.my_player_id

func player_color(player_id: int) -> Color:
	return session.player_color(player_id)

## " (12s)" behind the name of an absent player on turn; "" otherwise.
func afk_suffix(player_id: int) -> String:
	var seconds := session.afk_seconds_left(player_id)
	return AFK_COUNTDOWN_FORMAT % seconds if seconds >= 0 else ""

## The result, in the format every game shares: the ranking (who wins is
## the game's rule, see GameModule.ranking()), a vote on what comes next -
## the match's next round while one is to come, else another game - and,
## once the match is over, the way back to the waiting room (or the local
## setup).
func show_result(title: String, has_next_round: bool = false) -> void:
	var ranked: Array = []
	for entry in module.ranking(session.state):
		ranked.append({
			"name": entry["name"],
			"color": player_color(int(entry["id"])),
			"score_text": module.score_text(int(entry["score"])),
		})
	var advance_format := NEXT_ROUND_FORMAT if has_next_round else PLAY_AGAIN_FORMAT
	var back_label := BACK_TO_SETUP if session.is_local() else BACK_TO_LOBBY
	show_end_dialog(title, ranked, advance_format, session.voter_count(), not has_next_round, back_label)
	_advance_possible = has_next_round or session.can_advance()
	set_advance_possible(_advance_possible)

func _on_session_game_started(state, events: Array) -> void:
	close_end_dialog()
	if quit_enabled:
		enable_quit(session.voter_count() if not session.is_local() else 1)
	_on_game_started(state, events)

func _on_session_state_updated(state, events: Array) -> void:
	_on_state_updated(state, events)

func _on_advance_votes_updated(count: int, total: int, possible: bool) -> void:
	_advance_possible = possible
	update_advance_votes(count, total)
	set_advance_possible(possible)

func _on_afk_changed() -> void:
	if session.state != null:
		_refresh_player_bar()

# ---------------------------------------------------------------------------
# What a game fills in
# ---------------------------------------------------------------------------

## Build the board and whatever else the screen holds, once.
func _build() -> void:
	pass

## A fresh game or round.
func _on_game_started(state, events: Array) -> void:
	_on_state_updated(state, events)

func _on_state_updated(_state, _events: Array) -> void:
	pass

func _on_action_rejected(_reason: String) -> void:
	pass

## Write the player bar from session.state (also on every countdown tick).
func _refresh_player_bar() -> void:
	pass
