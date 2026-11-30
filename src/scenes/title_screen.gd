extends Control
## Neon Mahjong Parlor Title & Match Setup Screen (960x540 Hi-Bit Pixel Art).
## M2 Upgrades:
##   - Language order: 简体中文 / 繁體中文 / English / 日本語
##   - Background music (CC0 Chill Lofi Neon Parlor) + BGM & Voice toggles
##   - Character breathing idle animation + voice preview + themed particle burst on select
##   - Match Stats & 45-Yaku Collection Encyclopedia modal

var _selected_char_id: String = "tsumugi"
var _selected_diff: String = "normal"
var _selected_mode: String = "tonpuu"

var _title_lbl: Label
var _subtitle_lbl: Label
var _char_section_lbl: Label
var _portrait_rect: AnimatedPortrait
var _char_name_lbl: Label
var _char_title_lbl: Label
var _char_bio_lbl: Label
var _char_cards_box: HBoxContainer
var _char_buttons: Dictionary = {}
var _portrait_frame: PanelContainer

var _diff_lbl: Label
var _diff_buttons: Dictionary = {}
var _mode_lbl: Label
var _mode_buttons: Dictionary = {}
var _lang_lbl: Label
var _lang_buttons: Dictionary = {}
var _res_lbl: Label
var _win_mode_btn: Button
var _full_mode_btn: Button
var _helper_btn: Button
var _sound_btn: Button
var _bgm_btn: Button
var _voice_btn: Button
var _shake_btn: Button
var _guide_btn: Button
var _stats_btn: Button
var _start_btn: Button
var _quit_btn: Button

var _vfx: VfxOverlay
var _guide_modal: GuideModal
var _stats_overlay: Control
var _stats_panel: PanelContainer
var _bg_time: float = 0.0

func _ready() -> void:
	_selected_char_id = GameSession.player_character_id
	_selected_diff = GameSession.ai_difficulty
	_selected_mode = GameSession.match_mode

	theme = I18n.get_theme()
	I18n.locale_changed.connect(_on_locale_changed)
	BgmManager.play_track("title", 0.5)
	_build_ui()
	_refresh_texts()
	_refresh_selection_visuals()

func _process(delta: float) -> void:
	_bg_time += delta
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(0, 0, 960, 540), Color("#0a0f1c"))

	# Smoothly scrolling neon pixel grid (diagonal parlor drift!)
	var grid_col := Color(0.14, 0.27, 0.40, 0.22)
	var ox := fmod(_bg_time * 16.0, 32.0)
	var oy := fmod(_bg_time * 10.0, 32.0)
	var x := -32.0 + ox
	while x <= 960.0:
		draw_line(Vector2(floorf(x), 0), Vector2(floorf(x), 540), grid_col, 1.0)
		x += 32.0
	var y := -32.0 + oy
	while y <= 540.0:
		draw_line(Vector2(0, floorf(y)), Vector2(960, floorf(y)), grid_col, 1.0)
		y += 32.0

	# Subtle drifting neon parlor bokeh motes
	for i in range(18):
		var fi := float(i)
		var mx := fmod(fi * 67.0 + _bg_time * (8.0 + fmod(fi * 3.7, 10.0)), 960.0)
		var my := fmod(fi * 43.0 + _bg_time * (5.0 + fmod(fi * 2.9, 7.0)), 540.0)
		var ma := 0.14 + 0.10 * sin(_bg_time * 1.8 + fi)
		var mc := NeonStyle.NEON_CYAN if (i % 3 == 0) else (NeonStyle.NEON_AMBER if (i % 3 == 1) else NeonStyle.NEON_MAGENTA)
		mc.a = ma
		draw_rect(Rect2(floorf(mx), floorf(my), 2.0, 2.0), mc)

	var pulse := 0.80 + 0.20 * sin(_bg_time * 2.2)
	var cyan := Color(0.22, 0.91, 1.0, 0.88 * pulse)
	var amber := Color(1.0, 0.72, 0.30, 0.88 * pulse)
	var magenta := Color(1.0, 0.38, 0.78, 0.78 * pulse)

	draw_rect(Rect2(14, 10, 932, 6), Color(cyan.r, cyan.g, cyan.b, 0.16 * pulse))
	draw_rect(Rect2(16, 12, 928, 2), cyan)
	draw_rect(Rect2(14, 524, 932, 6), Color(amber.r, amber.g, amber.b, 0.16 * pulse))
	draw_rect(Rect2(16, 526, 928, 2), amber)
	draw_rect(Rect2(16, 12, 2, 516), cyan)
	draw_rect(Rect2(942, 12, 2, 516), magenta)

