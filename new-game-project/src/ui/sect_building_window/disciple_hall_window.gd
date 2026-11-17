class_name DiscipleHallWindow
extends BaseWindow

const TECH_BOX := 64      
const SKILL_BOX := 48     

var info_label: Label
var list: ItemList
var detail: VBoxContainer
var selected: DiscipleData = null
var shown: Array[DiscipleData] = []      # thứ tự các đệ tử trong danh sách
var pick_window: ItemPickWindow

func _init() -> void:
	window_size = Vector2(1100, 680)


func _build_content(parent: VBoxContainer) -> void:
	title_label.text = "Đệ Tử Viện"
	
	info_label = Label.new()
	info_label.add_theme_font_size_override("font_size", 18)
	info_label.add_theme_color_override("font_color", UiStyle.INK)
	parent.add_child(info_label)
	
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 20)
	parent.add_child(body)
	
	list = ItemList.new()
	list.custom_minimum_size = Vector2(440, 0)
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.add_theme_font_size_override("font_size", 18)
	list.item_selected.connect(_on_item_selected)
	body.add_child(list)
	
	var detail_scroll := ScrollContainer.new()
	detail_scroll.custom_minimum_size = Vector2(520, 0)
	detail_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(detail_scroll)
	
	detail = VBoxContainer.new()
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail.add_theme_constant_override("separation", 10)
	detail_scroll.add_child(detail)
	
	_add_upgrade_footer("de_tu")
	
	pick_window = ItemPickWindow.new()
	add_child(pick_window)
	
	GameState.roster_changed.connect(_refresh)
	GameState.buildings_changed.connect(_refresh)
	_refresh()


func _on_open() -> void:
	_refresh()


func _refresh() -> void:
	if list == null:
		return
	info_label.text = "Cấp %d (tối đa %d ở Bậc %d)   ·   Đệ tử: %d / %d" % [
		GameState.get_level("de_tu"), GameState.max_building_level(), GameState.sect_rank,
		GameState.roster.size(), GameState.disciple_capacity()]

	var keep := selected
	list.clear()
	shown.clear()
	for d in GameState.roster:
		var line := "%s   ·   %s   ·   %s" % [d.display_name, d.school.name, d.realm_text()]
		if d.injury:
			line += "   (trọng thương)" 
		list.add_item(line)
		shown.append(d)

	if keep != null and shown.has(keep):
		selected = keep
		list.select(shown.find(keep))
	elif not shown.is_empty():
		selected = shown[0]
		list.select(0)
	else:
		selected = null
	_show_detail()
	_refresh_upgrade()


func _on_item_selected(index: int) -> void:
	if index >= 0 and index < shown.size():
		selected = shown[index]
		_show_detail()


func _show_detail() -> void:
	for c in detail.get_children():
		detail.remove_child(c)
		c.queue_free()

	if selected == null:
		detail.add_child(_label("Chưa có đệ tử nào. Hãy đến Chiêu Hiền Đường để chiêu mộ.",
			20, UiStyle.MIST, true))
		return
	var d := selected

	# Đầu trang: avatar bên trái, tên và hệ phái bên phải
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	detail.add_child(head)

	var av := PanelContainer.new()
	av.custom_minimum_size = Vector2(96, 96)
	av.size_flags_vertical = Control.SIZE_SHRINK_BEGIN       # không bị kéo cao
	av.add_theme_stylebox_override("panel", UiStyle.flat(d.color, UiStyle.INK, 3, 8))
	var initial := Label.new()
	initial.text = d.display_name.left(1)
	initial.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	initial.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	initial.add_theme_font_size_override("font_size", 48)
	initial.add_theme_color_override("font_color", Color.WHITE)
	initial.add_theme_color_override("font_outline_color", UiStyle.INK)
	initial.add_theme_constant_override("outline_size", 6)
	av.add_child(initial)
	head.add_child(av)

	var names := VBoxContainer.new()
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL    # chiếm phần ngang còn lại
	names.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(names)
	names.add_child(_label(d.display_name, 32, UiStyle.INK))
	names.add_child(_label("%s   ·   %s" % [d.school.name, d.quality], 20, UiStyle.INK))

	# Cảnh giới và thanh tu vi
	detail.add_child(_label("Cảnh giới: %s" % d.realm_text(), 20, UiStyle.INK))
	var nxt := d.next_realm_threshold()
	var bar_text := ""
	var bar_max := 1.0
	if nxt < 0:
		bar_max = maxf(1.0, d.cultivation_points)
		bar_text = "Tu vi: %d  (cảnh giới cao nhất hiện có)" % d.cultivation_points
	else:
		bar_max = nxt
		bar_text = "Tu vi: %d / %d" % [d.cultivation_points, nxt]
	_add_tu_vi_controls(d, bar_max, bar_text)

	# Chỉ số: lưới 2 cột
	detail.add_child(HSeparator.new())
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 6)
	detail.add_child(grid)
	var stats := [
		["Máu", d.max_health],
		["Sức mạnh", d.strength],
		["Linh lực", d.max_energy],
		["Bước di chuyển", d.move_range],
		["Tầm đánh thường", d.attack_range],
	]
	for s in stats:
		var cell := _label("%s: %d" % [s[0], s[1]], 20, UiStyle.INK)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(cell)

	# Công pháp
	_add_technique_rows(d)


