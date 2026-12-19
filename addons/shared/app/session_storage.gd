## Remembers a seat (reconnect token + server address) across a full page
## reload, in the browser's sessionStorage - so a player whose phone locked
## its screen (killing the WebSocket) gets back into their game.
##
## sessionStorage, not localStorage: localStorage is shared by every tab of
## the same origin, so a second lobby in another tab would overwrite the
## first tab's token and the first tab would later resume the wrong seat.
## sessionStorage is per tab, but survives a reload of that same tab.
##
## Web only: a native build has no such "the page went away" case.
class_name SessionStorage
extends RefCounted

## key: one per game, so two games on one origin keep their own seats.
static func save(key: String, token: String, server_url: String) -> void:
	if not OS.has_feature("web") or token == "":
		return
	var payload: String = "%s|%s" % [token, server_url]
	JavaScriptBridge.eval("sessionStorage.setItem(%s, %s)" % [JSON.stringify(key), JSON.stringify(payload)], true)

## {} if nothing is saved (or not on the web), else {"token", "server_url"}.
static func load(key: String) -> Dictionary:
	if not OS.has_feature("web"):
		return {}
	var raw = JavaScriptBridge.eval("sessionStorage.getItem(%s)" % JSON.stringify(key), true)
	if typeof(raw) != TYPE_STRING or raw == "":
		return {}
	var sep: int = raw.find("|")
	if sep == -1:
		return {}
	return {"token": raw.substr(0, sep), "server_url": raw.substr(sep + 1)}

static func clear(key: String) -> void:
	if not OS.has_feature("web"):
		return
	JavaScriptBridge.eval("sessionStorage.removeItem(%s)" % JSON.stringify(key), true)
