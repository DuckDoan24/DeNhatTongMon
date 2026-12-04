class_name EnemyAI
extends RefCounted

# Điểm của một lựa chọn (ô đứng + hành động) =
#   [ATTACK_BASE + sát thương kỳ vọng/Máu mục tiêu + thưởng hạ gục + thưởng đẩy lùi − phạt linh lực]
#   + w_pos × (độ gần vị trí lý tưởng)
#   − w_risk × (nguy hiểm tại ô đứng)
#
# Hành động: Đánh thường, Kỹ năng, Tụ Khí.
# Tụ Khí chỉ được xét khi đơn vị có kỹ năng nhưng không đủ Linh lực cho kỹ năng nào
# và không có đòn đánh thường nào đáng kể
const W_DAMAGE := 1.0        # sát thương kỳ vọng / Máu hiện tại của mục tiêu
const W_KILL := 2.0          # thưởng khi hạ gục
const W_KNOCKBACK := 0.5     # sát thương đẩy lùi kỳ vọng / Máu mục tiêu
const W_ENERGY := 0.3        # phạt theo tỉ lệ linh lực tiêu hao (Linh lực dùng / Linh lực tối đa)
const ATTACK_BASE := 1.0     # thưởng cơ bản khi có thể tấn công
const CHARGE_SCORE := 1.0    # điểm hành động của Tụ Khí
const GOOD_ATTACK_RATIO := 0.25   # đòn đánh thường gây >= tỉ lệ này Máu mục tiêu (hoặc hạ gục) là "đòn tốt".
const FIRE_TILE_FACTOR := 0.5     # ô lửa trên mặt đất: chưa chắc mục tiêu ở lại nên chỉ tính một nửa thiêu đốt
const DIST_LIMIT := 16       # đủ phủ hết bản đồ 12 x 10

enum Action { NONE, ATTACK, SKILL, CHARGE }

const PROFILE_WEIGHTS := {
	Unit.AIProfile.AGGRESSIVE: {"w_risk": 0.3, "w_pos": 0.5},
	Unit.AIProfile.KEEP_DISTANCE: {"w_risk": 1.0, "w_pos": 0.2},
}

var level   # node Level (cần: board, get_alive_units, get_blocked_cells, distance_map, find_unit_at_cell)
var runner: SkillRunner     # chỉ dùng các hàm xem trước, không có tác dụng phụ


func _init(p_level) -> void:
	level = p_level
	runner = SkillRunner.new(p_level)


# Quyết định cho phe địch: chọn một đơn vị, một ô đứng và một hành động.
# Trả về {"unit", "cell", "action" (EnemyAI.Action), "target" (Unit hoặc null),
#         "skill" (SkillData hoặc null), "target_cell" (Vector2i hoặc null)}.
# Không có tác dụng phụ: không di chuyển, không gây sát thương, không tiêu hao linh lực.
func plan(units: Array[Unit]) -> Dictionary:
	var result := _empty_result()
	if units.is_empty():
		return result
	var foes: Array[Unit] = level.get_alive_units(Unit.Team.PLAYER)
	if foes.is_empty():
		return result
	
	# Khoảng cách từ mỗi kẻ địch tới mọi ô (tính một lần)
	var dist_maps := {}
	for f in foes:
		dist_maps[f] = level.board.distance_map(f.cell, DIST_LIMIT)
	
	var best_score := -INF      # chung cho mọi đơn vị: đơn vị có hành động tốt nhất đi trước
	for unit in units:
		var weights: Dictionary = PROFILE_WEIGHTS[unit.ai_profile]
		var blocked: Dictionary = level.get_blocked_cells(unit)
		
		# Kỹ năng đủ Linh lực dùng ngay, và có cần Tụ Khí không
		var skills := _usable_skills(unit)
		var affordable: Array[SkillData] = []
		for s in skills:
			if unit.energy >= s.energy_cost:
				affordable.append(s)
		var need_charge := not skills.is_empty() and affordable.is_empty() \
			and unit.energy < unit.max_energy
		
		# Các ô có thể đứng: mọi ô tới được, cộng với việc đứng yên (xét trước nên thắng khi bằng điểm)
		var candidates: Array[Vector2i] = PathFinding.reachable_cells(
			unit.cell, level.board, unit.move_range, blocked)
		candidates.push_front(unit.cell)
		
		var focus := _priority_target(unit, foes, dist_maps)
		var ideal := _ideal_distance(unit)
		
		for c in candidates:
			# 1) Từ ô c chọn hành động tốt nhất (đánh thường, kỹ năng hoặc Tụ Khí)
			var act := _best_action(unit, c, foes, dist_maps, affordable, need_charge)
		
			# 2) Nguy hiểm tại ô c và độ gần vị trí lý tưởng so với mục tiêu ưu tiên
			var risk := _risk_at(c, unit, foes, dist_maps)
			var d_focus: int = dist_maps[focus].get(c, 999)
			var pos := 1.0 / (1.0 + absf(d_focus - ideal))
		
			var score: float = act["score"] + weights["w_pos"] * pos - weights["w_risk"] * risk
			if score > best_score:
				best_score = score
				result = {
					"unit": unit,
					"cell": c,
					"action": act["action"],
					"target": act["target"],
					"skill": act["skill"],
					"target_cell": act["target_cell"],
				}
	print(result)
	return result


