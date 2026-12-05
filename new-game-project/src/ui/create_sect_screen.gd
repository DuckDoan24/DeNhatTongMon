class_name CreateSectScreen
extends CanvasLayer

# Màn tạo tông môn: nhập tên, chọn tối đa 3 trường phái và tick "Thực hiện hướng dẫn tân thủ"
# (tick: 2 đệ tử trung thành + Vân Trưởng lão dẫn dắt; bỏ tick: không có đệ tử nào).

signal confirmed(sect_name: String, schools: Array, with_tutorial: bool)
signal cancelled

const MAX_SCHOOLS := 3
const MAX_NAME_LENGTH := 20

var name_edit: LineEdit
var school_checks := {}              # {tên hệ phái: CheckButton}
var hint_label: Label
var create_button: Button
var tutorial_check: CheckButton


func _ready() -> void:
	layer = 26                       # trên StartMenu (25)
	_build_ui()
	visible = false


func open() -> void:
	name_edit.text = ""
	for key in school_checks:
		school_checks[key].set_pressed_no_signal(false)
	tutorial_check.set_pressed_no_signal(true)       # mặc định bật hướng dẫn
	_refresh()
	visible = true
	name_edit.grab_focus()


func close() -> void:
	visible = false


# ---------- Dựng giao diện ----------

func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = UiStyle.PAPER
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	bg.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	center.add_child(_build_form())


func _panel_shell() -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(760, 0)
	panel.add_theme_stylebox_override("panel", UiStyle.panel())
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 32)
	panel.add_child(margin)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	margin.add_child(vbox)
	# Trả về vbox; panel là cha xa nhất để thêm vào CenterContainer
	vbox.set_meta("shell", panel)
	return vbox


func _build_form() -> Control:
	var vbox := _panel_shell()
	vbox.add_child(_label("Tạo tông môn", 44, UiStyle.INK, true))
	vbox.add_child(HSeparator.new())

	vbox.add_child(_label("Tên tông môn", 22, UiStyle.INK, false))
	name_edit = LineEdit.new()
	name_edit.placeholder_text = "Nhập tên tông môn"
	name_edit.max_length = MAX_NAME_LENGTH
	name_edit.custom_minimum_size = Vector2(0, 52)
	name_edit.add_theme_font_size_override("font_size", 24)
	name_edit.text_changed.connect(func(_t: String): _refresh())
	vbox.add_child(name_edit)

	vbox.add_child(_label("Trường phái chủ đạo (chọn 1 đến %d)" % MAX_SCHOOLS, 22, UiStyle.INK, false))
	vbox.add_child(_label("Đệ tử thuộc trường phái của tông môn được cộng thêm 20% điểm thành thục khi tập luyện.",
		16, UiStyle.MIST, false, true))
	var school_id: Array = []
	for id in Db.schools.keys():
		school_id.append(id)
	for id in school_id:
		var cb := CheckButton.new()
		cb.text = Db.school(id).name
		cb.focus_mode = Control.FOCUS_NONE
		cb.add_theme_font_size_override("font_size", 24)
		cb.toggled.connect(_on_school_toggled.bind(id))
		UiStyle.apply_button(cb, "slot")
		vbox.add_child(cb)
		school_checks[id] = cb

	vbox.add_child(HSeparator.new())
	tutorial_check = CheckButton.new()
	tutorial_check.text = "Thực hiện hướng dẫn tân thủ"
	tutorial_check.button_pressed = true
	tutorial_check.focus_mode = Control.FOCUS_NONE
	tutorial_check.add_theme_font_size_override("font_size", 24)
	UiStyle.apply_button(tutorial_check, "slot")
	vbox.add_child(tutorial_check)
	vbox.add_child(_label(
		"Bật: bắt đầu với 2 đệ tử trung thành, Vân Trưởng lão chỉ từng bước từ chiêu mộ, Bí Cảnh, tu luyện tới học công pháp. "
		+ "Tắt: tông môn khởi đầu không có đệ tử nào.", 16, UiStyle.MIST, false, true))

	hint_label = _label("", 18, Color("#C0392B"), false)
	vbox.add_child(hint_label)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	vbox.add_child(row)
	var back := _button("Quay lại", 20, Vector2(200, 56))
	back.pressed.connect(func(): cancelled.emit())
	row.add_child(back)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	create_button = _button("Tạo tông môn", 24, Vector2(280, 56))
	create_button.pressed.connect(_finish)
	row.add_child(create_button)
	return vbox.get_meta("shell")


# ---------- Thao tác ----------

func _selected() -> Array:
	var out: Array = []
	for key in school_checks:
		if school_checks[key].button_pressed:
			out.append(key)
	return out


func _on_school_toggled(pressed: bool, school_name: String) -> void:
	if pressed and _selected().size() > MAX_SCHOOLS:
		school_checks[school_name].set_pressed_no_signal(false)
	_refresh()


# Chuỗi rỗng nếu hợp lệ, ngược lại là lý do
func _error() -> String:
	if name_edit.text.strip_edges() == "":
		return "Hãy đặt tên cho tông môn."
	if _selected().is_empty():
		return "Hãy chọn ít nhất một trường phái."
	return ""


func _refresh() -> void:
	if create_button == null:
		return
	var err := _error()
	create_button.disabled = err != ""
	hint_label.text = err


func _finish() -> void:
	if _error() != "":
		return
	confirmed.emit(name_edit.text.strip_edges(), _selected(), tutorial_check.button_pressed)


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and not event.echo \
			and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		cancelled.emit()


# ---------- Tiện ích dựng UI ----------

func _label(text: String, size: int, color: Color, centered: bool, wrap: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if centered:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(680, 0)
	return l


func _button(text: String, size: int, min_size: Vector2) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", size)
	UiStyle.apply_button(b)
	return b
