extends Control
## Neon Mahjong Parlor Title Screen (v0.2.0 — Vintage Tavern Pixel Art + Clean Centered Menu).
## Matches 1.png layout:
##   - Top centered 3-tile emblem (1m / 7z / 6z), title, subtitle
##   - Centered menu cards: Solo Mode (SOLO), LAN Multiplayer (LAN),
##     Character Select (bottom-left), Settings (bottom-right)
##   - Top-right utility buttons: Game Guide & Stats/Yaku Gallery; bottom-right Quit
##   - Dedicated modals: CharacterSelectModal, SettingsModal, GuideModal, Stats/Yaku Gallery

var _bg_tex: Texture2D = null
var _bg_img: Image = null
var _glow_tex: Texture2D = null
var _bg_time: float = 0.0
var _emblem_rects: Array[Dictionary] = []
var _rain_streaks: Array[Dictionary] = []
var _glass_drops: Array[Dictionary] = []

var _title_lbl: Label
var _subtitle_lbl: Label
var _solo_btn: Button
var _solo_title_lbl: Label
var _solo_sub_lbl: Label
var _solo_badge_lbl: Label
var _lan_btn: Button
var _lan_title_lbl: Label
var _lan_sub_lbl: Label
var _lan_badge_lbl: Label
var _char_btn: Button
var _char_title_lbl: Label
var _char_sub_lbl: Label
var _settings_btn: Button
var _settings_title_lbl: Label
var _settings_sub_lbl: Label

var _guide_btn: Button
var _stats_btn: Button
var _quit_btn: Button

var _vfx: VfxOverlay
var _char_modal: CharacterSelectModal
var _settings_modal: SettingsModal
var _guide_modal: GuideModal
var _stats_overlay: Control
var _stats_panel: PanelContainer

func _ready() -> void:
	GameSession.sync_from_settings_for_solo()
	theme = I18n.get_theme()
	I18n.locale_changed.connect(_on_locale_changed)
	if not Settings.tile_back_color_changed.is_connected(_refresh_emblem_tiles):
		Settings.tile_back_color_changed.connect(_refresh_emblem_tiles)
	BgmManager.play_track("title", 0.5)
	_bg_tex = _load_tex("res://assets/ui/title_bg_elegant.png")
	if _bg_tex != null:
		_bg_img = _bg_tex.get_image()
		if _bg_img != null and not _bg_img.is_empty():
			if _bg_img.is_compressed():
				_bg_img.decompress()
			_bg_img.resize(960, 540, Image.INTERPOLATE_BILINEAR)
	_glow_tex = _build_radial_glow_tex()
	_init_dynamic_rain()
	_build_ui()
	_refresh_texts()

func _exit_tree() -> void:
	if Settings != null and Settings.tile_back_color_changed.is_connected(_refresh_emblem_tiles):
		Settings.tile_back_color_changed.disconnect(_refresh_emblem_tiles)

func _refresh_emblem_tiles(_color_id: String = "") -> void:
	for item in _emblem_rects:
		var r: TextureRect = item["rect"]
		if is_instance_valid(r):
			r.texture = TileAtlas.get_hand_tex_by_code(str(item["code"]))

func _load_tex(path: String) -> Texture2D:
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

func _process(delta: float) -> void:
	_bg_time += delta
	queue_redraw()

