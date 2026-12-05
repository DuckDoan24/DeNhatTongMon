class_name BaseWindow
extends Control

signal closed

var window_size := Vector2(900, 560)    # lớp con đặt trong _init()
var title_label: Label
var content: VBoxContainer
var footer: HBoxContainer
var footer_hint: Label
var close_button: Button
var upgrade_id := ""
var upgrade_button: Button


func _ready() -> void:
	_build_chrome()
	_build_content(content)
	visible = false


# Lớp con ghi đè: đổ nội dung vào `parent`
func _build_content(_parent: VBoxContainer) -> void:
	pass


# Lớp con ghi đè: cập nhật hiển thị khi cửa sổ mở
func _on_open() -> void:
	pass


func open_window() -> void:
	visible = true
	_on_open()


func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func _build_chrome() -> void:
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
	window.custom_minimum_size = window_size
	window.add_theme_stylebox_override("panel", UiStyle.panel())
	center.add_child(window)

	var margin := MarginContainer.new()
	var pad := UiStyle.window_pad()      # khung ảnh đã có lề sẵn nên chỉ cần lề nhỏ
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, pad)
	window.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	margin.add_child(vbox)

	title_label = Label.new()
	title_label.add_theme_font_size_override("font_size", 36)
	title_label.add_theme_color_override("font_color", UiStyle.INK)
	vbox.add_child(title_label)

	if not UiStyle.has_tex(UiStyle.PANEL_PATH):
		vbox.add_child(HSeparator.new())     # khung ảnh đã có đường kẻ tiêu đề vẽ sẵn

	content = VBoxContainer.new()
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 12)
	vbox.add_child(content)

	footer = HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	vbox.add_child(footer)

	footer_hint = Label.new()
	footer_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	footer_hint.add_theme_font_size_override("font_size", 18)
	footer_hint.add_theme_color_override("font_color", UiStyle.MIST)
	footer.add_child(footer_hint)

	close_button = Button.new()
	close_button.text = "Đóng"
	close_button.custom_minimum_size = Vector2(160, 52)
	close_button.focus_mode = Control.FOCUS_NONE
	close_button.add_theme_font_size_override("font_size", 20)
	UiStyle.apply_button(close_button)
	close_button.pressed.connect(close)
	footer.add_child(close_button)


# ---------- Nút nâng cấp dùng chung ----------

func _add_upgrade_footer(building_id: String) -> void:
	upgrade_id = building_id
	upgrade_button = Button.new()
	upgrade_button.custom_minimum_size = Vector2(280, 52)
	upgrade_button.focus_mode = Control.FOCUS_NONE
	upgrade_button.add_theme_font_size_override("font_size", 20)
	UiStyle.apply_button(upgrade_button)
	upgrade_button.pressed.connect(_on_upgrade_pressed)
	footer.add_child(upgrade_button)
	footer.move_child(upgrade_button, close_button.get_index())
	GameState.stats_changed.connect(_refresh_upgrade)
	GameState.buildings_changed.connect(_refresh_upgrade)
	_refresh_upgrade()


func _refresh_upgrade() -> void:
	if upgrade_id == "" or upgrade_button == null:
		return
	var reason := GameState.upgrade_block_reason(upgrade_id)
	if GameState.get_level(upgrade_id) >= GameState.max_building_level():
		upgrade_button.text = "Nâng cấp"
	else:
		upgrade_button.text = "Nâng cấp (%d Linh thạch)" % GameState.upgrade_cost(upgrade_id)
	upgrade_button.disabled = reason != ""
	upgrade_button.tooltip_text = reason
	footer_hint.text = reason


func _on_upgrade_pressed() -> void:
	var err := GameState.upgrade_building(upgrade_id)
	if err == "":
		# Các tín hiệu vừa làm hiện lại lý do; ghi đè bằng thông báo thành công
		footer_hint.text = "Đã nâng cấp lên Cấp %d." % GameState.get_level(upgrade_id)
	else:
		footer_hint.text = err


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and not event.echo \
			and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close()
