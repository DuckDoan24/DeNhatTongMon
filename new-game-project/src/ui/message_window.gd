class_name MessageWindow
extends BaseWindow

var body_label: Label


func _init() -> void:
	window_size = Vector2(640, 360)


func _build_content(parent: VBoxContainer) -> void:
	body_label = Label.new()
	body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_label.add_theme_font_size_override("font_size", 22)
	body_label.add_theme_color_override("font_color", UiStyle.TEXT)
	parent.add_child(body_label)


func show_text(title: String, text: String) -> void:
	title_label.text = title
	body_label.text = text
	open_window()
