extends Node

signal roster_changed
signal stats_changed        # Đổi tên tông môn, Linh thạch, tháng, Bậc
signal buildings_changed    # Đổi cấp công trình hoặc Bậc
signal training_changed
signal shop_changed
signal inventory_changed
signal month_advanced     
signal state_loaded
signal tournament_end(result: int) # Thông báo cho main kết quả Đại Hội

# Cảnh giới hiện tại (realm_index) -> vật phẩm đột phá cần có.
# GDD chỉ có vật phẩm cho Luyện Khí (0, 1) và Luyện Khí Hậu kỳ lên Trúc Cơ (2).
const BREAKTHROUGH_ITEMS := {0: "dot_pha_dan", 1: "dot_pha_dan", 2: "truc_co_dan"}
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
const SHOP_COUNTS := [5, 10, 15, 20, 25, 30, 35]                       # số vật phẩm theo cấp Bách Bảo Điện
const SHOP_PRICE_COEF := [1.0, 1.0, 0.9, 0.9, 0.8, 0.8, 0.7]           # hệ số giá theo cấp
const TOURNAMENT_INTERVAL := 18
const DUNGEON_COUNT := 2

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
var sect_schools: Array[String] = []        #Fix: # trường phái tông môn (tạm, chưa có màn tạo tông môn)
var owned_techniques: Array[String] = []
var inventory := {"tu_khi_dan": 3, "dot_pha_dan": 1}      # {id vật phẩm: số lượng}, tạm để thử
var training_slots := {}   # {id công trình: Array[{"disciple": DiscipleData hoặc null, "technique": String}]}
var roster: Array[DiscipleData] = []        # đệ tử còn sống
var fallen: Array[DiscipleData] = []        # đã hy sinh (cho Linh Vị Đường)
var recruit_checks: int = 0    # ứng viên ở Chiêu Hiền Đường
var _next_id := 1
var _loading := false
var shop_stock: Array = []    # mỗi phần tử: {"kind": "item" | "technique", "id": String}
var tournament: Tournament = null
var tournament_counter: int = TOURNAMENT_INTERVAL
var dungeon_cleared: Array[bool] = [false, false]   # đã thắng cấp độ i (0-based)
var dungeon_party: Array[DiscipleData] = []         # đệ tử đã đi Bí Cảnh trong tháng này
var injured_disciples: Array[DiscipleData] = []

# ---------- Hướng dẫn (tutorial) ----------
const TUTORIAL_BONUS := 350                     # Linh thạch tặng khi tới bước mua công pháp
const TUTORIAL_DISCIPLE_NAMES := ["Lăng Phong", "Hàn Nguyệt"]    # 2 đệ tử trung thành
# active: đang làm hướng dẫn; step: id bước hiện tại ("" = chưa bắt đầu);
# recruit_id: đệ tử chiêu mộ trong hướng dẫn; tech_id: công pháp ép xuất hiện ở Bách Bảo Điện.
var tutorial := {}

func _ready() -> void:
	new_game()


func _default_tutorial() -> Dictionary:
	return {
		"active": false, "step": "", "recruit_id": 0, "tech_id": "",
		"force_candidate": false, "bonus_given": false,
	}


# with_tutorial = true: tạo 2 đệ tử trung thành và bật hướng dẫn.
# with_tutorial = false: danh sách đệ tử ban đầu rỗng.
func new_game(p_sect_name: String = "Huyền Thanh Môn", p_schools: Array = [],
		with_tutorial: bool = false) -> void:
	_loading = true
	sect_name = p_sect_name
	spirit_stones = 400
	month = 1
	sect_rank = 5
	building_levels = {
		"chieu_hien": 1, "bach_bao": 1, "tu_linh": 1, "dien_vo": 1, "de_tu": 1,
	}
	sect_schools.clear()
	if p_schools.is_empty():
		sect_schools.append("sword")
	else:
		for s in p_schools:
			sect_schools.append(str(s))
	owned_techniques.clear()
	inventory = {}
	roster.clear()
	fallen.clear()
	recruit_checks = 0
	_next_id = 1
	shop_stock.clear()
	tournament = null
	tournament_counter = TOURNAMENT_INTERVAL
	dungeon_cleared.clear()
	for i in DUNGEON_COUNT:
		dungeon_cleared.append(false)
	dungeon_party.clear()
	injured_disciples.clear()
	training_slots = {}
	_init_training()
	tutorial = _default_tutorial()
	_loading = false

	if with_tutorial:
		tutorial["active"] = true
		for i in TUTORIAL_DISCIPLE_NAMES.size():
			var sch := Db.school(sect_schools[i % sect_schools.size()])
			add_disciple(DiscipleData.create(TUTORIAL_DISCIPLE_NAMES[i], sch, "Phàm phẩm"))
	refresh_recruit_checks()
	refresh_shop()
	_emit_all()


