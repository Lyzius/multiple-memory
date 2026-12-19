## Covers the lobby title's three states around a connect/join, on the
## frame's own lobby (GameLobby, the title itself is BlinkingTitle):
##   loading -> every letter of the title held in the accent colors' order
##   white   -> every letter plain white (blink still suspended) for a beat
##   idle    -> back to the one-letter blink
## plus: the accent-color coloring stays up a minimum time even when the
## "connection" resolves instantly, and the view does not switch to the
## waiting room before that. Run with:
##   godot --headless --path . --script res://addons/shared/tests/integration/lobby_title_smoke_test.gd
extends SceneTree

func _initialize() -> void:
	var ok: bool = await _run()
	print("---- Lobby Title Smoke Test Result ----")
	print("PASS" if ok else "FAIL")
	quit(0 if ok else 1)

func _run() -> bool:
	var all_ok := true
	all_ok = await _check_card_order_coloring() and all_ok
	all_ok = await _check_blink_suspended_while_loading() and all_ok
	all_ok = await _check_loading_min_then_white_then_idle() and all_ok
	all_ok = await _check_view_holds_during_min_loading() and all_ok
	return all_ok

const TITLE := "Color Party"

func _make_lobby() -> GameLobby:
	var lobby := GameLobby.new()
	lobby.build(TITLE)
	root.add_child(lobby)
	# root.add_child() in SceneTree._initialize() doesn't put the node in the
	# tree until the next frame - the timed title phases need get_tree().
	await process_frame
	return lobby

func _title(lobby: GameLobby) -> BlinkingTitle:
	return lobby.screen._title

func _color_override(label: Label):
	return label.get_theme_color("font_color") if label.has_theme_color_override("font_color") else null

func _any_override(lobby: GameLobby) -> bool:
	for letter in _title(lobby)._letters:
		if letter.has_theme_color_override("font_color"):
			return true
	return false

func _check_card_order_coloring() -> bool:
	var lobby: GameLobby = await _make_lobby()
	var title := _title(lobby)
	lobby.screen.begin_loading()

	var result := true
	if not title._loading:
		print("the title should be in its loading state after begin_loading()")
		result = false

	# The space is skipped; colors cycle through the accent colors, so the
	# "P" of "Party" restarts at the first color.
	var color_index := 0
	for i in range(TITLE.length()):
		var ch: String = TITLE[i]
		if ch == " ":
			if title._letters[i].has_theme_color_override("font_color"):
				print("the space should not be colored")
				result = false
			continue
		var want_color: Color = GameColors.PLAYER_COLORS[color_index % GameColors.PLAYER_COLORS.size()]
		var got = _color_override(title._letters[i])
		if got == null or not (got as Color).is_equal_approx(want_color):
			print("letter %d ('%s') is %s, expected accent color %s" % [i, ch, got, want_color])
			result = false
		color_index += 1

	lobby.queue_free()
	return result

func _check_blink_suspended_while_loading() -> bool:
	var lobby: GameLobby = await _make_lobby()
	var title := _title(lobby)
	lobby.screen.begin_loading()
	var before: Array = []
	for letter in title._letters:
		before.append(_color_override(letter))

	title._on_blink_timer()  # must be a no-op while loading

	var result := true
	for i in range(title._letters.size()):
		if str(_color_override(title._letters[i])) != str(before[i]):
			print("blink tick changed letter %d while loading" % i)
			result = false

	lobby.queue_free()
	return result

func _check_loading_min_then_white_then_idle() -> bool:
	var lobby: GameLobby = await _make_lobby()
	var title := _title(lobby)
	var result := true

	lobby.screen.begin_loading()
	# Resolve the "connection" immediately.
	title.clear_loading()

	# Well within the minimum: still the accent-color coloring.
	await create_timer(0.2).timeout
	if not title._loading or not _any_override(lobby):
		print("accent-color coloring should still be up before the minimum loading time")
		result = false

	# Past the minimum, into the white hold: no overrides, but blink still
	# suspended.
	await create_timer(title.loading_min_seconds).timeout
	if title._loading:
		print("the loading state should be over once past the minimum")
		result = false
	if not title._white_hold:
		print("the title should be in its plain-white phase")
		result = false
	if _any_override(lobby):
		print("no letter should be colored during the white hold")
		result = false
	title._on_blink_timer()
	if _any_override(lobby):
		print("blink must stay suspended during the white hold")
		result = false

	# After the white hold: fully idle again.
	await create_timer(title.white_hold_seconds + 0.2).timeout
	if title.is_loading_or_holding():
		print("both title states should be over once the white hold ends")
		result = false

	lobby.queue_free()
	return result

## The view must not switch from the connect screen to the waiting room
## before the minimum loading time is up, even though the "server" answered
## instantly.
func _check_view_holds_during_min_loading() -> bool:
	var lobby: GameLobby = await _make_lobby()
	var title := _title(lobby)
	var screen: LobbyScreen = lobby.screen
	var result := true

	screen.begin_loading()
	screen.enter_waiting_room("ABCD", true)  # coroutine, resolves after the hold

	await create_timer(title.loading_min_seconds - 0.2).timeout
	if not screen._connect_box.visible or screen._waiting_box.visible:
		print("connect screen must still be up during the minimum loading time")
		result = false
	if not title._loading:
		print("accent-color title must still be up during the minimum loading time")
		result = false

	await create_timer(0.4).timeout  # now safely past the minimum
	if screen._connect_box.visible or not screen._waiting_box.visible:
		print("waiting room must be shown once the minimum loading time has passed")
		result = false

	lobby.queue_free()
	return result
