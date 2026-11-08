class_name EnemyAI
extends RefCounted

# Điểm của một lựa chọn (ô đứng + mục tiêu) =
#   [thưởng tấn công + sát thương/Máu mục tiêu + thưởng hạ gục]
#   + w_pos × (độ gần vị trí lý tưởng)
#   − w_risk × (nguy hiểm tại ô đứng)
const W_DAMAGE := 1.0        # sát thương kỳ vọng / Máu hiện tại của mục tiêu
const W_KILL := 2.0          # thưởng khi hạ gục
const ATTACK_BASE := 1.0     # thưởng cơ bản khi có thể tấn công
const DIST_LIMIT := 16       # đủ phủ hết bản đồ 12 x 10

const PROFILE_WEIGHTS := {
	Unit.AIProfile.AGGRESSIVE: {"w_risk": 0.3, "w_pos": 0.5},
	Unit.AIProfile.KEEP_DISTANCE: {"w_risk": 1.0, "w_pos": 0.2},
}

var level   # node Level (cần: board, get_alive_units, get_blocked_cells, distance_map)


func _init(p_level) -> void:
	level = p_level


# Quyết định cho một đơn vị: trả về {"cell": ô đứng, "target": Unit hoặc null}.
# Không có tác dụng phụ: không di chuyển, không gây sát thương.
func plan(unit: Unit) -> Dictionary:
	var result := {"cell": unit.cell, "target": null}
	var foes: Array[Unit] = level.get_alive_units(_opposing(unit.team))
	if foes.is_empty() or unit.ai_profile == Unit.AIProfile.NONE:
		return result

	var weights: Dictionary = PROFILE_WEIGHTS[unit.ai_profile]
	var blocked: Dictionary = level.get_blocked_cells(unit)

	# Các ô có thể đứng: mọi ô tới được, cộng với việc đứng yên (xét trước nên thắng khi bằng điểm)
	var candidates: Array[Vector2i] = PathFinding.reachable_cells(
		unit.cell, level.board, unit.move_range, blocked)
	candidates.push_front(unit.cell)

	# Khoảng cách từ mỗi kẻ địch tới mọi ô (tính một lần)
	var dist_maps := {}
	for f in foes:
		dist_maps[f] = level.board.distance_map(f.cell, DIST_LIMIT)

	var focus := _priority_target(unit, foes, dist_maps)
	var ideal := _ideal_distance(unit)
	var best_score := -INF

	for c in candidates:
		# 1) Từ ô c có đánh được ai không? Chọn mục tiêu cho điểm cao nhất
		var attack_score := 0.0
		var attack_target: Unit = null
		for f in foes:
			var d: int = dist_maps[f].get(c, 999)
			if d > unit.attack_range:
				continue
			var s := _attack_score(unit, f)
			if s > attack_score:
				attack_score = s
				attack_target = f

		# 2) Nguy hiểm tại ô c và độ gần vị trí lý tưởng so với mục tiêu ưu tiên
		var risk := _risk_at(c, unit, foes, dist_maps)
		var d_focus: int = dist_maps[focus].get(c, 999)
		var pos := 1.0 / (1.0 + absf(d_focus - ideal))

		var score: float = attack_score + weights["w_pos"] * pos - weights["w_risk"] * risk
		if score > best_score:
			best_score = score
			result["cell"] = c
			result["target"] = attack_target
	return result


func _attack_score(attacker: Unit, target: Unit) -> float:
	var dmg := attacker.get_attack_damage()
	var s := ATTACK_BASE + W_DAMAGE * float(dmg) / float(target.health)
	if dmg >= target.health:
		s += W_KILL
	return s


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


func _opposing(team: Unit.Team) -> Unit.Team:
	return Unit.Team.ENEMY if team == Unit.Team.PLAYER else Unit.Team.PLAYER
