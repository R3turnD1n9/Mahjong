class_name ReplayModal
extends ColorRect
## Interactive Match Replay List & Step-by-Step Table Viewer Modal.
## Reconstructs open 4-player hands, melds, kitas, rivers, Dora indicators, scores, and outcomes
## from StatsManager JSON replays saved by MatchEngine.

var _panel: PanelContainer
var _root_vb: VBoxContainer

var _replays_meta: Array[Dictionary] = []
var _current_path: String = ""
var _current_data: Dictionary = {}
var _rounds: Array[Dictionary] = []
var _cur_round_idx: int = 0
var _cur_step_idx: int = 0
var _playing: bool = false
var _play_speed: float = 1.0
var _play_accum: float = 0.0

var _ai_enabled: bool = true
var _reveal_all_hands: bool = false
var _analysis_seat: int = 0
var _analyzer: ReplayAnalyzer = ReplayAnalyzer.new()
var _scan_cooldown: float = 0.0
var _last_summary_sig: String = ""
var _confirm_clear_all: bool = false

var _step_btn: Button
var _step_picker_overlay: ColorRect = null
var _step_picker_scroll: ScrollContainer = null
var _step_picker_list_vb: VBoxContainer = null
var _step_picker_btns: Array[Button] = []
var _step_picker_meta: Array[Dictionary] = []
var _picker_next_row: int = 0
var _picker_last_cur_step: int = -1
var _picker_built_round: int = -1
var _picker_styles: Dictionary = {}
var _round_states: Array[Dictionary] = []
var _round_states_idx: int = -1
var _warmup_stage: int = 0
var _play_btn: Button
var _play_icon_tr: TextureRect
var _play_lbl: Label
var _speed_btn: Button
var _reveal_hands_btn: Button
var _ai_toggle_btn: Button
var _arena: PanelContainer
var _ai_panel: PanelContainer
var _ai_rate_lbl: Label
var _ai_body_box: VBoxContainer

var _hl_tile_nodes: Array[Dictionary] = [] # {"node": TextureRect, "type": int, "base_mod": Color}
var _wait_bar: PanelContainer = null
var _last_st: Dictionary = {}
var _hovered_tile_type: int = -1

func _ready() -> void:
	color = Color(0.03, 0.05, 0.10, 0.86)
	size = Vector2(960, 540)
	visible = false
	_build_shell()

func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if _step_picker_overlay != null and is_instance_valid(_step_picker_overlay) and _step_picker_overlay.visible:
			if event.keycode == KEY_ESCAPE:
				_close_step_picker()
				get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_ESCAPE:
			close_modal()
			get_viewport().set_input_as_handled()
		elif not _rounds.is_empty():
			if event.keycode == KEY_LEFT:
				_step_delta(-1)
				get_viewport().set_input_as_handled()
			elif event.keycode == KEY_RIGHT:
				_step_delta(1)
				get_viewport().set_input_as_handled()
			elif event.keycode == KEY_SPACE:
				_toggle_play()
				get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if not visible or _rounds.is_empty():
		return
	# Staged post-entry warmup: viewer renders immediately on frame 0, then caches warm incrementally
	if _warmup_stage == 1:
		_precache_round_states(_cur_round_idx)
		_warmup_stage = 2
	elif _warmup_stage == 2:
		_analyzer.get_decision_steps(_analysis_seat)
		_init_step_picker_shell()
		_warmup_stage = 3
		_refresh_ai_summary_header()
	elif _warmup_stage == 3:
		if _pump_step_picker_rows(28):
			_warmup_stage = 4
	elif _ai_enabled and not _playing and _ai_panel != null and is_instance_valid(_ai_panel):
		_scan_cooldown -= delta
		if _scan_cooldown <= 0.0:
			_scan_cooldown = 0.025
			var summary := _analyzer.get_round_summary(_analysis_seat)
			if not bool(summary["done"]):
				_analyzer.step_background_scan(_analysis_seat, 1)
				_refresh_ai_summary_header()
	if not _playing:
		return
	var steps: Array = _rounds[_cur_round_idx]["steps"]
	if _cur_step_idx >= steps.size():
		_playing = false
		_update_playback_labels()
		return
	_play_accum += delta * _play_speed
	if _play_accum >= 0.55:
		_play_accum = 0.0
		_cur_step_idx += 1
		if _cur_step_idx >= steps.size():
			_playing = false
		_render_board()

func _build_shell() -> void:
	_panel = PanelContainer.new()
	_panel.position = Vector2(36, 18)
	_panel.size = Vector2(888, 504)
	_panel.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_CYAN, Color("#0d1526", 0.98), 2, 10))
	add_child(_panel)

	_root_vb = VBoxContainer.new()
	_root_vb.add_theme_constant_override("separation", 6)
	_panel.add_child(_root_vb)

func open_replays() -> void:
	_playing = false
	_confirm_clear_all = false
	_rounds.clear()
	_current_data.clear()
	_replays_meta = StatsManager.list_replays()
	visible = true
	_show_list_view()

func close_modal() -> void:
	_destroy_step_picker()
	_round_states.clear()
	_round_states_idx = -1
	_warmup_stage = 0
	_playing = false
	_confirm_clear_all = false
	visible = false

func _clear_root() -> void:
	for c in _root_vb.get_children():
		c.queue_free()

func _show_list_view() -> void:
	_destroy_step_picker()
	_warmup_stage = 0
	theme = I18n.get_theme()
	_clear_root()

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	_root_vb.add_child(hdr)
	var title := Label.new()
	title.text = I18n.t("replay_title")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	NeonStyle.apply_label(title, 24, NeonStyle.NEON_CYAN)
	hdr.add_child(title)

	if not _replays_meta.is_empty():
		var clear_txt := I18n.t("replay_delete_all_confirm") if _confirm_clear_all else I18n.t("replay_delete_all")
		var clear_btn := NeonStyle.make_button(clear_txt, NeonStyle.NEON_AMBER if _confirm_clear_all else NeonStyle.NEON_CRIMSON, Vector2(124 if _confirm_clear_all else 96, 28), 12)
		clear_btn.pressed.connect(func():
			if not _confirm_clear_all:
				SfxManager.play("hover")
				_confirm_clear_all = true
				_show_list_view()
			else:
				SfxManager.play("clack")
				_confirm_clear_all = false
				StatsManager.delete_all_replays()
				_replays_meta = StatsManager.list_replays()
				_show_list_view()
		)
		hdr.add_child(clear_btn)

	var close_btn := NeonStyle.make_button(I18n.t("menu_close"), NeonStyle.NEON_AMBER, Vector2(96, 28), 12)
	close_btn.pressed.connect(func():
		SfxManager.play("hover")
		close_modal()
	)
	hdr.add_child(close_btn)

	if _replays_meta.is_empty():
		var sp1 := Control.new(); sp1.size_flags_vertical = Control.SIZE_EXPAND_FILL; _root_vb.add_child(sp1)
		var empty_l := Label.new()
		empty_l.text = I18n.t("replay_empty")
		empty_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		NeonStyle.apply_label(empty_l, 12, NeonStyle.TEXT_DIM)
		_root_vb.add_child(empty_l)
		var sp2 := Control.new(); sp2.size_flags_vertical = Control.SIZE_EXPAND_FILL; _root_vb.add_child(sp2)
		return

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_root_vb.add_child(scroll)

	var list_vb := VBoxContainer.new()
	list_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_vb.add_theme_constant_override("separation", 6)
	scroll.add_child(list_vb)

	for entry in _replays_meta:
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", NeonStyle.panel(Color("#2a3f66"), Color("#121c33", 0.94), 1, 8))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		card.add_child(row)

		var ts := int(entry.get("timestamp", 0))
		var dt := Time.get_datetime_string_from_unix_time(ts, true) if ts > 0 else "--"
		var mode_k := "mode_" + Settings.normalize_match_mode(str(entry.get("match_mode", "4p_east")))
		var char_names: Array[String] = []
		for cinfo in entry.get("chars", []):
			if typeof(cinfo) == TYPE_DICTIONARY:
				var names_d: Dictionary = cinfo.get("names", {})
				char_names.append(str(names_d.get(I18n.current_locale, names_d.get("zh_CN", cinfo.get("id", "?")))))
		var c_str := " / ".join(char_names) if not char_names.is_empty() else ("%dP" % int(entry.get("player_count", 4)))

		var info_vb := VBoxContainer.new()
		info_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_vb.add_theme_constant_override("separation", 3)
		row.add_child(info_vb)

		var top_hb := HBoxContainer.new()
		top_hb.add_theme_constant_override("separation", 6)
		info_vb.add_child(top_hb)

		var top_l := Label.new()
		top_l.text = "%s  ·  %s  (%d局 / %d步)" % [dt, I18n.t(mode_k), int(entry.get("round_count", 1)), int(entry.get("event_count", 0))] if I18n.current_locale.begins_with("zh") else ("%s  ·  %s  (%d rounds / %d steps)" % [dt, I18n.t(mode_k), int(entry.get("round_count", 1)), int(entry.get("event_count", 0))])
		NeonStyle.apply_label(top_l, 12, NeonStyle.NEON_AMBER)
		top_hb.add_child(top_l)

		var ai_diff := str(entry.get("ai_difficulty", ""))
		if ai_diff in ["easy", "normal", "hard", "master"]:
			var d_col := Color("#5eead4") if ai_diff == "easy" else (NeonStyle.NEON_CYAN if ai_diff == "normal" else (NeonStyle.NEON_AMBER if ai_diff == "hard" else NeonStyle.NEON_MAGENTA))
			var d_sb := NeonStyle.panel(d_col, Color("#0b1324", 0.92), 1, 1)
			d_sb.content_margin_left = 5
			d_sb.content_margin_right = 5
			var d_pill := PanelContainer.new()
			d_pill.add_theme_stylebox_override("panel", d_sb)
			var d_l := Label.new()
			d_l.text = I18n.t("diff_" + ai_diff)
			NeonStyle.apply_label(d_l, 11, d_col)
			d_pill.add_child(d_l)
			top_hb.add_child(d_pill)

		if bool(entry.get("is_lan", false)):
			var lan_sb := NeonStyle.panel(NeonStyle.NEON_CYAN, Color("#0b1324", 0.92), 1, 1)
			lan_sb.content_margin_left = 5
			lan_sb.content_margin_right = 5
			var lan_pill := PanelContainer.new()
			lan_pill.add_theme_stylebox_override("panel", lan_sb)
			var lan_l := Label.new()
			lan_l.text = I18n.t("home_lan_badge")
			NeonStyle.apply_label(lan_l, 11, NeonStyle.NEON_CYAN)
			lan_pill.add_child(lan_l)
			top_hb.add_child(lan_pill)

		var sub_l := Label.new()
		sub_l.text = c_str
		NeonStyle.apply_label(sub_l, 12, NeonStyle.TEXT_MAIN)
		info_vb.add_child(sub_l)

		if bool(entry.get("has_result", false)):
			var pcount := int(entry.get("player_count", 4))
			var rank := int(entry.get("player_rank", 0))
			var score := int(entry.get("player_score", 0))
			var r_col := NeonStyle.NEON_AMBER if rank == 1 else (NeonStyle.NEON_CYAN if rank == 2 else (NeonStyle.NEON_CRIMSON if rank >= pcount else NeonStyle.TEXT_MAIN))
			var res_vb := VBoxContainer.new()
			res_vb.custom_minimum_size = Vector2(78, 0)
			res_vb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			res_vb.add_theme_constant_override("separation", 1)
			var rk_l := Label.new()
			rk_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			rk_l.text = I18n.t("replay_rank_fmt", {"n": rank})
			NeonStyle.apply_label(rk_l, 13, r_col)
			res_vb.add_child(rk_l)
			var sc_l := Label.new()
			sc_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			sc_l.text = str(score)
			NeonStyle.apply_label(sc_l, 11, NeonStyle.NEON_CRIMSON if score < 0 else NeonStyle.NEON_CYAN)
			res_vb.add_child(sc_l)
			row.add_child(res_vb)

		var open_b := NeonStyle.make_button(I18n.t("replay_play"), NeonStyle.NEON_CYAN, Vector2(92, 32), 12)
		open_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var cap_path := str(entry["path"])
		open_b.pressed.connect(func():
			SfxManager.play("hover")
			_confirm_clear_all = false
			_open_replay_file(cap_path)
		)
		row.add_child(open_b)

		var del_b := NeonStyle.make_button("", NeonStyle.NEON_CRIMSON, Vector2(32, 32), 12)
		del_b.size = Vector2(32, 32)
		del_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		del_b.tooltip_text = I18n.t("replay_delete")
		del_b.pressed.connect(func():
			SfxManager.play("clack")
			_confirm_clear_all = false
			StatsManager.delete_replay(cap_path)
			_replays_meta = StatsManager.list_replays()
			_show_list_view()
		)
		var x_center := CenterContainer.new()
		x_center.set_anchors_preset(Control.PRESET_FULL_RECT)
		x_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
		del_b.add_child(x_center)
		var x_icon := TextureRect.new()
		x_icon.texture = NeonStyle.get_close_x_icon(NeonStyle.NEON_CRIMSON)
		x_icon.custom_minimum_size = Vector2(18, 18)
		x_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		x_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		x_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		x_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		x_center.add_child(x_icon)
		row.add_child(del_b)
		list_vb.add_child(card)

