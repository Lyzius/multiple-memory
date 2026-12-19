## Fills a set's groups with the help of any AI chat, without an API: the
## set editor copies a prompt (build()) that the player pastes into a chat
## of their choosing - Claude, ChatGPT, Gemini, ... - and the answer, copied
## back, is read by parse(). The answer names a picture member's content by
## a search term; WikimediaImages turns that into a picture.
##
## columns, everywhere here: the set's members as the editor holds them,
## [{"type": ContentRole.TYPE_*, "name": String}], top member first.
## first_is_name: whether the top member names the groups instead of being
## a card.
class_name AiSetPrompt
extends RefCounted

const ANSWER_KEY := "gruppen"
## Also accepted as the answer's list of groups.
const ANSWER_KEY_ALIASES := ["gruppen", "groups", "Gruppen", "Groups"]
const MAX_COUNT := 100
## count for "all groups there are on the topic".
const ALL := -1
## count for "no new groups" - only complete the unfinished ones.
const NONE := 0
## Kept short: a card has little room.
const TEXT_LENGTH_HINT := 30

## The answer's field for a group's level, next to the members' fields.
const DIFFICULTY_KEY := "Schwierigkeit"

const ERROR_NO_JSON := "no_json"
const ERROR_NO_GROUPS := "no_groups"

## The answer's field name for every member, in column order: its own name,
## else what it is ("Name", "Text 2", "Bild 1") - and unique, since the
## answer is matched up by these.
static func member_keys(columns: Array, first_is_name: bool) -> Array:
	var keys: Array = []
	var counts := {ContentRole.TYPE_TEXT: 0, ContentRole.TYPE_IMAGE: 0}
	for i in range(columns.size()):
		var column: Dictionary = columns[i]
		var key: String = str(column.get("name", "")).strip_edges().replace("\"", "'")
		if key == "":
			if i == 0 and first_is_name:
				key = "Name"
			else:
				counts[column["type"]] += 1
				key = "%s %d" % ["Bild" if column["type"] == ContentRole.TYPE_IMAGE else "Text", counts[column["type"]]]
		var unique := key
		var n := 2
		while keys.has(unique):
			unique = "%s %d" % [key, n]
			n += 1
		keys.append(unique)
	return keys

## DIFFICULTY_KEY, or a variation of it if a member is called that.
static func difficulty_key(keys: Array) -> String:
	var key := DIFFICULTY_KEY
	while keys.any(func(other): return _normalized(str(other)) == _normalized(key)):
		key += " (Stufe)"
	return key

## The prompt to paste into an AI chat. existing_names: the groups the set
## already has complete, so the answer brings new ones. incomplete: the
## groups with something missing, one entry per column each - a text, or
## for a picture member whether it has its picture - and after those the
## group's level, so the answer brings them back complete. count: new
## groups wanted; ALL for all there are on the topic, NONE for only
## completing the unfinished ones.
static func build(topic: String, count: int, columns: Array, first_is_name: bool, existing_names: Array = [], incomplete: Array = []) -> String:
	var keys := member_keys(columns, first_is_name)
	var lines: PackedStringArray = []
	lines.append("Ich erstelle ein Memory-Spiel mit Gruppen statt Paaren: Jede Gruppe besteht aus mehreren Karten, die inhaltlich zusammengehören, und wer alle Karten einer Gruppe aufdeckt, hat sie gefunden.")
	lines.append("")
	lines.append("Thema: %s" % topic.strip_edges())
	if count == NONE:
		lines.append("Erstelle keine neuen Gruppen, sondern ergänze nur die unten genannten unvollständigen Gruppen.")
	elif count == ALL:
		lines.append("Erstelle alle Gruppen, die es zu diesem Thema gibt - die vollständige Liste, keine Auswahl (höchstens %d)." % MAX_COUNT)
	else:
		lines.append("Erstelle genau %d neue Gruppen zu diesem Thema." % clampi(count, 1, MAX_COUNT))
	lines.append("")
	lines.append("Jede Gruppe hat diese Felder:")
	for i in range(columns.size()):
		lines.append("- \"%s\": %s" % [keys[i], _describe(columns[i], i == 0 and first_is_name)])
	var level_key := difficulty_key(keys)
	lines.append("- \"%s\": wie schwer die Gruppe für durchschnittliche Erwachsene ist, verglichen mit den anderen Gruppen zum Thema - 1 (leicht, allgemein bekannt), 2 (mittel) oder 3 (schwer, kennen nur wenige)" % level_key)
	lines.append("")
	lines.append("Wichtig:")
	lines.append("- Alle Angaben müssen sachlich stimmen.")
	lines.append("- Die Gruppen sollen sich deutlich voneinander unterscheiden, damit man sie beim Spielen auseinanderhalten kann.")
	lines.append("- Texte auf Deutsch und kurz, möglichst unter %d Zeichen." % TEXT_LENGTH_HINT)
	lines.append("- Bilder: Kennst du den genauen Dateinamen einer passenden Datei auf Wikimedia Commons sicher, gib ihn an, z. B. \"Flag of Sweden.svg\" - das ist am zuverlässigsten. Sonst einen Suchbegriff, so genau, dass das erste Suchergebnis passt: am besten der wissenschaftliche oder englische Name plus das Gesuchte, z. B. \"Quercus robur leaf\". Kein Satz.")
	var names: PackedStringArray = []
	for name in existing_names:
		if str(name).strip_edges() != "":
			names.append(str(name).strip_edges())
	if not names.is_empty():
		lines.append("- Diese Gruppen gibt es schon vollständig, lass sie weg: %s" % ", ".join(names))
	if not incomplete.is_empty():
		lines.append("- Diese Gruppen gibt es schon, aber unvollständig. Gib sie ebenfalls zurück, fülle die leeren Felder aus und lass die vorhandenen Angaben genau so, wie sie sind:")
		for values in incomplete:
			var known := {}
			for i in range(mini(keys.size(), values.size())):
				# A picture that is there already needs nothing from the chat.
				if columns[i]["type"] == ContentRole.TYPE_IMAGE:
					if not values[i]:
						known[keys[i]] = ""
				else:
					known[keys[i]] = str(values[i])
			var level: int = values[keys.size()] if values.size() > keys.size() else GroupDifficulty.NONE
			known[level_key] = level if level != GroupDifficulty.NONE else ""
			lines.append("  " + JSON.stringify(known, "", false))
	lines.append("")
	lines.append("Antworte nur mit JSON in genau dieser Form, ohne Erklärungen davor oder danach:")
	var example := {}
	for key in keys:
		example[key] = "..."
	example[level_key] = 2
	# In the members' order, not sorted.
	lines.append(JSON.stringify({ANSWER_KEY: [example]}, "", false))
	return "\n".join(lines)

