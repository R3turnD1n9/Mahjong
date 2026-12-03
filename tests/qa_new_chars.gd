extends Node
## GPU Visual & Functional QA for the 4 new crossover characters & skin selector.

var _out_dir := (OS.get_environment("TEMP") if OS.get_name() == "Windows" else "/tmp").path_join("mahjong_qa")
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

func _wait(n: int = 5) -> void:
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
	var prev_char := Settings.player_character_id
	var prev_skins := Settings.player_character_skins.duplicate()
	Settings.set_character_skin("sakiko", "oblivionis")

	var chars := CharacterRegistry.get_all_characters()
	_assert_true(chars.size() == 6, "CharacterRegistry loaded 6 characters (%d)" % chars.size())
	_assert_true(CharacterRegistry.get_character("tsumugi") == null and CharacterRegistry.get_character("momo") == null, "Removed tsumugi and momo cleanly")

	var ts := (load("res://src/scenes/title_screen.tscn") as PackedScene).instantiate()
	add_child(ts)
	await _wait(10)

	# 0. Verify renamed title ('霓虹雀庄'), dynamic locale title switch, 3D emblem, and 36x36 power quit button
	I18n.set_locale("zh_CN")
	await _wait(4)
	_assert_true(ts._title_lbl.text == "霓虹雀庄", "TitleScreen displays '霓虹雀庄' in zh_CN")
	_assert_true(ts._quit_btn.size == Vector2(36, 36), "Quit button is 36x36 square icon button")
	_assert_true(ts._emblem_tex_rect != null and ts._emblem_tex_rect.texture != null, "3D 3-tile emblem texture loaded cleanly")
	await _snap("shot_v9_title_zh.png")

	I18n.set_locale("en")
	await _wait(3)
	_assert_true(ts._title_lbl.text == "NEON MAHJONG PARLOR", "Switching locale updates TitleScreen title to NEON MAHJONG PARLOR")
	await _snap("shot_v9_title_en.png")
	I18n.set_locale("zh_CN")
	await _wait(3)

	# 1. Inspect Character Select carousel, unstretched portrait, slider drag, & Sakiko Oblivionis skin
	ts._char_modal.open_modal("rin")
	await _wait(6)
	_assert_true(ts._char_modal._char_buttons.size() == 6, "Character Select renders 6 character buttons")
	_assert_true(ts._char_modal._portrait_rect.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "Portrait preserves aspect ratio cleanly")
	await _snap("shot_v9_char_rin.png")

	_assert_true(ts._char_modal._char_slider != null and ts._char_modal._char_slider.editable, "Horizontal character slider is active when cards overflow")
	ts._char_modal._char_slider.value = ts._char_modal._char_slider.max_value
	await _wait(4)
	_assert_true(ts._char_modal._char_scroll.scroll_horizontal > 0, "Dragging horizontal slider scrolls character cards (%d)" % ts._char_modal._char_scroll.scroll_horizontal)

	ts._char_modal._char_buttons["sakiko"].pressed.emit()
	await _wait(6)
	_assert_true(ts._char_modal._skin_row.visible and ts._char_modal._skin_buttons.has("oblivionis") and ts._char_modal._skin_buttons.has("uniform"), "Sakiko skin bar shows Oblivionis & Uniform")
	await _snap("shot_v9_char_sakiko.png")
	await _snap("shot_v8_char_sakiko_oblivionis.png")

	# 2. Switch Sakiko skin to Casual Uniform
	ts._char_modal._skin_buttons["uniform"].pressed.emit()
	await _wait(6)
	_assert_true(Settings.get_character_skin("sakiko") == "uniform", "Clicking skin pill updates Settings.player_character_skins")
	_assert_true(Settings.get_character_spec("sakiko") == "sakiko:uniform", "Spec string encodes sakiko:uniform")
	await _snap("shot_v8_char_sakiko_uniform.png")

	# 3. Preview Neco-Arc, Roxy, Mio (and confirm skin bar hides for single-skin characters)
	ts._char_modal._char_buttons["neco_arc"].pressed.emit()
	await _wait(6)
	_assert_true(not ts._char_modal._skin_row.visible, "Skin bar hides for single-skin character Neco-Arc")
	await _snap("shot_v8_char_neco.png")

	ts._char_modal._char_buttons["roxy"].pressed.emit()
	await _wait(6)
	await _snap("shot_v8_char_roxy.png")

	ts._char_modal._char_buttons["mio"].pressed.emit()
	await _wait(6)
	await _snap("shot_v8_char_mio.png")

	# Confirm Sakiko:uniform and check TitleScreen subtitle label
	ts._char_modal._char_buttons["sakiko"].pressed.emit()
	await _wait(3)
	ts._char_modal._skin_buttons["uniform"].pressed.emit()
	ts._char_modal._confirm_btn.pressed.emit()
	await _wait(4)
	_assert_true(not ts._char_modal.visible and Settings.player_character_id == "sakiko", "Confirmed Sakiko cleanly")
	await _snap("shot_v8_title_sakiko.png")

	ts.queue_free()
	await _wait(4)

	# 4. Verify LAN Lobby with Sakiko:uniform + skin toggle button
	LanNetwork.host_room({
		"room_name": "Cosplay Test",
		"nick": "SakikoTest",
		"char_id": Settings.get_character_spec(),
		"mode": "4p_east",
		"prefill_ai": true,
	})
	var lobby := (load("res://src/scenes/lan_lobby.tscn") as PackedScene).instantiate()
	add_child(lobby)
	await _wait(8)
	_assert_true(lobby._wait_skin_btn != null and lobby._wait_skin_btn.visible, "LAN Waiting Room displays skin cycle button for Sakiko")
	await _snap("shot_v8_lan_sakiko.png")
	LanNetwork.leave_room()
	lobby.queue_free()
	await _wait(4)

	# 5. Seat all 4 new characters in TableScene + test Cut-in VFX + expression switch
	GameSession.sync_from_settings_for_solo()
	var tbl := (load("res://src/scenes/table_scene.tscn") as PackedScene).instantiate()
	add_child(tbl)
	await _wait(8)
	var seats_custom: Array[CharacterProfile] = [
		CharacterRegistry.resolve_character("sakiko:uniform"),
		CharacterRegistry.resolve_character("mio"),
		CharacterRegistry.resolve_character("neco_arc"),
		CharacterRegistry.resolve_character("roxy"),
	]
	tbl.seat_chars = seats_custom
	for s in range(4):
		var p: CharacterProfile = tbl.seat_chars[s]
		tbl._seat_avatars[s].setup(p, "avatar")
		tbl._seat_name_lbls[s].text = p.get_display_name()
		tbl._seat_panels[s].add_theme_stylebox_override("panel", NeonStyle.panel(p.accent_color, Color("#0c1324", 0.96), 2, 4))
	# Trigger sweat on Mio & confident on Neco-Arc to verify expression avatars in-game
	tbl._seat_avatars[1].set_expression("sweat")
	tbl._seat_avatars[2].set_expression("confident")
	await _wait(8)
	await _snap("shot_v8_table_4new.png")

	tbl._vfx.show_cutin(tbl.seat_chars[0], I18n.t("act_tsumo") + "!", tbl.seat_chars[0].get_line("tsumo"), 0.8, "", false)
	await _wait(12)
	await _snap("shot_v8_cutin_sakiko_uniform.png")

	tbl.queue_free()
	await _wait(3)

	Settings.player_character_id = prev_char
	Settings.player_character_skins = prev_skins
	Settings.save_settings()

	print("QA_NEW_CHARS COMPLETE: Passed=%d Failed=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
