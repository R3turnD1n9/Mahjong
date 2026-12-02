class_name SettingsModal
extends ColorRect
## Unified Settings Modal for Title Screen:
## Follows the consolidated 4-section settings structure (+ pre-match solo rules):
##   1. Language Selection (zh_CN / zh_TW / EN / JA)
##   2. Audio & Volume Sliders (BGM / Voice / SFX with Speaker Mute Buttons)
##   3. In-Game Assist, Display & Solo Rules (Auto Win, No Calls, Speed, Wait Helper, Shake, Display, Format, Difficulty, Aka/Kuitan)
##   4. Tile Back Color (Green / Blue / Yellow / Pink)

signal settings_updated

var _panel: PanelContainer
var _title_lbl: Label
var _lang_lbl: Label
var _audio_lbl: Label
var _gameplay_lbl: Label
var _mode_lbl: Label
var _tile_color_lbl: Label

var _lang_ctrl: Dictionary = {}
var _tc_ctrl: Dictionary = {}
var _assist_ctrl: Dictionary = {}
var _lang_buttons: Dictionary = {}
var _tile_color_buttons: Dictionary = {}
var _mode_buttons: Dictionary = {}
var _diff_buttons: Dictionary = {}

var _aka_btn: Button
var _kuitan_btn: Button
var _bgm_btn: Button
var _voice_btn: Button
var _sound_btn: Button
var _bgm_ctrl: Dictionary = {}
var _voice_ctrl: Dictionary = {}
var _sound_ctrl: Dictionary = {}
var _auto_sort_btn: Button
var _auto_win_btn: Button
var _no_call_btn: Button
var _auto_tsumogiri_btn: Button
var _speed_btn: Button
var _helper_btn: Button
var _shake_btn: Button
var _disp_btn: Button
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
	_panel.position = Vector2(140, 12)
	_panel.size = Vector2(680, 516)
	_panel.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_GREEN, Color("#0d1626", 0.98), 2, 8))
	add_child(_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 3)
	_panel.add_child(vb)

	_title_lbl = Label.new()
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	NeonStyle.apply_label(_title_lbl, 20, NeonStyle.NEON_GREEN)
	vb.add_child(_title_lbl)

	# 1. Language Selection
	_lang_lbl = Label.new()
	NeonStyle.apply_label(_lang_lbl, 12, NeonStyle.NEON_GREEN)
	vb.add_child(_lang_lbl)

	_lang_ctrl = NeonStyle.make_language_row(false, 22, func():
		refresh()
		settings_updated.emit()
	)
	_lang_buttons = _lang_ctrl["buttons"]
	vb.add_child(_lang_ctrl["row"])

	# 2. Audio Volume Sliders & Mute Toggles (BGM, Voice, SFX)
	_audio_lbl = Label.new()
	NeonStyle.apply_label(_audio_lbl, 12, NeonStyle.NEON_MAGENTA)
	vb.add_child(_audio_lbl)

	_bgm_ctrl = NeonStyle.make_setting_audio_row("bgm")
	_bgm_btn = _bgm_ctrl["mute_btn"]
	vb.add_child(_bgm_ctrl["row"])

	_voice_ctrl = NeonStyle.make_setting_audio_row("voice")
	_voice_btn = _voice_ctrl["mute_btn"]
	vb.add_child(_voice_ctrl["row"])

	_sound_ctrl = NeonStyle.make_setting_audio_row("sound")
	_sound_btn = _sound_ctrl["mute_btn"]
	vb.add_child(_sound_ctrl["row"])

	# 3. In-Game Assist, Display & Solo Rules
	_gameplay_lbl = Label.new()
	NeonStyle.apply_label(_gameplay_lbl, 12, NeonStyle.NEON_CYAN)
	vb.add_child(_gameplay_lbl)

	_assist_ctrl = NeonStyle.make_assist_display_grid(21, func(_id: String):
		settings_updated.emit()
	)
	var ab: Dictionary = _assist_ctrl["buttons"]
	_auto_sort_btn = ab["auto_sort"]
	_auto_win_btn = ab["auto_win"]
	_no_call_btn = ab["no_call"]
	_auto_tsumogiri_btn = ab["auto_tsumogiri"]
	_speed_btn = ab["speed"]
	_helper_btn = ab["helper"]
	_shake_btn = ab["shake"]
	_disp_btn = ab["display"]
	vb.add_child(_assist_ctrl["grid"])

	_mode_lbl = Label.new()
	NeonStyle.apply_label(_mode_lbl, 12, NeonStyle.NEON_AMBER)
	vb.add_child(_mode_lbl)

	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 6)
	vb.add_child(mode_row)
	for m_id: String in ["4p_east", "4p_south", "3p_east", "3p_south"]:
		var b := NeonStyle.make_button("", NeonStyle.NEON_CYAN, Vector2(0, 21), 12)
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

	var diff_row := HBoxContainer.new()
	diff_row.add_theme_constant_override("separation", 6)
	vb.add_child(diff_row)
	for d_id: String in ["easy", "normal", "hard"]:
		var b := NeonStyle.make_button("", NeonStyle.NEON_AMBER, Vector2(0, 21), 12)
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

	var rule_row := HBoxContainer.new()
	rule_row.add_theme_constant_override("separation", 6)
	vb.add_child(rule_row)

	_aka_btn = NeonStyle.make_button("", NeonStyle.NEON_CRIMSON, Vector2(0, 21), 12)
	_aka_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_aka_btn.pressed.connect(func():
		SfxManager.play("hover")
		Settings.aka_dora_enabled = not Settings.aka_dora_enabled
		Settings.save_settings()
		refresh()
		settings_updated.emit()
	)
	rule_row.add_child(_aka_btn)

	_kuitan_btn = NeonStyle.make_button("", NeonStyle.NEON_GREEN, Vector2(0, 21), 12)
	_kuitan_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_kuitan_btn.pressed.connect(func():
		SfxManager.play("hover")
		Settings.kuitan_allowed = not Settings.kuitan_allowed
		Settings.save_settings()
		refresh()
		settings_updated.emit()
	)
	rule_row.add_child(_kuitan_btn)

	# 4. Tile Back Color
	_tile_color_lbl = Label.new()
	NeonStyle.apply_label(_tile_color_lbl, 12, NeonStyle.NEON_AMBER)
	vb.add_child(_tile_color_lbl)

	_tc_ctrl = NeonStyle.make_tile_color_row(22, func():
		settings_updated.emit()
	)
	_tile_color_buttons = _tc_ctrl["buttons"]
	vb.add_child(_tc_ctrl["row"])

	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(sp)

	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(foot)

	_close_btn = NeonStyle.make_button("", NeonStyle.NEON_CYAN, Vector2(150, 24), 12)
	_close_btn.pressed.connect(func():
		SfxManager.play("hover")
		close_modal()
	)
	foot.add_child(_close_btn)

