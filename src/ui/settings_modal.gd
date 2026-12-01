class_name SettingsModal
extends ColorRect
## Unified Settings Modal for Title Screen:
##   - Solo Match Format: 4P East / 4P South / 3P East / 3P South
##   - AI Difficulty: Easy / Normal / Hard
##   - Rule toggles: Red Fives (Aka Dora) & Open Tanyao (Kuitan)
##   - Language order: 简体中文 / 繁體中文 / English / 日本語
##   - Display mode: Windowed / Fullscreen (preserving Maximized state)
##   - Audio & Assist toggles: BGM, Voice, SFX, Wait Helper, Discard Shake

signal settings_updated

var _panel: PanelContainer
var _title_lbl: Label
var _mode_lbl: Label
var _mode_buttons: Dictionary = {}
var _diff_lbl: Label
var _diff_buttons: Dictionary = {}
var _aka_btn: Button
var _kuitan_btn: Button
var _lang_lbl: Label
var _lang_buttons: Dictionary = {}
var _tile_color_lbl: Label
var _tile_color_buttons: Dictionary = {}
var _disp_lbl: Label
var _win_mode_btn: Button
var _full_mode_btn: Button
var _bgm_btn: Button
var _voice_btn: Button
var _sound_btn: Button
var _helper_btn: Button
var _shake_btn: Button
var _close_btn: Button

func _ready() -> void:
	color = Color(0.03, 0.05, 0.10, 0.84)
	size = Vector2(960, 540)
	visible = false
	_build_ui()

func open_modal() -> void:
	visible = true
	refresh()

func close_modal() -> void:
	visible = false

func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		close_modal()
		get_viewport().set_input_as_handled()

