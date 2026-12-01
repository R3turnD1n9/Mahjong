class_name CharacterSelectModal
extends ColorRect
## Dedicated Character Selection modal triggered from the redesigned Title Screen.
## Preserves full half-body animated portrait (natural blinking + signature animations),
## voice preview, accent VFX burst, and zero-code CharacterRegistry extensibility.

signal character_confirmed(char_id: String)

var _selected_char_id: String = "tsumugi"
var _panel: PanelContainer
var _title_lbl: Label
var _portrait_frame: PanelContainer
var _portrait_rect: AnimatedPortrait
var _char_name_lbl: Label
var _char_title_lbl: Label
var _char_bio_lbl: Label
var _char_cards_box: HBoxContainer
var _char_buttons: Dictionary = {}
var _confirm_btn: Button
var _close_btn: Button
var _vfx_target: VfxOverlay = null

func _ready() -> void:
	color = Color(0.03, 0.05, 0.10, 0.84)
	size = Vector2(960, 540)
	visible = false
	_build_ui()

func set_vfx_overlay(vfx: VfxOverlay) -> void:
	_vfx_target = vfx

func open_modal(current_char_id: String) -> void:
	_selected_char_id = current_char_id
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
	_panel.position = Vector2(120, 34)
	_panel.size = Vector2(720, 472)
	_panel.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_MAGENTA, Color("#0d1526", 0.98), 2, 12))
	add_child(_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	_panel.add_child(vb)

	_title_lbl = Label.new()
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	NeonStyle.apply_label(_title_lbl, 24, NeonStyle.NEON_MAGENTA)
	vb.add_child(_title_lbl)

	# Upper showcase: Animated half-body portrait + Name / Title / Bio / Accent tiles
	var detail_row := HBoxContainer.new()
	detail_row.add_theme_constant_override("separation", 14)
	detail_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(detail_row)

	_portrait_frame = PanelContainer.new()
	_portrait_frame.custom_minimum_size = Vector2(174, 294)
	_portrait_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_portrait_frame.clip_contents = true
	_portrait_frame.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_AMBER, Color("#0b101d"), 2, 4))
	detail_row.add_child(_portrait_frame)

	_portrait_rect = AnimatedPortrait.new()
	_portrait_rect.custom_minimum_size = Vector2(166, 286)
	_portrait_rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_portrait_rect.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_portrait_frame.add_child(_portrait_rect)

	var info_box := VBoxContainer.new()
	info_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_box.add_theme_constant_override("separation", 8)
	detail_row.add_child(info_box)

	_char_name_lbl = Label.new()
	NeonStyle.apply_label(_char_name_lbl, 24, NeonStyle.NEON_AMBER)
	info_box.add_child(_char_name_lbl)

	_char_title_lbl = Label.new()
	NeonStyle.apply_label(_char_title_lbl, 12, NeonStyle.NEON_CYAN)
	info_box.add_child(_char_title_lbl)

	var sep := HSeparator.new()
	info_box.add_child(sep)

	_char_bio_lbl = Label.new()
	_char_bio_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_char_bio_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	NeonStyle.apply_label(_char_bio_lbl, 12, NeonStyle.TEXT_MAIN)
	info_box.add_child(_char_bio_lbl)

	var dec_row := HBoxContainer.new()
	dec_row.add_theme_constant_override("separation", 4)
	info_box.add_child(dec_row)
	for code: String in ["0m", "0p", "0s", "1z", "6z", "7z"]:
		var tr := TextureRect.new()
		tr.texture = TileAtlas.get_hand_tex_by_code(code)
		tr.custom_minimum_size = Vector2(28, 39)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		dec_row.add_child(tr)

	# Bottom character cards carousel (extensible via CharacterRegistry)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 88)
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)

	_char_cards_box = HBoxContainer.new()
	_char_cards_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_char_cards_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_char_cards_box.add_theme_constant_override("separation", 10)
	scroll.add_child(_char_cards_box)

	for prof in CharacterRegistry.get_all_characters():
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(118, 80)
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var bvb := VBoxContainer.new()
		bvb.alignment = BoxContainer.ALIGNMENT_CENTER
		bvb.set_anchors_preset(Control.PRESET_FULL_RECT)
		bvb.add_theme_constant_override("separation", 2)
		bvb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(bvb)

		var av := TextureRect.new()
		av.texture = prof.get_avatar("neutral")
		av.custom_minimum_size = Vector2(52, 52)
		av.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		av.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		av.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		av.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bvb.add_child(av)

		var nlbl := Label.new()
		nlbl.name = "NameLbl"
		nlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nlbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		NeonStyle.apply_label(nlbl, 12, Color.WHITE)
		bvb.add_child(nlbl)

		var cid := prof.id
		btn.pressed.connect(func():
			SfxManager.play("clack")
			_selected_char_id = cid
			_apply_selection()
			_play_select_fx(cid)
			character_confirmed.emit(cid)
		)
		_char_cards_box.add_child(btn)
		_char_buttons[cid] = btn

	# Footer action bar
	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	foot.add_theme_constant_override("separation", 14)
	vb.add_child(foot)

	_confirm_btn = NeonStyle.make_button("", NeonStyle.NEON_AMBER, Vector2(180, 32), 12)
	_confirm_btn.pressed.connect(func():
		SfxManager.play("clack")
		character_confirmed.emit(_selected_char_id)
		close_modal()
	)
	foot.add_child(_confirm_btn)

	_close_btn = NeonStyle.make_button("", NeonStyle.NEON_CYAN, Vector2(110, 32), 12)
	_close_btn.pressed.connect(func():
		SfxManager.play("hover")
		close_modal()
	)
	foot.add_child(_close_btn)

