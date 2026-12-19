## The pictures of a ContentSet travel inside the set itself, as small
## base64-encoded JPEG/PNG data (ContentSet.images) - one self-contained
## thing to save, upload, or send along for a lobby, with no separate
## files to keep in sync. This turns picture files into that form and
## that form back into something a card can show.
##
## Pictures are shrunk on the way in: a card is small, and a whole set has
## to fit comfortably into one network message (see ContentLoader's limits).
class_name ContentImages
extends RefCounted

const FORMAT_JPG := "jpg"
const FORMAT_PNG := "png"
## File types the set editor offers - whatever Image.load_from_file() reads.
const FILE_EXTENSIONS := ["png", "jpg", "jpeg", "webp", "bmp"]
## Longer edge of a stored picture, in pixels.
const MAX_EDGE := 192
const JPG_QUALITY := 0.8

## Reads a picture file and returns {"image": {"format": String, "data":
## String (base64)}}, or {"error": String}.
static func from_file(path: String) -> Dictionary:
	var image := Image.load_from_file(path)
	if image == null or image.is_empty():
		return {"error": "image_not_readable"}
	return from_image(image)

static func from_image(image: Image) -> Dictionary:
	var longer_edge: int = maxi(image.get_width(), image.get_height())
	if longer_edge > MAX_EDGE:
		var factor: float = float(MAX_EDGE) / longer_edge
		image.resize(maxi(1, roundi(image.get_width() * factor)), maxi(1, roundi(image.get_height() * factor)), Image.INTERPOLATE_LANCZOS)

	# PNG only where transparency would otherwise be lost, and only if it
	# stays small enough - photos compress far better as JPEG.
	if image.detect_alpha() != Image.ALPHA_NONE:
		var png_data := Marshalls.raw_to_base64(image.save_png_to_buffer())
		if png_data.length() <= ContentLoader.MAX_IMAGE_BASE64:
			return {"image": {"format": FORMAT_PNG, "data": png_data}}
	image.convert(Image.FORMAT_RGB8)
	var jpg_data := Marshalls.raw_to_base64(image.save_jpg_to_buffer(JPG_QUALITY))
	if jpg_data.length() > ContentLoader.MAX_IMAGE_BASE64:
		return {"error": "image_too_large"}
	return {"image": {"format": FORMAT_JPG, "data": jpg_data}}

## null if the entry can't be decoded - a broken picture must not take the
## rest of the board down with it.
static func to_texture(entry: Dictionary) -> ImageTexture:
	var bytes := Marshalls.base64_to_raw(str(entry.get("data", "")))
	var image := Image.new()
	var error: int = image.load_png_from_buffer(bytes) if entry.get("format") == FORMAT_PNG else image.load_jpg_from_buffer(bytes)
	if error != OK or image.is_empty():
		return null
	return ImageTexture.create_from_image(image)

## image id -> ImageTexture for every picture of a set that decodes.
static func to_textures(images: Dictionary) -> Dictionary:
	var textures: Dictionary = {}
	for image_id in images:
		var texture := to_texture(images[image_id])
		if texture != null:
			textures[image_id] = texture
	return textures
