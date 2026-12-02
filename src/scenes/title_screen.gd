extends Control
## Neon Mahjong Parlor Title Screen (v0.2.0 — Vintage Tavern Pixel Art + Clean Centered Menu).
## Matches 1.png layout:
##   - Top centered 3-tile emblem (1m / 7z / 6z), title, subtitle
##   - Centered menu cards: Solo Mode (SOLO), LAN Multiplayer (LAN),
##     Character Select (bottom-left), Settings (bottom-right)
##   - Top-right utility buttons: Game Guide & Stats/Yaku Gallery; bottom-right Quit
##   - Dedicated modals: CharacterSelectModal, SettingsModal, GuideModal, Stats/Yaku Gallery

var _bg_tex: Texture2D = null
var _bg_time: float = 0.0
var _emblem_rects: Array[Dictionary] = []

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
var _stats_title_lbl: Label
var _stats_sub_lbl: Label
var _stats_badge_lbl: Label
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

func _draw() -> void:
	# 1. Refined vintage jazz tavern pixel-art backdrop
	if _bg_tex != null:
		draw_texture_rect(_bg_tex, Rect2(0, 0, 960, 540), false)
	else:
		draw_rect(Rect2(0, 0, 960, 540), Color("#080c16"))

	# 2. Gentle atmospheric warm streetlamp glow pulse & floating tavern golden dust + light rain
	var lamp_pulse := 0.85 + 0.15 * sin(_bg_time * 1.9)
	draw_circle(Vector2(95, 192), 54.0, Color(1.0, 0.72, 0.28, 0.08 * lamp_pulse))
	draw_circle(Vector2(865, 192), 54.0, Color(1.0, 0.72, 0.28, 0.08 * lamp_pulse))
	draw_circle(Vector2(202, 232), 34.0, Color(1.0, 0.70, 0.26, 0.07 * lamp_pulse))
	draw_circle(Vector2(758, 232), 34.0, Color(1.0, 0.70, 0.26, 0.07 * lamp_pulse))

	# Soft floating warm dust motes (slow vertical drift, quiet & classy indoors)
	for i in range(16):
		var fi := float(i)
		var mx := fmod(fi * 61.3 + sin(_bg_time * 0.45 + fi) * 14.0, 960.0)
		var my := fmod(540.0 - fmod(_bg_time * (5.5 + fmod(fi * 2.1, 6.0)) + fi * 37.0, 540.0), 540.0)
		var ma := 0.16 + 0.14 * sin(_bg_time * 1.6 + fi * 1.3)
		var col := Color(1.0, 0.80, 0.42, ma) if (i % 3 != 0) else Color(0.45, 0.86, 0.96, ma * 0.75)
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

func _make_wide_card(
	parent: Control,
	accent: Color,
	bg_fill: Color,
	height: int,
	icon_txt: String,
	sub_color: Color,
	on_pressed: Callable
) -> Dictionary:
	var btn := _make_menu_card(accent, bg_fill, Vector2(416, height))
	btn.pressed.connect(on_pressed)
	parent.add_child(btn)

	var hb := HBoxContainer.new()
	hb.set_anchors_preset(Control.PRESET_FULL_RECT)
	hb.add_theme_constant_override("separation", 12)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(hb)

	var pad_l := Control.new()
	pad_l.custom_minimum_size = Vector2(6, 0)
	pad_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(pad_l)

	var icon := Label.new()
	icon.text = icon_txt
	icon.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	NeonStyle.apply_label(icon, 12, accent)
	hb.add_child(icon)

	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.alignment = BoxContainer.ALIGNMENT_CENTER
	mid.add_theme_constant_override("separation", 3)
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(mid)

	var title_l := Label.new()
	title_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	NeonStyle.apply_label(title_l, 24, Color.WHITE)
	mid.add_child(title_l)

	var sub_l := Label.new()
	sub_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	NeonStyle.apply_label(sub_l, 12, sub_color)
	mid.add_child(sub_l)

	var badge_l := Label.new()
	badge_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	NeonStyle.apply_label(badge_l, 12, accent)
	hb.add_child(badge_l)

	var pad_r := Control.new()
	pad_r.custom_minimum_size = Vector2(8, 0)
	pad_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(pad_r)

	return {"btn": btn, "title": title_l, "sub": sub_l, "badge": badge_l}