# Khởi đầu cũ để thử nghiệm nhanh (3 đệ tử, mở sẵn công pháp, có vật phẩm). Chỉ dùng khi debug.
func new_game_debug() -> void:
	new_game("test_skill", ["Kiếm thuật"], false)
	owned_techniques.append_array(["sword_01", "fire_01"])
	inventory = {"tu_khi_dan": 3, "dot_pha_dan": 1}
	add_disciple(DiscipleData.create("Lăng Phong", Db.school("sword"), "Phàm phẩm", 3))
	roster[0].skills = ["sword_01_01", "sword_01_02", "sword_01_03", "sword_01_04", "sword_01_05"]
	add_disciple(DiscipleData.create("Hàn Nguyệt", Db.school("fire"), "Phàm phẩm", 3))
	roster[1].skills = ["fire_01_01", "fire_01_02", "fire_01_03", "fire_01_04", "fire_01_05"]
	_emit_all()


func _emit_all() -> void:
	stats_changed.emit()
	buildings_changed.emit()
	roster_changed.emit()
	training_changed.emit()
	shop_changed.emit()
	inventory_changed.emit()
	state_loaded.emit()


# ---------- Thời gian ----------

func advance_month() -> void:
	apply_training()
	refresh_shop()
	for d in dungeon_party:
		d.busy_in = ""
	dungeon_party.clear()
	for d in injured_disciples:
		d.injury = false
	injured_disciples.clear()
	for d in roster:                              
		d.pill_uses = 0
		d.scroll_uses = 0
	tournament_counter -= 1
	month += 1
	if (month - 1) % REFRESH_INTERVAL == 0:       
		refresh_recruit_checks()
	month_advanced.emit()


func months_until_refresh() -> int:
	return REFRESH_INTERVAL - ((month - 1) % REFRESH_INTERVAL)


# ---------- Đệ tử ----------
func add_disciple(d: DiscipleData) -> void:
	d.id = _next_id
	_next_id += 1
	roster.append(d)
	roster_changed.emit()


func mark_dead(d: DiscipleData, place: String = "") -> void:
	release_disciple(d)
	d.death_month = month
	d.death_place = place
	d.alive = false
	roster.erase(d)
	fallen.append(d)
	roster_changed.emit()


# Bỏ đệ tử khỏi mọi ô (khi đệ tử hy sinh)
func release_disciple(d: DiscipleData) -> void:
	for bid in training_slots:
		for slot in training_slots[bid]:
			if slot["disciple"] == d:
				slot["disciple"] = null
				slot["technique"] = ""
	if d in dungeon_party:
		dungeon_party.erase(d)
	d.busy_in = ""
	training_changed.emit()


# Đệ tử có thể ra trận: còn sống và không bị Ngoại thương
func get_available() -> Array:
	var out: Array = []
	for d in roster:
		if d.alive and not d.injury:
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
	if tutorial.get("force_candidate", false):       # hướng dẫn: ứng viên đầu tiên được kịch bản hóa
		tutorial["force_candidate"] = false
		var sch := Db.school(sect_schools[0])
		return DiscipleData.create(DiscipleData._random_name(_all_names()), sch, "Phàm phẩm", 0)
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


# ---------- Tụ Linh Trận và Diễn Võ Trường ----------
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


# Công pháp đang sở hữu và hợp hệ phái của đệ tử
func techniques_for(d: DiscipleData) -> Array:
	var out: Array = []
	for tid in owned_techniques:
		if Db.technique(tid).school == d.school:
			out.append(tid)
	return out