func _build_ui() -> void:
	var header := VBoxContainer.new()
	header.position = Vector2(28, 18)
	header.size = Vector2(904, 54)
	header.add_theme_constant_override("separation", 4)
	add_child(header)

	_title_lbl = Label.new()
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	NeonStyle.apply_label(_title_lbl, 24, NeonStyle.NEON_AMBER)
	header.add_child(_title_lbl)

	_subtitle_lbl = Label.new()
	_subtitle_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	NeonStyle.apply_label(_subtitle_lbl, 12, NeonStyle.NEON_CYAN)
	header.add_child(_subtitle_lbl)

	# Game Guide button placed cleanly to the left of Stats & Yaku Gallery (matching size!)
	_guide_btn = NeonStyle.make_button("", NeonStyle.NEON_AMBER, Vector2(118, 28), 12)
	_guide_btn.position = Vector2(686, 24)
	_guide_btn.pressed.connect(func():
		SfxManager.play("hover")
		_guide_modal.open_guide(0)
	)
	add_child(_guide_btn)

	# Stats & Yaku Gallery shortcut button in top-right header
	_stats_btn = NeonStyle.make_button("", NeonStyle.NEON_CYAN, Vector2(118, 28), 12)
	_stats_btn.position = Vector2(812, 24)
	_stats_btn.pressed.connect(func():
		SfxManager.play("hover")
		_open_stats_modal()
	)
	add_child(_stats_btn)

	var main_row := HBoxContainer.new()
	main_row.position = Vector2(28, 82)
	main_row.size = Vector2(904, 432)
	main_row.add_theme_constant_override("separation", 14)
	add_child(main_row)

	# === LEFT PANEL: Extensible Character Selector ===
	var left_panel := PanelContainer.new()
	left_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_panel.size_flags_stretch_ratio = 1.15
	left_panel.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_CYAN, Color("#0f1729", 0.96), 2, 10))
	main_row.add_child(left_panel)

	var left_vbox := VBoxContainer.new()
	left_vbox.add_theme_constant_override("separation", 8)
	left_panel.add_child(left_vbox)

	_char_section_lbl = Label.new()
	NeonStyle.apply_label(_char_section_lbl, 12, NeonStyle.NEON_CYAN)
	left_vbox.add_child(_char_section_lbl)

	var detail_row := HBoxContainer.new()
	detail_row.add_theme_constant_override("separation", 12)
	detail_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_vbox.add_child(detail_row)

	# Exact aspect-matched portrait frame (148:256 -> 166x286 interior) so zero black gap!
	_portrait_frame = PanelContainer.new()
	_portrait_frame.custom_minimum_size = Vector2(174, 294)
	_portrait_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_portrait_frame.clip_contents = true
	_portrait_frame.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_AMBER, Color("#0b101d"), 2, 4))
	detail_row.add_child(_portrait_frame)

	_portrait_rect = AnimatedPortrait.new()
	_portrait_rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_portrait_rect.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_portrait_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_portrait_frame.add_child(_portrait_rect)

	var bio_col := VBoxContainer.new()
	bio_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bio_col.add_theme_constant_override("separation", 8)
	detail_row.add_child(bio_col)

	_char_name_lbl = Label.new()
	NeonStyle.apply_label(_char_name_lbl, 24, Color.WHITE)
	bio_col.add_child(_char_name_lbl)

	_char_title_lbl = Label.new()
	_char_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	NeonStyle.apply_label(_char_title_lbl, 12, NeonStyle.NEON_AMBER)
	bio_col.add_child(_char_title_lbl)

	var sep := ColorRect.new()
	sep.custom_minimum_size = Vector2(0, 1)
	sep.color = Color("#283b59")
	bio_col.add_child(sep)

	_char_bio_lbl = Label.new()
	_char_bio_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_char_bio_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	NeonStyle.apply_label(_char_bio_lbl, 12, NeonStyle.TEXT_MAIN)
	bio_col.add_child(_char_bio_lbl)

	var tile_strip := HBoxContainer.new()
	tile_strip.add_theme_constant_override("separation", 4)
	for code in ["0m", "0p", "0s", "1z", "6z", "7z"]:
		var tr := TextureRect.new()
		tr.texture = TileAtlas.get_table_tex_by_code(code)
		tr.custom_minimum_size = Vector2(28, 38)
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		tile_strip.add_child(tr)
	bio_col.add_child(tile_strip)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 88)
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_vbox.add_child(scroll)

	_char_cards_box = HBoxContainer.new()
	_char_cards_box.add_theme_constant_override("separation", 8)
	scroll.add_child(_char_cards_box)

	for prof in CharacterRegistry.get_all_characters():
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(100, 80)
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var vb := VBoxContainer.new()
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.set_anchors_preset(Control.PRESET_FULL_RECT)
		vb.add_theme_constant_override("separation", 2)
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(vb)

		var av := TextureRect.new()
		av.texture = prof.get_avatar("neutral")
		av.custom_minimum_size = Vector2(52, 52)
		av.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		av.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		av.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		av.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(av)

		var nlbl := Label.new()
		nlbl.name = "NameLbl"
		nlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nlbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		NeonStyle.apply_label(nlbl, 12, Color.WHITE)
		vb.add_child(nlbl)

		var cid := prof.id
		btn.pressed.connect(func():
			SfxManager.play("clack")
			_selected_char_id = cid
			_refresh_selection_visuals()
			_play_character_select_fx(cid)
		)
		_char_cards_box.add_child(btn)
		_char_buttons[cid] = btn

	# === RIGHT PANEL: Match Settings, 简/繁/EN/日, Audio & Start ===
	var right_panel := PanelContainer.new()
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_panel.size_flags_stretch_ratio = 0.85
	right_panel.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_MAGENTA, Color("#0f1729", 0.96), 2, 10))
	main_row.add_child(right_panel)

	var rbox := VBoxContainer.new()
	rbox.add_theme_constant_override("separation", 7)
	right_panel.add_child(rbox)

	# Difficulty
	_diff_lbl = Label.new()
	NeonStyle.apply_label(_diff_lbl, 12, NeonStyle.NEON_AMBER)
	rbox.add_child(_diff_lbl)
	var diff_row := HBoxContainer.new()
	diff_row.add_theme_constant_override("separation", 6)
	rbox.add_child(diff_row)
	for d_id: String in ["easy", "normal", "hard"]:
		var b := NeonStyle.make_button("", NeonStyle.NEON_AMBER, Vector2(0, 26), 12)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cap: String = d_id
		b.pressed.connect(func():
			SfxManager.play("hover")
			_selected_diff = cap
			_refresh_selection_visuals()
		)
		diff_row.add_child(b)
		_diff_buttons[d_id] = b

	# Match Mode
	_mode_lbl = Label.new()
	NeonStyle.apply_label(_mode_lbl, 12, NeonStyle.NEON_CYAN)
	rbox.add_child(_mode_lbl)
	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 6)
	rbox.add_child(mode_row)
	for m_id: String in ["single", "tonpuu", "hanchan"]:
		var b := NeonStyle.make_button("", NeonStyle.NEON_CYAN, Vector2(0, 26), 12)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cap: String = m_id
		b.pressed.connect(func():
			SfxManager.play("hover")
			_selected_mode = cap
			_refresh_selection_visuals()
		)
		mode_row.add_child(b)
		_mode_buttons[m_id] = b

	# Language Switcher — strictly ordered: 简体中文 / 繁體中文 / English / 日本語
	_lang_lbl = Label.new()
	NeonStyle.apply_label(_lang_lbl, 12, NeonStyle.NEON_GREEN)
	rbox.add_child(_lang_lbl)
	var lang_row := HBoxContainer.new()
	lang_row.add_theme_constant_override("separation", 4)
	rbox.add_child(lang_row)
	var lang_labels := {"zh_CN": "简体中文", "zh_TW": "繁體中文", "en": "English", "ja": "日本語"}
	for code in I18n.SUPPORTED_LOCALES:
		var b := NeonStyle.make_button(lang_labels[code], NeonStyle.NEON_GREEN, Vector2(0, 26), 12)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cap: String = code
		b.pressed.connect(func():
			SfxManager.play("hover")
			I18n.set_locale(cap)
			Settings.locale = cap
			Settings.save_settings()
		)
		lang_row.add_child(b)
		_lang_buttons[code] = b

	# Display Mode (Windowed / Fullscreen — auto-renders to any window size!)
	_res_lbl = Label.new()
	NeonStyle.apply_label(_res_lbl, 12, NeonStyle.NEON_MAGENTA)
	rbox.add_child(_res_lbl)
	var disp_row := HBoxContainer.new()
	disp_row.add_theme_constant_override("separation", 6)
	rbox.add_child(disp_row)

	_win_mode_btn = NeonStyle.make_button("", NeonStyle.NEON_MAGENTA, Vector2(0, 26), 12)
	_win_mode_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_win_mode_btn.pressed.connect(func():
		SfxManager.play("hover")
		Settings.set_fullscreen(false)
		_refresh_selection_visuals()
	)
	disp_row.add_child(_win_mode_btn)

	_full_mode_btn = NeonStyle.make_button("", NeonStyle.NEON_MAGENTA, Vector2(0, 26), 12)
	_full_mode_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_full_mode_btn.pressed.connect(func():
		SfxManager.play("hover")
		Settings.set_fullscreen(true)
		_refresh_selection_visuals()
	)
	disp_row.add_child(_full_mode_btn)

	# Audio & Gameplay Pixel Toggle Grid
	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 6)
	rbox.add_child(row1)
	_bgm_btn = NeonStyle.make_button("", NeonStyle.NEON_MAGENTA, Vector2(0, 26), 12)
	_bgm_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bgm_btn.pressed.connect(func():
		SfxManager.play("hover")
		Settings.bgm_enabled = not Settings.bgm_enabled
		Settings.save_settings()
		_refresh_selection_visuals()
	)
	row1.add_child(_bgm_btn)

	_voice_btn = NeonStyle.make_button("", NeonStyle.NEON_AMBER, Vector2(0, 26), 12)
	_voice_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_voice_btn.pressed.connect(func():
		SfxManager.play("hover")
		Settings.voice_enabled = not Settings.voice_enabled
		Settings.save_settings()
		_refresh_selection_visuals()
	)
	row1.add_child(_voice_btn)

	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 6)
	rbox.add_child(row2)
	_sound_btn = NeonStyle.make_button("", NeonStyle.NEON_GREEN, Vector2(0, 26), 12)
	_sound_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sound_btn.pressed.connect(func():
		Settings.sound_enabled = not Settings.sound_enabled
		Settings.save_settings()
		SfxManager.play("hover")
		_refresh_selection_visuals()
	)
	row2.add_child(_sound_btn)

	_helper_btn = NeonStyle.make_button("", NeonStyle.NEON_CYAN, Vector2(0, 26), 12)
	_helper_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_helper_btn.pressed.connect(func():
		SfxManager.play("hover")
		Settings.helper_enabled = not Settings.helper_enabled
		Settings.save_settings()
		_refresh_selection_visuals()
	)
	row2.add_child(_helper_btn)

	_shake_btn = NeonStyle.make_button("", NeonStyle.NEON_AMBER, Vector2(0, 26), 12)
	_shake_btn.pressed.connect(func():
		SfxManager.play("hover")
		Settings.discard_shake_enabled = not Settings.discard_shake_enabled
		Settings.save_settings()
		_refresh_selection_visuals()
	)
	rbox.add_child(_shake_btn)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rbox.add_child(spacer)

	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 8)
	rbox.add_child(action_row)

	_start_btn = NeonStyle.make_button("", NeonStyle.NEON_AMBER, Vector2(0, 42), 24)
	_start_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_start_btn.size_flags_stretch_ratio = 1.55
	_start_btn.pressed.connect(_on_start_pressed)
	action_row.add_child(_start_btn)

	_quit_btn = NeonStyle.make_button("", NeonStyle.NEON_CRIMSON, Vector2(0, 42), 24)
	_quit_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quit_btn.pressed.connect(func(): get_tree().quit())
	action_row.add_child(_quit_btn)

	# VFX overlay for character selection sparkle bursts
	_vfx = VfxOverlay.new()
	add_child(_vfx)

	# Stats & Yaku Collection Modal
	_stats_overlay = ColorRect.new()
	_stats_overlay.color = Color(0.03, 0.05, 0.10, 0.80)
	_stats_overlay.size = Vector2(960, 540)
	_stats_overlay.visible = false
	add_child(_stats_overlay)

	_stats_panel = PanelContainer.new()
	_stats_panel.position = Vector2(90, 44)
	_stats_panel.size = Vector2(780, 452)
	_stats_panel.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_CYAN, Color("#0e1628", 0.98), 2, 12))
	_stats_overlay.add_child(_stats_panel)

	# Illustrated 6-Page Riichi Mahjong Game Guide Modal
	_guide_modal = GuideModal.new()
	add_child(_guide_modal)

