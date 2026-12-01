extends Control
## Neon Mahjong Parlor — Playable 960x540 Hi-Bit Pixel Riichi Mahjong Table.
## Refined to closely match the Neon Mahjong Parlor concept art:
##   - Trapezoidal mahogany & dithered jade felt backdrop with cyan/amber neon bloom
##   - Beveled cyber-retro center compass with active turn indicators
##   - Centered-pivot symmetrical discard rivers with pixel drop shadows
##   - Strict 12px / 24px Ark Pixel typography for razor-sharp text

const TILE_SHADER := preload("res://assets/shaders/tile_glow.gdshader")

var engine: MatchEngine = MatchEngine.new()
var seat_chars: Array[CharacterProfile] = []
var difficulty: String = "normal"

# Interaction state
var _riichi_arm_mode: bool = false
var _ai_timer: float = 0.0
var _busy_waiting: bool = false
var _hovered_tile_id: int = -1
var _bg_time: float = 0.0
var _round_stats_recorded: bool = false
var _match_stats_recorded: bool = false
var _seat_exprs: Array[String] = ["neutral", "neutral", "neutral", "neutral"]

# Scene layers
var _shake_root: Control
var _table_3d: Table3DView
var _dora_tray: PanelContainer
var _dora_lbl: Label
var _dora_box: HBoxContainer
var _top_bar: HBoxContainer
var _btn_helper: Button
var _btn_speed: Button
var _btn_settings: Button
var _btn_menu: Button

# Seat HUDs
var _seat_panels: Array[PanelContainer] = []
var _seat_avatars: Array[AnimatedPortrait] = []
var _seat_wind_lbls: Array[Label] = []
var _seat_name_lbls: Array[Label] = []
var _seat_bubbles: Array[PanelContainer] = []
var _seat_bubble_lbls: Array[Label] = []
var _seat_bubble_timers: Array[float] = [0.0, 0.0, 0.0, 0.0]

# Dynamic 2D player hand & action overlays (table felt, compass, rivers, melds & opp hands live in _table_3d)
var _player_hand_layer: Control
var _wait_helper_panel: PanelContainer
var _wait_helper_box: HBoxContainer
var _action_bar: GridContainer
var _chi_picker_panel: PanelContainer
var _chi_picker_box: HBoxContainer

# Overlays
var _vfx: VfxOverlay
var _result_overlay: Control
var _result_panel: PanelContainer
var _settings_overlay: Control

func _ready() -> void:
	theme = I18n.get_theme()
	I18n.locale_changed.connect(_on_locale_changed)
	if not Settings.tile_back_color_changed.is_connected(_on_tile_back_color_changed):
		Settings.tile_back_color_changed.connect(_on_tile_back_color_changed)
	seat_chars = GameSession.build_seat_characters()
	difficulty = GameSession.ai_difficulty

	_build_scene_tree()
	_start_new_match()

func _exit_tree() -> void:
	if Settings != null and Settings.tile_back_color_changed.is_connected(_on_tile_back_color_changed):
		Settings.tile_back_color_changed.disconnect(_on_tile_back_color_changed)

func _on_tile_back_color_changed(_color_id: String) -> void:
	# Hot-swap all 2D tiles instantaneously (3D tiles update simultaneously via Table3DView)
	_refresh_dora_tray()
	_refresh_player_hand()
	_update_wait_helper(_hovered_tile_id)

func _load_ui_tex(path: String) -> Texture2D:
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

func _start_new_match() -> void:
	_riichi_arm_mode = false
	_round_stats_recorded = false
	_match_stats_recorded = false
	_result_overlay.visible = false
	var cfg := RulesConfig.from_mode(GameSession.match_mode)
	engine.start_match(cfg)
	_update_dynamic_bgm()
	_refresh_all()
	_schedule_next_step(0.35)

func _build_scene_tree() -> void:
	_shake_root = Control.new()
	_shake_root.size = Vector2(960, 540)
	add_child(_shake_root)

	# True 3D perspective Hi-Bit Mahjong Table (felt, rails, neon strips, 3D compass, rivers, melds, opp hands & walls)
	_table_3d = Table3DView.new()
	_shake_root.add_child(_table_3d)

	_build_dora_tray()
	_build_top_bar()
	_build_seat_huds()

	# Player interactive hand container (14 standing tiles, 44x62 each)
	_player_hand_layer = Control.new()
	_player_hand_layer.position = Vector2(102, 466)
	_player_hand_layer.size = Vector2(640, 74)
	_shake_root.add_child(_player_hand_layer)

	# Tenpai wait helper tooltip bar
	_wait_helper_panel = PanelContainer.new()
	_wait_helper_panel.position = Vector2(104, 424)
	_wait_helper_panel.visible = false
	_wait_helper_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wait_helper_panel.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_CYAN, Color("#0b1222", 0.95), 2, 4))
	_shake_root.add_child(_wait_helper_panel)

	_wait_helper_box = HBoxContainer.new()
	_wait_helper_box.add_theme_constant_override("separation", 5)
	_wait_helper_panel.add_child(_wait_helper_box)

	# Bottom-Right Action Prompt Buttons
	_action_bar = GridContainer.new()
	_action_bar.columns = 2
	_action_bar.position = Vector2(746, 468)
	_action_bar.size = Vector2(206, 66)
	_action_bar.add_theme_constant_override("h_separation", 6)
	_action_bar.add_theme_constant_override("v_separation", 6)
	_shake_root.add_child(_action_bar)

	# Chi combo selector popup
	_chi_picker_panel = PanelContainer.new()
	_chi_picker_panel.position = Vector2(560, 412)
	_chi_picker_panel.visible = false
	_chi_picker_panel.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_GREEN, Color("#0d1728", 0.96), 2, 6))
	_shake_root.add_child(_chi_picker_panel)
	_chi_picker_box = HBoxContainer.new()
	_chi_picker_box.add_theme_constant_override("separation", 8)
	_chi_picker_panel.add_child(_chi_picker_box)

	# VFX & Cut-in overlay
	_vfx = VfxOverlay.new()
	add_child(_vfx)
	_vfx.set_shake_target(_shake_root)

	# Round Result / Match End Overlay
	_result_overlay = ColorRect.new()
	_result_overlay.color = Color(0.03, 0.05, 0.10, 0.78)
	_result_overlay.size = Vector2(960, 540)
	_result_overlay.visible = false
	add_child(_result_overlay)

	_result_panel = PanelContainer.new()
	_result_panel.position = Vector2(100, 44)
	_result_panel.size = Vector2(760, 452)
	_result_panel.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_AMBER, Color("#0e1526", 0.98), 2, 12))
	_result_overlay.add_child(_result_panel)

	_build_settings_overlay()

func _build_dora_tray() -> void:
	_dora_tray = PanelContainer.new()
	_dora_tray.position = Vector2(8, 8)
	_dora_tray.size = Vector2(178, 70)
	_dora_tray.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_CYAN, Color("#0c1424", 0.95), 2, 5))
	_shake_root.add_child(_dora_tray)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 3)
	_dora_tray.add_child(vb)

	_dora_lbl = Label.new()
	NeonStyle.apply_label(_dora_lbl, 12, NeonStyle.NEON_AMBER)
	vb.add_child(_dora_lbl)

	_dora_box = HBoxContainer.new()
	_dora_box.add_theme_constant_override("separation", 3)
	vb.add_child(_dora_box)

