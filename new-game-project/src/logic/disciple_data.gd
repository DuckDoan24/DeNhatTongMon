class_name DiscipleData
extends Resource

const SCHOOLS := ["Kiếm thuật", "Hỏa tu"]
const QUALITIES := ["Hạ phẩm", "Phàm phẩm", "Trung phẩm", "Thượng phẩm", "Cực phẩm"]
const QUALITY_MULT := {
	"Hạ phẩm": 0.85, "Phàm phẩm": 1.0, "Trung phẩm": 1.15,
	"Thượng phẩm": 1.3, "Cực phẩm": 1.5,
}
const QUALITY_WEIGHTS := [25, 50, 20, 4, 1]          # tỉ lệ xuất hiện (%), theo GDD

const REALM_NAMES := [
	"Luyện Khí Sơ kỳ", "Luyện Khí Trung kỳ", "Luyện Khí Hậu kỳ",
	"Trúc Cơ Sơ kỳ", "Trúc Cơ Trung kỳ", "Trúc Cơ Hậu kỳ",
	"Kim Đan Sơ kỳ", "Kim Đan Trung kỳ", "Kim Đan Hậu kỳ",
	"Nguyên Anh Sơ kỳ", "Nguyên Anh Trung kỳ", "Nguyên Anh Hậu kỳ",
	"Hóa Thần Sơ kỳ", "Hóa Thần Trung kỳ", "Hóa Thần Hậu kỳ",
]
const REALM_THRESHOLDS := [0, 300, 690, 1230, 1680, 2265]   # tu vi cần tích lũy, theo GDD

# Tỉ lệ đại cảnh giới của ứng viên theo Bậc (GDD): Luyện Khí, Trúc Cơ, Kim Đan, Nguyên Anh, Hóa Thần
const RANK_REALM_WEIGHTS := {
	5: [100, 0, 0, 0, 0],
	4: [85, 15, 0, 0, 0],
	3: [50, 40, 10, 0, 0],
	2: [30, 50, 20, 5, 0],
	1: [10, 35, 40, 10, 5],
}
const SUPPORTED_MAJORS := 2          # MVP chỉ có Luyện Khí và Trúc Cơ

const SURNAMES := ["Lăng", "Hàn", "Mộ", "Tiêu", "Lạc", "Thanh", "Diệp", "Bạch", "Lục", "Triệu", "Vân", "Phong"]
const GIVEN_NAMES := ["Phong", "Nguyệt", "Tuyết", "Dật", "Hà", "Vân", "Sơn", "Hải", "Lam", "Khải", "Linh", "An", "Dao", "Thần"]

@export var display_name := "Đệ tử"
@export_enum("Kiếm thuật", "Hỏa tu") var school: String = "Kiếm thuật"
@export_enum("Hạ phẩm", "Phàm phẩm", "Trung phẩm", "Thượng phẩm", "Cực phẩm") \
	var quality: String = "Phàm phẩm"
@export var max_health := 100
@export var strength := 25
@export var max_energy := 50
@export var move_range := 5
@export var attack_range := 1
@export var color := Color("#3E6D8E")
@export var avatar: Texture2D
#Fix:
# --- Trạng thái lâu dài (sống qua nhiều trận, sau này đưa vào file lưu) ---
var id := 0
var alive := true
var realm_index := 0          # 0..5 (Luyện Khí Sơ kỳ ... Trúc Cơ Hậu kỳ)
var cultivation_points := 0   # Tu vi
var skills: Array[String] = [] # Chứa Id kỹ năng đã mở khóa
var pending_skills: Array[String] = [] # Chứa Id kỹ năng đã đạt điểm thành thục nhưng chưa đạt tu vi
var masteries: Dictionary[String, int] = {} # Id công pháp: Điểm thành thục
var injury := ""              #Fix: có thể chuyển thành bool ? # "", "Ngoại thương", "Tổn thương đan điền"


# ---------- Tạo đệ tử ----------

static func create(p_name: String, p_school: String, p_quality: String,
		p_realm: int = 0) -> DiscipleData:
	var d := DiscipleData.new()
	d.display_name = p_name
	d.school = p_school
	d.quality = p_quality
	d.realm_index = p_realm
	d.cultivation_points = REALM_THRESHOLDS[p_realm]
	d.recompute_stats()
	return d


