class_name GraveyardWindow
extends BaseWindow

const TABLET_SIZE := Vector2(210, 260)
const WOOD := Color("#5A3E2B")
const WOOD_DARK := Color("#2B1D12")
const CREAM := Color("#F1E6CF")
const GOLD_TEXT := Color("#E2C45A")

var info_label: Label
var empty_label: Label
var grid: GridContainer


func _init() -> void:
	window_size = Vector2(1000, 660)


func _build_content(parent: VBoxContainer) -> void:
	title_label.text = "Linh Vị Đường"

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
	wrap.add_theme_constant_override("separation", 12)
	scroll.add_child(wrap)

	grid = GridContainer.new()
	grid.columns = 4
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 16)
	wrap.add_child(grid)

	empty_label = Label.new()
	empty_label.text = "Chưa có đệ tử nào hy sinh."
	empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty_label.add_theme_font_size_override("font_size", 22)
	empty_label.add_theme_color_override("font_color", UiStyle.TEXT_MUTED)
	wrap.add_child(empty_label)

	GameState.roster_changed.connect(_refresh)
	_refresh()


func _on_open() -> void:
	_refresh()


func _refresh() -> void:
	if grid == null:
		return
	info_label.text = "Số đệ tử đã hy sinh: %d" % GameState.fallen.size()
	for c in grid.get_children():
		grid.remove_child(c)
		c.queue_free()

	if GameState.fallen.is_empty():
		grid.add_child(_make_tablet(null))     # một tấm bia trống
		empty_label.visible = true
		return
	empty_label.visible = false
	# Người hy sinh gần nhất xếp trước
	for i in range(GameState.fallen.size() - 1, -1, -1):
		grid.add_child(_make_tablet(GameState.fallen[i]))


func _make_tablet(d: DiscipleData) -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = TABLET_SIZE
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", _tablet_style())

	var margin := MarginContainer.new()
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	margin.add_theme_constant_override("margin_top", 30)
	margin.add_theme_constant_override("margin_bottom", 14)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	margin.add_child(vbox)

	if d == null:
		return panel      # bia trống: không có chữ

	panel.tooltip_text = "%s\nTư chất: %s\nTu vi: %d\nMáu %d   Sức mạnh %d   Linh lực %d" % [
		d.display_name, d.quality, d.cultivation_points,
		d.max_health, d.strength, d.max_energy]

	vbox.add_child(_text("Linh vị", 16, GOLD_TEXT))
	vbox.add_child(HSeparator.new())
	vbox.add_child(_text(d.display_name, 26, CREAM))
	vbox.add_child(_text("%s · %s" % [d.school.name, d.quality], 16, CREAM))
	vbox.add_child(_text(d.realm_text(), 16, CREAM))

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(spacer)

	var when := "Hy sinh tháng %d" % d.death_month if d.death_month > 0 else "Đã hy sinh"
	vbox.add_child(_text(when, 15, GOLD_TEXT))
	if d.death_place != "":
		vbox.add_child(_text(d.death_place, 15, GOLD_TEXT))
	return panel


# Bia gỗ: đỉnh bo tròn, chân vuông
func _tablet_style() -> StyleBoxFlat:
	var s := UiStyle.flat(WOOD, WOOD_DARK, 4, 6)
	s.corner_radius_top_left = 50
	s.corner_radius_top_right = 50
	return s


func _text(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l