func _build_top_bar() -> void:
	_top_bar = HBoxContainer.new()
	_top_bar.position = Vector2(674, 8)
	_top_bar.size = Vector2(278, 28)
	_top_bar.alignment = BoxContainer.ALIGNMENT_END
	_top_bar.add_theme_constant_override("separation", 4)
	_shake_root.add_child(_top_bar)

	_btn_helper = NeonStyle.make_button("?", NeonStyle.NEON_CYAN, Vector2(68, 26), 12)
	_btn_helper.pressed.connect(func():
		SfxManager.play("hover")
		Settings.helper_enabled = not Settings.helper_enabled
		Settings.save_settings()
		_refresh_top_bar()
		_update_wait_helper(-1)
	)
	_top_bar.add_child(_btn_helper)

	_btn_speed = NeonStyle.make_button("1x", NeonStyle.NEON_AMBER, Vector2(36, 26), 12)
	_btn_speed.pressed.connect(func():
		SfxManager.play("hover")
		Settings.ai_speed_fast = not Settings.ai_speed_fast
		Settings.save_settings()
		_refresh_top_bar()
	)
	_top_bar.add_child(_btn_speed)

	_btn_settings = NeonStyle.make_button("", NeonStyle.NEON_MAGENTA, Vector2(54, 26), 12)
	_btn_settings.pressed.connect(func():
		SfxManager.play("hover")
		_open_settings_overlay()
	)
	_top_bar.add_child(_btn_settings)

	_btn_menu = NeonStyle.make_button("", NeonStyle.NEON_CRIMSON, Vector2(68, 26), 12)
	_btn_menu.pressed.connect(func():
		SfxManager.play("clack")
		SceneTransition.transition_to("res://src/scenes/title_screen.tscn", NeonStyle.NEON_CYAN)
	)
	_top_bar.add_child(_btn_menu)

func _build_seat_huds() -> void:
	# All 4 players share the exact same compact vertical portrait card style (84x88),
	# with Top seat positioned cleanly over the top rail/margin so ZERO top-opponent tiles are occluded!
	var rects := [
		Rect2(12, 366, 84, 88),   # 0: Player (aligned on outer left margin — zero meld occlusion!)
		Rect2(864, 174, 84, 88),  # 1: Right (Shimocha)
		Rect2(438, 4, 84, 88),    # 2: Top (Toimen - exact same size & style as other 3 players!)
		Rect2(12, 174, 84, 88),   # 3: Left (Kamicha)
	]
	var bubble_pos := [
		Vector2(102, 376),
		Vector2(674, 174),
		Vector2(528, 16),
		Vector2(102, 174),
	]

	_seat_panels.clear()
	_seat_avatars.clear()
	_seat_wind_lbls.clear()
	_seat_name_lbls.clear()
	_seat_bubbles.clear()
	_seat_bubble_lbls.clear()

	for s in range(4):
		var prof := seat_chars[s]
		var pnl := PanelContainer.new()
		pnl.position = rects[s].position
		pnl.size = rects[s].size
		pnl.add_theme_stylebox_override("panel", NeonStyle.panel(prof.accent_color, Color("#0c1324", 0.96), 2, 4))
		_shake_root.add_child(pnl)
		_seat_panels.append(pnl)

		var av_wrap := Control.new()
		var av := AnimatedPortrait.new()
		av.setup(prof, "avatar")
		av.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		av.set_anchors_preset(Control.PRESET_FULL_RECT)
		av_wrap.add_child(av)
		_seat_avatars.append(av)

		var wbadge := PanelContainer.new()
		wbadge.add_theme_stylebox_override("panel", NeonStyle.panel(Color("#1f304d"), Color("#090f1d", 0.88), 1, 2))
		var wlbl := Label.new()
		NeonStyle.apply_label(wlbl, 12, NeonStyle.NEON_AMBER)
		wbadge.add_child(wlbl)
		_seat_wind_lbls.append(wlbl)

		var nlbl := Label.new()
		nlbl.clip_text = true
		NeonStyle.apply_label(nlbl, 12, Color.WHITE)
		_seat_name_lbls.append(nlbl)

		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 2)
		pnl.add_child(vb)
		av_wrap.custom_minimum_size = Vector2(72, 58)
		wbadge.position = Vector2(52, 0)
		av_wrap.add_child(wbadge)
		vb.add_child(av_wrap)
		nlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vb.add_child(nlbl)

		# Character Speech Bubble
		var bp := PanelContainer.new()
		bp.position = bubble_pos[s]
		bp.visible = false
		bp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bp.add_theme_stylebox_override("panel", NeonStyle.panel(prof.accent_color, Color("#0b1222", 0.96), 2, 5))
		_shake_root.add_child(bp)
		var bl := Label.new()
		NeonStyle.apply_label(bl, 12, Color.WHITE)
		bp.add_child(bl)
		_seat_bubbles.append(bp)
		_seat_bubble_lbls.append(bl)

func _build_settings_overlay() -> void:
	_settings_overlay = ColorRect.new()
	_settings_overlay.color = Color(0.03, 0.05, 0.10, 0.78)
	_settings_overlay.size = Vector2(960, 540)
	_settings_overlay.visible = false
	add_child(_settings_overlay)

	var pnl := PanelContainer.new()
	pnl.name = "SettingsPanel"
	pnl.position = Vector2(266, 74)
	pnl.size = Vector2(428, 390)
	pnl.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_MAGENTA, Color("#0e1628", 0.96), 2, 14))
	_settings_overlay.add_child(pnl)

