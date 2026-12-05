class_name CombatHUD
extends CanvasLayer

signal action_selected(action_id: String)

const HUD_HEIGHT := 150
const SLOTS_PER_PAGE := 10
const SLOT_SIZE := 64

var color_ink := UiStyle.TEXT
var color_paper := UiStyle.PAPER
var color_paper_dark := UiStyle.PAPER_DARK
var color_hp := UiStyle.HP
var color_energy := UiStyle.ENERGY
var color_gold := UiStyle.GOLD
var color_mist := UiStyle.TEXT_MUTED

# Nhãn chữ thay icon (chưa có asset). Sau này thêm khóa "icon" rồi gán texture cho nút.
var base_action_defs := {
	"move": {"label": "Di\nchuyển", "display_name": "Di chuyển",
		"description": "Đi tới ô trong tầm di chuyển.\nKhông kết thúc lượt."},
	"basic_attack": {"label": "Đánh\nthường", "display_name": "Đánh thường",
		"description": "Đánh một kẻ địch trong tầm.\nKết thúc lượt."},
	"energize": {"label": "Tụ\nkhí", "display_name": "Tụ khí",
		"description": "Hồi 25% Linh lực tối đa.\nKết thúc lượt."},
	"wait": {"label": "Bỏ\nlượt", "display_name": "Bỏ lượt",
		"description": "Kết thúc lượt mà không làm gì."},
}

var unit: Unit = null
var actions: Array[String] = []      # các hành động của đơn vị đang chọn
var page := 0
var active_action := ""           # hành động đang được chọn (-1 là chưa chọn)
var _last_sig: Array = []

var root: PanelContainer
var avatar_panel: PanelContainer
var avatar_tex: TextureRect
var avatar_label: Label
var hp_bar: ProgressBar
var en_bar: ProgressBar
var atk_label: Label
# Các ô kỹ năng là PanelContainer (slot), không còn dùng Button.
var skill_slots: Array[PanelContainer] = []
var slot_icons: Array[TextureRect] = []
var slot_key_labels: Array[Label] = []
var hovered_slot := -1
var prev_button: Button
var next_button: Button
var page_label: Label


func _ready() -> void:
	layer = 10
	_build_ui()
	set_unit(null)


# ---------- API cho Level ----------

func set_unit(new_unit: Unit) -> void:
	unit = new_unit
	page = 0
	active_action = ""
	actions = _build_actions(unit)
	_last_sig = []
	_refresh()


func set_active_action(id: String) -> void:
	active_action = id
	_last_sig = []
	_refresh()


# Danh sách hành động của đơn vị. Sau này nối thêm kỹ năng vào đây.
func _build_actions(u: Unit) -> Array[String]:
	var list: Array[String] = []
	if u == null:
		return list
	list.append("move")
	list.append("basic_attack")
	list.append("energize")
	list.append("wait")
	for skill in u.skills:
		list.append(skill)
	return list


@warning_ignore("unused_parameter")
func _is_action_enabled(id: String) -> bool:
	if unit == null or unit.is_dead or unit.busy or unit.is_taken_turn or unit.team == Unit.Team.ENEMY:
		return false
	if base_action_defs.get(id) == null:
		return unit.energy >= Db.skill(id).energy_cost
	return true


# ---------- Dựng giao diện ----------

