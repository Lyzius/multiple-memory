## Regenerates addons/multiple_memory/assets/content/beispiel.json - the one set shipped with the
## project - with simple drawn shapes as its pictures, so the example needs
## no picture files from anywhere. Run after changing it:
##   godot --headless --path . --script res://tools/make_example_set.gd
extends SceneTree

const SIZE := 192
const OUTPUT_DIR := "res://addons/multiple_memory/assets/content/"
const BACKGROUND := Color(0.96, 0.96, 0.94)

func _initialize() -> void:
	var shapes: Array = [
		{"id": "kreis", "name": "Kreis", "color": Color(0.85, 0.2, 0.2)},
		{"id": "quadrat", "name": "Quadrat", "color": Color(0.2, 0.4, 0.85)},
		{"id": "dreieck", "name": "Dreieck", "color": Color(0.2, 0.7, 0.35)},
		{"id": "raute", "name": "Raute", "color": Color(0.85, 0.75, 0.15)},
		{"id": "kreuz", "name": "Kreuz", "color": Color(0.55, 0.25, 0.75)},
		{"id": "ring", "name": "Ring", "color": Color(0.9, 0.5, 0.15)},
	]
	var roles: Array[ContentRole] = [
		ContentRole.new("image_1", ContentRole.TYPE_IMAGE, "Bild"),
		ContentRole.new("text_de", ContentRole.TYPE_TEXT, "Text (Deutsch)"),
	]
	var groups: Array[ContentGroup] = []
	var images: Dictionary = {}
	for shape in shapes:
		var encoded: Dictionary = ContentImages.from_image(_draw(shape["id"], shape["color"]))
		if encoded.has("error"):
			push_error("%s: %s" % [shape["id"], encoded["error"]])
			quit(1)
			return
		images[shape["id"]] = encoded["image"]
		groups.append(ContentGroup.new(shape["id"], shape["name"], {"image_1": shape["id"], "text_de": shape["name"]}))

	var set := ContentSet.new("beispiel", "Beispiel-Formen", roles, groups, images)
	var error := ContentLoader.save_to_directory(set, OUTPUT_DIR)
	print("written" if error == "" else "FAILED: %s" % error)
	quit(0 if error == "" else 1)

## Each shape is defined by one "is this pixel inside" test on coordinates
## centered on the picture and scaled to -1..1.
func _draw(shape_id: String, color: Color) -> Image:
	var image := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGB8)
	for y in range(SIZE):
		for x in range(SIZE):
			var p := Vector2((x + 0.5) / SIZE * 2.0 - 1.0, (y + 0.5) / SIZE * 2.0 - 1.0)
			image.set_pixel(x, y, color if _inside(shape_id, p) else BACKGROUND)
	return image

func _inside(shape_id: String, p: Vector2) -> bool:
	match shape_id:
		"kreis":
			return p.length() < 0.7
		"quadrat":
			return absf(p.x) < 0.62 and absf(p.y) < 0.62
		"dreieck":
			# Apex at the top, widening linearly toward the base.
			return p.y > -0.65 and p.y < 0.6 and absf(p.x) < (p.y + 0.65) * 0.58
		"raute":
			return absf(p.x) + absf(p.y) < 0.8
		"kreuz":
			return (absf(p.x) < 0.22 and absf(p.y) < 0.72) or (absf(p.y) < 0.22 and absf(p.x) < 0.72)
		"ring":
			return p.length() < 0.72 and p.length() > 0.42
	return false
