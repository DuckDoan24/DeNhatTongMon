extends Node
# Autoload "TutorialManager" — đặt SAU Db, GameState và SaveService trong Project Settings > Autoload.
#
# Hướng dẫn chạy theo dữ liệu (res://data/tutorial/tutorial_steps.json). Mỗi bước có:
#   id          : định danh (lưu trong GameState.tutorial["step"], nên đổi tên id sẽ làm hỏng bản lưu cũ)
#   say         : các trang lời thoại của Vân Trưởng lão; dùng {sect} {recruit} {tech} {skill} {tu_vi}
#   target      : thành phần UI cần bấm. Có target thì mọi thứ khác bị khóa (chỉ bấm được vào target)
#   wait        : điều kiện hoàn thành (kiểm tra mỗi khung hình, không phụ thuộc thứ tự thao tác)
#   on_enter    : hành động chạy một lần khi vào bước (phải idempotent vì có thể vào lại sau khi tải game)
#   on_done     : hành động chạy khi hoàn thành bước
#   needs_screen: bước chỉ hợp lệ ở màn này (TEAM, BATTLE); rời màn thì quay lại bước "rewind"
#   next        : bước kế tiếp nếu không phải bước ngay sau trong danh sách
#   silent      : true = không hiện hộp thoại, không khóa gì, chỉ chờ điều kiện "wait" (vd. lúc đang đánh)
#
# Chế độ khóa của overlay ở trang cuối của bước:
#   HOLE: có target, chỉ bấm được vào target.   FULL: không target, không wait, chỉ bấm Tiếp tục.
#   FREE: có wait nhưng không target (chiến đấu, chọn đội...), không khóa gì.
# Đang có bảng thông báo (MessageWindow) thì luôn là FREE để người chơi đóng được bảng.

const STEPS_PATH := "res://data/tutorial/tutorial_steps.json"
const FIRST_STEP := "intro"
const DIM := Color(0, 0, 0, 0.55)
const GOLD := Color("#C9A227")
const HOLE_PAD := 8.0
const ELDER_NAME := "Vân Trưởng lão"

enum Lock { FREE, FULL, HOLE }

var main: Main = null
var sect: SectScreen = null
var battle: Battle = null

var _steps: Array = []
var _index_of := {}
var _page := 0
var _entered := false
var _ctx := {}                     # dữ liệu tạm của bước hiện tại (hiện chưa bước nào dùng)
var _lock: Lock = Lock.FREE
var _skip_armed := false
var _dragging := false
var _drag_offset := Vector2.ZERO
var _manual_pos := false
var _dismissed := false             # người chơi đã bấm "Đã hiểu": ẩn hộp thoại của bước đang ở chế độ FREE
var _time := 0.0

var _layer: CanvasLayer
var _root: Control
var _blockers: Array[ColorRect] = []     # trên, dưới, trái, phải của lỗ hổng
var _hole_frame: Panel
var _dialog: PanelContainer
var _text_label: Label
var _hint_label: Label
var _next_button: Button
var _skip_button: Button


func _ready() -> void:
	_load_steps()
	_build_ui()
	GameState.state_loaded.connect(_on_state_loaded)


# Main gọi một lần trong _ready sau khi dựng xong các màn
func bind(p_main: Main, p_sect: SectScreen, p_battle: Battle) -> void:
	main = p_main
	sect = p_sect
	battle = p_battle


# ---------- Dữ liệu bước ----------

func _load_steps() -> void:
	var raw = JSON.parse_string(FileAccess.get_file_as_string(STEPS_PATH))
	if not (raw is Array):
		push_error("Không đọc được %s" % STEPS_PATH)
		return
	_steps = raw
	for i in _steps.size():
		_index_of[str(_steps[i]["id"])] = i


func _current() -> Dictionary:
	var id := str(GameState.tutorial.get("step", ""))
	if _index_of.has(id):
		return _steps[_index_of[id]]
	return {}


func _go_to(id: String) -> void:
	GameState.tutorial["step"] = id
	_page = 0
	_entered = false
	_ctx.clear()
	_manual_pos = false
	_dismissed = false
	_disarm_skip()


func _complete_step(s: Dictionary) -> void:
	for a in s.get("on_done", []):
		_run_action(str(a))
	if not GameState.tutorial_active():
		return
	if s.has("next"):
		_go_to(str(s["next"]))
		return
	var i: int = _index_of[str(s["id"])] + 1
	if i >= _steps.size():
		_finish()
	else:
		_go_to(str(_steps[i]["id"]))


