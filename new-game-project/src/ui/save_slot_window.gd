class_name SaveSlotWindow
extends BaseWindow
# Cửa sổ chọn slot lưu/tải, kế thừa BaseWindow như các cửa sổ công trình.
#   SaveSlotWindow.new(SaveSlotWindow.Mode.SAVE)  -> thêm vào SectScreen
#   SaveSlotWindow.new(SaveSlotWindow.Mode.LOAD)  -> thêm vào StartMenu
# Khi đã đăng nhập, mỗi slot có thêm một dòng trạng thái đồng bộ với máy chủ (SyncService).

signal slot_loaded(slot: int)

enum Mode { SAVE, LOAD }

const COLOR_ERROR := Color("#C0392B")
const COLOR_OK := Color("#2E7D32")
const COLOR_WARN := Color("#B7791F")

var mode: Mode = Mode.SAVE
var _list: VBoxContainer
var _armed_slot := -1          # slot đang chờ bấm lần hai để xác nhận ghi đè
var _checking := false         # đang hỏi máy chủ: khóa nút Tải để không nạp nhầm bản cũ


func _init(p_mode: Mode = Mode.SAVE) -> void:
	mode = p_mode
	window_size = Vector2(900, 560)


func _build_content(parent: VBoxContainer) -> void:
	title_label.text = "Lưu game" if mode == Mode.SAVE else "Tải game"
	footer_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	footer_hint.custom_minimum_size = Vector2(200, 0)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 10)
	parent.add_child(_list)
	SyncService.status_changed.connect(_on_sync_changed)


func _on_sync_changed(_slot: int) -> void:
	if visible:
		_refresh()


func _on_open() -> void:
	_armed_slot = -1
	_set_hint("", false)
	_checking = SyncService.can_sync()
	_refresh()
	if _checking:
		_set_hint("Đang kiểm tra máy chủ...", false)
		var r := await SyncService.refresh_remote(true)     # tối đa 5 giây, không thử lại
		_checking = false
		if not visible:
			return
		if r["ok"]:
			_set_hint("", false)
		else:
			_set_hint("Không kết nối được máy chủ, chỉ hiện trạng thái đã biết.", true)
		_refresh()


func _refresh() -> void:
	for c in _list.get_children():
		_list.remove_child(c)       # gỡ ngay, không để hàng cũ (nút Tải đã mở) tồn tại đến hết khung hình
		c.queue_free()
	for slot in SaveService.SLOT_COUNT:
		_list.add_child(_make_row(slot))


func _make_row(slot: int) -> Control:
	var info := SaveService.slot_info(slot)
	var status := SyncService.slot_status(slot)
	var rem := SyncService.remote_summary(slot)
	var is_empty := info.is_empty()
	var is_corrupt: bool = info.get("corrupt", false)
	var remote_has := status == SyncService.ST_REMOTE_ONLY or status == SyncService.ST_REMOTE_NEWER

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
	title.add_theme_color_override("font_color", UiStyle.TEXT)
	text.add_child(title)

	var detail := Label.new()
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.add_theme_font_size_override("font_size", 18)
	detail.add_theme_color_override("font_color", UiStyle.TEXT_MUTED)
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

	var sync_text := _sync_text(status, rem)
	if sync_text != "":
		var sync_label := Label.new()
		sync_label.text = sync_text
		sync_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sync_label.add_theme_font_size_override("font_size", 16)
		sync_label.add_theme_color_override("font_color", _sync_color(status))
		text.add_child(sync_label)

	var buttons := VBoxContainer.new()
	buttons.add_theme_constant_override("separation", 6)
	row.add_child(buttons)

	if status == SyncService.ST_CONFLICT:
		# Xung đột: phải chọn một trong hai bản trước khi làm gì khác với slot này
		buttons.add_child(_make_button("Giữ bản trên máy", 44, _on_keep_local.bind(slot)))
		buttons.add_child(_make_button("Dùng bản máy chủ", 44, _on_use_remote.bind(slot)))
	elif mode == Mode.SAVE:
		var save_btn: Button
		if slot == SaveService.AUTOSAVE_SLOT:
			save_btn = _make_button("Tự động", 52, Callable())
			save_btn.disabled = true
			save_btn.tooltip_text = "Slot này do game tự quản lý."
		else:
			save_btn = _make_button("Ghi đè?" if _armed_slot == slot else "Lưu", 52,
					_on_save_pressed.bind(slot, not is_empty or remote_has))
		buttons.add_child(save_btn)
	else:
		if remote_has:
			var pull_btn := _make_button("Tải từ máy chủ", 52, _on_pull_and_load.bind(slot))
			pull_btn.disabled = _checking
			buttons.add_child(pull_btn)
		else:
			var load_btn := _make_button("Tải", 52, _on_load_pressed.bind(slot))
			load_btn.disabled = is_empty or is_corrupt or _checking
			buttons.add_child(load_btn)
	return panel