func _open_settings_overlay() -> void:
	var pnl: PanelContainer = _settings_overlay.get_node("SettingsPanel")
	for c in pnl.get_children():
		c.queue_free()

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	pnl.add_child(vb)

	var title := Label.new()
	title.text = I18n.t("menu_settings")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	NeonStyle.apply_label(title, 24, NeonStyle.NEON_MAGENTA)
	vb.add_child(title)

	# Language buttons — strictly ordered: 简体 / 繁體 / EN / 日本語
	var l_lbl := Label.new()
	l_lbl.text = I18n.t("menu_language")
	NeonStyle.apply_label(l_lbl, 12, NeonStyle.NEON_GREEN)
	vb.add_child(l_lbl)
	var l_row := HBoxContainer.new()
	l_row.add_theme_constant_override("separation", 4)
	vb.add_child(l_row)
	var lang_names := {"zh_CN": "简体", "zh_TW": "繁體", "en": "EN", "ja": "日本語"}
	for code in I18n.SUPPORTED_LOCALES:
		var b := NeonStyle.make_button(lang_names[code], NeonStyle.NEON_GREEN if code == I18n.current_locale else Color("#3c4b66"), Vector2(0, 26), 12)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cap: String = code
		b.pressed.connect(func():
			I18n.set_locale(cap)
			Settings.locale = cap
			Settings.save_settings()
			_open_settings_overlay()
		)
		l_row.add_child(b)

	# Hot-swappable Tile Back Color (Green / Blue / Yellow / Pink)
	var tc_lbl := Label.new()
	tc_lbl.text = I18n.t("opt_tile_color")
	NeonStyle.apply_label(tc_lbl, 12, NeonStyle.NEON_AMBER)
	vb.add_child(tc_lbl)
	var tc_row := HBoxContainer.new()
	tc_row.add_theme_constant_override("separation", 4)
	vb.add_child(tc_row)
	for cid: String in Settings.TILE_BACK_COLORS:
		var b := NeonStyle.make_button(
			I18n.t("tile_color_" + cid),
			TileAtlas.get_color_accent(cid) if cid == Settings.tile_back_color else Color("#3c4b66"),
			Vector2(0, 26), 12
		)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cap_c := cid
		b.pressed.connect(func():
			SfxManager.play("hover")
			Settings.set_tile_back_color(cap_c)
			_open_settings_overlay()
		)
		tc_row.add_child(b)

	# Display mode buttons (Windowed / Fullscreen)
	var r_lbl := Label.new()
	r_lbl.text = I18n.t("menu_resolution")
	NeonStyle.apply_label(r_lbl, 12, NeonStyle.NEON_CYAN)
	vb.add_child(r_lbl)
	var disp_row := HBoxContainer.new()
	disp_row.add_theme_constant_override("separation", 6)
	vb.add_child(disp_row)

	var win_btn := NeonStyle.make_button(
		I18n.t("res_windowed"),
		NeonStyle.NEON_CYAN if not Settings.fullscreen else Color("#3c4b66"),
		Vector2(0, 26), 12
	)
	win_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	win_btn.pressed.connect(func():
		Settings.set_fullscreen(false)
		_open_settings_overlay()
	)
	disp_row.add_child(win_btn)

	var full_btn := NeonStyle.make_button(
		I18n.t("res_fullscreen"),
		NeonStyle.NEON_CYAN if Settings.fullscreen else Color("#3c4b66"),
		Vector2(0, 26), 12
	)
	full_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	full_btn.pressed.connect(func():
		Settings.set_fullscreen(true)
		_open_settings_overlay()
	)
	disp_row.add_child(full_btn)

	# Audio & Shake toggles (2x2 crisp pixel buttons)
	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 6)
	vb.add_child(row1)

	var bgm_btn := NeonStyle.make_button(
		"%s: %s" % [I18n.t("opt_bgm"), "ON" if Settings.bgm_enabled else "OFF"],
		NeonStyle.NEON_MAGENTA if Settings.bgm_enabled else Color("#3c4b66"),
		Vector2(0, 26), 12
	)
	bgm_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bgm_btn.pressed.connect(func():
		Settings.bgm_enabled = not Settings.bgm_enabled
		Settings.save_settings()
		_open_settings_overlay()
	)
	row1.add_child(bgm_btn)

	var voice_btn := NeonStyle.make_button(
		"%s: %s" % [I18n.t("opt_voice"), "ON" if Settings.voice_enabled else "OFF"],
		NeonStyle.NEON_AMBER if Settings.voice_enabled else Color("#3c4b66"),
		Vector2(0, 26), 12
	)
	voice_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	voice_btn.pressed.connect(func():
		Settings.voice_enabled = not Settings.voice_enabled
		Settings.save_settings()
		_open_settings_overlay()
	)
	row1.add_child(voice_btn)

	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 6)
	vb.add_child(row2)

	var snd_btn := NeonStyle.make_button(
		"%s: %s" % [I18n.t("opt_sound"), "ON" if Settings.sound_enabled else "OFF"],
		NeonStyle.NEON_GREEN if Settings.sound_enabled else Color("#3c4b66"),
		Vector2(0, 26), 12
	)
	snd_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	snd_btn.pressed.connect(func():
		Settings.sound_enabled = not Settings.sound_enabled
		Settings.save_settings()
		_open_settings_overlay()
	)
	row2.add_child(snd_btn)

	var shake_btn := NeonStyle.make_button(
		"%s: %s" % [I18n.t("opt_shake"), "ON" if Settings.discard_shake_enabled else "OFF"],
		NeonStyle.NEON_AMBER if Settings.discard_shake_enabled else Color("#3c4b66"),
		Vector2(0, 26), 12
	)
	shake_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shake_btn.pressed.connect(func():
		Settings.discard_shake_enabled = not Settings.discard_shake_enabled
		Settings.save_settings()
		_open_settings_overlay()
	)
	row2.add_child(shake_btn)

	var close_btn := NeonStyle.make_button(I18n.t("menu_close"), NeonStyle.NEON_AMBER, Vector2(0, 30), 12)
	close_btn.pressed.connect(func(): _settings_overlay.visible = false)
	vb.add_child(close_btn)

	_settings_overlay.visible = true

func _process(delta: float) -> void:
	_bg_time += delta

	for s in range(4):
		if _seat_bubble_timers[s] > 0.0:
			_seat_bubble_timers[s] -= delta
			if _seat_bubble_timers[s] <= 0.0:
				_seat_bubbles[s].visible = false

	if _busy_waiting and not _result_overlay.visible:
		_ai_timer -= delta
		if _ai_timer <= 0.0:
			_busy_waiting = false
			_step_game_loop()

func _update_dynamic_bgm() -> void:
	## Calm -> Intense dynamic BGM pacing (similar to 欢乐斗地主):
	##   Early/Mid round: calm smooth parlor Lo-Fi ("match")
	##   Climax (Riichi declared, <= 20 tiles left, or All-Last): intense arcade ("riichi")
	var any_riichi := engine.is_riichi[0] or engine.is_riichi[1] or engine.is_riichi[2] or engine.is_riichi[3]
	var low_wall := engine.get_wall_remaining() <= 20
	var is_all_last := (
		engine.rules.match_mode != "single"
		and engine.round_wind == engine.rules.max_round_wind()
		and engine.round_index == engine.rules.max_rounds_in_wind() - 1
	)
	if any_riichi or low_wall or is_all_last:
		BgmManager.play_track("riichi", 0.45)
	else:
		BgmManager.play_track("match", 0.55)

func _schedule_next_step(delay_normal: float = 0.28) -> void:
	_ai_timer = delay_normal * (0.42 if Settings.ai_speed_fast else 1.0)
	_busy_waiting = true