## What a field holds - its key already is the member's name.
static func _describe(column: Dictionary, is_name: bool) -> String:
	if is_name:
		return "der Name der Gruppe (Text)"
	if column["type"] == ContentRole.TYPE_IMAGE:
		return "ein Bild - Dateiname oder Suchbegriff auf Wikimedia Commons"
	return "ein Text"

## Reads a chat's answer: {"groups": [[value per column, in column order]],
## "difficulties": [level per group]} or {"error": ERROR_*}. Tolerates what chats add around the JSON - prose,
## a ``` block - and keys that differ only in case or spaces. A value
## missing for a member stays empty; groups without any value are left out.
static func parse(answer: String, columns: Array, first_is_name: bool) -> Dictionary:
	var data = _extract_json(answer)
	if data == null:
		return {"error": ERROR_NO_JSON}
	var list = null
	if data is Array:
		list = data
	elif data is Dictionary:
		for key in ANSWER_KEY_ALIASES:
			if data.has(key) and data[key] is Array:
				list = data[key]
				break
	if list == null:
		return {"error": ERROR_NO_GROUPS}

	var keys := member_keys(columns, first_is_name)
	var level_key := difficulty_key(keys)
	var groups: Array = []
	var difficulties: Array = []
	for entry in list:
		if not entry is Dictionary:
			continue
		var by_key := {}
		for key in entry:
			by_key[_normalized(str(key))] = entry[key]
		var values: Array = []
		var any := false
		for key in keys:
			var value = by_key.get(_normalized(key), "")
			if value is float and value == floorf(value):
				value = int(value)
			var text: String = (str(value) if value != null else "").strip_edges().left(ContentLoader.MAX_TEXT_LENGTH)
			any = any or text != ""
			values.append(text)
		if any:
			groups.append(values)
			difficulties.append(GroupDifficulty.from_value(by_key.get(_normalized(level_key), GroupDifficulty.NONE)))
		if groups.size() >= ContentLoader.MAX_GROUPS:
			break
	if groups.is_empty():
		return {"error": ERROR_NO_GROUPS}
	return {"groups": groups, "difficulties": difficulties}

static func _normalized(key: String) -> String:
	return key.strip_edges().to_lower().replace(" ", "").replace("_", "")

## The JSON value in a text that may hold more than that: from the first
## { or [ to the last } or ].
static func _extract_json(text: String):
	var start := -1
	for i in range(text.length()):
		if text[i] == "{" or text[i] == "[":
			start = i
			break
	if start == -1:
		return null
	var end := maxi(text.rfind("}"), text.rfind("]"))
	if end <= start:
		return null
	var json := JSON.new()
	if json.parse(text.substr(start, end - start + 1)) != OK:
		return null
	return json.data
