extends ColorRect
class_name BrawlLobbyModal

signal mode_started(brawl_mode: String)

var _panel: PanelContainer
var _title_lbl: Label
var _sub_lbl: Label
var _list_viewport: Control
var _bars_box: VBoxContainer
var _vslider: VSlider
var _syncing_slider: bool = false
var _scroll_y: float = 0.0

var _dual_card: Button
var _dual_title_lbl: Label
var _dual_sub_lbl: Label
var _dual_help_btn: Button

var _duel_card: Button
var _duel_title_lbl: Label
var _duel_sub_lbl: Label
var _duel_help_btn: Button

var _ally_row: HBoxContainer
var _ally_lbl: Label
var _ally_btn: Button
var _foe_row: HBoxContainer
var _foe_lbl: Label
var _foe_btn: Button

var _start_btn: Button
var _close_btn: Button

var _help_overlay: ColorRect
var _help_panel: PanelContainer
var _help_title_lbl: Label
var _help_body_lbl: Label
var _help_close_btn: Button

var _selected_mode: String = "dual_2v2"
var _ally_char_id: String = ""
var _foe_char_id: String = ""

func _ready() -> void:
	visible = false
	color = Color(0.02, 0.03, 0.08, 0.84)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	z_index = 40
	_build_ui()
	refresh()

func open_modal() -> void:
	refresh()
	visible = true
	call_deferred("_sync_slider_range")

func close_modal() -> void:
	if _help_overlay != null:
		_help_overlay.visible = false
	visible = false

func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		if _help_overlay != null and _help_overlay.visible:
			_help_overlay.visible = false
		else:
			close_modal()
		get_viewport().set_input_as_handled()

