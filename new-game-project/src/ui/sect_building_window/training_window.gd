class_name TrainingWindow
extends BaseWindow

const COLUMNS := 3
const BIG := 124           # cạnh ô vuông lớn
const SMALL := 64          # cạnh ô vuông nhỏ (chọn công pháp)
const BAR_HEIGHT := 20     # thanh tiến trình nhỏ dưới ô đệ tử
const ENTRY_HEIGHT := 56   # hàng trong lớp chọn
const ENTRY_ICON := 40     # icon ở đầu mỗi lựa chọn
const COLOR_ADD := Color("#2F8F7B")   # phần điểm sẽ nhận thêm trong tháng
const TITLES := {"tu_linh": "Tụ Linh Trận", "dien_vo": "Diễn Võ Trường", "bi_canh": "Bí Cảnh"}

var building_id := "tu_linh"
var with_technique := false          # chỉ Diễn Võ Trường có ô chọn công pháp

var info_label: Label
var message_label: Label
var grid: GridContainer
var big_buttons: Array[Button] = []
var small_buttons: Array[Button] = []
var big_icons: Array[TextureRect] = []       # icon đệ tử trong ô lớn
var small_icons: Array[TextureRect] = []     # icon công pháp trong ô nhỏ
var bar_roots: Array[Control] = []
var bar_previews: Array[ProgressBar] = []    # thanh nền: hiện hiện tại + sắp nhận
var bar_currents: Array[ProgressBar] = []    # thanh phủ lên: chỉ hiện hiện tại
var bar_labels: Array[Label] = []

var picker: Control                  # lớp chọn đệ tử hoặc công pháp, nằm đè lên cửa sổ
var picker_title: Label
var picker_list: VBoxContainer


func _init(p_building_id: String = "tu_linh") -> void:
	building_id = p_building_id
	with_technique = building_id == "dien_vo"
	window_size = Vector2(980, 700)


func _build_content(parent: VBoxContainer) -> void:
	title_label.text = TITLES.get(building_id, "Luyện tập")

	info_label = Label.new()
	info_label.add_theme_font_size_override("font_size", 18)
	info_label.add_theme_color_override("font_color", UiStyle.INK)
	parent.add_child(info_label)

	var hint := Label.new()
	hint.text = "Bấm ô + để chọn đệ tử. Kết quả được nhận khi bấm Sang tháng."
	hint.add_theme_font_size_override("font_size", 16)
	hint.add_theme_color_override("font_color", UiStyle.MIST)
	parent.add_child(hint)

	# Lưới 3x3 nằm giữa cửa sổ
	var center := CenterContainer.new()
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(center)

	grid = GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", 28)
	grid.add_theme_constant_override("v_separation", 18)
	center.add_child(grid)

	for i in GameState.MAX_SLOTS:
		var cell := HBoxContainer.new()
		cell.add_theme_constant_override("separation", 6)
		grid.add_child(cell)

		# Cột trái: ô đệ tử (chỉ icon) và thanh tiến trình nhỏ bên dưới
		var left := VBoxContainer.new()
		left.add_theme_constant_override("separation", 4)
		cell.add_child(left)

		var big := Button.new()
		big.custom_minimum_size = Vector2(BIG, BIG)
		big.focus_mode = Control.FOCUS_NONE
		big.clip_text = true
		big.pressed.connect(_on_big_pressed.bind(i))
		left.add_child(big)
		big_buttons.append(big)
		var big_icon := _make_icon_rect(48)
		big.add_child(big_icon)
		big_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 6)
		big_icons.append(big_icon)

		_add_progress_bar(left)

		if with_technique:
			# Ô công pháp căn thẳng hàng với ô đệ tử, không bị kéo theo chiều cao thanh tiến trình
			var holder := CenterContainer.new()
			holder.custom_minimum_size = Vector2(SMALL, BIG)
			holder.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			cell.add_child(holder)

			var small := Button.new()
			small.custom_minimum_size = Vector2(SMALL, SMALL)
			small.focus_mode = Control.FOCUS_NONE
			small.clip_text = true
			small.pressed.connect(_on_small_pressed.bind(i))
			holder.add_child(small)
			small_buttons.append(small)
			var small_icon := _make_icon_rect(20)
			small.add_child(small_icon)
			small_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 5)
			small_icons.append(small_icon)

	message_label = Label.new()
	message_label.add_theme_font_size_override("font_size", 18)
	message_label.add_theme_color_override("font_color", UiStyle.INK)
	parent.add_child(message_label)

	_build_picker()
	_add_upgrade_footer(building_id)

	GameState.training_changed.connect(_refresh)
	GameState.stats_changed.connect(_refresh)
	GameState.buildings_changed.connect(_refresh)
	GameState.roster_changed.connect(_refresh)
	_refresh()


