## Makes one UI work on any screen shape, upright phones included - taken
## from Color Party's client, where it was developed against real phones.
##
## Godot's built-in stretch/aspect modes only ever pick between "show
## extra space" (bars) and "shrink to fit the smaller axis" (a tiny UI on
## an upright phone, for a UI designed in landscape). Neither is what a
## phone player wants: fill the screen, keep everything legible. So the
## reference scale's HEIGHT stays fixed - UI sizes in pixels keep meaning
## what they were designed to mean - while its aspect ratio continuously
## follows the real window. content_scale_size then always has the
## window's own aspect, and no mismatch is left for any stretch mode to
## resolve with bars. An upright screen simply gets a narrower canvas of
## the same height; layouts built from centered, fixed-width columns
## (LobbyScreen, GameScreen) fit it as they are.
##
## Needs in project.godot: window/stretch/mode="canvas_items" and
## window/stretch/aspect="expand".
##
## Usage: add one instance anywhere in the tree, once.
##   add_child(ContentScaler.new())
class_name ContentScaler
extends Node

## Matches the height of the project's declared base resolution.
@export var base_height: int = 900

var _last_window_size: Vector2i = Vector2i.ZERO

func _ready() -> void:
	_update()
	get_window().size_changed.connect(_update)

## A mobile browser resizes the canvas whenever the on-screen keyboard
## opens or the URL bar slides away, and Window.size_changed does not
## reliably fire for every one of those in the web export - a missed one
## is exactly what shows up as black bars or a cut-off top. Polling the
## size is cheap (an int compare; the recompute only runs on a change).
func _process(_delta: float) -> void:
	if get_window().size != _last_window_size:
		_update()

func _update() -> void:
	var window_size: Vector2i = get_window().size
	if window_size.x <= 0 or window_size.y <= 0:
		return
	_last_window_size = window_size
	var aspect_ratio: float = float(window_size.x) / float(window_size.y)
	get_window().content_scale_size = Vector2i(roundi(base_height * aspect_ratio), base_height)