func _build_ui() -> void:
	_panel = PanelContainer.new()
	_panel.position = Vector2(96, 68)
	_panel.size = Vector2(768, 404)
	_panel.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_MAGENTA, Color("#0a1020", 0.98), 2, 12))
	add_child(_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	_panel.add_child(vb)

	_title_lbl = Label.new()
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	NeonStyle.apply_label(_title_lbl, 24, NeonStyle.NEON_AMBER)
	vb.add_child(_title_lbl)

	_sub_lbl = Label.new()
	_sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	NeonStyle.apply_label(_sub_lbl, 12, NeonStyle.NEON_CYAN)
	vb.add_child(_sub_lbl)

	# Horizontal mode bars (TitleScreen style) + right vertical octagonal pixel slider
	var list_hb := HBoxContainer.new()
	list_hb.custom_minimum_size = Vector2(0, 206)
	list_hb.add_theme_constant_override("separation", 10)
	vb.add_child(list_hb)

	_list_viewport = Control.new()
	_list_viewport.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_viewport.custom_minimum_size = Vector2(0, 206)
	_list_viewport.clip_contents = true
	_list_viewport.resized.connect(_sync_slider_range)
	_list_viewport.gui_input.connect(_on_viewport_gui_input)
	list_hb.add_child(_list_viewport)

	_bars_box = VBoxContainer.new()
	_bars_box.position = Vector2.ZERO
	_bars_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bars_box.add_theme_constant_override("separation", 12)
	_bars_box.resized.connect(_sync_slider_range)
	_list_viewport.add_child(_bars_box)

	var dual_bar := _make_mode_wide_bar("dual_2v2", NeonStyle.NEON_CYAN, Color("#0d1d34", 0.94), "◆", "2v2")
	_dual_card = dual_bar["card"]
	_dual_title_lbl = dual_bar["title"]
	_dual_sub_lbl = dual_bar["sub"]
	_dual_help_btn = dual_bar["help_btn"]
	_bars_box.add_child(dual_bar["row"])

	var duel_bar := _make_mode_wide_bar("duel_1v1", NeonStyle.NEON_MAGENTA, Color("#1f0f2e", 0.94), "★", "1v1")
	_duel_card = duel_bar["card"]
	_duel_title_lbl = duel_bar["title"]
	_duel_sub_lbl = duel_bar["sub"]
	_duel_help_btn = duel_bar["help_btn"]
	_bars_box.add_child(duel_bar["row"])

	_vslider = _build_vertical_slider()
	list_hb.add_child(_vslider)

	# Partner / Rival character selection row
	var cfg_wrap := Control.new()
	cfg_wrap.custom_minimum_size = Vector2(0, 34)
	vb.add_child(cfg_wrap)

	_ally_row = HBoxContainer.new()
	_ally_row.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ally_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_ally_row.add_theme_constant_override("separation", 10)
	cfg_wrap.add_child(_ally_row)

	_ally_lbl = Label.new()
	NeonStyle.apply_label(_ally_lbl, 12, NeonStyle.NEON_GREEN)
	_ally_row.add_child(_ally_lbl)

	_ally_btn = NeonStyle.make_button("", NeonStyle.NEON_CYAN, Vector2(210, 30), 12)
	_ally_btn.pressed.connect(func():
		SfxManager.play("clack")
		_ally_char_id = _cycle_char_id(_ally_char_id)
		refresh()
	)
	_ally_row.add_child(_ally_btn)

	_foe_row = HBoxContainer.new()
	_foe_row.set_anchors_preset(Control.PRESET_FULL_RECT)
	_foe_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_foe_row.add_theme_constant_override("separation", 10)
	cfg_wrap.add_child(_foe_row)

	_foe_lbl = Label.new()
	NeonStyle.apply_label(_foe_lbl, 12, NeonStyle.NEON_AMBER)
	_foe_row.add_child(_foe_lbl)

	_foe_btn = NeonStyle.make_button("", NeonStyle.NEON_MAGENTA, Vector2(210, 30), 12)
	_foe_btn.pressed.connect(func():
		SfxManager.play("clack")
		_foe_char_id = _cycle_char_id(_foe_char_id)
		refresh()
	)
	_foe_row.add_child(_foe_btn)

	# Bottom start / close actions
	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	foot.add_theme_constant_override("separation", 20)
	vb.add_child(foot)

	_start_btn = NeonStyle.make_button("", NeonStyle.NEON_GREEN, Vector2(180, 36), 12)
	_start_btn.pressed.connect(_on_start_pressed)
	foot.add_child(_start_btn)

	_close_btn = NeonStyle.make_button("", NeonStyle.NEON_CYAN, Vector2(120, 36), 12)
	_close_btn.pressed.connect(func():
		SfxManager.play("clack")
		close_modal()
	)
	foot.add_child(_close_btn)

	# Help detail popup overlay (triggered by trailing ? buttons)
	_help_overlay = ColorRect.new()
	_help_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_help_overlay.color = Color(0.01, 0.02, 0.06, 0.78)
	_help_overlay.visible = false
	_help_overlay.z_index = 5
	add_child(_help_overlay)

	_help_panel = PanelContainer.new()
	_help_panel.position = Vector2(160, 120)
	_help_panel.size = Vector2(640, 290)
	_help_panel.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_AMBER, Color("#0b1224", 0.98), 2, 14))
	_help_overlay.add_child(_help_panel)

	var hvb := VBoxContainer.new()
	hvb.add_theme_constant_override("separation", 10)
	_help_panel.add_child(hvb)

	_help_title_lbl = Label.new()
	_help_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	NeonStyle.apply_label(_help_title_lbl, 18, NeonStyle.NEON_AMBER)
	hvb.add_child(_help_title_lbl)

	var hsep := HSeparator.new()
	hvb.add_child(hsep)

	_help_body_lbl = Label.new()
	_help_body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_help_body_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	NeonStyle.apply_label(_help_body_lbl, 12, NeonStyle.TEXT_MAIN)
	hvb.add_child(_help_body_lbl)

	_help_close_btn = NeonStyle.make_button("", NeonStyle.NEON_CYAN, Vector2(140, 34), 12)
	_help_close_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_help_close_btn.pressed.connect(func():
		SfxManager.play("clack")
		_help_overlay.visible = false
	)
	hvb.add_child(_help_close_btn)

