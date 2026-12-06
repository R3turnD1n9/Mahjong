class_name VfxOverlay
extends Control
## M2 Hi-Bit pixel VFX layer for Neon Mahjong Parlor:
##   - Character-themed particle signatures (amber_sparks, cyan_grid, sakura_neon, crimson_butterfly)
##   - Animated neon speedlines & expressive Half-Body Character Cut-ins
##   - Full-screen Mangan / Haneman / Baiman / Sanbaiman / Yakuman celebration bursts
##   - Screen micro-shake controller & Call Flash Banners

var _particles: Array[Dictionary] = []
var _speedlines: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()

var _cutin_root: Control
var _cutin_band: ColorRect
var _cutin_top_line: ColorRect
var _cutin_bot_line: ColorRect
var _cutin_portrait: TextureRect
var _cutin_headline: Label
var _cutin_rank_badge: Label
var _cutin_line: Label
var _cutin_tween: Tween = null
var _cutin_active: bool = false
var _cutin_time: float = 0.0
var _cutin_accent: Color = NeonStyle.NEON_AMBER

var _banner_panel: PanelContainer
var _banner_lbl: Label
var _banner_tween: Tween = null

var _shake_target: Control = null
var _shake_time: float = 0.0
var _shake_strength: float = 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_rng.randomize()
	_build_overlays()

func set_shake_target(target: Control) -> void:
	_shake_target = target

func trigger_shake(strength: float = 4.0, duration: float = 0.16) -> void:
	_shake_strength = maxf(_shake_strength, strength)
	_shake_time = maxf(_shake_time, duration)

func clear_active_fx() -> void:
	if _cutin_tween != null and _cutin_tween.is_valid():
		_cutin_tween.kill()
	_cutin_active = false
	_speedlines.clear()
	if _cutin_root != null:
		_cutin_root.visible = false
	if _banner_tween != null and _banner_tween.is_valid():
		_banner_tween.kill()
	if _banner_panel != null:
		_banner_panel.visible = false
	_particles.clear()
	_shake_time = 0.0
	_shake_strength = 0.0
	if _shake_target != null:
		_shake_target.position = Vector2.ZERO
	queue_redraw()

func spawn_burst(origin: Vector2, color_a: Color, color_b: Color = Color.WHITE, count: int = 24, speed: float = 130.0) -> void:
	spawn_themed_burst(origin, "amber_sparks", color_a, color_b, count, speed)

func spawn_themed_burst(
	origin: Vector2, vfx_theme: String, color_a: Color, color_b: Color = Color.WHITE,
	count: int = 28, speed: float = 150.0
) -> void:
	for _i in range(count):
		var ang := _rng.randf_range(0.0, TAU)
		var spd := _rng.randf_range(speed * 0.30, speed)
		var shape := "square"
		var grav := 65.0
		var drag := 0.94
		var sz := _rng.randi_range(2, 5)
		match vfx_theme:
			"cyan_grid":
				shape = "hollow" if _rng.randf() < 0.5 else "bolt"
				grav = 10.0
				drag = 0.92
				sz = _rng.randi_range(4, 7)
			"sakura_neon":
				shape = "petal"
				grav = 26.0
				drag = 0.96
				sz = _rng.randi_range(3, 5)
			"crimson_butterfly":
				shape = "diamond"
				grav = -18.0 # floats gently upward!
				drag = 0.95
				sz = _rng.randi_range(3, 6)
			"azure_rune":
				shape = "hollow" if _rng.randf() < 0.45 else "star"
				grav = -12.0
				drag = 0.94
				sz = _rng.randi_range(4, 7)
			"bass_pulse":
				shape = "note" if _rng.randf() < 0.55 else "bar"
				grav = 18.0
				drag = 0.93
				sz = _rng.randi_range(3, 5)
			"chaos_neko":
				shape = "paw" if _rng.randf() < 0.45 else ("star" if _rng.randf() < 0.7 else "diamond")
				grav = -22.0
				drag = 0.94
				sz = _rng.randi_range(4, 6)
			"moonlit_lace":
				shape = "diamond" if _rng.randf() < 0.55 else "petal"
				grav = 14.0
				drag = 0.95
				sz = _rng.randi_range(3, 6)
			_: # amber_sparks
				shape = "star" if _rng.randf() < 0.4 else "square"
				grav = 75.0
				drag = 0.93

		var life := _rng.randf_range(0.45, 0.95)
		_particles.append({
			"pos": origin + Vector2(_rng.randf_range(-10.0, 10.0), _rng.randf_range(-10.0, 10.0)),
			"vel": Vector2(cos(ang), sin(ang)) * spd,
			"life": life,
			"max_life": life,
			"size": sz,
			"col": color_a if _rng.randf() < 0.62 else color_b,
			"shape": shape,
			"grav": grav,
			"drag": drag,
			"phase": _rng.randf_range(0.0, TAU),
		})

