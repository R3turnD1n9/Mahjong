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
var _local_seat: int = 0
var _is_lan_match: bool = false
var _is_lan_host: bool = false
var _is_lan_client: bool = false
var _client_snap_received: bool = false
var _client_action_sent: bool = false
var _client_self_actions: Dictionary = {}
var _client_legal_discards: Array[int] = []
var _client_claim_options: Dictionary = {}
var _client_furiten: bool = false
var _client_visible_counts34: Array[int] = []
var _client_final_standings: Array[Dictionary] = []

# Interaction state
var _riichi_arm_mode: bool = false
var _ai_timer: float = 0.0
var _busy_waiting: bool = false
var _hovered_tile_id: int = -1
var _bg_time: float = 0.0
var _round_stats_recorded: bool = false
var _match_stats_recorded: bool = false
var _match_replay_id: int = 0
var _manual_hand_order: Array[int] = []
var _seat_exprs: Array[String] = ["neutral", "neutral", "neutral", "neutral"]

# Scene layers
var _shake_root: Control
var _table_3d: Table3DView
var _dora_tray: PanelContainer
var _dora_lbl: Label
var _dora_box: HBoxContainer
var _dora_tile_entries: Array[Dictionary] = []
var _top_bar: HBoxContainer
var _btn_settings: Button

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

	_is_lan_match = GameSession.is_lan_match
	_is_lan_host = _is_lan_match and GameSession.is_lan_host
	_is_lan_client = _is_lan_match and not GameSession.is_lan_host
	_local_seat = GameSession.local_seat if _is_lan_match else 0

	seat_chars = GameSession.build_seat_characters()
	difficulty = GameSession.ai_difficulty

	if _is_lan_client:
		LanNetwork.net_snapshot_received.connect(_on_net_snapshot_received)
		LanNetwork.net_fx_event_received.connect(_on_net_fx_event_received)
	elif _is_lan_host:
		LanNetwork.net_client_action_received.connect(_on_net_client_action_received)
		LanNetwork.net_client_next_round_received.connect(_on_net_client_next_round_received)
		LanNetwork.net_peer_disconnected_takeover.connect(_on_net_peer_disconnected_takeover)

	_build_scene_tree()
	if _is_lan_client:
		var cfg := GameSession.build_rules_config()
		engine.rules = cfg
		engine.player_count = cfg.player_count
		engine.scores.resize(cfg.player_count)
		engine.scores.fill(cfg.starting_points)
		engine.hands = []; engine.melds = []; engine.discards = []; engine.kitas = []; engine.is_riichi = []
		for _i in range(cfg.player_count):
			engine.hands.append([]); engine.melds.append([]); engine.discards.append([]); engine.kitas.append([]); engine.is_riichi.append(false)
		engine.dead_wall = []
		engine.dead_wall.resize(14)
		engine.dead_wall.fill(0)
		BgmManager.play_track("match", 0.5)
	else:
		_start_new_match()
		if _is_lan_host:
			# Re-broadcast initial snapshot once clients finish scene transition
			get_tree().create_timer(0.45).timeout.connect(func():
				if is_instance_valid(self) and _is_lan_host:
					_broadcast_lan_snapshots()
			)

func _exit_tree() -> void:
	if Settings != null and Settings.tile_back_color_changed.is_connected(_on_tile_back_color_changed):
		Settings.tile_back_color_changed.disconnect(_on_tile_back_color_changed)
	if LanNetwork != null:
		if LanNetwork.net_snapshot_received.is_connected(_on_net_snapshot_received):
			LanNetwork.net_snapshot_received.disconnect(_on_net_snapshot_received)
		if LanNetwork.net_fx_event_received.is_connected(_on_net_fx_event_received):
			LanNetwork.net_fx_event_received.disconnect(_on_net_fx_event_received)
		if LanNetwork.net_client_action_received.is_connected(_on_net_client_action_received):
			LanNetwork.net_client_action_received.disconnect(_on_net_client_action_received)
		if LanNetwork.net_client_next_round_received.is_connected(_on_net_client_next_round_received):
			LanNetwork.net_client_next_round_received.disconnect(_on_net_client_next_round_received)
		if LanNetwork.net_peer_disconnected_takeover.is_connected(_on_net_peer_disconnected_takeover):
			LanNetwork.net_peer_disconnected_takeover.disconnect(_on_net_peer_disconnected_takeover)

func _is_human_seat(s: int) -> bool:
	if not _is_lan_match:
		return s == 0
	return s >= 0 and s < GameSession.lan_seat_is_human.size() and GameSession.lan_seat_is_human[s]

func _seat_display_name(s: int) -> String:
	if _is_lan_match and s >= 0 and s < GameSession.lan_seat_names.size() and GameSession.lan_seat_names[s] != "":
		return GameSession.lan_seat_names[s]
	if s >= 0 and s < seat_chars.size():
		return seat_chars[s].get_display_name()
	return "P%d" % (s + 1)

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

func _logical_to_visual_seat(seat: int) -> int:
	if seat < 0:
		return -1
	var pcount := engine.player_count
	var rel := (seat - _local_seat + pcount) % pcount
	if pcount == 3:
		# 3P Sanma maps seats to Bottom(0), Right(1), Left(3), hiding Top slot (2)
		return 0 if rel == 0 else (1 if rel == 1 else 3)
	return rel

func _start_new_match() -> void:
	_riichi_arm_mode = false
	_round_stats_recorded = false
	_match_stats_recorded = false
	_match_replay_id = int(Time.get_unix_time_from_system())
	_manual_hand_order.clear()
	_result_overlay.visible = false
	var cfg := GameSession.build_rules_config()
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

	# Player interactive hand container (14 flush standing tiles, 44x62 each)
	_player_hand_layer = Control.new()
	_player_hand_layer.position = Vector2(112, 466)
	_player_hand_layer.size = Vector2(624, 74)
	_shake_root.add_child(_player_hand_layer)

	# Tenpai wait helper tooltip bar (white highlight theme)
	_wait_helper_panel = PanelContainer.new()
	_wait_helper_panel.position = Vector2(104, 424)
	_wait_helper_panel.visible = false
	_wait_helper_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wait_helper_panel.add_theme_stylebox_override("panel", NeonStyle.panel(Color.WHITE, Color("#0b1222", 0.95), 2, 4))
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
	_dora_tray.position = Vector2(10, 8)
	_dora_tray.size = Vector2(156, 62)
	var sb := StyleBoxTexture.new()
	sb.texture = NeonStyle.make_rounded_bezel_tex(80, 36, 5.5)
	sb.texture_margin_left = 0
	sb.texture_margin_right = 0
	sb.texture_margin_top = 0
	sb.texture_margin_bottom = 0
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 5
	sb.content_margin_bottom = 6
	_dora_tray.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_dora_tray.add_theme_stylebox_override("panel", sb)
	_shake_root.add_child(_dora_tray)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 3)
	_dora_tray.add_child(vb)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 4)
	vb.add_child(hdr)

	var pip := ColorRect.new()
	pip.custom_minimum_size = Vector2(4, 4)
	pip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pip.color = NeonStyle.NEON_AMBER
	hdr.add_child(pip)

	_dora_lbl = Label.new()
	NeonStyle.apply_label(_dora_lbl, 12, NeonStyle.NEON_AMBER)
	hdr.add_child(_dora_lbl)

	var well := PanelContainer.new()
	well.add_theme_stylebox_override("panel", NeonStyle.panel(Color("#2d436e"), Color("#080d18", 0.96), 1, 6))
	vb.add_child(well)

	_dora_box = HBoxContainer.new()
	_dora_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_dora_box.add_theme_constant_override("separation", 2)
	well.add_child(_dora_box)

