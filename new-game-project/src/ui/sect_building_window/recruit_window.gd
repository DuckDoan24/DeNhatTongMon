class_name RecruitWindow
extends BaseWindow

# Màu chữ theo tư chất để người chơi nhận ra võ giả tốt ngay khi kiểm tra
var quality_colors := {
	"Hạ phẩm": Color("#8B9199"),
	"Phàm phẩm": Color("#1E1E24"),
	"Trung phẩm": Color("#2F8F7B"),
	"Thượng phẩm": Color("#3E6D8E"),
	"Cực phẩm": Color("#A07F10"),
}

var info_label: Label
var checks_label: Label
var check_button: Button
var card_area: CenterContainer
var message_label: Label

var pending: DiscipleData = null     # võ giả vừa kiểm tra, đang chờ người chơi quyết định
var _last_period := -1               # kỳ làm mới (mỗi 3 tháng) đã thấy lần cuối


func _init() -> void:
	window_size = Vector2(960, 640)


func _build_content(parent: VBoxContainer) -> void:
	title_label.text = "Chiêu Hiền Đường"

	info_label = Label.new()
	info_label.add_theme_font_size_override("font_size", 18)
	info_label.add_theme_color_override("font_color", UiStyle.INK)
	parent.add_child(info_label)

	# Hàng "Võ giả còn lại" và nút Kiểm tra tư chất
	var check_row := HBoxContainer.new()
	check_row.alignment = BoxContainer.ALIGNMENT_CENTER
	check_row.add_theme_constant_override("separation", 24)
	parent.add_child(check_row)

	checks_label = Label.new()
	checks_label.add_theme_font_size_override("font_size", 26)
	checks_label.add_theme_color_override("font_color", UiStyle.INK)
	check_row.add_child(checks_label)

	check_button = Button.new()
	check_button.custom_minimum_size = Vector2(260, 60)
	check_button.focus_mode = Control.FOCUS_NONE
	check_button.add_theme_font_size_override("font_size", 22)
	UiStyle.apply_button(check_button)
	check_button.pressed.connect(_on_check_pressed)
	check_row.add_child(check_button)

	# Khu vực hiện thẻ võ giả vừa kiểm tra
	card_area = CenterContainer.new()
	card_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(card_area)

	message_label = Label.new()
	message_label.add_theme_font_size_override("font_size", 18)
	message_label.add_theme_color_override("font_color", UiStyle.INK)
	parent.add_child(message_label)

	_add_upgrade_footer("chieu_hien")

	GameState.stats_changed.connect(_refresh)
	GameState.buildings_changed.connect(_refresh)
	GameState.roster_changed.connect(_refresh)
	_refresh()


func _on_open() -> void:
	message_label.text = ""
	_refresh()


# ---------- Cập nhật hiển thị ----------

func _refresh() -> void:
	if card_area == null:
		return
	_check_period()

	info_label.text = "Cấp %d (tối đa %d ở Bậc %d)   ·   Làm mới sau %d tháng   ·   Linh thạch: %d   ·   Đệ tử: %d / %d" % [
		GameState.get_level("chieu_hien"), GameState.max_building_level(), GameState.sect_rank,
		GameState.months_until_refresh(), GameState.spirit_stones,
		GameState.roster.size(), GameState.disciple_capacity()]

	var left: int = GameState.recruit_checks
	checks_label.text = "Võ giả còn lại: %d" % left

	if pending != null:
		check_button.text = "Kiểm tra tư chất"
		check_button.disabled = true
		check_button.tooltip_text = "Hãy chiêu mộ hoặc bỏ qua võ giả hiện tại trước."
	elif left <= 0:
		check_button.text = "Hết lượt kiểm tra"
		check_button.disabled = true
		check_button.tooltip_text = "Làm mới sau %d tháng." % GameState.months_until_refresh()
	else:
		check_button.text = "Kiểm tra tư chất"
		check_button.disabled = false
		check_button.tooltip_text = ""

	for c in card_area.get_children():
		card_area.remove_child(c)
		c.queue_free()
	if pending != null:
		card_area.add_child(_build_card(pending))
	else:
		var hint := Label.new()
		if left > 0:
			hint.text = "Bấm “Kiểm tra tư chất” để tìm một võ giả."
		else:
			hint.text = "Đã hết lượt kiểm tra.\nDanh sách làm mới sau %d tháng." \
				% GameState.months_until_refresh()
		hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hint.add_theme_font_size_override("font_size", 22)
		hint.add_theme_color_override("font_color", UiStyle.MIST)
		card_area.add_child(hint)

	_refresh_upgrade()


