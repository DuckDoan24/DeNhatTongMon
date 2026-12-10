class_name UiTheme
extends RefCounted

# Theme toàn cục dựng từ UiStyle. Gán một lần (xem export_theme.gd) thì mọi Button, Label,
# PanelContainer, LineEdit, Tab, Tooltip... trong game tự có kiểu chung mà không cần code riêng.


static func build() -> Theme:
	var t := Theme.new()

	# Font chung (tùy chọn): đặt file vào UiStyle.FONT_PATH, nhớ chọn font có đủ dấu tiếng Việt
	if ResourceLoader.exists(UiStyle.FONT_PATH):
		t.default_font = load(UiStyle.FONT_PATH)

	# Chữ
	t.set_font_size("font_size", "Label", 20)
	t.set_color("font_color", "Label", UiStyle.TEXT)
	# Biến thể nhãn: đặt Theme Type Variation = HintLabel / ErrorLabel
	t.set_type_variation("HintLabel", "Label")
	t.set_color("font_color", "HintLabel", UiStyle.TEXT_MUTED)
	t.set_type_variation("ErrorLabel", "Label")
	t.set_color("font_color", "ErrorLabel", UiStyle.TEXT_DANGER)

	# Nút: mặc định và các biến thể (đặt Theme Type Variation trong Inspector hoặc b.theme_type_variation = ...)
	t.set_font_size("font_size", "Button", 20)
	_button_type(t, "Button", "")
	_button_type(t, "ButtonPrimary", "primary", "Button")     # nút chính: Chiến đấu, Bắt đầu, Đột phá
	_button_type(t, "ButtonDanger", "danger", "Button")       # nút nguy hiểm: Đầu hàng, Rút lui, Xóa
	_button_type(t, "ButtonSelected", "selected", "Button")   # mục đang được chọn trong danh sách
	_button_type(t, "ButtonSlot", "slot", "Button")           # ô vuông (chọn đệ tử, công pháp)
	_button_type(t, "ButtonRow", "row", "Button")             # hàng trong danh sách chọn

	# Khung
	# PanelContainer mặc định phải GỌN: trong code có hơn 20 PanelContainer nhỏ (thẻ, ô, nhãn) mà
	# khung cửa sổ có viền dày sẽ làm chúng phình to. Khung cửa sổ dùng riêng WindowPanel.
	t.set_stylebox("panel", "PanelContainer", UiStyle.flat(UiStyle.CARD, UiStyle.INK, 3, 6))
	t.set_type_variation("WindowPanel", "PanelContainer")
	t.set_stylebox("panel", "WindowPanel", UiStyle.panel())
	t.set_type_variation("CardPanel", "PanelContainer")
	t.set_stylebox("panel", "CardPanel", UiStyle.info_box())
	t.set_type_variation("BarPanel", "PanelContainer")
	t.set_stylebox("panel", "BarPanel", UiStyle.bar_panel())

	# Ô nhập chữ
	t.set_stylebox("normal", "LineEdit", UiStyle.edit_style(false))
	t.set_stylebox("focus", "LineEdit", UiStyle.edit_style(true))
	t.set_stylebox("read_only", "LineEdit", UiStyle.edit_style(false))
	t.set_color("font_color", "LineEdit", UiStyle.TEXT)
	t.set_color("font_placeholder_color", "LineEdit", UiStyle.TEXT_MUTED)
	t.set_color("caret_color", "LineEdit", UiStyle.TEXT)
	t.set_color("selection_color", "LineEdit", UiStyle.HIGHLIGHT)

	# Đường kẻ ngang
	var line := StyleBoxLine.new()
	line.color = UiStyle.INK
	line.thickness = 2
	t.set_stylebox("separator", "HSeparator", line)

	# Tooltip (mặc định của Godot là nền tối, chữ trắng nên lệch tông)
	t.set_stylebox("panel", "TooltipPanel", UiStyle.flat(UiStyle.CARD, UiStyle.INK, 2, 4))
	t.set_color("font_color", "TooltipLabel", UiStyle.TEXT)

	# Tab
	t.set_font_size("font_size", "TabContainer", 20)
	t.set_stylebox("panel", "TabContainer", UiStyle.flat(UiStyle.CARD, UiStyle.INK, 3, 6))
	t.set_stylebox("tab_selected", "TabContainer", _tab(UiStyle.HIGHLIGHT, UiStyle.GOLD))
	t.set_stylebox("tab_unselected", "TabContainer", _tab(UiStyle.PAPER_DARK, UiStyle.MIST))
	t.set_stylebox("tab_hovered", "TabContainer", _tab(UiStyle.CARD_HOVER, UiStyle.GOLD))
	t.set_stylebox("tab_disabled", "TabContainer", _tab(UiStyle.PAPER_DARK, UiStyle.MIST))
	t.set_stylebox("tab_focus", "TabContainer", StyleBoxEmpty.new())
	for c in ["font_selected_color", "font_unselected_color", "font_hovered_color"]:
		t.set_color(c, "TabContainer", UiStyle.TEXT)
	t.set_color("font_disabled_color", "TabContainer", UiStyle.TEXT_MUTED)
	return t


# Đặt 4 state, màu chữ cho một loại nút (hoặc biến thể của nó)
static func _button_type(t: Theme, type_name: String, variant: String, base := "") -> void:
	if base != "":
		t.set_type_variation(type_name, base)
	for state in UiStyle.STATES:
		t.set_stylebox(state, type_name, UiStyle.button_style(state, variant))
	t.set_stylebox("focus", type_name, StyleBoxEmpty.new())
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		t.set_color(c, type_name, UiStyle.TEXT)
	t.set_color("font_disabled_color", type_name, UiStyle.TEXT_MUTED)


static func _tab(bg: Color, border: Color) -> StyleBoxFlat:
	var s := UiStyle.flat(bg, border, 3, 6)
	s.set_content_margin_all(10)
	return s