func _step_game_loop() -> void:
	if engine.phase == MatchEngine.Phase.ROUND_OVER:
		_show_round_result()
		return
	if engine.phase == MatchEngine.Phase.MATCH_OVER:
		_show_match_end()
		return

	if engine.phase == MatchEngine.Phase.WAIT_SELF_ACTION:
		var s := engine.turn_seat
		if s == 0:
			var acts := engine.get_self_actions(0)
			if engine.is_riichi[0] and (not acts["can_tsumo"]) and acts["ankan_types"].is_empty():
				_execute_discard_with_fx(0, engine.drawn_tile_id, false)
			else:
				_refresh_all()
			return
		else:
			var act := AiPlayer.choose_self_action(engine, s, difficulty, seat_chars[s].ai_profile)
			_perform_ai_self_action(s, act)
			return

	if engine.phase == MatchEngine.Phase.WAIT_CLAIMS:
		var pending := engine.pending_claim_seats.duplicate()
		var human_pending := (0 in pending) and not engine.submitted_claims.has(0)
		for s in pending:
			if s == 0 or engine.submitted_claims.has(s):
				continue
			var cl := AiPlayer.choose_claim_action(engine, s, difficulty, seat_chars[s].ai_profile)
			var ctype: String = str(cl.get("type", "skip"))
			engine.submit_claim(s, cl)
			if ctype != "skip" and ctype != "ron" and not human_pending:
				_announce_call_fx(s, ctype)

		if engine.phase == MatchEngine.Phase.WAIT_CLAIMS and (0 in engine.pending_claim_seats) and not engine.submitted_claims.has(0):
			_refresh_all()
			return

		if engine.phase == MatchEngine.Phase.ROUND_OVER and str(engine.last_round_result.get("type", "")) == "ron":
			var winners: Array = engine.last_round_result.get("winners", [])
			if not winners.is_empty():
				_announce_win_fx(int(winners[0]["seat"]), "ron")
			_refresh_all()
			_schedule_next_step(1.05)
			return

		_refresh_all()
		_schedule_next_step(0.32)

func _perform_ai_self_action(seat: int, act: Dictionary) -> void:
	match act["action"]:
		"tsumo":
			engine.do_tsumo(seat)
			_announce_win_fx(seat, "tsumo")
			_refresh_all()
			_schedule_next_step(1.05)
		"ankan":
			_announce_call_fx(seat, "kan")
			engine.do_ankan(seat, int(act["tile_type"]))
			_refresh_all()
			_schedule_next_step(0.45)
		"shouminkan":
			_announce_call_fx(seat, "kan")
			engine.do_shouminkan(seat, int(act["tile_id"]))
			_refresh_all()
			_schedule_next_step(0.45)
		"kyuushu":
			engine.do_kyuushu_draw(seat)
			_refresh_all()
			_schedule_next_step(0.5)
		_:
			_execute_discard_with_fx(seat, int(act["tile_id"]), bool(act.get("riichi", false)))

func _execute_discard_with_fx(seat: int, tile_id: int, declare_riichi: bool) -> void:
	_riichi_arm_mode = false
	_chi_picker_panel.visible = false
	_wait_helper_panel.visible = false

	var ok := engine.do_discard(seat, tile_id, declare_riichi)
	if not ok:
		return

	if declare_riichi:
		SfxManager.play("riichi")
		_update_dynamic_bgm()
		var prof := seat_chars[seat]
		SfxManager.play_voice(prof, "riichi")
		_bounce_seat_hud(seat)
		_show_bubble(seat, prof.get_line("riichi"))
		_vfx.show_cutin(prof, I18n.t("act_riichi") + "!", prof.get_line("riichi"), 0.90)
		_refresh_all()
		_schedule_next_step(1.00)
	else:
		SfxManager.play("clack")
		_update_dynamic_bgm()
		if Settings.discard_shake_enabled:
			_vfx.trigger_shake(1.5, 0.06)
		_refresh_all()
		_schedule_next_step(0.24)

func _announce_call_fx(seat: int, ctype: String) -> void:
	SfxManager.play("call")
	var prof := seat_chars[seat]
	var key := "act_ron"
	var line_key := "ron"
	var col := prof.accent_color
	match ctype:
		"pon":
			key = "act_pon"; line_key = "pon"; col = NeonStyle.NEON_CYAN
		"chi":
			key = "act_chi"; line_key = "chi"; col = NeonStyle.NEON_GREEN
		"kan", "daiminkan":
			key = "act_kan"; line_key = "kan"; col = NeonStyle.NEON_MAGENTA
		"ron":
			_announce_win_fx(seat, "ron")
			return
	SfxManager.play_voice(prof, line_key)
	_bounce_seat_hud(seat)
	_show_bubble(seat, prof.get_line(line_key))
	var anchors: Array[Vector2] = [Vector2(480, 380), Vector2(720, 235), Vector2(480, 120), Vector2(240, 235)]
	var seat_anchor: Vector2 = anchors[seat]
	_vfx.show_call_banner(I18n.t(key) + "!", col, seat_anchor)
	_vfx.spawn_themed_burst(seat_anchor, prof.vfx_theme, col, prof.secondary_color, 22, 135.0)
	_vfx.trigger_shake(3.0, 0.12)

func _announce_win_fx(seat: int, wtype: String) -> void:
	var prof := seat_chars[seat]
	var rank_badge := ""
	var is_grand := false
	var is_yakuman := false

	var rres := engine.last_round_result
	for w in rres.get("winners", []):
		if int(w["seat"]) == seat:
			var lk := str(w["eval"].get("limit_key", ""))
			if lk != "":
				rank_badge = I18n.t(lk) + "!"
				is_grand = true
				if lk == "limit_yakuman" or lk == "limit_double_yakuman":
					is_yakuman = true

	SfxManager.play("yakuman" if is_yakuman else "win")
	SfxManager.play_voice(prof, wtype)
	_bounce_seat_hud(seat)

	var loser_seat: int = int(rres.get("loser_seat", -1))
	if loser_seat >= 0 and loser_seat < 4 and loser_seat != seat:
		_show_bubble(loser_seat, seat_chars[loser_seat].get_line("deal_in"))

	var headline := (I18n.t("act_tsumo") if wtype == "tsumo" else I18n.t("act_ron")) + "!"
	_show_bubble(seat, prof.get_line(wtype))
	_vfx.show_cutin(prof, headline, prof.get_line(wtype), 1.15 if is_grand else 0.95, rank_badge, is_grand)

