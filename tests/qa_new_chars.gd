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
	_assert_true(chars.size() == 17, "CharacterRegistry loaded 17 characters (%d)" % chars.size())
	_assert_true(CharacterRegistry.get_character("tsumugi") == null and CharacterRegistry.get_character("momo") == null and CharacterRegistry.get_character("rin") == null and CharacterRegistry.get_character("yoi") == null and CharacterRegistry.get_character("mio") == null and CharacterRegistry.get_character("neco_arc") == null, "Removed tsumugi, momo, rin, yoi, mio, and standalone neco_arc cleanly")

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

	# 1. Inspect Character Select carousel, unstretched portrait, slider drag, & Mushoku Tensei 3 chars
	ts._char_modal.open_modal("roxy")
	await _wait(6)
	_assert_true(ts._char_modal._char_buttons.size() == 17, "Character Select renders 17 character buttons")
	_assert_true(ts._char_modal._portrait_rect.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "Portrait preserves aspect ratio cleanly")
	_assert_true(ts._char_modal._skin_row.visible and ts._char_modal._skin_buttons.has("mage") and ts._char_modal._skin_buttons.has("casual"), "Roxy skin bar shows Mage & Casual")
	await _snap("shot_v11_char_roxy_mage.png")
	ts._char_modal._skin_buttons["casual"].pressed.emit()
	await _wait(6)
	await _snap("shot_v11_char_roxy_casual.png")

	ts._char_modal._char_buttons["sylphy"].pressed.emit()
	await _wait(6)
	_assert_true(ts._char_modal._skin_row.visible and ts._char_modal._skin_buttons.has("casual") and ts._char_modal._skin_buttons.has("fitz"), "Sylphy skin bar shows Casual & Fitz")
	await _snap("shot_v11_char_sylphy_casual.png")
	ts._char_modal._skin_buttons["fitz"].pressed.emit()
	await _wait(6)
	await _snap("shot_v11_char_sylphy_fitz.png")

	ts._char_modal._char_buttons["eris"].pressed.emit()
	await _wait(6)
	_assert_true(ts._char_modal._skin_row.visible and ts._char_modal._skin_buttons.has("default") and ts._char_modal._skin_buttons.has("sword_king"), "Eris skin bar shows Travel & Sword King")
	await _snap("shot_v11_char_eris_default.png")
	ts._char_modal._skin_buttons["sword_king"].pressed.emit()
	await _wait(6)
	await _snap("shot_v11_char_eris_sword_king.png")

	_assert_true(ts._char_modal._char_slider != null and ts._char_modal._char_slider.editable, "Horizontal character slider is active when cards overflow")
	ts._char_modal._char_slider.value = ts._char_modal._char_slider.max_value
	await _wait(4)
	_assert_true(ts._char_modal._char_scroll.scroll_horizontal > 0, "Dragging horizontal slider scrolls character cards (%d)" % ts._char_modal._char_scroll.scroll_horizontal)

	ts._char_modal._char_buttons["sakiko"].pressed.emit()
	await _wait(6)
	_assert_true(ts._char_modal._skin_row.visible and ts._char_modal._skin_buttons.has("uniform") and ts._char_modal._skin_buttons.has("oblivionis") and ts._char_modal._skin_buttons.has("demon"), "Sakiko skin bar shows School, Stage & Collab")
	await _snap("shot_v10_char_sakiko_oblivionis.png")

	# 2. Switch Sakiko skin to Casual Uniform & Collab Demon
	ts._char_modal._skin_buttons["uniform"].pressed.emit()
	await _wait(6)
	_assert_true(Settings.get_character_skin("sakiko") == "uniform", "Clicking skin pill updates Settings.player_character_skins")
	_assert_true(Settings.get_character_spec("sakiko") == "sakiko", "Default uniform skin resolves cleanly")
	var title_uni: String = ts._char_modal._char_title_lbl.text
	var bio_uni: String = ts._char_modal._char_bio_lbl.text
	await _snap("shot_v10_char_sakiko_uniform.png")

	ts._char_modal._skin_buttons["demon"].pressed.emit()
	await _wait(6)
	_assert_true(Settings.get_character_spec("sakiko") == "sakiko:demon", "Spec string encodes sakiko:demon")
	_assert_true(ts._char_modal._char_title_lbl.text != title_uni and ts._char_modal._char_bio_lbl.text != bio_uni, "Switching Sakiko skin updates title & bio")
	await _snap("shot_v10_char_sakiko_demon.png")

	# 3. Preview Mutsumi 3 skins (School / Stage / Collab) and Uika / Umiri / Nyamu
	ts._char_modal._char_buttons["mutsumi"].pressed.emit()
	await _wait(6)
	_assert_true(ts._char_modal._skin_row.visible and ts._char_modal._skin_buttons.size() == 3, "Mutsumi displays 3 skin pills")
	await _snap("shot_v10_char_mutsumi_school.png")
	ts._char_modal._skin_buttons["stage"].pressed.emit()
	await _wait(6)
	await _snap("shot_v10_char_mutsumi_stage.png")
	ts._char_modal._skin_buttons["collab"].pressed.emit()
	await _wait(6)
	await _snap("shot_v10_char_mutsumi_collab.png")

	ts._char_modal._char_buttons["uika"].pressed.emit()
	await _wait(6)
	_assert_true(ts._char_modal._skin_row.visible and ts._char_modal._skin_buttons.size() == 3, "Uika displays 3 skin pills")
	await _snap("shot_v10_char_uika_school.png")
	ts._char_modal._skin_buttons["collab"].pressed.emit()
	await _wait(6)
	await _snap("shot_v10_char_uika_collab.png")

	ts._char_modal._char_buttons["umiri"].pressed.emit()
	await _wait(6)
	_assert_true(ts._char_modal._skin_row.visible and ts._char_modal._skin_buttons.size() == 3, "Umiri displays 3 skin pills")
	ts._char_modal._skin_buttons["stage"].pressed.emit()
	await _wait(6)
	await _snap("shot_v10_char_umiri_stage.png")

	ts._char_modal._char_buttons["nyamu"].pressed.emit()
	await _wait(6)
	_assert_true(ts._char_modal._skin_row.visible and ts._char_modal._skin_buttons.size() == 3, "Nyamu displays 3 skin pills")
	ts._char_modal._skin_buttons["nekomata"].pressed.emit()
	await _wait(6)
	await _snap("shot_v10_char_nyamu_nekomata.png")

	# Preview Arcueid 2 skins (default + Neco-Arc) and Kitkallos (single-skin)
	ts._char_modal._char_buttons["arcueid"].pressed.emit()
	await _wait(6)
	_assert_true(ts._char_modal._skin_row.visible and ts._char_modal._skin_buttons.has("default") and ts._char_modal._skin_buttons.has("neco_arc"), "Arcueid skin bar shows True Ancestor & Neco-Arc")
	await _snap("shot_v13_char_arcueid.png")
	ts._char_modal._skin_buttons["neco_arc"].pressed.emit()
	await _wait(6)
	_assert_true(Settings.get_character_spec("arcueid") == "arcueid:neco_arc", "Arcueid skin encodes arcueid:neco_arc")
	await _snap("shot_v13_char_neco_arc.png")

	ts._char_modal._char_buttons["kitkallos"].pressed.emit()
	await _wait(6)
	_assert_true(not ts._char_modal._skin_row.visible, "Skin bar hides for single-skin character Kitkallos")
	await _snap("shot_v12_char_kitkallos.png")

	# Confirm Sakiko:oblivionis and check TitleScreen subtitle label
	ts._char_modal._char_buttons["sakiko"].pressed.emit()
	await _wait(3)
	ts._char_modal._skin_buttons["oblivionis"].pressed.emit()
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
		CharacterRegistry.resolve_character("arcueid:default"),
		CharacterRegistry.resolve_character("arcueid:neco_arc"),
		CharacterRegistry.resolve_character("kitkallos"),
		CharacterRegistry.resolve_character("mutsumi:collab"),
	]
	tbl.seat_chars = seats_custom
	for s in range(4):
		var p: CharacterProfile = tbl.seat_chars[s]
		tbl._seat_avatars[s].setup(p, "avatar")
		tbl._seat_name_lbls[s].text = p.get_display_name()
		tbl._seat_panels[s].add_theme_stylebox_override("panel", NeonStyle.panel(p.accent_color, Color("#0c1324", 0.96), 2, 4))
	# Trigger sweat on Neco-Arc & confident on Kitkallos to verify expression avatars in-game
	tbl._seat_avatars[1].set_expression("sweat")
	tbl._seat_avatars[2].set_expression("confident")
	await _wait(8)
	await _snap("shot_v13_table_arc_neco.png")

	tbl._vfx.show_cutin(tbl.seat_chars[0], I18n.t("act_tsumo") + "!", tbl.seat_chars[0].get_line("tsumo"), 0.8, "", false)
	await _wait(12)
	await _snap("shot_v13_cutin_arcueid.png")

	tbl.queue_free()
	await _wait(3)

	Settings.player_character_id = prev_char
	Settings.player_character_skins = prev_skins
	Settings.save_settings()

	print("QA_NEW_CHARS COMPLETE: Passed=%d Failed=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