func _build_top_bar() -> void:
	_top_bar = HBoxContainer.new()
	_top_bar.position = Vector2(912, 8)
	_top_bar.size = Vector2(38, 36)
	_top_bar.alignment = BoxContainer.ALIGNMENT_END
	_shake_root.add_child(_top_bar)

	_btn_settings = NeonStyle.make_button("", Color("#7c8aa3"), Vector2(34, 34), 12)
	_btn_settings.pressed.connect(func():
		SfxManager.play("hover")
		_open_settings_overlay()
	)
	var gear_icon := TextureRect.new()
	gear_icon.texture = NeonStyle.get_gear_icon(Color("#9aa6ba"))
	gear_icon.set_anchors_preset(Control.PRESET_CENTER)
	gear_icon.custom_minimum_size = Vector2(18, 18)
	gear_icon.size = Vector2(18, 18)
	gear_icon.position = Vector2(-9, -9)
	gear_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	gear_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	gear_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	gear_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_btn_settings.add_child(gear_icon)
	_top_bar.add_child(_btn_settings)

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
		var prof := seat_chars[s % seat_chars.size()]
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
	_settings_overlay.z_index = 120
	_settings_overlay.visible = false
	add_child(_settings_overlay)

	var pnl := PanelContainer.new()
	pnl.name = "SettingsPanel"
	pnl.position = Vector2(230, 38)
	pnl.size = Vector2(500, 464)
	pnl.add_theme_stylebox_override("panel", NeonStyle.panel(Color("#7c8aa3"), Color("#0e1628", 0.97), 2, 11))
	_settings_overlay.add_child(pnl)

func _open_settings_overlay() -> void:
	var pnl: PanelContainer = _settings_overlay.get_node("SettingsPanel")
	for c in pnl.get_children():
		c.queue_free()

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	pnl.add_child(vb)

	var title := Label.new()
	title.text = I18n.t("menu_settings")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	NeonStyle.apply_label(title, 20, NeonStyle.NEON_CYAN)
	vb.add_child(title)

	# 1. Language Selection
	var l_lbl := Label.new()
	l_lbl.text = I18n.t("menu_language")
	NeonStyle.apply_label(l_lbl, 12, NeonStyle.NEON_GREEN)
	vb.add_child(l_lbl)
	var lang_res := NeonStyle.make_language_row(true, 23, func():
		_open_settings_overlay()
	)
	vb.add_child(lang_res["row"])

	# 2. Audio Volume Sliders & Mute Toggles (BGM, Voice, SFX)
	var a_lbl := Label.new()
	a_lbl.text = I18n.t("sec_audio")
	NeonStyle.apply_label(a_lbl, 12, NeonStyle.NEON_MAGENTA)
	vb.add_child(a_lbl)
	for audio_kind: String in ["bgm", "voice", "sound"]:
		var actrl := NeonStyle.make_setting_audio_row(audio_kind)
		vb.add_child(actrl["row"])

	# 3. In-Game Assist (Ri-Ho-Naki-Kiri + Speed, Helper, Shake, Display Mode)
	var g_lbl := Label.new()
	g_lbl.text = I18n.t("sec_gameplay")
	NeonStyle.apply_label(g_lbl, 12, NeonStyle.NEON_CYAN)
	vb.add_child(g_lbl)
	var assist_res := NeonStyle.make_assist_display_grid(23, func(cid: String):
		if cid == "helper":
			_update_wait_helper(-1)
		elif cid == "auto_sort":
			_refresh_player_hand()
		_refresh_top_bar()
	)
	vb.add_child(assist_res["grid"])

	# 4. Mahjong Tile Back Color
	var tc_lbl := Label.new()
	tc_lbl.text = I18n.t("opt_tile_color")
	NeonStyle.apply_label(tc_lbl, 12, NeonStyle.NEON_AMBER)
	vb.add_child(tc_lbl)
	var tc_res := NeonStyle.make_tile_color_row(23)
	vb.add_child(tc_res["row"])

	# 5. Exit Current Match + Close Settings
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	vb.add_child(foot)

	var exit_btn := NeonStyle.make_button(I18n.t("menu_exit_match"), NeonStyle.NEON_CRIMSON, Vector2(0, 28), 12)
	exit_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	exit_btn.pressed.connect(func():
		SfxManager.play("clack")
		_settings_overlay.visible = false
		if _is_lan_match:
			LanNetwork.leave_room()
			GameSession.is_lan_match = false
		SceneTransition.transition_to("res://src/scenes/title_screen.tscn", NeonStyle.NEON_CYAN)
	)
	foot.add_child(exit_btn)

	var close_btn := NeonStyle.make_button(I18n.t("menu_close"), NeonStyle.NEON_CYAN, Vector2(0, 28), 12)
	close_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	close_btn.pressed.connect(func():
		SfxManager.play("hover")
		Settings.save_settings()
		_settings_overlay.visible = false
		_try_auto_human_action()
	)
	foot.add_child(close_btn)

	_settings_overlay.visible = true

func _process(delta: float) -> void:
	_bg_time += delta

	for s in range(4):
		if _seat_bubble_timers[s] > 0.0:
			_seat_bubble_timers[s] -= delta
			if _seat_bubble_timers[s] <= 0.0:
				_seat_bubbles[s].visible = false

	if _busy_waiting and not _result_overlay.visible and not _is_lan_client:
		_ai_timer -= delta
		if _ai_timer <= 0.0:
			_busy_waiting = false
			_step_game_loop()