func _open_replay_file(path: String) -> void:
	var data := StatsManager.load_replay(path)
	if data.is_empty():
		return
	_current_path = path
	_current_data = data
	_rounds.clear()
	var events: Array = data.get("events", [])
	var cur_round: Dictionary = {}
	for ev in events:
		if typeof(ev) != TYPE_DICTIONARY:
			continue
		if str(ev.get("event", "")) == "round_start":
			if not cur_round.is_empty():
				_rounds.append(cur_round)
			cur_round = {"start": ev, "steps": []}
		elif not cur_round.is_empty():
			cur_round["steps"].append(ev)
	if not cur_round.is_empty():
		_rounds.append(cur_round)

	if _rounds.is_empty():
		return
	_cur_round_idx = 0
	_cur_step_idx = 0
	_analysis_seat = 0
	_reveal_all_hands = false
	_playing = false
	_show_viewer()

func _player_seat() -> int:
	var pcount: int = int(_rounds[_cur_round_idx]["start"].get("player_count", 4)) if not _rounds.is_empty() else int(_current_data.get("player_count", 4))
	return clampi(int(_current_data.get("local_seat", 0)), 0, maxi(0, pcount - 1))

func _apply_speed_btn_style() -> void:
	if _speed_btn == null or not is_instance_valid(_speed_btn):
		return
	var is_fast := _play_speed >= 1.5
	var acc := NeonStyle.NEON_AMBER if is_fast else NeonStyle.NEON_CYAN
	_speed_btn.text = "x2" if is_fast else "x1"
	_speed_btn.tooltip_text = "x2" if is_fast else "x1"
	NeonStyle.apply_button_style(_speed_btn, acc, 12)
	for st_name in ["normal", "hover", "pressed", "disabled"]:
		var sb := _speed_btn.get_theme_stylebox(st_name) as StyleBoxFlat
		if sb != null:
			sb.content_margin_left = 0
			sb.content_margin_right = 0

func _toggle_speed() -> void:
	SfxManager.play("hover")
	_play_speed = 2.0 if _play_speed < 1.5 else 1.0
	_apply_speed_btn_style()

func _show_viewer() -> void:
	_destroy_step_picker()
	_round_states.clear()
	_round_states_idx = -1
	theme = I18n.get_theme()
	_clear_root()
	_ai_panel = null
	_ai_rate_lbl = null
	_ai_body_box = null
	_last_summary_sig = ""

	var pcount: int = int(_rounds[_cur_round_idx]["start"].get("player_count", 4))
	_analysis_seat = _player_seat()
	_analyzer.bind_round(_rounds[_cur_round_idx], "%s:%d" % [_current_path, _cur_round_idx])
	_warmup_stage = 1

	# Top bar: Back to list + Round selector tabs + AI Review Toggle + Speed + Close
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	_root_vb.add_child(top)

	var back_b := NeonStyle.make_button(I18n.t("replay_back_list"), NeonStyle.NEON_AMBER, Vector2(96, 26), 12)
	back_b.pressed.connect(func():
		SfxManager.play("hover")
		_playing = false
		_show_list_view()
	)
	top.add_child(back_b)

	var r_scroll := ScrollContainer.new()
	r_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r_scroll.custom_minimum_size = Vector2(0, 28)
	r_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	r_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	var r_hsb := r_scroll.get_h_scroll_bar()
	if r_hsb != null:
		r_hsb.custom_minimum_size = Vector2(0, 4)
	top.add_child(r_scroll)

	var r_tabs := HBoxContainer.new()
	r_tabs.add_theme_constant_override("separation", 4)
	r_scroll.add_child(r_tabs)
	for i in range(_rounds.size()):
		var rs: Dictionary = _rounds[i]["start"]
		var rtxt := I18n.t("round_fmt", {"wind": I18n.t("wind_%d" % int(rs.get("round_wind", 0))), "num": int(rs.get("round_index", 0)) + 1})
		var hb_n := int(rs.get("honba", 0))
		if hb_n > 0:
			rtxt += "-%d" % hb_n
		var rb := NeonStyle.make_button(rtxt, NeonStyle.NEON_CYAN if i == _cur_round_idx else Color("#3a4966"), Vector2(54, 24), 12)
		var cap_i := i
		rb.pressed.connect(func():
			SfxManager.play("hover")
			_playing = false
			_cur_round_idx = cap_i
			_cur_step_idx = 0
			_show_viewer()
		)
		r_tabs.add_child(rb)

	_reveal_hands_btn = NeonStyle.make_button(
		"%s: %s" % [I18n.t("replay_reveal_hands"), "ON" if _reveal_all_hands else "OFF"],
		NeonStyle.NEON_AMBER if _reveal_all_hands else Color("#3a4966"),
		Vector2(98, 26),
		12
	)
	_reveal_hands_btn.pressed.connect(func():
		SfxManager.play("hover")
		_reveal_all_hands = not _reveal_all_hands
		_reveal_hands_btn.text = "%s: %s" % [I18n.t("replay_reveal_hands"), "ON" if _reveal_all_hands else "OFF"]
		NeonStyle.apply_button_style(_reveal_hands_btn, NeonStyle.NEON_AMBER if _reveal_all_hands else Color("#3a4966"), 12)
		_refresh_step_picker_privacy()
		_render_board()
	)
	top.add_child(_reveal_hands_btn)

	_ai_toggle_btn = NeonStyle.make_button(
		"%s: %s" % [I18n.t("replay_ai_toggle"), "ON" if _ai_enabled else "OFF"],
		NeonStyle.NEON_MAGENTA if _ai_enabled else Color("#3a4966"),
		Vector2(106, 26),
		12
	)
	_ai_toggle_btn.pressed.connect(func():
		SfxManager.play("hover")
		_ai_enabled = not _ai_enabled
		_show_viewer()
	)
	top.add_child(_ai_toggle_btn)

	var close_b := NeonStyle.make_button(I18n.t("menu_close"), NeonStyle.NEON_CRIMSON, Vector2(68, 26), 12)
	close_b.pressed.connect(func():
		SfxManager.play("hover")
		close_modal()
	)
	top.add_child(close_b)

	# Body Row: Left Table Arena + Right Master AI Review Panel (when enabled)
	var body_hb := HBoxContainer.new()
	body_hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_hb.add_theme_constant_override("separation", 6)
	_root_vb.add_child(body_hb)

	_arena = PanelContainer.new()
	_arena.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_arena.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_arena.add_theme_stylebox_override("panel", NeonStyle.panel(Color("#2a4d42"), Color("#0f2e24", 0.98), 2, 6))
	body_hb.add_child(_arena)

	if _ai_enabled:
		_build_ai_panel(body_hb, pcount)

	# Bottom Playback Controls
	var ctrl := HBoxContainer.new()
	ctrl.alignment = BoxContainer.ALIGNMENT_CENTER
	ctrl.add_theme_constant_override("separation", 8)
	_root_vb.add_child(ctrl)

	var start_b := NeonStyle.make_button(I18n.t("replay_start"), NeonStyle.NEON_CRIMSON, Vector2(88, 28), 12)
	start_b.pressed.connect(func():
		_playing = false
		_cur_step_idx = 0
		_render_board()
	)
	ctrl.add_child(start_b)

	var prev_b := NeonStyle.make_button(I18n.t("replay_prev"), NeonStyle.NEON_CYAN, Vector2(96, 28), 12)
	prev_b.pressed.connect(func(): _step_delta(-1))
	ctrl.add_child(prev_b)

	_play_btn = NeonStyle.make_button("", NeonStyle.NEON_GREEN, Vector2(98, 28), 12)
	_play_btn.pressed.connect(_toggle_play)
	var play_hb := HBoxContainer.new()
	play_hb.set_anchors_preset(Control.PRESET_FULL_RECT)
	play_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	play_hb.add_theme_constant_override("separation", 6)
	play_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_play_btn.add_child(play_hb)
	_play_icon_tr = TextureRect.new()
	_play_icon_tr.custom_minimum_size = Vector2(12, 12)
	_play_icon_tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_play_icon_tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_play_icon_tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_play_icon_tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_play_icon_tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	play_hb.add_child(_play_icon_tr)
	_play_lbl = Label.new()
	_play_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_play_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	NeonStyle.apply_label(_play_lbl, 12, NeonStyle.TEXT_MAIN)
	play_hb.add_child(_play_lbl)
	ctrl.add_child(_play_btn)

	_speed_btn = NeonStyle.make_button("x1", NeonStyle.NEON_CYAN, Vector2(28, 28), 12)
	_speed_btn.size = Vector2(28, 28)
	_speed_btn.pressed.connect(_toggle_speed)
	_apply_speed_btn_style()
	ctrl.add_child(_speed_btn)

	var next_b := NeonStyle.make_button(I18n.t("replay_next"), NeonStyle.NEON_CYAN, Vector2(96, 28), 12)
	next_b.pressed.connect(func(): _step_delta(1))
	ctrl.add_child(next_b)

	var end_b := NeonStyle.make_button(I18n.t("replay_end"), NeonStyle.NEON_CRIMSON, Vector2(88, 28), 12)
	end_b.pressed.connect(func():
		_playing = false
		_cur_step_idx = _rounds[_cur_round_idx]["steps"].size()
		_render_board()
	)
	ctrl.add_child(end_b)

	_step_btn = NeonStyle.make_button("", NeonStyle.NEON_AMBER, Vector2(124, 28), 12)
	_step_btn.tooltip_text = I18n.t("replay_jump_tip")
	_step_btn.pressed.connect(_open_step_picker)
	ctrl.add_child(_step_btn)

	_render_board()

func _get_picker_style_pack(kind: String) -> Dictionary:
	if _picker_styles.has(kind):
		return _picker_styles[kind]
	var acc := Color("#283a5c")
	var font_col := NeonStyle.TEXT_MAIN
	if kind == "cur":
		acc = NeonStyle.NEON_AMBER
		font_col = NeonStyle.NEON_AMBER
	elif kind == "dec":
		acc = NeonStyle.NEON_CYAN
		font_col = NeonStyle.NEON_CYAN
	var normal := NeonStyle.panel(acc, Color(acc.r * 0.14 + 0.05, acc.g * 0.14 + 0.06, acc.b * 0.14 + 0.10, 0.96), 1 if kind == "normal" else 2, 3)
	var hover := NeonStyle.panel(acc.lightened(0.28), Color(acc.r * 0.28 + 0.07, acc.g * 0.28 + 0.08, acc.b * 0.28 + 0.12, 0.98), 2, 3)
	var pressed := NeonStyle.panel(Color.WHITE, Color(acc.r * 0.42, acc.g * 0.42, acc.b * 0.42, 1.0), 2, 3)
	for sb in [normal, hover, pressed]:
		sb.content_margin_left = 10
		sb.content_margin_right = 10
		sb.shadow_size = 0
	var pack := {"normal": normal, "hover": hover, "pressed": pressed, "font_col": font_col}
	_picker_styles[kind] = pack
	return pack