func _build_ui() -> void:
	_panel = PanelContainer.new()
	_panel.position = Vector2(140, 14)
	_panel.size = Vector2(680, 512)
	_panel.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_GREEN, Color("#0d1626", 0.98), 2, 12))
	add_child(_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	_panel.add_child(vb)

	_title_lbl = Label.new()
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	NeonStyle.apply_label(_title_lbl, 24, NeonStyle.NEON_GREEN)
	vb.add_child(_title_lbl)

	# 1. Solo Match Type (4P East / 4P South / 3P East / 3P South)
	_mode_lbl = Label.new()
	NeonStyle.apply_label(_mode_lbl, 12, NeonStyle.NEON_CYAN)
	vb.add_child(_mode_lbl)

	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 8)
	vb.add_child(mode_row)
	for m_id: String in ["4p_east", "4p_south", "3p_east", "3p_south"]:
		var b := NeonStyle.make_button("", NeonStyle.NEON_CYAN, Vector2(0, 28), 12)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cap_m := m_id
		b.pressed.connect(func():
			SfxManager.play("hover")
			Settings.match_mode = cap_m
			Settings.save_settings()
			refresh()
			settings_updated.emit()
		)
		mode_row.add_child(b)
		_mode_buttons[m_id] = b

	# 2. Solo AI Difficulty
	_diff_lbl = Label.new()
	NeonStyle.apply_label(_diff_lbl, 12, NeonStyle.NEON_AMBER)
	vb.add_child(_diff_lbl)

	var diff_row := HBoxContainer.new()
	diff_row.add_theme_constant_override("separation", 8)
	vb.add_child(diff_row)
	for d_id: String in ["easy", "normal", "hard"]:
		var b := NeonStyle.make_button("", NeonStyle.NEON_AMBER, Vector2(0, 28), 12)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cap_d := d_id
		b.pressed.connect(func():
			SfxManager.play("hover")
			Settings.ai_difficulty = cap_d
			Settings.save_settings()
			refresh()
			settings_updated.emit()
		)
		diff_row.add_child(b)
		_diff_buttons[d_id] = b

	# 3. Rule Toggles (Red Fives + Open Tanyao)
	var rule_row := HBoxContainer.new()
	rule_row.add_theme_constant_override("separation", 8)
	vb.add_child(rule_row)

	_aka_btn = NeonStyle.make_button("", NeonStyle.NEON_CRIMSON, Vector2(0, 28), 12)
	_aka_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_aka_btn.pressed.connect(func():
		SfxManager.play("hover")
		Settings.aka_dora_enabled = not Settings.aka_dora_enabled
		Settings.save_settings()
		refresh()
		settings_updated.emit()
	)
	rule_row.add_child(_aka_btn)

	_kuitan_btn = NeonStyle.make_button("", NeonStyle.NEON_GREEN, Vector2(0, 28), 12)
	_kuitan_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_kuitan_btn.pressed.connect(func():
		SfxManager.play("hover")
		Settings.kuitan_allowed = not Settings.kuitan_allowed
		Settings.save_settings()
		refresh()
		settings_updated.emit()
	)
	rule_row.add_child(_kuitan_btn)

	vb.add_child(HSeparator.new())

	# 4. Language (Strictly: 简体中文 / 繁體中文 / English / 日本語)
	_lang_lbl = Label.new()
	NeonStyle.apply_label(_lang_lbl, 12, NeonStyle.NEON_GREEN)
	vb.add_child(_lang_lbl)

	var lang_row := HBoxContainer.new()
	lang_row.add_theme_constant_override("separation", 8)
	vb.add_child(lang_row)
	var lang_labels := {"zh_CN": "简体中文", "zh_TW": "繁體中文", "en": "English", "ja": "日本語"}
	for loc: String in I18n.SUPPORTED_LOCALES:
		var b := NeonStyle.make_button(lang_labels[loc], NeonStyle.NEON_GREEN, Vector2(0, 28), 12)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cap_l := loc
		b.pressed.connect(func():
			SfxManager.play("hover")
			I18n.set_locale(cap_l)
			Settings.save_settings()
			refresh()
			settings_updated.emit()
		)
		lang_row.add_child(b)
		_lang_buttons[loc] = b

	# 5. Tile Back Color (Green / Blue / Yellow / Pink — hot-swappable anytime!)
	_tile_color_lbl = Label.new()
	NeonStyle.apply_label(_tile_color_lbl, 12, NeonStyle.NEON_AMBER)
	vb.add_child(_tile_color_lbl)

	var tc_row := HBoxContainer.new()
	tc_row.add_theme_constant_override("separation", 8)
	vb.add_child(tc_row)
	for cid: String in Settings.TILE_BACK_COLORS:
		var b := NeonStyle.make_button("", TileAtlas.get_color_accent(cid), Vector2(0, 26), 12)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cap_c := cid
		b.pressed.connect(func():
			SfxManager.play("hover")
			Settings.set_tile_back_color(cap_c)
			refresh()
			settings_updated.emit()
		)
		tc_row.add_child(b)
		_tile_color_buttons[cid] = b

	# 6. Display Mode (Windowed / Fullscreen)
	_disp_lbl = Label.new()
	NeonStyle.apply_label(_disp_lbl, 12, NeonStyle.NEON_MAGENTA)
	vb.add_child(_disp_lbl)

	var disp_row := HBoxContainer.new()
	disp_row.add_theme_constant_override("separation", 8)
	vb.add_child(disp_row)

	_win_mode_btn = NeonStyle.make_button("", NeonStyle.NEON_MAGENTA, Vector2(0, 28), 12)
	_win_mode_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_win_mode_btn.pressed.connect(func():
		SfxManager.play("hover")
		Settings.set_fullscreen(false)
		refresh()
	)
	disp_row.add_child(_win_mode_btn)

	_full_mode_btn = NeonStyle.make_button("", NeonStyle.NEON_MAGENTA, Vector2(0, 28), 12)
	_full_mode_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_full_mode_btn.pressed.connect(func():
		SfxManager.play("hover")
		Settings.set_fullscreen(true)
		refresh()
	)
	disp_row.add_child(_full_mode_btn)

	# 6. Audio & Assist Toggles
	var audio_row1 := HBoxContainer.new()
	audio_row1.add_theme_constant_override("separation", 8)
	vb.add_child(audio_row1)

	_bgm_btn = NeonStyle.make_button("", NeonStyle.NEON_MAGENTA, Vector2(0, 28), 12)
	_bgm_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bgm_btn.pressed.connect(func():
		SfxManager.play("hover")
		Settings.bgm_enabled = not Settings.bgm_enabled
		Settings.save_settings()
		refresh()
	)
	audio_row1.add_child(_bgm_btn)

	_voice_btn = NeonStyle.make_button("", NeonStyle.NEON_AMBER, Vector2(0, 28), 12)
	_voice_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_voice_btn.pressed.connect(func():
		SfxManager.play("hover")
		Settings.voice_enabled = not Settings.voice_enabled
		Settings.save_settings()
		refresh()
	)
	audio_row1.add_child(_voice_btn)

	var audio_row2 := HBoxContainer.new()
	audio_row2.add_theme_constant_override("separation", 8)
	vb.add_child(audio_row2)

	_sound_btn = NeonStyle.make_button("", NeonStyle.NEON_GREEN, Vector2(0, 28), 12)
	_sound_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sound_btn.pressed.connect(func():
		Settings.sound_enabled = not Settings.sound_enabled
		Settings.save_settings()
		SfxManager.play("hover")
		refresh()
	)
	audio_row2.add_child(_sound_btn)

	_helper_btn = NeonStyle.make_button("", NeonStyle.NEON_CYAN, Vector2(0, 28), 12)
	_helper_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_helper_btn.pressed.connect(func():
		SfxManager.play("hover")
		Settings.helper_enabled = not Settings.helper_enabled
		Settings.save_settings()
		refresh()
	)
	audio_row2.add_child(_helper_btn)

	_shake_btn = NeonStyle.make_button("", NeonStyle.NEON_AMBER, Vector2(0, 28), 12)
	_shake_btn.pressed.connect(func():
		SfxManager.play("hover")
		Settings.discard_shake_enabled = not Settings.discard_shake_enabled
		Settings.save_settings()
		refresh()
	)
	vb.add_child(_shake_btn)

	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(sp)

	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(foot)

	_close_btn = NeonStyle.make_button("", NeonStyle.NEON_CYAN, Vector2(150, 32), 12)
	_close_btn.pressed.connect(func():
		SfxManager.play("hover")
		close_modal()
	)
	foot.add_child(_close_btn)

