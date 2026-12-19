## Finds a picture for a search term on Wikimedia Commons - free, no
## account, freely licensed pictures - and returns it in the form a set
## keeps its pictures in (ContentImages). Used by the set editor for the
## picture members of groups an AI chat filled in (AiSetPrompt).
##
## Commons limits how often a program may ask: clients that only say what
## they are get few requests a minute, those that also give a contact
## (a URL or an e-mail address, see `contact`) many more. Requests are
## therefore made one after another, never in parallel, and when Commons
## asks to slow down (HTTP 429/503, or an error answer), this waits as long
## as it says - or at least RETRY_DELAYS - and asks again.
##
## A Node, as each request is an HTTPRequest child for its time.
class_name WikimediaImages
extends Node

## Emitted when Commons asked to slow down and this waits before asking
## again.
signal waiting(seconds: float)

const API_URL := "https://commons.wikimedia.org/w/api.php"
const CLIENT_NAME := "MultipleMemorySetEditor/1.0"
const LIBRARY_NAME := "Godot/4"
## Candidates looked at per term: the first one that is a picture wins.
const CANDIDATES := 8
## Thumbnail width asked for - a bit more than ContentImages keeps.
const THUMB_WIDTH := 320
const TIMEOUT_SECONDS := 20.0
## Originals of these types have thumbnails Godot can read.
const PICTURE_MIMES := ["image/jpeg", "image/png", "image/webp", "image/svg+xml", "image/tiff", "image/gif"]

## Pauses before asking again, in seconds, when Commons asks to slow down
## without saying for how long - at least five, then doubling.
const RETRY_DELAYS := [5.0, 10.0, 20.0, 40.0]
## Longest pause accepted from a Retry-After header.
const MAX_RETRY_AFTER := 120.0

## A URL or e-mail address Wikimedia may reach whoever runs this at - it
## lifts the request limit. Empty: none is sent.
var contact: String = ""

## term -> result, for this run: the same term is never asked twice.
var _cache: Dictionary = {}
## Whether a request is on its way - the next one waits for it.
var _busy := false

const ERROR_NOT_FOUND := "image_not_found"
const ERROR_NETWORK := "image_download_failed"

## The search request for a term.
static func search_url(term: String) -> String:
	var params := {
		"action": "query",
		"format": "json",
		"formatversion": "2",
		"generator": "search",
		"gsrnamespace": "6",
		"gsrlimit": str(CANDIDATES),
		"gsrsearch": term.strip_edges(),
		"prop": "imageinfo",
		"iiprop": "url|mime|thumbmime",
		"iiurlwidth": str(THUMB_WIDTH),
	}
	var parts: PackedStringArray = []
	for key in params:
		parts.append("%s=%s" % [key, str(params[key]).uri_encode()])
	return API_URL + "?" + "&".join(parts)

func user_agent() -> String:
	if contact.strip_edges() == "":
		return "%s %s" % [CLIENT_NAME, LIBRARY_NAME]
	return "%s (%s) %s" % [CLIENT_NAME, contact.strip_edges(), LIBRARY_NAME]

## The best search result's thumbnail: {"url", "mime"}, or {} if none of
## them is a picture. Results come in search order ("index").
static func pick_thumbnail(response: Dictionary) -> Dictionary:
	var pages: Array = response.get("query", {}).get("pages", [])
	var sorted := pages.duplicate()
	sorted.sort_custom(func(a, b): return int(a.get("index", 0)) < int(b.get("index", 0)))
	for page in sorted:
		var infos: Array = page.get("imageinfo", [])
		if infos.is_empty():
			continue
		var info: Dictionary = infos[0]
		var thumb_mime := str(info.get("thumbmime", ""))
		if not PICTURE_MIMES.has(str(info.get("mime", ""))) or not thumb_mime in ["image/jpeg", "image/png", "image/webp"]:
			continue
		if str(info.get("thumburl", "")) == "":
			continue
		return {"url": info["thumburl"], "mime": thumb_mime}
	return {}

## {"image": {"format", "data"}} or {"error": ERROR_* / ContentImages'}.
func fetch(term: String) -> Dictionary:
	term = term.strip_edges()
	if term == "":
		return {"error": ERROR_NOT_FOUND}
	if _cache.has(term):
		return _cache[term]
	var result := await _fetch_uncached(term)
	if result.get("error", "") != ERROR_NETWORK:
		_cache[term] = result
	return result

func _fetch_uncached(term: String) -> Dictionary:
	var search := await _download(search_url(term), true)
	var parsed = JSON.parse_string(search.get_string_from_utf8()) if not search.is_empty() else null
	if not parsed is Dictionary:
		return {"error": ERROR_NETWORK}
	var thumb := pick_thumbnail(parsed)
	if thumb.is_empty():
		return {"error": ERROR_NOT_FOUND}
	var bytes := await _download(thumb["url"], false)
	if bytes.is_empty():
		return {"error": ERROR_NETWORK}
	var image := Image.new()
	var loaded: int
	match thumb["mime"]:
		"image/png":
			loaded = image.load_png_from_buffer(bytes)
		"image/webp":
			loaded = image.load_webp_from_buffer(bytes)
		_:
			loaded = image.load_jpg_from_buffer(bytes)
	if loaded != OK or image.is_empty():
		return {"error": "image_not_readable"}
	return ContentImages.from_image(image)

## The response body, or empty if it could not be had. One request at a
## time; asked to slow down, it waits and asks again. is_api: the answer is
## Action API JSON, whose "error" answers (busy, rate limited) count as
## being asked to slow down too.
func _download(url: String, is_api: bool) -> PackedByteArray:
	while _busy:
		await get_tree().process_frame
	_busy = true
	var body := PackedByteArray()
	for attempt in range(RETRY_DELAYS.size() + 1):
		var response := await _request(url)
		var slow_down: bool = response["code"] == 429 or response["code"] == 503
		if response["code"] == 200:
			if not is_api:
				body = response["body"]
				break
			var parsed = JSON.parse_string((response["body"] as PackedByteArray).get_string_from_utf8())
			if parsed is Dictionary and not parsed.has("error"):
				body = response["body"]
				break
			slow_down = true
		if not slow_down or attempt == RETRY_DELAYS.size():
			break
		var delay: float = RETRY_DELAYS[attempt]
		if response["retry_after"] > 0.0:
			delay = minf(maxf(response["retry_after"], delay), MAX_RETRY_AFTER)
		waiting.emit(delay)
		await get_tree().create_timer(delay).timeout
	_busy = false
	return body

## {"code": HTTP status (0 on no answer), "body", "retry_after": seconds or 0}.
func _request(url: String) -> Dictionary:
	var request := HTTPRequest.new()
	request.timeout = TIMEOUT_SECONDS
	add_child(request)
	var agent := user_agent()
	if request.request(url, PackedStringArray(["User-Agent: " + agent, "Api-User-Agent: " + agent])) != OK:
		request.queue_free()
		return {"code": 0, "body": PackedByteArray(), "retry_after": 0.0}
	var result: Array = await request.request_completed
	request.queue_free()
	var retry_after := 0.0
	for header in result[2]:
		if str(header).to_lower().begins_with("retry-after:"):
			retry_after = str(header).get_slice(":", 1).strip_edges().to_float()
	var code: int = result[1] if result[0] == HTTPRequest.RESULT_SUCCESS else 0
	return {"code": code, "body": result[3], "retry_after": retry_after}
