class_name TrainingWindow
extends BaseWindow

const COLUMNS := 3
const BIG := 124           # cạnh ô vuông lớn
const SMALL := 64          # cạnh ô vuông nhỏ (chọn công pháp)
const TITLES := {"tu_linh": "Tụ Linh Đài", "dien_vo": "Diễn Võ Trường", "bi_canh": "Bí Cảnh"}

var building_id := "tu_linh"
var with_technique := false          # chỉ Diễn Võ Trường có ô chọn công pháp

var info_label: Label
var message_label: Label
var grid: GridContainer
var big_buttons: Array[Button] = []
var small_buttons: Array[Button] = []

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

		var big := Button.new()
		big.custom_minimum_size = Vector2(BIG, BIG)
		big.focus_mode = Control.FOCUS_NONE
		big.clip_text = true
		big.pressed.connect(_on_big_pressed.bind(i))
		cell.add_child(big)
		big_buttons.append(big)

		if with_technique:
			var small := Button.new()
			small.custom_minimum_size = Vector2(SMALL, SMALL)
			small.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			small.focus_mode = Control.FOCUS_NONE
			small.pressed.connect(_on_small_pressed.bind(i))
			cell.add_child(small)
			small_buttons.append(small)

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
	UiStyle.apply_button(big)       # đặt lại kiểu mặc định trước khi chỉnh theo trạng thái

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
		big.add_theme_font_size_override("font_size", 15)
		big.add_theme_stylebox_override("normal", UiStyle.flat(Color("#FBF4E4"), d.color, 5))
		var third := ""
		if with_technique:
			third = "+%d thành thục" % GameState.preview_mastery(d) if tech != "" else "Chọn công pháp"
		else:
			third = "+%d tu vi" % GameState.preview_tu_vi(d)
		big.text = "%s\n%s\n%s" % [d.display_name, d.school.name, third]
		big.tooltip_text = "%s · %s · %s\nBấm để đổi hoặc bỏ chọn." % [
			d.display_name, d.school.name, d.realm_text()]

	if with_technique:
		var small := small_buttons[i]
		UiStyle.apply_button(small)
		small.add_theme_font_size_override("font_size", 13)
		if not unlocked:
			small.disabled = true
			small.text = ""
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
			var pts := GameState.get_mastery(d, tech)
			small.disabled = false
			small.text = Db.technique(tech).display_name #Fix: Thay tên bằng icon
			small.tooltip_text = "%s\n%s (%d điểm)" % [
				Db.technique(tech).display_name, Db.technique(tech).level_name(pts), pts]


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
		margin.add_theme_constant_override("margin_" + side, 20)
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


# entries: mảng {"text": String, "disabled": bool, "action": Callable}
func _open_picker(title: String, entries: Array) -> void:
	picker_title.text = title
	for c in picker_list.get_children():
		picker_list.remove_child(c)
		c.queue_free()
	for e in entries:
		var b := Button.new()
		b.text = e["text"]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 52)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 18)
		UiStyle.apply_button(b)
		b.disabled = e.get("disabled", false)
		b.pressed.connect(_on_picker_choice.bind(e["action"]))
		picker_list.add_child(b)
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
			text += "   (đang ở %s)" % TITLES.get(where, where)
			disabled = true
		elif d.injury:
			text += "   (Ngoại thương)"
			disabled = true
		elif with_technique and GameState.techniques_for(d).is_empty():
			text += "   (chưa có công pháp phù hợp)"
			disabled = true
	return {"text": text, "disabled": disabled, "action": _assign.bind(i, d)}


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
		var pts := GameState.get_mastery(d, tid)
		var text := "%s   ·   %s (%d điểm)" % [
			Db.technique(tid).display_name, Db.technique(tid).level_name(pts), pts]
		if tid == slot["technique"]:
			text += "   (đang chọn)"
		entries.append({"text": text, "action": _set_technique.bind(i, tid)})
	_open_picker("Chọn công pháp cho %s" % d.display_name, entries)


func _assign(i: int, d: DiscipleData) -> void:
	message_label.text = GameState.assign_disciple(building_id, i, d)


func _clear_slot(i: int) -> void:
	GameState.clear_slot(building_id, i)
	message_label.text = ""


func _set_technique(i: int, tech_id: String) -> void:
	message_label.text = GameState.set_slot_technique(building_id, i, tech_id)
