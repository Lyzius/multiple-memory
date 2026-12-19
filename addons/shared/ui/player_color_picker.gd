## Closed button ("Farbe", färbt sich in der gewählten Farbe) + aufklappbare
## Liste zur Auswahl einer Spieler-/Akzentfarbe - Standardpalette ist
## GameColors.PLAYER_COLORS (siehe shared/design/colors.gd), kann aber
## überschrieben werden. Entstanden in Color Partys Lobby, dort an Karten-
## farben gebunden (CardView.COLOR_MAP) - hier bewusst ohne jede Kenntnis
## von Karten, nur Farbe+Name-Paare.
##
## Inline-Klappliste statt PopupPanel/Window: kein Subwindow, das beim
## Schließen den ganzen Canvas neu zeichnet. Die Liste hängt sich beim
## Öffnen an die Wurzel des SceneTree (siehe _toggle_list) statt an ihren
## eigenen Elternknoten - sonst würde sie je nach Einbettungstiefe HINTER
## später gezeichneten Geschwister-Controls verschwinden (Godots Zeichen-
## reihenfolge folgt der Baumreihenfolge, nicht z-index allein).
##
## Usage:
##   var picker := PlayerColorPicker.new()
##   picker.setup("Farbe", 0)
##   picker.color_selected.connect(func(index): ...)
##   parent.add_child(picker)
class_name PlayerColorPicker
extends Control

signal color_selected(index: int)

@export var list_width: int = 90

var _toggle_button: Button
var _list_panel: PanelContainer
var _colors: Array = []
var _names: Array = []
var _button_label: String = "Farbe"
var _selected_index: int = 0

## colors/names default to GameColors' standard 5-color palette - pass your
## own only if a game genuinely needs a different set.
func setup(button_label: String, initial_index: int = 0, colors: Array = GameColors.PLAYER_COLORS, names: Array = GameColors.PLAYER_COLOR_NAMES) -> void:
	_button_label = button_label
	_colors = colors
	_names = names
	_selected_index = initial_index
	_build()

func selected_index() -> int:
	return _selected_index

func selected_color() -> Color:
	return _colors[_selected_index]

func _build() -> void:
	for c in get_children():
		c.queue_free()
	custom_minimum_size = Vector2(list_width, 0)

	_toggle_button = Button.new()
	_toggle_button.custom_minimum_size = Vector2(list_width, 0)
	_toggle_button.pressed.connect(_toggle_list)
	add_child(_toggle_button)
	_apply_button_text()

	_list_panel = PanelContainer.new()
	_list_panel.visible = false
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = GameColors.DROPDOWN_PANEL_BG
	panel_style.set_corner_radius_all(4)
	panel_style.content_margin_top = 4
	panel_style.content_margin_bottom = 4
	_list_panel.add_theme_stylebox_override("panel", panel_style)

	var list_box := VBoxContainer.new()
	list_box.add_theme_constant_override("separation", 0)
	_list_panel.add_child(list_box)

	# Auf einem Touch-Gerät gibt es keinen (verlässlichen) Hover - die "erst
	# beim Drüberfahren einfärben"-Logik unten würde jeden Eintrag dauerhaft
	# weiß lassen, die Farbzuordnung wäre unsichtbar. Dort deshalb schon im
	# Ruhezustand die echte Farbe.
	var touch_primary: bool = Platform.is_touch_primary()
	for i in range(_names.size()):
		var item := Button.new()
		item.text = _names[i]
		item.custom_minimum_size = Vector2(list_width, 0)
		for state_name in ["normal", "hover", "pressed", "focus", "disabled"]:
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(0, 0, 0, 0)
			sb.content_margin_left = 0
			sb.content_margin_right = 0
			sb.content_margin_top = 6
			sb.content_margin_bottom = 6
			item.add_theme_stylebox_override(state_name, sb)
		var idx := i
		var item_color: Color = _colors[i]
		item.add_theme_color_override("font_color", item_color if touch_primary else Color.WHITE)
		item.add_theme_color_override("font_hover_color", item_color)
		item.add_theme_color_override("font_pressed_color", item_color)
		item.pressed.connect(func():
			_selected_index = idx
			_apply_button_text()
			_list_panel.hide()
			color_selected.emit(idx)
		)
		list_box.add_child(item)

func _apply_button_text() -> void:
	_toggle_button.text = _button_label
	_toggle_button.add_theme_color_override("font_color", _colors[_selected_index])

func _toggle_list() -> void:
	if _list_panel.visible:
		_list_panel.hide()
		return
	if _list_panel.get_parent() == null:
		get_tree().root.add_child(_list_panel)
	_list_panel.custom_minimum_size.x = _toggle_button.size.x
	_list_panel.reset_size()
	_list_panel.global_position = _toggle_button.global_position + Vector2(0, _toggle_button.size.y)
	_list_panel.show()

## Klick irgendwo außerhalb der offenen Klappliste (und nicht auf den
## Öffnen-Button) schließt sie - ohne das Event zu verbrauchen, der
## angeklickte Control bekommt es also trotzdem.
func _input(event: InputEvent) -> void:
	if _list_panel == null or not _list_panel.visible:
		return
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	var pos: Vector2 = (event as InputEventMouseButton).global_position
	if _list_panel.get_global_rect().has_point(pos):
		return
	if _toggle_button.get_global_rect().has_point(pos):
		return
	_list_panel.hide()

func _exit_tree() -> void:
	if _list_panel != null and is_instance_valid(_list_panel):
		_list_panel.queue_free()