func get_mastery(d: DiscipleData, tech_id: String) -> int:
	return d.masteries.get(tech_id, 0)


# Điểm nhận được khi sang tháng (xem trước)
func preview_tu_vi(d: DiscipleData) -> int:
	return roundi(TU_VI_POINTS[get_level("tu_linh") - 1] * TRAIN_SPEED[d.quality])


func preview_mastery(d: DiscipleData) -> int:
	var bonus := SCHOOL_BONUS if sect_schools.has(d.school.id) else 1.0
	return roundi(MASTERY_POINTS[get_level("dien_vo") - 1] * TRAIN_SPEED[d.quality] * bonus)


# Trả về chuỗi rỗng nếu thành công, ngược lại là lý do thất bại
func assign_disciple(building_id: String, idx: int, d: DiscipleData) -> String:
	if idx < 0 or idx >= slot_capacity(building_id):
		return "Ô này chưa mở khóa."
	var slot: Dictionary = training_slots[building_id][idx]
	if slot["disciple"] == d:
		return ""
	if d.busy_in != "":
		return "Đệ tử đang tham gia hoạt động khác trong tháng này."
	if d.injury:
		return "Đệ tử bị Ngoại thương, không thể tham gia hoạt động."
	slot["disciple"] = d
	slot["technique"] = ""
	d.busy_in = building_id
	training_changed.emit()
	return ""


func clear_slot(building_id: String, idx: int) -> void:
	var slot: Dictionary = training_slots[building_id][idx] 
	if slot["disciple"] != null:
		slot["disciple"].busy_in = ""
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


# Áp dụng kết quả luyện tập khi sang tháng
func apply_training() -> void:
	for slot in training_slots["tu_linh"]:
		var d: DiscipleData = slot["disciple"]
		if d == null:
			continue
		d.train_realm(preview_tu_vi(d))
	for slot in training_slots["dien_vo"]:
		var d: DiscipleData = slot["disciple"]
		var tech: String = slot["technique"]
		if d == null or tech == "":
			continue
		d.train_technique(tech, preview_mastery(d))
	training_changed.emit()
	roster_changed.emit()

# ---------- Hướng dẫn: hàm hỗ trợ ----------
func tutorial_active() -> bool:
	return bool(tutorial.get("active", false))


func tutorial_recruit() -> DiscipleData:
	var rid := int(tutorial.get("recruit_id", 0))
	for d in roster:
		if d.id == rid:
			return d
	return null


# Công pháp đầu tiên hợp hệ phái của đệ tử được chiêu mộ trong hướng dẫn
func tutorial_pick_tech() -> String:
	var d := tutorial_recruit()
	if d == null:
		return ""
	for tid in Db.techniques.keys():
		if Db.technique(tid).school == d.school:
			return str(tid)
	return ""


# Bảo đảm Bách Bảo Điện có công pháp của hướng dẫn (kho ngẫu nhiên và làm mới mỗi tháng)
func tutorial_force_shop() -> void:
	var tid: String = str(tutorial.get("tech_id", ""))
	if tid == "" or owned_techniques.has(tid) or _stock_has_technique_id(tid):
		return
	while shop_stock.size() >= shop_limit():
		shop_stock.pop_back()
	shop_stock.push_front({"kind": "technique", "id": tid})
	shop_changed.emit()


# Trận Bí Cảnh trong hướng dẫn bị bỏ dở hoặc thua: trả đội về trạng thái rảnh để thử lại
func tutorial_reset_dungeon() -> void:
	for d in dungeon_party:
		d.busy_in = ""
	dungeon_party.clear()
	training_changed.emit()


# ---------- Bách Bảo Điện ----------
func shop_limit() -> int:
	return SHOP_COUNTS[get_level("bach_bao") - 1]


func shop_price_coef() -> float:
	return SHOP_PRICE_COEF[get_level("bach_bao") - 1]


# Giá sau hệ số giá của cấp công trình
func shop_price(entry: Dictionary) -> int:
	var base: int = 0
	var kind: String = entry["kind"]
	var id: String = entry["id"]
	if kind == "technique":
		base = Db.technique(id).base_price
	elif kind == "item":
		base = Db.item(id).price
	return roundi(base * shop_price_coef())