func _rewind(s: Dictionary) -> void:
	GameState.tutorial_reset_dungeon()
	_go_to(str(s.get("rewind", "dungeon_retry")))


func _finish() -> void:
	GameState.tutorial["active"] = false
	GameState.tutorial["step"] = ""
	_root.visible = false
	SaveService.autosave()


# Tải game: chạy lại bước đang dở từ trang đầu
func _on_state_loaded() -> void:
	_page = 0
	_entered = false
	_ctx.clear()
	_manual_pos = false
	_dismissed = false


# ---------- Vòng lặp ----------

func _is_running() -> bool:
	if _steps.is_empty() or main == null or sect == null or battle == null:
		return false
	if not GameState.tutorial_active():
		return false
	return main.screen in [Main.Screen.SECT, Main.Screen.TEAM, Main.Screen.BATTLE]


func _process(delta: float) -> void:
	_time += delta
	var running := _is_running()
	_root.visible = running
	if not running:
		return
	if str(GameState.tutorial.get("step", "")) == "":
		_go_to(FIRST_STEP)
	var s := _current()
	if s.is_empty():
		_finish()
		return
	if not _entered:
		_entered = true
		for a in s.get("on_enter", []):
			_run_action(str(a))
	var pages: Array = s.get("say", [])
	var on_last := _page >= pages.size() - 1
	if on_last and s.has("wait") and _check(str(s["wait"])):
		_complete_step(s)
		return
	if s.has("needs_screen") and not _on_screen(str(s["needs_screen"])):
		_rewind(s)
		return
	if s.get("silent", false):
		_lock = Lock.FREE
		_dialog.visible = false
		_update_blockers(s)
		return
	_lock = _compute_lock(s, on_last)
	if _dismissed and _lock == Lock.FREE:
		_dialog.visible = false          # đã đọc xong: nhường màn hình cho người chơi
		_update_blockers(s)
		return
	_dialog.visible = true
	_update_dialog(s, pages, on_last)
	_update_blockers(s)


func _compute_lock(s: Dictionary, on_last: bool) -> Lock:
	if not on_last:
		return Lock.FULL
	if sect.message_window.visible:
		return Lock.FREE
	if s.has("target"):
		return Lock.HOLE if _resolve_target(str(s["target"])) != null else Lock.FREE
	if s.has("wait"):
		return Lock.FREE
	return Lock.FULL


# ---------- Hành động ----------

func _run_action(action: String) -> void:
	match action:
		"force_candidate":
			GameState.tutorial["force_candidate"] = true
		"mark_recruit":
			if not GameState.roster.is_empty():
				GameState.tutorial["recruit_id"] = GameState.roster.back().id
		"grant_bonus":
			if not GameState.tutorial.get("bonus_given", false):
				GameState.tutorial["bonus_given"] = true
				GameState.spirit_stones += GameState.TUTORIAL_BONUS
			if str(GameState.tutorial.get("tech_id", "")) == "":
				GameState.tutorial["tech_id"] = GameState.tutorial_pick_tech()
			GameState.tutorial_force_shop()
		"force_shop":
			GameState.tutorial_force_shop()
		"finish_tutorial":
			_finish()
		_:
			push_warning("Hành động hướng dẫn không biết: %s" % action)


# ---------- Điều kiện hoàn thành ----------

func _check(cond: String) -> bool:
	var parts := cond.split(":")
	var kind := parts[0]
	var arg := parts[1] if parts.size() > 1 else ""
	match kind:
		"win":
			return _window_visible(arg)
		"!win":
			return not _window_visible(arg)
		"checked":
			return sect.recruit_window.pending != null
		"roster_min":
			return GameState.roster.size() >= int(arg)
		"picker":
			var w := _window(arg) as TrainingWindow
			return w != null and w.picker.visible
		"slot":
			return _slot_has_recruit(arg)
		"slot_empty":
			return GameState.get_slots(arg)[0]["disciple"] == null
		"slot_tech":
			var slot: Dictionary = GameState.get_slots(arg)[0]
			return slot["disciple"] != null and slot["technique"] != ""
		"tech_owned":
			var tid := str(GameState.tutorial.get("tech_id", ""))
			return tid != "" and GameState.owned_techniques.has(tid)
		"screen":
			return _on_screen(arg)
		"phase_combat":
			return battle.phase == Battle.Phase.COMBAT
		"dungeon_cleared":
			return GameState.dungeon_cleared[0]
		"month_min":
			return GameState.month >= int(arg)
		_:
			push_warning("Điều kiện hướng dẫn không biết: %s" % cond)
			return false


