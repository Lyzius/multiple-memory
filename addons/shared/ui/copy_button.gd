## Small square icon-only button that copies a given string to the
## clipboard on click (e.g. a lobby/room code) - with a tooltip since the
## icon alone doesn't explain itself. Entstanden in Color Partys Lobby
## ("Lobby-Code kopieren"): Godot renders the whole page into one <canvas>
## (WebGL) in the Web export, so there's no real DOM text node the browser
## could offer native text-selection/copy on - this explicit button is the
## workaround for every canvas-rendered UI, not just Godot's.
##
## Comes with its own "copy" glyph, drawn from the few lines of SVG below
## at whatever resolution is asked for - no image file to ship or import.
## Its stroke is white on purpose: a button tints its icon by MULTIPLYING,
## so a dark glyph could never be lightened to show on a dark button.
## setup() takes another texture for a game that wants its own.
##
## Usage:
##   var btn := CopyButton.new()
##   btn.setup(room_id, null, "Code kopieren")
##   parent.add_child(btn)
class_name CopyButton
extends Button

@export var button_size: int = 32
## Kantenlänge des Icon-Bereichs innerhalb des Buttons - der Rest ist
## symmetrischer Rand. Je größer, desto größer das Icon.
@export var icon_size: int = 20
@export var corner_radius: int = 5

const ICON_SVG := """<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 44 52">
<rect x="2" y="10" width="32" height="40" rx="6" fill="none" stroke="#fff" stroke-width="4" stroke-miterlimit="10"/>
<path d="M46,8H26a6,6,0,0,0-6,6v2H38a6,6,0,0,1,6,6V48h2a6,6,0,0,0,6-6V14A6,6,0,0,0,46,8Z" transform="translate(-10 -6)" fill="none" stroke="#fff" stroke-width="4" stroke-miterlimit="10"/>
</svg>"""
const ICON_RENDER_SCALE := 4.0

static var _default_icon: Texture2D

var _text_to_copy: String = ""

## icon: null for the built-in glyph.
func setup(text_to_copy: String, icon: Texture2D = null, tooltip: String = "") -> void:
	_text_to_copy = text_to_copy
	tooltip_text = tooltip
	_build(icon if icon != null else default_icon())

## Rendered once, at several times the size it is shown at, so it stays
## crisp when the whole UI is scaled up on a large screen.
static func default_icon() -> Texture2D:
	if _default_icon == null:
		var image := Image.new()
		image.load_svg_from_string(ICON_SVG, ICON_RENDER_SCALE)
		_default_icon = ImageTexture.create_from_image(image)
	return _default_icon

func _build(icon: Texture2D) -> void:
	custom_minimum_size = Vector2(button_size, button_size)
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = GameColors.ICON_BUTTON_BG_HOVER if state == "hover" else GameColors.ICON_BUTTON_BG
		sb.set_corner_radius_all(corner_radius)
		add_theme_stylebox_override(state, sb)

	# NOT Button.icon (its expand_icon positions a portrait icon to the left
	# and ignores alignment) - a separate TextureRect with
	# STRETCH_KEEP_ASPECT_CENTERED + EXPAND_IGNORE_SIZE centers reliably in
	# both directions, inset by icon_pad on every side.
	var icon_pad := (button_size - icon_size) / 2.0
	var glyph := TextureRect.new()
	glyph.texture = icon
	glyph.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	glyph.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glyph.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glyph.offset_left = icon_pad
	glyph.offset_top = icon_pad
	glyph.offset_right = -icon_pad
	glyph.offset_bottom = -icon_pad
	add_child(glyph)

	pressed.connect(func(): DisplayServer.clipboard_set(_text_to_copy))