func _play_character_select_fx(cid: String) -> void:
	var prof := CharacterRegistry.get_character(cid)
	if prof == null:
		return
	# Trigger character's real signature action (e.g. Rin glasses push + glint!) + themed sparkles + voice!
	_portrait_rect.trigger_action()
	_vfx.spawn_themed_burst(Vector2(126, 250), prof.vfx_theme, prof.accent_color, prof.secondary_color, 26, 145.0)
	SfxManager.play_voice(prof, "riichi")

func _open_stats_modal() -> void:
	for c in _stats_panel.get_children():
		c.queue_free()

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	_stats_panel.add_child(vb)

	var title := Label.new()
	title.text = I18n.t("stats_title")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	NeonStyle.apply_label(title, 24, NeonStyle.NEON_CYAN)
	vb.add_child(title)

	# Summary row
	var sum_row := HBoxContainer.new()
	sum_row.add_theme_constant_override("separation", 8)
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
	_refresh_selection_visuals()
	if _stats_overlay.visible:
		_open_stats_modal()
	if _guide_modal != null and _guide_modal.visible:
		_guide_modal.refresh()

func _refresh_texts() -> void:
	_title_lbl.text = I18n.t("game_title")
	_subtitle_lbl.text = I18n.t("game_subtitle")
	_guide_btn.text = I18n.t("menu_guide")
	_stats_btn.text = I18n.t("menu_stats")
	_char_section_lbl.text = I18n.t("menu_character")
	_diff_lbl.text = I18n.t("menu_difficulty")
	_mode_lbl.text = I18n.t("menu_match_type")
	_lang_lbl.text = I18n.t("menu_language")
	_res_lbl.text = I18n.t("menu_resolution")
	_start_btn.text = I18n.t("menu_start")
	_quit_btn.text = I18n.t("menu_quit")

	_diff_buttons["easy"].text = I18n.t("diff_easy")
	_diff_buttons["normal"].text = I18n.t("diff_normal")
	_diff_buttons["hard"].text = I18n.t("diff_hard")
	_mode_buttons["single"].text = I18n.t("mode_single")
	_mode_buttons["tonpuu"].text = I18n.t("mode_tonpuu")
	_mode_buttons["hanchan"].text = I18n.t("mode_hanchan")

	_win_mode_btn.text = I18n.t("res_windowed")
	_full_mode_btn.text = I18n.t("res_fullscreen")

	for cid in _char_buttons.keys():
		var prof := CharacterRegistry.get_character(cid)
		if prof != null:
			var nlbl: Label = _char_buttons[cid].find_child("NameLbl", true, false)
			if nlbl != null:
				nlbl.text = prof.get_display_name()

