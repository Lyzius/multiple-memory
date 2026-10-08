## CLI entry point for the headless game server:
##   godot --headless --path . --script res://server/main.gd -- --port=9081 --bind=*
extends SceneTree

const DEFAULT_PORT := 9081
const DEFAULT_BIND := "*"

var _server: GameServer

func _initialize() -> void:
	var port := DEFAULT_PORT
	var bind := DEFAULT_BIND
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			port = int(arg.substr(7))
		elif arg.begins_with("--bind="):
			bind = arg.substr(7)

	var content_sets := ContentLoader.load_all()
	if content_sets.is_empty():
		push_error("No content sets found under assets/content/ - the server cannot start any game without at least one.")

	_server = GameServer.new(content_sets)
	var err := _server.start(port, bind)
	if err != OK:
		push_error("Failed to listen on port %d (error %d)" % [port, err])
		quit(1)
		return

	print("Holiday Memory server listening on port %d (%d content set(s) loaded)" % [port, content_sets.size()])

## Overriding SceneTree's own per-frame hook, so the server keeps polling
## every frame for as long as the process runs - must call up to the
## engine's own processing first, or normal node/signal/timer handling
## breaks.
func _process(delta: float) -> bool:
	var should_quit: bool = super._process(delta)
	if _server != null:
		_server.poll()
	return should_quit