func _make_button(text: String, height: int, on_pressed: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(200, height)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 20)
	UiStyle.apply_button(b)
	if on_pressed.is_valid():
		b.pressed.connect(on_pressed)
	return b


# ---------- Hành động ----------
func _on_load_pressed(slot: int) -> void:
	if _checking:
		return
	var err := SaveService.load_from_slot(slot)
	if err != "":
		_set_hint(err, true)
		return
	close()
	slot_loaded.emit(slot)


func _on_save_pressed(slot: int, has_data: bool) -> void:
	# Slot đã có dữ liệu (trên máy hoặc trên máy chủ): bấm hai lần để ghi đè
	if has_data and _armed_slot != slot:
		_armed_slot = slot
		_set_hint("Slot %d đã có bản lưu. Bấm \"Ghi đè?\" để xác nhận." % slot, false)
		_refresh()
		return
	_armed_slot = -1
	var err := SaveService.save_to_slot(slot)
	if err != "":
		_set_hint(err, true)
	else:
		_set_hint("Đã lưu vào slot %d." % slot, false)
	_refresh()


func _on_pull_and_load(slot: int) -> void:
	_set_hint("Đang tải từ máy chủ...", false)
	var r := await SyncService.pull_slot(slot)
	if not r["ok"]:
		_set_hint(r["error"], true)
		return
	_on_load_pressed(slot)


func _on_keep_local(slot: int) -> void:
	_set_hint("Đang gửi bản trên máy lên máy chủ...", false)
	var r := await SyncService.resolve_keep_local(slot)
	if r["ok"]:
		_set_hint("Đã giữ bản trên máy và cập nhật máy chủ.", false)
	else:
		_set_hint(r["error"], true)
	_refresh()


func _on_use_remote(slot: int) -> void:
	_set_hint("Đang tải bản từ máy chủ...", false)
	var r := await SyncService.resolve_use_remote(slot)
	if r["ok"]:
		_set_hint("Đã thay bằng bản trên máy chủ. Bản cũ trên máy được giữ lại làm bản dự phòng.", false)
	else:
		_set_hint(r["error"], true)
	_refresh()


# ---------- Hiển thị ----------
func _sync_text(status: String, rem: Dictionary) -> String:
	if status == SyncService.ST_SYNCED:
		return "Đã đồng bộ với máy chủ"
	if status == SyncService.ST_PENDING:
		return "Chưa đồng bộ lên máy chủ"
	if status == SyncService.ST_REMOTE_NEWER:
		return "Máy chủ có bản mới hơn: %s" % _remote_line(rem)
	if status == SyncService.ST_REMOTE_ONLY:
		return "Chỉ có trên máy chủ: %s" % _remote_line(rem)
	if status == SyncService.ST_CONFLICT:
		return "Xung đột: máy chủ đang giữ một bản khác (%s)" % _remote_line(rem)
	return ""


func _sync_color(status: String) -> Color:
	if status == SyncService.ST_SYNCED:
		return COLOR_OK
	if status == SyncService.ST_CONFLICT:
		return COLOR_ERROR
	if status == SyncService.ST_PENDING or status == SyncService.ST_REMOTE_NEWER:
		return COLOR_WARN
	return UiStyle.MIST


func _remote_line(rem: Dictionary) -> String:
	var meta: Dictionary = rem.get("meta", {})
	return "%s · Bậc %d · Tháng %d · %s" % [
		meta.get("sect_name", "?"), int(meta.get("sect_rank", 0)), int(meta.get("month", 0)),
		_format_time(int(rem.get("updated_at", 0)))]


func _set_hint(msg: String, is_error: bool) -> void:
	footer_hint.text = msg
	var color: Color = UiStyle.MIST
	if is_error:
		color = COLOR_ERROR
	elif msg.begins_with("Đã "):
		color = COLOR_OK
	footer_hint.add_theme_color_override("font_color", color)


# saved_at là giờ UTC; cộng độ lệch múi giờ của máy để hiện giờ địa phương
func _format_time(unix: int) -> String:
	if unix <= 0:
		return ""
	var bias := int(Time.get_time_zone_from_system().get("bias", 0))
	return Time.get_datetime_string_from_unix_time(unix + bias * 60, true)