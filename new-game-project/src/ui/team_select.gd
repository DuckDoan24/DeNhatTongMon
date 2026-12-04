class_name TeamSelect
extends CanvasLayer

signal confirmed(party: Array, auto: bool)
signal cancelled

const SLOT_COUNT := 3
const SLOT_SIZE := 110        # ô vuông chứa avatar
const INFO_WIDTH := 340       # khung thông tin bên phải ô avatar
const ROW_HEIGHT := 56        # hàng đệ tử trong danh sách chọn
const ROW_AVATAR := 44        # avatar thu nhỏ trong danh sách

var color_ink := Color("#1E1E24")
var color_paper := Color("#F1E6CF")
var color_paper_dark := Color("#D9CBAE")
var color_gold := Color("#C9A227")
var color_mist := Color("#8B9199")
var color_danger := Color("#C0392B")

var roster: Array = []
var slots: Array = [null, null, null]    # mỗi phần tử là DiscipleData hoặc null
var active_slot := -1                    # ô đang mở danh sách (-1 là không ô nào)

var subtitle_label: Label
var slot_buttons: Array[Button] = []
var slot_avatars: Array[TextureRect] = []
var slot_infos: Array[PanelContainer] = []
var slot_names: Array[Label] = []
var slot_realms: Array[Label] = []
var slot_stats: Array[Label] = []
var hint_label: Label
var list_scroll: ScrollContainer
var list_box: VBoxContainer
var count_label: Label
var confirm_button: Button

var auto_button: Button
var show_auto := false       # hiện nút Đánh tự động (chỉ Bí Cảnh)
var can_auto := false        # bật được (cấp độ đã vượt qua)

func _ready() -> void:
	layer = 30
	_build_ui()
	visible = false


# ---------- API ----------

func open(level_name: String, new_roster: Array, p_show_auto: bool = false,
		p_can_auto: bool = false) -> void:
	roster = new_roster
	slots = [null, null, null]
	active_slot = -1
	show_auto = p_show_auto
	can_auto = p_can_auto
	auto_button.set_pressed_no_signal(false)
	subtitle_label.text = level_name
	visible = true
	_refresh()

func close() -> void:
	visible = false


# ---------- Dựng giao diện ----------