func _update_dynamic_bgm() -> void:
	## Calm -> Intense dynamic BGM pacing (similar to 欢乐斗地主):
	##   Early/Mid round: calm smooth parlor Lo-Fi ("match")
	##   Climax (Riichi declared, <= 20 tiles left, or All-Last): intense arcade ("riichi")
	var any_riichi := false
	for s in range(mini(engine.player_count, engine.is_riichi.size())):
		if engine.is_riichi[s]:
			any_riichi = true
			break
	var low_wall := engine.get_wall_remaining() <= 20
	var is_all_last := (
		not (engine.rules.match_mode in ["single", "4p_single", "3p_single"])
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

func _try_auto_human_action() -> bool:
	if _is_lan_client:
		if _client_action_sent:
			return false
		if engine.phase == MatchEngine.Phase.WAIT_SELF_ACTION and engine.turn_seat == _local_seat:
			if Settings.auto_win_enabled and bool(_client_self_actions.get("can_tsumo", false)):
				_submit_local_self_action({"action": "tsumo"})
				return true
			if Settings.auto_tsumogiri_enabled and engine.drawn_tile_id != -1 and (not bool(_client_self_actions.get("can_tsumo", false))) and (engine.drawn_tile_id in _client_legal_discards):
				_submit_local_self_action({"action": "discard", "tile_id": engine.drawn_tile_id, "riichi": false})
				return true
		elif engine.phase == MatchEngine.Phase.WAIT_CLAIMS and bool(_client_claim_options.get("has_any", false)):
			if Settings.auto_win_enabled and bool(_client_claim_options.get("can_ron", false)):
				_submit_local_claim({"type": "ron"})
				return true
			if Settings.no_call_enabled and not bool(_client_claim_options.get("can_ron", false)):
				_submit_local_claim({"type": "skip"})
				return true
		return false

	if engine.phase == MatchEngine.Phase.WAIT_SELF_ACTION and engine.turn_seat == _local_seat and _is_human_seat(_local_seat):
		var acts := engine.get_self_actions(_local_seat)
		if Settings.auto_win_enabled and bool(acts.get("can_tsumo", false)):
			_apply_authoritative_self_action(_local_seat, {"action": "tsumo"})
			return true
		if Settings.auto_tsumogiri_enabled and engine.drawn_tile_id != -1 and (not bool(acts.get("can_tsumo", false))):
			var legals := engine.get_legal_discards(_local_seat)
			if engine.drawn_tile_id in legals:
				_apply_authoritative_self_action(_local_seat, {"action": "discard", "tile_id": engine.drawn_tile_id, "riichi": false})
				return true
	elif engine.phase == MatchEngine.Phase.WAIT_CLAIMS and _is_human_seat(_local_seat) and (_local_seat in engine.pending_claim_seats) and not engine.submitted_claims.has(_local_seat):
		var opts := engine.get_claim_options(_local_seat)
		if Settings.auto_win_enabled and bool(opts.get("can_ron", false)):
			_apply_authoritative_claim(_local_seat, {"type": "ron"})
			return true
		if Settings.no_call_enabled and not bool(opts.get("can_ron", false)):
			_apply_authoritative_claim(_local_seat, {"type": "skip"})
			return true
	return false

func _step_game_loop() -> void:
	if _is_lan_client:
		return
	if engine.phase == MatchEngine.Phase.ROUND_OVER:
		_show_round_result()
		if _is_lan_host:
			_broadcast_lan_snapshots()
		return
	if engine.phase == MatchEngine.Phase.MATCH_OVER:
		_show_match_end()
		if _is_lan_host:
			_broadcast_lan_snapshots()
		return

	if engine.phase == MatchEngine.Phase.WAIT_SELF_ACTION:
		var s := engine.turn_seat
		if _is_human_seat(s):
			if _try_auto_human_action():
				return
			var acts := engine.get_self_actions(s)
			if engine.is_riichi[s] and (not acts["can_tsumo"]) and acts["ankan_types"].is_empty() and acts["kita_tiles"].is_empty():
				_execute_discard_with_fx(s, engine.drawn_tile_id, false)
			else:
				_refresh_all()
			return
		else:
			var act := AiPlayer.choose_self_action(engine, s, difficulty, seat_chars[s].ai_profile)
			_perform_ai_self_action(s, act)
			return

	if engine.phase == MatchEngine.Phase.WAIT_CLAIMS:
		var pending := engine.pending_claim_seats.duplicate()
		var any_human_pending := false
		for s in pending:
			if _is_human_seat(s) and not engine.submitted_claims.has(s):
				any_human_pending = true
		for s in pending:
			if _is_human_seat(s) or engine.submitted_claims.has(s):
				continue
			var cl := AiPlayer.choose_claim_action(engine, s, difficulty, seat_chars[s].ai_profile)
			var ctype: String = str(cl.get("type", "skip"))
			engine.submit_claim(s, cl)
			if ctype != "skip" and ctype != "ron" and not any_human_pending:
				_announce_call_fx(s, ctype)

		if engine.phase == MatchEngine.Phase.WAIT_CLAIMS:
			if _try_auto_human_action():
				return
			for s in engine.pending_claim_seats:
				if _is_human_seat(s) and not engine.submitted_claims.has(s):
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
		"kita":
			_announce_call_fx(seat, "kita")
			engine.do_kita(seat, int(act["tile_id"]))
			_refresh_all()
			_schedule_next_step(0.42)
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
		if _is_lan_host:
			LanNetwork.broadcast_fx_event({"type": "riichi", "seat": seat})
		_refresh_all()
		_schedule_next_step(1.00)
	else:
		SfxManager.play("clack")
		_update_dynamic_bgm()
		if Settings.discard_shake_enabled:
			_vfx.trigger_shake(1.5, 0.06)
		if _is_lan_host:
			LanNetwork.broadcast_fx_event({"type": "clack", "seat": seat})
		_refresh_all()
		_schedule_next_step(0.24)

func _announce_call_fx(seat: int, ctype: String) -> void:
	if _is_lan_host:
		LanNetwork.broadcast_fx_event({"type": "call", "seat": seat, "call_type": ctype})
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
		"kita":
			key = "act_kita"; line_key = "kan"; col = NeonStyle.NEON_CYAN
		"ron":
			_announce_win_fx(seat, "ron")
			return
	SfxManager.play_voice(prof, line_key)
	_bounce_seat_hud(seat)
	_show_bubble(seat, prof.get_line(line_key) if ctype != "kita" else I18n.t("act_kita") + "!")
	var anchors: Array[Vector2] = [Vector2(480, 380), Vector2(720, 235), Vector2(480, 120), Vector2(240, 235)]
	var vs := _logical_to_visual_seat(seat)
	var seat_anchor: Vector2 = anchors[vs if vs >= 0 else 0]
	_vfx.show_call_banner(I18n.t(key) + "!", col, seat_anchor)
	_vfx.spawn_themed_burst(seat_anchor, prof.vfx_theme, col, prof.secondary_color, 22, 135.0)
	_vfx.trigger_shake(3.0, 0.12)

func _announce_win_fx(seat: int, wtype: String) -> void:
	if _is_lan_host:
		LanNetwork.broadcast_fx_event({"type": "win", "seat": seat, "win_type": wtype})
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
	var vs := _logical_to_visual_seat(seat)
	if vs < 0 or vs >= _seat_panels.size():
		return
	var pnl := _seat_panels[vs]
	pnl.pivot_offset = pnl.size * 0.5
	pnl.scale = Vector2(1.14, 1.14)
	var tw := create_tween()
	tw.tween_property(pnl, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _show_bubble(seat: int, text: String) -> void:
	if text == "":
		return
	var vs := _logical_to_visual_seat(seat)
	if vs < 0 or vs >= _seat_bubbles.size():
		return
	var bp := _seat_bubbles[vs]
	_seat_bubble_lbls[vs].text = text
	bp.visible = true
	bp.scale = Vector2(0.75, 0.75)
	var tw := create_tween()
	tw.tween_property(bp, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_seat_bubble_timers[vs] = 2.8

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
	if _is_lan_host:
		_broadcast_lan_snapshots()

func _refresh_top_bar() -> void:
	if _btn_settings != null:
		_btn_settings.tooltip_text = I18n.t("menu_settings")

func _refresh_dora_tray() -> void:
	_dora_lbl.text = I18n.t("dora_label")
	for c in _dora_box.get_children():
		c.queue_free()
	_dora_tile_entries.clear()
	var inds := engine.get_dora_indicators()
	for i in range(5):
		var tr := TextureRect.new()
		tr.custom_minimum_size = Vector2(26, 36)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		if i < inds.size():
			tr.texture = TileAtlas.get_hand_tex(inds[i], engine.rules.aka_dora_enabled)
			_dora_tile_entries.append({"rect": tr, "type": int(inds[i]) >> 2})
		else:
			tr.texture = TileAtlas.get_hand_tex_by_code("back")
		_dora_box.add_child(tr)

func _highlight_dora_tray(tile_type: int) -> void:
	for entry in _dora_tile_entries:
		var r: TextureRect = entry["rect"]
		if not is_instance_valid(r):
			continue
		var matched: bool = (tile_type >= 0 and int(entry["type"]) == tile_type)
		r.modulate = Color(1.22, 1.22, 1.22, 1.0) if matched else Color.WHITE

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

	var pcount := engine.player_count
	for s in range(pcount):
		var vs := _logical_to_visual_seat(s)
		scores_v[vs] = engine.scores[s]
		riichi_v[vs] = engine.is_riichi[s]
		counts_v[vs] = engine.hands[s].size()
		discards_v[vs] = engine.discards[s]
		var formatted_melds: Array = []
		for m in engine.melds[s]:
			var fm: Dictionary = m.duplicate()
			var fseat: int = int(m.get("from_seat", s))
			fm["from_rel"] = (fseat - s + pcount) % pcount
			formatted_melds.append(fm)
		# Append Sanma Kita (extracted North) tiles as upright single-tile meld entries
		if s < engine.kitas.size():
			for ktid in engine.kitas[s]:
				formatted_melds.append({"type": "kita", "tiles": [int(ktid)], "from_rel": 0})
		melds_v[vs] = formatted_melds

	var turn_vs := _logical_to_visual_seat(engine.turn_seat) if engine.phase == MatchEngine.Phase.WAIT_SELF_ACTION else -1
	var last_vs := _logical_to_visual_seat(engine.last_discard_seat) if engine.last_discard_seat >= 0 else -1
	_table_3d.sync_from_state({
		"player_count": pcount,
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
		"last_discard_visual_seat": last_vs,
		"last_discard_tile_id": engine.last_discard_tile_id,
		"aka_dora_enabled": engine.rules.aka_dora_enabled,
	})

func _refresh_seat_huds() -> void:
	var pcount := engine.player_count
	_seat_panels[2].visible = (pcount == 4)
	if pcount == 3:
		_seat_bubbles[2].visible = false

	var any_other_riichi: Array[bool] = []
	any_other_riichi.resize(pcount)
	any_other_riichi.fill(false)
	for s in range(pcount):
		for o in range(pcount):
			if o != s and engine.is_riichi[o]:
				any_other_riichi[s] = true

	for s in range(pcount):
		var vs := _logical_to_visual_seat(s)
		var prof := seat_chars[s]
		if _seat_avatars[vs].profile != prof:
			_seat_avatars[vs].setup(prof, "avatar")
		var sw := engine.seat_wind_of(s)
		var is_active := (engine.turn_seat == s and engine.phase == MatchEngine.Phase.WAIT_SELF_ACTION)
		var border_col := prof.accent_color if is_active else prof.accent_color.darkened(0.45)
		_seat_panels[vs].visible = true
		_seat_panels[vs].add_theme_stylebox_override("panel", NeonStyle.panel(border_col, Color("#0c1324", 0.96), 2 if is_active else 1, 4))
		_seat_bubbles[vs].add_theme_stylebox_override("panel", NeonStyle.panel(prof.accent_color, Color("#0b1222", 0.96), 2, 5))
		_seat_wind_lbls[vs].text = I18n.t("wind_%d" % sw)
		_seat_wind_lbls[vs].add_theme_color_override("font_color", NeonStyle.NEON_AMBER if sw == 0 else NeonStyle.NEON_CYAN)
		_seat_name_lbls[vs].text = _seat_display_name(s)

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
		_seat_exprs[vs] = expr
		_seat_avatars[vs].set_expression(expr)

func _refresh_player_hand() -> void:
	for c in _player_hand_layer.get_children():
		c.queue_free()
	if _local_seat < 0 or _local_seat >= engine.hands.size():
		return

	var h: Array[int] = engine.hands[_local_seat]
	var is_my_turn := (engine.phase == MatchEngine.Phase.WAIT_SELF_ACTION and engine.turn_seat == _local_seat and not _client_action_sent)
	var acts: Dictionary = {}
	var legal_discards: Array[int] = []
	if is_my_turn:
		if _is_lan_client:
			acts = _client_self_actions
			legal_discards = _client_legal_discards
		else:
			acts = engine.get_self_actions(_local_seat)
			legal_discards = engine.get_legal_discards(_local_seat)
	var riichi_list: Array = acts.get("riichi_discards", [])

	var dora_types: Array[int] = []
	for ind in engine.get_dora_indicators():
		dora_types.append(MahjongTile.next_dora_type(ind >> 2, engine.rules.is_sanma()))

	var display_order: Array[int] = []
	var drawn_id := engine.drawn_tile_id if is_my_turn else -1
	var pool: Array[int] = []
	for tid in h:
		if tid != drawn_id:
			pool.append(tid)
	if Settings.auto_sort_enabled:
		MahjongTile.sort_ids(pool)
		display_order = pool
	else:
		for prev_tid in _manual_hand_order:
			if prev_tid in pool:
				display_order.append(prev_tid)
				pool.erase(prev_tid)
		for rem_tid in pool:
			display_order.append(rem_tid)
	_manual_hand_order = display_order.duplicate()
	var has_drawn := (drawn_id != -1 and drawn_id in h)
	if has_drawn:
		display_order.append(drawn_id)

	var x := 0.0
	for idx in range(display_order.size()):
		var tid := display_order[idx]
		if has_drawn and idx == display_order.size() - 1:
			x += 8.0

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
			cap_btn.z_index = 5
			if _table_3d != null:
				_table_3d.highlight_tile_type(cap_tid >> 2)
			_highlight_dora_tray(cap_tid >> 2)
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
				_highlight_dora_tray(-1)
			cap_mat.set_shader_parameter("is_hovered", false)
			cap_btn.z_index = 0
			var tw := create_tween()
			tw.tween_property(cap_btn, "position:y", 8.0, 0.07)
			_update_wait_helper(-1)
		)
		btn.pressed.connect(func():
			if not cap_click:
				return
			if _table_3d != null:
				_table_3d.highlight_tile_type(-1)
			_highlight_dora_tray(-1)
			_submit_local_self_action({"action": "discard", "tile_id": cap_tid, "riichi": _riichi_arm_mode})
		)

		_player_hand_layer.add_child(btn)
		x += 43.0

	_update_wait_helper(-1)

func _update_wait_helper(hover_discard_tid: int) -> void:
	if not Settings.helper_enabled or _local_seat >= engine.hands.size():
		_wait_helper_panel.visible = false
		return
	var h: Array[int] = engine.hands[_local_seat].duplicate()
	var m_cnt: int = engine.melds[_local_seat].size()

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
	NeonStyle.apply_label(lbl, 12, Color.WHITE)
	_wait_helper_box.add_child(lbl)

	var visible: Array[int] = _client_visible_counts34 if (_is_lan_client and _client_visible_counts34.size() == 34) else engine.get_visible_counts34(_local_seat)
	var seat_w := engine.seat_wind_of(_local_seat)
	var riichi_flag := (engine.is_riichi[_local_seat] if _local_seat < engine.is_riichi.size() else false) or _riichi_arm_mode
	var local_kitas: Array = engine.kitas[_local_seat] if _local_seat < engine.kitas.size() else []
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

		# Check if Ron on this wait has a valid Yaku (prevents beginner No-Yaku surprises!)
		var test_tid: int = int(wt) * 4 + 1
		var test_h: Array[int] = h.duplicate()
		test_h.append(test_tid)
		var ron_eval := HandEval.evaluate(test_h, engine.melds[_local_seat], test_tid, {
			"is_tsumo": false,
			"seat_wind": seat_w,
			"round_wind": engine.round_wind,
			"is_riichi": riichi_flag,
			"is_double_riichi": false,
			"is_ippatsu": false,
			"is_haitei": false,
			"is_houtei": false,
			"is_rinshan": false,
			"is_chankan": false,
			"is_tenhou": false,
			"is_chiihou": false,
			"dora_indicators": [],
			"ura_dora_indicators": [],
			"kuitan_allowed": engine.rules.kuitan_allowed,
			"aka_dora_enabled": engine.rules.aka_dora_enabled,
			"is_sanma": engine.rules.is_sanma(),
			"kita_tiles": local_kitas,
		})
		var has_ron_yaku: bool = bool(ron_eval.get("valid", false))

		var cnt_lbl := Label.new()
		var left_txt := I18n.t("wait_left", {"n": maxi(0, 4 - visible[wt])})
		if not has_ron_yaku:
			icon.modulate = Color(0.74, 0.70, 0.76, 1.0)
			cnt_lbl.text = "%s[%s]" % [left_txt, I18n.t("no_yaku_warn")]
			NeonStyle.apply_label(cnt_lbl, 12, NeonStyle.NEON_CRIMSON)
		else:
			cnt_lbl.text = left_txt
			NeonStyle.apply_label(cnt_lbl, 12, Color.WHITE)
		item.add_child(cnt_lbl)
		_wait_helper_box.add_child(item)

	var is_furi := _client_furiten if _is_lan_client else engine.is_furiten(_local_seat)
	if is_furi:
		var flbl := Label.new()
		flbl.text = "[" + I18n.t("furiten_warn") + "]"
		NeonStyle.apply_label(flbl, 12, NeonStyle.NEON_CRIMSON)
		_wait_helper_box.add_child(flbl)

	_wait_helper_panel.visible = true

func _refresh_action_buttons() -> void:
	for c in _action_bar.get_children():
		c.queue_free()
	_chi_picker_panel.visible = false
	if _client_action_sent:
		return

	if engine.phase == MatchEngine.Phase.WAIT_SELF_ACTION and engine.turn_seat == _local_seat:
		var acts: Dictionary = _client_self_actions if _is_lan_client else engine.get_self_actions(_local_seat)
		if bool(acts.get("can_tsumo", false)):
			var b := NeonStyle.make_button(I18n.t("act_tsumo"), NeonStyle.NEON_CRIMSON, Vector2(98, 30), 12)
			b.pressed.connect(func(): _submit_local_self_action({"action": "tsumo"}))
			_action_bar.add_child(b)

		if bool(acts.get("can_riichi", false)):
			var col := Color.WHITE if _riichi_arm_mode else NeonStyle.NEON_AMBER
			var b := NeonStyle.make_button(I18n.t("act_riichi"), col, Vector2(98, 30), 12)
			b.pressed.connect(func():
				SfxManager.play("hover")
				_riichi_arm_mode = not _riichi_arm_mode
				_refresh_player_hand()
				_refresh_action_buttons()
			)
			_action_bar.add_child(b)

		var ankans: Array = acts.get("ankan_types", [])
		var shouminkans: Array = acts.get("shouminkan_tiles", [])
		if not ankans.is_empty():
			var kt: int = int(ankans[0])
			var b := NeonStyle.make_button(I18n.t("act_kan"), NeonStyle.NEON_MAGENTA, Vector2(98, 30), 12)
			b.pressed.connect(func(): _submit_local_self_action({"action": "ankan", "tile_type": kt}))
			_action_bar.add_child(b)
		elif not shouminkans.is_empty():
			var ktid: int = int(shouminkans[0])
			var b := NeonStyle.make_button(I18n.t("act_kan"), NeonStyle.NEON_MAGENTA, Vector2(98, 30), 12)
			b.pressed.connect(func(): _submit_local_self_action({"action": "shouminkan", "tile_id": ktid}))
			_action_bar.add_child(b)

		var kitas_a: Array = acts.get("kita_tiles", [])
		if not kitas_a.is_empty():
			var kita_tid: int = int(kitas_a[0])
			var b := NeonStyle.make_button(I18n.t("act_kita"), NeonStyle.NEON_CYAN, Vector2(98, 30), 12)
			b.pressed.connect(func(): _submit_local_self_action({"action": "kita", "tile_id": kita_tid}))
			_action_bar.add_child(b)

		if bool(acts.get("can_kyuushu", false)):
			var b := NeonStyle.make_button(I18n.t("act_kyuushu"), Color("#8ea2c0"), Vector2(98, 30), 12)
			b.pressed.connect(func(): _submit_local_self_action({"action": "kyuushu"}))
			_action_bar.add_child(b)
		return

	var has_claim := false
	var opts: Dictionary = {}
	if _is_lan_client:
		opts = _client_claim_options
		has_claim = engine.phase == MatchEngine.Phase.WAIT_CLAIMS and bool(opts.get("has_any", false))
	else:
		has_claim = engine.phase == MatchEngine.Phase.WAIT_CLAIMS and (_local_seat in engine.pending_claim_seats) and not engine.submitted_claims.has(_local_seat)
		if has_claim:
			opts = engine.get_claim_options(_local_seat)

	if has_claim:
		if bool(opts.get("can_ron", false)):
			var b := NeonStyle.make_button(I18n.t("act_ron"), NeonStyle.NEON_CRIMSON, Vector2(98, 30), 12)
			b.pressed.connect(func(): _submit_local_claim({"type": "ron"}))
			_action_bar.add_child(b)

		if bool(opts.get("can_pon", false)):
			var p_combos: Array = opts.get("pon_combos", [])
			if p_combos.is_empty():
				p_combos = [opts["pon_tiles"]]
			var b := NeonStyle.make_button(I18n.t("act_pon"), NeonStyle.NEON_CYAN, Vector2(98, 30), 12)
			b.pressed.connect(func():
				if p_combos.size() == 1:
					_submit_local_claim({"type": "pon", "tiles": p_combos[0]})
				else:
					_show_meld_picker("pon", p_combos)
			)
			_action_bar.add_child(b)

		if bool(opts.get("can_daiminkan", false)):
			var ktiles: Array = opts["daiminkan_tiles"]
			var b := NeonStyle.make_button(I18n.t("act_kan"), NeonStyle.NEON_MAGENTA, Vector2(98, 30), 12)
			b.pressed.connect(func(): _submit_local_claim({"type": "daiminkan", "tiles": ktiles}))
			_action_bar.add_child(b)

		var c_combos: Array = opts.get("chi_combos", [])
		if not c_combos.is_empty():
			var b := NeonStyle.make_button(I18n.t("act_chi"), NeonStyle.NEON_GREEN, Vector2(98, 30), 12)
			b.pressed.connect(func():
				if c_combos.size() == 1:
					_submit_local_claim({"type": "chi", "tiles": c_combos[0]})
				else:
					_show_meld_picker("chi", c_combos)
			)
			_action_bar.add_child(b)

		var skip_b := NeonStyle.make_button(I18n.t("act_skip"), Color("#6d7b94"), Vector2(98, 30), 12)
		skip_b.pressed.connect(func():
			SfxManager.play("hover")
			_submit_local_claim({"type": "skip"})
		)
		_action_bar.add_child(skip_b)

func _show_meld_picker(claim_type: String, combos: Array) -> void:
	for c in _chi_picker_box.get_children():
		c.queue_free()
	var accent := NeonStyle.NEON_CYAN if claim_type == "pon" else NeonStyle.NEON_GREEN
	for combo in combos:
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(64, 42)
		btn.focus_mode = Control.FOCUS_NONE
		NeonStyle.apply_button_style(btn, accent, 12)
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
		var cap_type := claim_type
		btn.pressed.connect(func():
			_chi_picker_panel.visible = false
			_submit_local_claim({"type": cap_type, "tiles": cap_combo})
		)
		_chi_picker_box.add_child(btn)
	_chi_picker_panel.visible = true
	_chi_picker_panel.reset_size()
	var est_w := maxf(_chi_picker_panel.size.x, float(combos.size()) * 72.0 + 16.0)
	_chi_picker_panel.position = Vector2(clampf(944.0 - est_w, 24.0, 720.0), 412.0)

func _show_chi_picker(combos: Array) -> void:
	_show_meld_picker("chi", combos)

# ==================== ROUND RESULT & MATCH END ====================

func _show_round_result() -> void:
	var res := engine.last_round_result
	for c in _result_panel.get_children():
		c.queue_free()

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	_result_panel.add_child(vb)

	var rtype: String = str(res.get("type", "draw"))

	if not _is_lan_client and not _round_stats_recorded and _match_replay_id > 0:
		var r_chars: Array = []
		for sc in seat_chars:
			r_chars.append({"id": sc.id, "names": sc.names})
		StatsManager.save_match_replay(_match_replay_id, {
			"match_mode": engine.rules.match_mode,
			"player_count": engine.player_count,
			"chars": r_chars,
		}, engine.replay_log)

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

		var w_kitas: Array = w.get("kitas", [])
		if not w_kitas.is_empty():
			var kgap := Control.new()
			kgap.custom_minimum_size = Vector2(8, 1)
			hand_row.add_child(kgap)
			for ktid in w_kitas:
				hand_row.add_child(_make_result_tile(int(ktid)))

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
		var rev_by_seat: Dictionary = {}
		for rh in res.get("revealed_hands", []):
			rev_by_seat[int(rh.get("seat", -1))] = rh

		var tgrid := VBoxContainer.new()
		tgrid.size_flags_vertical = Control.SIZE_EXPAND_FILL
		tgrid.alignment = BoxContainer.ALIGNMENT_CENTER
		tgrid.add_theme_constant_override("separation", 5)
		vb.add_child(tgrid)

		for s in range(engine.player_count):
			var is_tp := bool(tenpai_arr[s])
			var row_card := PanelContainer.new()
			row_card.add_theme_stylebox_override(
				"panel",
				NeonStyle.panel(NeonStyle.NEON_GREEN.darkened(0.2) if is_tp else Color("#24314a"), Color("#121c33", 0.92), 1, 5)
			)
			var rhb := HBoxContainer.new()
			rhb.add_theme_constant_override("separation", 6)
			row_card.add_child(rhb)

			var status_s := I18n.t("tenpai_label") if is_tp else I18n.t("noten_label")
			var l := Label.new()
			l.text = "%s (%s) · %s" % [seat_chars[s].get_display_name(), I18n.t("wind_%d" % engine.seat_wind_of(s)), status_s]
			l.custom_minimum_size = Vector2(150, 0)
			NeonStyle.apply_label(l, 12, NeonStyle.NEON_GREEN if is_tp else NeonStyle.TEXT_DIM)
			rhb.add_child(l)

			if rev_by_seat.has(s):
				var info: Dictionary = rev_by_seat[s]
				var hand_strip := HBoxContainer.new()
				hand_strip.add_theme_constant_override("separation", 1)
				rhb.add_child(hand_strip)
				for tid in info.get("hand", []):
					hand_strip.add_child(_make_result_tile(int(tid), Vector2(21, 29)))
				for m in info.get("melds", []):
					var mg := Control.new()
					mg.custom_minimum_size = Vector2(5, 1)
					hand_strip.add_child(mg)
					for mtid in m.get("tiles", []):
						hand_strip.add_child(_make_result_tile(int(mtid), Vector2(21, 29)))
				for ktid in info.get("kitas", []):
					var kg := Control.new()
					kg.custom_minimum_size = Vector2(4, 1)
					hand_strip.add_child(kg)
					hand_strip.add_child(_make_result_tile(int(ktid), Vector2(21, 29)))

				var waits: Array = info.get("waits", [])
				if not waits.is_empty():
					var w_lbl := Label.new()
					w_lbl.text = "  %s:" % I18n.t("wait_hint")
					NeonStyle.apply_label(w_lbl, 12, Color.WHITE)
					rhb.add_child(w_lbl)
					for wt in waits:
						var wtr := TextureRect.new()
						wtr.texture = TileAtlas.get_hand_tex_by_code(MahjongTile.type_code(int(wt)))
						wtr.custom_minimum_size = Vector2(18, 25)
						wtr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
						wtr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
						wtr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
						rhb.add_child(wtr)

			tgrid.add_child(row_card)

	# Player Score Delta Bar
	var deltas: Array = res.get("deltas", [0, 0, 0, 0])
	var score_row := HBoxContainer.new()
	score_row.add_theme_constant_override("separation", 8)
	vb.add_child(score_row)
	for s in range(engine.player_count):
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
		if _is_lan_client:
			next_btn.disabled = true
			LanNetwork.send_next_round_to_host()
			return
		_advance_round_as_authority()
	)
	vb.add_child(next_btn)

	_result_overlay.visible = true

func _show_match_end() -> void:
	for c in _result_panel.get_children():
		c.queue_free()
	_result_panel.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_AMBER, Color("#0e1526", 0.98), 2, 16))

	var standings: Array[Dictionary] = _client_final_standings if (_is_lan_client and not _client_final_standings.is_empty()) else engine.get_final_standings()
	if not _match_stats_recorded:
		_match_stats_recorded = true
		var my_rank := engine.player_count
		for idx in range(standings.size()):
			if int(standings[idx]["seat"]) == _local_seat:
				my_rank = idx + 1
				break
		if not _is_lan_client:
			var r_chars: Array = []
			for sc in seat_chars:
				r_chars.append({"id": sc.id, "names": sc.names})
			var r_meta := {"match_mode": engine.rules.match_mode, "player_count": engine.player_count, "chars": r_chars}
			if _match_replay_id > 0:
				StatsManager.record_match_finish(my_rank, [])
				StatsManager.save_match_replay(_match_replay_id, r_meta, engine.replay_log)
			else:
				StatsManager.record_match_finish(my_rank, engine.replay_log, r_meta)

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
		if _is_lan_match:
			LanNetwork.leave_room()
			GameSession.is_lan_match = false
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

