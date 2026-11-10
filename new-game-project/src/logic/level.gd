extends Node2D

class_name Level
signal unit_died(unit: Unit)

@export var unit_scene: PackedScene
@export var deploy_zone_width := 3

@onready var board: HexMap = $HexMap
@onready var unit_container: Node2D = $Units

var overlay: RangeOverlay


func _ready() -> void:
	# Lớp tô sáng nằm ngay sau HexMap nên đơn vị vẽ đè lên trên
	overlay = RangeOverlay.new()
	overlay.board = board
	add_child(overlay)
	move_child(overlay, board.get_index() + 1)


# ---------- Điểm spawn (Marker2D đặt trong editor) ----------
func get_player_spawn_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = [Vector2i(6, 2), Vector2i(7, 3), Vector2i(6, 4)]
	'''
	for m in $PlayerSpawns.get_children():
		cells.append(board.world_to_cell(m.global_position))
	'''
	return cells


# Trả về danh sách {"cell": Vector2i, "enemy_id": String}
func get_enemy_spawns() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	out.append({"cell": Vector2i(15, 2), "enemy_id": "yeu_lang"})
	out.append({"cell": Vector2i(15, 4), "enemy_id": "yeu_lang"})
	out.append({"cell": Vector2i(15, 6), "enemy_id": "yeu_lang"})
	'''
	for m in $EnemySpawns.get_children():
		if m is EnemySpawn:
			out.append({
				"cell": board.world_to_cell(m.global_position),
				"enemy_id": m.enemy_id,
			})
	'''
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
