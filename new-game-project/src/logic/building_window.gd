class_name BuildingWindow
extends Control

signal closed
signal extra_pressed(building_id: String)

var building_id := ""
var content: VBoxContainer        # khu vực nội dung, công trình nào cũng đổ nội dung vào đây
var title_label: Label
var desc_label: Label
var extra_button: Button


func _ready() -> void:
	_build_ui()
	visible = false


# Mở cửa sổ. extra_text khác rỗng thì hiện thêm một nút phụ.
func open(id: String, title: String, desc: String, extra_text: String = "") -> void:
	building_id = id
	title_label.text = title
	desc_label.text = desc
	extra_button.text = extra_text
	extra_button.visible = extra_text != ""
	visible = true


func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func _build_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var backdrop := ColorRect.new()
	backdrop.color = Color(0, 0, 0, 0.6)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP     # chặn bấm xuyên xuống
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	backdrop.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var window := PanelContainer.new()
	window.custom_minimum_size = Vector2(900, 560)
	window.add_theme_stylebox_override("panel", UiStyle.panel())
	center.add_child(window)

	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	window.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	margin.add_child(vbox)

	title_label = Label.new()
	title_label.add_theme_font_size_override("font_size", 36)
	title_label.add_theme_color_override("font_color", UiStyle.INK)
	vbox.add_child(title_label)

	vbox.add_child(HSeparator.new())

	content = VBoxContainer.new()
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 12)
	vbox.add_child(content)

	desc_label = Label.new()
	desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_label.add_theme_font_size_override("font_size", 22)
	desc_label.add_theme_color_override("font_color", UiStyle.INK)
	content.add_child(desc_label)

	var placeholder := Label.new()
	placeholder.text = "(Chức năng đang được phát triển.)"
	placeholder.add_theme_font_size_override("font_size", 18)
	placeholder.add_theme_color_override("font_color", UiStyle.MIST)
	content.add_child(placeholder)

	extra_button = Button.new()
	extra_button.custom_minimum_size = Vector2(0, 52)
	extra_button.focus_mode = Control.FOCUS_NONE
	extra_button.add_theme_font_size_override("font_size", 20)
	UiStyle.apply_button(extra_button)
	extra_button.pressed.connect(func(): extra_pressed.emit(building_id))
	content.add_child(extra_button)

	var bottom := HBoxContainer.new()
	vbox.add_child(bottom)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(spacer)
	var close_button := Button.new()
	close_button.text = "Đóng"
	close_button.custom_minimum_size = Vector2(160, 52)
	close_button.focus_mode = Control.FOCUS_NONE
	close_button.add_theme_font_size_override("font_size", 20)
	UiStyle.apply_button(close_button)
	close_button.pressed.connect(close)
	bottom.add_child(close_button)


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and not event.echo \
			and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close()