# wrap = true chỉ dùng cho câu dài đứng riêng một dòng (cần có chiều rộng của cha để ngắt dòng)
func _label(text: String, size: int, color: Color, wrap: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


# ---------- Tu vi: nút +, nút Đột phá ----------
func _add_tu_vi_controls(d: DiscipleData, bar_max: float, bar_text: String) -> void:
	# Hàng thanh tu vi kèm nút + ở cuối
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	detail.add_child(row)
	var bar := _make_bar(d.cultivation_points, bar_max, bar_text)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(bar)
	var plus := _make_plus_button("Dùng đan dược để tăng tu vi")
	plus.pressed.connect(_on_tu_vi_plus.bind(d))
	row.add_child(plus)

	# Nút Đột phá: sáng lên khi đủ điểm tu vi và có vật phẩm tương ứng
	var reason := d.breakthrough_block_reason()
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 44)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 20)
	UiStyle.apply_button(b)
	if reason == "":
		var item_name: String = ItemData.CATALOG[d.breakthrough_item_for()]["name"]
		b.text = "Đột phá lên %s" % DiscipleData.REALM_NAMES[d.realm_index + 1]
		b.tooltip_text = "Tiêu hao 1 %s." % item_name
		b.add_theme_stylebox_override("normal", UiStyle.flat(Color("#EBD98F"), UiStyle.GOLD, 5))
		b.add_theme_stylebox_override("hover", UiStyle.flat(Color("#F6E7A8"), UiStyle.GOLD, 5))
		b.pressed.connect(_on_breakthrough_pressed.bind(d))
		detail.add_child(b)
	else:
		b.text = "Đột phá"
		b.disabled = true
		b.tooltip_text = reason
		detail.add_child(b)
		detail.add_child(_label(reason, 14, UiStyle.MIST, true))


func _make_plus_button(tip: String) -> Button:
	var b := Button.new()
	b.text = "+"
	b.tooltip_text = tip
	b.custom_minimum_size = Vector2(36, 36)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 24)
	UiStyle.apply_button(b)
	return b


func _on_tu_vi_plus(d: DiscipleData) -> void:
	pick_window.open_for("pill", d)


func _on_mastery_plus(d: DiscipleData, tid: String) -> void:
	pick_window.open_for("scroll", d, tid)


func _on_breakthrough_pressed(d: DiscipleData) -> void:
	var err := d.breakthrough()
	# Đặt thông báo SAU khi gọi (các tín hiệu vừa làm _refresh ghi đè footer_hint)
	footer_hint.text = err if err != "" else "%s đã đột phá lên %s." % [d.display_name, d.realm_text()]


# ---------- Công pháp đệ tử đã luyện ----------
func _add_technique_rows(d: DiscipleData) -> void:
	detail.add_child(HSeparator.new())
	detail.add_child(_label("Công pháp", 20, UiStyle.INK))
	var learned: Dictionary = d.masteries
	if learned.is_empty():
		detail.add_child(_label("Chưa luyện công pháp nào.", 18, UiStyle.MIST, true))
		return
	for tid in learned:
		detail.add_child(_make_technique_row(d, tid, int(learned[tid])))


# Một hàng: [icon công pháp] + (5 ô kỹ năng phía trên, thanh thành thục phía dưới)
func _make_technique_row(d: DiscipleData, tid: String, points: int) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)

	var tech_box := _make_square(TECH_BOX, Db.technique(tid).short_name, 14,
		Color("#FBF4E4"), UiStyle.GOLD, UiStyle.INK)
	tech_box.size_flags_vertical = Control.SIZE_SHRINK_END      # đặt thấp hơn hàng kỹ năng, như hình
	tech_box.tooltip_text = "%s\n%s\n%s (%d điểm thành thục)" % [
		Db.technique(tid).display_name, Db.technique(tid).school,
		Db.technique(tid).level_name(points), points]
	row.add_child(tech_box)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 6)
	row.add_child(right)

	# 5 ô kỹ năng chia đều chiều ngang
	var skills_row := HBoxContainer.new()
	skills_row.add_theme_constant_override("separation", 0)
	right.add_child(skills_row)
	var skills := _skills_of(tid)
	var level := Db.technique(tid).level_index(points)
	for i in 5:
		var column := CenterContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		skills_row.add_child(column)
		var skill: SkillData = skills[i]
		column.add_child(_make_skill_box(skill, i, d, level))

	# Thanh thành thục kèm nút + ở cuối
	var bar_row := HBoxContainer.new()
	bar_row.add_theme_constant_override("separation", 6)
	var mastery_bar := _make_mastery_bar(tid, points)
	mastery_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mastery_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar_row.add_child(mastery_bar)
	var plus := _make_plus_button("Dùng Quyển Thành Thục")
	plus.pressed.connect(_on_mastery_plus.bind(d, tid))
	bar_row.add_child(plus)
	right.add_child(bar_row)
	return row