func _make_mode_wide_bar(mode_id: String, accent: Color, bg_fill: Color, icon_txt: String, badge_txt: String) -> Dictionary:
	var row := Control.new()
	row.custom_minimum_size = Vector2(0, 96)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var card := Button.new()
	card.set_anchors_preset(Control.PRESET_FULL_RECT)
	card.focus_mode = Control.FOCUS_NONE
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	card.pressed.connect(func():
		SfxManager.play("clack")
		_selected_mode = mode_id
		refresh()
	)
	row.add_child(card)

	var hb := HBoxContainer.new()
	hb.set_anchors_preset(Control.PRESET_FULL_RECT)
	hb.add_theme_constant_override("separation", 12)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(hb)

	var pad_l := Control.new()
	pad_l.custom_minimum_size = Vector2(10, 0)
	pad_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(pad_l)

	var icon := Label.new()
	icon.text = icon_txt
	icon.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	NeonStyle.apply_label(icon, 16, accent)
	hb.add_child(icon)

	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.alignment = BoxContainer.ALIGNMENT_CENTER
	mid.add_theme_constant_override("separation", 4)
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(mid)

	var title_l := Label.new()
	title_l.clip_text = true
	title_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	NeonStyle.apply_label(title_l, 22, Color.WHITE)
	mid.add_child(title_l)

	var sub_l := Label.new()
	sub_l.clip_text = true
	sub_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	NeonStyle.apply_label(sub_l, 12, accent)
	mid.add_child(sub_l)

	var badge_l := Label.new()
	badge_l.text = badge_txt
	badge_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	NeonStyle.apply_label(badge_l, 12, accent)
	hb.add_child(badge_l)

	# Leave generous trailing space so the ? button sits cleanly inside the bar tail
	var pad_r := Control.new()
	pad_r.custom_minimum_size = Vector2(54, 0)
	pad_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(pad_r)

	var help_btn := Button.new()
	help_btn.focus_mode = Control.FOCUS_NONE
	help_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	help_btn.anchor_left = 1.0
	help_btn.anchor_right = 1.0
	help_btn.anchor_top = 0.5
	help_btn.anchor_bottom = 0.5
	help_btn.offset_left = -46
	help_btn.offset_right = -12
	help_btn.offset_top = -17
	help_btn.offset_bottom = 17
	help_btn.add_theme_stylebox_override("normal", NeonStyle.panel(NeonStyle.NEON_AMBER.darkened(0.15), Color("#131d36", 0.95), 2, 4))
	help_btn.add_theme_stylebox_override("hover", NeonStyle.panel(NeonStyle.NEON_AMBER, bg_fill.lightened(0.18), 2, 4))
	help_btn.add_theme_stylebox_override("pressed", NeonStyle.panel(NeonStyle.NEON_AMBER, Color("#242b47"), 2, 4))
	var q_tr := TextureRect.new()
	q_tr.set_anchors_preset(Control.PRESET_CENTER)
	q_tr.custom_minimum_size = Vector2(18, 18)
	q_tr.size = Vector2(18, 18)
	q_tr.position = Vector2(-9, -9)
	q_tr.texture = NeonStyle.get_question_icon(NeonStyle.NEON_AMBER)
	q_tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	q_tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	q_tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	q_tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	help_btn.add_child(q_tr)
	help_btn.pressed.connect(func():
		SfxManager.play("hover")
		_open_help_for_mode(mode_id)
	)
	row.add_child(help_btn)

	return {
		"row": row,
		"card": card,
		"title": title_l,
		"sub": sub_l,
		"help_btn": help_btn,
	}