func _empty_result() -> Dictionary:
	return {"unit": null, "cell": null, "action": Action.NONE,
			"target": null, "skill": null, "target_cell": null}


func _action(kind: int, score: float, target: Unit = null, skill: SkillData = null,
		target_cell = null) -> Dictionary:
	return {"action": kind, "score": score, "target": target, "skill": skill, "target_cell": target_cell}


# Kỹ năng AI được dùng. Bỏ SELF (chưa có hiệu ứng) và DASH (đổi ô đứng sau khi dùng, chưa hỗ trợ)
func _usable_skills(unit: Unit) -> Array[SkillData]:
	var out: Array[SkillData] = []
	for id in unit.skills:
		var s = Db.skill(id)
		if s.shape != SkillData.Shape.SELF and s.shape != SkillData.Shape.DASH:
			out.append(s)
	return out


# ---------- Chọn hành động tại một ô ----------

func _best_action(unit: Unit, cell: Vector2i, foes: Array[Unit], dist_maps: Dictionary,
		skills: Array[SkillData], need_charge: bool) -> Dictionary:
	var best := _action(Action.NONE, 0.0)
	var basic_is_good := false
	
	# 1) Đánh thường: không tốn linh lực
	for f in foes:
		if dist_maps[f].get(cell, 999) > unit.attack_range:
			continue
		var s := _attack_score(unit, f)
		if s > best["score"]:
			best = _action(Action.ATTACK, s, f, null, f.cell)
			basic_is_good = _is_good_attack(unit, f)
	
	# 2) Kỹ năng: chỉ các kỹ năng đủ Linh lực (đã lọc sẵn)
	for skill in skills:
		var opt := _skill_option(unit, cell, skill, foes, dist_maps)
		if opt["score"] > best["score"]:
			best = _action(Action.SKILL, opt["score"], opt["target"], skill, opt["target_cell"])
	
	# 3) Tụ Khí: hết Linh lực cho mọi kỹ năng và không có đòn đánh thường tốt
	if need_charge and (best["action"] == Action.NONE
			or (best["action"] == Action.ATTACK and not basic_is_good)):
		best = _action(Action.CHARGE, CHARGE_SCORE)
	return best


# Ô nhắm tốt nhất của một kỹ năng khi đứng ở `cell`: {"score", "target" (Unit), "target_cell"}
func _skill_option(unit: Unit, cell: Vector2i, skill: SkillData, foes: Array[Unit],
		dist_maps: Dictionary) -> Dictionary:
	var best := {"score": 0.0, "target": null, "target_cell": null}
	var straight := skill.shape == SkillData.Shape.SINGLE \
		or skill.shape == SkillData.Shape.SINGLE_AREA
	for aim in _aim_cells(skill, cell, foes, dist_maps):
		if straight and runner.is_path_blocked(cell, aim):
			continue                                        # đường đạn thẳng bị vật cản chặn
		var s := _skill_score(unit, cell, skill, aim, foes)
		if s > best["score"]:
			best["score"] = s
			best["target"] = _foe_at(foes, aim)
			best["target_cell"] = aim
	return best


