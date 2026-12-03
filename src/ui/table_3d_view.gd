class_name Table3DView
extends Control
## Dual-style 3D Mahjong Table wrapper supporting live hot-switching between:
##   - "pixel" (default): 1440x810 nearest-neighbor octagonal pixel-art table
##   - "hd":              Native-resolution (up to 4K MSAA 4X) classic rounded-rectangle table
##                        with world-space analytical compact soft shadows

var _active_style: String = ""
var _active_view: TextureRect = null
var _last_state: Dictionary = {}
var _current_hl_type: int = -1

func _ready() -> void:
	position = Vector2.ZERO
	size = Vector2(960, 540)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_table_style(Settings.table_style if Settings != null else "pixel")
	if Settings != null and not Settings.table_style_changed.is_connected(_apply_table_style):
		Settings.table_style_changed.connect(_apply_table_style)

func _exit_tree() -> void:
	if Settings != null and Settings.table_style_changed.is_connected(_apply_table_style):
		Settings.table_style_changed.disconnect(_apply_table_style)

func get_active_style() -> String:
	return _active_style

func _apply_table_style(style_id: String = "") -> void:
	var target := style_id if style_id in Settings.TABLE_STYLES else "pixel"
	if target == _active_style and is_instance_valid(_active_view):
		return
	_active_style = target
	if is_instance_valid(_active_view):
		remove_child(_active_view)
		_active_view.queue_free()
		_active_view = null

	if target == "pixel":
		_active_view = Table3DViewPixel.new()
	else:
		_active_view = Table3DViewHD.new()
	add_child(_active_view)

	if not _last_state.is_empty():
		_active_view.sync_from_state(_last_state)
	if _current_hl_type >= 0:
		_active_view.highlight_tile_type(_current_hl_type)

func sync_from_state(state: Dictionary) -> void:
	_last_state = state.duplicate(true)
	if is_instance_valid(_active_view):
		_active_view.sync_from_state(state)

func highlight_tile_type(tile_type: int) -> void:
	_current_hl_type = tile_type
	if is_instance_valid(_active_view):
		_active_view.highlight_tile_type(tile_type)