func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color(0, 0, 0, 0.6)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP     # chặn bấm xuyên xuống
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	
	var center := CenterContainer.new()
	backdrop.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	
	var window := PanelContainer.new()
	window.custom_minimum_size = Vector2(960, 560)
	window.add_theme_stylebox_override("panel", _box(color_paper, color_ink, 4, 8))
	center.add_child(window)
	
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	window.add_child(margin)
	
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	margin.add_child(vbox)
	
	# Tiêu đề
	var title := Label.new()
	title.text = "Chọn đệ tử xuất trận"
	title.add_theme_font_size_override("font_size", 32)
	title.add_theme_color_override("font_color", color_ink)
	vbox.add_child(title)
	
	subtitle_label = Label.new()
	subtitle_label.add_theme_font_size_override("font_size", 18)
	subtitle_label.add_theme_color_override("font_color", color_mist)
	vbox.add_child(subtitle_label)
	
	vbox.add_child(HSeparator.new())
	
	# Thân cửa sổ: cột ô + khu vực danh sách
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 24)
	vbox.add_child(body)
	
	# 3 hàng xếp dọc ở cạnh trái: [ô vuông avatar] [khung thông tin 3 dòng]
	var slots_col := VBoxContainer.new()
	slots_col.add_theme_constant_override("separation", 14)
	body.add_child(slots_col)
	for i in SLOT_COUNT:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		slots_col.add_child(row)
		
		# Ô vuông: hiện avatar khi đã chọn, hiện dấu + khi trống
		var b := Button.new()
		b.custom_minimum_size = Vector2(SLOT_SIZE, SLOT_SIZE)
		b.focus_mode = Control.FOCUS_NONE
		b.clip_text = true
		b.pressed.connect(_on_slot_pressed.bind(i))
		row.add_child(b)
		slot_buttons.append(b)
		var av := _make_avatar_rect(48)
		b.add_child(av)
		av.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 6)
		slot_avatars.append(av)
		
		# Khung thông tin: tên / cảnh giới - tư chất / chỉ số
		var info := PanelContainer.new()
		info.custom_minimum_size = Vector2(INFO_WIDTH, SLOT_SIZE)
		info.mouse_filter = Control.MOUSE_FILTER_STOP      # cho phép bấm vào khung để mở danh sách
		info.gui_input.connect(_on_info_input.bind(i))
		row.add_child(info)
		slot_infos.append(info)
		
		var info_margin := MarginContainer.new()
		info_margin.add_theme_constant_override("margin_left", 14)
		info_margin.add_theme_constant_override("margin_right", 10)
		info_margin.add_theme_constant_override("margin_top", 6)
		info_margin.add_theme_constant_override("margin_bottom", 6)
		info.add_child(info_margin)
		
		var lines := VBoxContainer.new()
		lines.alignment = BoxContainer.ALIGNMENT_CENTER
		lines.add_theme_constant_override("separation", 4)
		info_margin.add_child(lines)
		slot_names.append(_add_info_line(lines, 24))
		slot_realms.append(_add_info_line(lines, 17))
		slot_stats.append(_add_info_line(lines, 14))
	
	# Khu vực bên phải: gợi ý + danh sách đệ tử
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	body.add_child(right)
	
	hint_label = Label.new()
	hint_label.add_theme_font_size_override("font_size", 20)
	hint_label.add_theme_color_override("font_color", color_ink)
	right.add_child(hint_label)
	
	list_scroll = ScrollContainer.new()
	list_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(list_scroll)
	
	list_box = VBoxContainer.new()
	list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_box.add_theme_constant_override("separation", 8)
	list_scroll.add_child(list_box)
	
	# Hàng dưới: số đã chọn, Quay lại, Xác nhận
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 12)
	vbox.add_child(bottom)
	
	count_label = Label.new()
	count_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	count_label.add_theme_font_size_override("font_size", 20)
	count_label.add_theme_color_override("font_color", color_ink)
	bottom.add_child(count_label)
	
	auto_button = Button.new()
	auto_button.text = "Đánh tự động"
	auto_button.toggle_mode = true
	auto_button.custom_minimum_size = Vector2(190, 48)
	auto_button.focus_mode = Control.FOCUS_NONE
	_style_button(auto_button)
	auto_button.add_theme_stylebox_override("hover_pressed", _box(Color("#EBD98F"), color_gold, 4, 6))
	auto_button.toggled.connect(func(_on: bool): _refresh())
	bottom.add_child(auto_button)
	
	var back_button := Button.new()
	back_button.text = "Quay lại"
	back_button.custom_minimum_size = Vector2(150, 48)
	back_button.focus_mode = Control.FOCUS_NONE
	_style_button(back_button)
	back_button.pressed.connect(func(): cancelled.emit())
	bottom.add_child(back_button)
	
	confirm_button = Button.new()
	confirm_button.text = "Xác nhận"
	confirm_button.custom_minimum_size = Vector2(180, 48)
	confirm_button.focus_mode = Control.FOCUS_NONE
	_style_button(confirm_button)
	confirm_button.pressed.connect(_on_confirm_pressed)
	bottom.add_child(confirm_button)


# ---------- Cập nhật hiển thị ----------

func _refresh() -> void:
	_refresh_slots()
	_rebuild_list()
	
	var chosen := _chosen_count()
	count_label.text = "Đã chọn %d / %d" % [chosen, SLOT_COUNT]
	confirm_button.disabled = chosen < _required_count()
	_refresh_auto_button()


func _refresh_slots() -> void:
	for i in SLOT_COUNT:
		var b := slot_buttons[i]
		var d: DiscipleData = slots[i]
		var filled := d != null
		
		_set_avatar(slot_avatars[i], d)
		slot_avatars[i].visible = filled
		b.add_theme_font_size_override("font_size", 56)
		b.text = "" if filled else "+"
		
		var name_color := color_ink if filled else color_mist
		slot_names[i].add_theme_color_override("font_color", name_color)
		slot_realms[i].add_theme_color_override("font_color", color_ink if filled else color_mist)
		slot_stats[i].add_theme_color_override("font_color", color_ink)
		if filled:
			slot_names[i].text = d.display_name
			slot_realms[i].text = _realm_text(d)
			slot_stats[i].text = _stats_text(d)
			slot_infos[i].tooltip_text = _stats_tooltip(d)
		else:
			slot_names[i].text = "Ô trống"
			slot_realms[i].text = "Bấm để chọn đệ tử"
			slot_stats[i].text = ""
			slot_infos[i].tooltip_text = ""
		
		_style_slot(b, i == active_slot, filled)
		_style_info(slot_infos[i], i == active_slot, filled)


