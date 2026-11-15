class_name TongChuWindow
extends BaseWindow

const BUILDING_NAMES := {
	"chieu_hien": "Chiêu Hiền Đường", "bach_bao": "Bách Bảo Điện", "tu_linh": "Tụ Linh Đài",
	"dien_vo": "Diễn Võ Trường", "de_tu": "Đệ Tử Viện",
}

# Thông tin vật phẩm (tạm, sau này lấy từ dữ liệu vật phẩm). short: chữ trên icon tạm.
const ITEMS := {
	"tu_khi_dan": {"name": "Tụ Khí Đan", "short": "TK",
		"desc": "Tăng 150 điểm tu vi cho đệ tử được chọn."},
	"dai_tu_khi_dan": {"name": "Đại Tụ Khí Đan", "short": "ĐTK",
		"desc": "Tăng 500 điểm tu vi cho đệ tử được chọn."},
	"quyen_thanh_thuc": {"name": "Quyển Thành Thục", "short": "QTT",
		"desc": "Tăng 120 điểm thành thục cho đệ tử với công pháp được chọn."},
	"dot_pha_dan": {"name": "Đột Phá Đan", "short": "ĐP",
		"desc": "Giúp đệ tử đột phá tiểu cảnh giới khi đã đủ điểm tu vi."},
	"truc_co_dan": {"name": "Trúc Cơ Đan", "short": "TC",
		"desc": "Giúp đệ tử đột phá đại cảnh giới khi đã đủ điểm tu vi."},
}

var tabs: TabContainer
var overview_box: VBoxContainer
var building_box: VBoxContainer
var item_box: VBoxContainer
var item_empty: Label
var tech_list: ItemList
var tech_detail: VBoxContainer
var tech_ids: Array[String] = []         # thứ tự công pháp trong danh sách bên trái
var selected_tech := ""


func _init() -> void:
	window_size = Vector2(1100, 700)


func _build_content(parent: VBoxContainer) -> void:
	title_label.text = "Tông Chủ Đại Điện"

	tabs = TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_style_tabs(tabs)
	parent.add_child(tabs)

	tabs.add_child(_build_overview_tab())
	tabs.add_child(_build_items_tab())
	tabs.add_child(_build_techniques_tab())
	tabs.set_tab_title(0, "Tổng quan")
	tabs.set_tab_title(1, "Vật phẩm")
	tabs.set_tab_title(2, "Công pháp")

	GameState.stats_changed.connect(_refresh)
	GameState.buildings_changed.connect(_refresh)
	GameState.roster_changed.connect(_refresh)
	_refresh()


func _on_open() -> void:
	tabs.current_tab = 0
	_refresh()


# ---------- Dựng ba tab ----------

func _build_overview_tab() -> Control:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 10)

	box.add_child(_label("Thông tin chung", 24, UiStyle.INK))
	overview_box = _rows_box()
	box.add_child(overview_box)
	box.add_child(HSeparator.new())
	box.add_child(_label("Cấp công trình", 24, UiStyle.INK))
	building_box = _rows_box()
	box.add_child(building_box)
	return _scroll_page(box)


func _build_items_tab() -> Control:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 10)

	box.add_child(_label("Vật phẩm đang sở hữu", 24, UiStyle.INK))
	item_empty = _label("Chưa có vật phẩm nào.", 20, UiStyle.MIST)
	box.add_child(item_empty)
	item_box = _rows_box()
	item_box.add_theme_constant_override("separation", 10)
	box.add_child(item_box)
	return _scroll_page(box)


# Tab công pháp: danh sách bên trái, chi tiết kỹ năng bên phải (giống Đệ Tử Viện)
func _build_techniques_tab() -> Control:
	var margin := _margin(16)
	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 20)
	margin.add_child(hbox)

	tech_list = ItemList.new()
	tech_list.custom_minimum_size = Vector2(330, 0)
	tech_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tech_list.add_theme_font_size_override("font_size", 18)
	_style_list(tech_list)
	tech_list.item_selected.connect(_on_tech_selected)
	hbox.add_child(tech_list)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	hbox.add_child(scroll)

	tech_detail = VBoxContainer.new()
	tech_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tech_detail.add_theme_constant_override("separation", 10)
	scroll.add_child(tech_detail)
	return margin


# ---------- Đổ dữ liệu ----------