func _build_ui() -> void:
	root = PanelContainer.new()
	root.anchor_left = 0.0
	root.anchor_right = 1.0
	root.anchor_top = 1.0
	root.anchor_bottom = 1.0
	root.offset_left = 0.0
	root.offset_right = 0.0
	root.offset_top = -HUD_HEIGHT
	root.offset_bottom = 0.0
	root.mouse_filter = Control.MOUSE_FILTER_STOP     # bấm vào thanh HUD không lọt xuống sàn đấu
	root.add_theme_stylebox_override("panel", UiStyle.bar_panel())
	add_child(root)

	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	root.add_child(margin)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 20)
	margin.add_child(hbox)

	# 1) Avatar (placeholder: chữ cái đầu của tên; có texture thì hiện texture)
	avatar_panel = PanelContainer.new()
	avatar_panel.custom_minimum_size = Vector2(110, 110)
	avatar_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	avatar_tex = TextureRect.new()
	avatar_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	avatar_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	avatar_panel.add_child(avatar_tex)
	avatar_label = Label.new()
	avatar_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	avatar_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	avatar_label.add_theme_font_size_override("font_size", 48)
	avatar_label.add_theme_color_override("font_color", Color.WHITE)
	avatar_label.add_theme_color_override("font_outline_color", color_ink)
	avatar_label.add_theme_constant_override("outline_size", 6)
	avatar_panel.add_child(avatar_label)
	hbox.add_child(avatar_panel)

	# 2) Thanh máu, thanh linh lực, chỉ số tấn công (xếp dọc, máu ở trên cùng)
	var stats := VBoxContainer.new()
	stats.custom_minimum_size = Vector2(340, 0)
	stats.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	stats.add_theme_constant_override("separation", 8)
	hp_bar = _make_bar(color_hp)
	en_bar = _make_bar(color_energy)
	atk_label = Label.new()
	atk_label.add_theme_font_size_override("font_size", 22)
	atk_label.add_theme_color_override("font_color", color_ink)
	stats.add_child(hp_bar)
	stats.add_child(en_bar)
	stats.add_child(atk_label)
	hbox.add_child(stats)

	# Khoảng đệm đẩy tab hành động sang phải
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_child(spacer)

	# 3) Tab 10 ô hành động, có mũi tên chuyển trang
	var tab := VBoxContainer.new()
	tab.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tab.add_theme_constant_override("separation", 4)
	hbox.add_child(tab)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	tab.add_child(row)

	prev_button = _make_arrow("<", -1)
	row.add_child(prev_button)

	var slots_box := HBoxContainer.new()
	slots_box.add_theme_constant_override("separation", 6)
	row.add_child(slots_box)
	for i in SLOTS_PER_PAGE:
		# Slot là PanelContainer, chỉ chứa hình kỹ năng và nhãn phím tắt.
		var slot := PanelContainer.new()
		slot.custom_minimum_size = Vector2(SLOT_SIZE, SLOT_SIZE)
		slot.mouse_filter = Control.MOUSE_FILTER_STOP
		slot.add_theme_stylebox_override("panel", UiStyle.button_style("normal", "slot"))
		slot.gui_input.connect(_on_slot_gui_input.bind(i))
		slot.mouse_entered.connect(_on_slot_mouse_entered.bind(i))
		slot.mouse_exited.connect(_on_slot_mouse_exited.bind(i))

		var icon_rect := TextureRect.new()
		icon_rect.name = "SkillIcon"
		icon_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		icon_rect.offset_left = 8
		icon_rect.offset_top = 8
		icon_rect.offset_right = -8
		icon_rect.offset_bottom = -8
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(icon_rect)

		var key := Label.new()
		key.text = str((i + 1) % 10)
		key.position = Vector2(5, 1)
		key.add_theme_font_size_override("font_size", 12)
		key.add_theme_color_override("font_color", color_mist)
		key.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(key)

		slots_box.add_child(slot)
		skill_slots.append(slot)
		slot_icons.append(icon_rect)
		slot_key_labels.append(key)

	next_button = _make_arrow(">", 1)
	row.add_child(next_button)

	page_label = Label.new()
	page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page_label.add_theme_font_size_override("font_size", 14)
	page_label.add_theme_color_override("font_color", color_ink)
	tab.add_child(page_label)


