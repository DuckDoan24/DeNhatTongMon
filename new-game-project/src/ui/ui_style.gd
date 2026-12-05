class_name UiStyle
extends RefCounted

# Nguồn duy nhất cho màu, nút, khung. Mọi file UI nên lấy từ đây.
# Thiếu ảnh nào thì phần đó tự dùng lại kiểu vẽ bằng code, nên bật USE_TEXTURES sớm cũng không lỗi.
const USE_TEXTURES := true

# =====================================================================
# KHỐI CẦN CHỈNH: màu và số đo ảnh.
# Nếu bạn đã chỉnh màu hoặc số ở bản cũ thì chép lại vào các dòng dưới đây.
# =====================================================================

# ---------- Bảng màu nền ----------
const INK := Color("#F1E6CF")
const INK2 := Color("#1E1E24")
const PAPER := Color("#F1E6CF")
const PAPER_DARK := Color("#D9CBAE")
const GOLD := Color("#C9A227")
const MIST := Color("#8B9199")
const CARD := Color("#FBF4E4")              # nền thẻ, nút thường (kiểu vẽ bằng code)
const CARD_HOVER := Color("#FFFFFF")
const HIGHLIGHT := Color("#EBD98F")
const HIGHLIGHT_HOVER := Color("#F6E7A8")
const DANGER := Color("#C0392B")
const SUCCESS := Color("#2E7D32")
const HP := Color("#2F8F7B")
const ENERGY := Color("#3E6D8E")
const SLOT_BG := Color("#0F2D31")           # nền ô vuông / hàng danh sách khi chưa có ảnh riêng
const SLOT_BORDER := Color("#C9A227")

# ---------- Màu chữ ----------
const TEXT := PAPER
const TEXT_MUTED := MIST
const TEXT_LIGHT := Color("#FFFFFF")
const TEXT_OUTLINE := INK
const TEXT_DANGER := DANGER
const TEXT_SUCCESS := SUCCESS

# ---------- Số đo ảnh (đơn vị px TRÊN ẢNH GỐC, thứ tự: trái, trên, phải, dưới) ----------
# "margin": phần viền KHÔNG bị kéo giãn. Phải phủ hết họa tiết/cánh ở mép ảnh.
# "pad": lề chữ bên trong. Nên bằng khoảng margin để chữ không đè lên họa tiết.
const BTN_CFG := {
	# Nút thường (ảnh btn_*.png): nút dài có cánh ở hai đầu.
	"btn": {"margin": Vector4(48, 14, 48, 14), "pad": Vector4(56, 20, 56, 20)},
	# Ô vuông (ảnh slot_*.png): ô chọn đệ tử, công pháp.
	"slot": {"margin": Vector4(16, 16, 16, 16), "pad": Vector4(8, 8, 8, 8)},
	# Hàng trong danh sách chọn (ảnh row_*.png).
	"row": {"margin": Vector4(20, 8, 20, 8), "pad": Vector4(12, 6, 12, 6)},
}

# Khung cửa sổ (panel.png). Viền TRÊN phải lớn hơn vị trí đường kẻ tiêu đề trong ảnh (cộng thêm vài px)
# thì đường kẻ không bị kéo giãn, và chữ tiêu đề tự nằm dưới đường kẻ đó.
const PANEL_MARGINS := Vector4(32, 64, 32, 32)
const CARD_MARGIN := 16.0
const BAR_MARGIN := 16.0

# =====================================================================

const ART_DIR := "res://assets/ui/%s_%s.png"        # ví dụ btn_normal.png, slot_hover.png
const PANEL_PATH := "res://assets/ui/panel.png"
const CARD_PATH := "res://assets/ui/card.png"
const BAR_PATH := "res://assets/ui/bar.png"
const FONT_PATH := "res://assets/fonts/ui.ttf"

# Biến thể màu của nút thường: chưa có ảnh riêng btn_<biến thể>_<state>.png thì phủ màu lên ảnh thường
const VARIANT_TINT := {
	"": Color(1, 1, 1),
	"primary": Color(1.0, 0.90, 0.55),
	"selected": Color(1.0, 0.90, 0.55),
	"danger": Color(1.0, 0.62, 0.58),
}
const STATE_TINT := {
	"normal": Color(1, 1, 1),
	"hover": Color(1.12, 1.10, 1.0),
	"pressed": Color(0.82, 0.80, 0.78),
	"disabled": Color(0.65, 0.65, 0.65, 0.9),
}
const STATES := ["normal", "hover", "pressed", "disabled"]


# ---------- StyleBox cơ bản ----------

static func flat(bg: Color, border: Color, width: int, radius: int = 6) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	return s


# Ảnh 9-slice với viền đều bốn phía
static func tex(path: String, margin: float = 16.0) -> StyleBoxTexture:
	var s := StyleBoxTexture.new()
	s.texture = load(path)
	s.set_texture_margin_all(margin)
	return s


# Ảnh 9-slice với viền riêng từng cạnh (trái, trên, phải, dưới)
static func tex_v(path: String, m: Vector4) -> StyleBoxTexture:
	var s := StyleBoxTexture.new()
	s.texture = load(path)
	s.texture_margin_left = m.x
	s.texture_margin_top = m.y
	s.texture_margin_right = m.z
	s.texture_margin_bottom = m.w
	return s


static func has_tex(path: String) -> bool:
	return USE_TEXTURES and ResourceLoader.exists(path)


