class_name TileAtlas
extends RefCounted
## Cached loader for Hi-Bit pixel mahjong tile textures (hand 44x62, table 28x38, riichi stick).

static var _hand_cache: Dictionary = {}
static var _table_cache: Dictionary = {}
static var _riichi_stick: Texture2D = null

static func get_hand_tex(tile_id: int, aka_enabled: bool = true) -> Texture2D:
	var code := MahjongTile.code_of(tile_id, aka_enabled)
	return get_hand_tex_by_code(code)

static func get_hand_tex_by_code(code: String) -> Texture2D:
	if _hand_cache.has(code):
		return _hand_cache[code]
	var tex := _load_tex("res://assets/tiles/hand/%s.png" % code)
	_hand_cache[code] = tex
	return tex

static func get_table_tex(tile_id: int, aka_enabled: bool = true) -> Texture2D:
	var code := MahjongTile.code_of(tile_id, aka_enabled)
	return get_table_tex_by_code(code)

static func get_table_tex_by_code(code: String) -> Texture2D:
	if _table_cache.has(code):
		return _table_cache[code]
	var tex := _load_tex("res://assets/tiles/table/%s.png" % code)
	_table_cache[code] = tex
	return tex

static func get_riichi_stick_tex() -> Texture2D:
	if _riichi_stick == null:
		_riichi_stick = _load_tex("res://assets/tiles/riichi_stick.png")
	return _riichi_stick

static func _load_tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var r = load(path)
		if r is Texture2D:
			return r
	var abs_p := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(abs_p):
		var img := Image.load_from_file(abs_p)
		if img != null:
			return ImageTexture.create_from_image(img)
	return null
