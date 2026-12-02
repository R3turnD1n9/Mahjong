class_name ReplayModal
extends ColorRect
## Interactive Match Replay List & Step-by-Step Table Viewer Modal.
## Reconstructs open 4-player hands, melds, kitas, rivers, Dora indicators, scores, and outcomes
## from StatsManager JSON replays saved by MatchEngine.

var _panel: PanelContainer
var _root_vb: VBoxContainer

var _replays_meta: Array[Dictionary] = []
var _current_data: Dictionary = {}
var _rounds: Array[Dictionary] = []
var _cur_round_idx: int = 0
var _cur_step_idx: int = 0
var _playing: bool = false
var _play_speed: float = 1.0
var _play_accum: float = 0.0

var _step_lbl: Label
var _play_btn: Button
var _speed_btn: Button
var _arena: PanelContainer

func _ready() -> void:
	color = Color(0.03, 0.05, 0.10, 0.86)
	size = Vector2(960, 540)
	visible = false
	_build_shell()

func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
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
	if not visible or not _playing or _rounds.is_empty():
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
	_rounds.clear()
	_current_data.clear()
	_replays_meta = StatsManager.list_replays()
	visible = true
	_show_list_view()

func close_modal() -> void:
	_playing = false
	visible = false

func _clear_root() -> void:
	for c in _root_vb.get_children():
		c.queue_free()

func _show_list_view() -> void:
	theme = I18n.get_theme()
	_clear_root()

	var hdr := HBoxContainer.new()
	_root_vb.add_child(hdr)
	var title := Label.new()
	title.text = I18n.t("replay_title")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	NeonStyle.apply_label(title, 24, NeonStyle.NEON_CYAN)
	hdr.add_child(title)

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
		row.add_child(info_vb)

		var top_l := Label.new()
		top_l.text = "%s  ·  %s  (%d局 / %d步)" % [dt, I18n.t(mode_k), int(entry.get("round_count", 1)), int(entry.get("event_count", 0))] if I18n.current_locale.begins_with("zh") else ("%s  ·  %s  (%d rounds / %d steps)" % [dt, I18n.t(mode_k), int(entry.get("round_count", 1)), int(entry.get("event_count", 0))])
		NeonStyle.apply_label(top_l, 12, NeonStyle.NEON_AMBER)
		info_vb.add_child(top_l)

		var sub_l := Label.new()
		sub_l.text = c_str
		NeonStyle.apply_label(sub_l, 12, NeonStyle.TEXT_MAIN)
		info_vb.add_child(sub_l)

		var open_b := NeonStyle.make_button(I18n.t("replay_play"), NeonStyle.NEON_CYAN, Vector2(96, 30), 12)
		var cap_path := str(entry["path"])
		open_b.pressed.connect(func():
			SfxManager.play("hover")
			_open_replay_file(cap_path)
		)
		row.add_child(open_b)
		list_vb.add_child(card)

func _open_replay_file(path: String) -> void:
	var data := StatsManager.load_replay(path)
	if data.is_empty():
		return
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
	_playing = false
	_show_viewer()

