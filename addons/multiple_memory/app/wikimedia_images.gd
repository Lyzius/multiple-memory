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
## Commons' full-text search is often "too busy" for a while. A term that
## is a file name ("Flag of Sweden.svg") is therefore looked up directly by
## its title, without the search - many at once (prefetch) - and only
## terms that are not, or whose file does not exist, are searched.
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
## without saying for how long - at least five, then longer; a busy search
## often takes a few minutes to free up again.
const RETRY_DELAYS := [5.0, 10.0, 20.0, 30.0, 30.0, 30.0, 30.0, 30.0, 30.0]
## File names looked up in one request.
const TITLES_PER_REQUEST := 50
## Endings of terms that are file names.
const FILE_ENDINGS := ["svg", "png", "jpg", "jpeg", "gif", "webp", "tif", "tiff"]
## Longest pause accepted from a Retry-After header.
const MAX_RETRY_AFTER := 120.0

## A URL or e-mail address Wikimedia may reach whoever runs this at - it
## lifts the request limit. Empty: none is sent.
var contact: String = ""

## term -> result, for this run: the same term is never asked twice.
var _cache: Dictionary = {}
## File-name term -> its thumbnail {"url", "mime"}, or {} if there is no
## such file - from looking the names up (prefetch).
var _files: Dictionary = {}
## Whether a request is on its way - the next one waits for it.
var _busy := false
## Counts cancel() calls: work begun before the latest one stops.
var _epoch := 0

const ERROR_NOT_FOUND := "image_not_found"
const ERROR_NETWORK := "image_download_failed"
const ERROR_CANCELLED := "image_search_cancelled"

## Stops everything on its way at once - requests, waiting to ask again;
## fetch and prefetch begun before return without (more) pictures.
func cancel() -> void:
	_epoch += 1

static func is_file_name(term: String) -> bool:
	return term.strip_edges().get_extension().to_lower() in FILE_ENDINGS

## The search request for a term.
static func search_url(term: String) -> String:
	return _api_url({
		"generator": "search",
		"gsrnamespace": "6",
		"gsrlimit": str(CANDIDATES),
		"gsrsearch": term.strip_edges(),
	})

## The request looking up files by name, without the search.
static func titles_url(file_names: Array) -> String:
	var titles: PackedStringArray = []
	for file_name in file_names:
		titles.append("File:" + str(file_name).strip_edges())
	return _api_url({"titles": "|".join(titles), "redirects": "1"})

static func _api_url(query: Dictionary) -> String:
	var params := {
		"action": "query",
		"format": "json",
		"formatversion": "2",
		# Lets a browser read the answer (the web version).
		"origin": "*",
		"prop": "imageinfo",
		"iiprop": "url|mime|thumbmime",
		"iiurlwidth": str(THUMB_WIDTH),
	}
	params.merge(query)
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
		var thumb := _thumb_of(page)
		if not thumb.is_empty():
			return thumb
	return {}

## The thumbnail of the file looked up for file_name (titles_url), or {}
## if there is no such file or it is no picture. Follows the names Commons
## corrected (spelling, redirects).
static func pick_file(response: Dictionary, file_name: String) -> Dictionary:
	var query: Dictionary = response.get("query", {})
	var title := "File:" + file_name.strip_edges()
	for key in ["normalized", "redirects"]:
		for change in query.get(key, []):
			if str(change.get("from", "")) == title:
				title = str(change.get("to", title))
	for page in query.get("pages", []):
		if str(page.get("title", "")) == title:
			return _thumb_of(page)
	return {}

static func _thumb_of(page: Dictionary) -> Dictionary:
	var infos: Array = page.get("imageinfo", [])
	if infos.is_empty():
		return {}
	var info: Dictionary = infos[0]
	var thumb_mime := str(info.get("thumbmime", ""))
	if not PICTURE_MIMES.has(str(info.get("mime", ""))) or not thumb_mime in ["image/jpeg", "image/png", "image/webp"]:
		return {}
	if str(info.get("thumburl", "")) == "":
		return {}
	return {"url": info["thumburl"], "mime": thumb_mime}