func _destroy_step_picker() -> void:
	if _step_picker_overlay != null and is_instance_valid(_step_picker_overlay):
		_step_picker_overlay.queue_free()
	_step_picker_overlay = null
	_step_picker_scroll = null
	_step_picker_list_vb = null
	_step_picker_btns.clear()
	_step_picker_meta.clear()
	_picker_next_row = 0
	_picker_last_cur_step = -1
	_picker_built_round = -1

func _close_step_picker() -> void:
	if _step_picker_overlay != null and is_instance_valid(_step_picker_overlay):
		_step_picker_overlay.visible = false

func _apply_picker_row_visual(step_i: int, is_cur: bool) -> void:
	if step_i < 0 or step_i >= _step_picker_btns.size() or step_i >= _step_picker_meta.size():
		return
	var btn: Button = _step_picker_btns[step_i]
	if not is_instance_valid(btn):
		return
	var meta: Dictionary = _step_picker_meta[step_i]
	var is_dec: bool = bool(meta["is_dec"])
	var kind := "cur" if is_cur else ("dec" if is_dec else "normal")
	var pack := _get_picker_style_pack(kind)
	btn.add_theme_stylebox_override("normal", pack["normal"])
	btn.add_theme_stylebox_override("hover", pack["hover"])
	btn.add_theme_stylebox_override("pressed", pack["pressed"])
	btn.add_theme_color_override("font_color", pack["font_col"])
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", Color.WHITE)
	var desc: String = str(meta["desc_reveal"]) if _reveal_all_hands else str(meta["desc_hidden"])
	var prefix := "[%s] " % I18n.t("replay_step_cur_tag") if is_cur else ("★ " if is_dec else "  ")
	btn.text = "%s%s   %s" % [prefix, str(meta["left"]), desc]

func _refresh_step_picker_privacy() -> void:
	if _step_picker_overlay == null or not is_instance_valid(_step_picker_overlay):
		return
	for i in range(_step_picker_btns.size()):
		if bool(_step_picker_meta[i].get("privacy_sensitive", false)):
			_apply_picker_row_visual(i, i == _picker_last_cur_step)

func _init_step_picker_shell() -> void:
	if _rounds.is_empty() or _cur_round_idx < 0 or _cur_round_idx >= _rounds.size():
		return
	if _step_picker_overlay != null and is_instance_valid(_step_picker_overlay) and _picker_built_round == _cur_round_idx:
		return
	_destroy_step_picker()
	_picker_built_round = _cur_round_idx

	var r: Dictionary = _rounds[_cur_round_idx]
	var rs: Dictionary = r["start"]
	var steps: Array = r["steps"]
	var aka: bool = bool(rs.get("aka_dora_enabled", true))
	var pcount: int = int(rs.get("player_count", 4))
	var pseat: int = _player_seat()

	var dstep_set: Dictionary = {}
	for sidx in _analyzer.get_decision_steps(pseat):
		dstep_set[int(sidx)] = true

	var overlay := ColorRect.new()
	overlay.color = Color(0.02, 0.04, 0.09, 0.72)
	overlay.position = Vector2.ZERO
	overlay.size = Vector2(960, 540)
	overlay.visible = false
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			_close_step_picker()
	)
	add_child(overlay)
	_step_picker_overlay = overlay

	var win := PanelContainer.new()
	win.position = Vector2(240, 62)
	win.size = Vector2(480, 416)
	win.mouse_filter = Control.MOUSE_FILTER_STOP
	win.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_AMBER, Color("#0d1526", 0.99), 2, 10))
	overlay.add_child(win)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	win.add_child(vb)

	# Sub-window header
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	vb.add_child(hdr)

	var r_title := I18n.t("round_fmt", {"wind": I18n.t("wind_%d" % int(rs.get("round_wind", 0))), "num": int(rs.get("round_index", 0)) + 1})
	var ttl := Label.new()
	ttl.text = "%s  ·  %s" % [I18n.t("replay_jump_title"), r_title]
	ttl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	NeonStyle.apply_label(ttl, 14, NeonStyle.NEON_AMBER)
	hdr.add_child(ttl)

	var close_b := NeonStyle.make_button("", NeonStyle.NEON_CRIMSON, Vector2(26, 26), 12)
	close_b.size = Vector2(26, 26)
	close_b.tooltip_text = I18n.t("menu_close")
	close_b.pressed.connect(func():
		SfxManager.play("hover")
		_close_step_picker()
	)
	var x_center := CenterContainer.new()
	x_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	x_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	close_b.add_child(x_center)
	var x_ic := TextureRect.new()
	x_ic.texture = NeonStyle.get_close_x_icon(NeonStyle.NEON_CRIMSON)
	x_ic.custom_minimum_size = Vector2(14, 14)
	x_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	x_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	x_ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	x_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	x_center.add_child(x_ic)
	hdr.add_child(close_b)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)
	_step_picker_scroll = scroll

	var list_vb := VBoxContainer.new()
	list_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_vb.add_theme_constant_override("separation", 3)
	scroll.add_child(list_vb)
	_step_picker_list_vb = list_vb

	# Precompute lightweight metadata rows (buttons are created incrementally per frame)
	var start_lbl := I18n.t("replay_start").replace("|◀ ", "").replace("|◀", "").strip_edges()
	_step_picker_meta.append({
		"left": I18n.t("replay_turn_step_fmt", {"t": 0, "s": 0}),
		"desc_hidden": start_lbl,
		"desc_reveal": start_lbl,
		"is_dec": false,
		"privacy_sensitive": false,
	})

	var turns_taken: Array[int] = [0, 0, 0, 0]
	var cur_turn := 1
	for idx in range(1, steps.size() + 1):
		var ev: Dictionary = steps[idx - 1]
		var etype := str(ev.get("event", ""))
		if etype == "draw" and ev.has("tenpai"):
			etype = "round_draw"
		var s := clampi(int(ev.get("seat", 0)), 0, maxi(0, pcount - 1))
		if etype in ["draw", "discard", "chi", "pon", "daiminkan", "kan", "kita"]:
			cur_turn = maxi(cur_turn, turns_taken[s] + 1)

		var desc_hidden := ""
		var desc_reveal := ""
		var priv := false
		match etype:
			"draw":
				var tid := int(ev.get("tile", -1))
				var full_t := "%s %s %s" % [_seat_name(s), I18n.t("replay_ev_draw"), MahjongTile.code_of(tid, aka)] if tid >= 0 else "%s %s" % [_seat_name(s), I18n.t("replay_ev_draw")]
				desc_reveal = full_t
				if s == pseat:
					desc_hidden = full_t
				else:
					desc_hidden = "%s %s" % [_seat_name(s), I18n.t("replay_ev_draw")]
					priv = true
			"discard":
				var tid := int(ev.get("tile", -1))
				var ri := bool(ev.get("riichi", false))
				desc_hidden = "%s %s %s%s" % [
					_seat_name(s),
					I18n.t("replay_ev_discard"),
					MahjongTile.code_of(tid, aka) if tid >= 0 else "",
					(" [%s]" % I18n.t("act_riichi")) if ri else "",
				]
				desc_reveal = desc_hidden
			"chi", "pon", "daiminkan":
				desc_hidden = "%s [%s]" % [_seat_name(s), I18n.t("act_" + ("kan" if etype == "daiminkan" else etype))]
				desc_reveal = desc_hidden
			"kan":
				desc_hidden = "%s [%s]" % [_seat_name(s), I18n.t("act_kan")]
				desc_reveal = desc_hidden
			"kita":
				desc_hidden = "%s [%s]" % [_seat_name(s), I18n.t("act_kita")]
				desc_reveal = desc_hidden
			"tsumo":
				desc_hidden = "%s · %s" % [_seat_name(s), I18n.t("res_tsumo")]
				desc_reveal = desc_hidden
			"ron":
				desc_hidden = I18n.t("res_ron")
				desc_reveal = desc_hidden
			"round_draw":
				desc_hidden = I18n.t("res_draw")
				desc_reveal = desc_hidden
			"abort":
				desc_hidden = I18n.t(str(ev.get("reason", "res_draw")))
				desc_reveal = desc_hidden
			_:
				desc_hidden = etype
				desc_reveal = etype

		_step_picker_meta.append({
			"left": I18n.t("replay_turn_step_fmt", {"t": cur_turn, "s": idx}),
			"desc_hidden": desc_hidden,
			"desc_reveal": desc_reveal,
			"is_dec": dstep_set.has(idx),
			"privacy_sensitive": priv,
		})
		if etype == "discard":
			turns_taken[s] += 1

	_picker_next_row = 0
	_picker_last_cur_step = _cur_step_idx

func _pump_step_picker_rows(budget: int) -> bool:
	if _step_picker_list_vb == null or not is_instance_valid(_step_picker_list_vb):
		return true
	var total := _step_picker_meta.size()
	var end_i := mini(total, _picker_next_row + budget)
	var fs := NeonStyle.snap_font_size(12)
	for step_i in range(_picker_next_row, end_i):
		var row_btn := Button.new()
		row_btn.custom_minimum_size = Vector2(0, 26)
		row_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row_btn.clip_text = true
		row_btn.focus_mode = Control.FOCUS_NONE
		row_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		row_btn.add_theme_font_size_override("font_size", fs)
		var cap_step := step_i
		row_btn.pressed.connect(func():
			SfxManager.play("hover")
			_cur_step_idx = cap_step
			_close_step_picker()
			_render_board()
		)
		_step_picker_btns.append(row_btn)
		_apply_picker_row_visual(step_i, step_i == _picker_last_cur_step)
		_step_picker_list_vb.add_child(row_btn)
	_picker_next_row = end_i
	return _picker_next_row >= total

func _ensure_step_picker_built() -> void:
	_init_step_picker_shell()
	if _picker_next_row < _step_picker_meta.size():
		_pump_step_picker_rows(_step_picker_meta.size())
	if _warmup_stage > 0 and _warmup_stage < 4:
		_warmup_stage = 4

func _open_step_picker() -> void:
	if _rounds.is_empty():
		return
	SfxManager.play("hover")
	_playing = false
	_update_playback_labels()
	_ensure_step_picker_built()
	if _step_picker_overlay == null or not is_instance_valid(_step_picker_overlay):
		return
	if _picker_last_cur_step != _cur_step_idx:
		var old_s := _picker_last_cur_step
		_picker_last_cur_step = _cur_step_idx
		_apply_picker_row_visual(old_s, false)
		_apply_picker_row_visual(_cur_step_idx, true)
	_step_picker_overlay.visible = true
	var target_y := maxi(0, _cur_step_idx * 29 - 140)
	if _step_picker_scroll != null and is_instance_valid(_step_picker_scroll):
		_step_picker_scroll.scroll_vertical = target_y
		_step_picker_scroll.set_deferred("scroll_vertical", target_y)

func _toggle_play() -> void:
	if _rounds.is_empty():
		return
	var max_s: int = _rounds[_cur_round_idx]["steps"].size()
	if not _playing and _cur_step_idx >= max_s:
		_cur_step_idx = 0
	_playing = not _playing
	_play_accum = 0.42 if _playing else 0.0
	_update_playback_labels()

func _step_delta(delta: int) -> void:
	_playing = false
	var max_s: int = _rounds[_cur_round_idx]["steps"].size()
	_cur_step_idx = clampi(_cur_step_idx + delta, 0, max_s)
	_render_board()

