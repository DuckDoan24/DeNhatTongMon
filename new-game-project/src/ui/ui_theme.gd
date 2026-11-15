class_name UiTheme
extends RefCounted


static func build() -> Theme:
	var t := Theme.new()
	var ink := UiStyle.INK

	# Chữ
	t.set_font_size("font_size", "Label", 20)
	t.set_color("font_color", "Label", ink)

	# Nút
	t.set_font_size("font_size", "Button", 20)
	t.set_stylebox("normal", "Button", UiStyle.flat(Color("#FBF4E4"), ink, 3))
	t.set_stylebox("hover", "Button", UiStyle.flat(Color("#FFFFFF"), UiStyle.GOLD, 3))
	t.set_stylebox("pressed", "Button", UiStyle.flat(Color("#EBD98F"), UiStyle.GOLD, 4))
	t.set_stylebox("disabled", "Button", UiStyle.flat(UiStyle.PAPER_DARK, UiStyle.MIST, 2))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		t.set_color(c, "Button", ink)
	t.set_color("font_disabled_color", "Button", UiStyle.MIST)

	# Bảng: PanelContainer mặc định là khung cửa sổ
	t.set_stylebox("panel", "PanelContainer", UiStyle.panel())
	# Biến thể "CardPanel": thẻ nhỏ (đặt Theme Type Variation = CardPanel trong Inspector)
	t.set_type_variation("CardPanel", "PanelContainer")
	t.set_stylebox("panel", "CardPanel", UiStyle.info_box())

	# Tab
	t.set_font_size("font_size", "TabContainer", 20)
	t.set_stylebox("panel", "TabContainer", UiStyle.flat(Color("#FBF4E4"), ink, 3, 6))
	t.set_stylebox("tab_selected", "TabContainer", _tab(Color("#EBD98F"), UiStyle.GOLD))
	t.set_stylebox("tab_unselected", "TabContainer", _tab(UiStyle.PAPER_DARK, UiStyle.MIST))
	t.set_stylebox("tab_hovered", "TabContainer", _tab(Color("#FFFFFF"), UiStyle.GOLD))
	t.set_stylebox("tab_disabled", "TabContainer", _tab(UiStyle.PAPER_DARK, UiStyle.MIST))
	t.set_stylebox("tab_focus", "TabContainer", StyleBoxEmpty.new())
	for c in ["font_selected_color", "font_unselected_color", "font_hovered_color"]:
		t.set_color(c, "TabContainer", ink)
	t.set_color("font_disabled_color", "TabContainer", UiStyle.MIST)
	return t


static func _tab(bg: Color, border: Color) -> StyleBoxFlat:
	var s := UiStyle.flat(bg, border, 3, 6)
	s.set_content_margin_all(10)
	return s