func _show_viewer() -> void:
	theme = I18n.get_theme()
	_clear_root()

	# Top bar: Back to list + Round selector tabs + Close
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	_root_vb.add_child(top)

	var back_b := NeonStyle.make_button(I18n.t("replay_back_list"), NeonStyle.NEON_AMBER, Vector2(104, 26), 12)
	back_b.pressed.connect(func():
		SfxManager.play("hover")
		_playing = false
		_show_list_view()
	)
	top.add_child(back_b)

	var r_tabs := HBoxContainer.new()
	r_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r_tabs.add_theme_constant_override("separation", 4)
	top.add_child(r_tabs)
	for i in range(mini(_rounds.size(), 10)):
		var rs: Dictionary = _rounds[i]["start"]
		var rtxt := I18n.t("round_fmt", {"wind": I18n.t("wind_%d" % int(rs.get("round_wind", 0))), "num": int(rs.get("round_index", 0)) + 1})
		var rb := NeonStyle.make_button(rtxt, NeonStyle.NEON_CYAN if i == _cur_round_idx else Color("#3a4966"), Vector2(58, 26), 12)
		var cap_i := i
		rb.pressed.connect(func():
			SfxManager.play("hover")
			_playing = false
			_cur_round_idx = cap_i
			_cur_step_idx = 0
			_show_viewer()
		)
		r_tabs.add_child(rb)

	_speed_btn = NeonStyle.make_button("%dx" % int(_play_speed), NeonStyle.NEON_AMBER, Vector2(44, 26), 12)
	_speed_btn.pressed.connect(func():
		SfxManager.play("hover")
		_play_speed = 2.0 if _play_speed == 1.0 else (4.0 if _play_speed == 2.0 else 1.0)
		_speed_btn.text = "%dx" % int(_play_speed)
	)
	top.add_child(_speed_btn)

	var close_b := NeonStyle.make_button(I18n.t("menu_close"), NeonStyle.NEON_CRIMSON, Vector2(72, 26), 12)
	close_b.pressed.connect(func():
		SfxManager.play("hover")
		close_modal()
	)
	top.add_child(close_b)

	# Arena Panel with ScrollContainer safety for long 18+ discard rivers
	_arena = PanelContainer.new()
	_arena.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_arena.add_theme_stylebox_override("panel", NeonStyle.panel(Color("#2a4d42"), Color("#0f2e24", 0.98), 2, 6))
	_root_vb.add_child(_arena)

	# Bottom Playback Controls
	var ctrl := HBoxContainer.new()
	ctrl.alignment = BoxContainer.ALIGNMENT_CENTER
	ctrl.add_theme_constant_override("separation", 8)
	_root_vb.add_child(ctrl)

	var start_b := NeonStyle.make_button(I18n.t("replay_start"), NeonStyle.NEON_CYAN, Vector2(88, 28), 12)
	start_b.pressed.connect(func():
		_playing = false
		_cur_step_idx = 0
		_render_board()
	)
	ctrl.add_child(start_b)

	var prev_b := NeonStyle.make_button(I18n.t("replay_prev"), NeonStyle.NEON_CYAN, Vector2(96, 28), 12)
	prev_b.pressed.connect(func(): _step_delta(-1))
	ctrl.add_child(prev_b)

	_play_btn = NeonStyle.make_button(I18n.t("replay_play"), NeonStyle.NEON_GREEN, Vector2(104, 28), 12)
	_play_btn.pressed.connect(_toggle_play)
	ctrl.add_child(_play_btn)

	var next_b := NeonStyle.make_button(I18n.t("replay_next"), NeonStyle.NEON_CYAN, Vector2(96, 28), 12)
	next_b.pressed.connect(func(): _step_delta(1))
	ctrl.add_child(next_b)

	var end_b := NeonStyle.make_button(I18n.t("replay_end"), NeonStyle.NEON_AMBER, Vector2(88, 28), 12)
	end_b.pressed.connect(func():
		_playing = false
		_cur_step_idx = _rounds[_cur_round_idx]["steps"].size()
		_render_board()
	)
	ctrl.add_child(end_b)

	_step_lbl = Label.new()
	_step_lbl.custom_minimum_size = Vector2(120, 0)
	_step_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	NeonStyle.apply_label(_step_lbl, 12, Color.WHITE)
	ctrl.add_child(_step_lbl)

	_render_board()

func _toggle_play() -> void:
	if _rounds.is_empty():
		return
	var max_s: int = _rounds[_cur_round_idx]["steps"].size()
	if not _playing and _cur_step_idx >= max_s:
		_cur_step_idx = 0
	_playing = not _playing
	_play_accum = 0.0
	_update_playback_labels()

func _step_delta(delta: int) -> void:
	_playing = false
	var max_s: int = _rounds[_cur_round_idx]["steps"].size()
	_cur_step_idx = clampi(_cur_step_idx + delta, 0, max_s)
	_render_board()

func _update_playback_labels() -> void:
	if _play_btn != null:
		_play_btn.text = I18n.t("replay_pause") if _playing else I18n.t("replay_play")
	if _step_lbl != null and not _rounds.is_empty():
		_step_lbl.text = I18n.t("replay_step_fmt", {"cur": _cur_step_idx, "total": _rounds[_cur_round_idx]["steps"].size()})

