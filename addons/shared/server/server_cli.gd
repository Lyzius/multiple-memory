## The command line every game server shares:
##   godot --headless --path . --script res://server/main.gd -- --port=9080 --bind=*
## --port= and --bind= are both optional. No hosting logic lives here or
## anywhere else in a game's project on purpose: the process only ever
## binds a local address/port - whether that ends up reachable via
## localhost, LAN, a tunnel or a public address is outside its concern.
class_name ServerCli
extends RefCounted

const PORT_ARGUMENT := "--port="
const BIND_ADDRESS_ARGUMENT := "--bind="

## Returns {"port": int, "bind_address": String} from the arguments after
## "--", falling back to the given defaults.
static func parse(default_port: int, default_bind_address: String = "*") -> Dictionary:
	var options := {"port": default_port, "bind_address": default_bind_address}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(PORT_ARGUMENT):
			options["port"] = int(arg.substr(PORT_ARGUMENT.length()))
		elif arg.begins_with(BIND_ADDRESS_ARGUMENT):
			options["bind_address"] = arg.substr(BIND_ADDRESS_ARGUMENT.length())
	return options