func _on_open() -> void:
	message_label.text = ""
	picker.visible = false
	_refresh()


func close() -> void:
	picker.visible = false
	super()


# Esc đóng lớp chọn trước, rồi mới đóng cửa sổ
func _unhandled_key_input(event: InputEvent) -> void:
	if visible and picker.visible and event is InputEventKey and event.pressed \
			and not event.echo and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		picker.visible = false
		return
	super(event)


# ---------- Cập nhật hiển thị ----------

func _refresh() -> void:
	if grid == null:
		return
	var level := GameState.get_level(building_id)
	var cap := GameState.slot_capacity(building_id)
	var slots := GameState.get_slots(building_id)

	var used := 0
	for i in cap:
		if slots[i]["disciple"] != null:
			used += 1

	var base_points := 0
	var points_label := ""
	if with_technique:
		base_points = GameState.MASTERY_POINTS[level - 1]
		points_label = "Điểm thành thục: %d mỗi tháng (đúng trường phái tông môn +20%%)" % base_points
	else:
		base_points = GameState.TU_VI_POINTS[level - 1]
		points_label = "Điểm tu vi: %d mỗi tháng" % base_points
	info_label.text = "Cấp %d (tối đa %d ở Bậc %d)   ·   Sức chứa: %d / %d   ·   %s" % [
		level, GameState.max_building_level(), GameState.sect_rank, used, cap, points_label]

	for i in GameState.MAX_SLOTS:
		_refresh_slot(i, i < cap, slots[i])
	_refresh_upgrade()


func _refresh_slot(i: int, unlocked: bool, slot: Dictionary) -> void:
	var d: DiscipleData = slot["disciple"]
	var tech: String = slot["technique"]
	var big := big_buttons[i]
	UiStyle.apply_button(big, "slot")   # đặt lại kiểu ô vuông trước khi chỉnh theo trạng thái
	big_icons[i].visible = false

	if not unlocked:
		big.disabled = true
		big.text = "Khóa"
		big.add_theme_font_size_override("font_size", 18)
		big.tooltip_text = "Cần nâng cấp công trình để mở ô này."
	elif d == null:
		big.disabled = false
		big.text = "+"
		big.add_theme_font_size_override("font_size", 64)
		big.tooltip_text = "Chọn đệ tử"
	else:
		big.disabled = false
		big.text = ""                                   # chỉ hiện icon
		_set_icon(big_icons[i], d.school.avatar, d.display_name.left(1))
		big_icons[i].visible = true
		big.add_theme_stylebox_override("normal", UiStyle.flat(Color("#FBF4E4"), d.color, 5))
		big.tooltip_text = "%s · %s · %s\nBấm để đổi hoặc bỏ chọn." % [
			d.display_name, d.school.name, d.realm_text()]

	_refresh_bar(i, unlocked, d, tech)

	if with_technique:
		var small := small_buttons[i]
		UiStyle.apply_button(small, "slot")
		small_icons[i].visible = false
		small.text = ""
		if not unlocked:
			small.disabled = true
			small.tooltip_text = ""
		elif d == null:
			small.disabled = true
			small.text = "+"
			small.add_theme_font_size_override("font_size", 28)
			small.tooltip_text = "Hãy chọn đệ tử trước."
		elif tech == "":
			small.disabled = false
			small.text = "+"
			small.add_theme_font_size_override("font_size", 28)
			# viền đỏ nhắc người chơi chưa chọn công pháp
			small.add_theme_stylebox_override("normal",
				UiStyle.flat(Color("#FBF4E4"), Color("#C0392B"), 3))
			small.tooltip_text = "Chưa chọn công pháp. Bấm để chọn."
		else:
			var t: TechniqueData = Db.technique(tech)
			var pts := GameState.get_mastery(d, tech)
			small.disabled = false
			_set_icon(small_icons[i], t.icon, t.short_name)    # chỉ hiện icon
			small_icons[i].visible = true
			small.tooltip_text = "%s\n%s (%d điểm)" % [t.display_name, t.level_name(pts), pts]


# ---------- Thanh tiến trình dưới ô đệ tử ----------

