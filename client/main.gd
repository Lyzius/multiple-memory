## Multiple Memory as an app of its own: MultipleMemoryApp (addons/
## multiple_memory) on this app's server.
extends MultipleMemoryApp

## wss:// through the nginx reverse proxy in front of the hosted server
## (TLS via Let's Encrypt, domain via DuckDNS - see tools/deploy/). The
## web build needs it: an https page may not open a plain ws:// socket.
## For a server on this machine or in the LAN start the client with
## `-- --server=ws://localhost:9081`.
const DEFAULT_SERVER_URL := "wss://multiple-memory.duckdns.org/ws"
## Only for the small line at the bottom of the start screen.
const DISPLAY_SERVER_URL := "https://multiple-memory.duckdns.org/"

func _configure() -> void:
	super()
	default_server_url = DEFAULT_SERVER_URL
	display_server_url = DISPLAY_SERVER_URL
