class_name GuideModal
extends ColorRect
## Illustrated 6-page Riichi Mahjong Game Guide modal with left/right pagination,
## real in-game screenshots, live Hi-Bit pixel tile diagrams, and 4-language support.

const TOTAL_PAGES := 6

var current_page: int = 0

var _panel: PanelContainer
var _title_lbl: Label
var _page_title_lbl: Label
var _page_num_lbl: Label
var _visual_slot: Control
var _body_lbl: Label
var _prev_btn: Button
var _next_btn: Button
var _close_btn: Button
var _dot_btns: Array[Button] = []

var _tex_table: Texture2D = null
var _tex_result: Texture2D = null

func _ready() -> void:
	color = Color(0.03, 0.05, 0.10, 0.82)
	size = Vector2(960, 540)
	visible = false
	_tex_table = _load_img("res://assets/ui/guide/guide_table.png")
	_tex_result = _load_img("res://assets/ui/guide/guide_result.png")
	_build_shell()

func _load_img(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var r = load(path)
		if r is Texture2D:
			return r
	var abs_p := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(abs_p):
		var img := Image.load_from_file(abs_p)
		if img != null:
			return ImageTexture.create_from_image(img)
	return null

func open_guide(page_idx: int = 0) -> void:
	current_page = clampi(page_idx, 0, TOTAL_PAGES - 1)
	visible = true
	refresh()

func close_guide() -> void:
	visible = false

func next_page() -> void:
	if current_page < TOTAL_PAGES - 1:
		current_page += 1
		SfxManager.play("clack")
		refresh()

func prev_page() -> void:
	if current_page > 0:
		current_page -= 1
		SfxManager.play("clack")
		refresh()

func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_RIGHT:
			next_page()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_LEFT:
			prev_page()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_ESCAPE:
			close_guide()
			get_viewport().set_input_as_handled()

func _build_shell() -> void:
	_panel = PanelContainer.new()
	_panel.position = Vector2(84, 34)
	_panel.size = Vector2(792, 472)
	_panel.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_AMBER, Color("#0d1526", 0.98), 2, 12))
	add_child(_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	_panel.add_child(vb)

	# Modal Header
	_title_lbl = Label.new()
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	NeonStyle.apply_label(_title_lbl, 24, NeonStyle.NEON_AMBER)
	vb.add_child(_title_lbl)

	# Sub-header: page title + page counter
	var sub_row := HBoxContainer.new()
	vb.add_child(sub_row)

	_page_title_lbl = Label.new()
	_page_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	NeonStyle.apply_label(_page_title_lbl, 12, NeonStyle.NEON_CYAN)
	sub_row.add_child(_page_title_lbl)

	_page_num_lbl = Label.new()
	NeonStyle.apply_label(_page_num_lbl, 12, NeonStyle.NEON_MAGENTA)
	sub_row.add_child(_page_num_lbl)

	# Illustrated visual showcase frame
	var vis_frame := PanelContainer.new()
	vis_frame.custom_minimum_size = Vector2(0, 212)
	vis_frame.add_theme_stylebox_override("panel", NeonStyle.panel(Color("#2a4268"), Color("#09101e", 0.96), 1, 6))
	vb.add_child(vis_frame)

	_visual_slot = CenterContainer.new()
	_visual_slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_visual_slot.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vis_frame.add_child(_visual_slot)

	# Body text card
	var body_card := PanelContainer.new()
	body_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_card.add_theme_stylebox_override("panel", NeonStyle.panel(Color("#223454"), Color("#111b30", 0.95), 1, 8))
	vb.add_child(body_card)

	_body_lbl = Label.new()
	_body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body_lbl.add_theme_constant_override("line_spacing", 4)
	NeonStyle.apply_label(_body_lbl, 12, NeonStyle.TEXT_MAIN)
	body_card.add_child(_body_lbl)

	# Bottom navigation bar: Prev | Page Dots 1..6 | Close | Next
	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 8)
	vb.add_child(nav)

	_prev_btn = NeonStyle.make_button("", NeonStyle.NEON_CYAN, Vector2(114, 30), 12)
	_prev_btn.pressed.connect(prev_page)
	nav.add_child(_prev_btn)

	var dots_row := HBoxContainer.new()
	dots_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dots_row.alignment = BoxContainer.ALIGNMENT_CENTER
	dots_row.add_theme_constant_override("separation", 6)
	nav.add_child(dots_row)

	_dot_btns.clear()
	for i in range(TOTAL_PAGES):
		var db := NeonStyle.make_button(str(i + 1), NeonStyle.NEON_CYAN, Vector2(28, 26), 12)
		var cap_i := i
		db.pressed.connect(func():
			SfxManager.play("hover")
			current_page = cap_i
			refresh()
		)
		dots_row.add_child(db)
		_dot_btns.append(db)

	_close_btn = NeonStyle.make_button("", NeonStyle.NEON_CRIMSON, Vector2(84, 30), 12)
	_close_btn.pressed.connect(func():
		SfxManager.play("hover")
		close_guide()
	)
	nav.add_child(_close_btn)

	_next_btn = NeonStyle.make_button("", NeonStyle.NEON_AMBER, Vector2(114, 30), 12)
	_next_btn.pressed.connect(next_page)
	nav.add_child(_next_btn)