func _on_screen(screen_name: String) -> bool:
	return main.screen == Main.Screen[screen_name]


func _window(window_name: String) -> BaseWindow:
	match window_name:
		"recruit":
			return sect.recruit_window
		"hall":
			return sect.hall_window
		"tu_linh":
			return sect.tu_linh_window
		"dien_vo":
			return sect.dien_vo_window
		"bach_bao":
			return sect.bach_bao_window
		"dungeon":
			return sect.dungeon_window
	return null


func _window_visible(window_name: String) -> bool:
	if window_name == "message":
		return sect.message_window.visible
	var w := _window(window_name)
	return w != null and w.visible


func _slot_has_recruit(building_id: String) -> bool:
	var d: DiscipleData = GameState.get_slots(building_id)[0]["disciple"]
	return d != null and d.id == int(GameState.tutorial.get("recruit_id", 0))


# ---------- Tìm thành phần UI để tô sáng ----------

func _resolve_target(key: String) -> Control:
	var c := _find_target(key)
	if c != null and is_instance_valid(c) and c.is_visible_in_tree() \
			and not c.is_queued_for_deletion():
		return c
	return null


func _find_target(key: String) -> Control:
	var parts := key.split(":")
	var kind := parts[0]
	var arg := parts[1] if parts.size() > 1 else ""
	match kind:
		"building":
			return sect.building_buttons.get(arg)
		"next_month":
			return sect.next_month_button
		"close":
			var w := _window(arg)
			return w.close_button if w != null else null
		"recruit_check":
			return sect.recruit_window.check_button
		"recruit_btn":
			return _find_button(sect.recruit_window.card_area, "Chiêu mộ")
		"dungeon_fight":
			var box := sect.dungeon_window.list_box
			if box.get_child_count() == 0:
				return null
			return _find_button(box.get_child(0), "Chiến đấu")
		"slot":
			var w := _window(arg) as TrainingWindow
			return w.big_buttons[0] if w != null else null
		"tech_slot":
			var w := _window(arg) as TrainingWindow
			return w.small_buttons[0] if w != null else null
		"pick_recruit":
			return _find_picker_entry(arg, true)
		"pick_first":
			return _find_picker_entry(arg, false)
		"buy_tech":
			return _find_buy_button()
	return null


func _find_button(root: Node, text: String) -> Button:
	for c in root.get_children():
		if c is Button and (text == "" or c.text == text):
			return c
		var r := _find_button(c, text)
		if r != null:
			return r
	return null


func _find_label(root: Node, text: String) -> Label:
	for c in root.get_children():
		if c is Label and c.text == text:
			return c
		var r := _find_label(c, text)
		if r != null:
			return r
	return null


# Mục trong lớp chọn của Tụ Linh Trận / Diễn Võ Trường: đúng đệ tử chiêu mộ, hoặc mục khả dụng đầu tiên
func _find_picker_entry(window_name: String, recruit_only: bool) -> Button:
	var w := _window(window_name) as TrainingWindow
	if w == null or not w.picker.visible:
		return null
	var d := GameState.tutorial_recruit()
	for b in w.picker_list.get_children():
		if not (b is Button) or b.disabled or b.is_queued_for_deletion():
			continue
		if not recruit_only:
			return b
		if d != null and b.text.begins_with(d.display_name):
			return b
	return null


# Nút Mua trong thẻ của công pháp hướng dẫn ở Bách Bảo Điện
func _find_buy_button() -> Button:
	var tid := str(GameState.tutorial.get("tech_id", ""))
	if tid == "":
		return null
	var grid := sect.bach_bao_window.grid
	var tech_name: String = Db.technique(tid).display_name
	var lbl := _find_label(grid, tech_name)
	if lbl == null:
		return null
	var card: Node = lbl
	while card != null and card.get_parent() != grid:
		card = card.get_parent()
	if card == null:
		return null
	return _find_button(card, "")


# ---------- Hiển thị ----------