func _bounce_seat_hud(seat: int) -> void:
	if seat < 0 or seat >= _seat_panels.size():
		return
	var pnl := _seat_panels[seat]
	pnl.pivot_offset = pnl.size * 0.5
	pnl.scale = Vector2(1.14, 1.14)
	var tw := create_tween()
	tw.tween_property(pnl, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _show_bubble(seat: int, text: String) -> void:
	if text == "":
		return
	var bp := _seat_bubbles[seat]
	_seat_bubble_lbls[seat].text = text
	bp.visible = true
	bp.scale = Vector2(0.75, 0.75)
	var tw := create_tween()
	tw.tween_property(bp, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_seat_bubble_timers[seat] = 2.8

func _on_locale_changed(_code: String) -> void:
	theme = I18n.get_theme()
	_refresh_all()
	if _result_overlay.visible:
		if engine.phase == MatchEngine.Phase.MATCH_OVER:
			_show_match_end()
		else:
			_show_round_result()

# ==================== UI RENDERING ====================

func _refresh_all() -> void:
	_refresh_top_bar()
	_refresh_dora_tray()
	_sync_table_3d()
	_refresh_seat_huds()
	_refresh_player_hand()
	_refresh_action_buttons()

func _refresh_top_bar() -> void:
	_btn_helper.text = I18n.t("wait_hint") + (":ON" if Settings.helper_enabled else ":OFF")
	NeonStyle.apply_button_style(_btn_helper, NeonStyle.NEON_CYAN if Settings.helper_enabled else Color("#46536b"), 12)
	_btn_speed.text = "2x" if Settings.ai_speed_fast else "1x"
	_btn_settings.text = I18n.t("menu_settings")
	_btn_menu.text = I18n.t("menu_back")

func _refresh_dora_tray() -> void:
	_dora_lbl.text = I18n.t("dora_label")
	for c in _dora_box.get_children():
		c.queue_free()
	var inds := engine.get_dora_indicators()
	for i in range(5):
		var tr := TextureRect.new()
		tr.custom_minimum_size = Vector2(30, 42)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		if i < inds.size():
			tr.texture = TileAtlas.get_hand_tex(inds[i], engine.rules.aka_dora_enabled)
		else:
			tr.texture = TileAtlas.get_hand_tex_by_code("back")
		_dora_box.add_child(tr)

func _sync_table_3d() -> void:
	if _table_3d == null:
		return
	var wind_str := I18n.t("wind_%d" % engine.round_wind)
	var round_title := I18n.t("round_fmt", {"wind": wind_str, "num": engine.round_index + 1})

	# Map logical seats -> visual slots 0(Bottom), 1(Right), 2(Top), 3(Left)
	var scores_v: Array[int] = [0, 0, 0, 0]
	var riichi_v: Array[bool] = [false, false, false, false]
	var counts_v: Array[int] = [0, 0, 0, 0]
	var discards_v: Array = [[], [], [], []]
	var melds_v: Array = [[], [], [], []]

	for s in range(4):
		scores_v[s] = engine.scores[s]
		riichi_v[s] = engine.is_riichi[s]
		counts_v[s] = engine.hands[s].size()
		discards_v[s] = engine.discards[s]
		var formatted_melds: Array = []
		for m in engine.melds[s]:
			var fm: Dictionary = m.duplicate()
			var fseat: int = int(m.get("from_seat", s))
			fm["from_rel"] = (fseat - s + 4) % 4
			formatted_melds.append(fm)
		melds_v[s] = formatted_melds

	var turn_vs := engine.turn_seat if engine.phase == MatchEngine.Phase.WAIT_SELF_ACTION else -1
	_table_3d.sync_from_state({
		"player_count": 4,
		"round_title": round_title,
		"wall_remaining": engine.get_wall_remaining(),
		"honba": engine.honba,
		"riichi_sticks": engine.riichi_sticks,
		"scores": scores_v,
		"turn_visual_seat": turn_vs,
		"is_riichi": riichi_v,
		"opp_hand_counts": counts_v,
		"discards": discards_v,
		"melds": melds_v,
		"last_discard_visual_seat": engine.last_discard_seat,
		"last_discard_tile_id": engine.last_discard_tile_id,
		"aka_dora_enabled": engine.rules.aka_dora_enabled,
	})

func _refresh_seat_huds() -> void:
	var any_other_riichi := [false, false, false, false]
	for s in range(4):
		for o in range(4):
			if o != s and engine.is_riichi[o]:
				any_other_riichi[s] = true

	for s in range(4):
		var prof := seat_chars[s]
		var sw := engine.seat_wind_of(s)
		var is_active := (engine.turn_seat == s and engine.phase == MatchEngine.Phase.WAIT_SELF_ACTION)
		var border_col := prof.accent_color if is_active else prof.accent_color.darkened(0.45)
		_seat_panels[s].add_theme_stylebox_override("panel", NeonStyle.panel(border_col, Color("#0c1324", 0.96), 2 if is_active else 1, 4))
		_seat_wind_lbls[s].text = I18n.t("wind_%d" % sw)
		_seat_wind_lbls[s].add_theme_color_override("font_color", NeonStyle.NEON_AMBER if sw == 0 else NeonStyle.NEON_CYAN)
		_seat_name_lbls[s].text = prof.get_display_name()

		var expr := "neutral"
		if engine.is_riichi[s]:
			expr = "confident"
		elif engine.phase == MatchEngine.Phase.ROUND_OVER:
			var rres := engine.last_round_result
			var won := false
			for w in rres.get("winners", []):
				if int(w["seat"]) == s:
					won = true
			if won:
				expr = "confident"
			elif int(rres.get("loser_seat", -1)) == s:
				expr = "sweat"
		elif any_other_riichi[s]:
			expr = "sweat"
		_seat_exprs[s] = expr
		_seat_avatars[s].set_expression(expr)

func _refresh_player_hand() -> void:
	for c in _player_hand_layer.get_children():
		c.queue_free()

	var h: Array[int] = engine.hands[0]
	var is_my_turn := (engine.phase == MatchEngine.Phase.WAIT_SELF_ACTION and engine.turn_seat == 0)
	var acts := engine.get_self_actions(0) if is_my_turn else {}
	var riichi_list: Array = acts.get("riichi_discards", [])
	var legal_discards: Array[int] = []
	if is_my_turn:
		legal_discards = engine.get_legal_discards(0)

	var dora_types: Array[int] = []
	for ind in engine.get_dora_indicators():
		dora_types.append(MahjongTile.next_dora_type(ind >> 2))

	var display_order: Array[int] = []
	var drawn_id := engine.drawn_tile_id if is_my_turn else -1
	for tid in h:
		if tid != drawn_id:
			display_order.append(tid)
	MahjongTile.sort_ids(display_order)
	var has_drawn := (drawn_id != -1 and drawn_id in h)
	if has_drawn:
		display_order.append(drawn_id)

	var x := 0.0
	for idx in range(display_order.size()):
		var tid := display_order[idx]
		if has_drawn and idx == display_order.size() - 1:
			x += 10.0

		# Crisp standing drop shadow underneath each player tile
		var tshad := ColorRect.new()
		tshad.color = Color(0.0, 0.0, 0.0, 0.45)
		tshad.position = Vector2(x + 2.0, 12.0)
		tshad.size = Vector2(44, 60)
		tshad.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_player_hand_layer.add_child(tshad)

		var btn := TextureButton.new()
		btn.texture_normal = TileAtlas.get_hand_tex(tid, engine.rules.aka_dora_enabled)
		btn.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		btn.modulate = Color(1.06, 1.055, 1.045)
		btn.position = Vector2(x, 8.0)
		btn.size = Vector2(44, 62)
		btn.focus_mode = Control.FOCUS_NONE

		var mat := ShaderMaterial.new()
		mat.shader = TILE_SHADER
		var is_dora := ((tid >> 2) in dora_types) or (engine.rules.aka_dora_enabled and MahjongTile.is_red_five(tid))
		mat.set_shader_parameter("is_dora", is_dora)

		var clickable := false
		if is_my_turn:
			if _riichi_arm_mode:
				clickable = tid in riichi_list
				mat.set_shader_parameter("is_riichi_choice", clickable)
				mat.set_shader_parameter("is_dimmed", not clickable)
			else:
				clickable = tid in legal_discards
				mat.set_shader_parameter("is_dimmed", not clickable)
		btn.material = mat
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if clickable else Control.CURSOR_ARROW

		var cap_tid := tid
		var cap_btn := btn
		var cap_mat := mat
		var cap_click := clickable

		btn.mouse_entered.connect(func():
			_hovered_tile_id = cap_tid
			cap_mat.set_shader_parameter("is_hovered", true)
			if _table_3d != null:
				_table_3d.highlight_tile_type(cap_tid >> 2)
			if not cap_click:
				return
			var tw := create_tween()
			tw.tween_property(cap_btn, "position:y", 0.0, 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			_update_wait_helper(cap_tid)
		)
		btn.mouse_exited.connect(func():
			if _hovered_tile_id == cap_tid:
				_hovered_tile_id = -1
				if _table_3d != null:
					_table_3d.highlight_tile_type(-1)
			cap_mat.set_shader_parameter("is_hovered", false)
			var tw := create_tween()
			tw.tween_property(cap_btn, "position:y", 8.0, 0.07)
			_update_wait_helper(-1)
		)
		btn.pressed.connect(func():
			if not cap_click:
				return
			if _table_3d != null:
				_table_3d.highlight_tile_type(-1)
			_execute_discard_with_fx(0, cap_tid, _riichi_arm_mode)
		)

		_player_hand_layer.add_child(btn)
		x += 44.0

	_update_wait_helper(-1)

func _update_wait_helper(hover_discard_tid: int) -> void:
	if not Settings.helper_enabled:
		_wait_helper_panel.visible = false
		return
	var h: Array[int] = engine.hands[0].duplicate()
	var m_cnt: int = engine.melds[0].size()

	if hover_discard_tid != -1 and (hover_discard_tid in h):
		h.erase(hover_discard_tid)
	elif h.size() % 3 == 2:
		_wait_helper_panel.visible = false
		return

	var waits := ShantenCalc.get_tenpai_waits(MahjongTile.counts34_from_ids(h), m_cnt)
	if waits.is_empty():
		_wait_helper_panel.visible = false
		return

	for c in _wait_helper_box.get_children():
		c.queue_free()

	var lbl := Label.new()
	lbl.text = I18n.t("wait_hint") + ":"
	NeonStyle.apply_label(lbl, 12, NeonStyle.NEON_CYAN)
	_wait_helper_box.add_child(lbl)

	var visible := engine.get_visible_counts34(0)
	for wt in waits:
		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation", 2)
		var icon := TextureRect.new()
		icon.texture = TileAtlas.get_hand_tex_by_code(MahjongTile.type_code(wt))
		icon.custom_minimum_size = Vector2(24, 34)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		item.add_child(icon)
		var cnt_lbl := Label.new()
		cnt_lbl.text = I18n.t("wait_left", {"n": maxi(0, 4 - visible[wt])})
		NeonStyle.apply_label(cnt_lbl, 12, NeonStyle.NEON_AMBER)
		item.add_child(cnt_lbl)
		_wait_helper_box.add_child(item)

	if engine.is_furiten(0):
		var flbl := Label.new()
		flbl.text = "[" + I18n.t("furiten_warn") + "]"
		NeonStyle.apply_label(flbl, 12, NeonStyle.NEON_CRIMSON)
		_wait_helper_box.add_child(flbl)

	_wait_helper_panel.visible = true

func _refresh_action_buttons() -> void:
	for c in _action_bar.get_children():
		c.queue_free()
	_chi_picker_panel.visible = false

	if engine.phase == MatchEngine.Phase.WAIT_SELF_ACTION and engine.turn_seat == 0:
		var acts := engine.get_self_actions(0)
		if acts["can_tsumo"]:
			var b := NeonStyle.make_button(I18n.t("act_tsumo"), NeonStyle.NEON_CRIMSON, Vector2(98, 30), 12)
			b.pressed.connect(func():
				engine.do_tsumo(0)
				_announce_win_fx(0, "tsumo")
				_refresh_all()
				_schedule_next_step(1.05)
			)
			_action_bar.add_child(b)

		if acts["can_riichi"]:
			var col := Color.WHITE if _riichi_arm_mode else NeonStyle.NEON_AMBER
			var b := NeonStyle.make_button(I18n.t("act_riichi"), col, Vector2(98, 30), 12)
			b.pressed.connect(func():
				SfxManager.play("hover")
				_riichi_arm_mode = not _riichi_arm_mode
				_refresh_player_hand()
				_refresh_action_buttons()
			)
			_action_bar.add_child(b)

		if not acts["ankan_types"].is_empty():
			var kt: int = acts["ankan_types"][0]
			var b := NeonStyle.make_button(I18n.t("act_kan"), NeonStyle.NEON_MAGENTA, Vector2(98, 30), 12)
			b.pressed.connect(func():
				_announce_call_fx(0, "kan")
				engine.do_ankan(0, kt)
				_refresh_all()
				_schedule_next_step(0.35)
			)
			_action_bar.add_child(b)
		elif not acts["shouminkan_tiles"].is_empty():
			var ktid: int = acts["shouminkan_tiles"][0]
			var b := NeonStyle.make_button(I18n.t("act_kan"), NeonStyle.NEON_MAGENTA, Vector2(98, 30), 12)
			b.pressed.connect(func():
				_announce_call_fx(0, "kan")
				engine.do_shouminkan(0, ktid)
				_refresh_all()
				_schedule_next_step(0.35)
			)
			_action_bar.add_child(b)

		if acts["can_kyuushu"]:
			var b := NeonStyle.make_button(I18n.t("act_kyuushu"), Color("#8ea2c0"), Vector2(98, 30), 12)
			b.pressed.connect(func():
				engine.do_kyuushu_draw(0)
				_refresh_all()
				_schedule_next_step(0.4)
			)
			_action_bar.add_child(b)
		return

	if engine.phase == MatchEngine.Phase.WAIT_CLAIMS and (0 in engine.pending_claim_seats) and not engine.submitted_claims.has(0):
		var opts := engine.get_claim_options(0)
		if opts["can_ron"]:
			var b := NeonStyle.make_button(I18n.t("act_ron"), NeonStyle.NEON_CRIMSON, Vector2(98, 30), 12)
			b.pressed.connect(func():
				engine.submit_claim(0, {"type": "ron"})
				_announce_win_fx(0, "ron")
				_refresh_all()
				_schedule_next_step(1.05)
			)
			_action_bar.add_child(b)

		if opts["can_pon"]:
			var ptiles: Array = opts["pon_tiles"]
			var b := NeonStyle.make_button(I18n.t("act_pon"), NeonStyle.NEON_CYAN, Vector2(98, 30), 12)
			b.pressed.connect(func():
				_announce_call_fx(0, "pon")
				engine.submit_claim(0, {"type": "pon", "tiles": ptiles})
				_refresh_all()
				_schedule_next_step(0.25)
			)
			_action_bar.add_child(b)

		if opts["can_daiminkan"]:
			var ktiles: Array = opts["daiminkan_tiles"]
			var b := NeonStyle.make_button(I18n.t("act_kan"), NeonStyle.NEON_MAGENTA, Vector2(98, 30), 12)
			b.pressed.connect(func():
				_announce_call_fx(0, "kan")
				engine.submit_claim(0, {"type": "daiminkan", "tiles": ktiles})
				_refresh_all()
				_schedule_next_step(0.35)
			)
			_action_bar.add_child(b)

		if not opts["chi_combos"].is_empty():
			var combos: Array = opts["chi_combos"]
			var b := NeonStyle.make_button(I18n.t("act_chi"), NeonStyle.NEON_GREEN, Vector2(98, 30), 12)
			b.pressed.connect(func():
				if combos.size() == 1:
					_announce_call_fx(0, "chi")
					engine.submit_claim(0, {"type": "chi", "tiles": combos[0]})
					_refresh_all()
					_schedule_next_step(0.25)
				else:
					_show_chi_picker(combos)
			)
			_action_bar.add_child(b)

		var skip_b := NeonStyle.make_button(I18n.t("act_skip"), Color("#6d7b94"), Vector2(98, 30), 12)
		skip_b.pressed.connect(func():
			SfxManager.play("hover")
			engine.submit_claim(0, {"type": "skip"})
			_refresh_all()
			_schedule_next_step(0.2)
		)
		_action_bar.add_child(skip_b)

func _show_chi_picker(combos: Array) -> void:
	for c in _chi_picker_box.get_children():
		c.queue_free()
	for combo in combos:
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(64, 42)
		btn.focus_mode = Control.FOCUS_NONE
		NeonStyle.apply_button_style(btn, NeonStyle.NEON_GREEN, 12)
		var hb := HBoxContainer.new()
		hb.alignment = BoxContainer.ALIGNMENT_CENTER
		hb.set_anchors_preset(Control.PRESET_FULL_RECT)
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(hb)
		for tid in combo:
			var tr := TextureRect.new()
			tr.texture = TileAtlas.get_hand_tex(int(tid), engine.rules.aka_dora_enabled)
			tr.custom_minimum_size = Vector2(26, 36)
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			hb.add_child(tr)
		var cap_combo: Array = combo
		btn.pressed.connect(func():
			_chi_picker_panel.visible = false
			_announce_call_fx(0, "chi")
			engine.submit_claim(0, {"type": "chi", "tiles": cap_combo})
			_refresh_all()
			_schedule_next_step(0.25)
		)
		_chi_picker_box.add_child(btn)
	_chi_picker_panel.visible = true

# ==================== ROUND RESULT & MATCH END ====================

func _show_round_result() -> void:
	var res := engine.last_round_result
	for c in _result_panel.get_children():
		c.queue_free()

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	_result_panel.add_child(vb)

	var rtype: String = str(res.get("type", "draw"))

	if rtype == "tsumo" or rtype == "ron":
		if not _round_stats_recorded:
			_round_stats_recorded = true
			for win_entry in res.get("winners", []):
				if int(win_entry["seat"]) == 0:
					StatsManager.record_player_win(win_entry["eval"])
		var w: Dictionary = res["winners"][0]
		var wseat: int = w["seat"]
		var eval: Dictionary = w["eval"]
		var prof := seat_chars[wseat]

		if str(eval["limit_key"]) == "limit_yakuman" or str(eval["limit_key"]) == "limit_double_yakuman":
			SfxManager.play("yakuman")

		_result_panel.add_theme_stylebox_override("panel", NeonStyle.panel(prof.accent_color, Color("#0e1526", 0.98), 2, 12))

		var header := HBoxContainer.new()
		header.add_theme_constant_override("separation", 10)
		vb.add_child(header)

		var av := TextureRect.new()
		av.texture = prof.get_avatar("confident")
		av.custom_minimum_size = Vector2(56, 56)
		av.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		av.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		av.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		header.add_child(av)

		var hinfo := VBoxContainer.new()
		hinfo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		header.add_child(hinfo)

		var title_l := Label.new()
		var kind_txt := I18n.t("res_tsumo") if rtype == "tsumo" else I18n.t("res_ron")
		title_l.text = "%s — %s" % [prof.get_display_name(), kind_txt]
		NeonStyle.apply_label(title_l, 24, prof.accent_color)
		hinfo.add_child(title_l)

		var rank_str := ""
		if str(eval["limit_key"]) != "":
			rank_str = " · " + I18n.t(str(eval["limit_key"]))
		var score_l := Label.new()
		score_l.text = "%s%s  (%s)" % [
			I18n.t("han_fu_fmt", {"han": eval["han"], "fu": eval["fu"]}),
			rank_str,
			I18n.t("pts_fmt", {"pts": eval["total_win_points"]}),
		]
		NeonStyle.apply_label(score_l, 12, NeonStyle.NEON_AMBER)
		hinfo.add_child(score_l)

		# Winning Hand Tiles Strip
		var hand_row := HBoxContainer.new()
		hand_row.add_theme_constant_override("separation", 2)
		vb.add_child(hand_row)
		var win_tid: int = w["win_tile"]
		var closed_h: Array = w["hand"].duplicate()
		closed_h.erase(win_tid)
		var sorted_c: Array[int] = []
		for t in closed_h:
			sorted_c.append(int(t))
		MahjongTile.sort_ids(sorted_c)
		for tid in sorted_c:
			hand_row.add_child(_make_result_tile(tid))
		var gap := Control.new()
		gap.custom_minimum_size = Vector2(8, 1)
		hand_row.add_child(gap)
		var wtile := _make_result_tile(win_tid)
		wtile.modulate = Color(1.2, 1.15, 0.9, 1.0)
		hand_row.add_child(wtile)

		for m in w["melds"]:
			var mgap := Control.new()
			mgap.custom_minimum_size = Vector2(8, 1)
			hand_row.add_child(mgap)
			for mtid in m["tiles"]:
				hand_row.add_child(_make_result_tile(int(mtid)))

		# Dora & Ura-Dora Strip
		var dora_row := HBoxContainer.new()
		dora_row.add_theme_constant_override("separation", 6)
		vb.add_child(dora_row)
		var dl := Label.new()
		dl.text = I18n.t("dora_label") + ":"
		NeonStyle.apply_label(dl, 12, NeonStyle.NEON_CYAN)
		dora_row.add_child(dl)
		for ind in res.get("dora_indicators", []):
			dora_row.add_child(_make_result_tile(int(ind), Vector2(22, 30)))
		if bool(w["is_riichi"]):
			var ul := Label.new()
			ul.text = "  " + I18n.t("ura_dora_label") + ":"
			NeonStyle.apply_label(ul, 12, NeonStyle.NEON_MAGENTA)
			dora_row.add_child(ul)
			for uind in res.get("ura_dora_indicators", []):
				dora_row.add_child(_make_result_tile(int(uind), Vector2(22, 30)))

		# Yaku Grid (2 columns)
		var yaku_grid := GridContainer.new()
		yaku_grid.columns = 2
		yaku_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
		yaku_grid.add_theme_constant_override("h_separation", 24)
		yaku_grid.add_theme_constant_override("v_separation", 4)
		vb.add_child(yaku_grid)
		for y in eval["yaku"]:
			var ycard := PanelContainer.new()
			ycard.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			ycard.add_theme_stylebox_override("panel", NeonStyle.panel(Color("#253756"), Color("#121c33", 0.92), 1, 5))
			var row := HBoxContainer.new()
			row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			ycard.add_child(row)
			var yn := Label.new()
			yn.text = I18n.t(str(y["key"]))
			yn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			NeonStyle.apply_label(yn, 12, NeonStyle.NEON_AMBER if bool(y["is_yakuman"]) else NeonStyle.TEXT_MAIN)
			row.add_child(yn)
			var yh := Label.new()
			yh.text = I18n.t("limit_yakuman") if bool(y["is_yakuman"]) else ("%d" % int(y["han"]))
			NeonStyle.apply_label(yh, 12, NeonStyle.NEON_CYAN)
			row.add_child(yh)
			yaku_grid.add_child(ycard)
	else:
		_result_panel.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_CYAN, Color("#0e1526", 0.98), 2, 12))
		var title_l := Label.new()
		title_l.text = I18n.t(str(res.get("draw_reason_key", "res_draw")))
		title_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		NeonStyle.apply_label(title_l, 24, NeonStyle.NEON_CYAN)
		vb.add_child(title_l)

		var tenpai_arr: Array = res.get("tenpai", [false, false, false, false])
		var sp := Control.new()
		sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
		vb.add_child(sp)
		var tgrid := VBoxContainer.new()
		tgrid.add_theme_constant_override("separation", 6)
		vb.add_child(tgrid)
		for s in range(4):
			var l := Label.new()
			var status_s := I18n.t("tenpai_label") if bool(tenpai_arr[s]) else I18n.t("noten_label")
			l.text = "%s (%s): %s" % [seat_chars[s].get_display_name(), I18n.t("wind_%d" % engine.seat_wind_of(s)), status_s]
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			NeonStyle.apply_label(l, 12, NeonStyle.NEON_GREEN if bool(tenpai_arr[s]) else NeonStyle.TEXT_DIM)
			tgrid.add_child(l)
		var sp2 := Control.new()
		sp2.size_flags_vertical = Control.SIZE_EXPAND_FILL
		vb.add_child(sp2)

	# 4-Player Score Delta Bar
	var deltas: Array = res.get("deltas", [0, 0, 0, 0])
	var score_row := HBoxContainer.new()
	score_row.add_theme_constant_override("separation", 8)
	vb.add_child(score_row)
	for s in range(4):
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", NeonStyle.panel(seat_chars[s].accent_color.darkened(0.25), Color("#121c31"), 1, 5))
		var cv := VBoxContainer.new()
		card.add_child(cv)
		var nl := Label.new()
		nl.text = seat_chars[s].get_display_name()
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		NeonStyle.apply_label(nl, 12, seat_chars[s].accent_color)
		cv.add_child(nl)
		var sl := Label.new()
		var d: int = int(deltas[s])
		var d_str := ("+%d" % d) if d > 0 else (str(d) if d < 0 else "±0")
		sl.text = "%d (%s)" % [engine.scores[s], d_str]
		sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var dcol := NeonStyle.NEON_GREEN if d > 0 else (NeonStyle.NEON_CRIMSON if d < 0 else NeonStyle.TEXT_MAIN)
		NeonStyle.apply_label(sl, 12, dcol)
		cv.add_child(sl)
		score_row.add_child(card)

	var next_btn := NeonStyle.make_button(I18n.t("menu_next_round"), NeonStyle.NEON_AMBER, Vector2(180, 34), 12)
	next_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	next_btn.pressed.connect(func():
		SfxManager.play("clack")
		_result_overlay.visible = false
		_round_stats_recorded = false
		var cont := engine.advance_next_round()
		if cont:
			_update_dynamic_bgm()
			_refresh_all()
			_schedule_next_step(0.35)
		else:
			_show_match_end()
	)
	vb.add_child(next_btn)

	_result_overlay.visible = true

func _show_match_end() -> void:
	for c in _result_panel.get_children():
		c.queue_free()
	_result_panel.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_AMBER, Color("#0e1526", 0.98), 2, 16))

	var standings := engine.get_final_standings()
	if not _match_stats_recorded:
		_match_stats_recorded = true
		var my_rank := 4
		for idx in range(standings.size()):
			if int(standings[idx]["seat"]) == 0:
				my_rank = idx + 1
				break
		StatsManager.record_match_finish(my_rank, engine.replay_log)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	_result_panel.add_child(vb)

	var title := Label.new()
	title.text = I18n.t("res_match_end")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	NeonStyle.apply_label(title, 24, NeonStyle.NEON_AMBER)
	vb.add_child(title)

	var rank_colors := [NeonStyle.NEON_AMBER, NeonStyle.NEON_CYAN, NeonStyle.TEXT_MAIN, NeonStyle.TEXT_DIM]
	for i in range(standings.size()):
		var st: Dictionary = standings[i]
		var s: int = st["seat"]
		var prof := seat_chars[s]
		var row_p := PanelContainer.new()
		row_p.add_theme_stylebox_override("panel", NeonStyle.panel(prof.accent_color if i == 0 else Color("#2d3e5e"), Color("#121c33"), 2 if i == 0 else 1, 8))
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 12)
		row_p.add_child(hb)

		var r_lbl := Label.new()
		r_lbl.text = "#%d" % (i + 1)
		r_lbl.custom_minimum_size = Vector2(40, 0)
		NeonStyle.apply_label(r_lbl, 24, rank_colors[i])
		hb.add_child(r_lbl)

		var av := TextureRect.new()
		av.texture = prof.get_avatar("confident" if i == 0 else "neutral")
		av.custom_minimum_size = Vector2(40, 40)
		av.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		av.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		av.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		hb.add_child(av)

		var name_l := Label.new()
		var tag := (" [" + I18n.t("you_tag") + "]") if s == 0 else ""
		name_l.text = prof.get_display_name() + tag
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		NeonStyle.apply_label(name_l, 12, prof.accent_color)
		hb.add_child(name_l)

		var pts_l := Label.new()
		pts_l.text = I18n.t("pts_fmt", {"pts": st["score"]})
		NeonStyle.apply_label(pts_l, 12, Color.WHITE)
		hb.add_child(pts_l)

		vb.add_child(row_p)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 16)
	vb.add_child(btn_row)

	var rematch := NeonStyle.make_button(I18n.t("menu_rematch"), NeonStyle.NEON_AMBER, Vector2(150, 36), 12)
	rematch.pressed.connect(func():
		SfxManager.play("riichi")
		_start_new_match()
	)
	btn_row.add_child(rematch)

	var back := NeonStyle.make_button(I18n.t("menu_back"), NeonStyle.NEON_CYAN, Vector2(150, 36), 12)
	back.pressed.connect(func():
		SfxManager.play("clack")
		SceneTransition.transition_to("res://src/scenes/title_screen.tscn", NeonStyle.NEON_CYAN)
	)
	btn_row.add_child(back)

	_result_overlay.visible = true

func _make_result_tile(tid: int, sz: Vector2 = Vector2(30, 42)) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = TileAtlas.get_hand_tex(tid, engine.rules.aka_dora_enabled)
	tr.custom_minimum_size = sz
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return tr
