class_name DiscipleData
extends Resource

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
const REALM_THRESHOLDS := [0, 300, 690, 1230, 1680, 2265]   #Fix: thay bằng công thức # tu vi cần tích lũy, theo GDD
# Cảnh giới hiện tại (realm_index) -> vật phẩm đột phá cần có.
# GDD chỉ có vật phẩm cho Luyện Khí (0, 1) và Luyện Khí Hậu kỳ lên Trúc Cơ (2).
const BREAKTHROUGH_ITEMS := {0: "dot_pha_dan", 1: "dot_pha_dan", 2: "truc_co_dan"}
# Tỉ lệ đại cảnh giới của ứng viên theo Bậc: Luyện Khí, Trúc Cơ, Kim Đan, Nguyên Anh, Hóa Thần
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

const USE_PENALTY := 0.05    # mỗi lần dùng trong tháng, hiệu quả các lần dùng sau giảm 5%

@export var display_name := "Đệ tử"
var school: SchoolData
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
var busy_in: String = ""
var injury := false          
var death_month := 0         # tháng hy sinh
var death_place := ""        # nơi hy sinh (ví dụ "Bí Cảnh 1: Rừng Mê")
var pill_uses: int = 0
var scroll_uses: int = 0

# ---------- Tạo đệ tử ----------

static func create(p_name: String, p_school: SchoolData, p_quality: String,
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
	var rand_school_id: String = Db.schools.keys().pick_random()
	var p_school: SchoolData = Db.school(rand_school_id)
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
	var hp_c := school.hp_mul
	var atk_c := school.atk_mul
	var en_c := school.en_mul
	move_range = school.move_range
	attack_range = school.atk_range
	color = school.color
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
		if not skills.has(skill.id):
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


# ---------- Dùng vật phẩm ----------
func pill_efficiency() -> float:
	return 1 - (USE_PENALTY * pill_uses)


func scroll_efficiency() -> float:
	return 1 - (USE_PENALTY * scroll_uses)


# Điểm tu vi thực nhận nếu dùng ngay bây giờ (đã trừ hiệu quả và không vượt mốc đột phá)
func preview_pill_gain(item_id: String) -> int:
	var value: int = ItemData.CATALOG.get(item_id, {}).get("value", 0)
	var gain := roundi(value * pill_efficiency())
	var nxt := next_realm_threshold()
	if nxt >= 0:
		gain = mini(gain, maxi(0, nxt - cultivation_points))
	return gain


# Trả về chuỗi rỗng nếu dùng được, ngược lại là lý do thất bại
func use_pill(item_id: String) -> String:
	if ItemData.CATALOG.get(item_id, {}).get("use", "") != "tu_vi":
		return "Vật phẩm này không dùng để tăng tu vi."
	if GameState.item_count(item_id) <= 0:
		return "Không còn vật phẩm này."
	var nxt := next_realm_threshold()
	if nxt >= 0 and cultivation_points >= nxt:
		return "Đệ tử đã đủ điểm tu vi, hãy đột phá."
	var gain := preview_pill_gain(item_id)
	if gain <= 0:
		return "Hiệu quả đan dược trong tháng này đã hết."
	cultivation_points += gain
	pill_uses += 1
	GameState.consume_item(item_id)
	return ""


# Thành thục tối đa của một công pháp (mốc Viên mãn)
func mastery_cap() -> int:
	return TechniqueData.MASTERY_THRESHOLDS[TechniqueData.MASTERY_THRESHOLDS.size() - 1]


func preview_scroll_gain(item_id: String, tech_id: String) -> int:
	var value: int = ItemData.CATALOG.get(item_id, {}).get("value", 0)
	var gain := roundi(value * scroll_efficiency())
	return mini(gain, maxi(0, mastery_cap() - masteries[tech_id]))


func use_scroll(item_id: String, tech_id: String) -> String:
	if ItemData.CATALOG.get(item_id, {}).get("use", "") != "mastery":
		return "Vật phẩm này không dùng để tăng độ thành thục."
	if GameState.item_count(item_id) <= 0:
		return "Không còn vật phẩm này."
	if masteries[tech_id] >= mastery_cap():
		return "Công pháp đã đạt Viên mãn."
	var gain := preview_scroll_gain(item_id, tech_id)
	if gain <= 0:
		return "Hiệu quả quyển trục trong tháng này đã hết."
	masteries[tech_id] = int(masteries.get(tech_id, 0)) + gain
	scroll_uses += 1
	GameState.consume_item(item_id)
	return ""


# ---------- Đột phá ----------

func breakthrough_item_for() -> String:
	return BREAKTHROUGH_ITEMS.get(realm_index, "")


# Chuỗi rỗng nếu đột phá được, ngược lại là lý do
func breakthrough_block_reason() -> String:
	var nxt := next_realm_threshold()
	if nxt < 0:
		return "Đã đạt cảnh giới cao nhất hiện có."
	if cultivation_points < nxt:
		return "Chưa đủ điểm tu vi (còn thiếu %d)." % (nxt - cultivation_points)
	var item := breakthrough_item_for()
	if item == "":
		return "Chưa có vật phẩm đột phá cho cảnh giới này."
	if GameState.item_count(item) <= 0:
		return "Cần %s." % ItemData.CATALOG[item]["name"]
	return ""


# Tự tiêu thụ vật phẩm tương ứng và thăng một cảnh giới
func breakthrough() -> String:
	var reason := breakthrough_block_reason()
	if reason != "":
		return reason
	GameState.consume_item(breakthrough_item_for())
	realm_index += 1
	recompute_stats()           # Máu, Sức mạnh, Linh lực tăng theo hệ số cảnh giới
	GameState.roster_changed.emit()
	return ""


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
		"skills": skills,
		"data": self,         # Unit giữ tham chiếu tới chính đệ tử này
	}