func _refresh() -> void:
	if tabs == null:
		return
	_fill_overview()
	_fill_buildings()
	_fill_items()
	_fill_techniques()


func _fill_overview() -> void:
	_clear(overview_box)
	var next_event := int(ceil(GameState.month / 18.0)) * 18
	var event_text := "Đang mở" if next_event == GameState.month \
		else "Còn %d tháng" % (next_event - GameState.month)
	overview_box.add_child(_info_row("Tên tông môn", GameState.sect_name))
	overview_box.add_child(_info_row("Bậc tông môn", "Bậc %d" % GameState.sect_rank))
	overview_box.add_child(_info_row("Trường phái", ", ".join(GameState.sect_schools)))
	overview_box.add_child(_info_row("Linh thạch", str(GameState.spirit_stones)))
	overview_box.add_child(_info_row("Tháng hiện tại", "Tháng %d" % GameState.month))
	overview_box.add_child(_info_row("Đại Hội Võ Lâm", event_text))
	overview_box.add_child(_info_row("Đệ tử", "%d / %d" % [
		GameState.roster.size(), GameState.disciple_capacity()]))
	overview_box.add_child(_info_row("Đệ tử đã hy sinh", str(GameState.fallen.size())))


func _fill_buildings() -> void:
	_clear(building_box)
	for bid in BUILDING_NAMES:
		building_box.add_child(_info_row(BUILDING_NAMES[bid], "Cấp %d / %d" % [
			GameState.get_level(bid), GameState.max_building_level()]))


func _fill_items() -> void:
	_clear(item_box)
	var shown := 0
	for id in GameState.inventory:
		var qty := int(GameState.inventory[id])
		if qty <= 0:
			continue
		var info: Dictionary = ITEMS.get(id, {})
		var item_name := str(info.get("name", id))
		var icon := _make_square(52, str(info.get("short", item_name.left(2))), 18,
			Color("#FBF4E4"), UiStyle.GOLD, UiStyle.INK)
		var row := _info_row(item_name, "x%d" % qty, icon)
		var tip := item_name
		if info.has("desc"):
			tip += "\n" + str(info["desc"])
		row.tooltip_text = tip
		row.mouse_filter = Control.MOUSE_FILTER_PASS
		item_box.add_child(row)
		shown += 1
	item_empty.visible = shown == 0


func _fill_techniques() -> void:
	var keep := selected_tech
	tech_list.clear()
	tech_ids.clear()
	for tid in GameState.owned_techniques:
		tech_list.add_item("%s   ·   %s" % [Db.technique(tid).display_name, Db.technique(tid).school])
		tech_ids.append(tid)

	if keep != "" and tech_ids.has(keep):
		selected_tech = keep
		tech_list.select(tech_ids.find(keep))
	elif not tech_ids.is_empty():
		selected_tech = tech_ids[0]
		tech_list.select(0)
	else:
		selected_tech = ""
	_show_tech_detail()


func _on_tech_selected(index: int) -> void:
	if index >= 0 and index < tech_ids.size():
		selected_tech = tech_ids[index]
		_show_tech_detail()


func _show_tech_detail() -> void:
	_clear(tech_detail)
	if selected_tech == "":
		tech_detail.add_child(_label("Chưa sở hữu công pháp nào.", 20, UiStyle.MIST, true))
		return
	var tid := selected_tech

	# Đầu trang: icon công pháp, tên, hệ phái
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	tech_detail.add_child(head)
	var icon := _make_square(80, Db.technique(tid).short_name, 16,
		Color("#FBF4E4"), UiStyle.GOLD, UiStyle.INK)
	icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	head.add_child(icon)
	var names := VBoxContainer.new()
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(names)
	names.add_child(_label(Db.technique(tid).display_name, 32, UiStyle.INK))
	names.add_child(_label("Hệ phái: %s   ·   5 kỹ năng" % Db.technique(tid).school,
		20, UiStyle.INK))

	tech_detail.add_child(HSeparator.new())

	var skills := Db.technique(tid).skills
	for i in skills.size():
		tech_detail.add_child(_make_skill_card(i, skills[i]))


