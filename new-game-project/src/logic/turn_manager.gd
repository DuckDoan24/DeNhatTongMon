class_name TurnManager
extends RefCounted

signal round_started(round_number: int)
signal turn_started(team: Unit.Team)   # phát mỗi khi một lượt mới của một phe bắt đầu

var level = null
var round_number := 0
var first_team: Unit.Team = Unit.Team.PLAYER   # phe đi trước, chọn ngẫu nhiên khi vào trận
var current_turn: Unit.Team = Unit.Team.PLAYER
var player_units: Array[Unit] = []
var enemy_units: Array[Unit] = []
var is_mid_turn := false

func _init(cur_level) -> void:
	level = cur_level
	for unit in level.unit_container.get_children():
		if unit is Unit and not unit.is_dead:
			_units_of(unit.team).append(unit)


# Gọi MỘT lần sau khi đã spawn đơn vị và nối tín hiệu turn_started
func start_battle(random_first: bool = false) -> void:
	if random_first:
		first_team = Unit.Team.PLAYER if randi() % 2 == 0 else Unit.Team.ENEMY
	_start_round()


func can_act(unit: Unit) -> bool:
	return unit.team == current_turn and not unit.is_taken_turn and not unit.is_dead


func take_turn() -> void:
	is_mid_turn = true


# Gọi ĐÚNG MỘT lần khi đơn vị kết thúc lượt: sau Đánh thường, Kỹ năng, Tụ Khí hoặc Chờ
# (không gọi sau khi chỉ di chuyển). Gọi cả khi đơn vị chết giữa chừng.
func end_turn(unit) -> void:
	if is_instance_valid(unit):
		unit.is_taken_turn = true
	is_mid_turn = false
	_advance()


# Gọi khi một đơn vị chết
func remove_unit(unit: Unit) -> void:
	_units_of(unit.team).erase(unit)


# Chỉ gọi khi có đơn vị chết NGOÀI luồng hành động (ô lửa, thiêu đốt) và
# không có đơn vị nào đang hành động. Tránh kẹt lượt.
func refresh() -> void:
	if not _has_pending(current_turn):
		_advance()


# ---------- nội bộ ----------

func _start_round() -> void:
	round_number += 1
	for u in player_units:
		u.new_round_reset()
	for u in enemy_units:
		u.new_round_reset()
	current_turn = first_team
	if not _has_pending(current_turn):
		current_turn = _other(current_turn)
	level.tick_round_effects()
	round_started.emit(round_number)
	turn_started.emit(current_turn)


func _advance() -> void:
	if _is_round_end():
		_start_round()
		return
	var next := _other(current_turn)
	if not _has_pending(next):
		next = current_turn            # phe kia hết đơn vị chưa đánh: giữ lượt
	current_turn = next
	turn_started.emit(current_turn)


func _is_round_end() -> bool:
	return not _has_pending(Unit.Team.PLAYER) and not _has_pending(Unit.Team.ENEMY)


func _has_pending(team: Unit.Team) -> bool:
	for u in _units_of(team):
		if not u.is_taken_turn and not u.is_dead:
			return true
	return false


func _units_of(team: Unit.Team) -> Array[Unit]:
	return player_units if team == Unit.Team.PLAYER else enemy_units


func _other(team: Unit.Team) -> Unit.Team:
	return Unit.Team.ENEMY if team == Unit.Team.PLAYER else Unit.Team.PLAYER
