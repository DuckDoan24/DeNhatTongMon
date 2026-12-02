class_name PauseWindow
extends BaseWindow
# Cửa sổ tạm dừng, mở bằng Esc (Main quyết định khi nào mở).
#   Mode.SECT   : Lưu game, Menu chính
#   Mode.BATTLE : Đầu hàng (bấm hai lần để xác nhận, tránh bấm nhầm)
# Quay lại game bằng nút "Tiếp tục" hoặc Esc lần nữa (BaseWindow tự đóng khi nhận Esc).

signal save_requested
signal main_menu_requested
signal surrender_requested

enum Mode { SECT, BATTLE }

var mode: Mode = Mode.SECT
var surrender_text := "Đầu hàng"     # GDD gọi là "Rút lui" ở Bí Cảnh; Main có thể đổi trước khi mở
var _box: VBoxContainer
var _armed := false                  # đã bấm lần đầu, chờ xác nhận


func _init() -> void:
	window_size = Vector2(520, 300)


func _build_content(parent: VBoxContainer) -> void:
	title_label.text = "Tạm dừng"
	close_button.text = "Tiếp tục"
	footer_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	footer_hint.custom_minimum_size = Vector2(180, 0)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 14)
	parent.add_child(_box)


func open_for(p_mode: Mode) -> void:
	mode = p_mode
	open_window()


func _on_open() -> void:
	_armed = false
	footer_hint.text = ""
	_rebuild()


func _rebuild() -> void:
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	if mode == Mode.SECT:
		_box.add_child(_make_button("Lưu game", _on_save_pressed))
		_box.add_child(_make_button("Menu chính", _on_main_menu_pressed))
	else:
		var label := "Xác nhận %s" % surrender_text.to_lower() if _armed else surrender_text
		_box.add_child(_make_button(label, _on_surrender_pressed))


func _on_save_pressed() -> void:
	close()                          # đóng trước để bảng lưu (ở lớp thấp hơn) không bị che
	save_requested.emit()


func _on_main_menu_pressed() -> void:
	close()
	main_menu_requested.emit()


func _on_surrender_pressed() -> void:
	if not _armed:
		_armed = true
		footer_hint.text = "%s sẽ tính là thua trận này." % surrender_text
		_rebuild()
		return
	_armed = false
	close()
	surrender_requested.emit()


# Khi đang mở, nuốt mọi phím để phím tắt của trận phía sau (1-0...) không chạy.
# (Chuột đã bị lớp nền của BaseWindow chặn.)
func _unhandled_key_input(event: InputEvent) -> void:
	if not visible:
		return
	super(event)                     # Esc: đóng cửa sổ
	if event is InputEventKey:
		get_viewport().set_input_as_handled()


func _make_button(text: String, on_pressed: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 64)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 26)
	UiStyle.apply_button(b)
	b.pressed.connect(on_pressed)
	return b
