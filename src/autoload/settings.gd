extends Node
## Persistent game settings: default Maximized window, Fullscreen <-> Windowed
## state memory (preserving Maximized state across fullscreen toggles),
## locale, helper, SFX, BGM, voice, and discard shake (default OFF).

signal settings_changed

const CFG_PATH := "user://settings.cfg"

var fullscreen: bool = false
var was_maximized: bool = true
var locale: String = "zh_CN"
var helper_enabled: bool = true
var sound_enabled: bool = true
var bgm_enabled: bool = true
var voice_enabled: bool = true
var discard_shake_enabled: bool = false
var ai_speed_fast: bool = false

func _ready() -> void:
	load_settings()
	I18n.set_locale(locale)
	if not DisplayServer.get_name().to_lower().contains("headless"):
		apply_display()

func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(CFG_PATH) != OK:
		return
	fullscreen = bool(cfg.get_value("display", "fullscreen", false))
	was_maximized = bool(cfg.get_value("display", "was_maximized", true))
	locale = str(cfg.get_value("general", "locale", "zh_CN"))
	helper_enabled = bool(cfg.get_value("gameplay", "helper_enabled", true))
	sound_enabled = bool(cfg.get_value("audio", "sound_enabled", true))
	bgm_enabled = bool(cfg.get_value("audio", "bgm_enabled", true))
	voice_enabled = bool(cfg.get_value("audio", "voice_enabled", true))
	discard_shake_enabled = bool(cfg.get_value("gameplay", "discard_shake_enabled", false))
	ai_speed_fast = bool(cfg.get_value("gameplay", "ai_speed_fast", false))

func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("display", "fullscreen", fullscreen)
	cfg.set_value("display", "was_maximized", was_maximized)
	cfg.set_value("general", "locale", I18n.current_locale)
	cfg.set_value("gameplay", "helper_enabled", helper_enabled)
	cfg.set_value("audio", "sound_enabled", sound_enabled)
	cfg.set_value("audio", "bgm_enabled", bgm_enabled)
	cfg.set_value("audio", "voice_enabled", voice_enabled)
	cfg.set_value("gameplay", "discard_shake_enabled", discard_shake_enabled)
	cfg.set_value("gameplay", "ai_speed_fast", ai_speed_fast)
	cfg.save(CFG_PATH)
	settings_changed.emit()

func apply_display() -> void:
	var root_win := get_tree().root
	if root_win == null:
		return
	# Automatically renders & adapts crisp 960x540 viewport to any window/screen size
	root_win.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	root_win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	root_win.content_scale_stretch = Window.CONTENT_SCALE_STRETCH_FRACTIONAL

	if fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
	else:
		var cur_mode := DisplayServer.window_get_mode()
		var leaving_fs := (
			cur_mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
			or cur_mode == DisplayServer.WINDOW_MODE_FULLSCREEN
		)
		if was_maximized:
			if leaving_fs:
				# Two-step restore ensures Wayland/KWin & X11 reliably re-maximize after leaving fullscreen
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
				_restore_maximized_deferred.call_deferred()
			elif cur_mode != DisplayServer.WINDOW_MODE_MAXIMIZED:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)
		else:
			if leaving_fs or cur_mode == DisplayServer.WINDOW_MODE_MAXIMIZED:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)

func _restore_maximized_deferred() -> void:
	await get_tree().process_frame
	if not fullscreen and was_maximized:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)

func set_fullscreen(enabled: bool) -> void:
	if fullscreen == enabled:
		return
	if enabled:
		# Remember whether user was maximized right before entering fullscreen
		var cur_mode := DisplayServer.window_get_mode()
		if cur_mode == DisplayServer.WINDOW_MODE_MAXIMIZED:
			was_maximized = true
		elif cur_mode == DisplayServer.WINDOW_MODE_WINDOWED:
			was_maximized = false
	fullscreen = enabled
	if not DisplayServer.get_name().to_lower().contains("headless"):
		apply_display()
	save_settings()