# Hai thanh chồng lên nhau: thanh nền (xanh) = hiện tại + sắp nhận,
# thanh phủ (vàng) = hiện tại. Phần xanh lộ ra chính là điểm sẽ nhận thêm.
func _add_progress_bar(parent: VBoxContainer) -> void:
	var root := Control.new()
	root.custom_minimum_size = Vector2(BIG, BAR_HEIGHT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP          # để hiện tooltip
	parent.add_child(root)

	var preview := _make_slim_bar(COLOR_ADD, UiStyle.flat(UiStyle.INK, UiStyle.INK, 2, 3))
	root.add_child(preview)
	preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var current := _make_slim_bar(UiStyle.GOLD, StyleBoxEmpty.new())
	root.add_child(current)
	current.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", Color.WHITE)
	label.add_theme_color_override("font_outline_color", UiStyle.INK)
	label.add_theme_constant_override("outline_size", 3)
	root.add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	bar_roots.append(root)
	bar_previews.append(preview)
	bar_currents.append(current)
	bar_labels.append(label)


func _make_slim_bar(fill: Color, background: StyleBox) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("background", background)
	bar.add_theme_stylebox_override("fill", UiStyle.flat(fill, fill, 0, 3))
	return bar


# Hiển thị "hiện tại + sắp nhận / mốc cấp kế tiếp".
# Tụ Linh Trận: điểm tu vi / mốc cảnh giới kế. Diễn Võ Trường: điểm thành thục / mốc cấp thành thục kế.
func _refresh_bar(i: int, unlocked: bool, d: DiscipleData, tech: String) -> void:
	var root := bar_roots[i]
	# Ẩn bằng độ trong suốt (không dùng visible) để các hàng của lưới không bị nhảy chiều cao
	if not unlocked or d == null or (with_technique and tech == ""):
		root.modulate.a = 0.0
		root.tooltip_text = ""
		return
	root.modulate.a = 1.0

	var cur := 0
	var add := 0
	var nxt := -1                       # -1 nghĩa là đã ở mốc cao nhất
	var what := ""
	if with_technique:
		what = "Thành thục"
		cur = GameState.get_mastery(d, tech)
		add = GameState.preview_mastery(d)
		var thresholds: Array = TechniqueData.MASTERY_THRESHOLDS
		var level: int = Db.technique(tech).level_index(cur)
		if level < thresholds.size() - 1:
			nxt = thresholds[level + 1]
	else:
		what = "Tu vi"
		cur = d.cultivation_points
		add = GameState.preview_tu_vi(d)
		nxt = d.next_realm_threshold()

	var bar_max := float(nxt) if nxt > 0 else maxf(1.0, float(cur + add))
	bar_previews[i].max_value = bar_max
	bar_previews[i].value = cur + add
	bar_currents[i].max_value = bar_max
	bar_currents[i].value = cur

	var next_text := str(nxt) if nxt > 0 else "Tối đa"
	bar_labels[i].text = "%d + %d / %s" % [cur, add, next_text]
	bar_labels[i].add_theme_color_override("font_color", UiStyle.INK2)
	root.tooltip_text = "%s: %d (hiện tại) + %d (nhận cuối tháng) / %s" % [what, cur, add, next_text]


# ---------- Icon ----------

# TextureRect phủ kín khung; chưa có texture thì hiện chữ cái đầu làm tạm
func _make_icon_rect(initial_size: int) -> TextureRect:
	var icon := TextureRect.new()
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	icon.clip_contents = true
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE      # để nút nhận chuột
	var l := Label.new()
	l.name = "Initial"
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", initial_size)
	l.add_theme_color_override("font_color", UiStyle.INK)
	icon.add_child(l)
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return icon


func _set_icon(icon: TextureRect, tex: Texture2D, fallback_text: String) -> void:
	icon.texture = tex
	(icon.get_node("Initial") as Label).text = "" if tex != null else fallback_text


# ---------- Lớp chọn (đệ tử, công pháp) ----------

func _build_picker() -> void:
	picker = Control.new()
	picker.visible = false
	add_child(picker)                 # thêm sau cùng nên nằm trên các thành phần còn lại
	picker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.5)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	picker.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	picker.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(660, 480)
	panel.add_theme_stylebox_override("panel", UiStyle.panel())
	center.add_child(panel)

	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, UiStyle.window_pad())
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	picker_title = Label.new()
	picker_title.add_theme_font_size_override("font_size", 26)
	picker_title.add_theme_color_override("font_color", UiStyle.INK)
	vbox.add_child(picker_title)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)

	picker_list = VBoxContainer.new()
	picker_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picker_list.add_theme_constant_override("separation", 8)
	scroll.add_child(picker_list)

	var cancel := Button.new()
	cancel.text = "Hủy"
	cancel.custom_minimum_size = Vector2(0, 48)
	cancel.focus_mode = Control.FOCUS_NONE
	cancel.add_theme_font_size_override("font_size", 20)
	UiStyle.apply_button(cancel)
	cancel.pressed.connect(func(): picker.visible = false)
	vbox.add_child(cancel)