# ==================== AUTHORITATIVE LAN MULTIPLAYER SYNC ====================

func _submit_local_self_action(act: Dictionary) -> void:
	if _is_lan_client:
		_riichi_arm_mode = false
		_client_action_sent = true
		_refresh_action_buttons()
		LanNetwork.send_action_to_host(act)
		return
	_apply_authoritative_self_action(_local_seat, act)

func _submit_local_claim(claim: Dictionary) -> void:
	if _is_lan_client:
		_client_action_sent = true
		_refresh_action_buttons()
		LanNetwork.send_action_to_host({"action": "claim", "claim": claim})
		return
	_apply_authoritative_claim(_local_seat, claim)

func _apply_authoritative_self_action(seat: int, act: Dictionary) -> void:
	var kind := str(act.get("action", "discard"))
	match kind:
		"tsumo":
			if engine.do_tsumo(seat):
				_announce_win_fx(seat, "tsumo")
				_refresh_all()
				_schedule_next_step(1.05)
		"ankan":
			if engine.do_ankan(seat, int(act.get("tile_type", 0))):
				_announce_call_fx(seat, "kan")
				_refresh_all()
				_schedule_next_step(0.35)
		"shouminkan":
			if engine.do_shouminkan(seat, int(act.get("tile_id", -1))):
				_announce_call_fx(seat, "kan")
				_refresh_all()
				_schedule_next_step(0.35)
		"kita":
			if engine.do_kita(seat, int(act.get("tile_id", -1))):
				_announce_call_fx(seat, "kita")
				_refresh_all()
				_schedule_next_step(0.35)
		"kyuushu":
			if engine.do_kyuushu_draw(seat):
				_refresh_all()
				_schedule_next_step(0.4)
		"discard":
			_execute_discard_with_fx(seat, int(act.get("tile_id", -1)), bool(act.get("riichi", false)))