func _build_radial_glow_tex() -> Texture2D:
	var sz := 64
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var half := float(sz - 1) * 0.5
	for y in range(sz):
		var dy := (float(y) - half) / half
		for x in range(sz):
			var dx := (float(x) - half) / half
			var r2 := dx * dx + dy * dy
			var a := exp(-r2 * 4.2) * clampf(1.0 - sqrt(r2), 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	return ImageTexture.create_from_image(img)

func _init_dynamic_rain() -> void:
	_rain_streaks.clear()
	_glass_drops.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261202

	# Two-depth slanted outdoor rain layers strictly inside the 6 arched windowpanes
	var panes := [
		# Right panoramic windows: far soft layer + near crisp layer
		{"rect": Rect2(783, 147, 72, 172), "arch_h": 27.0, "speed": 145.0, "len": 11.0, "alpha": 0.16, "count": 16, "w": 0.8},
		{"rect": Rect2(783, 147, 72, 172), "arch_h": 27.0, "speed": 255.0, "len": 20.0, "alpha": 0.28, "count": 18, "w": 1.0},
		{"rect": Rect2(716, 179, 35, 132), "arch_h": 18.0, "speed": 135.0, "len": 9.0,  "alpha": 0.14, "count": 9,  "w": 0.75},
		{"rect": Rect2(716, 179, 35, 132), "arch_h": 18.0, "speed": 225.0, "len": 15.0, "alpha": 0.24, "count": 10, "w": 0.95},
		{"rect": Rect2(676, 201, 19, 100), "arch_h": 12.0, "speed": 185.0, "len": 10.0, "alpha": 0.19, "count": 7,  "w": 0.8},
		# Distant back arched windows (soft atmospheric rain)
		{"rect": Rect2(376, 226, 56, 76),  "arch_h": 14.0, "speed": 125.0, "len": 7.5,  "alpha": 0.17, "count": 8,  "w": 0.75},
		{"rect": Rect2(448, 226, 66, 76),  "arch_h": 16.0, "speed": 130.0, "len": 8.0,  "alpha": 0.17, "count": 9,  "w": 0.75},
		{"rect": Rect2(526, 226, 58, 76),  "arch_h": 14.0, "speed": 125.0, "len": 7.5,  "alpha": 0.17, "count": 8,  "w": 0.75},
	]
	for p in panes:
		var r: Rect2 = p["rect"]
		for _i in range(int(p["count"])):
			_rain_streaks.append({
				"rect": r,
				"arch_h": float(p["arch_h"]),
				"u": rng.randf(),
				"v": rng.randf(),
				"speed": float(p["speed"]) * rng.randf_range(0.80, 1.24),
				"len": float(p["len"]) * rng.randf_range(0.75, 1.28),
				"alpha": float(p["alpha"]) * rng.randf_range(0.70, 1.15),
				"wind": rng.randf_range(-0.19, -0.15),
				"width": float(p["w"]),
			})

	# Delicate translucent glass moisture trickles (subtle elongated water sheen, no stark white dots!)
	var glass_panes := [
		{"rect": Rect2(784, 154, 70, 164), "arch_h": 26.0, "count": 8},
		{"rect": Rect2(717, 184, 33, 126), "arch_h": 17.0, "count": 4},
	]
	for gp in glass_panes:
		var r: Rect2 = gp["rect"]
		for _i in range(int(gp["count"])):
			_glass_drops.append({
				"rect": r,
				"arch_h": float(gp["arch_h"]),
				"x_u": rng.randf_range(0.10, 0.90),
				"phase": rng.randf_range(0.0, 16.0),
				"speed": rng.randf_range(7.0, 16.0),
				"wobble": rng.randf_range(0.6, 1.6),
				"warm": rng.randf() < 0.30,
			})

func _is_glass_px(px: float, py: float) -> bool:
	if _bg_img == null:
		return true
	var ix := clampi(int(roundf(px)), 0, 959)
	var iy := clampi(int(roundf(py)), 0, 539)
	var c := _bg_img.get_pixel(ix, iy)
	var lum := 0.299 * c.r + 0.587 * c.g + 0.114 * c.b
	# Dark wooden frames & crossbars are dim warm brown; glass & city bokeh are brighter or cool-toned
	return (lum > 0.155) or (c.b > c.r + 0.025 and c.b > 0.16)

func _draw_glow(pos: Vector2, radius: float, col: Color) -> void:
	if _glow_tex == null or radius <= 1.0 or col.a <= 0.002:
		return
	draw_texture_rect(_glow_tex, Rect2(pos.x - radius, pos.y - radius, radius * 2.0, radius * 2.0), false, col)

func _pane_top_y(r: Rect2, arch_h: float, x: float) -> float:
	var nx := clampf((x - (r.position.x + r.size.x * 0.5)) / maxf(1.0, r.size.x * 0.5), -1.0, 1.0)
	return r.position.y + arch_h * (1.0 - sqrt(maxf(0.0, 1.0 - nx * nx)))

func _draw() -> void:
	# 1. Wide-angle vintage jazz lounge pixel-art backdrop
	if _bg_tex != null:
		draw_texture_rect(_bg_tex, Rect2(0, 0, 960, 540), false)
	else:
		draw_rect(Rect2(0, 0, 960, 540), Color("#080c16"))

	# 2. Animated rain streaks & subtle glass moisture strictly inside arched glass (respecting wooden mullions!)
	var bokeh_pulse := 0.72 + 0.28 * sin(_bg_time * 1.15)
	_draw_glow(Vector2(822, 232), 78.0, Color(0.28, 0.88, 0.98, 0.13 * bokeh_pulse))
	_draw_glow(Vector2(735, 246), 48.0, Color(0.28, 0.86, 0.96, 0.10 * (0.78 + 0.22 * sin(_bg_time * 1.45 + 1.2))))
	_draw_glow(Vector2(480, 266), 115.0, Color(0.25, 0.82, 0.96, 0.09 * (0.80 + 0.20 * sin(_bg_time * 0.9 + 2.1))))
	# Subtle twinkling city bokeh glow behind rainy right glass
	_draw_glow(Vector2(834, 276), 24.0, Color(0.26, 0.96, 0.94, 0.12 * (0.65 + 0.35 * sin(_bg_time * 1.8))))
	_draw_glow(Vector2(824, 294), 22.0, Color(1.0, 0.72, 0.34, 0.11 * (0.65 + 0.35 * sin(_bg_time * 1.3 + 2.2))))

	for s in _rain_streaks:
		var r: Rect2 = s["rect"]
		var arch_h: float = float(s["arch_h"])
		var sy: float = r.position.y + fmod(float(s["v"]) * r.size.y + _bg_time * float(s["speed"]), r.size.y)
		var wind: float = float(s["wind"])
		var sx: float = r.position.x + fmod(float(s["u"]) * r.size.x + (sy - r.position.y) * wind + r.size.x * 4.0, r.size.x)
		var top_y := _pane_top_y(r, arch_h, sx)
		if sy < top_y + 2.0:
			continue
		var slen: float = float(s["len"])
		var p_tip := Vector2(sx, minf(r.end.y - 1.0, sy))
		var p_tail := Vector2(clampf(sx - slen * wind, r.position.x + 1.0, r.end.x - 1.0), maxf(top_y + 1.0, sy - slen))
		if p_tip.y <= p_tail.y + 1.5:
			continue
		var edge_fade := clampf(minf((p_tip.y - top_y) / 14.0, (r.end.y - p_tip.y) / 14.0), 0.12, 1.0)
		var base_a: float = float(s["alpha"]) * edge_fade
		var w: float = float(s["width"])
		# 3-segment tapered rain streak (faint mist tail -> soft mid -> delicate tip), occluded by wooden mullions
		var seg_alphas := [0.28, 0.62, 1.0]
		for k in range(3):
			var t0 := float(k) / 3.0
			var t1 := float(k + 1) / 3.0
			var a_pt := p_tail.lerp(p_tip, t0)
			var b_pt := p_tail.lerp(p_tip, t1)
			var mid_pt := (a_pt + b_pt) * 0.5
			if _is_glass_px(mid_pt.x, mid_pt.y):
				draw_line(a_pt, b_pt, Color(0.68, 0.92, 1.0, base_a * seg_alphas[k]), w)

	# Delicate translucent glass moisture trickles (tiny vertical water sheen, zero harsh white pinheads)
	for gd in _glass_drops:
		var r: Rect2 = gd["rect"]
		var arch_h: float = float(gd["arch_h"])
		var cycle_t := _bg_time * float(gd["speed"]) + float(gd["phase"]) * 20.0
		var stutter := sin(_bg_time * 1.9 + float(gd["phase"])) * 2.4
		var dy := fmod(cycle_t + stutter + r.size.y * 4.0, r.size.y)
		var gx := r.position.x + float(gd["x_u"]) * r.size.x + sin(dy * 0.06 + float(gd["phase"])) * float(gd["wobble"])
		gx = clampf(gx, r.position.x + 2.0, r.end.x - 2.0)
		var gy := r.position.y + dy
		var top_y := _pane_top_y(r, arch_h, gx)
		if gy < top_y + 6.0 or gy > r.end.y - 4.0:
			continue
		if not _is_glass_px(gx, gy):
			continue
		var fade := clampf(minf((gy - top_y) / 18.0, (r.end.y - gy) / 18.0), 0.0, 1.0)
		var tint := Color(1.0, 0.86, 0.62) if bool(gd["warm"]) else Color(0.66, 0.94, 1.0)
		# Ultra-faint tapered wet trail behind the droplet
		var tr_top := maxf(top_y + 3.0, gy - 9.0)
		if _is_glass_px(gx, (tr_top + gy) * 0.5):
			draw_line(Vector2(gx, tr_top), Vector2(gx, gy - 1.5), Color(tint.r, tint.g, tint.b, 0.11 * fade), 0.8)
		# Tiny elongated vertical water droplet: subtle dark refraction + soft translucent highlight
		draw_rect(Rect2(gx - 0.5, gy - 1.4, 1.2, 2.4), Color(0.05, 0.16, 0.24, 0.24 * fade))
		draw_rect(Rect2(gx - 0.5, gy - 0.8, 1.0, 1.4), Color(tint.r, tint.g, tint.b, 0.34 * fade))
		draw_rect(Rect2(gx - 0.3, gy + 0.2, 0.8, 0.8), Color(0.92, 0.98, 1.0, 0.42 * fade))

	# 3. Dynamic warm Edison pendant lamps & mahogany pillar wall sconces (organic tungsten breathing!)
	var lamps := [
		# Pillar wall sconces (foreground left & right)
		{"pos": Vector2(97, 171),  "r": 108.0, "a": 0.24, "f": 2.1, "ph": 0.0},
		{"pos": Vector2(861, 171), "r": 108.0, "a": 0.24, "f": 1.85, "ph": 1.9},
		# Left alcove warm lamps
		{"pos": Vector2(124, 203), "r": 46.0,  "a": 0.16, "f": 2.4, "ph": 0.7},
		{"pos": Vector2(216, 220), "r": 38.0,  "a": 0.14, "f": 2.2, "ph": 2.6},
		# Ceiling Edison pendants (Row 1 -> Row 4 receding into depth)
		{"pos": Vector2(256, 95),  "r": 72.0,  "a": 0.22, "f": 1.7, "ph": 0.4},
		{"pos": Vector2(479, 95),  "r": 76.0,  "a": 0.20, "f": 1.5, "ph": 1.3},
		{"pos": Vector2(702, 95),  "r": 72.0,  "a": 0.22, "f": 1.9, "ph": 2.8},
		{"pos": Vector2(334, 152), "r": 46.0,  "a": 0.17, "f": 2.3, "ph": 3.5},
		{"pos": Vector2(479, 152), "r": 48.0,  "a": 0.16, "f": 2.0, "ph": 0.9},
		{"pos": Vector2(625, 152), "r": 46.0,  "a": 0.17, "f": 2.1, "ph": 4.2},
		{"pos": Vector2(368, 179), "r": 30.0,  "a": 0.14, "f": 2.6, "ph": 1.7},
		{"pos": Vector2(479, 179), "r": 32.0,  "a": 0.13, "f": 2.5, "ph": 5.1},
		{"pos": Vector2(591, 179), "r": 30.0,  "a": 0.14, "f": 2.4, "ph": 2.3},
		# Distant warm amber jazz bar counter
		{"pos": Vector2(632, 260), "r": 76.0,  "a": 0.15, "f": 1.3, "ph": 3.1},
	]
	for lp in lamps:
		var f: float = float(lp["f"])
		var ph: float = float(lp["ph"])
		# Smooth warm tungsten filament breath + micro shimmer
		var pulse := 0.80 + 0.15 * sin(_bg_time * f + ph) + 0.05 * sin(_bg_time * (f * 3.7) + ph * 2.1)
		var pos: Vector2 = lp["pos"]
		var rad: float = float(lp["r"])
		var alpha: float = float(lp["a"]) * pulse
		_draw_glow(pos, rad, Color(1.0, 0.68, 0.26, alpha))
		_draw_glow(pos, rad * 0.36, Color(1.0, 0.90, 0.62, alpha * 0.95))

	# 4. Subtle animated warm & rainy-cyan floor reflections on the polished wooden planks
	var floor_p1 := 0.78 + 0.22 * sin(_bg_time * 1.4)
	var floor_p2 := 0.78 + 0.22 * sin(_bg_time * 1.7 + 2.0)
	_draw_glow(Vector2(280, 448), 110.0, Color(1.0, 0.62, 0.22, 0.075 * floor_p1))
	_draw_glow(Vector2(690, 448), 110.0, Color(1.0, 0.62, 0.22, 0.075 * floor_p2))
	_draw_glow(Vector2(505, 396), 120.0, Color(0.32, 0.85, 0.98, 0.065 * bokeh_pulse))

	# 5. Soft floating warm dust motes drifting lazily through the lamplight
	for i in range(22):
		var fi := float(i)
		var mx := fmod(fi * 47.3 + sin(_bg_time * 0.42 + fi) * 18.0 + 960.0, 960.0)
		var my := fmod(540.0 - fmod(_bg_time * (4.5 + fmod(fi * 1.9, 5.5)) + fi * 31.0, 540.0), 540.0)
		var ma := 0.14 + 0.14 * sin(_bg_time * 1.5 + fi * 1.3)
		var col := Color(1.0, 0.82, 0.44, ma) if (i % 4 != 0) else Color(0.50, 0.90, 1.0, ma * 0.70)
		draw_rect(Rect2(floorf(mx), floorf(my), 2.0, 2.0), col)

func _make_menu_card(accent: Color, bg_fill: Color, sz: Vector2, border_w: int = 2) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = sz
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var normal_sb := NeonStyle.panel(accent, bg_fill, border_w, 10)
	var hover_sb := NeonStyle.panel(accent.lightened(0.28), bg_fill.lightened(0.10), border_w, 10)
	var press_sb := NeonStyle.panel(accent, bg_fill.darkened(0.12), border_w, 10)
	btn.add_theme_stylebox_override("normal", normal_sb)
	btn.add_theme_stylebox_override("hover", hover_sb)
	btn.add_theme_stylebox_override("pressed", press_sb)
	return btn

func _build_ui() -> void:
	# Top-right utility shortcuts (Game Guide + Stats & Yaku)
	_guide_btn = NeonStyle.make_button("", NeonStyle.NEON_AMBER, Vector2(112, 28), 12)
	_guide_btn.position = Vector2(704, 18)
	_guide_btn.pressed.connect(func():
		SfxManager.play("hover")
		_guide_modal.open_guide(0)
	)
	add_child(_guide_btn)

	_stats_btn = NeonStyle.make_button("", NeonStyle.NEON_CYAN, Vector2(112, 28), 12)
	_stats_btn.position = Vector2(824, 18)
	_stats_btn.pressed.connect(func():
		SfxManager.play("hover")
		_open_stats_modal()
	)
	add_child(_stats_btn)

	# Bottom-right clean Quit button (24px crisp pixel font!)
	_quit_btn = NeonStyle.make_button("", NeonStyle.NEON_CRIMSON, Vector2(132, 36), 24)
	_quit_btn.position = Vector2(806, 486)
	_quit_btn.pressed.connect(func(): get_tree().quit())
	add_child(_quit_btn)

	# === CENTERED ELEGANT STACK (1.png layout) ===
	# 1. Three-tile Mahjong emblem (1m / 7z elevated / 6z)
	var emblem := Control.new()
	emblem.position = Vector2(422, 46)
	emblem.size = Vector2(116, 56)
	emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(emblem)

	var emblem_tiles := [
		{"code": "1m", "pos": Vector2(0, 8), "sz": Vector2(32, 44)},
		{"code": "7z", "pos": Vector2(40, 0), "sz": Vector2(36, 50)},
		{"code": "6z", "pos": Vector2(84, 8), "sz": Vector2(32, 44)},
	]
	for td in emblem_tiles:
		var sh := ColorRect.new()
		sh.color = Color(0.0, 0.0, 0.0, 0.50)
		sh.position = td["pos"] + Vector2(2, 3)
		sh.size = td["sz"]
		emblem.add_child(sh)
		var tr := TextureRect.new()
		tr.texture = TileAtlas.get_hand_tex_by_code(td["code"])
		tr.position = td["pos"]
		tr.size = td["sz"]
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		emblem.add_child(tr)
		_emblem_rects.append({"rect": tr, "code": td["code"]})

	# 2. Title & Subtitle
	_title_lbl = Label.new()
	_title_lbl.position = Vector2(180, 108)
	_title_lbl.size = Vector2(600, 40)
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	NeonStyle.apply_label(_title_lbl, 36, NeonStyle.NEON_AMBER)
	add_child(_title_lbl)

	_subtitle_lbl = Label.new()
	_subtitle_lbl.position = Vector2(180, 152)
	_subtitle_lbl.size = Vector2(600, 18)
	_subtitle_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	NeonStyle.apply_label(_subtitle_lbl, 12, NeonStyle.NEON_CYAN)
	add_child(_subtitle_lbl)

	# 3. Centered Menu Card Stack (416px wide at x=272, y=194)
	var menu_vb := VBoxContainer.new()
	menu_vb.position = Vector2(272, 192)
	menu_vb.size = Vector2(416, 250)
	menu_vb.add_theme_constant_override("separation", 12)
	add_child(menu_vb)

	# Card 1: SOLO MODE (Amber)
	_solo_btn = _make_menu_card(NeonStyle.NEON_AMBER, Color("#1f170d", 0.88), Vector2(416, 72))
	_solo_btn.pressed.connect(_on_solo_pressed)
	menu_vb.add_child(_solo_btn)

	var solo_hb := HBoxContainer.new()
	solo_hb.set_anchors_preset(Control.PRESET_FULL_RECT)
	solo_hb.add_theme_constant_override("separation", 12)
	solo_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_solo_btn.add_child(solo_hb)

	var solo_pad_l := Control.new()
	solo_pad_l.custom_minimum_size = Vector2(6, 0)
	solo_pad_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	solo_hb.add_child(solo_pad_l)

	var solo_icon := Label.new()
	solo_icon.text = "▶"
	solo_icon.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	solo_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	NeonStyle.apply_label(solo_icon, 12, NeonStyle.NEON_AMBER)
	solo_hb.add_child(solo_icon)

	var solo_mid := VBoxContainer.new()
	solo_mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	solo_mid.alignment = BoxContainer.ALIGNMENT_CENTER
	solo_mid.add_theme_constant_override("separation", 4)
	solo_mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	solo_hb.add_child(solo_mid)

	_solo_title_lbl = Label.new()
	_solo_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	NeonStyle.apply_label(_solo_title_lbl, 24, Color.WHITE)
	solo_mid.add_child(_solo_title_lbl)

	_solo_sub_lbl = Label.new()
	_solo_sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	NeonStyle.apply_label(_solo_sub_lbl, 12, Color("#d4b483"))
	solo_mid.add_child(_solo_sub_lbl)

	_solo_badge_lbl = Label.new()
	_solo_badge_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_solo_badge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	NeonStyle.apply_label(_solo_badge_lbl, 12, NeonStyle.NEON_AMBER)
	solo_hb.add_child(_solo_badge_lbl)

	var solo_pad_r := Control.new()
	solo_pad_r.custom_minimum_size = Vector2(8, 0)
	solo_pad_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	solo_hb.add_child(solo_pad_r)

	# Card 2: LAN MULTIPLAYER (Cyan)
	_lan_btn = _make_menu_card(NeonStyle.NEON_CYAN, Color("#0d2233", 0.90), Vector2(416, 72))
	_lan_btn.pressed.connect(_on_lan_pressed)
	menu_vb.add_child(_lan_btn)

	var lan_hb := HBoxContainer.new()
	lan_hb.set_anchors_preset(Control.PRESET_FULL_RECT)
	lan_hb.add_theme_constant_override("separation", 12)
	lan_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lan_btn.add_child(lan_hb)

	var lan_pad_l := Control.new()
	lan_pad_l.custom_minimum_size = Vector2(6, 0)
	lan_pad_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lan_hb.add_child(lan_pad_l)

	var lan_icon := Label.new()
	lan_icon.text = "◈"
	lan_icon.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lan_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	NeonStyle.apply_label(lan_icon, 12, NeonStyle.NEON_CYAN)
	lan_hb.add_child(lan_icon)

	var lan_mid := VBoxContainer.new()
	lan_mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lan_mid.alignment = BoxContainer.ALIGNMENT_CENTER
	lan_mid.add_theme_constant_override("separation", 4)
	lan_mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lan_hb.add_child(lan_mid)

	_lan_title_lbl = Label.new()
	_lan_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	NeonStyle.apply_label(_lan_title_lbl, 24, Color.WHITE)
	lan_mid.add_child(_lan_title_lbl)

	_lan_sub_lbl = Label.new()
	_lan_sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	NeonStyle.apply_label(_lan_sub_lbl, 12, Color("#88c4dc"))
	lan_mid.add_child(_lan_sub_lbl)

	_lan_badge_lbl = Label.new()
	_lan_badge_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_lan_badge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	NeonStyle.apply_label(_lan_badge_lbl, 12, NeonStyle.NEON_CYAN)
	lan_hb.add_child(_lan_badge_lbl)

	var lan_pad_r := Control.new()
	lan_pad_r.custom_minimum_size = Vector2(8, 0)
	lan_pad_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lan_hb.add_child(lan_pad_r)

	# Row 3: Character Select (left) + Settings (right)
	var bottom_row := HBoxContainer.new()
	bottom_row.add_theme_constant_override("separation", 12)
	menu_vb.add_child(bottom_row)

	_char_btn = _make_menu_card(NeonStyle.NEON_MAGENTA, Color("#1f0f24", 0.88), Vector2(202, 70))
	_char_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_char_btn.pressed.connect(func():
		SfxManager.play("hover")
		_char_modal.open_modal(Settings.player_character_id)
	)
	bottom_row.add_child(_char_btn)

	var char_vb := VBoxContainer.new()
	char_vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	char_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	char_vb.add_theme_constant_override("separation", 4)
	char_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_char_btn.add_child(char_vb)

	_char_title_lbl = Label.new()
	_char_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_char_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	NeonStyle.apply_label(_char_title_lbl, 24, Color.WHITE)
	char_vb.add_child(_char_title_lbl)

	_char_sub_lbl = Label.new()
	_char_sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_char_sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	NeonStyle.apply_label(_char_sub_lbl, 12, Color("#d49fc8"))
	char_vb.add_child(_char_sub_lbl)

	_settings_btn = _make_menu_card(NeonStyle.NEON_GREEN, Color("#0c221a", 0.88), Vector2(202, 70))
	_settings_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_settings_btn.pressed.connect(func():
		SfxManager.play("hover")
		_settings_modal.open_modal()
	)
	bottom_row.add_child(_settings_btn)

	var set_vb := VBoxContainer.new()
	set_vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	set_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	set_vb.add_theme_constant_override("separation", 4)
	set_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_settings_btn.add_child(set_vb)

	_settings_title_lbl = Label.new()
	_settings_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_settings_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	NeonStyle.apply_label(_settings_title_lbl, 24, Color.WHITE)
	set_vb.add_child(_settings_title_lbl)

	_settings_sub_lbl = Label.new()
	_settings_sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_settings_sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	NeonStyle.apply_label(_settings_sub_lbl, 12, Color("#88d4b4"))
	set_vb.add_child(_settings_sub_lbl)

	# === MODALS & VFX OVERLAY ===
	_vfx = VfxOverlay.new()
	add_child(_vfx)

	_char_modal = CharacterSelectModal.new()
	_char_modal.set_vfx_overlay(_vfx)
	_char_modal.character_confirmed.connect(func(cid: String):
		Settings.player_character_id = cid
		Settings.save_settings()
		GameSession.player_character_id = cid
		_refresh_texts()
	)
	add_child(_char_modal)

	_settings_modal = SettingsModal.new()
	_settings_modal.settings_updated.connect(func():
		GameSession.sync_from_settings_for_solo()
		_refresh_texts()
	)
	add_child(_settings_modal)

	_guide_modal = GuideModal.new()
	add_child(_guide_modal)

	_stats_overlay = ColorRect.new()
	_stats_overlay.color = Color(0.03, 0.05, 0.10, 0.82)
	_stats_overlay.size = Vector2(960, 540)
	_stats_overlay.visible = false
	add_child(_stats_overlay)

	_stats_panel = PanelContainer.new()
	_stats_panel.position = Vector2(88, 36)
	_stats_panel.size = Vector2(784, 468)
	_stats_panel.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_CYAN, Color("#0d1526", 0.98), 2, 12))
	_stats_overlay.add_child(_stats_panel)

