extends Node2D

class_name Level
signal unit_died(unit: Unit)

@export var unit_scene: PackedScene
@export var deploy_zone_width := 3
@export var level_data: LevelData

@onready var board: HexMap = $HexMap
@onready var unit_container: Node2D = $Units

var overlay: RangeOverlay
var ground_effects: GroundEffectLayer

func _ready() -> void:
	# Lớp tô sáng nằm ngay sau HexMap nên đơn vị vẽ đè lên trên
	Backdrop.set_background(level_data.background)
	overlay = RangeOverlay.new()
	overlay.board = board
	add_child(overlay)
	move_child(overlay, board.get_index() + 1)
	ground_effects = GroundEffectLayer.new()
	ground_effects.board = board
	add_child(ground_effects)
	move_child(ground_effects, board.get_index() + 1)


# ---------- Điểm spawn ----------
# Trả về danh sách {"cell": Vector2i, "enemy_id": String}
func get_enemy_spawns() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for m in level_data.enemy_spawns:
		if m is EnemySpawnData:
			out.append({"cell": m.spawn_position, "enemy": m.enemy_data})
		else:
			push_warning("Marker %s chưa gán EnemyData" % m.name)
	return out


func get_deploy_cells() -> Array[Vector2i]:
	var rect := board.get_used_rect()
	var out: Array[Vector2i] = []
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.position.x + deploy_zone_width):
			var c := Vector2i(x, y)
			if board.is_walkable(c):
				out.append(c)
	return out


# ---------- Truy vấn đơn vị ----------
func spawn_unit(cell: Vector2i, team: Unit.Team, props: Dictionary = {}) -> Unit:
	if not board.is_walkable(cell):
		push_warning("Không thể spawn tại ô %s (ngoài bản đồ hoặc bị chặn)" % [cell])
		return null
	var unit := unit_scene.instantiate() as Unit
	unit.team = team
	for key in props:
		unit.set(key, props[key])
	unit_container.add_child(unit)
	unit.place(board, cell)
	unit.died.connect(func(u: Unit): unit_died.emit(u))
	return unit


func find_unit_at_cell(cell: Vector2i) -> Unit:
	for unit in unit_container.get_children():
		if unit is Unit and not unit.is_dead and unit.cell == cell:
			return unit
	return null


func get_alive_units(team: Unit.Team) -> Array[Unit]:
	var out: Array[Unit] = []
	for unit in unit_container.get_children():
		if unit is Unit and not unit.is_dead and unit.team == team:
			out.append(unit)
	return out


func count_alive(team: Unit.Team) -> int:
	return get_alive_units(team).size()


func get_blocked_cells(except: Unit = null) -> Dictionary:
	var blocked := {}
	for unit in unit_container.get_children():
		if unit is Unit and not unit.is_dead and unit != except:
			blocked[unit.cell] = true
	return blocked


func add_fire_tile(skill: SkillData, cell: Vector2i, turns: int, damage: int) -> void:
	ground_effects.add_fire(skill, cell, turns, damage)


# Gọi sau khi một đơn vị di chuyển hoặc bị đẩy: chỉ chịu sát thương từ ô lửa trên đường 1 lần
func on_unit_moved(unit: Unit, path: Array) -> void:
	var is_damaged: bool = false
	for c in path:
		if unit.is_dead:
			return
		var dmg := ground_effects.path_fire_damage(c)
		if dmg > 0 and not is_damaged:
			unit.take_damage(dmg)
			is_damaged = true


# Gọi khi bắt đầu mỗi vòng mới: ô lửa đốt đơn vị đang đứng trên đó, thiêu đốt gây sát thương
func tick_round_effects() -> void:
	var units: Array[Unit] = []
	units.append_array(get_alive_units(Unit.Team.PLAYER))
	units.append_array(get_alive_units(Unit.Team.ENEMY))
	for u in units:
		if u.is_dead:
			continue
		var dmg := ground_effects.turn_start_fire_damage(u.cell)
		if dmg > 0:
			u.take_damage(dmg)
		if not u.is_dead:
			u.tick_burn()
	ground_effects.tick_round()