func _apply_authoritative_claim(seat: int, claim: Dictionary) -> void:
	var ctype := str(claim.get("type", "skip"))
	if not engine.submit_claim(seat, claim):
		return
	if ctype == "ron" and engine.phase == MatchEngine.Phase.ROUND_OVER:
		_announce_win_fx(seat, "ron")
		_refresh_all()
		_schedule_next_step(1.05)
		return
	if ctype in ["pon", "chi", "daiminkan"] and engine.phase == MatchEngine.Phase.WAIT_SELF_ACTION and engine.turn_seat == seat:
		_announce_call_fx(seat, ctype)
	_refresh_all()
	_schedule_next_step(0.25)

func _advance_round_as_authority() -> void:
	_result_overlay.visible = false
	_round_stats_recorded = false
	_manual_hand_order.clear()
	var cont := engine.advance_next_round()
	if cont:
		_update_dynamic_bgm()
		_refresh_all()
		_schedule_next_step(0.35)
	else:
		_show_match_end()
		if _is_lan_host:
			_broadcast_lan_snapshots()

func _broadcast_lan_snapshots() -> void:
	if not _is_lan_host:
		return
	for s in range(1, engine.player_count):
		if not _is_human_seat(s):
			continue
		var pid := LanNetwork.get_peer_id_for_seat(s)
		if pid <= 1:
			continue
		var snap := _build_sanitized_snapshot_for_seat(s)
		LanNetwork.send_snapshot_to_peer(pid, snap)

