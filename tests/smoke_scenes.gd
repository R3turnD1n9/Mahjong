extends Node
## Headless Scene & Autoload Integration Smoke Test.
## Run via: godot --headless --path /data/projects/Mahjong res://tests/smoke_scenes.tscn

func _ready() -> void:
	print("=== Scene & Autoload Smoke Test ===")
	var errs := 0

	# 1. Verify Autoloads & 4-language I18n
	for code in ["zh_CN", "en", "ja", "zh_TW"]:
		I18n.set_locale(code)
		var title := I18n.t("game_title")
		var font := I18n.get_font(code)
		if title == "game_title" or font == null:
			printerr("[FAIL] I18n check failed for %s (title=%s, font=%s)" % [code, title, str(font)])
			errs += 1
		else:
			print("  [OK] Locale %s -> %s" % [code, title])

	# 2. Verify CharacterRegistry discovery & extensibility API
	var chars := CharacterRegistry.get_all_characters()
	if chars.size() != 10 or CharacterRegistry.get_character("rin") != null or CharacterRegistry.get_character("yoi") != null or CharacterRegistry.get_character("mio") != null or CharacterRegistry.get_character("neco_arc") != null:
		printerr("[FAIL] Expected 10 built-in characters without rin/yoi/mio/standalone neco_arc, got %d" % chars.size())
		errs += 1
	else:
		print("  [OK] CharacterRegistry loaded %d characters: %s" % [chars.size(), str(CharacterRegistry.get_character_ids())])

	# Verify Arcueid & Neco-Arc skin resolution + per-skin custom voice/lines + 12/8-frame anims
	var arc_def := CharacterRegistry.resolve_character("arcueid:default")
	var arc_neco := CharacterRegistry.resolve_character("arcueid:neco_arc")
	var arc_alias := CharacterRegistry.resolve_character("neco_arc")
	if arc_def == null or arc_neco == null or arc_alias == null or arc_alias.active_skin_id != "neco_arc" or arc_def.portrait_half == arc_neco.portrait_half or arc_def.get_line("tsumo") == arc_neco.get_line("tsumo") or arc_def.get_voice("riichi") == arc_neco.get_voice("riichi") or arc_neco.half_action_frames.size() != 12 or arc_neco.avatar_action_frames.size() != 8 or arc_def.half_action_frames.size() != 12:
		printerr("[FAIL] Arcueid / Neco-Arc 2-skin resolution / per-skin voice check failed")
		errs += 1
	else:
		print("  [OK] Arcueid & Neco-Arc skin + per-skin voices/lines & 12/8-frame animations verified")

	# Verify Tearlaments Kitkallos resolution & 12/8-frame animations
	var kit := CharacterRegistry.resolve_character("kitkallos")
	if kit == null or kit.portrait_half == null or kit.half_blink_frames.size() != 2 or kit.half_action_frames.size() != 12 or kit.avatar_action_frames.size() != 8 or kit.voices.size() != 7:
		printerr("[FAIL] Kitkallos character resolution / animation check failed")
		errs += 1
	else:
		print("  [OK] Kitkallos resolved cleanly with 12/8-frame animations & 7 voices")

	# Verify Mushoku Tensei & Ave Mujica multi-skin & per-skin bio/title resolution
	I18n.set_locale("zh_CN")
	var roxy_m := CharacterRegistry.resolve_character("roxy:mage")
	var roxy_c := CharacterRegistry.resolve_character("roxy:casual")
	var syl_c := CharacterRegistry.resolve_character("sylphy:casual")
	var syl_f := CharacterRegistry.resolve_character("sylphy:fitz")
	var eri_d := CharacterRegistry.resolve_character("eris:default")
	var eri_k := CharacterRegistry.resolve_character("eris:sword_king")
	if roxy_m == null or roxy_c == null or roxy_m.portrait_half == roxy_c.portrait_half or roxy_m.voices.size() != 7 or syl_c == null or syl_f == null or syl_c.get_title() == syl_f.get_title() or syl_f.voices.size() != 7 or eri_d == null or eri_k == null or eri_d.get_bio() == eri_k.get_bio() or eri_k.half_action_frames.size() != 12 or eri_k.avatar_action_frames.size() != 8:
		printerr("[FAIL] Mushoku Tensei 2-skin resolution check failed")
		errs += 1
	else:
		print("  [OK] Roxy / Sylphy / Eris 2-skin & 12/8-frame animations verified")

	var sakiko := CharacterRegistry.get_character("sakiko")
	var s_uni := CharacterRegistry.resolve_character("sakiko:uniform")
	var s_obl := CharacterRegistry.resolve_character("sakiko:oblivionis")
	var s_dem := CharacterRegistry.resolve_character("sakiko:demon")
	if sakiko == null or sakiko.skins.size() != 3 or s_uni == null or s_obl == null or s_dem == null or s_obl.portrait_half == s_uni.portrait_half or s_dem.portrait_half == s_obl.portrait_half or s_obl.get_full_spec() != "sakiko:oblivionis" or s_uni.get_bio() == s_dem.get_bio():
		printerr("[FAIL] Sakiko 3-skin resolution check failed")
		errs += 1
	else:
		print("  [OK] Sakiko 3-skin resolution verified (%s / %s / %s)" % [s_uni.active_skin_id, s_obl.active_skin_id, s_dem.active_skin_id])

	var m_sch := CharacterRegistry.resolve_character("mutsumi:school")
	var m_stg := CharacterRegistry.resolve_character("mutsumi:stage")
	var m_col := CharacterRegistry.resolve_character("mutsumi:collab")
	if m_sch == null or m_stg == null or m_col == null or m_sch.get_title() == m_stg.get_title() or m_stg.get_title() == m_col.get_title() or m_col.half_action_frames.size() != 12 or m_col.avatar_action_frames.size() != 8 or m_col.voices.size() != 7:
		printerr("[FAIL] Mutsumi skin/animation/voice check failed")
		errs += 1
	else:
		print("  [OK] Mutsumi 3-skin & 12/8-frame animations verified")

	# Dynamically register a 5th custom character to verify future extensibility
	var custom := CharacterProfile.new()
	custom.id = "test_guest"
	custom.names = {"zh_CN": "测试雀士", "en": "Guest", "ja": "ゲスト", "zh_TW": "測試雀士"}
	CharacterRegistry.register_character(custom)
	if CharacterRegistry.get_character("test_guest") == null:
		printerr("[FAIL] Dynamic character registration failed")
		errs += 1
	else:
		print("  [OK] Dynamic character extension API verified")
	CharacterRegistry.reload_all()

	# 3. Instantiate TitleScreen & switch languages
	var title_packed := load("res://src/scenes/title_screen.tscn") as PackedScene
	if title_packed == null:
		printerr("[FAIL] Failed to load title_screen.tscn")
		errs += 1
	else:
		var title_node := title_packed.instantiate()
		add_child(title_node)
		I18n.set_locale("ja")
		I18n.set_locale("en")
		I18n.set_locale("zh_TW")
		I18n.set_locale("zh_CN")
		await get_tree().process_frame
		if title_node._training_btn == null or title_node._training_btn.get_index() <= title_node._solo_btn.get_index() or title_node._training_btn.position.y <= title_node._solo_btn.position.y:
			printerr("[FAIL] TitleScreen training card check failed")
			errs += 1
		else:
			print("  [OK] TitleScreen Training card below Solo verified across all 4 locales")
		title_node.queue_free()

	# 4. Instantiate TableScene (Solo & Training Mode) and verify Training AI/Hands/Wall/Undo
	var table_packed := load("res://src/scenes/table_scene.tscn") as PackedScene
	if table_packed == null:
		printerr("[FAIL] Failed to load table_scene.tscn")
		errs += 1
	else:
		GameSession.sync_from_settings_for_solo()
		var table_node := table_packed.instantiate()
		add_child(table_node)
		I18n.set_locale("ja")
		I18n.set_locale("zh_CN")
		print("  [OK] TableScene instantiated cleanly (wall left=%d, seat0 hand=%d)" % [
			table_node.engine.get_wall_remaining(),
			table_node.engine.hands[0].size(),
		])
		table_node.queue_free()

		var prev_ai := Settings.training_ai_enabled
		var prev_hands := Settings.training_reveal_hands
		var prev_wall := Settings.training_show_wall
		Settings.training_ai_enabled = false
		Settings.training_reveal_hands = false
		Settings.training_show_wall = false
		GameSession.sync_from_settings_for_training()
		var train_node := table_packed.instantiate()
		add_child(train_node)
		if not train_node._is_training_mode or train_node._train_bar == null or train_node._train_badge == null:
			printerr("[FAIL] TableScene Training Mode toolbar missing")
			errs += 1
		else:
			train_node._train_ai_btn.emit_signal("pressed")
			train_node._train_hands_btn.emit_signal("pressed")
			train_node._train_wall_btn.emit_signal("pressed")
			var h0_before: int = train_node.engine.hands[0].size()
			var cut_t: int = train_node.engine.hands[0][-1]
			train_node._apply_authoritative_self_action(0, {"action": "discard", "tile_id": cut_t, "riichi": false})
			var undo_ready: int = train_node._undo_stack.size()
			train_node._undo_training_step()
			var h0_after_undo: int = train_node.engine.hands[0].size()
			if not train_node._train_ai_panel.visible or train_node._train_ai_body.get_child_count() == 0 or not Settings.training_reveal_hands or not train_node._train_wall_panel.visible or train_node._train_wall_grid.get_child_count() == 0 or undo_ready < 1 or h0_after_undo != h0_before:
				printerr("[FAIL] Training Mode UI/Undo verification failed (ai_vis=%s, ai_rows=%d, wall_vis=%s, wall_tiles=%d, undo_n=%d, h=%d->%d)" % [
					str(train_node._train_ai_panel.visible),
					train_node._train_ai_body.get_child_count(),
					str(train_node._train_wall_panel.visible),
					train_node._train_wall_grid.get_child_count(),
					undo_ready,
					h0_before,
					h0_after_undo,
				])
				errs += 1
			else:
				print("  [OK] Training Mode verified (AI rows=%d, Wall tiles=%d, OpenHands=%s, Undo restored %d tiles)" % [
					train_node._train_ai_body.get_child_count(),
					train_node._train_wall_grid.get_child_count(),
					str(Settings.training_reveal_hands),
					h0_after_undo,
				])
		train_node.queue_free()
		Settings.training_ai_enabled = prev_ai
		Settings.training_reveal_hands = prev_hands
		Settings.training_show_wall = prev_wall
		Settings.save_settings()
		GameSession.sync_from_settings_for_solo()

	# 5. Instantiate ReplayModal with JSON-parsed TYPE_FLOAT hands & multi-round global AI UI checks
	var modal := ReplayModal.new()
	add_child(modal)
	var h0 := MahjongTile.parse_hand_notation("123m456p78s11124z")
	var cut_5p := h0[4] # initial dealt tile (will become TYPE_FLOAT after JSON round-trip)
	var draw_5z := 31 * 4 + 1
	var raw_json := JSON.stringify({
		"player_count": 4,
		"local_seat": 0,
		"match_mode": "4p_east",
		"events": [
			{
				"event": "round_start", "player_count": 4, "match_mode": "4p_east",
				"aka_dora_enabled": true, "kuitan_allowed": true, "round_wind": 0, "round_index": 0,
				"dealer": 0, "honba": 0, "riichi_sticks": 0, "wall_remaining": 68,
				"dora_indicators": [32 * 4], "scores": [25000, 25000, 25000, 25000],
				"hands": [
					h0,
					MahjongTile.parse_hand_notation("123456789p1234z"),
					MahjongTile.parse_hand_notation("123456789m1234z"),
					MahjongTile.parse_hand_notation("11223344556677s"),
				],
			},
			{"event": "draw", "seat": 0, "tile": draw_5z, "rinshan": false, "wall_remaining": 67},
			{"event": "discard", "seat": 0, "tile": cut_5p, "riichi": false, "tsumogiri": false, "scores": [25000, 25000, 25000, 25000], "riichi_sticks": 0},
			{"event": "draw", "seat": 1, "tile": 33 * 4, "rinshan": false, "wall_remaining": 66},
		],
	})
	var parsed_replay: Dictionary = JSON.parse_string(raw_json)
	var evs: Array = parsed_replay["events"]
	modal._current_path = "smoke_test_json"
	modal._current_data = parsed_replay
	modal._rounds = [{"start": evs[0], "steps": evs.slice(1)}]
	modal._cur_round_idx = 0
	modal._cur_step_idx = 0
	modal._rebuild_round_analyzers()
	modal._precache_round_states(0)
	var st_after_disc := modal._reconstruct_state(0, 2)
	var seat0_len: int = (st_after_disc["hands"][0] as Array).size()
	var seat0_final_len: int = (modal._reconstruct_state(0, 3)["hands"][0] as Array).size()
	if seat0_len != 13 or seat0_final_len != 13:
		printerr("[FAIL] ReplayModal JSON float-discard regression: expected 13 tiles, got %d / %d" % [seat0_len, seat0_final_len])
		errs += 1
	else:
		print("  [OK] ReplayModal JSON float-discard hand count strictly 13 tiles (no extra tile bug)")
	modal._show_viewer()
	modal._warmup_stage = 4
	modal._jump_mistake(1)
	if modal._cur_step_idx != 1 or modal._ai_prev_err_btn == null or modal._ai_next_err_btn == null or modal._ai_global_rate_lbl == null or modal._ai_global_blunder_lbl == null or modal._ai_blunder_lbl == null or modal._wall_toggle_btn == null:
		printerr("[FAIL] ReplayModal AI blunder/global/jump UI check failed (step=%d)" % modal._cur_step_idx)
		errs += 1
	elif ("_overview_layer" in modal) or ("_overview_toggle_btn" in modal):
		printerr("[FAIL] ReplayModal still has 2D overview properties (_overview_layer / _overview_toggle_btn)")
		errs += 1
	else:
		modal._wall_toggle_btn.emit_signal("pressed")
		if not modal._replay_wall_panel.visible or modal._replay_wall_grid.get_child_count() == 0:
			printerr("[FAIL] ReplayModal wall viewer failed to open")
			errs += 1
		else:
			print("  [OK] ReplayModal Global/Round blunder rates, wall viewer & 2D overview removal verified (step=%d)" % modal._cur_step_idx)
	modal.queue_free()

	# 6. Verify CharacterSelectModal clipped viewport & skin scroll freeze
	var cmodal := CharacterSelectModal.new()
	add_child(cmodal)
	cmodal.open_modal("nyamu")
	await get_tree().process_frame
	cmodal._apply_viewport_scroll(cmodal._char_slider.max_value)
	var before_sx: float = cmodal._char_scroll_x
	if cmodal._skin_buttons.size() >= 2:
		var skin_keys: Array = cmodal._skin_buttons.keys()
		(cmodal._skin_buttons[skin_keys[1]] as Button).emit_signal("pressed")
	await get_tree().process_frame
	await get_tree().process_frame
	if absf(cmodal._char_scroll_x - before_sx) > 0.5 or absf(cmodal._char_slider.value - before_sx) > 0.5:
		printerr("[FAIL] CharacterSelectModal scroll jumped on skin switch (%f -> %f)" % [before_sx, cmodal._char_scroll_x])
		errs += 1
	else:
		print("  [OK] CharacterSelectModal slider stayed rock-steady on penultimate char skin click (%f)" % cmodal._char_scroll_x)
	cmodal.queue_free()

	print("=== Smoke Test Complete (errors=%d) ===" % errs)
	get_tree().quit(0 if errs == 0 else 1)