func _refresh_auto_button() -> void:
	auto_button.visible = show_auto
	auto_button.disabled = not can_auto
	if not can_auto:
		if auto_button.button_pressed:
			auto_button.button_pressed = false
		auto_button.tooltip_text = "Cần chiến thắng cấp độ này bằng tay trước."
	else:
		auto_button.tooltip_text = "Cả đội tự động vượt ải, nhận 80% Linh thạch. Đệ tử bận cho tới hết tháng."
	confirm_button.text = "Bắt đầu tự động" if auto_button.button_pressed else "Xác nhận"


func _rebuild_list() -> void:
	for c in list_box.get_children():
		list_box.remove_child(c)
		c.queue_free()
	
	if active_slot < 0:
		hint_label.text = "Bấm vào ô + bên trái để chọn đệ tử xuất trận."
		list_scroll.visible = false
		return
	
	hint_label.text = "Chọn đệ tử cho ô %d:" % (active_slot + 1)
	list_scroll.visible = true
	
	if slots[active_slot] != null:
		var clear_btn := Button.new()
		clear_btn.text = "Bỏ chọn đệ tử này"
		clear_btn.custom_minimum_size = Vector2(0, 44)
		clear_btn.focus_mode = Control.FOCUS_NONE
		_style_button(clear_btn)
		clear_btn.add_theme_color_override("font_color", color_danger)
		clear_btn.add_theme_color_override("font_hover_color", color_danger)
		clear_btn.pressed.connect(_on_clear_pressed)
		list_box.add_child(clear_btn)
	
	for d in roster:
		var taken := _is_in_other_slot(d, active_slot)
		var current: bool = d == slots[active_slot]
		list_box.add_child(_make_list_row(d, taken, current))


# Hàng thu nhỏ: [avatar] tên - cảnh giới            (ghi chú trạng thái)
func _make_list_row(d: DiscipleData, taken: bool, current: bool) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, ROW_HEIGHT)
	b.focus_mode = Control.FOCUS_NONE
	b.disabled = taken
	b.tooltip_text = _stats_tooltip(d)
	_style_row(b, current)
	b.pressed.connect(_on_disciple_pressed.bind(d))
	
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE      # để nút nhận chuột
	h.add_theme_constant_override("separation", 10)
	b.add_child(h)
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 6)
	
	var av := _make_avatar_rect(22)
	av.custom_minimum_size = Vector2(ROW_AVATAR, ROW_AVATAR)
	av.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_set_avatar(av, d)
	h.add_child(av)
	
	var text_color := color_mist if taken else color_ink
	var l := Label.new()
	l.text = "%s  ·  %s" % [d.display_name, d.realm_text()]
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.add_theme_font_size_override("font_size", 18)
	l.add_theme_color_override("font_color", text_color)
	h.add_child(l)
	
	if taken or current:
		var note := Label.new()
		note.text = "đã chọn ở ô khác" if taken else "đang chọn"
		note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		note.add_theme_font_size_override("font_size", 14)
		note.add_theme_color_override("font_color", color_mist)
		h.add_child(note)
	return b


# ---------- Avatar và văn bản thông tin ----------

# TextureRect phủ kín khung; nếu đệ tử chưa có avatar thì hiện chữ cái đầu của tên
func _make_avatar_rect(initial_size: int) -> TextureRect:
	var av := TextureRect.new()
	av.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	av.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	av.clip_contents = true
	av.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := Label.new()
	l.name = "Initial"
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", initial_size)
	l.add_theme_color_override("font_color", color_ink)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	av.add_child(l)
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return av


func _set_avatar(av: TextureRect, d: DiscipleData) -> void:
	av.texture = d.school.avatar if d != null else null
	var initial := av.get_node("Initial") as Label
	initial.text = d.display_name.left(1) if d != null and d.school.avatar == null else ""


func _add_info_line(parent: VBoxContainer, font_size: int) -> Label:
	var l := Label.new()
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color_ink)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


# Hàng 2: cảnh giới - tư chất
func _realm_text(d: DiscipleData) -> String:
	return "%s - %s" % [d.realm_text(), d.quality]


