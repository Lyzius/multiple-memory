## Placeholder content for the local client until real project-bundled
## assets exist (planned for Phase 4, assets/content/). The "image" role's
## content_ref is an emoji glyph standing in for a future real texture -
## CardView renders both roles as plain text for now either way, but the
## mandatory image+text mix (Entwicklungsauftrag §3) is already real and
## exercised end-to-end through Rules, not just mocked in the UI.
class_name SampleContent
extends RefCounted

static func build() -> ContentSet:
	var roles: Array[ContentRole] = [
		ContentRole.new("image_1", ContentRole.TYPE_IMAGE, "Symbol"),
		ContentRole.new("text_de", ContentRole.TYPE_TEXT, "Text"),
	]
	var animals := {
		"dog": ["🐶", "Hund"],
		"cat": ["🐱", "Katze"],
		"bird": ["🐦", "Vogel"],
		"fish": ["🐠", "Fisch"],
		"mouse": ["🐭", "Maus"],
		"frog": ["🐸", "Frosch"],
		"bee": ["🐝", "Biene"],
		"butterfly": ["🦋", "Schmetterling"],
	}
	var groups: Array[ContentGroup] = []
	for group_id in animals:
		var pair: Array = animals[group_id]
		groups.append(ContentGroup.new(group_id, pair[1], {"image_1": pair[0], "text_de": pair[1]}))
	return ContentSet.new("sample_animals", "Beispieltiere", roles, groups)