func _fmt(t: String) -> String:
	var r := GameState.tutorial_recruit()
	var tid := str(GameState.tutorial.get("tech_id", ""))
	t = t.replace("{sect}", GameState.sect_name)
	t = t.replace("{recruit}", r.display_name if r != null else "đệ tử mới")
	t = t.replace("{tu_vi}", str(GameState.preview_tu_vi(r) if r != null else GameState.TU_VI_POINTS[0]))
	t = t.replace("{tech}", Db.technique(tid).display_name if tid != "" else "công pháp")
	var skill_name := "kỹ năng đầu tiên"
	if r != null and not r.skills.is_empty():
		skill_name = Db.skill(r.skills[0]).display_name
	t = t.replace("{skill}", skill_name)
	return t


func _update_dialog(s: Dictionary, pages: Array, on_last: bool) -> void:
	var text := _fmt(str(pages[_page])) if _page < pages.size() else ""
	if _text_label.text != text:
		_text_label.text = text
		_dialog.reset_size()
	var waiting := on_last and s.has("wait")
	var can_dismiss := waiting and _lock == Lock.FREE    # bước chờ thao tác tự do: cho phép tắt hộp thoại
	_next_button.visible = not waiting or can_dismiss
	if can_dismiss:
		_next_button.text = "Đã hiểu"
	else:
		_next_button.text = "Hoàn tất" if (on_last and bool(s.get("final", false))) else "Tiếp tục"
	_hint_label.text = "Bấm vào ô được tô sáng để tiếp tục." if _lock == Lock.HOLE else ""
	_hint_label.visible = _hint_label.text != ""
	_place_dialog(s)


func _place_dialog(s: Dictionary) -> void:
	var vp := get_viewport().get_visible_rect().size
	_dialog.custom_minimum_size.x = minf(1000.0, vp.x - 80.0)
	var d := _dialog.size
	if _manual_pos:
		_dialog.position = Vector2(
			clampf(_dialog.position.x, 0.0, maxf(0.0, vp.x - d.x)),
			clampf(_dialog.position.y, 0.0, maxf(0.0, vp.y - d.y)))
		return
	var top := false
	match _lock:
		Lock.FREE:
			top = true
		Lock.HOLE:
			var t := _resolve_target(str(s["target"]))
			if t != null:
				top = t.get_global_rect().get_center().y > vp.y * 0.55
	if s.has("dialog"):
		top = str(s["dialog"]) == "top"
	_dialog.position = Vector2((vp.x - d.x) / 2.0, 24.0 if top else vp.y - d.y - 28.0)


func _update_blockers(s: Dictionary) -> void:
	var vp := get_viewport().get_visible_rect().size
	_hole_frame.visible = false
	match _lock:
		Lock.FREE:
			_set_blockers([])
		Lock.FULL:
			_set_blockers([Rect2(Vector2.ZERO, vp)])
		Lock.HOLE:
			var t := _resolve_target(str(s["target"]))
			if t == null:
				_set_blockers([])
				return
			var r := t.get_global_rect().grow(HOLE_PAD).intersection(Rect2(Vector2.ZERO, vp))
			_set_blockers([
				Rect2(0, 0, vp.x, r.position.y),
				Rect2(0, r.end.y, vp.x, vp.y - r.end.y),
				Rect2(0, r.position.y, r.position.x, r.size.y),
				Rect2(r.end.x, r.position.y, vp.x - r.end.x, r.size.y),
			])
			_hole_frame.position = r.position
			_hole_frame.size = r.size
			_hole_frame.modulate.a = 0.65 + 0.35 * sin(_time * 4.0)
			_hole_frame.visible = true


func _set_blockers(rects: Array) -> void:
	for i in _blockers.size():
		var b := _blockers[i]
		if i < rects.size() and rects[i].size.x > 0.0 and rects[i].size.y > 0.0:
			b.position = rects[i].position
			b.size = rects[i].size
			b.visible = true
		else:
			b.visible = false


# ---------- Dựng giao diện ----------

func _build_ui() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 40                  # trên mọi màn (Tông Môn 8, StartMenu 25, CreateSectScreen 26)
	add_child(_layer)

	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.visible = false
	_layer.add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	for i in 4:
		var r := ColorRect.new()
		r.color = DIM
		r.mouse_filter = Control.MOUSE_FILTER_STOP      # chặn bấm xuyên
		r.visible = false
		_root.add_child(r)
		_blockers.append(r)

	_hole_frame = Panel.new()
	_hole_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	sb.border_color = GOLD
	sb.set_border_width_all(4)
	sb.set_corner_radius_all(8)
	_hole_frame.add_theme_stylebox_override("panel", sb)
	_hole_frame.visible = false
	_root.add_child(_hole_frame)

	_build_dialog()