func _reconstruct_state(round_idx: int, step_idx: int) -> Dictionary:
	var r: Dictionary = _rounds[round_idx]
	var rs: Dictionary = r["start"]
	var pcount: int = int(rs.get("player_count", 4))
	var aka: bool = bool(rs.get("aka_dora_enabled", true))
	var scores: Array = rs.get("scores", [25000, 25000, 25000, 25000]).duplicate()
	var hands: Array = []
	var raw_hands: Array = rs.get("hands", [])
	for s in range(pcount):
		var sh: Array = raw_hands[s].duplicate() if s < raw_hands.size() else []
		hands.append(sh)
	var melds: Array = [[], [], [], []]
	var discards: Array = [[], [], [], []]
	var kitas: Array = [[], [], [], []]
	var is_riichi: Array[bool] = [false, false, false, false]
	var dora_inds: Array = rs.get("dora_indicators", []).duplicate()
	var wall_rem: int = int(rs.get("wall_remaining", 70))
	var rsticks: int = int(rs.get("riichi_sticks", 0))
	var drawn_seat := -1
	var drawn_tile := -1
	var last_ev_text := ""
	var round_res: Dictionary = {}

	var steps: Array = r["steps"]
	var n := mini(step_idx, steps.size())
	for idx in range(n):
		var ev: Dictionary = steps[idx]
		var etype := str(ev.get("event", ""))
		# Support legacy replays where exhaustive draw was logged as "draw" with "tenpai" key
		if etype == "draw" and ev.has("tenpai"):
			etype = "round_draw"
		match etype:
			"draw":
				var s := int(ev.get("seat", 0))
				var tid := int(ev.get("tile", -1))
				if tid >= 0:
					hands[s].append(tid)
				drawn_seat = s
				drawn_tile = tid
				if ev.has("wall_remaining"):
					wall_rem = int(ev["wall_remaining"])
				else:
					wall_rem = maxi(0, wall_rem - 1)
				last_ev_text = "%s %s" % [_seat_name(s), MahjongTile.code_of(tid, aka) if tid >= 0 else ""]
			"discard":
				var s := int(ev.get("seat", 0))
				var tid := int(ev.get("tile", -1))
				hands[s].erase(tid)
				var sorted_ints: Array[int] = []
				for htid in hands[s]:
					sorted_ints.append(int(htid))
				MahjongTile.sort_ids(sorted_ints)
				hands[s] = sorted_ints
				var ri := bool(ev.get("riichi", false))
				discards[s].append({"tile_id": tid, "is_riichi_tile": ri, "called": false})
				if ri:
					is_riichi[s] = true
				if ev.has("scores"):
					scores = ev["scores"].duplicate()
				if ev.has("riichi_sticks"):
					rsticks = int(ev["riichi_sticks"])
				drawn_seat = -1
				drawn_tile = -1
				last_ev_text = "%s -> %s%s" % [_seat_name(s), MahjongTile.code_of(tid, aka), " [立直]" if ri else ""]
			"chi", "pon", "daiminkan":
				var s := int(ev.get("seat", 0))
				var fs := int(ev.get("from", 0))
				var ctid := int(ev.get("called_tile", -1))
				var mtiles: Array = ev.get("tiles", []).duplicate()
				for t in mtiles:
					if int(t) != ctid:
						hands[s].erase(int(t))
				if not discards[fs].is_empty():
					discards[fs][-1]["called"] = true
				melds[s].append({"type": etype, "tiles": mtiles})
				drawn_seat = -1
				drawn_tile = -1
				last_ev_text = "%s [%s]" % [_seat_name(s), I18n.t("act_" + ("kan" if etype == "daiminkan" else etype))]
			"kan":
				var s := int(ev.get("seat", 0))
				var kkind := str(ev.get("kan_kind", ""))
				var ktiles: Array = ev.get("tiles", []).duplicate()
				if ev.has("dora_indicators"):
					dora_inds = ev["dora_indicators"].duplicate()
				if kkind == "ankan":
					for t in ktiles:
						hands[s].erase(int(t))
					melds[s].append({"type": "ankan", "tiles": ktiles})
				elif kkind == "shouminkan" and not ktiles.is_empty():
					var kt := int(ktiles[-1])
					hands[s].erase(kt)
					for m in melds[s]:
						if m["type"] == "pon" and MahjongTile.type_of(int(m["tiles"][0])) == (kt >> 2):
							m["type"] = "shouminkan"
							m["tiles"].append(kt)
							break
				last_ev_text = "%s [%s]" % [_seat_name(s), I18n.t("act_kan")]
			"kita":
				var s := int(ev.get("seat", 0))
				var tid := int(ev.get("tile", -1))
				hands[s].erase(tid)
				kitas[s].append(tid)
				last_ev_text = "%s [%s]" % [_seat_name(s), I18n.t("act_kita")]
			"tsumo", "ron", "round_draw", "abort":
				if ev.has("scores"):
					scores = ev["scores"].duplicate()
				round_res = ev.get("result", {})
				if etype == "tsumo":
					last_ev_text = "%s · %s" % [_seat_name(int(ev.get("seat", 0))), I18n.t("res_tsumo")]
				elif etype == "ron":
					last_ev_text = I18n.t("res_ron")
				elif etype == "round_draw":
					last_ev_text = I18n.t("res_draw")
				else:
					last_ev_text = I18n.t(str(ev.get("reason", "res_draw")))
	return {
		"player_count": pcount,
		"aka": aka,
		"round_wind": int(rs.get("round_wind", 0)),
		"round_index": int(rs.get("round_index", 0)),
		"dealer": int(rs.get("dealer", 0)),
		"honba": int(rs.get("honba", 0)),
		"riichi_sticks": rsticks,
		"wall_remaining": wall_rem,
		"dora_indicators": dora_inds,
		"scores": scores,
		"hands": hands,
		"melds": melds,
		"discards": discards,
		"kitas": kitas,
		"is_riichi": is_riichi,
		"drawn_seat": drawn_seat,
		"drawn_tile": drawn_tile,
		"last_ev_text": last_ev_text,
		"round_result": round_res,
	}