func refresh() -> void:
	theme = I18n.get_theme()
	_title_lbl.text = I18n.t("menu_settings")
	_mode_lbl.text = I18n.t("rule_match_type")
	_diff_lbl.text = I18n.t("menu_difficulty")
	_lang_lbl.text = I18n.t("menu_language")
	_tile_color_lbl.text = I18n.t("opt_tile_color")
	_disp_lbl.text = I18n.t("menu_resolution")
	_win_mode_btn.text = I18n.t("res_windowed")
	_full_mode_btn.text = I18n.t("res_fullscreen")
	_close_btn.text = I18n.t("menu_close")

	var cur_mode := Settings.normalize_match_mode(Settings.match_mode)
	for m_id in _mode_buttons.keys():
		var b: Button = _mode_buttons[m_id]
		b.text = I18n.t("mode_" + m_id)
		NeonStyle.apply_button_style(b, NeonStyle.NEON_CYAN if m_id == cur_mode else Color("#3a4966"), 12)

	for d_id in _diff_buttons.keys():
		var b: Button = _diff_buttons[d_id]
		b.text = I18n.t("diff_" + d_id)
		NeonStyle.apply_button_style(b, NeonStyle.NEON_AMBER if d_id == Settings.ai_difficulty else Color("#3a4966"), 12)

	for loc in _lang_buttons.keys():
		NeonStyle.apply_button_style(_lang_buttons[loc], NeonStyle.NEON_GREEN if loc == I18n.current_locale else Color("#3a4966"), 12)

	for cid in _tile_color_buttons.keys():
		var b: Button = _tile_color_buttons[cid]
		b.text = I18n.t("tile_color_" + cid)
		NeonStyle.apply_button_style(b, TileAtlas.get_color_accent(cid) if cid == Settings.tile_back_color else Color("#3a4966"), 12)

	NeonStyle.apply_button_style(_win_mode_btn, NeonStyle.NEON_MAGENTA if not Settings.fullscreen else Color("#3a4966"), 12)
	NeonStyle.apply_button_style(_full_mode_btn, NeonStyle.NEON_MAGENTA if Settings.fullscreen else Color("#3a4966"), 12)

	var on_txt := "ON"
	var off_txt := "OFF"

	_aka_btn.text = "%s: %s" % [I18n.t("rule_aka_dora"), on_txt if Settings.aka_dora_enabled else off_txt]
	NeonStyle.apply_button_style(_aka_btn, NeonStyle.NEON_CRIMSON if Settings.aka_dora_enabled else Color("#3a4966"), 12)

	_kuitan_btn.text = "%s: %s" % [I18n.t("rule_kuitan"), on_txt if Settings.kuitan_allowed else off_txt]
	NeonStyle.apply_button_style(_kuitan_btn, NeonStyle.NEON_GREEN if Settings.kuitan_allowed else Color("#3a4966"), 12)

	_bgm_btn.text = "%s: %s" % [I18n.t("opt_bgm"), on_txt if Settings.bgm_enabled else off_txt]
	NeonStyle.apply_button_style(_bgm_btn, NeonStyle.NEON_MAGENTA if Settings.bgm_enabled else Color("#3a4966"), 12)

	_voice_btn.text = "%s: %s" % [I18n.t("opt_voice"), on_txt if Settings.voice_enabled else off_txt]
	NeonStyle.apply_button_style(_voice_btn, NeonStyle.NEON_AMBER if Settings.voice_enabled else Color("#3a4966"), 12)

	_sound_btn.text = "%s: %s" % [I18n.t("opt_sound"), on_txt if Settings.sound_enabled else off_txt]
	NeonStyle.apply_button_style(_sound_btn, NeonStyle.NEON_GREEN if Settings.sound_enabled else Color("#3a4966"), 12)

	_helper_btn.text = "%s: %s" % [I18n.t("opt_helper"), on_txt if Settings.helper_enabled else off_txt]
	NeonStyle.apply_button_style(_helper_btn, NeonStyle.NEON_CYAN if Settings.helper_enabled else Color("#3a4966"), 12)

	_shake_btn.text = "%s: %s" % [I18n.t("opt_shake"), on_txt if Settings.discard_shake_enabled else off_txt]
	NeonStyle.apply_button_style(_shake_btn, NeonStyle.NEON_AMBER if Settings.discard_shake_enabled else Color("#3a4966"), 12)