func _build_dialog() -> void:
	_dialog = PanelContainer.new()
	_dialog.add_theme_stylebox_override("panel", UiStyle.panel())
	_dialog.gui_input.connect(_on_dialog_gui_input)    # kéo hộp thoại nếu che mất thứ cần xem
	_root.add_child(_dialog)

	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 20)
	_dialog.add_child(margin)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	margin.add_child(row)

	# Chân dung (chờ asset: thay bằng TextureRect)
	var portrait := PanelContainer.new()
	portrait.custom_minimum_size = Vector2(96, 96)
	portrait.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	portrait.add_theme_stylebox_override("panel", UiStyle.flat(Color("#2F8F7B"), UiStyle.INK, 3, 8))
	var initial := Label.new()
	initial.text = "Vân"
	initial.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	initial.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	initial.add_theme_font_size_override("font_size", 30)
	initial.add_theme_color_override("font_color", Color.WHITE)
	initial.add_theme_color_override("font_outline_color", UiStyle.INK)
	initial.add_theme_constant_override("outline_size", 6)
	portrait.add_child(initial)
	row.add_child(portrait)

	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 8)
	row.add_child(col)

	var name_label := Label.new()
	name_label.text = ELDER_NAME
	name_label.add_theme_font_size_override("font_size", 24)
	name_label.add_theme_color_override("font_color", UiStyle.INK)
	col.add_child(name_label)

	_text_label = Label.new()
	_text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text_label.custom_minimum_size = Vector2(700, 0)
	_text_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text_label.add_theme_font_size_override("font_size", 22)
	_text_label.add_theme_color_override("font_color", UiStyle.INK)
	col.add_child(_text_label)

	_hint_label = Label.new()
	_hint_label.add_theme_font_size_override("font_size", 16)
	_hint_label.add_theme_color_override("font_color", UiStyle.MIST)
	col.add_child(_hint_label)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	col.add_child(buttons)

	_skip_button = Button.new()
	_skip_button.text = "Bỏ qua hướng dẫn"
	_skip_button.custom_minimum_size = Vector2(220, 44)
	_skip_button.focus_mode = Control.FOCUS_NONE
	_skip_button.add_theme_font_size_override("font_size", 16)
	UiStyle.apply_button(_skip_button)
	_skip_button.pressed.connect(_on_skip_pressed)
	buttons.add_child(_skip_button)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(spacer)

	_next_button = Button.new()
	_next_button.text = "Tiếp tục"
	_next_button.custom_minimum_size = Vector2(180, 48)
	_next_button.focus_mode = Control.FOCUS_NONE
	_next_button.add_theme_font_size_override("font_size", 20)
	UiStyle.apply_button(_next_button)
	_next_button.pressed.connect(_on_next_pressed)
	buttons.add_child(_next_button)


# ---------- Thao tác của người chơi ----------

func _on_next_pressed() -> void:
	var s := _current()
	if s.is_empty():
		return
	var pages: Array = s.get("say", [])
	if _page < pages.size() - 1:
		_page += 1
		return
	if not s.has("wait"):
		_complete_step(s)
	elif _lock == Lock.FREE:
		_dismissed = true


func _on_skip_pressed() -> void:
	if not _skip_armed:
		_skip_armed = true
		_skip_button.text = "Bấm lần nữa để bỏ qua"
		get_tree().create_timer(3.0).timeout.connect(_disarm_skip)
	else:
		_finish()


func _disarm_skip() -> void:
	_skip_armed = false
	if _skip_button != null:
		_skip_button.text = "Bỏ qua hướng dẫn"


func _on_dialog_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_dragging = true
		_drag_offset = _dialog.position - _dialog.get_global_mouse_position()


func _input(event: InputEvent) -> void:
	if not _root.visible:
		return
	if _dragging:
		if event is InputEventMouseMotion:
			_dialog.position = _dialog.get_global_mouse_position() + _drag_offset
			_manual_pos = true
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT \
				and not event.pressed:
			_dragging = false
	# Khóa Esc khi đang khóa thao tác để người chơi không đóng cửa sổ giữa chừng
	if _lock != Lock.FREE and event is InputEventKey and event.pressed \
			and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
