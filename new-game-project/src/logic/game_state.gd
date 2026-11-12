extends Node

signal roster_changed
signal stats_changed        # đổi tên tông môn, Linh thạch, tháng, Bậc
signal buildings_changed    # đổi cấp công trình hoặc Bậc

# Cấp công trình tối đa theo Bậc tông môn (GDD)
const MAX_LEVEL_BY_RANK := {5: 2, 4: 4, 3: 5, 2: 6, 1: 7}
const RECRUIT_COUNTS := [3, 5, 7, 9, 11, 13, 15]    # số ứng viên theo cấp Chiêu Hiền Đường
const CAPACITY := [6, 9, 12, 15, 18, 24, 30]         # số đệ tử tối đa theo cấp Đệ Tử Viện
const UPGRADE_BASE := {                              # chi phí nâng cấp = cơ sở × cấp hiện tại
	"chieu_hien": 100, "bach_bao": 150, "tu_linh": 200, "dien_vo": 200, "de_tu": 100,
}
const REFRESH_INTERVAL := 3                          # Chiêu Hiền Đường làm mới mỗi 3 tháng

var sect_name := "Huyền Thanh Môn":
	set(value):
		sect_name = value
		stats_changed.emit()

var spirit_stones := 400:
	set(value):
		spirit_stones = value
		stats_changed.emit()

var month := 1:
	set(value):
		month = value
		stats_changed.emit()

# Bậc tông môn: 5 là thấp nhất, 1 là cao nhất
var sect_rank := 5:
	set(value):
		sect_rank = clampi(value, 1, 5)
		stats_changed.emit()
		buildings_changed.emit()

var building_levels := {
	"chieu_hien": 1, "bach_bao": 1, "tu_linh": 1, "dien_vo": 1, "de_tu": 1,
}

var roster: Array[DiscipleData] = []        # đệ tử còn sống
var fallen: Array[DiscipleData] = []        # đã hy sinh (cho Linh Vị Đường)
var recruit_checks: int = 0    # ứng viên ở Chiêu Hiền Đường
var _next_id := 1


func _ready() -> void:
	# Tạm thời: 3 đệ tử khởi đầu (đủ một đội). Sau này lấy từ phần hướng dẫn.
	add_disciple(DiscipleData.create("Lăng Phong", "Kiếm thuật", "Phàm phẩm"))
	add_disciple(DiscipleData.create("Hàn Nguyệt", "Hỏa tu", "Phàm phẩm"))
	add_disciple(DiscipleData.create("Mộ Tuyết", "Kiếm thuật", "Trung phẩm"))
	refresh_recruit_checks()


# ---------- Thời gian ----------

func advance_month() -> void:
	month += 1
	if (month - 1) % REFRESH_INTERVAL == 0:       # tháng 4, 7, 10, ...
		refresh_recruit_checks()


func months_until_refresh() -> int:
	return REFRESH_INTERVAL - ((month - 1) % REFRESH_INTERVAL)


# ---------- Đệ tử ----------

func add_disciple(d: DiscipleData) -> void:
	d.id = _next_id
	_next_id += 1
	roster.append(d)
	roster_changed.emit()


func mark_dead(d: DiscipleData) -> void:
	d.alive = false
	roster.erase(d)
	fallen.append(d)
	roster_changed.emit()


# Đệ tử có thể ra trận: còn sống và không bị Ngoại thương
func get_available() -> Array:
	var out: Array = []
	for d in roster:
		if d.alive and d.injury != "Ngoại thương":
			out.append(d)
	return out


# ---------- Công trình ----------

func get_level(building_id: String) -> int:
	return building_levels.get(building_id, 1)


func max_building_level() -> int:
	return MAX_LEVEL_BY_RANK[sect_rank]


func upgrade_cost(building_id: String) -> int:
	return UPGRADE_BASE[building_id] * get_level(building_id)


# Chuỗi rỗng nếu nâng cấp được, ngược lại là lý do không nâng được
func upgrade_block_reason(building_id: String) -> String:
	if get_level(building_id) >= max_building_level():
		return "Đã đạt cấp tối đa của Bậc %d." % sect_rank
	if spirit_stones < upgrade_cost(building_id):
		return "Không đủ Linh thạch."
	return ""


func upgrade_building(building_id: String) -> String:
	var reason := upgrade_block_reason(building_id)
	if reason != "":
		return reason
	spirit_stones -= upgrade_cost(building_id)
	building_levels[building_id] += 1
	buildings_changed.emit()
	return ""


func disciple_capacity() -> int:
	return CAPACITY[get_level("de_tu") - 1]


# ---------- Chiêu hiền ----------
func get_candidate() -> DiscipleData:
	return DiscipleData.random(sect_rank, _all_names())


func refresh_recruit_checks() -> void:
	recruit_checks = RECRUIT_COUNTS[building_levels["chieu_hien"] - 1]


func consume_recruit_checks() -> bool:
	if recruit_checks > 0:
		recruit_checks -= 1
		return true
	else:
		return false


func _all_names() -> Array:
	var names := []
	for d in roster:
		names.append(d.display_name)
	for d in fallen:
		names.append(d.display_name)
	return names


# Chiêu mộ một ứng viên. Trả về chuỗi rỗng nếu thành công, ngược lại là lý do thất bại.
func recruit(d: DiscipleData) -> String:
	if roster.size() >= disciple_capacity():
		return "Đệ Tử Viện đã đầy."
	add_disciple(d)
	return ""
