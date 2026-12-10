class_name BracketView
extends Control

const BOX := Vector2(112, 56)
const GAP_X := 14.0           # khoảng cách ngang giữa các ô ở hàng dưới cùng
const ROW_GAP := 72.0         # khoảng cách dọc giữa các hàng
const LEVELS := 4             # 8 đội, 4, 2, 1

# Thẻ luôn nền sáng nên dùng màu chữ/viền tối cố định, không lấy từ UiStyle.INK
# (INK có thể là màu sáng khi giao diện tối)
const CARD_BG := Color("#FBF4E4")
const CARD_INK := Color("#1E1E24")

var boxes: Array = []         # boxes[level][i] = {"panel": Panel, "label": Label}


func _init() -> void:
	custom_minimum_size = Vector2(8 * BOX.x + 7 * GAP_X, LEVELS * BOX.y + (LEVELS - 1) * ROW_GAP)
	_build()


# Tâm ngang của ô thứ i ở hàng level (level 0 là hàng 8 đội dưới cùng)
func _center_x(level: int, i: int) -> float:
	if level == 0:
		return i * (BOX.x + GAP_X) + BOX.x / 2.0
	return (_center_x(level - 1, 2 * i) + _center_x(level - 1, 2 * i + 1)) / 2.0


# level 3 (nhà vô địch) ở trên cùng, level 0 ở dưới cùng
func _top_y(level: int) -> float:
	return (LEVELS - 1 - level) * (BOX.y + ROW_GAP)


func _build() -> void:
	for level in LEVELS:
		var row: Array = []
		for i in (8 >> level):
			# Dùng Panel (không phải PanelContainer): Panel không tự đổi cỡ theo nội dung, nên Label tự xuống dòng
			# không thể làm thẻ phình ra. Thẻ luôn đúng BOX.
			var panel := Panel.new()
			panel.add_theme_stylebox_override("panel", UiStyle.flat(CARD_BG, CARD_INK, 3, 6))
			panel.custom_minimum_size = BOX
			panel.size = BOX
			panel.clip_contents = true
			panel.position = Vector2(_center_x(level, i) - BOX.x / 2.0, _top_y(level))
			add_child(panel)
			var label := Label.new()
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			label.max_lines_visible = 2                         # tên quá dài thì cắt bằng dấu ba chấm
			label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			label.add_theme_font_size_override("font_size", 15)
			panel.add_child(label)
			label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 6)
			row.append({"panel": panel, "label": label})
		boxes.append(row)


func show_tournament(t: Tournament) -> void:
	var opp := "" if t.finished else t.opponent()
	for level in LEVELS:
		for i in boxes[level].size():
			var team: String = t.levels[level][i]
			var panel: Panel = boxes[level][i]["panel"]
			var label: Label = boxes[level][i]["label"]
			label.text = team if team != "" else "?"

			# Đội này đã thua ở trận kế tiếp chưa?
			var lost := false
			if team != "" and level + 1 < LEVELS:
				var parent_team: String = t.levels[level + 1][i >> 1]
				lost = parent_team != "" and parent_team != team

			var kind := "normal"
			if team == "":
				kind = "unknown"
			elif lost:
				kind = "lost"
			elif team == t.player_name:
				kind = "player"
			elif level == t.current_level and team == opp:
				kind = "rival"         # đối thủ của trận kế tiếp
			_style_box(panel, label, kind)
	queue_redraw()


func _style_box(panel: Panel, label: Label, kind: String) -> void:
	var bg := CARD_BG
	var border := CARD_INK
	var width := 3
	var font := CARD_INK
	match kind:
		"player":
			bg = Color("#EBD98F")
			border = UiStyle.GOLD
			width = 4
		"rival":
			border = Color("#C0392B")
			width = 4
		"lost", "unknown":
			bg = UiStyle.PAPER_DARK
			border = UiStyle.MIST
			width = 2
			font = UiStyle.MIST
	panel.add_theme_stylebox_override("panel", UiStyle.flat(bg, border, width, 6))
	label.add_theme_color_override("font_color", font)


# Các đường nối: từ đáy ô cha xuống, rẽ ngang qua hai ô con, rồi xuống đỉnh từng ô con
func _draw() -> void:
	var c := UiStyle.INK
	for level in range(1, LEVELS):
		for i in (8 >> level):
			var px := _center_x(level, i)
			var parent_bottom := _top_y(level) + BOX.y
			var child_top := _top_y(level - 1)
			var mid_y := parent_bottom + ROW_GAP / 2.0
			var x1 := _center_x(level - 1, 2 * i)
			var x2 := _center_x(level - 1, 2 * i + 1)
			draw_line(Vector2(px, parent_bottom), Vector2(px, mid_y), c, 3.0)
			draw_line(Vector2(x1, mid_y), Vector2(x2, mid_y), c, 3.0)
			draw_line(Vector2(x1, mid_y), Vector2(x1, child_top), c, 3.0)
			draw_line(Vector2(x2, mid_y), Vector2(x2, child_top), c, 3.0)
