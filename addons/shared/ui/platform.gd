## Runtime input-model classification for the client UI. First small piece
## of the "mobile vs. desktop" split (ARCHITECTURE.md "Nächste Schritte"):
## rather than shipping two builds, the one Web build asks at runtime which
## kind of device it's facing and adjusts individual UI details.
##
## "Touch-primär" heißt hier: gesteuert wird per Finger-Tippen, es gibt
## keinen Mauszeiger und damit keinen Hover-Zustand. Alles im Desktop-UI,
## das sich auf Hover verlässt (z. B. die Farbwahl-Liste in
## OnlineLobbyView, die einen Eintrag erst beim Drüberfahren einfärbt),
## braucht dann eine hover-freie Alternative.
class_name Platform
extends RefCounted

## -1 = noch nicht ermittelt, 0 = nein, 1 = ja. Der Wert ändert sich
## während einer Sitzung nicht (das Eingabegerät wechselt nicht mitten im
## Spiel), also einmal bestimmen und merken - besonders im Web-Fall, wo
## jede Abfrage sonst ein JavaScriptBridge.eval wäre.
static var _touch_primary_cache: int = -1

## True auf einem Gerät, das per Touch statt per Maus bedient wird - also
## ohne (verlässlichen) Hover-Zustand.
##
## Im Web-Build (der eigentliche Zielfall) über mehrere Signale
## gleichzeitig: `(any-pointer: coarse)` (ein Zeiger-Eingabegerät ist grob -
## Finger), `navigator.maxTouchPoints > 0` (Touch-Hardware vorhanden) und
## `'ontouchstart' in window`. Ein reines `(hover: none) and (pointer:
## coarse)` hatte am Handy nicht zuverlässig gegriffen. Im Windows-Build
## als Rückfallebene Godots eigene Touchscreen-Abfrage.
static func is_touch_primary() -> bool:
	if _touch_primary_cache == -1:
		_touch_primary_cache = 1 if _detect_touch_primary() else 0
	return _touch_primary_cache == 1

static func _detect_touch_primary() -> bool:
	if OS.has_feature("web"):
		# Return an explicit 1/0 NUMBER, not a JS boolean: JavaScriptBridge.
		# eval() reliably marshals numbers back, but a bare boolean result
		# has come back as null on some builds - which read as "not touch"
		# and was almost certainly why the phone kept looking like desktop.
		var result: Variant = JavaScriptBridge.eval("""
			(window.matchMedia('(any-pointer: coarse)').matches
			 || (navigator.maxTouchPoints || 0) > 0
			 || 'ontouchstart' in window
			 || (navigator.maxTouchPoints === undefined && 'orientation' in window)) ? 1 : 0
		""", true)
		if typeof(result) == TYPE_INT or typeof(result) == TYPE_FLOAT:
			return int(result) == 1
		if typeof(result) == TYPE_BOOL:
			return result
		# eval() gave us nothing usable - fall back to Godot's own probe
		# rather than silently assuming desktop.
		return DisplayServer.is_touchscreen_available()
	return DisplayServer.is_touchscreen_available()