func _make_bar(fill_color: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(0, 28)
	bar.show_percentage = false
	bar.add_theme_stylebox_override("background", _box(color_ink, color_ink, 2, 3))
	bar.add_theme_stylebox_override("fill", _box(fill_color, fill_color, 0, 3))
	var label := Label.new()
	label.name = "Text"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", Color.WHITE)
	label.add_theme_color_override("font_outline_color", color_ink)
	label.add_theme_constant_override("outline_size", 4)
	bar.add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return bar


func _make_arrow(text: String, delta: int) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(36, SLOT_SIZE)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(_change_page.bind(delta))
	return b


func _box(bg: Color, border: Color, border_w: int, radius: int = 4) -> StyleBoxFlat:
	return UiStyle.flat(bg, border, border_w, radius)


# ---------- Cập nhật hiển thị ----------

func _process(_delta: float) -> void:
	var sig: Array = []
	if unit:
		sig = [unit.health, unit.energy,
			unit.is_taken_turn, unit.busy, unit.is_dead]
	sig.append(active_action)
	sig.append(page)
	if sig != _last_sig:
		_last_sig = sig
		_refresh()


func _refresh() -> void:
	_refresh_stats()
	_refresh_slots()


func _refresh_stats() -> void:
	if unit == null:
		avatar_tex.texture = null
		avatar_label.text = "?"
		avatar_panel.add_theme_stylebox_override("panel", _box(color_mist, color_ink, 3))
		_set_bar(hp_bar, 0, 1, "Máu  —")
		_set_bar(en_bar, 0, 1, "Linh lực  —")
		atk_label.text = "Tấn công: —"
		return
	avatar_tex.texture = unit.avatar
	avatar_label.text = "" if unit.avatar else unit.display_name.left(1)
	avatar_panel.add_theme_stylebox_override("panel", _box(Color.TRANSPARENT, color_ink, 3))
	_set_bar(hp_bar, unit.health, unit.max_health,
		"Máu  %d / %d" % [unit.health, unit.max_health])
	_set_bar(en_bar, unit.energy, unit.max_energy,
		"Linh lực  %d / %d" % [unit.energy, unit.max_energy])
	atk_label.text = "Tấn công: %d" % unit.strength


func _set_bar(bar: ProgressBar, value: float, max_value: float, text: String) -> void:
	bar.max_value = max_value
	bar.value = value
	(bar.get_node("Text") as Label).text = text


func _refresh_slots() -> void:
	var pages := _page_count()
	for i in SLOTS_PER_PAGE:
		var slot := skill_slots[i]
		var icon_rect := slot_icons[i]
		var idx := page * SLOTS_PER_PAGE + i

		if idx >= actions.size():
			icon_rect.texture = null
			slot.tooltip_text = ""
			slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_style_slot(slot, "empty")
			continue

		var id := actions[idx]
		var display_name: String = ""
		var description: String = ""
		if base_action_defs.get(id) != null:
			match id:
				"move":
					icon_rect.texture = preload("res://assets/basic_icons/move.png")
				"basic_attack":
					icon_rect.texture = preload("res://assets/basic_icons/attack.png")
				"energize":
					icon_rect.texture = preload("res://assets/basic_icons/energize.png")
				"wait":
					icon_rect.texture = preload("res://assets/basic_icons/wait.png")
			var action_data: Dictionary = base_action_defs[id]
			display_name = action_data["display_name"]
			description = action_data["description"]
		else:
			var skill: SkillData = Db.skill(id)
			icon_rect.texture = skill.icon
			display_name = skill.display_name
			description = skill.description

		slot.tooltip_text = "%s [%d]\\n%s" % [
			display_name, (i + 1) % 10, description
		]

		var enabled := _is_action_enabled(id)
		slot.mouse_filter = Control.MOUSE_FILTER_STOP if enabled else Control.MOUSE_FILTER_IGNORE

		if not enabled:
			_style_slot(slot, "disabled")
		else:
			_style_slot(
				slot,
				"active" if id == active_action else (
					"hover" if hovered_slot == i else "enabled"
				)
			)

	prev_button.disabled = page <= 0
	next_button.disabled = page >= pages - 1
	page_label.text = "Trang %d / %d" % [page + 1, pages]
	page_label.visible = pages > 1


func _style_slot(slot: PanelContainer, state: String) -> void:
	var style: StyleBox
	match state:
		"active":
			style = UiStyle.button_style("normal", "slot").duplicate()
			if style is StyleBoxTexture:
				(style as StyleBoxTexture).modulate_color = Color(1.0, 0.82, 0.48)
			elif style is StyleBoxFlat:
				(style as StyleBoxFlat).border_color = UiStyle.GOLD
				(style as StyleBoxFlat).set_border_width_all(5)
		"hover":
			style = UiStyle.button_style("hover", "slot")
		"disabled":
			style = UiStyle.button_style("disabled", "slot")
		_:
			style = UiStyle.button_style("normal", "slot")
	slot.add_theme_stylebox_override("panel", style)


func _on_slot_gui_input(event: InputEvent, i: int) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			_on_slot_pressed(i)


func _on_slot_mouse_entered(i: int) -> void:
	hovered_slot = i
	_refresh_slots()


func _on_slot_mouse_exited(i: int) -> void:
	if hovered_slot == i:
		hovered_slot = -1
	_refresh_slots()


func _page_count() -> int:
	return maxi(1, ceili(float(actions.size()) / SLOTS_PER_PAGE))


func _change_page(delta: int) -> void:
	page = clampi(page + delta, 0, _page_count() - 1)
	_last_sig = []
	_refresh()


# ---------- Nhận thao tác ----------

func _on_slot_pressed(i: int) -> void:
	var idx := page * SLOTS_PER_PAGE + i
	if idx >= actions.size():
		return
	var id := actions[idx]
	if not _is_action_enabled(id):
		return
	action_selected.emit(id)


# Phím số 1..9, 0 tương ứng 10 ô của trang hiện tại
func _unhandled_key_input(event: InputEvent) -> void:
	if unit == null or not event.pressed or event.echo:
		return
	var slot := -1
	if event.keycode >= KEY_1 and event.keycode <= KEY_9:
		slot = event.keycode - KEY_1
	elif event.keycode == KEY_0:
		slot = 9
	if slot >= 0:
		_on_slot_pressed(slot)
		get_viewport().set_input_as_handled()
