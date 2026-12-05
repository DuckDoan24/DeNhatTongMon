class_name GroundEffectLayer
extends Node2D

const FIRE_MARK_SCENE = preload(
	"res://src/effect/fire_effect.tscn"
)
const FIRE_WALL_MARK_SCENE = preload(
	"res://src/effect/fire_wall_effect.tscn"
)

var board: HexMap

var fire_wall := {}  # {ô: {"turns": số vòng còn lại, "dmg": sát thương}}
var fire_tile := {}  # {ô: {"turns": số vòng còn lại, "dmg": sát thương}}

var flashes: Array = []

# Lưu node hiệu ứng theo ô và loại hiệu ứng.
# {cell: {"wall": Node2D, "tile": Node2D}}
var fire_marks: Dictionary = {}


func add_fire(skill: SkillData, cell: Vector2i, turns: int, dmg: int) -> void:
	if skill.special == "fire_wall":
		fire_wall[cell] = {
			"turns": turns,
			"dmg": dmg,
		}
		_create_fire_mark(cell, "wall", FIRE_WALL_MARK_SCENE)

	elif skill.special == "ground_fire":
		fire_tile[cell] = {
			"turns": turns,
			"dmg": dmg,
		}
		_create_fire_mark(cell, "tile", FIRE_MARK_SCENE)

	queue_redraw()


# Tạo node hiệu ứng tại ô tương ứng.
func _create_fire_mark(
	cell: Vector2i,
	mark_type: String,
	scene: PackedScene
) -> void:
	if board == null:
		push_warning("GroundEffectLayer chưa được gán board.")
		return

	# Khởi tạo dictionary cho ô nếu chưa tồn tại.
	if not fire_marks.has(cell):
		fire_marks[cell] = {}

	# Nếu hiệu ứng cùng loại đã tồn tại thì không tạo thêm.
	if fire_marks[cell].has(mark_type):
		var old_mark = fire_marks[cell][mark_type]

		if is_instance_valid(old_mark):
			return

	var mark = scene.instantiate()
	add_child(mark)

	# cell_to_world() trả về tọa độ world,
	# cần chuyển sang tọa độ local của GroundEffectLayer.
	mark.position = to_local(board.cell_to_world(cell))

	fire_marks[cell][mark_type] = mark


# Xóa hiệu ứng theo ô và loại.
func _remove_fire_mark(cell: Vector2i, mark_type: String) -> void:
	if not fire_marks.has(cell):
		return

	if not fire_marks[cell].has(mark_type):
		return

	var mark = fire_marks[cell][mark_type]

	if is_instance_valid(mark):
		mark.queue_free()

	fire_marks[cell].erase(mark_type)

	if fire_marks[cell].is_empty():
		fire_marks.erase(cell)


# Xóa toàn bộ hiệu ứng lửa tại một ô.
func remove_fire_mark(cell: Vector2i) -> void:
	if not fire_marks.has(cell):
		return

	for mark_type in fire_marks[cell].keys():
		var mark = fire_marks[cell][mark_type]

		if is_instance_valid(mark):
			mark.queue_free()

	fire_marks.erase(cell)


func path_fire_damage(cell: Vector2i) -> int:
	return int(fire_wall.get(cell, {}).get("dmg", 0))


func turn_start_fire_damage(cell: Vector2i) -> int:
	return int(fire_tile.get(cell, {}).get("dmg", 0))


# Hết một vòng: giảm thời gian cháy, bỏ ô hết hạn.
func tick_round() -> void:
	for c in fire_wall.keys():
		fire_wall[c]["turns"] -= 1

		if fire_wall[c]["turns"] <= 0:
			fire_wall.erase(c)
			_remove_fire_mark(c, "wall")

	for c in fire_tile.keys():
		fire_tile[c]["turns"] -= 1

		if fire_tile[c]["turns"] <= 0:
			fire_tile.erase(c)
			_remove_fire_mark(c, "tile")

	queue_redraw()


# Nháy sáng các ô rồi mờ dần.
func flash(
	cells: Array,
	color: Color,
	duration: float = 0.4
) -> void:
	var entry := {
		"cells": cells,
		"color": color,
		"alpha": 0.6
	}

	flashes.append(entry)

	var tween = create_tween()
	tween.tween_method(
		_set_flash_alpha.bind(entry),
		0.6,
		0.0,
		duration
	)
	tween.tween_callback(_remove_flash.bind(entry))


func _set_flash_alpha(a: float, entry: Dictionary) -> void:
	entry["alpha"] = a
	queue_redraw()


func _remove_flash(entry: Dictionary) -> void:
	flashes.erase(entry)
	queue_redraw()


func _hex(cell: Vector2i, scale: float) -> PackedVector2Array:
	var ts := Vector2(board.tile_set.tile_size)
	var hw := ts.x / 2.0 * scale
	var hh := ts.y / 2.0 * scale

	var center := to_local(board.cell_to_world(cell))

	var corners := [
		Vector2(0, -hh),
		Vector2(hw, -hh / 2.0),
		Vector2(hw, hh / 2.0),
		Vector2(0, hh),
		Vector2(-hw, hh / 2.0),
		Vector2(-hw, -hh / 2.0)
	]

	var poly := PackedVector2Array()

	for p in corners:
		poly.append(center + p)

	return poly


# Chỉ vẽ hiệu ứng nháy sáng.
# Các hiệu ứng lửa được quản lý bằng node riêng.
func _draw() -> void:
	if board == null or board.tile_set == null:
		return

	for f in flashes:
		var col: Color = f["color"]
		col.a = f["alpha"]

		for c in f["cells"]:
			draw_colored_polygon(_hex(c, 0.92), col)