func show_call_banner(text: String, accent: Color, pos_hint: Vector2 = Vector2(480, 235)) -> void:
	if _banner_tween != null and _banner_tween.is_valid():
		_banner_tween.kill()
	_banner_lbl.text = text
	_banner_lbl.add_theme_color_override("font_color", accent.lightened(0.2))
	_banner_panel.add_theme_stylebox_override("panel", NeonStyle.panel(accent, Color("#0a0f1d", 0.94), 2, 8))
	_banner_panel.visible = true
	_banner_panel.modulate = Color(1, 1, 1, 0)
	_banner_panel.scale = Vector2(1.28, 1.28)
	_banner_panel.position = pos_hint - Vector2(82, 24)
	_banner_panel.pivot_offset = Vector2(82, 24)

	_banner_tween = create_tween()
	_banner_tween.set_parallel(true)
	_banner_tween.tween_property(_banner_panel, "modulate:a", 1.0, 0.08)
	_banner_tween.tween_property(_banner_panel, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_banner_tween.chain().tween_interval(0.55)
	_banner_tween.tween_property(_banner_panel, "modulate:a", 0.0, 0.18)
	_banner_tween.finished.connect(func(): _banner_panel.visible = false)

func show_cutin(
	profile: CharacterProfile, headline: String, quote: String,
	duration: float = 1.05, rank_badge: String = "", is_grand: bool = false
) -> void:
	if profile == null:
		return
	if _cutin_tween != null and _cutin_tween.is_valid():
		_cutin_tween.kill()

	var accent := profile.accent_color
	_cutin_accent = accent
	_cutin_active = true
	_cutin_time = 0.0

	_cutin_band.color = Color(accent.r * 0.16 + 0.04, accent.g * 0.16 + 0.05, accent.b * 0.16 + 0.09, 0.95)
	_cutin_top_line.color = accent
	_cutin_bot_line.color = profile.secondary_color
	_cutin_portrait.texture = profile.portrait_half
	_cutin_headline.text = headline
	_cutin_headline.add_theme_color_override("font_color", accent.lightened(0.18))
	_cutin_rank_badge.text = rank_badge
	_cutin_rank_badge.visible = (rank_badge != "")
	_cutin_rank_badge.add_theme_color_override("font_color", NeonStyle.NEON_AMBER if not is_grand else Color("#fff3a0"))
	_cutin_line.text = quote

	_cutin_root.visible = true
	_cutin_root.modulate = Color(1, 1, 1, 1)
	_cutin_band.scale = Vector2(1.0, 0.04)
	_cutin_portrait.position = Vector2(96, -12)
	_cutin_portrait.scale = Vector2(1.12, 1.12) if is_grand else Vector2.ONE
	_cutin_headline.position = Vector2(470, 20)

	# Spawn racing neon speedlines inside the Cut-in band
	_speedlines.clear()
	var line_cnt := 22 if is_grand else 12
	for _i in range(line_cnt):
		_speedlines.append({
			"x": _rng.randf_range(0.0, 960.0),
			"y": _rng.randf_range(198.0, 306.0),
			"w": _rng.randf_range(40.0, 140.0),
			"spd": _rng.randf_range(480.0, 920.0),
			"col": accent if _rng.randf() < 0.6 else profile.secondary_color,
		})

	# Character-themed burst (multi-wave fireworks for Mangan+ / Yakuman!)
	var p_cnt := 58 if is_grand else 34
	spawn_themed_burst(Vector2(260, 250), profile.vfx_theme, accent, profile.secondary_color, p_cnt, 230.0 if is_grand else 190.0)
	if is_grand:
		spawn_themed_burst(Vector2(680, 220), profile.vfx_theme, profile.secondary_color, Color.WHITE, 42, 240.0)
		trigger_shake(6.5, 0.30)
	else:
		trigger_shake(4.5, 0.20)

	_cutin_tween = create_tween()
	_cutin_tween.set_parallel(true)
	_cutin_tween.tween_property(_cutin_band, "scale:y", 1.0, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_cutin_tween.tween_property(_cutin_portrait, "position:x", 176.0, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_cutin_tween.tween_property(_cutin_headline, "position:x", 356.0, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_cutin_tween.chain().tween_interval(duration)
	_cutin_tween.tween_property(_cutin_root, "modulate:a", 0.0, 0.22)
	_cutin_tween.finished.connect(func():
		_cutin_root.visible = false
		_cutin_active = false
		_speedlines.clear()
		queue_redraw()
	)

func _build_overlays() -> void:
	_banner_panel = PanelContainer.new()
	_banner_panel.custom_minimum_size = Vector2(164, 48)
	_banner_panel.visible = false
	_banner_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_banner_panel)

	_banner_lbl = Label.new()
	_banner_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	NeonStyle.apply_label(_banner_lbl, 24, Color.WHITE)
	_banner_panel.add_child(_banner_lbl)

	_cutin_root = Control.new()
	_cutin_root.position = Vector2(0, 178)
	_cutin_root.size = Vector2(960, 150)
	_cutin_root.visible = false
	_cutin_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_cutin_root)

	_cutin_band = ColorRect.new()
	_cutin_band.position = Vector2(0, 16)
	_cutin_band.size = Vector2(960, 118)
	_cutin_band.pivot_offset = Vector2(480, 59)
	_cutin_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cutin_root.add_child(_cutin_band)

	_cutin_top_line = ColorRect.new()
	_cutin_top_line.position = Vector2(0, 16)
	_cutin_top_line.size = Vector2(960, 3)
	_cutin_top_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cutin_root.add_child(_cutin_top_line)

	_cutin_bot_line = ColorRect.new()
	_cutin_bot_line.position = Vector2(0, 131)
	_cutin_bot_line.size = Vector2(960, 3)
	_cutin_bot_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cutin_root.add_child(_cutin_bot_line)

	_cutin_portrait = TextureRect.new()
	_cutin_portrait.position = Vector2(176, -12)
	_cutin_portrait.size = Vector2(148, 170)
	_cutin_portrait.pivot_offset = Vector2(74, 85)
	_cutin_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_cutin_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_cutin_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_cutin_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cutin_root.add_child(_cutin_portrait)

	_cutin_headline = Label.new()
	_cutin_headline.position = Vector2(356, 20)
	_cutin_headline.size = Vector2(540, 44)
	NeonStyle.apply_label(_cutin_headline, 36, Color.WHITE)
	_cutin_root.add_child(_cutin_headline)

	_cutin_rank_badge = Label.new()
	_cutin_rank_badge.position = Vector2(358, 66)
	_cutin_rank_badge.size = Vector2(540, 28)
	NeonStyle.apply_label(_cutin_rank_badge, 24, NeonStyle.NEON_AMBER)
	_cutin_rank_badge.visible = false
	_cutin_root.add_child(_cutin_rank_badge)

	_cutin_line = Label.new()
	_cutin_line.position = Vector2(358, 102)
	_cutin_line.size = Vector2(540, 24)
	NeonStyle.apply_label(_cutin_line, 12, NeonStyle.TEXT_MAIN)
	_cutin_root.add_child(_cutin_line)

func _process(delta: float) -> void:
	if _shake_time > 0.0 and _shake_target != null:
		_shake_time -= delta
		if _shake_time <= 0.0:
			_shake_strength = 0.0
			_shake_target.position = Vector2.ZERO
		else:
			_shake_target.position = Vector2(
				roundf(_rng.randf_range(-_shake_strength, _shake_strength)),
				roundf(_rng.randf_range(-_shake_strength, _shake_strength))
			)

	var need_redraw := false
	if _cutin_active:
		_cutin_time += delta
		_cutin_portrait.position.y = -12.0 + sin(_cutin_time * 8.0) * 2.5
		for sl in _speedlines:
			sl["x"] = fmod(float(sl["x"]) + float(sl["spd"]) * delta, 1100.0)
		need_redraw = true

	if not _particles.is_empty():
		var alive: Array[Dictionary] = []
		for p in _particles:
			p["life"] -= delta
			if p["life"] > 0.0:
				var shape: String = p["shape"]
				if shape == "petal":
					p["vel"].x += sin(float(p["phase"]) + float(p["life"]) * 8.0) * 60.0 * delta
				p["pos"] += p["vel"] * delta
				p["vel"] *= float(p["drag"])
				p["vel"].y += float(p["grav"]) * delta
				alive.append(p)
		_particles = alive
		need_redraw = true

	if need_redraw:
		queue_redraw()

func _draw() -> void:
	# Racing neon speedlines during Cut-in
	if _cutin_active:
		for sl in _speedlines:
			var c: Color = sl["col"]
			c.a = 0.28 * _cutin_root.modulate.a
			var sx := float(sl["x"]) - 140.0
			draw_rect(Rect2(floorf(sx), floorf(float(sl["y"])), float(sl["w"]), 2.0), c)

	# Character-themed pixel particles
	for p in _particles:
		var alpha := clampf(float(p["life"]) / float(p["max_life"]), 0.0, 1.0)
		var col: Color = p["col"]
		col.a = alpha
		var sz: int = p["size"]
		var pos: Vector2 = p["pos"]
		var px := floorf(pos.x)
		var py := floorf(pos.y)
		var shape: String = p["shape"]
		match shape:
			"hollow":
				draw_rect(Rect2(px, py, sz, sz), col, false, 1.0)
			"bolt":
				draw_rect(Rect2(px, py, 2, sz * 2), col)
			"petal":
				draw_rect(Rect2(px, py, sz, maxi(2, sz - 1)), col)
				draw_rect(Rect2(px + 1, py - 1, maxi(2, sz - 1), 1), col.lightened(0.25))
			"diamond":
				draw_rect(Rect2(px, py - 1, 2, sz), col)
				draw_rect(Rect2(px - 1, py, sz, 2), col)
			"star":
				draw_rect(Rect2(px - sz / 2.0, py, sz, 1), col)
				draw_rect(Rect2(px, py - sz / 2.0, 1, sz), col)
				draw_rect(Rect2(px, py, 2, 2), Color(1, 1, 1, alpha))
			"note":
				draw_rect(Rect2(px, py - sz, 2, sz + 2), col)
				draw_rect(Rect2(px - 2, py + 1, 4, 3), col)
				draw_rect(Rect2(px + 2, py - sz, 3, 2), col.lightened(0.2))
			"bar":
				draw_rect(Rect2(px - sz, py, sz * 2, 2), col)
				draw_rect(Rect2(px - sz + 1, py + 2, sz * 2 - 2, 1), col.lightened(0.25))
			"paw":
				draw_rect(Rect2(px - 2, py, 5, 3), col)
				draw_rect(Rect2(px - 2, py - 2, 1, 1), col.lightened(0.3))
				draw_rect(Rect2(px, py - 3, 1, 1), col.lightened(0.3))
				draw_rect(Rect2(px + 2, py - 2, 1, 1), col.lightened(0.3))
			_:
				draw_rect(Rect2(px, py, sz, sz), col)
