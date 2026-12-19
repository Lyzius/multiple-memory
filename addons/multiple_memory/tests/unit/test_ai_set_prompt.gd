## AiSetPrompt (prompt for an AI chat, reading its answer) and the pure
## part of WikimediaImages (which search result becomes the picture).
extends RefCounted

const TREES := [
	{"type": ContentRole.TYPE_TEXT, "name": "Baum"},
	{"type": ContentRole.TYPE_IMAGE, "name": "Blatt"},
	{"type": ContentRole.TYPE_TEXT, "name": "Merkmal"},
]

func test_member_keys_use_names_and_fill_in_unnamed_ones(t) -> void:
	var columns := [
		{"type": ContentRole.TYPE_TEXT, "name": ""},
		{"type": ContentRole.TYPE_IMAGE, "name": ""},
		{"type": ContentRole.TYPE_IMAGE, "name": "Rinde"},
		{"type": ContentRole.TYPE_TEXT, "name": "Rinde"},
	]
	t.expect_eq(AiSetPrompt.member_keys(columns, true), ["Name", "Bild 1", "Rinde", "Rinde 2"], "unnamed members get what they are, the name member 'Name', and every key is unique")
	t.expect_eq(AiSetPrompt.member_keys(columns, false)[0], "Text 1", "a top text that is a card is numbered like other texts")

func test_prompt_names_members_count_topic_and_existing_groups(t) -> void:
	var prompt := AiSetPrompt.build("heimische Bäume", 12, TREES, true, ["Eiche", " "])
	for part in ["heimische Bäume", "genau 12 neue Gruppen", "\"Baum\": der Name der Gruppe", "\"Blatt\": ein Bild", "Wikimedia Commons", "\"Merkmal\": ein Text", "vollständig, lass sie weg: Eiche", "{\"gruppen\":[{\"Baum\":\"...\",\"Blatt\":\"...\",\"Merkmal\":\"...\"}]}"]:
		t.expect_true(prompt.contains(part), "the prompt must contain '%s'" % part)
	t.expect_true(not AiSetPrompt.build("x", 3, TREES, true).contains("lass sie weg"), "without existing groups nothing is to be left out")

func test_prompt_for_all_groups_and_for_completing_unfinished_ones(t) -> void:
	var prompt := AiSetPrompt.build("EU-Länder", AiSetPrompt.ALL, TREES, true, [], [["Birke", false, ""], ["Linde", true, "Herzblätter"]])
	t.expect_true(prompt.contains("alle Gruppen, die es zu diesem Thema gibt"), "'Alle' asks for the complete list")
	t.expect_true(not prompt.contains("neue Gruppen"), "'Alle' names no number")
	t.expect_true(prompt.contains("fülle die leeren Felder aus"), "unfinished groups are to be completed")
	t.expect_true(prompt.contains("{\"Baum\":\"Birke\",\"Blatt\":\"\",\"Merkmal\":\"\"}"), "an unfinished group shows what it has and what is missing")
	t.expect_true(prompt.contains("{\"Baum\":\"Linde\",\"Merkmal\":\"Herzblätter\"}"), "a picture that is there is not asked for")

func test_parses_an_answer_wrapped_in_prose_and_a_code_block(t) -> void:
	var answer := "Gern! Hier ist das JSON:\n```json\n{\"gruppen\": [{\"Baum\": \"Eiche\", \"Blatt\": \"Quercus robur leaf\", \"Merkmal\": \"Eicheln\"}, {\"baum\": \" Birke \", \"BLATT\": \"Betula pendula leaf\"}]}\n```\nViel Spaß!"
	var parsed := AiSetPrompt.parse(answer, TREES, true)
	t.expect_eq(parsed.get("groups"), [["Eiche", "Quercus robur leaf", "Eicheln"], ["Birke", "Betula pendula leaf", ""]], "keys match regardless of case and spaces, a missing value stays empty")

func test_parses_a_bare_list_and_skips_empty_or_odd_entries(t) -> void:
	var parsed := AiSetPrompt.parse("[{\"Baum\": \"Linde\", \"Merkmal\": 1990}, {}, \"Text\", {\"Baum\": \"\"}]", TREES, true)
	t.expect_eq(parsed.get("groups"), [["Linde", "", "1990"]], "a list of groups is enough, empty entries are left out, whole numbers stay whole")

func test_reports_answers_it_cannot_use(t) -> void:
	t.expect_eq(AiSetPrompt.parse("Keine Ahnung.", TREES, true).get("error"), AiSetPrompt.ERROR_NO_JSON, "text without JSON")
	t.expect_eq(AiSetPrompt.parse("{\"gruppen\": [}", TREES, true).get("error"), AiSetPrompt.ERROR_NO_JSON, "broken JSON")
	t.expect_eq(AiSetPrompt.parse("{\"sets\": []}", TREES, true).get("error"), AiSetPrompt.ERROR_NO_GROUPS, "JSON without groups")
	t.expect_eq(AiSetPrompt.parse("{\"gruppen\": [{\"Baum\": \"\"}]}", TREES, true).get("error"), AiSetPrompt.ERROR_NO_GROUPS, "only empty groups")

func test_wikimedia_takes_the_first_result_that_is_a_picture(t) -> void:
	var response := {"query": {"pages": [
		{"index": 3, "imageinfo": [{"mime": "image/jpeg", "thumbmime": "image/jpeg", "thumburl": "https://x/third.jpg"}]},
		{"index": 1, "imageinfo": [{"mime": "application/pdf", "thumbmime": "image/jpeg", "thumburl": "https://x/first.pdf.jpg"}]},
		{"index": 2, "imageinfo": [{"mime": "image/svg+xml", "thumbmime": "image/png", "thumburl": "https://x/second.png"}]},
	]}}
	t.expect_eq(WikimediaImages.pick_thumbnail(response), {"url": "https://x/second.png", "mime": "image/png"}, "search order counts, documents are skipped, a drawing's PNG thumbnail is fine")
	t.expect_eq(WikimediaImages.pick_thumbnail({}), {}, "no results, no picture")
	t.expect_true(WikimediaImages.search_url("flag of Norway").contains("gsrsearch=flag%20of%20Norway"), "the term must be URL-encoded")

func test_wikimedia_user_agent_carries_the_contact_only_if_given(t) -> void:
	var images := WikimediaImages.new()
	t.expect_eq(images.user_agent(), "MultipleMemorySetEditor/1.0 Godot/4", "without a contact")
	images.contact = " someone@example.org "
	t.expect_eq(images.user_agent(), "MultipleMemorySetEditor/1.0 (someone@example.org) Godot/4", "with a contact")
	images.free()