func refresh() -> void:
	theme = I18n.get_theme()
	var pnum := current_page + 1
	_title_lbl.text = I18n.t("guide_title")
	_page_title_lbl.text = I18n.t("guide_p%d_title" % pnum)
	_page_num_lbl.text = I18n.t("guide_page_fmt", {"cur": pnum, "total": TOTAL_PAGES})
	_body_lbl.text = I18n.t("guide_p%d_body" % pnum)
	_prev_btn.text = I18n.t("guide_prev")
	_next_btn.text = I18n.t("guide_next")
	_close_btn.text = I18n.t("menu_close")

	_prev_btn.disabled = (current_page <= 0)
	_next_btn.disabled = (current_page >= TOTAL_PAGES - 1)

	for i in range(_dot_btns.size()):
		var active := (i == current_page)
		NeonStyle.apply_button_style(_dot_btns[i], NeonStyle.NEON_AMBER if active else Color("#3a4966"), 12)

	for c in _visual_slot.get_children():
		c.queue_free()

	match current_page:
		0: _build_visual_p1_table()
		1: _build_visual_p2_tiles()
		2: _build_visual_p3_structure()
		3: _build_visual_p4_calls_riichi()
		4: _build_visual_p5_yaku()
		5: _build_visual_p6_dora_result()

func _make_tile(code: String, sz: Vector2 = Vector2(26, 36), rot_deg: float = 0.0) -> Control:
	var tr := TextureRect.new()
	tr.texture = TileAtlas.get_table_tex_by_code(code)
	tr.custom_minimum_size = sz
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if rot_deg != 0.0:
		var wrap := Control.new()
		wrap.custom_minimum_size = Vector2(sz.y, sz.y)
		tr.position = Vector2((sz.y - sz.x) * 0.5, 0.0)
		tr.size = sz
		tr.pivot_offset = sz * 0.5
		tr.rotation_degrees = rot_deg
		wrap.add_child(tr)
		return wrap
	return tr

func _make_tile_group(title: String, codes: Array, accent: Color, tile_sz: Vector2 = Vector2(24, 34)) -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", NeonStyle.panel(accent, Color("#111b30", 0.94), 1, 5))
	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 4)
	card.add_child(vb)

	var lbl := Label.new()
	lbl.text = title
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	NeonStyle.apply_label(lbl, 12, accent)
	vb.add_child(lbl)

	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 2)
	for code in codes:
		hb.add_child(_make_tile(str(code), tile_sz))
	vb.add_child(hb)
	return card

# === PAGE 1: Real in-game table overview screenshot ===
func _build_visual_p1_table() -> void:
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_CYAN, Color("#070b14"), 2, 2))
	var tr := TextureRect.new()
	tr.texture = _tex_table
	tr.custom_minimum_size = Vector2(342, 192)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	frame.add_child(tr)
	_visual_slot.add_child(frame)

