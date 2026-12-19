## Covers the first slice of the mobile-vs-desktop UI split: Platform.is_touch_primary() and
## the one place that currently branches on it - the lobby's colour picker
## list (PlayerColorPicker, on the frame's GameLobby), which shows each entry in its real
## colour at rest on touch devices (no hover to reveal it) but white at
## rest on desktop.
##
## Run with:
##   godot --headless --path . --script res://addons/shared/tests/integration/mobile_layout_smoke_test.gd
extends SceneTree

func _initialize() -> void:
	var ok: bool = _run()
	print("---- Mobile Layout Smoke Test Result ----")
	print("PASS" if ok else "FAIL")
	quit(0 if ok else 1)

func _run() -> bool:
	var all_ok := true
	all_ok = _check_is_touch_primary_returns_bool() and all_ok
	all_ok = _check_colour_list_rest_colour(true) and all_ok
	all_ok = _check_colour_list_rest_colour(false) and all_ok
	return all_ok

## Headless has no touchscreen, so the concrete value is "false" here - the
## point is only that the probe runs without error and yields a bool.
func _check_is_touch_primary_returns_bool() -> bool:
	Platform._touch_primary_cache = -1
	var value = Platform.is_touch_primary()
	if typeof(value) != TYPE_BOOL:
		print("is_touch_primary() returned %s, expected bool" % typeof(value))
		return false
	return true

func _check_colour_list_rest_colour(touch_primary: bool) -> bool:
	# Force the classification rather than relying on the host environment.
	Platform._touch_primary_cache = 1 if touch_primary else 0

	var lobby := GameLobby.new()
	lobby.build("Color Party")
	root.add_child(lobby)

	var items: Array = _colour_list_buttons(lobby)
	var result := true
	if items.size() != GameColors.PLAYER_COLOR_NAMES.size():
		print("expected %d colour entries, found %d" % [GameColors.PLAYER_COLOR_NAMES.size(), items.size()])
		result = false
	else:
		for i in range(items.size()):
			if items[i].text != GameColors.PLAYER_COLOR_NAMES[i]:
				print("entry %d is called '%s', expected '%s'" % [i, items[i].text, GameColors.PLAYER_COLOR_NAMES[i]])
				result = false
			var expected: Color = GameColors.PLAYER_COLORS[i] if touch_primary else Color.WHITE
			var actual: Color = items[i].get_theme_color("font_color")
			if not actual.is_equal_approx(expected):
				print("touch_primary=%s entry %d font_color=%s, expected=%s" % [touch_primary, i, actual, expected])
				result = false
			# The hover/pressed colour is always the real colour, both modes.
			var hover: Color = items[i].get_theme_color("font_hover_color")
			if not hover.is_equal_approx(GameColors.PLAYER_COLORS[i]):
				print("touch_primary=%s entry %d font_hover_color=%s, expected real colour" % [touch_primary, i, hover])
				result = false

	lobby.queue_free()
	Platform._touch_primary_cache = -1
	return result

## The picker's list is a PanelContainer > VBoxContainer > Button-per-colour
## (see PlayerColorPicker). Found by structure since the picker doesn't
## expose the entries.
func _colour_list_buttons(lobby: GameLobby) -> Array:
	var buttons: Array = []
	var panel: PanelContainer = lobby.screen._color_picker._list_panel
	if panel == null or panel.get_child_count() == 0:
		return buttons
	for child in panel.get_child(0).get_children():
		if child is Button:
			buttons.append(child)
	return buttons
