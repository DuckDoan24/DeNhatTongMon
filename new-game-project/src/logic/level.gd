extends Node2D

@export var unit_scene: PackedScene

@onready var board: HexMap = $HexMap
@onready var unit_container = $Units

var unit_selected = null

func spawn_unit(cell: Vector2i):
	var unit = unit_scene.instantiate()
	unit_container.add_child(unit)
	unit.place(board, cell)


func _ready() -> void:
	spawn_unit(Vector2i(1,4))
	spawn_unit(Vector2i(2,6))
	spawn_unit(Vector2i(3,4))   # ô xuất phát, nằm trong 3 cột trái


func find_unit_at_cell(cell: Vector2i):
	for unit in unit_container.get_children():
		if unit.cell == cell:
			return unit
	return null


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT:
		if not unit_selected:
			var cell := board.world_to_cell(get_global_mouse_position())
			unit_selected = find_unit_at_cell(cell)
		else:
			var cell := board.world_to_cell(get_global_mouse_position())
			if find_unit_at_cell(cell) == unit_selected:
				unit_selected = null
				return
			#print("Bấm ô: ", cell)   # dùng để debug, xóa sau
			#print(board.neighbors(cell))
			if board.is_walkable(cell):
				#unit.move_to(board, cell)
				var path = PathFinding.find_path(unit_selected.cell, cell, board)
				#print(path)
				unit_selected.move_along(board, path)
