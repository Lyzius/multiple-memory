## Entry point for the headless game server (command line: see ServerCli):
##   godot --headless --path . --script res://server/main.gd -- --port=9081 --bind=*
extends SceneTree

const DEFAULT_PORT := 9081
## Whoever knows this value may change the public set catalog from the set
## editor. Read from the environment, not the command line, so it shows up
## neither in the process list nor in the repo. Unset = uploads disabled.
const ADMIN_TOKEN_ENV := "HOLIDAY_MEMORY_ADMIN_TOKEN"

var _server: MemoryGameServer

func _initialize() -> void:
	var options := ServerCli.parse(DEFAULT_PORT)
	var admin_token := OS.get_environment(ADMIN_TOKEN_ENV)
	# First start of this server: the example set becomes one of its own -
	# from then on changeable and deletable through the set editor like
	# every other set here.
	ContentLibrary.seed_examples(ContentLibrary.SERVER_DIR)
	var no_extra_sets: Array[ContentSet] = []
	_server = MemoryGameServer.new(no_extra_sets, admin_token, ContentLibrary.SERVER_DIR)
	var set_count: int = _server.memory_rooms.get_content_sets().size()
	if set_count == 0:
		push_error("No memory sets found - the server cannot start any game without at least one.")
	var err := _server.start(options["port"], options["bind_address"])
	if err != OK:
		push_error("Failed to listen on port %d (error %d)" % [options["port"], err])
		quit(1)
		return

	print("Holiday Memory server listening on port %d (%d memory set(s) loaded, set uploads %s)" % [options["port"], set_count, "enabled" if admin_token != "" else "disabled"])

## SceneTree's own per-frame hook, so the server keeps polling for as long
## as the process runs. Returning false keeps the main loop going.
func _process(_delta: float) -> bool:
	if _server != null:
		_server.poll()
	return false