# Đệ tử ngẫu nhiên cho Chiêu Hiền Đường, theo Bậc tông môn
static func random(rank: int, taken_names: Array = []) -> DiscipleData:
	var p_name := _random_name(taken_names)
	var p_school: String = SCHOOLS[randi() % SCHOOLS.size()]
	var p_quality: String = QUALITIES[_pick_index(QUALITY_WEIGHTS)]
	return create(p_name, p_school, p_quality, _random_realm(rank))


static func _random_realm(rank: int) -> int:
	var weights: Array = RANK_REALM_WEIGHTS.get(rank, [100]).slice(0, SUPPORTED_MAJORS)
	var major := _pick_index(weights)
	return major * 3


static func _random_name(taken: Array) -> String:
	for i in 30:
		var n: String = "%s %s" % [SURNAMES.pick_random(), GIVEN_NAMES.pick_random()]
		if not taken.has(n):
			return n
	return "%s %s %d" % [SURNAMES.pick_random(), GIVEN_NAMES.pick_random(), randi() % 100]


static func _pick_index(weights: Array) -> int:
	var total := 0
	for w in weights:
		total += int(w)
	if total <= 0:
		return 0
	var r := randi() % total
	var acc := 0
	for i in weights.size():
		acc += int(weights[i])
		if r < acc:
			return i
	return weights.size() - 1


# M(tu vi) = 1,8^(đại cảnh giới đã lên) × 1,1^(tiểu cảnh giới đã lên)
static func realm_multiplier(index: int) -> float:
	return pow(1.8, floori(index / 3.0)) * pow(1.1, index % 3)


# ---------- Chỉ số ----------
# Chỉ số = Base × T(tư chất) × M(tu vi) × C(hệ phái). Base: Máu 100, Sức mạnh 25, Linh lực 50.
func recompute_stats() -> void:
	var t: float = QUALITY_MULT[quality]
	var m := realm_multiplier(realm_index)
	var hp_c := 1.0
	var atk_c := 1.0
	var en_c := 1.0
	if school == "Hỏa tu":
		hp_c = 0.8
		atk_c = 1.1
		en_c = 1.1
		move_range = 3
		attack_range = 4
		color = Color("#E0782B")     # cam, tạm thời, để khác màu kẻ địch (đỏ)
	else:
		move_range = 5
		attack_range = 1
		color = Color("#3E6D8E")     # lam thép
	max_health = roundi(100 * t * m * hp_c)
	strength = roundi(25 * t * m * atk_c)
	max_energy = roundi(50 * t * m * en_c)


func realm_text() -> String:
	return REALM_NAMES[realm_index]


# Mốc tu vi của cảnh giới kế tiếp, -1 nếu đã là cảnh giới cao nhất hiện có
func next_realm_threshold() -> int:
	if realm_index + 1 >= REALM_THRESHOLDS.size():
		return -1
	return REALM_THRESHOLDS[realm_index + 1]


# ---------- Tu luyện ----------
func train_technique(tech_id: String, point: int):
	masteries[tech_id] = masteries.get(tech_id, 0) + point
	unlock_skills(tech_id)


func unlock_skills(tech_id: String):
	var technique_data = Db.technique(tech_id)
	for skill in technique_data.unlocked_skills(masteries[tech_id], realm_index):
		if skill not in skills:
			skills.append(skill.id)


func train_realm(point: int):
	cultivation_points += point
	var nxt := next_realm_threshold()
	if nxt >= 0:       # đủ điểm thì dừng ở mốc, chờ vật phẩm đột phá
		cultivation_points = mini(cultivation_points, nxt)


func to_next_realm():
	realm_index += 1
	for tech_id in masteries.keys():
		unlock_skills(tech_id)


# Thuộc tính đặt cho Unit khi spawn (khóa trùng tên biến của Unit)
func to_unit_props() -> Dictionary:
	return {
		"display_name": display_name,
		"max_health": max_health,
		"strength": strength,
		"max_energy": max_energy,
		"move_range": move_range,
		"attack_range": attack_range,
		"color": color,
		"avatar": avatar,
		"data": self,         # Unit giữ tham chiếu tới chính đệ tử này
	}
