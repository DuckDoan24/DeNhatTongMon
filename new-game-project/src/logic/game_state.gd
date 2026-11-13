extends Node

signal roster_changed
signal stats_changed        # đổi tên tông môn, Linh thạch, tháng, Bậc
signal buildings_changed    # đổi cấp công trình hoặc Bậc
signal training_changed

const MAX_SLOTS := 9
const SLOT_COUNTS := [1, 3, 3, 6, 6, 9, 9]                         # sức chứa theo cấp
const TU_VI_POINTS := [50, 75, 150, 225, 450, 675, 1350]           # Tụ Linh Đài
const MASTERY_POINTS := [20, 50, 80, 110, 140, 170, 200]           # Diễn Võ Trường
const SCHOOL_BONUS := 1.2                                          # +20% nếu đúng trường phái
const TRAIN_SPEED := {                                             # tốc độ tu luyện theo tư chất
	"Hạ phẩm": 0.7, "Phàm phẩm": 1.0, "Trung phẩm": 1.2,
	"Thượng phẩm": 1.5, "Cực phẩm": 2.0,
}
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
var sect_schools: Array[String] = ["Kiếm thuật"]        #Fix: # trường phái tông môn (tạm, chưa có màn tạo tông môn)
var owned_techniques: Array[String] = ["sword_01", "fire_01"]   #Fix: thành Null và thêm sau # tạm: sở hữu cả hai để thử
var mastery := {}          #Fix: Lưu quá trình học công pháp trong từng DiscipleData # {id đệ tử: {id công pháp: điểm thành thục}} 
var training_slots := {}   # {id công trình: Array[{"disciple": DiscipleData hoặc null, "technique": String}]}
var roster: Array[DiscipleData] = []        # đệ tử còn sống
var fallen: Array[DiscipleData] = []        # đã hy sinh (cho Linh Vị Đường)
var recruit_checks: int = 0    # ứng viên ở Chiêu Hiền Đường
var _next_id := 1


func _ready() -> void:
	# Tạm thời: 3 đệ tử khởi đầu (đủ một đội). Sau này lấy từ phần hướng dẫn.
	_init_training()
	add_disciple(DiscipleData.create("Lăng Phong", "Kiếm thuật", "Phàm phẩm"))
	add_disciple(DiscipleData.create("Hàn Nguyệt", "Hỏa tu", "Phàm phẩm"))
	add_disciple(DiscipleData.create("Mộ Tuyết", "Kiếm thuật", "Trung phẩm"))
	refresh_recruit_checks()


# ---------- Thời gian ----------

func advance_month() -> void:
	apply_training()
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
	release_disciple(d)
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


# ---------- Tụ Linh Đài và Diễn Võ Trường ----------
func _init_training() -> void:
	for bid in ["tu_linh", "dien_vo"]:
		var arr: Array = []
		for i in MAX_SLOTS:
			arr.append({"disciple": null, "technique": ""})
		training_slots[bid] = arr


func get_slots(building_id: String) -> Array:
	return training_slots[building_id]


func slot_capacity(building_id: String) -> int:
	return SLOT_COUNTS[get_level(building_id) - 1]


# Công trình mà đệ tử đang được phân công trong tháng này, "" nếu đang rảnh
func assignment_of(d: DiscipleData) -> String:
	for bid in training_slots:
		for slot in training_slots[bid]:
			if slot["disciple"] == d:
				return bid
	return ""


# Công pháp đang sở hữu và hợp hệ phái của đệ tử
func techniques_for(d: DiscipleData) -> Array:
	var out: Array = []
	for tid in owned_techniques:
		if Db.technique(tid).school == d.school:
			out.append(tid)
	return out


func get_mastery(d: DiscipleData, tech_id: String) -> int:
	return int(mastery.get(d.id, {}).get(tech_id, 0))


# Điểm nhận được khi sang tháng (xem trước)
func preview_tu_vi(d: DiscipleData) -> int:
	return roundi(TU_VI_POINTS[get_level("tu_linh") - 1] * TRAIN_SPEED[d.quality])


func preview_mastery(d: DiscipleData) -> int:
	var bonus := SCHOOL_BONUS if sect_schools.has(d.school) else 1.0
	return roundi(MASTERY_POINTS[get_level("dien_vo") - 1] * TRAIN_SPEED[d.quality] * bonus)


# Trả về chuỗi rỗng nếu thành công, ngược lại là lý do thất bại
func assign_disciple(building_id: String, idx: int, d: DiscipleData) -> String:
	if idx < 0 or idx >= slot_capacity(building_id):
		return "Ô này chưa mở khóa."
	var slot: Dictionary = training_slots[building_id][idx]
	if slot["disciple"] == d:
		return ""
	if assignment_of(d) != "":
		return "Đệ tử đang tham gia hoạt động khác trong tháng này."
	if d.injury == "Ngoại thương":
		return "Đệ tử bị Ngoại thương, không thể tham gia hoạt động."
	slot["disciple"] = d
	slot["technique"] = ""
	training_changed.emit()
	return ""


func clear_slot(building_id: String, idx: int) -> void:
	var slot: Dictionary = training_slots[building_id][idx]
	slot["disciple"] = null
	slot["technique"] = ""
	training_changed.emit()


func set_slot_technique(building_id: String, idx: int, tech_id: String) -> String:
	var slot: Dictionary = training_slots[building_id][idx]
	var d: DiscipleData = slot["disciple"]
	if d == null:
		return "Hãy chọn đệ tử trước."
	if tech_id != "" and not techniques_for(d).has(tech_id):
		return "Đệ tử không thể tập công pháp này."
	slot["technique"] = tech_id
	training_changed.emit()
	return ""


# Áp dụng kết quả luyện tập khi sang tháng, rồi giải phóng mọi ô
func apply_training() -> void:
	for slot in training_slots["tu_linh"]:
		var d: DiscipleData = slot["disciple"]
		if d == null:
			continue
		d.cultivation_points += preview_tu_vi(d)
		var nxt := d.next_realm_threshold()
		if nxt >= 0:       # đủ điểm thì dừng ở mốc, chờ vật phẩm đột phá
			d.cultivation_points = mini(d.cultivation_points, nxt)
	for slot in training_slots["dien_vo"]:
		var d: DiscipleData = slot["disciple"]
		var tech: String = slot["technique"]
		if d == null or tech == "":
			continue
		var m: Dictionary = mastery.get(d.id, {})
		m[tech] = int(m.get(tech, 0)) + preview_mastery(d)
		mastery[d.id] = m
	_init_training()
	training_changed.emit()
	roster_changed.emit()


# Bỏ đệ tử khỏi mọi ô (khi đệ tử hy sinh)
func release_disciple(d: DiscipleData) -> void:
	for bid in training_slots:
		for slot in training_slots[bid]:
			if slot["disciple"] == d:
				slot["disciple"] = null
				slot["technique"] = ""
	training_changed.emit()