# Làm mới toàn bộ hàng hóa (mỗi khi sang tháng)
func refresh_shop() -> void:
	shop_stock.clear()
	_fill_shop()
	shop_changed.emit()


func _fill_shop() -> void:
	while shop_stock.size() < shop_limit():
		shop_stock.append(_random_shop_entry())


func _random_shop_entry() -> Dictionary:
	var pool: Array = []
	if owned_techniques.is_empty() and not _stock_has_technique():
		return {"kind": "technique", "id": Db.techniques.keys()[0]}
	for id in Db.items.keys():
		pool.append({"kind": "item", "id": id})
	for tid in Db.techniques.keys():
		if not owned_techniques.has(tid) and not _stock_has_technique_id(tid):
			pool.append({"kind": "technique", "id": tid})
	return pool[randi() % pool.size()].duplicate()


func _stock_has_technique_id(tid: String) -> bool:
	for e in shop_stock:
		if e["kind"] == "technique" and e["id"] == tid:
			return true
	return false


func _stock_has_technique() -> bool:
	for e in shop_stock:
		if e["kind"] == "technique":
			return true
	return false


# Trả về chuỗi rỗng nếu mua được, ngược lại là lý do thất bại
func buy_shop_entry(index: int) -> String:
	if index < 0 or index >= shop_stock.size():
		return "Vật phẩm không còn trong cửa hàng."
	var entry: Dictionary = shop_stock[index]
	var price := shop_price(entry)
	if spirit_stones < price:
		return "Không đủ Linh thạch."
	if entry["kind"] == "technique":
		if owned_techniques.has(entry["id"]):
			return "Đã sở hữu công pháp này."
		owned_techniques.append(entry["id"])
	else:
		inventory[entry["id"]] = int(inventory.get(entry["id"], 0)) + 1
	spirit_stones -= price
	shop_stock.remove_at(index)
	shop_changed.emit()
	return ""


# ---------- Dùng vật phẩm ----------
func item_count(item_id: String) -> int:
	return int(inventory.get(item_id, 0))


func consume_item(item_id: String) -> void:
	var n := item_count(item_id) - 1
	if n <= 0:
		inventory.erase(item_id)
	else:
		inventory[item_id] = n
	inventory_changed.emit()
	roster_changed.emit()


# ---------- Đại Hội Võ Lâm ----------
func start_tournament_if_needed() -> void:
	if tournament_counter == 0 and tournament == null:
		tournament = Tournament.new(sect_name)


func report_tournament_match(player_won: bool) -> void:
	if tournament == null:
		return
	tournament.report_player_result(player_won)
	if tournament.finished:
		var result: int = tournament.get_tournament_result()
		_process_end_tournament(result)
		tournament_end.emit(result)
	stats_changed.emit()


func _process_end_tournament(result: int) -> void:
	if result == 0: # Thua vòng đầu
		sect_rank = mini(5, sect_rank + 1)
	else: 
		match result:
			1:
				spirit_stones += roundi(100 * (1.5 ** (sect_rank - 1)))
			2:
				spirit_stones += roundi(300 * (1.5 ** (sect_rank - 1)))
			3:
				spirit_stones += roundi(900 * (1.5 ** (sect_rank - 1)))
				sect_rank -= 1
	var fallens: Array[DiscipleData] = injured_disciples.duplicate()
	tournament = null
	advance_month()
	tournament_counter = TOURNAMENT_INTERVAL
	process_tournament_fall(fallens)


# ---------- Bí Cảnh ----------
# Cấp độ i (0-based) đã mở khóa: cấp 1 luôn mở, các cấp sau cần thắng cấp trước
func dungeon_unlocked(i: int) -> bool:
	return i == 0 or dungeon_cleared[i - 1]


# level là cấp độ 1-based
func dungeon_base_reward(level: int) -> int:
	return roundi(50 * pow(1.5, level - 1))


func dungeon_reward_first(level: int) -> int:
	return dungeon_base_reward(level) * 2


func dungeon_reward_replay(level: int) -> int:
	return dungeon_base_reward(level)


