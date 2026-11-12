class_name DeployBar
extends CanvasLayer

signal confirmed

const BAR_HEIGHT := 150

var color_ink := Color("#1E1E24")
var color_paper := Color("#F1E6CF")
var color_paper_dark := Color("#D9CBAE")
var color_gold := Color("#C9A227")
var color_mist := Color("#8B9199")


func _ready() -> void:
	layer = 10
	_build_ui()
	visible = false


func _build_ui() -> void:
	var root := PanelContainer.new()
	root.anchor_left = 0.0
	root.anchor_right = 1.0
	root.anchor_top = 1.0
	root.anchor_bottom = 1.0
	root.offset_left = 0.0
	root.offset_right = 0.0
	root.offset_top = -BAR_HEIGHT
	root.offset_bottom = 0.0
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_theme_stylebox_override("panel", _box(color_paper, color_ink, 3, 0))
	add_child(root)

	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	root.add_child(margin)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 24)
	margin.add_child(hbox)

	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	texts.add_theme_constant_override("separation", 6)
	hbox.add_child(texts)

	var title := Label.new()
	title.text = "Xếp quân"
	title.add_theme_font_size_override("font_size", 32)
	title.add_theme_color_override("font_color", color_ink)
	texts.add_child(title)

	var hint := Label.new()
	hint.text = "Kéo thả đệ tử trong vùng xanh để chọn vị trí. Thả lên đệ tử khác để đổi chỗ."
	hint.add_theme_font_size_override("font_size", 18)
	hint.add_theme_color_override("font_color", color_mist)
	texts.add_child(hint)

	var confirm := Button.new()
	confirm.text = "Xác nhận"
	confirm.custom_minimum_size = Vector2(220, 72)
	confirm.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	confirm.focus_mode = Control.FOCUS_NONE
	confirm.add_theme_font_size_override("font_size", 26)
	_style_button(confirm)
	confirm.pressed.connect(func(): confirmed.emit())
	hbox.add_child(confirm)


# Enter cũng xác nhận được
func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and not event.echo \
			and event.keycode == KEY_ENTER:
		get_viewport().set_input_as_handled()
		confirmed.emit()


func _style_button(b: Button) -> void:
	b.add_theme_stylebox_override("normal", _box(Color("#FBF4E4"), color_ink, 3, 6))
	b.add_theme_stylebox_override("hover", _box(Color("#FFFFFF"), color_gold, 3, 6))
	b.add_theme_stylebox_override("pressed", _box(Color("#EBD98F"), color_gold, 4, 6))
	for state in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(state, color_ink)


func _box(bg: Color, border: Color, border_w: int, radius: int = 4) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(radius)
	return s