func _build_vertical_slider() -> VSlider:
	var sl := VSlider.new()
	sl.min_value = 0.0
	sl.max_value = 100.0
	sl.step = 1.0
	sl.value = 100.0
	sl.custom_minimum_size = Vector2(22, 206)
	sl.size_flags_vertical = Control.SIZE_FILL
	sl.focus_mode = Control.FOCUS_NONE
	sl.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var track_sb := StyleBoxFlat.new()
	track_sb.bg_color = Color("#0c1424")
	track_sb.border_color = Color("#2a3d61")
	track_sb.set_border_width_all(1)
	track_sb.set_corner_radius_all(2)
	track_sb.content_margin_left = 4
	track_sb.content_margin_right = 4

	var fill_sb := StyleBoxFlat.new()
	fill_sb.bg_color = Color("#13213c")
	fill_sb.set_corner_radius_all(2)
	fill_sb.content_margin_left = 4
	fill_sb.content_margin_right = 4

	sl.add_theme_stylebox_override("slider", track_sb)
	sl.add_theme_stylebox_override("grabber_area", fill_sb)
	sl.add_theme_stylebox_override("grabber_area_highlight", fill_sb)
	sl.add_theme_icon_override("grabber", NeonStyle._get_slider_grabber(NeonStyle.NEON_CYAN, 16, 44))
	sl.add_theme_icon_override("grabber_highlight", NeonStyle._get_slider_grabber(NeonStyle.NEON_AMBER, 16, 44))
	sl.add_theme_icon_override("grabber_disabled", NeonStyle._get_slider_grabber(Color("#38bdf8"), 16, 44))
	sl.value_changed.connect(func(v: float):
		if _syncing_slider:
			return
		var sy := maxf(0.0, _vslider.max_value - v) if _vslider.editable else 0.0
		_apply_scroll_y(sy)
	)
	return sl

func _on_viewport_gui_input(ev: InputEvent) -> void:
	if not (ev is InputEventMouseButton) or not ev.pressed:
		return
	if not is_instance_valid(_vslider) or not _vslider.editable:
		return
	if ev.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		_apply_scroll_y(_scroll_y + 24.0)
	elif ev.button_index == MOUSE_BUTTON_WHEEL_UP:
		_apply_scroll_y(_scroll_y - 24.0)

func _apply_scroll_y(target_y: float) -> void:
	var max_s := _vslider.max_value if (is_instance_valid(_vslider) and _vslider.editable) else 0.0
	_scroll_y = clampf(target_y, 0.0, max_s)
	if is_instance_valid(_bars_box):
		_bars_box.position = Vector2(0.0, -_scroll_y)
	if is_instance_valid(_vslider):
		_syncing_slider = true
		_vslider.set_value_no_signal(_vslider.max_value - _scroll_y if _vslider.editable else _vslider.max_value)
		_syncing_slider = false

func _sync_slider_range() -> void:
	if not is_instance_valid(_list_viewport) or not is_instance_valid(_bars_box) or not is_instance_valid(_vslider):
		return
	var view_w := _list_viewport.size.x
	var view_h := _list_viewport.size.y
	if view_w <= 2.0 or view_h <= 2.0:
		return
	var min_sz := _bars_box.get_combined_minimum_size()
	var total_h := maxf(view_h, min_sz.y)
	_bars_box.size = Vector2(view_w, total_h)
	var max_scroll := maxf(0.0, total_h - view_h)
	_vslider.max_value = maxf(1.0, max_scroll)
	_vslider.editable = max_scroll > 1.0
	_apply_scroll_y(_scroll_y if _vslider.editable else 0.0)

func _open_help_for_mode(mode_id: String) -> void:
	if mode_id == "dual_2v2":
		_help_title_lbl.text = "%s · %s" % [I18n.t("brawl_dual_title"), I18n.t("brawl_help_title")]
		_help_body_lbl.text = I18n.t("brawl_dual_desc")
		_help_panel.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_CYAN, Color("#0b1224", 0.98), 2, 14))
	else:
		_help_title_lbl.text = "%s · %s" % [I18n.t("brawl_duel_title"), I18n.t("brawl_help_title")]
		_help_body_lbl.text = I18n.t("brawl_duel_desc")
		_help_panel.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_MAGENTA, Color("#140d24", 0.98), 2, 14))
	_help_close_btn.text = I18n.t("menu_close")
	_help_overlay.visible = true