# Nếu bạn đã chuyển công pháp sang .tres, đọc từ Db ở đây (xem ghi chú bên dưới)
func _skills_of(tid: String) -> Array:
	return Db.technique(tid).skills


func _make_skill_box(skill: SkillData, i: int, d: DiscipleData, level: int) -> Control:
	var realm_need := skill.required_realm
	var realm_ok := d.realm_index >= realm_need
	var level_ok := level >= i
	var unlocked := realm_ok and level_ok
	var skill_name := skill.display_name

	var box := _make_square(SKILL_BOX, _initials(skill_name), 16,
		Color("#FBF4E4") if unlocked else UiStyle.PAPER_DARK,
		d.color if unlocked else UiStyle.MIST,
		UiStyle.INK if unlocked else UiStyle.MIST)

	var tip := skill_name
	if skill.energy_cost:
		tip += "\nLinh lực: %d" % skill.energy_cost
	if unlocked:
		tip += "\nĐã mở khóa"
	else:
		tip += "\nChưa mở khóa. Cần đủ cả hai điều kiện:"
		tip += "\n  • Cảnh giới %s (%s)" % [
			DiscipleData.REALM_NAMES[realm_need], "đạt" if realm_ok else "chưa đạt"]
		tip += "\n  • Thành thục %s (%s)" % [
			TechniqueData.LEVEL_NAMES[i], "đạt" if level_ok else "chưa đạt"]
	box.tooltip_text = tip
	return box


# Thanh dưới cùng: tiến trình thành thục. Chia thành 5 đoạn đều nhau, thẳng hàng với 5 ô kỹ năng.
func _make_mastery_bar(tid: String, points: int) -> ProgressBar:
	var thresholds: Array = TechniqueData.MASTERY_THRESHOLDS
	var level := Db.technique(tid).level_index(points)
	var progress := 1.0
	var tip := ""
	if level >= thresholds.size() - 1:
		tip = "Thành thục: %s\n%d điểm (cấp cao nhất)" % [Db.technique(tid).level_name(points), points]
	else:
		var cur: int = thresholds[level]
		var nxt: int = thresholds[level + 1]
		progress = float(points - cur) / float(nxt - cur)
		tip = "Thành thục: %s\n%d / %d điểm để lên %s" % [
			Db.technique(tid).level_name(points), points, nxt, Db.technique(tid).LEVEL_NAMES[level + 1]]

	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(0, 14)
	bar.show_percentage = false
	bar.min_value = 0.0
	bar.max_value = float(thresholds.size())          # 5 đoạn
	bar.value = float(level) + progress
	bar.mouse_filter = Control.MOUSE_FILTER_STOP      # để hiện tooltip
	bar.tooltip_text = tip
	bar.add_theme_stylebox_override("background", UiStyle.flat(UiStyle.INK, UiStyle.INK, 2, 3))
	bar.add_theme_stylebox_override("fill", UiStyle.flat(UiStyle.GOLD, UiStyle.GOLD, 0, 3))
	return bar


# Ô vuông có chữ ở giữa. Khi có asset, thay Label bằng TextureRect trong hàm này.
func _make_square(box_size: int, text: String, font_size: int,
		bg: Color, border: Color, font_color: Color) -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(box_size, box_size)
	p.mouse_filter = Control.MOUSE_FILTER_STOP         # để hiện tooltip
	p.add_theme_stylebox_override("panel", UiStyle.flat(bg, border, 3, 6))
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", font_color)
	p.add_child(l)
	return p


# Chữ cái đầu mỗi từ: "Phá Không Trảm" -> "PKT" (tạm thay icon)
func _initials(text: String) -> String:
	var out := ""
	for w in text.split(" ", false):
		out += w.left(1).to_upper()
	return out


func _make_bar(value: float, max_value: float, text: String) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(0, 28)
	bar.show_percentage = false
	bar.max_value = max_value
	bar.value = value
	bar.add_theme_stylebox_override("background", UiStyle.flat(UiStyle.INK, UiStyle.INK, 2, 3))
	bar.add_theme_stylebox_override("fill", UiStyle.flat(UiStyle.GOLD, UiStyle.GOLD, 0, 3))
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 16)
	l.add_theme_color_override("font_color", Color.WHITE)
	l.add_theme_color_override("font_outline_color", UiStyle.INK)
	l.add_theme_constant_override("outline_size", 4)
	bar.add_child(l)
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return bar
