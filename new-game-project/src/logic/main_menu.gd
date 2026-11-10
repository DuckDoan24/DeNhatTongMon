class_name MainMenu
extends CanvasLayer

signal level_chosen(index: int)

var color_ink := Color("#1E1E24")
var color_paper := Color("#F1E6CF")
var color_paper_dark := Color("#D9CBAE")
var color_gold := Color("#C9A227")
var color_mist := Color("#8B9199")

var backdrop: ColorRect
var buttons_box: VBoxContainer


func _ready() -> void:
	layer = 20     # nằm trên HUD (layer 10)
	_build_ui()


func _build_ui() -> void:
	backdrop = ColorRect.new()
	backdrop.color = color_paper
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP   # chặn bấm xuyên xuống sàn đấu
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	backdrop.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	center.add_child(column)

	var title := Label.new()
	title.text = "Đệ Nhất Tông Môn"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 48)
	title.add_theme_color_override("font_color", color_ink)
	column.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Chọn màn chơi"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 22)
	subtitle.add_theme_color_override("font_color", color_mist)
	column.add_child(subtitle)

	buttons_box = VBoxContainer.new()
	buttons_box.add_theme_constant_override("separation", 10)
	column.add_child(buttons_box)


# Tạo nút theo danh sách tên. Màn chưa gán scene thì nút bị vô hiệu hóa.
func setup(names: PackedStringArray, scenes: Array[PackedScene]) -> void:
	for child in buttons_box.get_children():
		child.queue_free()
	for i in names.size():
		var b := Button.new()
		b.text = names[i]
		b.custom_minimum_size = Vector2(380, 56)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 20)
		b.disabled = i >= scenes.size() or scenes[i] == null
		_style_button(b)
		b.pressed.connect(_on_button_pressed.bind(i))
		buttons_box.add_child(b)


func _on_button_pressed(index: int) -> void:
	level_chosen.emit(index)


func show_menu() -> void:
	visible = true


func hide_menu() -> void:
	visible = false


func _style_button(b: Button) -> void:
	b.add_theme_stylebox_override("normal", _box(Color("#FBF4E4"), color_ink, 3))
	b.add_theme_stylebox_override("hover", _box(Color("#FFFFFF"), color_gold, 3))
	b.add_theme_stylebox_override("pressed", _box(Color("#EBD98F"), color_gold, 4))
	b.add_theme_stylebox_override("disabled", _box(color_paper_dark, color_mist, 2))
	b.add_theme_color_override("font_color", color_ink)
	b.add_theme_color_override("font_hover_color", color_ink)
	b.add_theme_color_override("font_pressed_color", color_ink)
	b.add_theme_color_override("font_disabled_color", color_mist)


func _box(bg: Color, border: Color, border_w: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(6)
	return s
