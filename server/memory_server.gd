## Multiple Memory's server: the frame's GameServer for the game, plus its
## catalog of memory sets (MemoryCatalogService).
##
## A player who drops mid-game keeps their seat; their turn passes on
## after a while instead of holding everyone up.
class_name MultipleMemoryServer
extends GameServer

var catalog: ContentCatalog

var _catalog_service: MemoryCatalogService

## initial_sets: sets to offer besides whatever upload_dir holds - what a
## test hands in; the real server keeps all of its sets in upload_dir.
func _init(initial_sets: Array[ContentSet], admin_token: String = "", upload_dir: String = "") -> void:
	catalog = ContentCatalog.new(initial_sets)
	super(GameServer.rooms_of(MultipleMemoryGame.new(), catalog), GameServer.Afk.SKIP_TURN)
	_catalog_service = MemoryCatalogService.new(catalog, admin_token, upload_dir)
	_catalog_service.attach(self)

func _on_extra_message(peer_id: int, message_type: String, data: Dictionary) -> void:
	if not _catalog_service.handle(peer_id, message_type, data):
		super(peer_id, message_type, data)