static func _pad(s: StyleBox, p: Vector4) -> void:
	s.content_margin_left = p.x
	s.content_margin_top = p.y
	s.content_margin_right = p.z
	s.content_margin_bottom = p.w


# ---------- Khung ----------

static func panel() -> StyleBox:
	if has_tex(PANEL_PATH):
		return tex_v(PANEL_PATH, PANEL_MARGINS)     # content margin tự bằng viền, chữ nằm dưới đường kẻ tiêu đề
	return flat(PAPER, INK, 4, 8)


# Lề trong thêm cho MarginContainer của cửa sổ: khung ảnh đã có sẵn lề nên chỉ cần ít
static func window_pad() -> int:
	return 8 if has_tex(PANEL_PATH) else 24


static func info_box() -> StyleBox:
	if has_tex(CARD_PATH):
		return tex(CARD_PATH, CARD_MARGIN)
	return flat(CARD, INK, 3, 6)


static func bar_panel() -> StyleBox:
	if has_tex(BAR_PATH):
		return tex(BAR_PATH, BAR_MARGIN)
	return flat(PAPER, INK, 3, 0)


# ---------- Nút ----------

# Hình dạng quyết định ảnh và số đo: "slot", "row" hoặc "btn" (mọi biến thể màu dùng hình dạng btn)
static func _shape_of(variant: String) -> String:
	return variant if variant == "slot" or variant == "row" else "btn"


static func _art(shape_name: String, state: String) -> String:
	return ART_DIR % [shape_name, state]


static func _has_button_art(variant: String) -> bool:
	var shape := _shape_of(variant)
	if has_tex(_art(shape, "normal")):
		return true
	return shape == "btn" and variant != "" and has_tex(_art("btn_" + variant, "normal"))


# Thứ tự tìm ảnh:
# 1) <hình>_<biến thể>_<state>  2) <hình>_<biến thể>_normal (phủ màu state)
# 3) <hình>_<state> (phủ màu biến thể)  4) <hình>_normal (phủ cả hai)
static func button_box(state: String, variant: String = "") -> StyleBoxTexture:
	var shape := _shape_of(variant)
	var cfg: Dictionary = BTN_CFG[shape]
	var tint: Color = VARIANT_TINT.get(variant, Color(1, 1, 1))
	var vname := "btn_" + variant if shape == "btn" and variant != "" else ""
	var path := ""
	var color := Color(1, 1, 1)
	if vname != "" and has_tex(_art(vname, state)):
		path = _art(vname, state)
	elif vname != "" and has_tex(_art(vname, "normal")):
		path = _art(vname, "normal")
		color = STATE_TINT[state]
	elif has_tex(_art(shape, state)):
		path = _art(shape, state)
		color = tint
	else:
		path = _art(shape, "normal")
		color = tint * STATE_TINT[state]
	var s := tex_v(path, cfg["margin"])
	_pad(s, cfg["pad"])
	s.modulate_color = color
	return s


# Kiểu vẽ bằng code (khi chưa có ảnh)
static func button_flat(state: String, variant: String = "") -> StyleBoxFlat:
	if variant == "slot" or variant == "row":
		var bg := SLOT_BG
		var border := SLOT_BORDER
		var width := 3 if variant == "slot" else 2
		match state:
			"hover":
				bg = SLOT_BG.lightened(0.12)
				border = HIGHLIGHT
			"pressed":
				bg = SLOT_BG.darkened(0.2)
				border = HIGHLIGHT
			"disabled":
				bg = SLOT_BG.darkened(0.25)
				border = MIST
				width = 2
		var f := flat(bg, border, width, 8 if variant == "slot" else 4)
		_pad(f, BTN_CFG[variant]["pad"])
		return f

	var base_bg := CARD
	var base_border := INK
	var w := 3
	var accent := variant == "primary" or variant == "selected"
	if accent:
		base_bg = HIGHLIGHT
		base_border = GOLD
		w = 5
	elif variant == "danger":
		base_bg = Color("#F2D0CB")
		base_border = DANGER
	match state:
		"hover":
			base_bg = HIGHLIGHT_HOVER if accent else CARD_HOVER
			base_border = DANGER if variant == "danger" else GOLD
		"pressed":
			base_bg = HIGHLIGHT
			base_border = DANGER if variant == "danger" else GOLD
			w += 1
		"disabled":
			base_bg = PAPER_DARK
			base_border = MIST
			w = 2
	var g := flat(base_bg, base_border, w)
	_pad(g, BTN_CFG["btn"]["pad"] * 0.4)
	return g


static func button_style(state: String, variant: String = "") -> StyleBox:
	if _has_button_art(variant):
		return button_box(state, variant)
	return button_flat(state, variant)


# Áp đủ 4 trạng thái. variant: "", "primary", "danger", "selected", "slot", "row".
static func apply_button(b: Button, variant: String = "") -> void:
	for state in STATES:
		b.add_theme_stylebox_override(state, button_style(state, variant))
	b.add_theme_color_override("font_color", TEXT)
	b.add_theme_color_override("font_hover_color", TEXT)
	b.add_theme_color_override("font_pressed_color", TEXT)
	b.add_theme_color_override("font_disabled_color", TEXT_MUTED)


static func edit_style(focused: bool) -> StyleBoxFlat:
	var s := flat(Color(1, 1, 1, 0.55), INK if focused else MIST, 2, 4)
	s.content_margin_left = 12
	s.content_margin_right = 12
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s
