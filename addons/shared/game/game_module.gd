## A game, as the frame sees it: the facts about it, and the few things the
## frame needs from it to run it - on the server, on one device, and on
## screen. Each game package has exactly one (Color Party:
## ColorPartyGame, Multiple Memory: MultipleMemoryGame); an app hands it to
## the frame and adds only what is the app's own decision.
##
## Facts belong here, presentation choices of an app do not: the name,
## how many may play, who wins and what a score is called are the game's -
## an icon, a server address, which settings a waiting room offers and
## whether there is a local mode are the app's.
class_name GameModule
extends RefCounted

## Stable technical name, e.g. "color_party" - for storage keys and the like.
var id: String = ""
## The game's name, as players read it.
var name: String = ""
var description: String = ""
var min_players: int = 2
var max_players: int = 2

## A room for this game (server, or a local game on one device). context:
## whatever the app hands every room (Multiple Memory: its set catalog).
func create_room(_room_id: String, _host_peer_id: int, _context = null) -> GameRoom:
	push_error("GameModule.create_room() must be overridden")
	return null

## The game's state object from what GameRoom.state_for() produced.
func decode_state(_data: Dictionary):
	return null

## One of the game's events from its to_dict().
func decode_event(_data: Dictionary) -> GameEvent:
	return null

## Whose turn it is in `state`; -1 if nobody's in particular.
func current_player_id(_state) -> int:
	return -1

## A fresh playing screen for this game.
func create_view() -> GameView:
	push_error("GameModule.create_view() must be overridden")
	return null

## The players in `state`, best first - who wins is the game's rule.
## Returns [{"id": int, "name": String, "score": int}].
func ranking(_state) -> Array:
	return []

## What a score is called ("3 Miese", "1 Gruppe").
func score_text(score: int) -> String:
	return str(score)