# === PAGE 2: All 34 tile types + Red Fives ===
func _build_visual_p2_tiles() -> void:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 5)
	_visual_slot.add_child(vb)

	var rows := [
		{"key": "guide_suit_m", "col": NeonStyle.NEON_AMBER, "codes": ["1m","2m","3m","4m","5m","0m","6m","7m","8m","9m"]},
		{"key": "guide_suit_p", "col": NeonStyle.NEON_CYAN, "codes": ["1p","2p","3p","4p","5p","0p","6p","7p","8p","9p"]},
		{"key": "guide_suit_s", "col": NeonStyle.NEON_GREEN, "codes": ["1s","2s","3s","4s","5s","0s","6s","7s","8s","9s"]},
		{"key": "guide_suit_z", "col": NeonStyle.NEON_MAGENTA, "codes": ["1z","2z","3z","4z","5z","6z","7z"]},
	]
	for r in rows:
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 4)
		var l := Label.new()
		l.text = I18n.t(r["key"])
		l.custom_minimum_size = Vector2(56, 0)
		NeonStyle.apply_label(l, 12, r["col"])
		hb.add_child(l)
		for code in r["codes"]:
			hb.add_child(_make_tile(code, Vector2(26, 36)))
		vb.add_child(hb)

# === PAGE 3: 4 Melds + 1 Pair + Special shapes ===
func _build_visual_p3_structure() -> void:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	_visual_slot.add_child(vb)

	var row1 := HBoxContainer.new()
	row1.alignment = BoxContainer.ALIGNMENT_CENTER
	row1.add_theme_constant_override("separation", 6)
	row1.add_child(_make_tile_group(I18n.t("guide_lbl_seq"), ["2m","3m","4m"], NeonStyle.NEON_CYAN, Vector2(24, 34)))
	row1.add_child(_make_tile_group(I18n.t("guide_lbl_trip"), ["5p","5p","0p"], NeonStyle.NEON_AMBER, Vector2(24, 34)))
	row1.add_child(_make_tile_group(I18n.t("guide_lbl_seq"), ["6s","7s","8s"], NeonStyle.NEON_CYAN, Vector2(24, 34)))
	row1.add_child(_make_tile_group(I18n.t("guide_lbl_trip"), ["7z","7z","7z"], NeonStyle.NEON_AMBER, Vector2(24, 34)))
	row1.add_child(_make_tile_group(I18n.t("guide_lbl_pair"), ["1z","1z"], NeonStyle.NEON_MAGENTA, Vector2(24, 34)))
	vb.add_child(row1)

	var row2 := HBoxContainer.new()
	row2.alignment = BoxContainer.ALIGNMENT_CENTER
	row2.add_theme_constant_override("separation", 10)
	row2.add_child(_make_tile_group(I18n.t("yaku_chiitoitsu"), ["1m","1m","4p","4p","7s","7s","1z","1z","2z","2z","5z","5z","7z","7z"], NeonStyle.NEON_GREEN, Vector2(20, 28)))
	row2.add_child(_make_tile_group(I18n.t("yaku_kokushi"), ["1m","9m","1p","9p","1s","9s","1z","2z","3z","4z","5z","6z","7z","7z"], NeonStyle.NEON_CRIMSON, Vector2(20, 28)))
	vb.add_child(row2)

# === PAGE 4: Chi / Pon / Kan & Riichi ===
func _build_visual_p4_calls_riichi() -> void:
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 10)
	_visual_slot.add_child(hb)

	hb.add_child(_make_tile_group(I18n.t("act_chi"), ["4m","5m","6m"], NeonStyle.NEON_GREEN, Vector2(28, 38)))
	hb.add_child(_make_tile_group(I18n.t("act_pon"), ["6z","6z","6z"], NeonStyle.NEON_CYAN, Vector2(28, 38)))
	hb.add_child(_make_tile_group(I18n.t("act_kan"), ["9p","9p","9p","9p"], NeonStyle.NEON_MAGENTA, Vector2(26, 36)))

	# Special Riichi card showing Riichi stick + sideways discard tile
	var rcard := PanelContainer.new()
	rcard.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_AMBER, Color("#181f36", 0.96), 2, 8))
	var rvb := VBoxContainer.new()
	rvb.alignment = BoxContainer.ALIGNMENT_CENTER
	rvb.add_theme_constant_override("separation", 6)
	rcard.add_child(rvb)

	var rl := Label.new()
	rl.text = I18n.t("act_riichi") + "!"
	rl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	NeonStyle.apply_label(rl, 12, NeonStyle.NEON_AMBER)
	rvb.add_child(rl)

	var rrow := HBoxContainer.new()
	rrow.alignment = BoxContainer.ALIGNMENT_CENTER
	rrow.add_theme_constant_override("separation", 8)
	rrow.add_child(_make_tile("5m", Vector2(26, 36), 90.0))
	var st := TextureRect.new()
	st.texture = TileAtlas.get_riichi_stick_tex()
	st.custom_minimum_size = Vector2(76, 12)
	st.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	st.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	st.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rrow.add_child(st)
	rvb.add_child(rrow)

	var sl := Label.new()
	sl.text = I18n.t("guide_lbl_riichi_stick")
	sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	NeonStyle.apply_label(sl, 12, NeonStyle.TEXT_DIM)
	rvb.add_child(sl)
	hb.add_child(rcard)