func dungeon_reward_auto(level: int) -> int:
	return roundi(dungeon_base_reward(level) * 0.8)


# Đệ tử rảnh: có thể ra trận, chưa làm hoạt động nào trong tháng
func get_free_disciples() -> Array:
	var out: Array = []
	for d in get_available():
		if d.busy_in == "":
			out.append(d)
	return out


# Đánh dấu đội đã đi Bí Cảnh, bận cho tới khi sang tháng
func mark_dungeon_party(party: Array) -> void:
	for d in party:
		if not dungeon_party.has(d):
			dungeon_party.append(d)
			d.busy_in = "bi_canh"
	training_changed.emit()


# Gọi khi người chơi thắng một trận Bí Cảnh bằng tay
func report_dungeon_victory(index: int) -> Dictionary:
	var level := index + 1
	var first := not dungeon_cleared[index]
	var reward := dungeon_reward_first(level) if first else dungeon_reward_replay(level)
	dungeon_cleared[index] = true
	spirit_stones += reward
	return {"first": first, "reward": reward,
		"unlocked_next": first and index + 1 < DUNGEON_COUNT}


# Đánh tự động ở cấp độ đã vượt qua.
func resolve_auto_dungeon(index: int) -> Dictionary:
	var reward := dungeon_reward_auto(index + 1)
	spirit_stones += reward
	return {"reward": reward}


# ---------- Linh Vị Đường ----------
func on_disciple_fall(d: DiscipleData, mode: String):
	if tutorial_active() and mode == "bi_canh":
		return
	if mode == "bi_canh":
		mark_dead(d)
	elif mode == "dai_hoi":
		d.injury = true
		injured_disciples.append(d)



func process_tournament_fall(fallens: Array[DiscipleData]) -> void:
	for d in fallens:
		match randi() % 4:
				0:
					mark_dead(d)
				1:
					d.cultivation_points -= roundi((d.cultivation_points - DiscipleData.REALM_THRESHOLDS[d.realm_index]) * 0.15)
				2:
					d.injury = true
					injured_disciples.append(d)
				3:
					return


# ---------- Lưu / tải ----------
# Quy ước: chỉ lưu dữ liệu gốc. Đệ tử được lưu một lần trong "roster" hoặc "fallen";
# ô luyện tập, đội Bí Cảnh và danh sách bị thương chỉ lưu id đệ tử, tải xong nối lại.

func _id_of(d: DiscipleData) -> int:
	return d.id if d != null else -1


func _ids_of(arr: Array) -> Array:
	return arr.map(func(x): return _id_of(x))


func to_dict() -> Dictionary:
	var slots := {}
	for bid in training_slots:
		var arr: Array = []
		for slot in training_slots[bid]:
			arr.append({
				"disciple": _id_of(slot["disciple"]),
				"technique": slot["technique"],
			})
		slots[bid] = arr
	return {
		"sect_name": sect_name,
		"spirit_stones": spirit_stones,
		"month": month,
		"sect_rank": sect_rank,
		"building_levels": building_levels.duplicate(),
		"sect_schools": sect_schools.duplicate(),
		"owned_techniques": owned_techniques.duplicate(),
		"inventory": inventory.duplicate(),
		"roster": roster.map(func(x): return x.to_dict()),
		"fallen": fallen.map(func(x): return x.to_dict()),
		"training_slots": slots,
		"recruit_checks": recruit_checks,
		"next_id": _next_id,
		"shop_stock": shop_stock.duplicate(true),
		"tournament": tournament.to_dict() if tournament != null else null,
		"tournament_counter": tournament_counter,
		"dungeon_cleared": dungeon_cleared.duplicate(),
		"dungeon_party": _ids_of(dungeon_party),
		"injured": _ids_of(injured_disciples),
		"tutorial": tutorial.duplicate(),
	}