func _update_playback_labels() -> void:
	if _play_icon_tr != null and is_instance_valid(_play_icon_tr) and _play_lbl != null and is_instance_valid(_play_lbl):
		if _playing:
			_play_icon_tr.texture = NeonStyle.get_pause_icon()
			_play_lbl.text = I18n.t("replay_pause").replace("⏸ ", "").replace("⏸", "").strip_edges()
		else:
			_play_icon_tr.texture = NeonStyle.get_play_icon()
			_play_lbl.text = I18n.t("replay_play").replace("▶ ", "").replace("▶", "").strip_edges()
	if _step_btn != null and is_instance_valid(_step_btn) and not _rounds.is_empty():
		_step_btn.text = I18n.t("replay_step_fmt", {"cur": _cur_step_idx, "total": _rounds[_cur_round_idx]["steps"].size()})

func _compute_live_ranks(scores: Array, pcount: int) -> Array[int]:
	var rank_order: Array[int] = []
	for s in range(pcount):
		rank_order.append(s)
	rank_order.sort_custom(func(a: int, b: int) -> bool:
		var sa := int(scores[a])
		var sb := int(scores[b])
		if sa != sb:
			return sa > sb
		return a < b
	)
	var ranks: Array[int] = [1, 2, 3, 4]
	for ri_idx in range(rank_order.size()):
		ranks[rank_order[ri_idx]] = ri_idx + 1
	return ranks

func _precache_round_states(round_idx: int) -> void:
	_round_states.clear()
	_round_states_idx = round_idx
	if round_idx < 0 or round_idx >= _rounds.size():
		return

	var r: Dictionary = _rounds[round_idx]
	var rs: Dictionary = r["start"]
	var pcount: int = int(rs.get("player_count", 4))
	var aka: bool = bool(rs.get("aka_dora_enabled", true))
	var kuitan: bool = bool(rs.get("kuitan_allowed", true))
	var rwind: int = int(rs.get("round_wind", 0))
	var rindex: int = int(rs.get("round_index", 0))
	var dealer: int = int(rs.get("dealer", 0))
	var honba: int = int(rs.get("honba", 0))
	var pseat: int = _player_seat()

	var scores: Array = rs.get("scores", [25000, 25000, 25000, 25000]).duplicate()
	var ranks: Array[int] = _compute_live_ranks(scores, pcount)
	var hands: Array = []
	var raw_hands: Array = rs.get("hands", [])
	for s in range(pcount):
		hands.append(raw_hands[s].duplicate() if s < raw_hands.size() else [])
	var melds: Array = [[], [], [], []]
	var discards: Array = [[], [], [], []]
	var kitas: Array = [[], [], [], []]
	var is_riichi: Array[bool] = [false, false, false, false]
	var turns_taken: Array[int] = [0, 0, 0, 0]
	var dora_inds: Array = rs.get("dora_indicators", []).duplicate()
	var wall_rem: int = int(rs.get("wall_remaining", 55 if pcount == 3 else 70))
	var rsticks: int = int(rs.get("riichi_sticks", 0))
	var drawn_seat := -1
	var drawn_tile := -1
	var last_discard_seat := -1
	var last_discard_idx := -1
	var last_ev_hidden := ""
	var last_ev_reveal := ""
	var round_res: Dictionary = {}

	var st0 := {
		"player_count": pcount,
		"aka": aka,
		"kuitan": kuitan,
		"round_wind": rwind,
		"round_index": rindex,
		"dealer": dealer,
		"honba": honba,
		"riichi_sticks": rsticks,
		"wall_remaining": wall_rem,
		"dora_indicators": dora_inds,
		"scores": scores,
		"ranks": ranks,
		"turns_taken": turns_taken.duplicate(),
		"hands": hands.duplicate(),
		"melds": melds.duplicate(),
		"discards": discards.duplicate(),
		"kitas": kitas.duplicate(),
		"is_riichi": is_riichi.duplicate(),
		"drawn_seat": drawn_seat,
		"drawn_tile": drawn_tile,
		"last_discard_seat": last_discard_seat,
		"last_discard_idx": last_discard_idx,
		"last_ev_hidden": last_ev_hidden,
		"last_ev_reveal": last_ev_reveal,
		"last_ev_text": last_ev_hidden,
		"round_result": round_res,
	}
	_round_states.append(st0)

	var steps: Array = r["steps"]
	for idx in range(steps.size()):
		var ev: Dictionary = steps[idx]
		var etype := str(ev.get("event", ""))
		if etype == "draw" and ev.has("tenpai"):
			etype = "round_draw"
		match etype:
			"draw":
				var s := int(ev.get("seat", 0))
				var tid := int(ev.get("tile", -1))
				if tid >= 0:
					var sh: Array = hands[s].duplicate()
					sh.append(tid)
					hands[s] = sh
				drawn_seat = s
				drawn_tile = tid
				if ev.has("wall_remaining"):
					wall_rem = int(ev["wall_remaining"])
				else:
					wall_rem = maxi(0, wall_rem - 1)
				var full_t := "%s %s" % [_seat_name(s), MahjongTile.code_of(tid, aka)] if tid >= 0 else _seat_name(s)
				last_ev_reveal = full_t
				last_ev_hidden = full_t if s == pseat else _seat_name(s)
			"discard":
				var s := int(ev.get("seat", 0))
				var tid := int(ev.get("tile", -1))
				var was_tsumogiri := bool(ev.get("tsumogiri", tid == drawn_tile))
				var sh: Array = hands[s].duplicate()
				sh.erase(tid)
				var sorted_ints: Array[int] = []
				for htid in sh:
					sorted_ints.append(int(htid))
				MahjongTile.sort_ids(sorted_ints)
				hands[s] = sorted_ints
				var ri := bool(ev.get("riichi", false))
				var sd: Array = discards[s].duplicate()
				sd.append({
					"tile_id": tid,
					"is_riichi_tile": ri,
					"is_tsumogiri": was_tsumogiri,
					"called": false,
				})
				discards[s] = sd
				turns_taken[s] += 1
				last_discard_seat = s
				last_discard_idx = sd.size() - 1
				if ri:
					is_riichi[s] = true
				if ev.has("scores"):
					scores = ev["scores"].duplicate()
					ranks = _compute_live_ranks(scores, pcount)
				if ev.has("riichi_sticks"):
					rsticks = int(ev["riichi_sticks"])
				drawn_seat = -1
				drawn_tile = -1
				last_ev_hidden = "%s -> %s%s" % [_seat_name(s), MahjongTile.code_of(tid, aka), (" [%s]" % I18n.t("act_riichi")) if ri else ""]
				last_ev_reveal = last_ev_hidden
			"chi", "pon", "daiminkan":
				var s := int(ev.get("seat", 0))
				var fs := int(ev.get("from", 0))
				var ctid := int(ev.get("called_tile", -1))
				var mtiles: Array = ev.get("tiles", []).duplicate()
				var sh: Array = hands[s].duplicate()
				for t in mtiles:
					if int(t) != ctid:
						sh.erase(int(t))
				hands[s] = sh
				if not discards[fs].is_empty():
					var fd: Array = discards[fs].duplicate()
					var last_d: Dictionary = fd[-1].duplicate()
					last_d["called"] = true
					fd[-1] = last_d
					discards[fs] = fd
				var sm: Array = melds[s].duplicate()
				sm.append({"type": etype, "tiles": mtiles, "from": fs, "called_tile": ctid})
				melds[s] = sm
				drawn_seat = -1
				drawn_tile = -1
				last_discard_seat = -1
				last_discard_idx = -1
				last_ev_hidden = "%s [%s]" % [_seat_name(s), I18n.t("act_" + ("kan" if etype == "daiminkan" else etype))]
				last_ev_reveal = last_ev_hidden
			"kan":
				var s := int(ev.get("seat", 0))
				var kkind := str(ev.get("kan_kind", ""))
				var ktiles: Array = ev.get("tiles", []).duplicate()
				if ev.has("dora_indicators"):
					dora_inds = ev["dora_indicators"].duplicate()
				if kkind == "ankan":
					var sh: Array = hands[s].duplicate()
					for t in ktiles:
						sh.erase(int(t))
					hands[s] = sh
					var sm: Array = melds[s].duplicate()
					sm.append({"type": "ankan", "tiles": ktiles, "from": s, "called_tile": -1})
					melds[s] = sm
				elif kkind == "shouminkan" and not ktiles.is_empty():
					var kt := int(ktiles[-1])
					var sh: Array = hands[s].duplicate()
					sh.erase(kt)
					hands[s] = sh
					var sm: Array = melds[s].duplicate()
					for mi in range(sm.size()):
						if sm[mi]["type"] == "pon" and MahjongTile.type_of(int(sm[mi]["tiles"][0])) == (kt >> 2):
							var nm: Dictionary = sm[mi].duplicate()
							nm["type"] = "shouminkan"
							var nt: Array = nm["tiles"].duplicate()
							nt.append(kt)
							nm["tiles"] = nt
							sm[mi] = nm
							break
					melds[s] = sm
				last_ev_hidden = "%s [%s]" % [_seat_name(s), I18n.t("act_kan")]
				last_ev_reveal = last_ev_hidden
			"kita":
				var s := int(ev.get("seat", 0))
				var tid := int(ev.get("tile", -1))
				var sh: Array = hands[s].duplicate()
				sh.erase(tid)
				hands[s] = sh
				var sk: Array = kitas[s].duplicate()
				sk.append(tid)
				kitas[s] = sk
				last_ev_hidden = "%s [%s]" % [_seat_name(s), I18n.t("act_kita")]
				last_ev_reveal = last_ev_hidden
			"tsumo", "ron", "round_draw", "abort":
				if ev.has("scores"):
					scores = ev["scores"].duplicate()
					ranks = _compute_live_ranks(scores, pcount)
				round_res = ev.get("result", {})
				last_discard_seat = -1
				last_discard_idx = -1
				if etype == "tsumo" or etype == "ron":
					rsticks = 0
				if etype == "tsumo":
					last_ev_hidden = "%s · %s" % [_seat_name(int(ev.get("seat", 0))), I18n.t("res_tsumo")]
				elif etype == "ron":
					last_ev_hidden = I18n.t("res_ron")
				elif etype == "round_draw":
					last_ev_hidden = I18n.t("res_draw")
				else:
					last_ev_hidden = I18n.t(str(ev.get("reason", "res_draw")))
				last_ev_reveal = last_ev_hidden
		_round_states.append({
			"player_count": pcount,
			"aka": aka,
			"kuitan": kuitan,
			"round_wind": rwind,
			"round_index": rindex,
			"dealer": dealer,
			"honba": honba,
			"riichi_sticks": rsticks,
			"wall_remaining": wall_rem,
			"dora_indicators": dora_inds,
			"scores": scores,
			"ranks": ranks,
			"turns_taken": turns_taken.duplicate(),
			"hands": hands.duplicate(),
			"melds": melds.duplicate(),
			"discards": discards.duplicate(),
			"kitas": kitas.duplicate(),
			"is_riichi": is_riichi.duplicate(),
			"drawn_seat": drawn_seat,
			"drawn_tile": drawn_tile,
			"last_discard_seat": last_discard_seat,
			"last_discard_idx": last_discard_idx,
			"last_ev_hidden": last_ev_hidden,
			"last_ev_reveal": last_ev_reveal,
			"last_ev_text": last_ev_hidden,
			"round_result": round_res,
		})

