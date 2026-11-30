class_name NeonStyle
extends RefCounted
## Pixel-crisp Neon Mahjong Parlor UI StyleBox and button helpers.
## All font sizes strictly use integer multiples of Ark Pixel 12px (12, 24, 36).

const BG_DARK := Color("#0c1220")
const BG_PANEL := Color("#10182b")
const BG_PANEL_ALT := Color("#162138")
const FELT_DARK := Color("#134234")
const FELT_MID := Color("#1a5846")
const WOOD_DARK := Color("#2e1812")
const WOOD_MID := Color("#4b261b")
const NEON_CYAN := Color("#38e8ff")
const NEON_AMBER := Color("#ffb84d")
const NEON_MAGENTA := Color("#ff62c8")
const NEON_CRIMSON := Color("#ff3b5c")
const NEON_GREEN := Color("#3de896")
const TEXT_MAIN := Color("#f4f6fb")
const TEXT_DIM := Color("#8ea2c0")

static func snap_font_size(size: int) -> int:
	if size >= 30:
		return 36
	if size >= 18:
		return 24
	return 12

static func panel(border_color: Color = NEON_CYAN, bg: Color = BG_PANEL, border_w: int = 2, pad: int = 6) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border_color
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(2)
	sb.content_margin_left = pad
	sb.content_margin_right = pad
	sb.content_margin_top = pad
	sb.content_margin_bottom = pad
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	sb.shadow_size = 2
	sb.shadow_offset = Vector2(0, 2)
	return sb

static func make_button(text: String, accent: Color = NEON_CYAN, min_size: Vector2 = Vector2(72, 26), font_size: int = 12) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = min_size
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	apply_button_style(btn, accent, font_size)
	return btn

static func apply_button_style(btn: Button, accent: Color, font_size: int = 12) -> void:
	var fs := snap_font_size(font_size)
	var normal := panel(accent, Color(accent.r * 0.14 + 0.05, accent.g * 0.14 + 0.06, accent.b * 0.14 + 0.10, 0.96), 2, 4)
	var hover := panel(accent.lightened(0.25), Color(accent.r * 0.28 + 0.07, accent.g * 0.28 + 0.08, accent.b * 0.28 + 0.12, 0.98), 2, 4)
	var pressed := panel(Color.WHITE, Color(accent.r * 0.42, accent.g * 0.42, accent.b * 0.42, 1.0), 2, 4)
	var disabled := panel(Color("#3a4559"), Color("#121722", 0.7), 1, 4)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", disabled)
	btn.add_theme_color_override("font_color", TEXT_MAIN)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", Color.WHITE)
	btn.add_theme_color_override("font_disabled_color", Color("#56647a"))
	btn.add_theme_font_size_override("font_size", fs)

static func apply_label(lbl: Label, size: int = 12, color: Color = TEXT_MAIN) -> void:
	lbl.add_theme_font_size_override("font_size", snap_font_size(size))
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.65))
	lbl.add_theme_constant_override("shadow_offset_x", 1)
	lbl.add_theme_constant_override("shadow_offset_y", 1)