# Trả về false (và không đổi trạng thái hiện tại) nếu bản lưu thiếu hoặc hỏng.
func load_from_dict(d: Dictionary) -> bool:
	for key in ["sect_name", "spirit_stones", "month", "sect_rank", "roster", "next_id"]:
		if not d.has(key):
			push_error("Bản lưu thiếu trường '%s'." % key)
			return false

	# 1) Dựng vào biến tạm, chưa đụng tới trạng thái thật
	var t_roster: Array[DiscipleData] = []
	var by_id := {}
	for raw in d["roster"]:
		var x := DiscipleData.from_dict(raw)
		if x == null:
			return false
		t_roster.append(x)
		by_id[x.id] = x
	var t_fallen: Array[DiscipleData] = []
	for raw in d.get("fallen", []):
		var x := DiscipleData.from_dict(raw)
		if x == null:
			return false
		t_fallen.append(x)

	var t_levels := {}
	for k in d.get("building_levels", {}):
		t_levels[str(k)] = int(d["building_levels"][k])
	for bid in building_levels:                      # đủ khóa kể cả bản lưu cũ
		if not t_levels.has(bid):
			t_levels[bid] = 1

	var t_schools: Array[String] = []
	for s in d.get("sect_schools", []):
		t_schools.append(str(s))
	var t_techs: Array[String] = []
	for s in d.get("owned_techniques", []):
		t_techs.append(str(s))
	var t_inv := {}
	for k in d.get("inventory", {}):
		t_inv[str(k)] = int(d["inventory"][k])

	var t_slots := {}
	var saved_slots: Dictionary = d.get("training_slots", {})
	for bid in ["tu_linh", "dien_vo"]:
		var arr: Array = []
		var saved: Array = saved_slots.get(bid, [])
		for i in MAX_SLOTS:
			var slot := {"disciple": null, "technique": ""}
			if i < saved.size():
				var holder = by_id.get(int(saved[i].get("disciple", -1)), null)
				if holder != null:
					slot["disciple"] = holder
					slot["technique"] = str(saved[i].get("technique", ""))
			arr.append(slot)
		t_slots[bid] = arr

	var t_cleared: Array[bool] = []
	var saved_cleared: Array = d.get("dungeon_cleared", [])
	for i in DUNGEON_COUNT:
		t_cleared.append(bool(saved_cleared[i]) if i < saved_cleared.size() else false)

	var t_tour: Tournament = null
	var raw_tour = d.get("tournament", null)
	if raw_tour is Dictionary:
		t_tour = Tournament.from_dict(raw_tour)

	var t_tutorial := _default_tutorial()          # bản lưu cũ không có khóa này: coi như đã xong
	var raw_tut = d.get("tutorial", null)
	if raw_tut is Dictionary:
		t_tutorial["active"] = bool(raw_tut.get("active", false))
		t_tutorial["step"] = str(raw_tut.get("step", ""))
		t_tutorial["recruit_id"] = int(raw_tut.get("recruit_id", 0))
		t_tutorial["tech_id"] = str(raw_tut.get("tech_id", ""))
		t_tutorial["force_candidate"] = bool(raw_tut.get("force_candidate", false))
		t_tutorial["bonus_given"] = bool(raw_tut.get("bonus_given", false))

	# 2) Gán một lần, setter không phát tín hiệu trong lúc này
	_loading = true
	sect_name = str(d["sect_name"])
	spirit_stones = int(d["spirit_stones"])
	month = int(d["month"])
	sect_rank = int(d["sect_rank"])
	building_levels = t_levels
	sect_schools = t_schools
	owned_techniques = t_techs
	inventory = t_inv
	roster = t_roster
	fallen = t_fallen
	training_slots = t_slots
	recruit_checks = int(d.get("recruit_checks", 0))
	_next_id = int(d["next_id"])
	shop_stock = d.get("shop_stock", []).duplicate(true)
	tournament = t_tour
	tournament_counter = int(d.get("tournament_counter", TOURNAMENT_INTERVAL))
	dungeon_cleared = t_cleared
	dungeon_party = _resolve(d.get("dungeon_party", []), by_id)
	injured_disciples = _resolve(d.get("injured", []), by_id)
	tutorial = t_tutorial
	_loading = false

	# 3) Phát lại tín hiệu
	_emit_all()
	return true


func _resolve(ids: Array, by_id: Dictionary) -> Array[DiscipleData]:
	var out: Array[DiscipleData] = []
	for id in ids:
		var x = by_id.get(int(id), null)
		if x != null:
			out.append(x)
	return out