func _build_step0_state(round_idx: int) -> Dictionary:
	var r: Dictionary = _rounds[round_idx]
	var rs: Dictionary = r["start"]
	var pcount: int = int(rs.get("player_count", 4))
	var scores: Array = rs.get("scores", [25000, 25000, 25000, 25000]).duplicate()
	var hands: Array = []
	var raw_hands: Array = rs.get("hands", [])
	for s in range(pcount):
		hands.append(raw_hands[s].duplicate() if s < raw_hands.size() else [])
	return {
		"player_count": pcount,
		"aka": bool(rs.get("aka_dora_enabled", true)),
		"kuitan": bool(rs.get("kuitan_allowed", true)),
		"round_wind": int(rs.get("round_wind", 0)),
		"round_index": int(rs.get("round_index", 0)),
		"dealer": int(rs.get("dealer", 0)),
		"honba": int(rs.get("honba", 0)),
		"riichi_sticks": int(rs.get("riichi_sticks", 0)),
		"wall_remaining": int(rs.get("wall_remaining", 55 if pcount == 3 else 70)),
		"dora_indicators": rs.get("dora_indicators", []).duplicate(),
		"scores": scores,
		"ranks": _compute_live_ranks(scores, pcount),
		"turns_taken": [0, 0, 0, 0],
		"hands": hands,
		"melds": [[], [], [], []],
		"discards": [[], [], [], []],
		"kitas": [[], [], [], []],
		"is_riichi": [false, false, false, false],
		"drawn_seat": -1,
		"drawn_tile": -1,
		"last_discard_seat": -1,
		"last_discard_idx": -1,
		"last_ev_hidden": "",
		"last_ev_reveal": "",
		"last_ev_text": "",
		"round_result": {},
	}

func _reconstruct_state(round_idx: int, step_idx: int) -> Dictionary:
	if _round_states_idx != round_idx or _round_states.is_empty():
		if step_idx == 0:
			return _build_step0_state(round_idx)
		_precache_round_states(round_idx)
	var clamped := clampi(step_idx, 0, maxi(0, _round_states.size() - 1))
	var st: Dictionary = _round_states[clamped]
	st["last_ev_text"] = st["last_ev_reveal"] if _reveal_all_hands else st["last_ev_hidden"]
	return st

func _seat_name(seat: int) -> String:
	var chars: Array = _current_data.get("chars", [])
	if seat >= 0 and seat < chars.size() and typeof(chars[seat]) == TYPE_DICTIONARY:
		var names_d: Dictionary = chars[seat].get("names", {})
		return str(names_d.get(I18n.current_locale, names_d.get("zh_CN", "P%d" % (seat + 1))))
	return "%s%d" % [I18n.t("ai_tag"), seat + 1]

func _register_hl_tile(tr: TextureRect, tid: int) -> void:
	if tid < 0:
		return
	_hl_tile_nodes.append({
		"node": tr,
		"type": tid >> 2,
		"base_mod": tr.modulate,
	})

func _tile_icon(tid: int, aka: bool, sz: Vector2, dim: bool = false, hl: bool = false) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = TileAtlas.get_hand_tex(tid, aka)
	tr.custom_minimum_size = sz
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if hl:
		tr.modulate = Color(1.22, 1.22, 0.85, 1.0)
	elif dim:
		tr.modulate = Color(0.55, 0.55, 0.62, 0.85)
	return tr

func _tile_back_icon(sz: Vector2, hl: bool = false) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = TileAtlas.get_hand_tex_by_code("back")
	tr.custom_minimum_size = sz
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if hl:
		tr.modulate = Color(1.18, 1.18, 0.90, 1.0)
	return tr

func _make_marked_hand_tile(tid: int, aka: bool, sz: Vector2, is_drawn: bool, mark_best: bool, mark_actual: bool, hover_enabled: bool = false) -> Control:
	var ctrl: Control
	if not mark_best and not mark_actual:
		ctrl = _tile_icon(tid, aka, sz, false, is_drawn)
	else:
		var holder := Control.new()
		holder.custom_minimum_size = sz + Vector2(2, 4)
		var border_col := NeonStyle.NEON_CYAN if mark_best else NeonStyle.NEON_CRIMSON
		var bg := ColorRect.new()
		bg.color = Color(border_col.r, border_col.g, border_col.b, 0.90)
		bg.position = Vector2(0, 0)
		bg.size = sz + Vector2(2, 4)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(bg)
		var ic := _tile_icon(tid, aka, sz, false, is_drawn or mark_best)
		ic.position = Vector2(1, 2)
		ic.size = sz
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(ic)
		if mark_best:
			var bar_top := ColorRect.new()
			bar_top.color = NeonStyle.NEON_AMBER
			bar_top.position = Vector2(0, 0)
			bar_top.size = Vector2(sz.x + 2, 2)
			bar_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
			holder.add_child(bar_top)
		ctrl = holder
	if hover_enabled:
		ctrl.mouse_filter = Control.MOUSE_FILTER_PASS
		var ttype := tid >> 2
		ctrl.mouse_entered.connect(func() -> void: _set_hover_tile_type(ttype))
		ctrl.mouse_exited.connect(func() -> void: _set_hover_tile_type(-1))
	return ctrl

func _make_river_tile(d: Dictionary, aka: bool, is_latest: bool) -> Control:
	var tid := int(d["tile_id"])
	var is_called := bool(d.get("called", false))
	var is_riichi := bool(d.get("is_riichi_tile", false))
	var is_tsumogiri := bool(d.get("is_tsumogiri", false))
	var sz := Vector2(15, 21)

	var ic := _tile_icon(tid, aka, sz, false, false)
	if is_called:
		ic.modulate = Color(0.45, 0.48, 0.56, 0.68)
	elif is_tsumogiri:
		ic.modulate = Color(0.73, 0.77, 0.85, 0.94)
	else:
		ic.modulate = Color(1.0, 1.0, 1.0, 1.0)

	var tip := I18n.t("replay_tsumogiri_tip") if is_tsumogiri else I18n.t("replay_tedashi_tip")
	if is_riichi:
		tip += " · " + I18n.t("act_riichi")
	ic.tooltip_text = tip
	ic.mouse_filter = Control.MOUSE_FILTER_PASS
	_register_hl_tile(ic, tid)

	if not is_riichi and not is_latest:
		return ic

	var holder := Control.new()
	holder.custom_minimum_size = sz + Vector2(2, 2)
	holder.tooltip_text = tip
	holder.mouse_filter = Control.MOUSE_FILTER_PASS

	var frame := ColorRect.new()
	frame.position = Vector2.ZERO
	frame.size = sz + Vector2(2, 2)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if is_riichi:
		frame.color = Color("#ff3b6b")
	else:
		frame.color = Color("#ffe26a")
	holder.add_child(frame)

	ic.position = Vector2(1, 1)
	ic.size = sz
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(ic)

	if is_riichi:
		var top_bar := ColorRect.new()
		top_bar.color = NeonStyle.NEON_AMBER
		top_bar.position = Vector2(0, 0)
		top_bar.size = Vector2(sz.x + 2, 2)
		top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(top_bar)
	if is_latest:
		var bot_bar := ColorRect.new()
		bot_bar.color = NeonStyle.NEON_CYAN
		bot_bar.position = Vector2(0, sz.y)
		bot_bar.size = Vector2(sz.x + 2, 2)
		bot_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(bot_bar)

	return holder

func _make_meld_strip(m: Dictionary, seat: int, pcount: int, aka: bool, sz: Vector2 = Vector2(14, 20), register_hl: bool = true) -> Control:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 1)
	var mtype := str(m.get("type", ""))
	var mtiles: Array = m.get("tiles", [])
	var ctid := int(m.get("called_tile", -1))
	var fseat := int(m.get("from", m.get("from_seat", seat)))

	if mtype == "ankan" and mtiles.size() == 4:
		var b0 := _tile_back_icon(sz)
		b0.tooltip_text = I18n.t("act_kan")
		b0.mouse_filter = Control.MOUSE_FILTER_PASS
		hb.add_child(b0)
		for idx in [1, 2]:
			var mti := int(mtiles[idx])
			var ic := _tile_icon(mti, aka, sz)
			ic.tooltip_text = I18n.t("act_kan")
			ic.mouse_filter = Control.MOUSE_FILTER_PASS
			if register_hl:
				_register_hl_tile(ic, mti)
			hb.add_child(ic)
		var b3 := _tile_back_icon(sz)
		b3.tooltip_text = I18n.t("act_kan")
		b3.mouse_filter = Control.MOUSE_FILTER_PASS
		hb.add_child(b3)
		return hb

	if fseat >= 0 and fseat != seat and pcount >= 3:
		var rel := (fseat - seat + pcount) % pcount
		var arrow := ""
		if pcount == 4:
			arrow = "→" if rel == 1 else ("↑" if rel == 2 else "←")
		else:
			arrow = "→" if rel == 1 else "←"
		var al := Label.new()
		al.text = arrow
		al.tooltip_text = _seat_name(fseat)
		al.mouse_filter = Control.MOUSE_FILTER_PASS
		NeonStyle.apply_label(al, 10, NeonStyle.TEXT_DIM)
		hb.add_child(al)

	for mt in mtiles:
		var mti := int(mt)
		var ic := _tile_icon(mti, aka, sz)
		if register_hl:
			_register_hl_tile(ic, mti)
		if mti == ctid:
			var wrap := Control.new()
			wrap.custom_minimum_size = sz + Vector2(0, 2)
			ic.position = Vector2.ZERO
			ic.size = sz
			wrap.add_child(ic)
			var bar := ColorRect.new()
			bar.color = NeonStyle.NEON_AMBER
			bar.position = Vector2(0, sz.y)
			bar.size = Vector2(sz.x, 2)
			bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
			wrap.add_child(bar)
			hb.add_child(wrap)
		else:
			hb.add_child(ic)
	return hb

func _is_seat_revealed_at_end(st: Dictionary, seat: int) -> bool:
	var rr: Dictionary = st.get("round_result", {})
	if rr.is_empty():
		return false
	for w in rr.get("winners", []):
		if int(w.get("seat", -1)) == seat:
			return true
	for rh in rr.get("revealed_hands", []):
		if int(rh.get("seat", -1)) == seat:
			return true
	return false

