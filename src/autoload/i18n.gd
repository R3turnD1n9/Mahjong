extends Node
## Multi-language localization manager supporting zh_CN, en, ja, zh_TW
## with dynamic Ark Pixel 12px font switching.

signal locale_changed(locale_code: String)

const SUPPORTED_LOCALES: Array[String] = ["zh_CN", "zh_TW", "en", "ja"]

const FONT_PATHS := {
	"zh_CN": "res://assets/fonts/fusion-pixel-12px-proportional-zh_hans.ttf",
	"en": "res://assets/fonts/fusion-pixel-12px-proportional-latin.ttf",
	"ja": "res://assets/fonts/fusion-pixel-12px-proportional-ja.ttf",
	"zh_TW": "res://assets/fonts/fusion-pixel-12px-proportional-zh_tw.ttf",
}

var current_locale: String = "zh_CN"
var _catalogs: Dictionary = {}
var _fonts: Dictionary = {}
var _ui_theme: Theme = null

func _ready() -> void:
	_load_all_catalogs()
	_load_fonts()
	_build_theme()
	_sync_window_title()

func _load_all_catalogs() -> void:
	for code in SUPPORTED_LOCALES:
		var path := "res://data/i18n/%s.json" % code
		if not FileAccess.file_exists(path):
			push_warning("I18n missing catalog: " + path)
			_catalogs[code] = {}
			continue
		var txt := FileAccess.get_file_as_string(path)
		var parsed = JSON.parse_string(txt)
		if typeof(parsed) == TYPE_DICTIONARY:
			_catalogs[code] = parsed
		else:
			push_error("I18n failed to parse JSON: " + path)
			_catalogs[code] = {}

func _load_fonts() -> void:
	for code in SUPPORTED_LOCALES:
		var path: String = FONT_PATHS.get(code, "")
		if path != "" and ResourceLoader.exists(path):
			_fonts[code] = load(path)
		else:
			var abs_path := ProjectSettings.globalize_path(path)
			if FileAccess.file_exists(abs_path):
				var ff := FontFile.new()
				ff.load_dynamic_font(abs_path)
				ff.antialiasing = TextServer.FONT_ANTIALIASING_NONE
				ff.hinting = TextServer.HINTING_NONE
				ff.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
				_fonts[code] = ff

func _build_theme() -> void:
	_ui_theme = Theme.new()
	_ui_theme.default_font_size = 12
	_apply_font_to_theme()

func _apply_font_to_theme() -> void:
	if _ui_theme == null:
		return
	var f: Font = get_font(current_locale)
	if f != null:
		_ui_theme.default_font = f

func get_theme() -> Theme:
	if _ui_theme == null:
		_build_theme()
	return _ui_theme

func get_font(locale_code: String = "") -> Font:
	var code := current_locale if locale_code == "" else locale_code
	if _fonts.has(code):
		return _fonts[code]
	if _fonts.has("zh_CN"):
		return _fonts["zh_CN"]
	return null

func _sync_window_title() -> void:
	if not DisplayServer.get_name().to_lower().contains("headless"):
		DisplayServer.window_set_title(t("game_title"))

func set_locale(code: String) -> void:
	if code not in SUPPORTED_LOCALES:
		push_warning("Unsupported locale: " + code)
		return
	if current_locale == code:
		_sync_window_title()
		return
	current_locale = code
	_apply_font_to_theme()
	_sync_window_title()
	locale_changed.emit(current_locale)

func cycle_locale() -> String:
	var idx := SUPPORTED_LOCALES.find(current_locale)
	var next_code := SUPPORTED_LOCALES[(idx + 1) % SUPPORTED_LOCALES.size()]
	set_locale(next_code)
	return next_code

func t(key: String, params: Dictionary = {}) -> String:
	var cat: Dictionary = _catalogs.get(current_locale, {})
	var text: String = ""
	if cat.has(key):
		text = str(cat[key])
	elif _catalogs.has("en") and _catalogs["en"].has(key):
		text = str(_catalogs["en"][key])
	else:
		text = key
	if not params.is_empty():
		for k in params.keys():
			text = text.replace("{" + str(k) + "}", str(params[k]))
	return text

func pick_localized(dict_value: Dictionary, fallback: String = "") -> String:
	if dict_value.has(current_locale):
		return str(dict_value[current_locale])
	if dict_value.has("en"):
		return str(dict_value["en"])
	if dict_value.has("zh_CN"):
		return str(dict_value["zh_CN"])
	for v in dict_value.values():
		return str(v)
	return fallback