func _build_sanitized_snapshot_for_seat(seat: int) -> Dictionary:
	var hcounts: Array[int] = []
	for s in range(engine.player_count):
		hcounts.append(engine.hands[s].size())
	var my_turn := (engine.phase == MatchEngine.Phase.WAIT_SELF_ACTION and engine.turn_seat == seat)
	var has_claim := (engine.phase == MatchEngine.Phase.WAIT_CLAIMS and (seat in engine.pending_claim_seats) and not engine.submitted_claims.has(seat))
	var reveal_res := (engine.phase == MatchEngine.Phase.ROUND_OVER or engine.phase == MatchEngine.Phase.MATCH_OVER)
	return {
		"player_count": engine.player_count,
		"match_mode": engine.rules.match_mode,
		"aka_dora_enabled": engine.rules.aka_dora_enabled,
		"kuitan_allowed": engine.rules.kuitan_allowed,
		"round_wind": engine.round_wind,
		"round_index": engine.round_index,
		"dealer_seat": engine.dealer_seat,
		"honba": engine.honba,
		"riichi_sticks": engine.riichi_sticks,
		"wall_remaining": engine.get_wall_remaining(),
		"dora_indicators": engine.get_dora_indicators(),
		"phase": int(engine.phase),
		"turn_seat": engine.turn_seat,
		"drawn_tile_id": engine.drawn_tile_id if my_turn else -1,
		"last_discard_seat": engine.last_discard_seat,
		"last_discard_tile_id": engine.last_discard_tile_id,
		"scores": engine.scores.duplicate(),
		"is_riichi": engine.is_riichi.duplicate(),
		"discards": engine.discards.duplicate(true),
		"melds": engine.melds.duplicate(true),
		"kitas": engine.kitas.duplicate(true),
		"hand_counts": hcounts,
		# Strictly sanitized private data for THIS seat only!
		"my_hand": engine.hands[seat].duplicate(),
		"my_self_actions": engine.get_self_actions(seat) if my_turn else {},
		"my_legal_discards": engine.get_legal_discards(seat) if my_turn else [],
		"my_claim_options": engine.get_claim_options(seat) if has_claim else {},
		"my_furiten": engine.is_furiten(seat),
		"visible_counts34": engine.get_visible_counts34(seat),
		"last_round_result": engine.last_round_result.duplicate(true) if reveal_res else {},
		"final_standings": engine.get_final_standings() if engine.phase == MatchEngine.Phase.MATCH_OVER else [],
	}