func _seat_name(seat: int) -> String:
	var chars: Array = _current_data.get("chars", [])
	if seat >= 0 and seat < chars.size() and typeof(chars[seat]) == TYPE_DICTIONARY:
		var names_d: Dictionary = chars[seat].get("names", {})
		return str(names_d.get(I18n.current_locale, names_d.get("zh_CN", "P%d" % (seat + 1))))
	return "%s%d" % [I18n.t("ai_tag"), seat + 1]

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

func _build_seat_strip(st: Dictionary, seat: int, compact: bool) -> Control:
	var aka: bool = bool(st["aka"])
	var dealer: int = int(st["dealer"])
	var pcount: int = int(st["player_count"])
	var wind := (seat - dealer + pcount) % pcount
	var tsz := Vector2(15, 21) if compact else Vector2(22, 30)

	var card := PanelContainer.new()
	var is_turn := (int(st["drawn_seat"]) == seat)
	card.add_theme_stylebox_override(
		"panel",
		NeonStyle.panel(NeonStyle.NEON_AMBER if is_turn else Color("#27463c"), Color("#0a1a16", 0.92), 1, 5)
	)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 3)
	card.add_child(vb)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 6)
	vb.add_child(hdr)
	var nl := Label.new()
	nl.text = "[%s] %s" % [I18n.t("wind_%d" % wind), _seat_name(seat)]
	NeonStyle.apply_label(nl, 12, NeonStyle.NEON_AMBER if is_turn else NeonStyle.TEXT_MAIN)
	hdr.add_child(nl)
	var sc_l := Label.new()
	sc_l.text = str(int(st["scores"][seat]))
	NeonStyle.apply_label(sc_l, 12, NeonStyle.NEON_CYAN)
	hdr.add_child(sc_l)
	if bool(st["is_riichi"][seat]):
		var rl := Label.new()
		rl.text = I18n.t("act_riichi")
		NeonStyle.apply_label(rl, 12, NeonStyle.NEON_CRIMSON)
		hdr.add_child(rl)

	var hand_flow := HBoxContainer.new()
	hand_flow.add_theme_constant_override("separation", 1)
	vb.add_child(hand_flow)
	var h: Array = st["hands"][seat]
	var dt := int(st["drawn_tile"]) if int(st["drawn_seat"]) == seat else -1
	var skipped_drawn := false
	for tid in h:
		if int(tid) == dt and not skipped_drawn:
			skipped_drawn = true
			continue
		hand_flow.add_child(_tile_icon(int(tid), aka, tsz))
	if skipped_drawn:
		var g := Control.new(); g.custom_minimum_size = Vector2(4, 1); hand_flow.add_child(g)
		hand_flow.add_child(_tile_icon(dt, aka, tsz, false, true))
	for m in st["melds"][seat]:
		var mg := Control.new(); mg.custom_minimum_size = Vector2(5, 1); hand_flow.add_child(mg)
		for mt in m.get("tiles", []):
			hand_flow.add_child(_tile_icon(int(mt), aka, Vector2(14, 20)))
	for kt in st["kitas"][seat]:
		var kg := Control.new(); kg.custom_minimum_size = Vector2(4, 1); hand_flow.add_child(kg)
		hand_flow.add_child(_tile_icon(int(kt), aka, Vector2(14, 20)))

	# River strip (compact wrap of up to 18 tiles across rows)
	var riv_vb := VBoxContainer.new()
	riv_vb.add_theme_constant_override("separation", 1)
	vb.add_child(riv_vb)
	var riv: Array = st["discards"][seat]
	var cur_row: HBoxContainer = null
	for i in range(riv.size()):
		if i % 6 == 0:
			cur_row = HBoxContainer.new()
			cur_row.add_theme_constant_override("separation", 1)
			riv_vb.add_child(cur_row)
		var d: Dictionary = riv[i]
		cur_row.add_child(_tile_icon(int(d["tile_id"]), aka, Vector2(15, 21), bool(d.get("called", false)), bool(d.get("is_riichi_tile", false))))

	return card

