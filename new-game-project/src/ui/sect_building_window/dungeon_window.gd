class_name DungeonWindow
extends BaseWindow

signal level_chosen(index: int)      # 0-based: 0 = Bí Cảnh cấp 1

# TẠM: thông tin hiển thị của 2 cấp độ (theo GDD). Sau này đọc từ LevelData.
const DUNGEONS := [
	{"name": "Rừng Mê", "enemies": "Yêu Lang ×4"},
	{"name": "Cửa Cốc", "enemies": "Linh Xà ×3"},
]

var info_label: Label
var list_box: VBoxContainer


func _init() -> void:
	window_size = Vector2(900, 560)


func _build_content(parent: VBoxContainer) -> void:
	title_label.text = "Bí Cảnh"

	info_label = Label.new()
	info_label.text = "Thắng một cấp độ để mở khóa cấp độ kế tiếp và chế độ đánh tự động ở cấp độ đó."
	info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_label.add_theme_font_size_override("font_size", 18)
	info_label.add_theme_color_override("font_color", UiStyle.TEXT)
	parent.add_child(info_label)

	list_box = VBoxContainer.new()
	list_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_box.add_theme_constant_override("separation", 14)
	parent.add_child(list_box)

	footer_hint.text = "Đệ tử bị hạ gục trong Bí Cảnh sẽ chết vĩnh viễn."
	GameState.stats_changed.connect(_refresh)
	GameState.training_changed.connect(_refresh)
	_refresh()


func _on_open() -> void:
	_refresh()


func _refresh() -> void:
	if list_box == null:
		return
	for c in list_box.get_children():
		list_box.remove_child(c)
		c.queue_free()
	for i in DUNGEONS.size():
		list_box.add_child(_make_card(i))


func _make_card(i: int) -> Control:
	var d: Dictionary = DUNGEONS[i]
	var level := i + 1
	var unlocked := GameState.dungeon_unlocked(i)
	var cleared := GameState.dungeon_cleared[i]

	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", UiStyle.flat(
		Color("#FBF4E4") if unlocked else UiStyle.PAPER_DARK,
		UiStyle.INK if unlocked else UiStyle.MIST, 3, 8))

	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	panel.add_child(margin)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 16)
	margin.add_child(hbox)

	var texts := VBoxContainer.new()
	texts.custom_minimum_size = Vector2(380, 0)
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.add_theme_constant_override("separation", 4)
	hbox.add_child(texts)

	var ink := UiStyle.INK2 if unlocked else UiStyle.MIST
	texts.add_child(_label("Cấp độ %d: %s" % [level, d["name"]], 28, ink, false))

	if cleared:
		texts.add_child(_label("Đã vượt qua", 18, Color("#2F8F7B"), false))
	elif unlocked:
		texts.add_child(_label("Chưa vượt qua", 18, UiStyle.INK, false))
	else:
		texts.add_child(_label("Đã khóa. Hãy vượt qua cấp độ %d để mở khóa." % i, 18, UiStyle.MIST, true))

	texts.add_child(_label("Kẻ địch: %s" % d["enemies"], 18, ink, false))
	texts.add_child(_label("Linh thạch: thắng lần đầu %d   ·   chơi lại %d   ·   tự động %d" % [
		GameState.dungeon_reward_first(level), GameState.dungeon_reward_replay(level),
		GameState.dungeon_reward_auto(level)], 16, ink, true))

	var b := Button.new()
	b.text = "Chiến đấu"
	b.custom_minimum_size = Vector2(180, 56)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 22)
	UiStyle.apply_button(b)
	b.disabled = not unlocked
	b.tooltip_text = "" if unlocked else "Hãy vượt qua cấp độ trước."
	b.pressed.connect(func(): level_chosen.emit(i))
	hbox.add_child(b)
	return panel


func _label(text: String, size: int, color: Color, wrap: bool) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l