func _on_net_snapshot_received(snap: Dictionary) -> void:
	if not _is_lan_client:
		return
	_client_snap_received = true
	_client_action_sent = false
	_riichi_arm_mode = false

	var pcount: int = int(snap.get("player_count", 4))
	engine.rules = RulesConfig.from_mode(str(snap.get("match_mode", "4p_east")))
	engine.rules.aka_dora_enabled = bool(snap.get("aka_dora_enabled", true))
	engine.rules.kuitan_allowed = bool(snap.get("kuitan_allowed", true))
	engine.player_count = pcount
	var next_rw := int(snap.get("round_wind", 0))
	var next_ri := int(snap.get("round_index", 0))
	var next_hb := int(snap.get("honba", 0))
	if next_rw != engine.round_wind or next_ri != engine.round_index or next_hb != engine.honba:
		_manual_hand_order.clear()
	engine.round_wind = next_rw
	engine.round_index = next_ri
	engine.dealer_seat = int(snap.get("dealer_seat", 0))
	engine.honba = next_hb
	engine.riichi_sticks = int(snap.get("riichi_sticks", 0))
	engine.phase = int(snap.get("phase", 0)) as MatchEngine.Phase
	engine.turn_seat = int(snap.get("turn_seat", 0))
	engine.drawn_tile_id = int(snap.get("drawn_tile_id", -1))
	engine.last_discard_seat = int(snap.get("last_discard_seat", -1))
	engine.last_discard_tile_id = int(snap.get("last_discard_tile_id", -1))

	# Mirror wall count & dora indicators for UI rendering
	engine.wall.clear()
	engine.wall.resize(int(snap.get("wall_remaining", 0)))
	var d_inds: Array = snap.get("dora_indicators", [])
	engine.dora_count = maxi(1, d_inds.size())
	engine.dead_wall.clear()
	engine.dead_wall.resize(14)
	engine.dead_wall.fill(0)
	for i in range(mini(d_inds.size(), 5)):
		engine.dead_wall[4 + i] = int(d_inds[i])

	engine.scores.clear()
	for sc in snap.get("scores", []):
		engine.scores.append(int(sc))
	engine.is_riichi.clear()
	for ir in snap.get("is_riichi", []):
		engine.is_riichi.append(bool(ir))
	engine.discards = snap.get("discards", [])
	engine.melds = snap.get("melds", [])
	engine.kitas = snap.get("kitas", [])

	# Populate own real hand & opaque placeholder counts for opponents (zero hidden-hand leakage!)
	var hcounts: Array = snap.get("hand_counts", [])
	engine.hands = []
	for s in range(pcount):
		if s == _local_seat:
			var mh: Array[int] = []
			for tid in snap.get("my_hand", []):
				mh.append(int(tid))
			engine.hands.append(mh)
		else:
			var dummy: Array[int] = []
			dummy.resize(int(hcounts[s]) if s < hcounts.size() else 13)
			dummy.fill(-1)
			engine.hands.append(dummy)

	_client_self_actions = snap.get("my_self_actions", {})
	_client_legal_discards.clear()
	for lid in snap.get("my_legal_discards", []):
		_client_legal_discards.append(int(lid))
	_client_claim_options = snap.get("my_claim_options", {})
	_client_furiten = bool(snap.get("my_furiten", false))
	_client_visible_counts34.clear()
	for vc in snap.get("visible_counts34", []):
		_client_visible_counts34.append(int(vc))
	engine.last_round_result = snap.get("last_round_result", {})
	_client_final_standings.clear()
	for st in snap.get("final_standings", []):
		_client_final_standings.append(st)

	_update_dynamic_bgm()
	_refresh_all()
	if _try_auto_human_action():
		return

	if engine.phase == MatchEngine.Phase.ROUND_OVER and not engine.last_round_result.is_empty():
		_show_round_result()
	elif engine.phase == MatchEngine.Phase.MATCH_OVER:
		_show_match_end()
	else:
		_result_overlay.visible = false
		_round_stats_recorded = false