func _cycle_char_id(cur: String) -> String:
	var ids: Array[String] = [""]
	for p in CharacterRegistry.all():
		if p.id != Settings.selected_character_id:
			ids.append(p.id)
	var idx := ids.find(cur)
	return ids[(idx + 1) % ids.size()]

func _char_label(cid: String) -> String:
	if cid == "":
		return I18n.t("brawl_random")
	var p := CharacterRegistry.resolve_character(cid, Settings.get_character_skin(cid))
	return p.get_display_name()

func refresh() -> void:
	_title_lbl.text = I18n.t("brawl_title")
	_sub_lbl.text = I18n.t("brawl_subtitle")

	_dual_title_lbl.text = I18n.t("brawl_dual_title")
	_dual_sub_lbl.text = I18n.t("brawl_dual_sub")
	_duel_title_lbl.text = I18n.t("brawl_duel_title")
	_duel_sub_lbl.text = I18n.t("brawl_duel_sub")

	_ally_lbl.text = I18n.t("brawl_ally_lbl") + ":"
	_foe_lbl.text = I18n.t("brawl_foe_lbl") + ":"
	_ally_btn.text = _char_label(_ally_char_id)
	_foe_btn.text = _char_label(_foe_char_id)
	_ally_row.visible = (_selected_mode == "dual_2v2")
	_foe_row.visible = (_selected_mode == "duel_1v1")

	_start_btn.text = I18n.t("brawl_start")
	_close_btn.text = I18n.t("menu_close")
	_help_close_btn.text = I18n.t("menu_close")
	_update_card_styles()

func _update_card_styles() -> void:
	var dual_sel := (_selected_mode == "dual_2v2")
	var duel_sel := (_selected_mode == "duel_1v1")

	_dual_card.add_theme_stylebox_override("normal", NeonStyle.panel(NeonStyle.NEON_CYAN if dual_sel else Color("#2b4266"), Color("#112b49", 0.95) if dual_sel else Color("#0d182d", 0.90), 3 if dual_sel else 1, 6))
	_dual_card.add_theme_stylebox_override("hover", NeonStyle.panel(NeonStyle.NEON_CYAN, Color("#15365c", 0.96), 2, 6))
	_dual_card.add_theme_stylebox_override("pressed", NeonStyle.panel(NeonStyle.NEON_CYAN, Color("#183e69", 0.98), 3, 6))

	_duel_card.add_theme_stylebox_override("normal", NeonStyle.panel(NeonStyle.NEON_MAGENTA if duel_sel else Color("#4a2d61"), Color("#2c1242", 0.95) if duel_sel else Color("#180d29", 0.90), 3 if duel_sel else 1, 6))
	_duel_card.add_theme_stylebox_override("hover", NeonStyle.panel(NeonStyle.NEON_MAGENTA, Color("#371754", 0.96), 2, 6))
	_duel_card.add_theme_stylebox_override("pressed", NeonStyle.panel(NeonStyle.NEON_MAGENTA, Color("#411b63", 0.98), 3, 6))

func _on_start_pressed() -> void:
	SfxManager.play("riichi")
	var chosen := _ally_char_id if _selected_mode == "dual_2v2" else _foe_char_id
	var accent := NeonStyle.NEON_CYAN if _selected_mode == "dual_2v2" else NeonStyle.NEON_MAGENTA
	GameSession.sync_from_settings_for_brawl(_selected_mode, chosen)
	close_modal()
	mode_started.emit(_selected_mode)
	SceneTransition.transition_to("res://src/scenes/table_scene.tscn", accent)