func _build_ui() -> void:
	# Top-right single '?' button opening Game Guide
	_guide_btn = NeonStyle.make_button("?", NeonStyle.NEON_AMBER, Vector2(36, 36), 24)
	_guide_btn.position = Vector2(906, 16)
	_guide_btn.pressed.connect(func():
		SfxManager.play("hover")
		_guide_modal.open_guide(0)
	)
	add_child(_guide_btn)

	# Bottom-right clean Quit button (24px crisp pixel font!)
	_quit_btn = NeonStyle.make_button("", NeonStyle.NEON_CRIMSON, Vector2(132, 36), 24)
	_quit_btn.position = Vector2(806, 486)
	_quit_btn.pressed.connect(func(): get_tree().quit())
	add_child(_quit_btn)

	# === CENTERED ELEGANT STACK ===
	# 1. Three-tile Mahjong emblem (1m / 7z elevated / 6z)
	var emblem := Control.new()
	emblem.position = Vector2(422, 34)
	emblem.size = Vector2(116, 56)
	emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(emblem)

	var emblem_tiles := [
		{"code": "1m", "pos": Vector2(0, 8), "sz": Vector2(32, 44)},
		{"code": "7z", "pos": Vector2(40, 0), "sz": Vector2(36, 50)},
		{"code": "6z", "pos": Vector2(84, 8), "sz": Vector2(32, 44)},
	]
	var sh_sb := StyleBoxFlat.new()
	sh_sb.bg_color = Color(0.0, 0.0, 0.0, 0.48)
	sh_sb.set_corner_radius_all(6)
	for td in emblem_tiles:
		var sh := Panel.new()
		sh.add_theme_stylebox_override("panel", sh_sb)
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
	_title_lbl.position = Vector2(180, 94)
	_title_lbl.size = Vector2(600, 40)
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	NeonStyle.apply_label(_title_lbl, 36, NeonStyle.NEON_AMBER)
	add_child(_title_lbl)

	_subtitle_lbl = Label.new()
	_subtitle_lbl.position = Vector2(180, 136)
	_subtitle_lbl.size = Vector2(600, 18)
	_subtitle_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	NeonStyle.apply_label(_subtitle_lbl, 12, NeonStyle.NEON_CYAN)
	add_child(_subtitle_lbl)

	# 3. Centered Menu Card Stack (416px wide at x=272, y=166)
	var menu_vb := VBoxContainer.new()
	menu_vb.position = Vector2(272, 166)
	menu_vb.size = Vector2(416, 290)
	menu_vb.add_theme_constant_override("separation", 10)
	add_child(menu_vb)

	# Card 1: SOLO MODE (Amber)
	var solo_c := _make_wide_card(menu_vb, NeonStyle.NEON_AMBER, Color("#1f170d", 0.88), 66, "▶", Color("#d4b483"), _on_solo_pressed)
	_solo_btn = solo_c["btn"]
	_solo_title_lbl = solo_c["title"]
	_solo_sub_lbl = solo_c["sub"]
	_solo_badge_lbl = solo_c["badge"]

	# Card 2: LAN MULTIPLAYER (Cyan)
	var lan_c := _make_wide_card(menu_vb, NeonStyle.NEON_CYAN, Color("#0d2233", 0.90), 66, "◈", Color("#88c4dc"), _on_lan_pressed)
	_lan_btn = lan_c["btn"]
	_lan_title_lbl = lan_c["title"]
	_lan_sub_lbl = lan_c["sub"]
	_lan_badge_lbl = lan_c["badge"]

	# Card 3: STATS & YAKU GALLERY (directly under Multiplayer!)
	var stats_c := _make_wide_card(menu_vb, Color("#5bbcff"), Color("#0d1a30", 0.90), 60, "★", Color("#8fb4e0"), func():
		SfxManager.play("hover")
		_open_stats_modal()
	)
	_stats_btn = stats_c["btn"]
	_stats_title_lbl = stats_c["title"]
	_stats_sub_lbl = stats_c["sub"]
	_stats_badge_lbl = stats_c["badge"]

	# Row 4: Character Select (left) + Settings (right)
	var bottom_row := HBoxContainer.new()
	bottom_row.add_theme_constant_override("separation", 12)
	menu_vb.add_child(bottom_row)

	_char_btn = _make_menu_card(NeonStyle.NEON_MAGENTA, Color("#1f0f24", 0.88), Vector2(202, 64))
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

	_settings_btn = _make_menu_card(NeonStyle.NEON_GREEN, Color("#0c221a", 0.88), Vector2(202, 64))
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
	_guide_btn.text = "?"
	_guide_btn.tooltip_text = I18n.t("menu_guide")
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

	_stats_title_lbl.text = I18n.t("menu_stats")
	_stats_sub_lbl.text = I18n.t("home_stats_sub_fmt", {
		"matches": StatsManager.matches_played,
		"got": StatsManager.get_unlocked_yaku_count(),
		"total": StatsManager.ALL_YAKU_KEYS.size(),
	})
	_stats_badge_lbl.text = I18n.t("home_stats_badge")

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
