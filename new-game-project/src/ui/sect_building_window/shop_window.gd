class_name ShopWindow
extends BaseWindow

var info_label: Label
var message_label: Label
var empty_label: Label
var grid: GridContainer


func _init() -> void:
	window_size = Vector2(1060, 700)


func _build_content(parent: VBoxContainer) -> void:
	title_label.text = "Bách Bảo Điện"

	info_label = Label.new()
	info_label.add_theme_font_size_override("font_size", 18)
	info_label.add_theme_color_override("font_color", UiStyle.TEXT)
	parent.add_child(info_label)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)

	var wrap := VBoxContainer.new()
	wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrap.add_theme_constant_override("separation", 10)
	scroll.add_child(wrap)

	empty_label = _label("Tháng này không còn vật phẩm nào. Cửa hàng làm mới khi sang tháng.",
		20, UiStyle.MIST, true)
	wrap.add_child(empty_label)

	grid = GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	wrap.add_child(grid)

	message_label = _label("", 18, UiStyle.INK)
	parent.add_child(message_label)

	_add_upgrade_footer("bach_bao")

	GameState.shop_changed.connect(_refresh)
	GameState.stats_changed.connect(_refresh)
	GameState.buildings_changed.connect(_refresh)
	_refresh()


func _on_open() -> void:
	message_label.text = ""
	_refresh()


func _refresh() -> void:
	if grid == null:
		return
	var level := GameState.get_level("bach_bao")
	info_label.text = "Cấp %d (tối đa %d ở Bậc %d)   ·   Hệ số giá: ×%s   ·   Làm mới khi sang tháng   ·   Vật phẩm: %d / %d   ·   Linh thạch: %d" % [
		level, GameState.max_building_level(), GameState.sect_rank,
		str(GameState.shop_price_coef()), GameState.shop_stock.size(), GameState.shop_limit(),
		GameState.spirit_stones]

	for c in grid.get_children():
		grid.remove_child(c)
		c.queue_free()
	empty_label.visible = GameState.shop_stock.is_empty()
	for i in GameState.shop_stock.size():
		grid.add_child(_make_card(i, GameState.shop_stock[i]))
	_refresh_upgrade()


func _make_card(index: int, entry: Dictionary) -> Control:
	var is_tech: bool = entry["kind"] == "technique"
	var price := GameState.shop_price(entry)
	var base_price: int
	var short: String
	var name: String
	var desc: String
	var icon: Texture2D
	if is_tech:
		var tech := Db.technique(entry["id"])
		base_price = tech.base_price
		short = tech.short_name
		name = tech.display_name
		desc = ""
		icon = tech.icon
	else:
		var item := Db.item(entry["id"])
		base_price = item.price
		short = item.short
		name = item.name
		desc = item.desc
		icon = item.icon
	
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

	# Icon (chữ tạm). Công pháp viền xanh, vật phẩm viền vàng.
	hbox.add_child(_make_square(68, icon, Color("#FBF4E4"),
		Color("#3E6D8E") if is_tech else UiStyle.GOLD))

	# Tên, mô tả, số đang có
	var texts := VBoxContainer.new()
	texts.custom_minimum_size = Vector2(200, 0)
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	texts.add_theme_constant_override("separation", 4)
	hbox.add_child(texts)
	texts.add_child(_label(name, 22, UiStyle.INK, true))
	texts.add_child(_label(desc, 15, UiStyle.INK, true))
	if is_tech:
		texts.add_child(_label("Công pháp", 15, Color("#3E6D8E")))
	else:
		texts.add_child(_label("Đang có: %d" % int(GameState.inventory.get(entry["id"], 0)),
			15, UiStyle.MIST))

	# Giá và nút mua
	var buy := VBoxContainer.new()
	buy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	buy.add_theme_constant_override("separation", 4)
	hbox.add_child(buy)

	var price_label := _label("%d Linh thạch" % price, 18, UiStyle.INK)
	price_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	buy.add_child(price_label)
	if price != base_price:
		var old := _label("Giá gốc %d" % base_price, 14, UiStyle.MIST)
		old.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		buy.add_child(old)

	var b := Button.new()
	b.custom_minimum_size = Vector2(170, 44)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 16)
	UiStyle.apply_button(b)
	if GameState.spirit_stones < price:
		b.text = "Không đủ Linh thạch"
		b.disabled = true
	else:
		b.text = "Mua"
	b.pressed.connect(_on_buy_pressed.bind(index))
	buy.add_child(b)
	return panel


func _on_buy_pressed(index: int) -> void:
	if index < 0 or index >= GameState.shop_stock.size():
		return
	var entry: Dictionary = GameState.shop_stock[index]
	var item_name: String = ""
	if entry["kind"] == "technique":
		item_name = Db.technique(entry["id"]).display_name
	elif entry["kind"] == "item":
		item_name = Db.item(entry["id"]).name
	var err := GameState.buy_shop_entry(index)
	message_label.text = err if err != "" else "Đã mua %s." % item_name


func _label(text: String, size: int, color: Color, wrap: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


func _make_square(box_size: int, tex: Texture2D, bg: Color, border: Color,
		tint: Color = Color.WHITE) -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(box_size, box_size)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.add_theme_stylebox_override("panel", UiStyle.flat(bg, border, 3, 6))
	
	var tr := TextureRect.new()
	tr.texture = tex
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.modulate = tint
	p.add_child(tr)
	
	return p
