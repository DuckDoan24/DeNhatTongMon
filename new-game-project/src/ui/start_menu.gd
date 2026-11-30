class_name StartMenu
extends CanvasLayer

signal start_pressed        # Game mới
signal save_loaded          # đã tải xong một bản lưu (từ Tiếp tục hoặc Tải game)

var continue_button: Button
var load_button: Button
var message_label: Label
var load_window: SaveSlotWindow
var account_label: Label
var account_button: Button
var account_window: AccountWindow


func _ready() -> void:
	layer = 25
	_build_ui()
	refresh()


# Main gọi mỗi khi quay về menu hoặc khi đăng nhập/đăng xuất:
# cập nhật nút theo bản lưu của chủ sở hữu hiện tại (khách hoặc tài khoản) và khu vực tài khoản.
func refresh() -> void:
	var has_save := SaveService.has_any_save()
	continue_button.disabled = not has_save
	load_button.disabled = not (has_save or NetworkService.is_logged_in())   # máy mới: bản lưu có thể chỉ nằm trên máy chủ
	message_label.text = ""
	_refresh_account()


# Hiện một thông báo ngắn dưới các nút (vd. phiên đăng nhập hết hạn)
func show_notice(text: String) -> void:
	message_label.text = text


func _refresh_account() -> void:
	if NetworkService.is_logged_in():
		account_label.text = "Tài khoản: %s" % NetworkService.username
		account_button.text = "Đăng xuất"
	else:
		account_label.text = "Chế độ khách · bản lưu chỉ nằm trên máy này"
		account_button.text = "Đăng nhập"
	account_button.disabled = false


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

	# Khu vực tài khoản ở góc trên bên phải
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 16)
	bg.add_child(bar)
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 24)
	bar.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	account_label = Label.new()
	account_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	account_label.add_theme_font_size_override("font_size", 20)
	account_label.add_theme_color_override("font_color", UiStyle.MIST)
	bar.add_child(account_label)
	account_button = _make_button("Đăng nhập", _on_account_pressed)
	account_button.custom_minimum_size = Vector2(160, 48)
	account_button.add_theme_font_size_override("font_size", 20)
	bar.add_child(account_button)

	# Các cửa sổ thêm cuối cùng để phủ lên menu
	load_window = SaveSlotWindow.new(SaveSlotWindow.Mode.LOAD)
	add_child(load_window)
	load_window.slot_loaded.connect(func(_slot: int): save_loaded.emit())
	account_window = AccountWindow.new()
	add_child(account_window)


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


# Chưa đăng nhập: mở cửa sổ đăng nhập. Đã đăng nhập: đăng xuất.
# Sau đó NetworkService.auth_changed làm Main đổi thư mục bản lưu và gọi refresh().
func _on_account_pressed() -> void:
	if NetworkService.is_logged_in():
		account_button.disabled = true
		await NetworkService.logout()
		_refresh_account()
	else:
		account_window.open_window()


func _make_button(text: String, on_pressed: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(320, 64)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 26)
	UiStyle.apply_button(b)
	b.pressed.connect(on_pressed)
	return b
