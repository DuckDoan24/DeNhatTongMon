class_name RangeOverlay
extends Node2D

var board: HexMap
var cells: Array[Vector2i] = []
var fill := Color(0.24, 0.43, 0.56, 0.35)       # lam thép trong suốt
var outline := Color(0.24, 0.43, 0.56, 0.9)


func show_cells(new_cells: Array[Vector2i],
		new_fill: Color = Color(0.24, 0.43, 0.56, 0.35),
		new_outline: Color = Color(0.24, 0.43, 0.56, 0.9)) -> void:
	cells = new_cells
	fill = new_fill
	outline = new_outline
	queue_redraw()


func clear() -> void:
	cells = []
	queue_redraw()


func _draw() -> void:
	if board == null or board.tile_set == null or cells.is_empty():
		return
	var ts := Vector2(board.tile_set.tile_size)
	var hw := ts.x / 2.0 * 0.92
	var hh := ts.y / 2.0 * 0.92
	# 6 đỉnh của hex pointy-top, thu nhỏ 8% để còn thấy đường lưới
	var corners := PackedVector2Array([
		Vector2(0, -hh), Vector2(hw, -hh / 2.0), Vector2(hw, hh / 2.0),
		Vector2(0, hh), Vector2(-hw, hh / 2.0), Vector2(-hw, -hh / 2.0)])
	for c in cells:
		var center := to_local(board.cell_to_world(c))
		var poly := PackedVector2Array()
		for p in corners:
			poly.append(center + p)
		draw_colored_polygon(poly, fill)
		poly.append(poly[0])
		draw_polyline(poly, outline, 2.0)
