class_name UiStyle
extends RefCounted

# Nguồn duy nhất cho màu, nút, khung. Mọi file UI nên lấy từ đây.
# Bật USE_TEXTURES để dùng ảnh trong res://assets/ui/. Thiếu ảnh nào thì phần đó tự dùng lại
# kiểu vẽ bằng code, nên bật sớm cũng không lỗi.
const USE_TEXTURES := true

# ---------- Bảng màu nền ----------
const INK := Color("#1E1E24")
const PAPER := Color("#F1E6CF")
const PAPER_DARK := Color("#D9CBAE")
const GOLD := Color("#C9A227")
const MIST := Color("#8B9199")
const CARD := Color("#FBF4E4")              # nền thẻ, nút thường
const CARD_HOVER := Color("#FFFFFF")
const HIGHLIGHT := Color("#EBD98F")         # nền mục đang chọn, nút nhấn mạnh
const HIGHLIGHT_HOVER := Color("#F6E7A8")
const DANGER := Color("#C0392B")
const SUCCESS := Color("#2E7D32")
const HP := Color("#2F8F7B")
const ENERGY := Color("#3E6D8E")

# ---------- Màu chữ (đổi ở đây là đổi toàn game) ----------
const TEXT := PAPER                           # chữ chính
const TEXT_MUTED := MIST                    # chữ phụ, gợi ý, bị khóa
const TEXT_LIGHT := Color("#FFFFFF")        # chữ trên nền tối hoặc nền đỏ
const TEXT_OUTLINE := INK                   # viền chữ khi đặt trên thanh
const TEXT_DANGER := DANGER
const TEXT_SUCCESS := SUCCESS

# ---------- Đường dẫn và thông số ảnh ----------
const BTN_PATH := "res://assets/ui/button/btn_%s.png"     # btn_normal, btn_hover, btn_pressed, btn_disabled
const PANEL_PATH := "res://assets/ui/panel/panel.png"    # khung cửa sổ
const CARD_PATH := "res://assets/ui/card/card.png"      # thẻ / ô thông tin
const BAR_PATH := "res://assets/ui/bar/bar.png"        # thanh dưới (HUD chiến đấu, thanh triển khai)
const FONT_PATH := "res://assets/font/ui.ttf"     # font chung (tùy chọn)

const BTN_MARGIN := 20.0                 # độ dày viền ảnh nút (không bị kéo giãn)
const BTN_PAD := Vector2(45.0, 25.0)      # lề chữ trong nút: ngang, dọc
const PANEL_MARGIN := 32.0
const CARD_MARGIN := 16.0
const BAR_MARGIN := 16.0

# Biến thể nút. Ảnh riêng đặt tên btn_<biến thể>_<state>.png (ví dụ btn_primary_normal.png).
# Chưa có ảnh riêng thì dùng ảnh thường rồi phủ màu dưới đây.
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


# ---------- Hàm dựng StyleBox cơ bản ----------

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


static func has_tex(path: String) -> bool:
	return USE_TEXTURES and ResourceLoader.exists(path)


# ---------- Khung ----------

# Khung cửa sổ
static func panel() -> StyleBox:
	if has_tex(PANEL_PATH):
		return tex(PANEL_PATH, PANEL_MARGIN)
	return flat(PAPER, INK, 4, 8)


# Thẻ / ô thông tin nhỏ (Tên, Linh thạch, Tháng...)
static func info_box() -> StyleBox:
	if has_tex(CARD_PATH):
		return tex(CARD_PATH, CARD_MARGIN)
	return flat(CARD, INK, 3, 6)


# Thanh dài sát mép màn hình (HUD chiến đấu, thanh triển khai)
static func bar_panel() -> StyleBox:
	if has_tex(BAR_PATH):
		return tex(BAR_PATH, BAR_MARGIN)
	return flat(PAPER, INK, 3, 0)


# ---------- Nút ----------

static func _has_button_art(variant: String) -> bool:
	if has_tex(BTN_PATH % "normal"):
		return true
	return variant != "" and has_tex(BTN_PATH % (variant + "_normal"))


# StyleBox ảnh cho một state. Thứ tự tìm ảnh:
# 1) btn_<biến thể>_<state>  2) btn_<biến thể>_normal (phủ màu state)
# 3) btn_<state> (phủ màu biến thể)  4) btn_normal (phủ cả hai)
static func button_box(state: String, variant: String = "") -> StyleBoxTexture:
	var tint: Color = VARIANT_TINT.get(variant, Color(1, 1, 1))
	var path := ""
	var color := Color(1, 1, 1)
	if variant != "" and has_tex(BTN_PATH % (variant + "_" + state)):
		path = BTN_PATH % (variant + "_" + state)
	elif variant != "" and has_tex(BTN_PATH % (variant + "_normal")):
		path = BTN_PATH % (variant + "_normal")
		color = STATE_TINT[state]
	elif has_tex(BTN_PATH % state):
		path = BTN_PATH % state
		color = tint
	else:
		path = BTN_PATH % "normal"
		color = tint * STATE_TINT[state]
	var s := tex(path, BTN_MARGIN)
	s.content_margin_left = BTN_PAD.x
	s.content_margin_right = BTN_PAD.x
	s.content_margin_top = BTN_PAD.y
	s.content_margin_bottom = BTN_PAD.y
	s.modulate_color = color
	return s


# Kiểu vẽ bằng code (khi chưa có ảnh)
static func button_flat(state: String, variant: String = "") -> StyleBoxFlat:
	var bg := CARD
	var border := INK
	var width := 3
	var accent := variant == "primary" or variant == "selected"
	if accent:
		bg = HIGHLIGHT
		border = GOLD
		width = 5
	elif variant == "danger":
		bg = Color("#F2D0CB")
		border = DANGER
	match state:
		"hover":
			bg = HIGHLIGHT_HOVER if accent else CARD_HOVER
			border = DANGER if variant == "danger" else GOLD
		"pressed":
			bg = HIGHLIGHT
			border = DANGER if variant == "danger" else GOLD
			width += 1
		"disabled":
			bg = PAPER_DARK
			border = MIST
			width = 2
	return flat(bg, border, width)


# StyleBox của một nút theo state và biến thể; tự chọn ảnh hoặc code
static func button_style(state: String, variant: String = "") -> StyleBox:
	if _has_button_art(variant):
		return button_box(state, variant)
	return button_flat(state, variant)


# Áp đủ 4 trạng thái cho một nút. Khi đã có Theme toàn cục thì không cần gọi nữa,
# chỉ gọi khi muốn một nút khác biến thể mặc định.
static func apply_button(b: Button, variant: String = "") -> void:
	for state in STATES:
		b.add_theme_stylebox_override(state, button_style(state, variant))
	b.add_theme_color_override("font_color", TEXT)
	b.add_theme_color_override("font_hover_color", TEXT)
	b.add_theme_color_override("font_pressed_color", TEXT)
	b.add_theme_color_override("font_disabled_color", TEXT_MUTED)


# Ô nhập chữ
static func edit_style(focused: bool) -> StyleBoxFlat:
	var s := flat(Color(1, 1, 1, 0.55), INK if focused else MIST, 2, 4)
	s.content_margin_left = 12
	s.content_margin_right = 12
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s
