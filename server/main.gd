## CLI entry point for the headless game server:
##   godot --headless --path . --script res://server/main.gd -- --port=9081 --bind=*
extends SceneTree

const DEFAULT_PORT := 9081
const DEFAULT_BIND := "*"
## Whoever knows this value may change the public set catalog from the set
## editor. Read from the environment, not the command line, so it shows up
## neither in the process list nor in the repo. Unset = uploads disabled.
const ADMIN_TOKEN_ENV := "HOLIDAY_MEMORY_ADMIN_TOKEN"

var _server: GameServer

func _initialize() -> void:
	var port := DEFAULT_PORT
	var bind := DEFAULT_BIND
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			port = int(arg.substr(7))
		elif arg.begins_with("--bind="):
			bind = arg.substr(7)

	var admin_token := OS.get_environment(ADMIN_TOKEN_ENV)
	# First start of this server: the example set becomes one of its own -
	# from then on changeable and deletable through the set editor like
	# every other set here.
	ContentLibrary.seed_examples(ContentLibrary.SERVER_DIR)
	var no_extra_sets: Array[ContentSet] = []
	_server = GameServer.new(no_extra_sets, admin_token, ContentLibrary.SERVER_DIR)
	var content_sets := _server.room_manager.get_content_sets()
	if content_sets.is_empty():
		push_error("No content sets found - the server cannot start any game without at least one.")
	var err := _server.start(port, bind)
	if err != OK:
		push_error("Failed to listen on port %d (error %d)" % [port, err])
		quit(1)
		return

	print("Holiday Memory server listening on port %d (%d content set(s) loaded, set uploads %s)" % [port, content_sets.size(), "enabled" if admin_token != "" else "disabled"])

## SceneTree's own per-frame hook, so the server keeps polling for as long
## as the process runs. Returning false keeps the main loop going.
func _process(_delta: float) -> bool:
	if _server != null:
		_server.poll()
	return false
