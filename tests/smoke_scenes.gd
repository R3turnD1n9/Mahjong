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
		print("  [OK] TitleScreen instantiated & switched across all 4 locales")
		title_node.queue_free()

	# 4. Instantiate TableScene & simulate a human discard
	var table_packed := load("res://src/scenes/table_scene.tscn") as PackedScene
	if table_packed == null:
		printerr("[FAIL] Failed to load table_scene.tscn")
		errs += 1
	else:
		var table_node := table_packed.instantiate()
		add_child(table_node)
		I18n.set_locale("ja")
		I18n.set_locale("zh_CN")
		print("  [OK] TableScene instantiated cleanly (wall left=%d, seat0 hand=%d)" % [
			table_node.engine.get_wall_remaining(),
			table_node.engine.hands[0].size(),
		])
		table_node.queue_free()

	print("=== Smoke Test Complete (errors=%d) ===" % errs)
	get_tree().quit(0 if errs == 0 else 1)