# === PAGE 5: Top 5 Beginner Yaku Examples ===
func _build_visual_p5_yaku() -> void:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	_visual_slot.add_child(vb)

	var r1 := HBoxContainer.new()
	r1.alignment = BoxContainer.ALIGNMENT_CENTER
	r1.add_theme_constant_override("separation", 8)
	r1.add_child(_make_tile_group(I18n.t("yaku_tanyao") + " (1)", ["2m","3m","4m","4p","0p","6p","5s","6s","7s","7p","7p","7p","3p","3p"], NeonStyle.NEON_GREEN, Vector2(20, 28)))
	r1.add_child(_make_tile_group(I18n.t("guide_lbl_yakuhai"), ["5z","5z","5z","6z","6z","6z","7z","7z","7z"], NeonStyle.NEON_AMBER, Vector2(20, 28)))
	vb.add_child(r1)

	var r2 := HBoxContainer.new()
	r2.alignment = BoxContainer.ALIGNMENT_CENTER
	r2.add_theme_constant_override("separation", 8)
	r2.add_child(_make_tile_group(I18n.t("yaku_honitsu") + " (2-3)", ["1m","2m","3m","5m","6m","7m","8m","8m","8m","1z","1z","7z","7z","7z"], NeonStyle.NEON_CYAN, Vector2(22, 30)))
	vb.add_child(r2)

# === PAGE 6: Real Settlement Screenshot + Dora & Red-5 Example ===
func _build_visual_p6_dora_result() -> void:
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 14)
	_visual_slot.add_child(hb)

	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_AMBER, Color("#070b14"), 2, 2))
	var tr := TextureRect.new()
	tr.texture = _tex_result
	tr.custom_minimum_size = Vector2(314, 188)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	frame.add_child(tr)
	hb.add_child(frame)

	var right_col := VBoxContainer.new()
	right_col.alignment = BoxContainer.ALIGNMENT_CENTER
	right_col.add_theme_constant_override("separation", 10)
	hb.add_child(right_col)

	# Indicator -> Dora tile visual
	var dcard := PanelContainer.new()
	dcard.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_CYAN, Color("#111b30"), 1, 6))
	var dvb := VBoxContainer.new()
	dvb.alignment = BoxContainer.ALIGNMENT_CENTER
	dvb.add_theme_constant_override("separation", 4)
	dcard.add_child(dvb)
	var dl := Label.new()
	dl.text = I18n.t("guide_lbl_dora_ex")
	dl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	NeonStyle.apply_label(dl, 12, NeonStyle.NEON_CYAN)
	dvb.add_child(dl)
	var drow := HBoxContainer.new()
	drow.alignment = BoxContainer.ALIGNMENT_CENTER
	drow.add_theme_constant_override("separation", 6)
	drow.add_child(_make_tile("4m", Vector2(28, 38)))
	var arr := Label.new()
	arr.text = "→"
	NeonStyle.apply_label(arr, 24, NeonStyle.NEON_AMBER)
	drow.add_child(arr)
	drow.add_child(_make_tile("5m", Vector2(28, 38)))
	dvb.add_child(drow)
	right_col.add_child(dcard)

	right_col.add_child(_make_tile_group(I18n.t("yaku_aka_dora") + " (+1)", ["0m","0p","0s"], NeonStyle.NEON_CRIMSON, Vector2(28, 38)))
