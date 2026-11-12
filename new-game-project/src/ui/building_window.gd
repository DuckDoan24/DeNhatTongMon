class_name BuildingWindow
extends BaseWindow

signal extra_pressed(building_id: String)

var building_id := ""
var desc_label: Label
var extra_button: Button


func _build_content(parent: VBoxContainer) -> void:
	desc_label = Label.new()
	desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_label.add_theme_font_size_override("font_size", 22)
	desc_label.add_theme_color_override("font_color", UiStyle.INK)
	parent.add_child(desc_label)

	var placeholder := Label.new()
	placeholder.text = "(Chức năng đang được phát triển.)"
	placeholder.add_theme_font_size_override("font_size", 18)
	placeholder.add_theme_color_override("font_color", UiStyle.MIST)
	parent.add_child(placeholder)

	extra_button = Button.new()
	extra_button.custom_minimum_size = Vector2(0, 52)
	extra_button.focus_mode = Control.FOCUS_NONE
	extra_button.add_theme_font_size_override("font_size", 20)
	UiStyle.apply_button(extra_button)
	extra_button.pressed.connect(func(): extra_pressed.emit(building_id))
	parent.add_child(extra_button)


# Mở cửa sổ. extra_text khác rỗng thì hiện thêm một nút phụ.
func open(id: String, title: String, desc: String, extra_text: String = "") -> void:
	building_id = id
	title_label.text = title
	desc_label.text = desc
	extra_button.text = extra_text
	extra_button.visible = extra_text != ""
	open_window()