## Looks up all terms that are file names, TITLES_PER_REQUEST at a time, so
## fetching them needs no search. Optional - fetch looks a single one up
## itself.
func prefetch(terms: Array) -> void:
	var names: Array = []
	for term in terms:
		var name := str(term).strip_edges()
		if is_file_name(name) and not _files.has(name) and not names.has(name):
			names.append(name)
	var epoch := _epoch
	for start in range(0, names.size(), TITLES_PER_REQUEST):
		var chunk := names.slice(start, start + TITLES_PER_REQUEST)
		var body := await _download(titles_url(chunk), true, epoch)
		if epoch != _epoch:
			return
		var parsed = JSON.parse_string(body.get_string_from_utf8()) if not body.is_empty() else null
		if not parsed is Dictionary:
			continue
		for name in chunk:
			_files[name] = pick_file(parsed, name)

## {"image": {"format", "data"}} or {"error": ERROR_* / ContentImages'}.
func fetch(term: String) -> Dictionary:
	term = term.strip_edges()
	if term == "":
		return {"error": ERROR_NOT_FOUND}
	if _cache.has(term):
		return _cache[term]
	var epoch := _epoch
	var result := await _fetch_uncached(term, epoch)
	if epoch != _epoch:
		return {"error": ERROR_CANCELLED}
	if result.get("error", "") != ERROR_NETWORK:
		_cache[term] = result
	return result

func _fetch_uncached(term: String, epoch: int) -> Dictionary:
	var thumb: Dictionary = {}
	if is_file_name(term):
		if not _files.has(term):
			await prefetch([term])
			if epoch != _epoch:
				return {"error": ERROR_CANCELLED}
		thumb = _files.get(term, {})
	if thumb.is_empty():
		# Not a file name, or no such file: search, a file name without its
		# ending.
		var search := await _download(search_url(term.get_basename() if is_file_name(term) else term), true, epoch)
		var parsed = JSON.parse_string(search.get_string_from_utf8()) if not search.is_empty() else null
		if not parsed is Dictionary:
			return {"error": ERROR_NETWORK}
		thumb = pick_thumbnail(parsed)
	if thumb.is_empty():
		return {"error": ERROR_NOT_FOUND}
	var bytes := await _download(thumb["url"], false, epoch)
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
## being asked to slow down too. Empty at once when cancel() is called
## after epoch was taken.
func _download(url: String, is_api: bool, epoch: int) -> PackedByteArray:
	while _busy:
		if epoch != _epoch:
			return PackedByteArray()
		await get_tree().process_frame
	_busy = true
	var body := PackedByteArray()
	for attempt in range(RETRY_DELAYS.size() + 1):
		if epoch != _epoch:
			break
		var response := await _request(url, epoch)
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
		var until := Time.get_ticks_msec() + int(delay * 1000.0)
		while Time.get_ticks_msec() < until and epoch == _epoch:
			await get_tree().process_frame
	_busy = false
	if epoch != _epoch:
		return PackedByteArray()
	return body

## {"code": HTTP status (0 on no answer), "body", "retry_after": seconds or 0}.
## Given up at once when cancel() is called after epoch was taken.
func _request(url: String, epoch: int) -> Dictionary:
	var request := HTTPRequest.new()
	request.timeout = TIMEOUT_SECONDS
	add_child(request)
	var agent := user_agent()
	if request.request(url, PackedStringArray(["User-Agent: " + agent, "Api-User-Agent: " + agent])) != OK:
		request.queue_free()
		return {"code": 0, "body": PackedByteArray(), "retry_after": 0.0}
	var answer: Array = []
	request.request_completed.connect(func(result: int, code: int, headers: PackedStringArray, body: PackedByteArray):
		answer.append_array([result, code, headers, body]))
	while answer.is_empty() and epoch == _epoch:
		await get_tree().process_frame
	if answer.is_empty():
		request.cancel_request()
		request.queue_free()
		return {"code": 0, "body": PackedByteArray(), "retry_after": 0.0}
	var result: Array = answer
	request.queue_free()
	var retry_after := 0.0
	for header in result[2]:
		if str(header).to_lower().begins_with("retry-after:"):
			retry_after = str(header).get_slice(":", 1).strip_edges().to_float()
	var code: int = result[1] if result[0] == HTTPRequest.RESULT_SUCCESS else 0
	return {"code": code, "body": result[3], "retry_after": retry_after}