# Hàng 3: chỉ số cơ bản (viết tắt cho vừa khung, đầy đủ nằm trong tooltip)
func _stats_text(d: DiscipleData) -> String:
	return "Máu %d  ·  SM %d  ·  LL %d  ·  DC %d  ·  Tầm %d" % [
		d.max_health, d.strength, d.max_energy, d.move_range, d.attack_range]


func _stats_tooltip(d: DiscipleData) -> String:
	return "%s  ·  %s\nMáu: %d\nSức mạnh: %d\nLinh lực: %d\nBước di chuyển: %d\nTầm đánh thường: %d" % [
		d.display_name, d.school.name,
		d.max_health, d.strength, d.max_energy, d.move_range, d.attack_range]


func _chosen_count() -> int:
	var n := 0
	for d in slots:
		if d != null:
			n += 1
	return n


# Cần chọn đủ 3, hoặc đủ số đệ tử hiện có nếu ít hơn 3
func _required_count() -> int:
	if GameState.tutorial_active():
		return mini(SLOT_COUNT, roster.size())
	return 1


func _is_in_other_slot(d: DiscipleData, slot: int) -> bool:
	for i in SLOT_COUNT:
		if i != slot and slots[i] == d:
			return true
	return false


# ---------- Thao tác ----------

func _on_slot_pressed(i: int) -> void:
	active_slot = -1 if active_slot == i else i     # bấm lại ô đang mở thì đóng danh sách
	_refresh()


func _on_info_input(event: InputEvent, i: int) -> void:
	if event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT:
		_on_slot_pressed(i)


func _on_disciple_pressed(d: DiscipleData) -> void:
	if active_slot < 0:
		return
	slots[active_slot] = d
	active_slot = -1
	_refresh()


func _on_clear_pressed() -> void:
	if active_slot >= 0:
		slots[active_slot] = null
	active_slot = -1
	_refresh()


func _on_confirm_pressed() -> void:
	var party: Array = []
	for d in slots:
		if d != null:
			party.append(d)
	confirmed.emit(party, auto_button.button_pressed and can_auto)


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and not event.echo \
			and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		cancelled.emit()


# ---------- Kiểu hiển thị ----------

func _style_slot(b: Button, active: bool, filled: bool) -> void:
	var bg := Color("#FBF4E4") if filled else color_paper_dark
	var border := color_gold if active else color_ink
	var width := 5 if active else 3
	b.add_theme_stylebox_override("normal", _box(bg, border, width, 6))
	b.add_theme_stylebox_override("hover", _box(Color("#FFFFFF"), color_gold, 4, 6))
	b.add_theme_stylebox_override("pressed", _box(Color("#EBD98F"), color_gold, 5, 6))
	for state in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(state, color_ink)


func _style_info(p: PanelContainer, active: bool, filled: bool) -> void:
	var bg := Color("#FBF4E4") if filled else color_paper_dark
	var border := color_gold if active else color_ink
	p.add_theme_stylebox_override("panel", _box(bg, border, 5 if active else 3, 6))


func _style_row(b: Button, current: bool) -> void:
	var border := color_gold if current else color_ink
	var bg := Color("#EBD98F") if current else Color("#FBF4E4")
	b.add_theme_stylebox_override("normal", _box(bg, border, 3, 6))
	b.add_theme_stylebox_override("hover", _box(Color("#FFFFFF"), color_gold, 3, 6))
	b.add_theme_stylebox_override("pressed", _box(Color("#EBD98F"), color_gold, 4, 6))
	b.add_theme_stylebox_override("disabled", _box(color_paper_dark, color_mist, 2, 6))
	for state in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(state, color_ink)
	b.add_theme_color_override("font_disabled_color", color_mist)


func _style_button(b: Button) -> void:
	b.add_theme_stylebox_override("normal", _box(Color("#FBF4E4"), color_ink, 3, 6))
	b.add_theme_stylebox_override("hover", _box(Color("#FFFFFF"), color_gold, 3, 6))
	b.add_theme_stylebox_override("pressed", _box(Color("#EBD98F"), color_gold, 4, 6))
	b.add_theme_stylebox_override("disabled", _box(color_paper_dark, color_mist, 2, 6))
	b.add_theme_font_size_override("font_size", 20)
	for state in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(state, color_ink)
	b.add_theme_color_override("font_disabled_color", color_mist)


func _box(bg: Color, border: Color, border_w: int, radius: int = 4) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(radius)
	return s