func _build_seat_strip(st: Dictionary, seat: int, compact: bool, analysis: Dictionary = {}) -> Control:
	var aka: bool = bool(st["aka"])
	var dealer: int = int(st["dealer"])
	var pcount: int = int(st["player_count"])
	var wind := (seat - dealer + pcount) % pcount
	var tsz := Vector2(15, 21) if compact else Vector2(22, 30)

	var card := PanelContainer.new()
	var is_turn := (int(st["drawn_seat"]) == seat)
	var is_focused_seat := _ai_enabled and (seat == _analysis_seat)
	var border_col := NeonStyle.NEON_AMBER if is_turn else (NeonStyle.NEON_MAGENTA if is_focused_seat else Color("#27463c"))
	card.add_theme_stylebox_override(
		"panel",
		NeonStyle.panel(border_col, Color("#0a1a16", 0.92), 1, 5)
	)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 3)
	card.add_child(vb)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 6)
	vb.add_child(hdr)

	if seat == dealer:
		var dl := Label.new()
		dl.text = "[%s]" % I18n.t("replay_dealer_tag")
		NeonStyle.apply_label(dl, 11, NeonStyle.NEON_AMBER)
		hdr.add_child(dl)

	var nl := Label.new()
	nl.text = "[%s] %s" % [I18n.t("wind_%d" % wind), _seat_name(seat)]
	NeonStyle.apply_label(nl, 12, NeonStyle.NEON_AMBER if is_turn else NeonStyle.TEXT_MAIN)
	hdr.add_child(nl)

	var sc_l := Label.new()
	sc_l.text = str(int(st["scores"][seat]))
	NeonStyle.apply_label(sc_l, 12, NeonStyle.NEON_CYAN)
	hdr.add_child(sc_l)

	var rank := int(st["ranks"][seat])
	var rank_col := NeonStyle.NEON_AMBER if rank == 1 else (NeonStyle.NEON_CYAN if rank == 2 else (NeonStyle.NEON_CRIMSON if rank == pcount else NeonStyle.TEXT_MAIN))
	var rank_l := Label.new()
	rank_l.text = I18n.t("replay_rank_fmt", {"n": rank})
	NeonStyle.apply_label(rank_l, 11, rank_col)
	hdr.add_child(rank_l)

	if bool(st["is_riichi"][seat]):
		var rl := Label.new()
		rl.text = I18n.t("act_riichi")
		NeonStyle.apply_label(rl, 12, NeonStyle.NEON_CRIMSON)
		hdr.add_child(rl)

	var turn_l := Label.new()
	turn_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	turn_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	turn_l.text = I18n.t("replay_turn_fmt", {"n": int(st["turns_taken"][seat])})
	NeonStyle.apply_label(turn_l, 11, NeonStyle.TEXT_DIM)
	hdr.add_child(turn_l)

	# Determine AI optimal & actual tile highlight on this seat's active hand
	var hl_best_tid := -1
	var hl_actual_tid := -1
	if _ai_enabled and bool(analysis.get("valid", false)) and int(analysis.get("seat", -1)) == seat and str(analysis.get("kind", "")) == "self" and not bool(analysis.get("is_review_prev", false)):
		var best_c: Dictionary = analysis["best"]
		hl_best_tid = int(best_c.get("tile_id", -1))
		if not bool(analysis.get("is_best", true)):
			var act_d: Dictionary = analysis["actual"]
			hl_actual_tid = int(act_d.get("tile_id", -1))

	var hand_flow := HBoxContainer.new()
	hand_flow.add_theme_constant_override("separation", 1)
	vb.add_child(hand_flow)
	var h: Array = st["hands"][seat]
	var dt := int(st["drawn_tile"]) if int(st["drawn_seat"]) == seat else -1
	var pov_seat := _analysis_seat if _ai_enabled else 0
	var reveal_hand := _reveal_all_hands or (seat == pov_seat) or _is_seat_revealed_at_end(st, seat)
	var skipped_drawn := false
	for tid in h:
		var ti := int(tid)
		if ti == dt and not skipped_drawn:
			skipped_drawn = true
			continue
		if reveal_hand:
			hand_flow.add_child(_make_marked_hand_tile(ti, aka, tsz, false, ti == hl_best_tid, ti == hl_actual_tid, true))
		else:
			hand_flow.add_child(_tile_back_icon(tsz, false))
	if skipped_drawn:
		var g := Control.new(); g.custom_minimum_size = Vector2(4, 1); hand_flow.add_child(g)
		if reveal_hand:
			hand_flow.add_child(_make_marked_hand_tile(dt, aka, tsz, true, dt == hl_best_tid, dt == hl_actual_tid, true))
		else:
			hand_flow.add_child(_tile_back_icon(tsz, true))
	for m in st["melds"][seat]:
		var mg := Control.new(); mg.custom_minimum_size = Vector2(5, 1); hand_flow.add_child(mg)
		hand_flow.add_child(_make_meld_strip(m, seat, pcount, aka, Vector2(14, 20), true))
	var seat_kitas: Array = st["kitas"][seat]
	if not seat_kitas.is_empty():
		var kg := Control.new(); kg.custom_minimum_size = Vector2(5, 1); hand_flow.add_child(kg)
		var kl := Label.new()
		kl.text = I18n.t("replay_kita_tag", {"n": seat_kitas.size()})
		NeonStyle.apply_label(kl, 11, NeonStyle.NEON_CYAN)
		hand_flow.add_child(kl)
		for kt in seat_kitas:
			var k_ic := _tile_icon(int(kt), aka, Vector2(14, 20))
			_register_hl_tile(k_ic, int(kt))
			hand_flow.add_child(k_ic)

	# River strip (compact wrap of up to 18 tiles across rows)
	var riv_vb := VBoxContainer.new()
	riv_vb.add_theme_constant_override("separation", 1)
	vb.add_child(riv_vb)
	var riv: Array = st["discards"][seat]
	var latest_s := int(st["last_discard_seat"])
	var latest_i := int(st["last_discard_idx"])
	var cur_row: HBoxContainer = null
	for i in range(riv.size()):
		if i % 6 == 0:
			cur_row = HBoxContainer.new()
			cur_row.add_theme_constant_override("separation", 1)
			riv_vb.add_child(cur_row)
		var d: Dictionary = riv[i]
		var is_latest := (seat == latest_s and i == latest_i)
		cur_row.add_child(_make_river_tile(d, aka, is_latest))

	return card

func _build_ai_panel(parent: Control, pcount: int) -> void:
	_ai_panel = PanelContainer.new()
	_ai_panel.custom_minimum_size = Vector2(246, 0)
	_ai_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_ai_panel.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_MAGENTA, Color("#11172a", 0.98), 2, 7))
	parent.add_child(_ai_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 5)
	_ai_panel.add_child(vb)

	# Title + Player Seat badge (locked to the player's own decisions)
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 4)
	vb.add_child(hdr)

	var ttl := Label.new()
	ttl.text = I18n.t("replay_ai_title")
	ttl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	NeonStyle.apply_label(ttl, 12, NeonStyle.NEON_MAGENTA)
	hdr.add_child(ttl)

	var seat_sb := NeonStyle.panel(NeonStyle.NEON_CYAN, Color("#0b1324", 0.92), 1, 2)
	seat_sb.content_margin_left = 6
	seat_sb.content_margin_right = 6
	var seat_badge := PanelContainer.new()
	seat_badge.add_theme_stylebox_override("panel", seat_sb)
	var seat_lbl := Label.new()
	seat_lbl.text = I18n.t("replay_ai_seat_fmt", {"name": _seat_name(_analysis_seat)})
	NeonStyle.apply_label(seat_lbl, 11, NeonStyle.NEON_CYAN)
	seat_badge.add_child(seat_lbl)
	hdr.add_child(seat_badge)

	# Round match-rate / scan progress label
	_ai_rate_lbl = Label.new()
	NeonStyle.apply_label(_ai_rate_lbl, 12, NeonStyle.NEON_AMBER)
	vb.add_child(_ai_rate_lbl)

	# Quick Jump Controls (Player's own genuine decisions only)
	var jmp_hb := HBoxContainer.new()
	jmp_hb.add_theme_constant_override("separation", 6)
	vb.add_child(jmp_hb)

	var prev_dec := NeonStyle.make_button(I18n.t("replay_ai_prev_dec"), NeonStyle.NEON_CYAN, Vector2(0, 24), 12)
	prev_dec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prev_dec.pressed.connect(func(): _jump_decision(-1))
	jmp_hb.add_child(prev_dec)

	var next_dec := NeonStyle.make_button(I18n.t("replay_ai_next_dec"), NeonStyle.NEON_CYAN, Vector2(0, 24), 12)
	next_dec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	next_dec.pressed.connect(func(): _jump_decision(1))
	jmp_hb.add_child(next_dec)

	var div := ColorRect.new()
	div.custom_minimum_size = Vector2(0, 1)
	div.color = Color("#283654")
	vb.add_child(div)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_child(scroll)

	_ai_body_box = VBoxContainer.new()
	_ai_body_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ai_body_box.add_theme_constant_override("separation", 5)
	scroll.add_child(_ai_body_box)

func _refresh_ai_summary_header() -> void:
	if _ai_rate_lbl == null or not is_instance_valid(_ai_rate_lbl):
		return
	if _warmup_stage > 0 and _warmup_stage < 3:
		_ai_rate_lbl.text = I18n.t("replay_ai_scanning", {"cur": 0, "total": "?"})
		_ai_rate_lbl.add_theme_color_override("font_color", NeonStyle.TEXT_DIM)
		return
	var s := _analyzer.get_round_summary(_analysis_seat)
	var sig := "%s:%d:%d:%d" % [str(s["done"]), int(s["scanned"]), int(s["decisions"]), int(s["optimal"])]
	if sig == _last_summary_sig:
		return
	_last_summary_sig = sig
	if not bool(s["done"]):
		_ai_rate_lbl.text = I18n.t("replay_ai_scanning", {"cur": int(s["scanned"]), "total": int(s["total_candidates"])})
		_ai_rate_lbl.add_theme_color_override("font_color", NeonStyle.TEXT_DIM)
	elif int(s["decisions"]) <= 0:
		_ai_rate_lbl.text = I18n.t("replay_ai_no_decisions")
		_ai_rate_lbl.add_theme_color_override("font_color", NeonStyle.TEXT_DIM)
	else:
		var pct := int(roundf(float(s["match_rate"]) * 100.0))
		_ai_rate_lbl.text = I18n.t("replay_ai_rate_fmt", {"rate": pct, "opt": int(s["optimal"]), "total": int(s["decisions"])})
		_ai_rate_lbl.add_theme_color_override("font_color", NeonStyle.NEON_GREEN if pct >= 70 else (NeonStyle.NEON_AMBER if pct >= 45 else NeonStyle.NEON_CRIMSON))

func _jump_decision(direction: int) -> void:
	SfxManager.play("hover")
	_playing = false
	_analysis_seat = _player_seat()
	var dsteps := _analyzer.get_decision_steps(_analysis_seat)
	if dsteps.is_empty():
		return
	var target := -1
	if direction >= 0:
		for sidx in dsteps:
			if sidx > _cur_step_idx:
				target = sidx
				break
		if target == -1:
			target = dsteps[0]
	else:
		for i in range(dsteps.size() - 1, -1, -1):
			if dsteps[i] < _cur_step_idx:
				target = dsteps[i]
				break
		if target == -1:
			target = dsteps[-1]
	_cur_step_idx = target
	_render_board()

func _format_cand_label(cand: Dictionary, aka: bool) -> String:
	var act := str(cand.get("action", "discard"))
	var tid := int(cand.get("tile_id", -1))
	var act_txt := I18n.t("replay_ai_act_" + act)
	if act == "skip":
		return act_txt
	if act == "kita":
		return act_txt
	if tid >= 0:
		return "%s %s" % [act_txt, MahjongTile.code_of(tid, aka)]
	return act_txt

func _grade_color(grade: String) -> Color:
	match grade:
		"optimal": return NeonStyle.NEON_GREEN
		"good": return NeonStyle.NEON_CYAN
		"inaccuracy": return NeonStyle.NEON_AMBER
		_: return NeonStyle.NEON_CRIMSON

