## The look of a dropdown (OptionButton) across all games - three small
## touches on top of Godot's default, developed in Color Party's lobby:
##
## 1. The arrow flips to point up while the list is open (Godot keeps a
##    static down-arrow), and sits a couple of pixels off its default
##    position. Godot has no "arrow offset" theme property, so the nudge is
##    baked into the icon bitmaps themselves.
## 2. The marker next to the current choice in the open list (light ring +
##    dot) gets a smaller dot - drawn fresh, since there is no theme
##    property for "just shrink the dot".
## 3. More breathing room between that marker and the item's text.
## 4. A little more room below the text of the closed dropdown, so letters
##    reaching below the line ("g", "p") don't sit on its edge.
##
## Usage:
##   var option := OptionButton.new()
##   parent.add_child(option)
##   DropdownStyle.apply(option)
class_name DropdownStyle
extends RefCounted

## Size of the selection dot relative to the ring around it (0 = invisible,
## 1 = fills the ring).
const DOT_SCALE := 0.52
const DOT_COLOR := Color(0.1, 0.1, 0.1, 1.0)
## Nudge of the arrow icon, in pixels - negative x = left, positive y = down.
const ARROW_OFFSET := Vector2i(-2, 1)
## Gap between the selection marker and an item's text in the open list.
const ICON_TEXT_GAP := 10
## Added below the closed dropdown's text, in pixels.
const EXTRA_BOTTOM_MARGIN := 1
const BUTTON_STATES := ["normal", "hover", "pressed", "disabled", "focus"]

static func apply(option: OptionButton) -> void:
	var popup := option.get_popup()
	var down_arrow: Texture2D = option.get_theme_icon("arrow", "OptionButton")
	if down_arrow != null:
		var shifted_down := _shifted(down_arrow.get_image())
		var flipped := down_arrow.get_image()
		flipped.flip_y()
		var shifted_up := _shifted(flipped)
		option.add_theme_icon_override("arrow", shifted_down)
		popup.about_to_popup.connect(func(): option.add_theme_icon_override("arrow", shifted_up))
		popup.popup_hide.connect(func(): option.add_theme_icon_override("arrow", shifted_down))

	popup.add_theme_constant_override("h_separation", ICON_TEXT_GAP)

	for state in BUTTON_STATES:
		var base: StyleBox = option.get_theme_stylebox(state, "OptionButton")
		if base != null:
			var roomier: StyleBox = base.duplicate()
			roomier.content_margin_bottom = base.get_margin(SIDE_BOTTOM) + EXTRA_BOTTOM_MARGIN
			option.add_theme_stylebox_override(state, roomier)

	# An OptionButton's items are radio-style (exactly one selected), so the
	# marker Godot draws is "radio_checked" - not "checked", which is for
	# checkbox-style items and never shows up here.
	var existing_marker: Texture2D = popup.get_theme_icon("radio_checked", "PopupMenu")
	var marker_size: int = existing_marker.get_width() if existing_marker != null else 16
	popup.add_theme_icon_override("radio_checked", _selection_marker(marker_size))

## The icon moved by ARROW_OFFSET. Godot centers the arrow vertically and
## aligns it to the button's right edge, so the canvas grows on the side
## the icon moves away from - twice the offset vertically, because of the
## centering - and the icon itself keeps every one of its pixels.
static func _shifted(source: Image) -> ImageTexture:
	var width := source.get_width()
	var height := source.get_height()
	var shifted := Image.create_empty(width + absi(ARROW_OFFSET.x), height + 2 * absi(ARROW_OFFSET.y), false, Image.FORMAT_RGBA8)
	shifted.fill(Color(0, 0, 0, 0))
	source.convert(Image.FORMAT_RGBA8)
	var target := Vector2i(maxi(ARROW_OFFSET.x, 0), 2 * maxi(ARROW_OFFSET.y, 0))
	shifted.blit_rect(source, Rect2i(0, 0, width, height), target)
	return ImageTexture.create_from_image(shifted)

## A white disc with a dark dot at DOT_SCALE of its radius.
static func _selection_marker(size: int) -> ImageTexture:
	var image := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	var center := Vector2(size / 2.0, size / 2.0)
	var outer_radius: float = size / 2.0 - 1.0
	var dot_radius: float = outer_radius * DOT_SCALE
	for y in range(size):
		for x in range(size):
			var distance := Vector2(x + 0.5, y + 0.5).distance_to(center)
			if distance <= dot_radius:
				image.set_pixel(x, y, DOT_COLOR)
			elif distance <= outer_radius:
				image.set_pixel(x, y, Color.WHITE)
	return ImageTexture.create_from_image(image)