func _on_net_fx_event_received(ev: Dictionary) -> void:
	if not _is_lan_client:
		return
	var etype := str(ev.get("type", ""))
	var s: int = int(ev.get("seat", 0))
	match etype:
		"clack":
			SfxManager.play("clack")
			if Settings.discard_shake_enabled:
				_vfx.trigger_shake(1.5, 0.06)
		"riichi":
			SfxManager.play("riichi")
			if s >= 0 and s < seat_chars.size():
				var prof := seat_chars[s]
				SfxManager.play_voice(prof, "riichi")
				_bounce_seat_hud(s)
				_show_bubble(s, prof.get_line("riichi"))
				_vfx.show_cutin(prof, I18n.t("act_riichi") + "!", prof.get_line("riichi"), 0.90)
		"call":
			_announce_call_fx(s, str(ev.get("call_type", "pon")))
		"win":
			_announce_win_fx(s, str(ev.get("win_type", "tsumo")))
		"disconnect_ai":
			_show_bubble(s, I18n.t("lan_disconnect_ai", {"name": str(ev.get("name", "Player"))}))

func _on_net_client_action_received(seat: int, act: Dictionary) -> void:
	if not _is_lan_host:
		return
	var kind := str(act.get("action", ""))
	if kind == "claim":
		_apply_authoritative_claim(seat, act.get("claim", {"type": "skip"}))
	else:
		_apply_authoritative_self_action(seat, act)

func _on_net_client_next_round_received(_seat: int) -> void:
	if not _is_lan_host:
		return
	if engine.phase == MatchEngine.Phase.ROUND_OVER:
		_advance_round_as_authority()

func _on_net_peer_disconnected_takeover(seat: int, player_name: String) -> void:
	if not _is_lan_host:
		return
	_show_bubble(seat, I18n.t("lan_disconnect_ai", {"name": player_name}))
	_refresh_all()
	_schedule_next_step(0.35)