# ---------- Lưu / tải ----------
# Chỉ lưu dữ liệu gốc. max_health, strength, max_energy, move_range, attack_range, color
# được tính lại bằng recompute_stats() sau khi tải. `avatar` chưa lưu (hiện chưa được gán).

func to_dict() -> Dictionary:
	var school_id := ""
	if school != null:
		school_id = str(Db.schools.find_key(school))
	return {
		"id": id,
		"name": display_name,
		"school": school_id,
		"quality": quality,
		"alive": alive,
		"realm_index": realm_index,
		"cultivation_points": cultivation_points,
		"skills": skills.duplicate(),
		"pending_skills": pending_skills.duplicate(),
		"masteries": masteries.duplicate(),
		"busy_in": busy_in,
		"injury": injury,
		"death_month": death_month,
		"death_place": death_place,
		"pill_uses": pill_uses,
		"scroll_uses": scroll_uses,
	}


# Trả về null nếu bản lưu hỏng (không tìm thấy hệ phái). JSON trả số dạng float nên ép int().
static func from_dict(d: Dictionary) -> DiscipleData:
	var school_id := str(d.get("school", ""))
	var sch: SchoolData = Db.school(school_id)
	if sch == null:
		push_error("Bản lưu: không tìm thấy hệ phái '%s'." % school_id)
		return null

	var x := DiscipleData.new()      # không dùng create(): create() đặt lại điểm tu vi
	x.school = sch
	x.id = int(d.get("id", 0))
	x.display_name = str(d.get("name", "Đệ tử"))
	var q := str(d.get("quality", "Phàm phẩm"))
	x.quality = q if QUALITY_MULT.has(q) else "Phàm phẩm"
	x.alive = bool(d.get("alive", true))
	x.realm_index = clampi(int(d.get("realm_index", 0)), 0, REALM_NAMES.size() - 1)
	x.cultivation_points = int(d.get("cultivation_points", 0))
	x.busy_in = str(d.get("busy_in", ""))
	x.injury = bool(d.get("injury", false))
	x.death_month = int(d.get("death_month", 0))
	x.death_place = str(d.get("death_place", ""))
	x.pill_uses = int(d.get("pill_uses", 0))
	x.scroll_uses = int(d.get("scroll_uses", 0))

	for s in d.get("skills", []):
		if not x.skills.has(str(s)):          # tự dọn bản trùng do lỗi cũ
			x.skills.append(str(s))
	for s in d.get("pending_skills", []):
		if not x.pending_skills.has(str(s)):
			x.pending_skills.append(str(s))

	var raw_m: Dictionary = d.get("masteries", {})
	for k in raw_m:
		x.masteries[str(k)] = int(raw_m[k])   # masteries là Dictionary[String, int]

	x.recompute_stats()
	return x
