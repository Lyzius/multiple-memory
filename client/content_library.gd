## Where this app keeps content sets, per role of the running process:
##
##   LOCAL_DIR    this device's own, private sets - playable locally, and
##                online for a lobby this player hosts, but never listed
##                for anyone else
##   SERVER_DIR   the sets a server offers - public: every lobby's host can
##                pick them. Filled through the set editor's upload.
##
## There are no fixed, built-in sets. What ships with the project
## (EXAMPLES_DIR) is only copied into a server's sets the first time that
## server starts (see seed_examples()) and is from then on a set like any
## other there: it can be changed, and deleted for good. A device starts
## without sets of its own - it plays the server's, also locally.
##
## The file format and all reading/writing are ContentLoader's (game
## package); this only knows the places.
class_name ContentLibrary
extends RefCounted

const EXAMPLES_DIR := "res://assets/content/"
const LOCAL_DIR := "user://content/"
const SERVER_DIR := "user://server_content/"
## Its presence in a directory means the examples were already copied
## there once - so one that was deleted since does not come back.
const SEEDED_MARKER := ".seeded"

## How a private set is marked wherever it is listed next to public ones.
const PRIVATE_NAME_FORMAT := "%s (privat)"

static func load_local() -> Array[ContentSet]:
	return ContentLoader.load_all(LOCAL_DIR)

## Copies the shipped example sets into `directory`, once per directory.
## A set already there under the same id is left alone.
static func seed_examples(directory: String) -> void:
	if FileAccess.file_exists(directory.path_join(SEEDED_MARKER)):
		return
	DirAccess.make_dir_recursive_absolute(directory)
	for set in ContentLoader.load_all(EXAMPLES_DIR):
		if not FileAccess.file_exists(directory.path_join(set.id + ".json")):
			ContentLoader.save_to_directory(set, directory)
	var marker := FileAccess.open(directory.path_join(SEEDED_MARKER), FileAccess.WRITE)
	if marker != null:
		marker.close()