func _make_skill_card(i: int, skill: SkillData) -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiStyle.info_box())
	var margin := _margin(12, false)
	panel.add_child(margin)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	margin.add_child(vbox)

	var skill_name := skill.display_name
	var realm_need := skill.required_realm

	# Dòng đầu: icon kỹ năng + tên + Linh lực, tầm
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	vbox.add_child(head)
	head.add_child(_make_square(48, _initials(skill_name), 16,
		Color("#FBF4E4"), UiStyle.GOLD, UiStyle.INK))
	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(texts)
	texts.add_child(_label("%d. %s" % [i + 1, skill_name], 22, UiStyle.INK))
	texts.add_child(_label("Linh lực: %d      Tầm: %s" % [
		skill.energy_cost, skill.range_cells], 16, UiStyle.INK))

	# Hiệu ứng và điều kiện mở khóa
	vbox.add_child(_label(skill.description, 18, UiStyle.INK, true))
	vbox.add_child(_label("Mở khóa: %s   ·   Thành thục %s (từ %d điểm)" % [
		DiscipleData.REALM_NAMES[realm_need], TechniqueData.LEVEL_NAMES[i],
		TechniqueData.MASTERY_THRESHOLDS[i]], 16, UiStyle.MIST, true))
	return panel


# ---------- Hàm dựng giao diện dùng chung ----------

func _clear(box: Control) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()


func _rows_box() -> VBoxContainer:
	var b := VBoxContainer.new()
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_constant_override("separation", 6)
	return b


# Một trang tab có thể cuộn, có viền trong
func _scroll_page(content: Control) -> Control:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var margin := _margin(16)
	scroll.add_child(margin)
	margin.add_child(content)
	return scroll


func _margin(m: int, expand: bool = true) -> MarginContainer:
	var c := MarginContainer.new()
	if expand:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		c.add_theme_constant_override("margin_" + side, m)
	return c


# Nhãn. wrap = true chỉ dùng cho câu dài nằm riêng một dòng.
func _label(text: String, size: int, color: Color, wrap: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


# Một dòng "Tên ......... Giá trị", có thể kèm icon bên trái
func _info_row(key: String, value: String, icon: Control = null) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	if icon != null:
		row.add_child(icon)
	var k := _label(key, 20, UiStyle.INK)
	k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	k.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(k)
	var v := _label(value, 20, UiStyle.INK)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(v)
	return row


# Ô vuông có chữ ở giữa. Khi có asset, thay Label bằng TextureRect trong hàm này.
func _make_square(box_size: int, text: String, font_size: int,
		bg: Color, border: Color, font_color: Color) -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(box_size, box_size)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_PASS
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


# ---------- Kiểu hiển thị ----------

func _style_tabs(t: TabContainer) -> void:
	t.add_theme_font_size_override("font_size", 20)
	t.add_theme_stylebox_override("panel", UiStyle.flat(Color("#FBF4E4"), UiStyle.INK, 3, 6))
	t.add_theme_stylebox_override("tab_selected", _tab_box(Color("#EBD98F"), UiStyle.GOLD))
	t.add_theme_stylebox_override("tab_unselected", _tab_box(UiStyle.PAPER_DARK, UiStyle.MIST))
	t.add_theme_stylebox_override("tab_hovered", _tab_box(Color("#FFFFFF"), UiStyle.GOLD))
	t.add_theme_stylebox_override("tab_focus", StyleBoxEmpty.new())
	for c in ["font_selected_color", "font_unselected_color", "font_hovered_color"]:
		t.add_theme_color_override(c, UiStyle.INK)


func _tab_box(bg: Color, border: Color) -> StyleBoxFlat:
	var s := UiStyle.flat(bg, border, 3, 6)
	s.set_content_margin_all(10)
	return s


func _style_list(list: ItemList) -> void:
	list.add_theme_stylebox_override("panel", UiStyle.flat(Color("#FBF4E4"), UiStyle.INK, 3, 6))
	list.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	list.add_theme_stylebox_override("hovered", UiStyle.flat(Color("#FFFFFF"), UiStyle.GOLD, 2, 4))
	list.add_theme_stylebox_override("selected", UiStyle.flat(Color("#EBD98F"), UiStyle.GOLD, 2, 4))
	list.add_theme_stylebox_override("selected_focus", UiStyle.flat(Color("#EBD98F"), UiStyle.GOLD, 2, 4))
	list.add_theme_color_override("font_color", UiStyle.INK)
	list.add_theme_color_override("font_hovered_color", UiStyle.INK)
	list.add_theme_color_override("font_selected_color", UiStyle.INK)
	list.add_theme_constant_override("v_separation", 8)
