class_name StartMenu
extends CanvasLayer

signal start_pressed


func _ready() -> void:
	layer = 25
	_build_ui()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = UiStyle.PAPER
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	bg.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	center.add_child(column)

	var title := Label.new()
	title.text = "Đệ Nhất Tông Môn"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 72)
	title.add_theme_color_override("font_color", UiStyle.INK)
	column.add_child(title)

	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 40)
	column.add_child(gap)

	column.add_child(_make_button("Bắt đầu", func(): start_pressed.emit()))
	column.add_child(_make_button("Thoát", func(): get_tree().quit()))


func _make_button(text: String, on_pressed: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(320, 64)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 26)
	UiStyle.apply_button(b)
	b.pressed.connect(on_pressed)
	return b