func _refresh_selection_visuals() -> void:
	var prof := CharacterRegistry.get_character(_selected_char_id)
	if prof == null:
		prof = CharacterRegistry.get_default_character()
	if prof != null:
		var changed := (_portrait_rect.profile != prof)
		_selected_char_id = prof.id
		if changed:
			_portrait_rect.setup(prof, "half")
		_portrait_frame.add_theme_stylebox_override("panel", NeonStyle.panel(prof.accent_color, Color("#0b101d"), 2, 4))
		_char_name_lbl.text = prof.get_display_name()
		_char_name_lbl.add_theme_color_override("font_color", prof.accent_color)
		_char_title_lbl.text = prof.get_title()
		_char_bio_lbl.text = prof.get_bio()

	for cid in _char_buttons.keys():
		var cp := CharacterRegistry.get_character(cid)
		var col := cp.accent_color if cp != null else NeonStyle.NEON_CYAN
		var active: bool = (cid == _selected_char_id)
		var btn: Button = _char_buttons[cid]
		btn.add_theme_stylebox_override(
			"normal",
			NeonStyle.panel(col if active else Color("#2b3854"), Color(col.r * 0.25, col.g * 0.25, col.b * 0.25, 0.9) if active else Color("#121a2d"), 2 if active else 1, 2)
		)

	for d_id in _diff_buttons.keys():
		var active: bool = (d_id == _selected_diff)
		NeonStyle.apply_button_style(_diff_buttons[d_id], NeonStyle.NEON_AMBER if active else Color("#3c4b66"), 12)
	for m_id in _mode_buttons.keys():
		var active: bool = (m_id == _selected_mode)
		NeonStyle.apply_button_style(_mode_buttons[m_id], NeonStyle.NEON_CYAN if active else Color("#3c4b66"), 12)
	for code in _lang_buttons.keys():
		var active: bool = (code == I18n.current_locale)
		NeonStyle.apply_button_style(_lang_buttons[code], NeonStyle.NEON_GREEN if active else Color("#3c4b66"), 12)

	NeonStyle.apply_button_style(_win_mode_btn, NeonStyle.NEON_MAGENTA if not Settings.fullscreen else Color("#3c4b66"), 12)
	NeonStyle.apply_button_style(_full_mode_btn, NeonStyle.NEON_MAGENTA if Settings.fullscreen else Color("#3c4b66"), 12)

	_bgm_btn.text = "%s: %s" % [I18n.t("opt_bgm"), "ON" if Settings.bgm_enabled else "OFF"]
	NeonStyle.apply_button_style(_bgm_btn, NeonStyle.NEON_MAGENTA if Settings.bgm_enabled else Color("#3c4b66"), 12)

	_voice_btn.text = "%s: %s" % [I18n.t("opt_voice"), "ON" if Settings.voice_enabled else "OFF"]
	NeonStyle.apply_button_style(_voice_btn, NeonStyle.NEON_AMBER if Settings.voice_enabled else Color("#3c4b66"), 12)

	_sound_btn.text = "%s: %s" % [I18n.t("opt_sound"), "ON" if Settings.sound_enabled else "OFF"]
	NeonStyle.apply_button_style(_sound_btn, NeonStyle.NEON_GREEN if Settings.sound_enabled else Color("#3c4b66"), 12)

	_helper_btn.text = "%s: %s" % [I18n.t("opt_helper"), "ON" if Settings.helper_enabled else "OFF"]
	NeonStyle.apply_button_style(_helper_btn, NeonStyle.NEON_CYAN if Settings.helper_enabled else Color("#3c4b66"), 12)

	_shake_btn.text = "%s: %s" % [I18n.t("opt_shake"), "ON" if Settings.discard_shake_enabled else "OFF"]
	NeonStyle.apply_button_style(_shake_btn, NeonStyle.NEON_AMBER if Settings.discard_shake_enabled else Color("#3c4b66"), 12)

func _on_start_pressed() -> void:
	SfxManager.play("riichi")
	GameSession.player_character_id = _selected_char_id
	GameSession.ai_difficulty = _selected_diff
	GameSession.match_mode = _selected_mode
	var prof := CharacterRegistry.get_character(_selected_char_id)
	var accent := prof.accent_color if prof != null else NeonStyle.NEON_AMBER
	SceneTransition.transition_to("res://src/scenes/table_scene.tscn", accent)
