class_name SaveSlotWindow
extends BaseWindow
# Cửa sổ chọn slot lưu/tải, kế thừa BaseWindow như các cửa sổ công trình.
#   SaveSlotWindow.new(SaveSlotWindow.Mode.SAVE)  -> thêm vào SectScreen
#   SaveSlotWindow.new(SaveSlotWindow.Mode.LOAD)  -> thêm vào StartMenu

signal slot_loaded(slot: int)

enum Mode { SAVE, LOAD }

const COLOR_ERROR := Color("#C0392B")
const COLOR_OK := Color("#2E7D32")

var mode: Mode = Mode.SAVE
var _list: VBoxContainer
var _armed_slot := -1          # slot đang chờ bấm lần hai để xác nhận ghi đè


func _init(p_mode: Mode = Mode.SAVE) -> void:
	mode = p_mode
	window_size = Vector2(900, 560)


func _build_content(parent: VBoxContainer) -> void:
	title_label.text = "Lưu game" if mode == Mode.SAVE else "Tải game"
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 10)
	parent.add_child(_list)


func _on_open() -> void:
	_armed_slot = -1
	_set_hint("", false)
	_refresh()


func _refresh() -> void:
	for c in _list.get_children():
		c.queue_free()
	for slot in SaveService.SLOT_COUNT:
		_list.add_child(_make_row(slot))


func _make_row(slot: int) -> Control:
	var info := SaveService.slot_info(slot)
	var is_empty := info.is_empty()
	var is_corrupt: bool = info.get("corrupt", false)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiStyle.info_box())

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	panel.add_child(row)

	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(text)

	var title := Label.new()
	title.text = "Tự động lưu" if slot == SaveService.AUTOSAVE_SLOT else "Slot %d" % slot
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", UiStyle.INK)
	text.add_child(title)

	var detail := Label.new()
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.add_theme_font_size_override("font_size", 18)
	detail.add_theme_color_override("font_color", UiStyle.MIST)
	if is_empty:
		detail.text = "(Trống)"
	elif is_corrupt:
		detail.text = "Bản lưu hỏng: %s" % info["error"]
		detail.add_theme_color_override("font_color", COLOR_ERROR)
	else:
		detail.text = "%s · Bậc %d · Tháng %d · %d Linh thạch · %d đệ tử\n%s" % [
			info.get("sect_name", "?"), int(info.get("sect_rank", 0)), int(info.get("month", 0)),
			int(info.get("spirit_stones", 0)), int(info.get("disciples", 0)),
			_format_time(int(info.get("saved_at", 0)))]
	text.add_child(detail)

	var btn := Button.new()
	btn.custom_minimum_size = Vector2(200, 52)
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 20)
	UiStyle.apply_button(btn)
	if mode == Mode.SAVE:
		if slot == SaveService.AUTOSAVE_SLOT:
			btn.text = "Tự động"
			btn.disabled = true
			btn.tooltip_text = "Slot này do game tự quản lý."
		else:
			btn.text = "Ghi đè?" if _armed_slot == slot else "Lưu"
	else:
		btn.text = "Tải"
		btn.disabled = is_empty or is_corrupt
	btn.pressed.connect(_on_slot_pressed.bind(slot, is_empty))
	row.add_child(btn)
	return panel


func _on_slot_pressed(slot: int, is_empty: bool) -> void:
	if mode == Mode.LOAD:
		var err := SaveService.load_from_slot(slot)
		if err != "":
			_set_hint(err, true)
			return
		close()
		slot_loaded.emit(slot)
		return

	# Chế độ lưu: slot đã có dữ liệu thì bấm hai lần để ghi đè
	if not is_empty and _armed_slot != slot:
		_armed_slot = slot
		_set_hint("Slot %d đã có bản lưu. Bấm \"Ghi đè?\" để xác nhận." % slot, false)
		_refresh()
		return
	_armed_slot = -1
	var save_err := SaveService.save_to_slot(slot)
	if save_err != "":
		_set_hint(save_err, true)
	else:
		_set_hint("Đã lưu vào slot %d." % slot, false)
	_refresh()


func _set_hint(msg: String, is_error: bool) -> void:
	footer_hint.text = msg
	var color: Color = UiStyle.MIST
	if is_error:
		color = COLOR_ERROR
	elif msg.begins_with("Đã lưu"):
		color = COLOR_OK
	footer_hint.add_theme_color_override("font_color", color)


# saved_at là giờ UTC; cộng độ lệch múi giờ của máy để hiện giờ địa phương
func _format_time(unix: int) -> String:
	if unix <= 0:
		return ""
	var bias := int(Time.get_time_zone_from_system().get("bias", 0))
	return Time.get_datetime_string_from_unix_time(unix + bias * 60, true)