func _render_board() -> void:
	_update_playback_labels()
	if _arena == null:
		return
	for c in _arena.get_children():
		c.queue_free()

	var st := _reconstruct_state(_cur_round_idx, _cur_step_idx)
	var pcount: int = int(st["player_count"])
	var aka: bool = bool(st["aka"])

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
	var info_l := Label.new()
	info_l.text = "%s  ·  %s  ·  %s %d" % [round_title, I18n.t("wall_left", {"n": int(st["wall_remaining"])}), I18n.t("act_riichi"), int(st["riichi_sticks"])]
	NeonStyle.apply_label(info_l, 12, NeonStyle.NEON_AMBER)
	bar.add_child(info_l)

	var dora_l := Label.new()
	dora_l.text = I18n.t("dora_label") + ":"
	NeonStyle.apply_label(dora_l, 12, NeonStyle.NEON_CYAN)
	bar.add_child(dora_l)
	for ind in st["dora_indicators"]:
		bar.add_child(_tile_icon(int(ind), aka, Vector2(18, 25)))

	var ev_l := Label.new()
	ev_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ev_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ev_l.text = str(st["last_ev_text"])
	NeonStyle.apply_label(ev_l, 12, Color.WHITE)
	bar.add_child(ev_l)

	# Middle Grid: Seat 2 Top, Left(3)/Right(1), Seat 0 Bottom
	if pcount == 4:
		var s2 := _build_seat_strip(st, 2, true)
		main_vb.add_child(s2)

	var mid_hb := HBoxContainer.new()
	mid_hb.add_theme_constant_override("separation", 6)
	mid_hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_vb.add_child(mid_hb)

	var left_s := pcount - 1 # seat 3 in 4P, seat 2 in 3P
	var s_left := _build_seat_strip(st, left_s, true)
	s_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid_hb.add_child(s_left)

	var s_right := _build_seat_strip(st, 1, true)
	s_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid_hb.add_child(s_right)

	var s0 := _build_seat_strip(st, 0, false)
	main_vb.add_child(s0)
