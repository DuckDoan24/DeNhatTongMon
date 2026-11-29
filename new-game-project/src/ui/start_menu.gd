class_name StartMenu
extends CanvasLayer

signal start_pressed        # Game mới
signal save_loaded          # đã tải xong một bản lưu (từ Tiếp tục hoặc Tải game)

var continue_button: Button
var load_button: Button
var message_label: Label
var load_window: SaveSlotWindow


func _ready() -> void:
	layer = 25
	_build_ui()
	refresh()


# Main gọi mỗi khi quay về menu: bật/tắt nút theo việc có bản lưu hay chưa
func refresh() -> void:
	var has_save := SaveService.has_any_save()
	continue_button.disabled = not has_save
	load_button.disabled = not has_save
	message_label.text = ""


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

	column.add_child(_make_button("Game mới", func(): start_pressed.emit()))
	continue_button = _make_button("Tiếp tục", _on_continue_pressed)
	column.add_child(continue_button)
	load_button = _make_button("Tải game", func(): load_window.open_window())
	column.add_child(load_button)
	column.add_child(_make_button("Thoát", func(): get_tree().quit()))

	message_label = Label.new()
	message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message_label.custom_minimum_size = Vector2(320, 0)
	message_label.add_theme_font_size_override("font_size", 20)
	message_label.add_theme_color_override("font_color", Color("#C0392B"))
	column.add_child(message_label)

	# Cửa sổ thêm cuối cùng để phủ lên menu
	load_window = SaveSlotWindow.new(SaveSlotWindow.Mode.LOAD)
	add_child(load_window)
	load_window.slot_loaded.connect(func(_slot: int): save_loaded.emit())


# Tiếp tục = tải ngay bản lưu mới nhất (kể cả tự lưu)
func _on_continue_pressed() -> void:
	var slot := SaveService.latest_slot()
	if slot < 0:
		refresh()
		return
	var err := SaveService.load_from_slot(slot)
	if err != "":
		message_label.text = err
		return
	save_loaded.emit()


func _make_button(text: String, on_pressed: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(320, 64)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 26)
	UiStyle.apply_button(b)
	b.pressed.connect(on_pressed)
	return b