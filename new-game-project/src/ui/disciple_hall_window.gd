class_name DiscipleHallWindow
extends BaseWindow

var info_label: Label
var list: ItemList
var detail: VBoxContainer
var selected: DiscipleData = null
var shown: Array[DiscipleData] = []      # thứ tự các đệ tử trong danh sách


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
		var line := "%s   ·   %s   ·   %s" % [d.display_name, d.school, d.realm_text()]
		if d.injury != "":
			line += "   (%s)" % d.injury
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
	names.add_child(_label("%s   ·   %s" % [d.school, d.quality], 20, UiStyle.INK))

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
	detail.add_child(_make_bar(d.cultivation_points, bar_max, bar_text))
	if nxt >= 0 and d.cultivation_points >= nxt:
		detail.add_child(_label("Đã đủ tu vi, cần vật phẩm đột phá để lên cảnh giới tiếp theo.",
			16, UiStyle.MIST, true))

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

	# Trạng thái và công pháp
	detail.add_child(HSeparator.new())
	detail.add_child(_label("Công pháp: (sẽ làm sau)", 18, UiStyle.MIST))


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