func refresh() -> void:
	theme = I18n.get_theme()
	_title_lbl.text = I18n.t("menu_settings")
	_lang_lbl.text = I18n.t("menu_language")
	_audio_lbl.text = I18n.t("sec_audio")
	_gameplay_lbl.text = I18n.t("sec_gameplay")
	_mode_lbl.text = "%s · %s" % [I18n.t("rule_match_type"), I18n.t("menu_difficulty")]
	_tile_color_lbl.text = I18n.t("opt_tile_color")
	_close_btn.text = I18n.t("menu_close")

	(_lang_ctrl["sync"] as Callable).call()
	(_assist_ctrl["sync"] as Callable).call()
	(_tc_ctrl["sync"] as Callable).call()

	(_bgm_ctrl["name_lbl"] as Label).text = I18n.t("opt_bgm")
	_bgm_ctrl["sync"].call(Settings.bgm_enabled, Settings.bgm_volume)
	(_voice_ctrl["name_lbl"] as Label).text = I18n.t("opt_voice")
	_voice_ctrl["sync"].call(Settings.voice_enabled, Settings.voice_volume)
	(_sound_ctrl["name_lbl"] as Label).text = I18n.t("opt_sound")
	_sound_ctrl["sync"].call(Settings.sound_enabled, Settings.sound_volume)

	var cur_mode := Settings.normalize_match_mode(Settings.match_mode)
	for m_id in _mode_buttons.keys():
		var b: Button = _mode_buttons[m_id]
		b.text = I18n.t("mode_" + m_id)
		NeonStyle.apply_button_style(b, NeonStyle.NEON_CYAN if m_id == cur_mode else Color("#3a4966"), 12)

	for d_id in _diff_buttons.keys():
		var b: Button = _diff_buttons[d_id]
		b.text = I18n.t("diff_" + d_id)
		NeonStyle.apply_button_style(b, NeonStyle.NEON_AMBER if d_id == Settings.ai_difficulty else Color("#3a4966"), 12)

	var on_txt := "ON"
	var off_txt := "OFF"
	_aka_btn.text = "%s: %s" % [I18n.t("rule_aka_dora"), on_txt if Settings.aka_dora_enabled else off_txt]
	NeonStyle.apply_button_style(_aka_btn, NeonStyle.NEON_CRIMSON if Settings.aka_dora_enabled else Color("#3a4966"), 12)

	_kuitan_btn.text = "%s: %s" % [I18n.t("rule_kuitan"), on_txt if Settings.kuitan_allowed else off_txt]
	NeonStyle.apply_button_style(_kuitan_btn, NeonStyle.NEON_GREEN if Settings.kuitan_allowed else Color("#3a4966"), 12)
