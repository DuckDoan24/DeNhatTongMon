class_name ItemPickWindow
extends BaseWindow

var mode := "pill"                  # "pill" (đan dược tăng tu vi) hoặc "scroll" (quyển thành thục)
var disciple: DiscipleData = null
var tech_id := ""                   # công pháp đang chọn (chỉ dùng ở chế độ scroll)

var header_label: Label
var empty_label: Label
var list_box: VBoxContainer
var message_label: Label


func _init() -> void:
	window_size = Vector2(780, 580)


func _build_content(parent: VBoxContainer) -> void:
	header_label = _label("", 18, UiStyle.INK, true)
	parent.add_child(header_label)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)

	var wrap := VBoxContainer.new()
	wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrap.add_theme_constant_override("separation", 10)
	scroll.add_child(wrap)

	empty_label = _label("", 20, UiStyle.MIST, true)
	wrap.add_child(empty_label)

	list_box = VBoxContainer.new()
	list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_box.add_theme_constant_override("separation", 10)
	wrap.add_child(list_box)

	message_label = _label("", 18, UiStyle.INK, true)
	parent.add_child(message_label)

	GameState.inventory_changed.connect(_refresh)
	GameState.roster_changed.connect(_refresh)


# mode: "pill" hoặc "scroll". tech: id công pháp khi mode = "scroll".
func open_for(p_mode: String, d: DiscipleData, tech: String = "") -> void:
	mode = p_mode
	disciple = d
	tech_id = tech
	title_label.text = "Dùng đan dược" if mode == "pill" else "Dùng Quyển Thành Thục"
	message_label.text = ""
	_refresh()
	open_window()


func _refresh() -> void:
	if list_box == null or disciple == null:
		return
	var d := disciple
	var wanted := "tu_vi" if mode == "pill" else "mastery"
	var eff := d.pill_efficiency() if mode == "pill" else d.scroll_efficiency()

	# Dòng thông tin đệ tử và hiệu quả hiện tại
	if mode == "pill":
		var points_text := "Tu vi: %d" % d.cultivation_points
		var nxt := d.next_realm_threshold()
		if nxt >= 0:
			points_text += " / %d" % nxt
		header_label.text = "%s   ·   %s   ·   Hiệu quả hiện tại: %d%%" % [
			d.display_name, points_text, roundi(eff * 100.0)]
	else:
		var tech: TechniqueData = Db.technique(tech_id)
		var pts := d.masteries[tech_id]
		header_label.text = "%s   ·   %s: %d / %d điểm (%s)   ·   Hiệu quả hiện tại: %d%%" % [
			d.display_name, tech.display_name, pts, d.mastery_cap(),
			tech.level_name(pts), roundi(eff * 100.0)]

	for c in list_box.get_children():
		list_box.remove_child(c)
		c.queue_free()

	var shown := 0
	for id in ItemData.CATALOG:
		if ItemData.CATALOG[id].get("use", "") != wanted:
			continue
		var qty := GameState.item_count(id)
		if qty <= 0:
			continue
		list_box.add_child(_make_row(id, qty))
		shown += 1

	empty_label.visible = shown == 0
	if shown == 0:
		empty_label.text = "Chưa có đan dược nào. Hãy mua ở Bách Bảo Điện." if mode == "pill" \
			else "Chưa có Quyển Thành Thục nào. Hãy mua ở Bách Bảo Điện."


func _make_row(item_id: String, qty: int) -> Control:
	var d := disciple
	var info := ItemData.describe("item", item_id)

	# Điểm nhận được và lý do không dùng được (nếu có)
	var gain := 0
	var unit_text := ""
	var blocked := ""
	if mode == "pill":
		gain = d.preview_pill_gain(item_id)
		unit_text = "điểm tu vi"
		var nxt := d.next_realm_threshold()
		if nxt >= 0 and d.cultivation_points >= nxt:
			blocked = "Đã đủ điểm tu vi, hãy đột phá."
	else:
		gain = d.preview_scroll_gain(item_id, tech_id)
		unit_text = "điểm thành thục"
		if d.masteries[tech_id] >= d.mastery_cap():
			blocked = "Công pháp đã đạt Viên mãn."
	if blocked == "" and gain <= 0:
		blocked = "Hiệu quả trong tháng này đã hết."

	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", UiStyle.info_box())

	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 10)
	panel.add_child(margin)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 12)
	margin.add_child(hbox)

	hbox.add_child(_make_square(60, info["short"], 18))

	var texts := VBoxContainer.new()
	texts.custom_minimum_size = Vector2(220, 0)
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	texts.add_theme_constant_override("separation", 2)
	hbox.add_child(texts)
	texts.add_child(_label(info["name"], 22, UiStyle.INK, true))
	if blocked != "":
		texts.add_child(_label(blocked, 16, UiStyle.MIST, true))
	else:
		texts.add_child(_label("+%d %s" % [gain, unit_text], 18, UiStyle.INK, true))

	var right := VBoxContainer.new()
	right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	right.add_theme_constant_override("separation", 4)
	hbox.add_child(right)
	var have := _label("Đang có: %d" % qty, 16, UiStyle.MIST)
	have.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	right.add_child(have)

	var b := Button.new()
	b.text = "Dùng"
	b.custom_minimum_size = Vector2(120, 44)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 20)
	UiStyle.apply_button(b)
	b.disabled = blocked != ""
	b.pressed.connect(_on_use_pressed.bind(item_id, gain, unit_text))
	right.add_child(b)
	return panel


func _on_use_pressed(item_id: String, gain: int, unit_text: String) -> void:
	var item_name: String = ItemData.describe("item", item_id)["name"]
	var err := ""
	if mode == "pill":
		err = disciple.use_pill(item_id)
	else:
		err = disciple.use_scroll(item_id, tech_id)
	message_label.text = err if err != "" else "Đã dùng %s: +%d %s." % [item_name, gain, unit_text]


func _label(text: String, size: int, color: Color, wrap: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


# Ô vuông có chữ ở giữa. Khi có asset, thay Label bằng TextureRect trong hàm này.
func _make_square(box_size: int, text: String, font_size: int) -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(box_size, box_size)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.add_theme_stylebox_override("panel", UiStyle.flat(Color("#FBF4E4"), UiStyle.GOLD, 3, 6))
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", UiStyle.INK)
	p.add_child(l)
	return p
