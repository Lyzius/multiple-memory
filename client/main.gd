## Entry point for the local (hotseat) game - no network, no server. Wires
## BoardView clicks into LocalGameController.flip_card() and reflects the
## resulting events back onto the board. UI-only: no rule knowledge here
## beyond which event type maps to which board update.
extends Control

@onready var _board_view: BoardView = $VBoxContainer/BoardView
@onready var _status_label: Label = $VBoxContainer/StatusLabel
@onready var _restart_button: Button = $VBoxContainer/RestartButton

var _controller: LocalGameController
var _player_ids: Array = [1, 2]
var _player_names := {1: "Spieler 1", 2: "Spieler 2"}

func _ready() -> void:
	_controller = LocalGameController.new()
	_controller.event_emitted.connect(_on_event)
	_board_view.card_pressed.connect(_on_card_pressed)
	_restart_button.pressed.connect(_start_new_game)
	_start_new_game()

func _start_new_game() -> void:
	var sets := ContentLoader.load_all()
	if sets.is_empty():
		_status_label.text = "Kein Content-Set gefunden (assets/content/*.json)"
		return
	var set: ContentSet = sets[0]
	var active_role_ids: Array = []
	for role in set.roles:
		active_role_ids.append(role.id)
	var error := _controller.start_game(set, active_role_ids, {"mode": "all"}, _player_ids, _player_names, randi())
	if error != "":
		_status_label.text = "Fehler beim Start (Set '%s'): %s" % [set.id, error]
		return
	var card_count: int = _controller.state.cards.size()
	_board_view.build(card_count, _columns_for(card_count))
	_update_status()

func _columns_for(card_count: int) -> int:
	return int(ceil(sqrt(card_count)))

func _on_card_pressed(position: int) -> void:
	if _controller.state.phase != GameState.Phase.PLAYING:
		return
	var error := _controller.flip_card(_controller.state.current_player_id(), position)
	if error != "":
		_status_label.text = "Ungültiger Zug (%s)" % error

func _on_event(event: GameEvent) -> void:
	if event is CardFlippedEvent:
		_board_view.show_revealed(event.position, event.content_type, event.content_ref)
	elif event is CardsHiddenAgainEvent:
		for pos in event.positions:
			_board_view.show_hidden(pos)
	elif event is GroupCompletedEvent:
		for pos in event.positions:
			var card: Card = _controller.state.get_card(pos)
			_board_view.show_matched(pos, card.content_ref)
	elif event is GameFinishedEvent:
		_show_game_finished(event)
		return
	_update_status()

func _update_status() -> void:
	var player: PlayerState = _controller.state.get_player(_controller.state.current_player_id())
	_status_label.text = "%s ist am Zug" % player.display_name

func _show_game_finished(event: GameFinishedEvent) -> void:
	if event.winner_ids.size() == 1:
		var winner: PlayerState = _controller.state.get_player(event.winner_ids[0])
		_status_label.text = "Spiel beendet - %s gewinnt!" % winner.display_name
	else:
		var names: Array = []
		for pid in event.winner_ids:
			names.append(_controller.state.get_player(pid).display_name)
		_status_label.text = "Spiel beendet - Unentschieden zwischen %s" % ", ".join(names)