func refresh() -> void:
	theme = I18n.get_theme()
	_title_lbl.text = I18n.t("char_modal_title")
	_confirm_btn.text = I18n.t("char_confirm")
	_close_btn.text = I18n.t("menu_close")
	for cid in _char_buttons.keys():
		var prof := CharacterRegistry.get_character(cid)
		if prof != null:
			var nlbl: Label = _char_buttons[cid].find_child("NameLbl", true, false)
			if nlbl != null:
				nlbl.text = prof.get_display_name()
	_apply_selection()

func _apply_selection() -> void:
	var prof := CharacterRegistry.get_character(_selected_char_id)
	if prof == null:
		prof = CharacterRegistry.get_default_character()
	if prof != null:
		var changed := (_portrait_rect.profile != prof)
		if changed:
			_portrait_rect.setup(prof, "half")
		_portrait_frame.add_theme_stylebox_override("panel", NeonStyle.panel(prof.accent_color, Color("#0b101d"), 2, 4))
		_char_name_lbl.text = prof.get_display_name()
		_char_name_lbl.add_theme_color_override("font_color", prof.accent_color)
		_char_title_lbl.text = prof.get_title()
		_char_bio_lbl.text = prof.get_bio()

	for cid in _char_buttons.keys():
		var p := CharacterRegistry.get_character(cid)
		var col := p.accent_color if (cid == _selected_char_id and p != null) else Color("#334466")
		var bg := Color("#1c2742") if cid == _selected_char_id else Color("#10182b")
		var btn: Button = _char_buttons[cid]
		btn.add_theme_stylebox_override("normal", NeonStyle.panel(col, bg, 2 if cid == _selected_char_id else 1, 4))
		btn.add_theme_stylebox_override("hover", NeonStyle.panel(col.lightened(0.25), bg.lightened(0.08), 2, 4))
		btn.add_theme_stylebox_override("pressed", NeonStyle.panel(col, bg.darkened(0.1), 2, 4))

func _play_select_fx(char_id: String) -> void:
	var prof := CharacterRegistry.get_character(char_id)
	if prof == null:
		return
	var voices: Array[String] = ["riichi", "tsumo", "pon", "ron"]
	for vk in voices:
		if prof.get_voice(vk) != null:
			SfxManager.play_voice(prof, vk)
			break
	_portrait_rect.trigger_action()
	if _vfx_target != null:
		_vfx_target.spawn_burst(Vector2(240, 220), prof.accent_color, 18)
