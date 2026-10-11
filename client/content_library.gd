## Where this app keeps content sets, per role of the running process:
##
##   BUNDLED_DIR  shipped with the project - on a client and on the server
##   LOCAL_DIR    this device's own, private sets (written by the set
##                editor) - playable locally, and online for a lobby this
##                player hosts, but never listed for anyone else
##   SERVER_DIR   sets uploaded to a server through the set editor - public:
##                every lobby's host can pick them
##
## The file format and all reading/writing are ContentLoader's (game
## package); this only knows the places.
class_name ContentLibrary
extends RefCounted

const BUNDLED_DIR := "res://assets/content/"
const LOCAL_DIR := "user://content/"
const SERVER_DIR := "user://server_content/"

## How a private set is marked wherever it is listed next to public ones.
const PRIVATE_NAME_FORMAT := "%s (privat)"

static func load_bundled() -> Array[ContentSet]:
	return ContentLoader.load_all(BUNDLED_DIR)

static func load_local() -> Array[ContentSet]:
	return ContentLoader.load_all(LOCAL_DIR)