func _open_stats_modal() -> void:
	for c in _stats_panel.get_children():
		c.queue_free()

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	_stats_panel.add_child(vb)

	var head := Label.new()
	head.text = I18n.t("stats_title")
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	NeonStyle.apply_label(head, 24, NeonStyle.NEON_CYAN)
	vb.add_child(head)

	var sum_row := HBoxContainer.new()
	sum_row.add_theme_constant_override("separation", 10)
	vb.add_child(sum_row)

	var metrics := [
		{"txt": I18n.t("stats_matches", {"n": StatsManager.matches_played}), "col": NeonStyle.NEON_CYAN},
		{"txt": I18n.t("stats_first", {"n": StatsManager.first_place_count}), "col": NeonStyle.NEON_AMBER},
		{"txt": I18n.t("stats_wins", {"n": StatsManager.hands_won}), "col": NeonStyle.NEON_GREEN},
		{"txt": I18n.t("stats_best_hand", {"pts": StatsManager.best_hand_points}), "col": NeonStyle.NEON_MAGENTA},
	]
	for m in metrics:
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", NeonStyle.panel(m["col"], Color("#121c33"), 1, 6))
		var ml := Label.new()
		ml.text = m["txt"]
		ml.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		NeonStyle.apply_label(ml, 12, m["col"])
		card.add_child(ml)
		sum_row.add_child(card)

	var gal_lbl := Label.new()
	gal_lbl.text = I18n.t("stats_yaku_gallery", {
		"got": StatsManager.get_unlocked_yaku_count(),
		"total": StatsManager.ALL_YAKU_KEYS.size(),
	})
	NeonStyle.apply_label(gal_lbl, 12, NeonStyle.NEON_AMBER)
	vb.add_child(gal_lbl)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(scroll)

	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	scroll.add_child(grid)

	for yk in StatsManager.ALL_YAKU_KEYS:
		var cnt: int = int(StatsManager.yaku_counts.get(yk, 0))
		var unlocked := cnt > 0
		var cell := PanelContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_stylebox_override(
			"panel",
			NeonStyle.panel(NeonStyle.NEON_AMBER if unlocked else Color("#24314a"), Color("#182540") if unlocked else Color("#0d1322"), 1, 5)
		)
		var hb := HBoxContainer.new()
		cell.add_child(hb)
		var nl := Label.new()
		nl.text = I18n.t(yk)
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		NeonStyle.apply_label(nl, 12, NeonStyle.NEON_AMBER if unlocked else Color("#586882"))
		hb.add_child(nl)
		var cl := Label.new()
		cl.text = ("x%d" % cnt) if unlocked else "--"
		NeonStyle.apply_label(cl, 12, NeonStyle.NEON_CYAN if unlocked else Color("#3c4a63"))
		hb.add_child(cl)
		grid.add_child(cell)

	var close_btn := NeonStyle.make_button(I18n.t("menu_close"), NeonStyle.NEON_AMBER, Vector2(140, 32), 12)
	close_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close_btn.pressed.connect(func():
		SfxManager.play("hover")
		_stats_overlay.visible = false
	)
	vb.add_child(close_btn)

	_stats_overlay.visible = true