# entries: mảng {"text": String, "disabled": bool, "action": Callable,
#                "icon": Texture2D (tùy chọn), "initial": String (chữ thay icon khi icon null)}
# Mục không có khóa "icon" (như "Bỏ chọn...") sẽ không hiện icon.
func _open_picker(title: String, entries: Array) -> void:
	picker_title.text = title
	for c in picker_list.get_children():
		picker_list.remove_child(c)
		c.queue_free()
	for e in entries:
		var disabled: bool = e.get("disabled", false)
		var b := Button.new()
		b.custom_minimum_size = Vector2(0, ENTRY_HEIGHT)
		b.focus_mode = Control.FOCUS_NONE
		UiStyle.apply_button(b, "row")
		b.disabled = disabled
		b.pressed.connect(_on_picker_choice.bind(e["action"]))
		picker_list.add_child(b)

		var h := HBoxContainer.new()
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE      # để nút nhận chuột
		h.add_theme_constant_override("separation", 12)
		b.add_child(h)
		h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 6)

		if e.has("icon"):
			var icon := _make_icon_rect(22)
			icon.custom_minimum_size = Vector2(ENTRY_ICON, ENTRY_ICON)
			icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			_set_icon(icon, e["icon"], e.get("initial", ""))
			if disabled:
				icon.modulate = Color(1, 1, 1, 0.5)
			h.add_child(icon)

		var l := Label.new()
		l.text = e["text"]
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.add_theme_font_size_override("font_size", 18)
		l.add_theme_color_override("font_color", UiStyle.MIST if disabled else UiStyle.INK)
		h.add_child(l)
	picker.visible = true


func _on_picker_choice(action: Callable) -> void:
	picker.visible = false
	action.call()


# ---------- Thao tác ----------

func _on_big_pressed(i: int) -> void:
	if i >= GameState.slot_capacity(building_id):
		return
	var slot: Dictionary = GameState.get_slots(building_id)[i]
	var current: DiscipleData = slot["disciple"]
	var entries: Array = []
	if current != null:
		entries.append({"text": "Bỏ chọn đệ tử này", "action": _clear_slot.bind(i)})
	for d in GameState.roster:
		entries.append(_disciple_entry(d, i, current))
	_open_picker("Chọn đệ tử cho ô %d" % (i + 1), entries)


func _disciple_entry(d: DiscipleData, i: int, current: DiscipleData) -> Dictionary:
	var text := "%s   ·   %s   ·   %s" % [d.display_name, d.school.name, d.realm_text()]
	var disabled := false
	if d == current:
		text += "   (đang chọn)"
	else:
		var where := d.busy_in
		if where != "":
			text += "   (%s)" % TITLES.get(where, where)
			disabled = true
		elif d.injury:
			text += "   (Ngoại thương)"
			disabled = true
		elif with_technique and GameState.techniques_for(d).is_empty():
			text += "   (chưa có công pháp phù hợp)"
			disabled = true
	return {"text": text, "disabled": disabled, "action": _assign.bind(i, d),
		"icon": d.school.avatar, "initial": d.display_name.left(1)}


func _on_small_pressed(i: int) -> void:
	var slot: Dictionary = GameState.get_slots(building_id)[i]
	var d: DiscipleData = slot["disciple"]
	if d == null:
		message_label.text = "Hãy chọn đệ tử trước."
		return
	var options := GameState.techniques_for(d)
	if options.is_empty():
		message_label.text = "Chưa có công pháp nào phù hợp với %s." % d.school.name
		return
	var entries: Array = []
	if slot["technique"] != "":
		entries.append({"text": "Bỏ chọn công pháp", "action": _set_technique.bind(i, "")})
	for tid in options:
		var t: TechniqueData = Db.technique(tid)
		var pts := GameState.get_mastery(d, tid)
		var text := "%s   ·   %s (%d điểm)" % [t.display_name, t.level_name(pts), pts]
		if tid == slot["technique"]:
			text += "   (đang chọn)"
		entries.append({"text": text, "action": _set_technique.bind(i, tid),
			"icon": t.icon, "initial": t.short_name})
	_open_picker("Chọn công pháp cho %s" % d.display_name, entries)


func _assign(i: int, d: DiscipleData) -> void:
	message_label.text = GameState.assign_disciple(building_id, i, d)


func _clear_slot(i: int) -> void:
	GameState.clear_slot(building_id, i)
	message_label.text = ""


func _set_technique(i: int, tech_id: String) -> void:
	message_label.text = GameState.set_slot_technique(building_id, i, tech_id)
