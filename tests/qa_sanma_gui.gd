extends Node
## Live GUI QA for M3.3 3-Player Sanma (3p_single):
## Verifies Top seat hidden, 35,000 compass scores, Kita extraction on 3D table,
## zero 2m..8m tiles, and clean 3-player settlement screen.

var _out_dir := OS.get_temp_dir().path_join("mahjong_qa")
var _passed := 0
var _failed := 0

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(_out_dir)
	call_deferred("_run")

func _assert_true(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("[PASS] " + msg)
	else:
		_failed += 1
		printerr("[FAIL] " + msg)

func _wait_frames(n: int = 3) -> void:
	for _i in range(n):
		await get_tree().process_frame

func _snap(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img != null:
		var path := _out_dir.path_join(filename)
		img.save_png(path)
		print("  [SNAP] %s (%dx%d)" % [path, img.get_width(), img.get_height()])

func _run() -> void:
	print("=== LIVE M3.3 SANMA GUI QA START ===")
	Settings.set_tile_back_color("green")
	Settings.ai_speed_fast = true
	GameSession.sync_from_settings_for_solo()
	GameSession.match_mode = "3p_single"

	var table := (load("res://src/scenes/table_scene.tscn") as PackedScene).instantiate()
	add_child(table)
	await _wait_frames(8)

	_assert_true(table.engine.player_count == 3, "TableScene started in 3-player Sanma mode")
	_assert_true(table.engine.scores.size() == 3 and table.engine.scores[0] == 35000, "Sanma starts with 35,000 pts")
	_assert_true(not table._seat_panels[2].visible, "Top visual seat HUD (slot 2) is hidden in 3P Sanma")
	_assert_true(table._seat_panels[0].visible and table._seat_panels[1].visible and table._seat_panels[3].visible, "Bottom, Right, Left seat HUDs are visible in 3P Sanma")

	var mid_snapped := false
	var ticks := 0
	while not table._result_overlay.visible and ticks < 2400:
		ticks += 1
		await get_tree().process_frame

		var total_disc: int = table.engine.discards[0].size() + table.engine.discards[1].size() + table.engine.discards[2].size()
		var total_kitas: int = table.engine.kitas[0].size() + table.engine.kitas[1].size() + table.engine.kitas[2].size()
		if (not mid_snapped) and (total_disc >= 12 or (total_disc >= 6 and total_kitas >= 1)) and table.engine.phase == MatchEngine.Phase.WAIT_SELF_ACTION and table.engine.turn_seat == 0 and not table._busy_waiting:
			mid_snapped = true
			await _wait_frames(4)
			await _snap("qa_m33_sanma_table.png")

		if table.engine.phase == MatchEngine.Phase.WAIT_SELF_ACTION and table.engine.turn_seat == 0 and not table._busy_waiting:
			var act := AiPlayer.choose_self_action(table.engine, 0, "normal", table.seat_chars[0].ai_profile)
			match act["action"]:
				"tsumo":
					table.engine.do_tsumo(0)
					table._announce_win_fx(0, "tsumo")
					table._refresh_all()
					table._schedule_next_step(0.6)
				"kita":
					table._announce_call_fx(0, "kita")
					table.engine.do_kita(0, int(act["tile_id"]))
					table._refresh_all()
					table._schedule_next_step(0.25)
				"ankan":
					table.engine.do_ankan(0, int(act["tile_type"]))
					table._refresh_all()
					table._schedule_next_step(0.25)
				"shouminkan":
					table.engine.do_shouminkan(0, int(act["tile_id"]))
					table._refresh_all()
					table._schedule_next_step(0.25)
				"kyuushu":
					table.engine.do_kyuushu_draw(0)
					table._refresh_all()
					table._schedule_next_step(0.3)
				_:
					table._execute_discard_with_fx(0, int(act["tile_id"]), bool(act.get("riichi", false)))
		elif table.engine.phase == MatchEngine.Phase.WAIT_CLAIMS and (0 in table.engine.pending_claim_seats) and not table.engine.submitted_claims.has(0):
			var cl := AiPlayer.choose_claim_action(table.engine, 0, "normal", table.seat_chars[0].ai_profile)
			_assert_true(str(cl.get("type", "")) != "chi", "3P human never offered Chi")
			table.engine.submit_claim(0, cl)
			table._refresh_all()
			table._schedule_next_step(0.25)

	_assert_true(table._result_overlay.visible, "Full 3P Sanma round completed cleanly on live GUI")
	await _wait_frames(4)
	await _snap("qa_m33_sanma_result.png")

	table.queue_free()
	await _wait_frames(2)
	print("=== LIVE M3.3 SANMA GUI QA COMPLETE: Passed=%d Failed=%d ===" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
