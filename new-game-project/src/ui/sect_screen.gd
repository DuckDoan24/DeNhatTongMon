class_name SectScreen
extends CanvasLayer

signal level_menu_requested     # tạm thời: mở menu chọn màn để thử nghiệm Battle

const BUTTON_SIZE := Vector2(270, 64)
const INFO_SIZE := Vector2(260, 56)
const MARGIN := 20.0
const TONG_CHU_WINDOW := preload("res://src/view/ui/tong_chu_window.tscn")

var tong_chu_window: TongChuWindow
# Tâm của mỗi nút theo tỉ lệ (0..1) so với màn hình, lấy từ bản phác bố cục.
# Muốn đổi tên hoặc dời công trình thì sửa ở đây.
var buildings := [
	{"id": "tong_chu", "name": "Tông Chủ Đại Điện", "pos": Vector2(0.511, 0.158),
		"desc": "Xem thông tin chung của tông môn, vật phẩm và công pháp đang sở hữu."},
	{"id": "linh_vi", "name": "Linh Vị Đường", "pos": Vector2(0.289, 0.280),
		"desc": "Nơi tưởng niệm các đệ tử đã hy sinh."},
	{"id": "de_tu", "name": "Đệ Tử Viện", "pos": Vector2(0.734, 0.280),
		"desc": "Danh sách đệ tử và thông tin chi tiết từng người."},
	{"id": "tu_linh", "name": "Tụ Linh Trận", "pos": Vector2(0.253, 0.462),
		"desc": "Cho đệ tử vào tu luyện để tăng Tu vi."},
	{"id": "dien_vo", "name": "Diễn Võ Trường", "pos": Vector2(0.770, 0.462),
		"desc": "Cho đệ tử tập luyện công pháp để tăng độ thành thục."},
	{"id": "bach_bao", "name": "Bách Bảo Điện", "pos": Vector2(0.217, 0.645),
		"desc": "Mua đan dược, quyển thành thục và công pháp bằng Linh thạch."},
	{"id": "chieu_hien", "name": "Chiêu Hiền Đường", "pos": Vector2(0.806, 0.645),
		"desc": "Chiêu mộ đệ tử mới."},
	{"id": "bi_canh", "name": "Bí Cảnh", "pos": Vector2(0.108, 0.839),
		"desc": "Vào bí cảnh tu luyện để kiếm linh thạch. Luôn mở."},
	{"id": "dai_hoi", "name": "Đại Hội Võ Lâm", "pos": Vector2(0.920, 0.839),
		"desc": "Tham gia đại hội võ lâm. Mở mỗi 18 tháng."},
]

var window: BuildingWindow
var recruit_window: RecruitWindow
var hall_window: DiscipleHallWindow
var tu_linh_window: TrainingWindow
var dien_vo_window: TrainingWindow

var name_label: Label
var stones_label: Label
var month_label: Label


func _ready() -> void:
	layer = 8
	_build_ui()
	GameState.stats_changed.connect(_refresh_info)
	_refresh_info()
	visible = false


# Mở màn hình Tông môn (luôn đóng cửa sổ công trình đang mở nếu có)
func _hide_windows() -> void:
	window.visible = false
	recruit_window.visible = false
	hall_window.visible = false
	tu_linh_window.visible = false
	dien_vo_window.visible = false
	tong_chu_window.visible = false


# Mở màn hình Tông môn (luôn đóng mọi cửa sổ công trình đang mở)
func open_screen() -> void:
	_hide_windows()
	_refresh_info()
	visible = true


func close_screen() -> void:
	_hide_windows()
	visible = false


# ---------- Dựng giao diện ----------

func _build_ui() -> void:
	var board := ColorRect.new()
	board.color = UiStyle.PAPER
	add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# Góc trên trái: Tên, Linh thạch
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 6)
	left.position = Vector2(MARGIN, MARGIN)
	board.add_child(left)
	name_label = _info_box(left)
	stones_label = _info_box(left)

	# Góc trên phải: Tháng, Sang tháng
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 20)
	right.anchor_left = 1.0
	right.anchor_right = 1.0
	right.offset_left = -(INFO_SIZE.x + MARGIN)
	right.offset_right = -MARGIN
	right.offset_top = MARGIN
	board.add_child(right)
	month_label = _info_box(right)
	var next_month := Button.new()
	next_month.text = "Sang tháng"
	next_month.custom_minimum_size = Vector2(0, INFO_SIZE.y)
	next_month.focus_mode = Control.FOCUS_NONE
	next_month.add_theme_font_size_override("font_size", 22)
	UiStyle.apply_button(next_month)
	next_month.pressed.connect(func(): GameState.advance_month())
	right.add_child(next_month)

	# 9 nút công trình, đặt theo tỉ lệ màn hình
	for def in buildings:
		var p: Vector2 = def["pos"]
		var b := Button.new()
		b.text = def["name"]
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 22)
		UiStyle.apply_button(b)
		b.anchor_left = p.x
		b.anchor_right = p.x
		b.anchor_top = p.y
		b.anchor_bottom = p.y
		b.offset_left = -BUTTON_SIZE.x / 2.0
		b.offset_right = BUTTON_SIZE.x / 2.0
		b.offset_top = -BUTTON_SIZE.y / 2.0
		b.offset_bottom = BUTTON_SIZE.y / 2.0
		b.pressed.connect(_on_building_pressed.bind(def))
		board.add_child(b)

	# Cửa sổ công trình nằm trên cùng
	window = BuildingWindow.new()
	add_child(window)
	window.extra_pressed.connect(_on_extra_pressed)
	recruit_window = RecruitWindow.new()
	add_child(recruit_window)
	hall_window = DiscipleHallWindow.new()
	add_child(hall_window)
	tu_linh_window = TrainingWindow.new("tu_linh")
	add_child(tu_linh_window)
	dien_vo_window = TrainingWindow.new("dien_vo")
	add_child(dien_vo_window)
	tong_chu_window = TONG_CHU_WINDOW.instantiate()
	add_child(tong_chu_window)

func _info_box(parent: Control) -> Label:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = INFO_SIZE
	panel.add_theme_stylebox_override("panel", UiStyle.info_box())
	parent.add_child(panel)
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 22)
	label.add_theme_color_override("font_color", UiStyle.INK)
	panel.add_child(label)
	return label


# ---------- Cập nhật và thao tác ----------

func _refresh_info() -> void:
	name_label.text = GameState.sect_name
	stones_label.text = "Linh thạch: %d" % GameState.spirit_stones
	month_label.text = "Tháng %d" % GameState.month


func _on_building_pressed(def: Dictionary) -> void:
	match def["id"]:
		"chieu_hien":
			recruit_window.open_window()
		"de_tu":
			hall_window.open_window()
		"tu_linh":
			tu_linh_window.open_window()
		"dien_vo":
			dien_vo_window.open_window()
		"tong_chu":
			tong_chu_window.open_window()
		_:
			# Các công trình chưa làm: cửa sổ giữ chỗ. Bí Cảnh và Đại Hội có thêm
			# nút dẫn tới menu chọn màn để thử Battle.
			var extra := ""
			if def["id"] == "bi_canh" or def["id"] == "dai_hoi":
				extra = "Chọn màn chơi (thử nghiệm)"
			window.open(def["id"], def["name"], def["desc"], extra)


func _on_extra_pressed(_building_id: String) -> void:
	window.close()
	level_menu_requested.emit()