# Sang kỳ làm mới mới (mỗi 3 tháng) thì võ giả đang chờ quyết định sẽ rời đi
func _check_period() -> void:
	var p := floori((GameState.month - 1) / float(GameState.REFRESH_INTERVAL))
	if _last_period != -1 and p != _last_period and pending != null:
		message_label.text = "Danh sách đã làm mới, %s đã rời đi." % pending.display_name
		pending = null
	_last_period = p


func _build_card(d: DiscipleData) -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(780, 0)
	panel.add_theme_stylebox_override("panel", UiStyle.info_box())

	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	panel.add_child(margin)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 24)
	margin.add_child(hbox)

	# Avatar (chữ cái đầu, chờ asset)
	var av := PanelContainer.new()
	av.custom_minimum_size = Vector2(112, 112)
	av.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	av.add_theme_stylebox_override("panel", UiStyle.flat(d.color, UiStyle.INK, 3, 8))
	var initial := Label.new()
	initial.text = d.display_name.left(1)
	initial.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	initial.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	initial.add_theme_font_size_override("font_size", 56)
	initial.add_theme_color_override("font_color", Color.WHITE)
	initial.add_theme_color_override("font_outline_color", UiStyle.INK)
	initial.add_theme_constant_override("outline_size", 6)
	av.add_child(initial)
	hbox.add_child(av)

	# Thông tin
	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	texts.add_theme_constant_override("separation", 4)
	hbox.add_child(texts)

	texts.add_child(_label(d.display_name, 32, UiStyle.INK))
	texts.add_child(_label(d.quality, 24, quality_colors.get(d.quality, UiStyle.INK)))
	texts.add_child(_label("%s   ·   %s" % [d.school.name, d.realm_text()], 20, UiStyle.INK))
	texts.add_child(HSeparator.new())
	texts.add_child(_label("Máu: %d      Sức mạnh: %d      Linh lực: %d" % [
		d.max_health, d.strength, d.max_energy], 20, UiStyle.INK))
	texts.add_child(_label("Bước di chuyển: %d      Tầm đánh thường: %d" % [
		d.move_range, d.attack_range], 20, UiStyle.INK))

	# Nút quyết định
	var buy := VBoxContainer.new()
	buy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	buy.add_theme_constant_override("separation", 10)
	hbox.add_child(buy)


	var recruit_btn := Button.new()
	recruit_btn.custom_minimum_size = Vector2(230, 56)
	recruit_btn.focus_mode = Control.FOCUS_NONE
	recruit_btn.add_theme_font_size_override("font_size", 20)
	UiStyle.apply_button(recruit_btn)
	if GameState.roster.size() >= GameState.disciple_capacity():
		recruit_btn.text = "Đệ Tử Viện đã đầy"
		recruit_btn.disabled = true
	else:
		recruit_btn.text = "Chiêu mộ"
	recruit_btn.pressed.connect(_on_recruit_pressed)
	buy.add_child(recruit_btn)

	var skip_btn := Button.new()
	skip_btn.text = "Bỏ qua"
	skip_btn.custom_minimum_size = Vector2(230, 48)
	skip_btn.focus_mode = Control.FOCUS_NONE
	skip_btn.add_theme_font_size_override("font_size", 20)
	UiStyle.apply_button(skip_btn)
	skip_btn.pressed.connect(_on_skip_pressed)
	buy.add_child(skip_btn)

	return panel


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


# ---------- Thao tác ----------

func _on_check_pressed() -> void:
	if pending != null:
		return
	if not GameState.consume_recruit_checks():
		message_label.text = "Đã hết lượt kiểm tra."
		return
	pending = DiscipleData.random(GameState.sect_rank, _used_names())
	message_label.text = ""
	_refresh()


func _on_recruit_pressed() -> void:
	if pending == null:
		return
	var d := pending
	var err := GameState.recruit(d)
	if err != "":
		message_label.text = err      # giữ nguyên võ giả để người chơi xử lý rồi chiêu mộ lại
		return
	pending = null
	message_label.text = "Đã chiêu mộ %s." % d.display_name
	_refresh()


func _on_skip_pressed() -> void:
	if pending == null:
		return
	message_label.text = "Đã bỏ qua %s." % pending.display_name
	pending = null
	_refresh()


# Tên đã dùng, để võ giả mới không trùng tên đệ tử đang có hoặc đã hy sinh
func _used_names() -> Array:
	var names := []
	for d in GameState.roster:
		names.append(d.display_name)
	for d in GameState.fallen:
		names.append(d.display_name)
	return names