func _render_ai_analysis(analysis: Dictionary) -> void:
	_refresh_ai_summary_header()
	if _ai_body_box == null or not is_instance_valid(_ai_body_box):
		return
	for c in _ai_body_box.get_children():
		c.queue_free()

	if not bool(analysis.get("valid", false)):
		var wait_l := Label.new()
		wait_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		wait_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if I18n.current_locale == "en" else TextServer.AUTOWRAP_ARBITRARY
		wait_l.text = I18n.t("replay_ai_wait_turn", {"name": _seat_name(_analysis_seat)})
		NeonStyle.apply_label(wait_l, 12, NeonStyle.TEXT_DIM)
		_ai_body_box.add_child(wait_l)
		return

	var aka: bool = bool(analysis.get("aka", true))
	var grade := str(analysis.get("grade", "good"))
	var gcol := _grade_color(grade)
	var is_prev := bool(analysis.get("is_review_prev", false))

	# Verdict Summary Card
	var vcard := PanelContainer.new()
	vcard.add_theme_stylebox_override("panel", NeonStyle.panel(gcol, Color("#151f36", 0.96), 1, 5))
	_ai_body_box.add_child(vcard)
	var vvb := VBoxContainer.new()
	vvb.add_theme_constant_override("separation", 3)
	vcard.add_child(vvb)

	var vhdr := HBoxContainer.new()
	vhdr.add_theme_constant_override("separation", 4)
	vvb.add_child(vhdr)
	var glbl := Label.new()
	glbl.text = I18n.t("replay_ai_grade_" + grade) + (" " + I18n.t("replay_ai_prev_tag") if is_prev else "")
	glbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	NeonStyle.apply_label(glbl, 12, gcol)
	vhdr.add_child(glbl)

	var best_c: Dictionary = analysis["best"]
	var act_d: Dictionary = analysis["actual"]
	var act_pct := float(analysis.get("actual_prob", 0.0)) * 100.0
	var best_pct := float(best_c.get("prob", 0.0)) * 100.0

	# Actual vs Best line
	var cmp_row := HBoxContainer.new()
	cmp_row.add_theme_constant_override("separation", 4)
	vvb.add_child(cmp_row)
	var act_l := Label.new()
	act_l.text = "%s: %s (%.1f%%)" % [I18n.t("replay_ai_actual"), _format_cand_label(act_d, aka), act_pct]
	NeonStyle.apply_label(act_l, 12, Color.WHITE if bool(analysis["is_best"]) else gcol)
	cmp_row.add_child(act_l)

	if not bool(analysis["is_best"]):
		var best_row := HBoxContainer.new()
		best_row.add_theme_constant_override("separation", 4)
		vvb.add_child(best_row)
		var best_l := Label.new()
		best_l.text = "%s: %s (%.1f%%)" % [I18n.t("replay_ai_best"), _format_cand_label(best_c, aka), best_pct]
		NeonStyle.apply_label(best_l, 12, NeonStyle.NEON_CYAN)
		best_row.add_child(best_l)

	# Shanten / Ukeire summary for optimal pick
	var best_sh := int(best_c.get("shanten", -1))
	var best_uk := int(best_c.get("ukeire", -1))
	if best_sh >= 0 and best_sh < 20 and best_uk >= 0:
		var sh_l := Label.new()
		if best_sh == 0:
			sh_l.text = I18n.t("replay_ai_shanten_tenpai", {"u": best_uk})
		else:
			sh_l.text = I18n.t("replay_ai_shanten_fmt", {"s": best_sh, "u": best_uk})
		NeonStyle.apply_label(sh_l, 12, NeonStyle.TEXT_DIM)
		vvb.add_child(sh_l)

	# Top-5 Candidates with Policy Softmax Probability Bars
	var cands: Array = analysis["candidates"]
	var actual_key := str(act_d.get("key", ""))
	var shown_actual := false
	var show_list: Array[Dictionary] = []
	for i in range(mini(5, cands.size())):
		var cd: Dictionary = cands[i]
		if str(cd["key"]) == actual_key:
			shown_actual = true
		show_list.append(cd)
	# If the actual played move ranked outside Top-5, append it at the bottom for comparison
	if not shown_actual:
		for i in range(5, cands.size()):
			if str(cands[i]["key"]) == actual_key:
				show_list.append(cands[i])
				break

	for idx in range(show_list.size()):
		var cd: Dictionary = show_list[idx]
		var is_top := (int(cd.get("rank_idx", idx)) == 0)
		var is_act := (str(cd["key"]) == actual_key)
		var prob := float(cd.get("prob", 0.0))
		var bar_col := NeonStyle.NEON_CYAN if is_top else (gcol if is_act else Color("#5e7499"))

		var row_card := PanelContainer.new()
		var rborder := NeonStyle.NEON_CYAN if is_top else (gcol if is_act else Color("#24314a"))
		row_card.add_theme_stylebox_override("panel", NeonStyle.panel(rborder, Color("#0e1629", 0.94), 1, 4))
		_ai_body_box.add_child(row_card)

		var rvb := VBoxContainer.new()
		rvb.add_theme_constant_override("separation", 2)
		row_card.add_child(rvb)

		var rtop := HBoxContainer.new()
		rtop.add_theme_constant_override("separation", 5)
		rvb.add_child(rtop)

		var ctid := int(cd.get("tile_id", -1))
		if ctid >= 0 and str(cd.get("action", "")) != "skip":
			rtop.add_child(_tile_icon(ctid, aka, Vector2(14, 20), false, is_top))

		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var tag := ""
		if is_top and is_act:
			tag = " ★✓"
		elif is_top:
			tag = " ★"
		elif is_act:
			tag = " ●"
		lbl.text = "#%d %s%s" % [int(cd.get("rank_idx", idx)) + 1, _format_cand_label(cd, aka), tag]
		NeonStyle.apply_label(lbl, 12, NeonStyle.NEON_CYAN if is_top else (gcol if is_act else NeonStyle.TEXT_MAIN))
		rtop.add_child(lbl)

		var plbl := Label.new()
		plbl.text = "%.1f%%" % (prob * 100.0)
		NeonStyle.apply_label(plbl, 12, bar_col)
		rtop.add_child(plbl)

		# Proportional Policy Probability Bar
		var bar_bg := ColorRect.new()
		bar_bg.custom_minimum_size = Vector2(0, 4)
		bar_bg.color = Color("#1a243b")
		rvb.add_child(bar_bg)

		var bar_fill := ColorRect.new()
		bar_fill.color = bar_col
		bar_fill.anchor_left = 0.0
		bar_fill.anchor_top = 0.0
		bar_fill.anchor_bottom = 1.0
		bar_fill.anchor_right = clampf(prob, 0.015, 1.0)
		bar_bg.add_child(bar_fill)

func _set_hover_tile_type(tile_type: int) -> void:
	if _hovered_tile_type == tile_type:
		return
	_hovered_tile_type = tile_type
	for entry in _hl_tile_nodes:
		var node: TextureRect = entry["node"]
		if not is_instance_valid(node):
			continue
		if tile_type >= 0 and int(entry["type"]) == tile_type:
			node.modulate = Color(1.55, 1.42, 0.65, 1.0)
		else:
			node.modulate = entry["base_mod"]
	_refresh_wait_bar(tile_type)

func _refresh_wait_bar(hover_discard_type: int) -> void:
	if _wait_bar == null or not is_instance_valid(_wait_bar):
		return
	for c in _wait_bar.get_children():
		c.queue_free()
	_wait_bar.visible = false

	if _last_st.is_empty() or not _last_st["round_result"].is_empty():
		return

	var pcount: int = int(_last_st["player_count"])
	var aka: bool = bool(_last_st["aka"])
	var pov_seat := _analysis_seat if _ai_enabled else 0
	if pov_seat < 0 or pov_seat >= pcount:
		return

	var raw_h: Array = _last_st["hands"][pov_seat]
	var melds_s: Array = _last_st["melds"][pov_seat]
	var m_cnt := melds_s.size()
	var target_len := 13 - 3 * m_cnt

	var h_ids: Array[int] = []
	for tid in raw_h:
		h_ids.append(int(tid))

	var preview_tid := -1
	if h_ids.size() == target_len:
		pass
	elif h_ids.size() == target_len + 1 and hover_discard_type >= 0:
		var rem_idx := -1
		for i in range(h_ids.size()):
			if (h_ids[i] >> 2) == hover_discard_type:
				rem_idx = i
				break
		if rem_idx < 0:
			return
		preview_tid = h_ids[rem_idx]
		h_ids.remove_at(rem_idx)
	else:
		return

	var waits := ShantenCalc.get_tenpai_waits(MahjongTile.counts34_from_ids(h_ids), m_cnt)
	if waits.is_empty():
		return

	# Count all tiles visible to POV seat (dora indicators, uncalled discards, melds, kitas, POV hand)
	var visible: Array[int] = []
	visible.resize(34)
	visible.fill(0)
	for ind in _last_st["dora_indicators"]:
		var it := int(ind) >> 2
		if it >= 0 and it < 34:
			visible[it] += 1
	for s in range(pcount):
		for d in _last_st["discards"][s]:
			if not bool(d.get("called", false)):
				var dt := int(d["tile_id"]) >> 2
				if dt >= 0 and dt < 34:
					visible[dt] += 1
		for m in _last_st["melds"][s]:
			for mt in m.get("tiles", []):
				var mtt := int(mt) >> 2
				if mtt >= 0 and mtt < 34:
					visible[mtt] += 1
		for kt in _last_st["kitas"][s]:
			var ktt := int(kt) >> 2
			if ktt >= 0 and ktt < 34:
				visible[ktt] += 1
	for htid in raw_h:
		var htt := int(htid) >> 2
		if htt >= 0 and htt < 34:
			visible[htt] += 1

	# Furiten check against POV seat's own discard pile
	var is_furiten := false
	for d in _last_st["discards"][pov_seat]:
		if (int(d["tile_id"]) >> 2) in waits:
			is_furiten = true
			break

	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 8)
	flow.add_theme_constant_override("v_separation", 3)
	_wait_bar.add_child(flow)

	if preview_tid >= 0:
		var pre_hb := HBoxContainer.new()
		pre_hb.add_theme_constant_override("separation", 3)
		pre_hb.add_child(_tile_icon(preview_tid, aka, Vector2(15, 21)))
		var arr_l := Label.new()
		arr_l.text = "→"
		NeonStyle.apply_label(arr_l, 12, NeonStyle.NEON_AMBER)
		pre_hb.add_child(arr_l)
		flow.add_child(pre_hb)

	var title_l := Label.new()
	title_l.text = I18n.t("wait_hint") + ":"
	NeonStyle.apply_label(title_l, 12, NeonStyle.NEON_CYAN)
	flow.add_child(title_l)

	var dealer := int(_last_st["dealer"])
	var seat_w := (pov_seat - dealer + pcount) % pcount
	var riichi_flag := bool(_last_st["is_riichi"][pov_seat])
	var local_kitas: Array = _last_st["kitas"][pov_seat]
	var kuitan_flag := bool(_last_st.get("kuitan", true))

	for wt in waits:
		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation", 2)
		var icon := TextureRect.new()
		icon.texture = TileAtlas.get_hand_tex_by_code(MahjongTile.type_code(wt))
		icon.custom_minimum_size = Vector2(17, 24)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		item.add_child(icon)

		var test_tid: int = int(wt) * 4 + 1
		var test_h: Array[int] = h_ids.duplicate()
		test_h.append(test_tid)
		var ron_eval := HandEval.evaluate(test_h, melds_s, test_tid, {
			"is_tsumo": false,
			"seat_wind": seat_w,
			"round_wind": int(_last_st["round_wind"]),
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
			"kuitan_allowed": kuitan_flag,
			"aka_dora_enabled": aka,
			"is_sanma": (pcount == 3),
			"kita_tiles": local_kitas,
		})
		var has_ron_yaku := bool(ron_eval.get("valid", false))
		var rem := maxi(0, 4 - visible[wt])
		var left_txt := I18n.t("wait_left", {"n": rem})

		var cnt_l := Label.new()
		if not has_ron_yaku:
			icon.modulate = Color(0.74, 0.70, 0.76, 1.0)
			cnt_l.text = "%s[%s]" % [left_txt, I18n.t("no_yaku_warn")]
			NeonStyle.apply_label(cnt_l, 11, NeonStyle.NEON_CRIMSON)
		else:
			cnt_l.text = left_txt
			NeonStyle.apply_label(cnt_l, 11, NeonStyle.NEON_AMBER if rem > 0 else NeonStyle.TEXT_DIM)
		item.add_child(cnt_l)
		flow.add_child(item)

	if is_furiten:
		var flbl := Label.new()
		flbl.text = "[%s]" % I18n.t("furiten_warn")
		NeonStyle.apply_label(flbl, 12, NeonStyle.NEON_CRIMSON)
		flow.add_child(flbl)

	_wait_bar.visible = true

