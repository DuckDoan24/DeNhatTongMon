class_name Unit
extends Node2D

@export var radius := 25
@export var color := Color("#3E6D8E")   # lam thép (Kiếm thuật)

var cell := Vector2i.ZERO
var unit_class = null
var quality = null
var exp_point = 0
var exp_level = null
var mastery_point = {}
var health = 100
var energy = 0
var strength = 25

func _draw() -> void:
	draw_circle(Vector2.ZERO, radius, color)
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 32, Color("#1E1E24"), 3.0)

# Đặt đơn vị vào một ô (tức thì)
func place(board: HexMap, new_cell: Vector2i) -> void:
	cell = new_cell
	global_position = board.cell_to_world(new_cell)


var _move_tween: Tween

# Di chuyển mượt tới một ô
func move_to(board: HexMap, new_cell: Vector2i, duration := 0.15) -> void:
	cell = new_cell
	var target := board.cell_to_world(new_cell)
	if _move_tween:
		_move_tween.kill()          # hủy tween cũ nếu bấm liên tục
	_move_tween = create_tween()
	_move_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_move_tween.tween_property(self, "global_position", target, duration)
	await _move_tween.finished


func move_along(board: HexMap, path: Array[Vector2i], step_time := 0.12) -> void:
	if _move_tween:
		_move_tween.kill()
	_move_tween = create_tween()
	for c in path:
		_move_tween.tween_property(self, "global_position", board.cell_to_world(c), step_time)
	cell = path[-1]
	await _move_tween.finished
