class_name UiStyle1
extends RefCounted

# Đổi thành true khi đã có ảnh 9-slice trong assets/ui/
const USE_TEXTURES := false

const INK := Color("#1E1E24")
const PAPER := Color("#F1E6CF")
const PAPER_DARK := Color("#D9CBAE")
const GOLD := Color("#C9A227")
const MIST := Color("#8B9199")


static func flat(bg: Color, border: Color, width: int, radius: int = 6) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	return s


# Ảnh 9-slice: `margin` là độ rộng viền (px) không bị kéo giãn
static func tex(path: String, margin: float = 16.0) -> StyleBoxTexture:
	var s := StyleBoxTexture.new()
	s.texture = load(path)
	s.set_texture_margin_all(margin)
	return s


static func panel() -> StyleBox:
	if USE_TEXTURES:
		return tex("res://assets/ui/panel.png")
	return flat(PAPER, INK, 4, 8)


# Ô thông tin nhỏ (Tên, Linh thạch, Tháng)
static func info_box() -> StyleBox:
	return flat(Color("#FBF4E4"), INK, 3, 6)


# Áp đủ 4 trạng thái cho một nút
static func apply_button(b: Button) -> void:
	if USE_TEXTURES:
		b.add_theme_stylebox_override("normal", tex("res://assets/ui/btn_normal.png"))
		b.add_theme_stylebox_override("hover", tex("res://assets/ui/btn_hover.png"))
		b.add_theme_stylebox_override("pressed", tex("res://assets/ui/btn_pressed.png"))
		b.add_theme_stylebox_override("disabled", tex("res://assets/ui/btn_disabled.png"))
	else:
		b.add_theme_stylebox_override("normal", flat(Color("#FBF4E4"), INK, 3))
		b.add_theme_stylebox_override("hover", flat(Color("#FFFFFF"), GOLD, 3))
		b.add_theme_stylebox_override("pressed", flat(Color("#EBD98F"), GOLD, 4))
		b.add_theme_stylebox_override("disabled", flat(PAPER_DARK, MIST, 2))
	b.add_theme_color_override("font_color", INK)
	b.add_theme_color_override("font_hover_color", INK)
	b.add_theme_color_override("font_pressed_color", INK)
	b.add_theme_color_override("font_disabled_color", MIST)