func _build_settlement_card(st: Dictionary) -> Control:
	var rr: Dictionary = st["round_result"]
	var rtype := str(rr.get("type", ""))
	var aka := bool(st["aka"])
	var pcount := int(st["player_count"])
	var dealer := int(st["dealer"])
	var is_win := (rtype == "tsumo" or rtype == "ron")

	var card := PanelContainer.new()
	card.add_theme_stylebox_override(
		"panel",
		NeonStyle.panel(NeonStyle.NEON_AMBER if is_win else NeonStyle.NEON_CYAN, Color("#0d1a26", 0.96), 2, 6)
	)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 5)
	card.add_child(vb)

	# Header: outcome title + loser (if ron) + Ura-Dora (if any winner declared Riichi)
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	vb.add_child(hdr)

	var title_l := Label.new()
	if rtype == "tsumo":
		title_l.text = I18n.t("res_tsumo")
	elif rtype == "ron":
		var loser := int(rr.get("loser_seat", -1))
		if loser >= 0:
			title_l.text = "%s  ·  %s" % [I18n.t("res_ron"), I18n.t("replay_from_loser", {"name": _seat_name(loser)})]
		else:
			title_l.text = I18n.t("res_ron")
	else:
		title_l.text = I18n.t(str(rr.get("draw_reason_key", "res_draw")))
	NeonStyle.apply_label(title_l, 14, NeonStyle.NEON_AMBER if is_win else NeonStyle.NEON_CYAN)
	hdr.add_child(title_l)

	var any_riichi_winner := false
	for w in rr.get("winners", []):
		if bool(w.get("is_riichi", false)):
			any_riichi_winner = true
			break
	var ura_inds: Array = rr.get("ura_dora_indicators", [])
	if any_riichi_winner and not ura_inds.is_empty():
		var sp := Control.new()
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hdr.add_child(sp)
		var ul := Label.new()
		ul.text = I18n.t("ura_dora_label") + ":"
		NeonStyle.apply_label(ul, 12, NeonStyle.NEON_MAGENTA)
		hdr.add_child(ul)
		for uind in ura_inds:
			hdr.add_child(_tile_icon(int(uind), aka, Vector2(16, 22)))

	if is_win:
		for w in rr.get("winners", []):
			var wseat := int(w.get("seat", 0))
			var wind := (wseat - dealer + pcount) % pcount
			var ev: Dictionary = w.get("eval", {})
			var han := int(ev.get("han", 0))
			var fu := int(ev.get("fu", 0))
			var lim_key := str(ev.get("limit_key", ""))
			var ymult := int(ev.get("yakuman_mult", 0))
			var pts := int(ev.get("total_win_points", ev.get("ron_points", 0)))

			var wbox := VBoxContainer.new()
			wbox.add_theme_constant_override("separation", 3)
			vb.add_child(wbox)

			var whdr := HBoxContainer.new()
			whdr.add_theme_constant_override("separation", 8)
			wbox.add_child(whdr)

			var wn := Label.new()
			wn.text = "[%s] %s" % [I18n.t("wind_%d" % wind), _seat_name(wseat)]
			NeonStyle.apply_label(wn, 13, Color.WHITE)
			whdr.add_child(wn)

			var score_txt := ""
			if ymult > 0 and lim_key != "":
				score_txt = "%s  (%d)" % [I18n.t(lim_key), pts]
			elif lim_key != "":
				score_txt = "%s · %s  (%d)" % [I18n.t(lim_key), I18n.t("han_fu_fmt", {"han": han, "fu": fu}), pts]
			else:
				score_txt = "%s  (%d)" % [I18n.t("han_fu_fmt", {"han": han, "fu": fu}), pts]
			var ws := Label.new()
			ws.text = score_txt
			NeonStyle.apply_label(ws, 13, NeonStyle.NEON_AMBER)
			whdr.add_child(ws)

			# Winning hand + melds + kitas + highlighted win_tile
			var hrow := HBoxContainer.new()
			hrow.add_theme_constant_override("separation", 1)
			wbox.add_child(hrow)

			var win_tid := int(w.get("win_tile", -1))
			var sorted_h: Array[int] = []
			for tid in w.get("hand", []):
				sorted_h.append(int(tid))
			MahjongTile.sort_ids(sorted_h)
			var skipped_win := false
			for tid in sorted_h:
				if tid == win_tid and not skipped_win:
					skipped_win = true
					continue
				hrow.add_child(_tile_icon(tid, aka, Vector2(18, 25)))
			if win_tid >= 0:
				var wg := Control.new(); wg.custom_minimum_size = Vector2(5, 1); hrow.add_child(wg)
				var wholder := Control.new()
				wholder.custom_minimum_size = Vector2(20, 27)
				var wbg := ColorRect.new()
				wbg.color = NeonStyle.NEON_AMBER
				wbg.size = Vector2(20, 27)
				wholder.add_child(wbg)
				var wic := _tile_icon(win_tid, aka, Vector2(18, 25), false, true)
				wic.position = Vector2(1, 1)
				wic.size = Vector2(18, 25)
				wholder.add_child(wic)
				hrow.add_child(wholder)
			for m in w.get("melds", []):
				var mg := Control.new(); mg.custom_minimum_size = Vector2(5, 1); hrow.add_child(mg)
				hrow.add_child(_make_meld_strip(m, wseat, pcount, aka, Vector2(15, 21), false))
			var wkitas: Array = w.get("kitas", [])
			if not wkitas.is_empty():
				var kg := Control.new(); kg.custom_minimum_size = Vector2(5, 1); hrow.add_child(kg)
				var kl := Label.new()
				kl.text = I18n.t("replay_kita_tag", {"n": wkitas.size()})
				NeonStyle.apply_label(kl, 11, NeonStyle.NEON_CYAN)
				hrow.add_child(kl)
				for kt in wkitas:
					hrow.add_child(_tile_icon(int(kt), aka, Vector2(15, 21)))

			# Yaku list
			var yaku_arr: Array = ev.get("yaku", [])
			if not yaku_arr.is_empty():
				var yflow := HFlowContainer.new()
				yflow.add_theme_constant_override("h_separation", 8)
				yflow.add_theme_constant_override("v_separation", 2)
				wbox.add_child(yflow)
				for yk in yaku_arr:
					var yl := Label.new()
					var yname := I18n.t(str(yk.get("key", "")))
					if bool(yk.get("is_yakuman", false)):
						yl.text = yname
						NeonStyle.apply_label(yl, 12, NeonStyle.NEON_AMBER)
					else:
						yl.text = "%s %d" % [yname, int(yk.get("han", 0))]
						NeonStyle.apply_label(yl, 12, NeonStyle.NEON_CYAN)
					yflow.add_child(yl)
	else:
		# Exhaustive or abortive draw: Tenpai revealed hands + waits & Noten summary
		var rev_hands: Array = rr.get("revealed_hands", [])
		for rh in rev_hands:
			var rseat := int(rh.get("seat", 0))
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 4)
			vb.add_child(row)

			var rl := Label.new()
			rl.text = "%s [%s]" % [_seat_name(rseat), I18n.t("tenpai_label")]
			NeonStyle.apply_label(rl, 12, NeonStyle.NEON_AMBER)
			row.add_child(rl)

			for tid in rh.get("hand", []):
				row.add_child(_tile_icon(int(tid), aka, Vector2(15, 21)))
			for m in rh.get("melds", []):
				var mg := Control.new(); mg.custom_minimum_size = Vector2(4, 1); row.add_child(mg)
				row.add_child(_make_meld_strip(m, rseat, pcount, aka, Vector2(13, 19), false))
			var rwaits: Array = rh.get("waits", [])
			if not rwaits.is_empty():
				var wg := Control.new(); wg.custom_minimum_size = Vector2(6, 1); row.add_child(wg)
				var wl := Label.new()
				wl.text = I18n.t("wait_hint") + ":"
				NeonStyle.apply_label(wl, 11, NeonStyle.NEON_CYAN)
				row.add_child(wl)
				for wt in rwaits:
					var wic := TextureRect.new()
					wic.texture = TileAtlas.get_hand_tex_by_code(MahjongTile.type_code(int(wt)))
					wic.custom_minimum_size = Vector2(14, 20)
					wic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
					wic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
					wic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
					row.add_child(wic)

		var tenpai_arr: Array = rr.get("tenpai", [])
		var noten_names: PackedStringArray = []
		for s in range(mini(pcount, tenpai_arr.size())):
			if not bool(tenpai_arr[s]):
				noten_names.append(_seat_name(s))
		if not noten_names.is_empty():
			var nl := Label.new()
			nl.text = "%s: %s" % [I18n.t("replay_noten"), ", ".join(noten_names)]
			NeonStyle.apply_label(nl, 11, NeonStyle.TEXT_DIM)
			vb.add_child(nl)

	# Score deltas row
	var deltas: Array = rr.get("deltas", [])
	if not deltas.is_empty():
		var dflow := HFlowContainer.new()
		dflow.add_theme_constant_override("h_separation", 12)
		dflow.add_theme_constant_override("v_separation", 2)
		vb.add_child(dflow)
		for s in range(mini(pcount, deltas.size())):
			var dv := int(deltas[s])
			var dstr := "+%d" % dv if dv > 0 else ("%d" % dv if dv < 0 else "±0")
			var dcol := Color("#4ade80") if dv > 0 else (NeonStyle.NEON_CRIMSON if dv < 0 else NeonStyle.TEXT_DIM)
			var dl := Label.new()
			dl.text = "%s %s (%d)" % [_seat_name(s), dstr, int(st["scores"][s])]
			NeonStyle.apply_label(dl, 12, dcol)
			dflow.add_child(dl)

	return card

func _render_board() -> void:
	_update_playback_labels()
	if _arena == null:
		return
	for c in _arena.get_children():
		c.queue_free()

	_hl_tile_nodes.clear()
	_hovered_tile_type = -1

	var st := _reconstruct_state(_cur_round_idx, _cur_step_idx)
	_last_st = st
	var pcount: int = int(st["player_count"])
	var aka: bool = bool(st["aka"])

	var analysis: Dictionary = {}
	if _ai_enabled:
		analysis = _analyzer.analyze_step(_cur_step_idx, _analysis_seat, true)
		_render_ai_analysis(analysis)

	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_arena.add_child(scroll)

	var main_vb := VBoxContainer.new()
	main_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_vb.add_theme_constant_override("separation", 4)
	scroll.add_child(main_vb)

	# Top info & Dora strip + last event callout
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	main_vb.add_child(bar)

	var round_title := I18n.t("round_fmt", {"wind": I18n.t("wind_%d" % int(st["round_wind"])), "num": int(st["round_index"]) + 1})
	var honba_str := I18n.t("honba_fmt", {"n": int(st["honba"])})
	var info_l := Label.new()
	info_l.text = "%s %s  ·  %s  ·  %s %d" % [
		round_title,
		honba_str,
		I18n.t("wall_left", {"n": int(st["wall_remaining"])}),
		I18n.t("act_riichi"),
		int(st["riichi_sticks"]),
	]
	NeonStyle.apply_label(info_l, 12, NeonStyle.NEON_AMBER)
	bar.add_child(info_l)

	var dora_l := Label.new()
	dora_l.text = I18n.t("dora_label") + ":"
	NeonStyle.apply_label(dora_l, 12, NeonStyle.NEON_CYAN)
	bar.add_child(dora_l)
	for ind in st["dora_indicators"]:
		var dic := _tile_icon(int(ind), aka, Vector2(18, 25))
		_register_hl_tile(dic, int(ind))
		bar.add_child(dic)

	var ev_l := Label.new()
	ev_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ev_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ev_l.text = str(st["last_ev_text"])
	NeonStyle.apply_label(ev_l, 12, Color.WHITE)
	bar.add_child(ev_l)

	# Middle Grid: Seat 2 Top, Left(3)/Right(1), Seat 0 Bottom
	if pcount == 4:
		var s2 := _build_seat_strip(st, 2, true, analysis)
		main_vb.add_child(s2)

	var mid_hb := HBoxContainer.new()
	mid_hb.add_theme_constant_override("separation", 6)
	mid_hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_vb.add_child(mid_hb)

	var left_s := pcount - 1 # seat 3 in 4P, seat 2 in 3P
	var s_left := _build_seat_strip(st, left_s, true, analysis)
	s_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid_hb.add_child(s_left)

	var s_right := _build_seat_strip(st, 1, true, analysis)
	s_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid_hb.add_child(s_right)

	var s0 := _build_seat_strip(st, 0, false, analysis)
	main_vb.add_child(s0)

	# Compact Tenpai wait / furiten / no-yaku bar (live + discard-hover preview)
	_wait_bar = PanelContainer.new()
	_wait_bar.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_CYAN, Color("#0a1924", 0.94), 1, 5))
	_wait_bar.visible = false
	main_vb.add_child(_wait_bar)
	_refresh_wait_bar(-1)

	# Round-end settlement detail card (Yaku, Han/Fu, Ura-Dora, Tenpai reveal, Deltas)
	if not st["round_result"].is_empty():
		main_vb.add_child(_build_settlement_card(st))