func _on_locale_changed(_code: String) -> void:
	theme = I18n.get_theme()
	_refresh_texts()
	if _stats_overlay.visible:
		_open_stats_modal()
	if _guide_modal != null and _guide_modal.visible:
		_guide_modal.refresh()
	if _char_modal != null and _char_modal.visible:
		_char_modal.refresh()
	if _settings_modal != null and _settings_modal.visible:
		_settings_modal.refresh()

func _refresh_texts() -> void:
	_title_lbl.text = I18n.t("title_main_short")
	_subtitle_lbl.text = I18n.t("title_sub_elegant")
	_guide_btn.text = I18n.t("menu_guide")
	_stats_btn.text = I18n.t("menu_stats")
	_quit_btn.text = I18n.t("menu_quit")

	var norm_mode := Settings.normalize_match_mode(Settings.match_mode)
	var mode_full_key := "mode_" + norm_mode + "_full"
	var mode_str := I18n.t(mode_full_key)
	if mode_str == mode_full_key:
		mode_str = I18n.t("mode_" + norm_mode)
	var diff_str := I18n.t("diff_" + Settings.ai_difficulty)

	_solo_title_lbl.text = I18n.t("home_solo")
	_solo_sub_lbl.text = I18n.t("home_solo_sub_fmt", {"mode": mode_str, "diff": diff_str})
	_solo_badge_lbl.text = I18n.t("home_solo_badge")

	_lan_title_lbl.text = I18n.t("home_lan")
	_lan_sub_lbl.text = I18n.t("home_lan_sub")
	_lan_badge_lbl.text = I18n.t("home_lan_badge")

	var prof := CharacterRegistry.get_character(Settings.player_character_id)
	if prof == null:
		prof = CharacterRegistry.get_default_character()
	_char_title_lbl.text = I18n.t("home_char")
	_char_sub_lbl.text = prof.get_display_name() if prof != null else ""

	_settings_title_lbl.text = I18n.t("home_settings")
	_settings_sub_lbl.text = I18n.t("home_settings_sub")

func _on_solo_pressed() -> void:
	SfxManager.play("riichi")
	GameSession.sync_from_settings_for_solo()
	var prof := CharacterRegistry.get_character(GameSession.player_character_id)
	var accent := prof.accent_color if prof != null else NeonStyle.NEON_AMBER
	SceneTransition.transition_to("res://src/scenes/table_scene.tscn", accent)

func _on_lan_pressed() -> void:
	SfxManager.play("clack")
	SceneTransition.transition_to("res://src/scenes/lan_lobby.tscn", NeonStyle.NEON_CYAN)