# Các ô đáng nhắm: ô của từng kẻ địch trong tầm. LINE thì thử cả 6 hướng quanh ô đứng,
# vì đường thẳng chỉ trúng khi kẻ địch nằm đúng trục lưới.
# (Kỹ năng lan nhắm vào kẻ địch, không dò từng ô quanh nó để giữ chi phí tính toán thấp.)
func _aim_cells(skill: SkillData, cell: Vector2i, foes: Array[Unit],
		dist_maps: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if skill.shape == SkillData.Shape.LINE:
		for n in level.board.get_surrounding_cells(cell):
			if level.board.is_walkable(n):
				out.append(n)
		return out
	var reach := 1 if skill.shape == SkillData.Shape.MELEE else skill.range_cells
	for f in foes:
		if dist_maps[f].get(cell, 999) <= reach:
			out.append(f.cell)
	return out


func _foe_at(foes: Array[Unit], cell: Vector2i) -> Unit:
	for f in foes:
		if f.cell == cell:
			return f
	return null


# ---------- Chấm điểm ----------

func _attack_score(attacker: Unit, target: Unit) -> float:
	var dmg := attacker.get_attack_damage()
	var s := ATTACK_BASE + W_DAMAGE * float(dmg) / float(target.health)
	if dmg >= target.health:
		s += W_KILL
	return s


func _is_good_attack(attacker: Unit, target: Unit) -> bool:
	var dmg := attacker.get_attack_damage()
	return dmg >= target.health or float(dmg) / float(target.health) >= GOOD_ATTACK_RATIO


# Điểm của kỹ năng nhắm vào `aim` khi đứng ở `from`; 0 nếu không trúng kẻ địch nào
func _skill_score(unit: Unit, from: Vector2i, skill: SkillData, aim: Vector2i,
		foes: Array[Unit]) -> float:
	var cells := runner.affected_cells_from(skill, from, aim)
	if cells.is_empty():
		return 0.0
	var sp := SkillRunner.parse_special(skill.special)
	var gain := 0.0
	var hit := false
	for f in foes:
		if not cells.has(f.cell):
			continue
		hit = true
		var hp := float(maxi(1, f.health))
		var dmg := _skill_damage(unit, skill, sp, f, aim)     # x = trực tiếp, y = thiêu đốt
		gain += W_DAMAGE * float(dmg.x + dmg.y) / hp
		if dmg.x >= f.health:
			gain += W_KILL
		gain += W_KNOCKBACK * float(_knockback_damage(skill, from, f, aim)) / hp
	if not hit:
		return 0.0
	var energy_ratio := float(skill.energy_cost) / maxf(1.0, float(unit.max_energy))
	return ATTACK_BASE + gain - W_ENERGY * energy_ratio


# Sát thương kỳ vọng của kỹ năng lên một mục tiêu, tách trực tiếp và thiêu đốt (giống SkillRunner._apply_effects)
func _skill_damage(unit: Unit, skill: SkillData, sp: Dictionary, f: Unit, aim: Vector2i) -> Vector2i:
	var direct := 0
	var base := roundi(unit.strength * skill.damage_ratio)
	if base > 0:
		var ratio := 1.0
		if sp.has("splash") and f.cell != aim:
			ratio = float(sp["splash"])
		direct = maxi(1, roundi(base * ratio)) * maxi(1, skill.hits)
	var burn := 0
	if skill.burn_turns > 0 and skill.burn_ratio > 0.0:
		burn = maxi(1, roundi(unit.strength * skill.burn_ratio)) * skill.burn_turns
		if sp.has("fire_wall") or sp.has("ground_fire"):
			burn = roundi(burn * FIRE_TILE_FACTOR)
	return Vector2i(direct, burn)


# Sát thương va chạm kỳ vọng khi đẩy lùi `f` (0 nếu không có đẩy lùi hoặc đẩy trót lọt)
func _knockback_damage(skill: SkillData, from: Vector2i, f: Unit, aim: Vector2i) -> int:
	if skill.knockback <= 0:
		return 0
	var dir := runner.push_direction(skill, from, f, aim)
	return runner.push_preview(f, dir, skill.knockback)["damage"]


# Tổng sát thương mà phe đối diện có thể gây lên ô này ở lượt sau, chia Máu của mình (tối đa 1)
func _risk_at(cell: Vector2i, unit: Unit, foes: Array[Unit], dist_maps: Dictionary) -> float:
	var total := 0.0
	for f in foes:
		var d: int = dist_maps[f].get(cell, 999)
		if d <= f.move_range + f.attack_range:
			total += f.get_attack_damage()
	return minf(1.0, total / float(unit.health))


# Mục tiêu ưu tiên: Máu hiện tại thấp nhất, bằng nhau thì chọn đứa gần hơn
func _priority_target(unit: Unit, foes: Array[Unit], dist_maps: Dictionary) -> Unit:
	var best: Unit = foes[0]
	var best_dist: int = dist_maps[best].get(unit.cell, 999)
	for f in foes:
		var d: int = dist_maps[f].get(unit.cell, 999)
		if f.health < best.health or (f.health == best.health and d < best_dist):
			best = f
			best_dist = d
	return best


# Khoảng cách đứng lý tưởng so với mục tiêu: hung hăng thì sát, giữ khoảng cách thì đúng tầm đánh
func _ideal_distance(unit: Unit) -> int:
	if unit.ai_profile == Unit.AIProfile.KEEP_DISTANCE:
		return unit.attack_range
	return 1
