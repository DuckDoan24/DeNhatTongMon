class_name RangeOverlay
extends Node2D

var board: HexMap
var cells: Array[Vector2i] = []
var fill := Color(0.24, 0.43, 0.56, 0.35)
var outline := Color(0.24, 0.43, 0.56, 0.9)

var highlight_on := false
var highlight_cell := Vector2i.ZERO
var highlight_color := Color.WHITE

var preview_cells: Array[Vector2i] = []
var preview_color := Color(0.88, 0.47, 0.17, 0.5)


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


# Đánh dấu một ô bằng viền dày (ví dụ ô đang rê chuột khi kéo thả)
func show_highlight(cell: Vector2i, color: Color) -> void:
	highlight_on = true
	highlight_cell = cell
	highlight_color = color
	queue_redraw()


func clear_highlight() -> void:
	highlight_on = false
	queue_redraw()


func _hex_polygon(cell: Vector2i, scale: float) -> PackedVector2Array:
	var ts := Vector2(board.tile_set.tile_size)
	var hw := ts.x / 2.0 * scale
	var hh := ts.y / 2.0 * scale
	var center := to_local(board.cell_to_world(cell))
	var corners := [
		Vector2(0, -hh), Vector2(hw, -hh / 2.0), Vector2(hw, hh / 2.0),
		Vector2(0, hh), Vector2(-hw, hh / 2.0), Vector2(-hw, -hh / 2.0)]
	var poly := PackedVector2Array()
	for p in corners:
		poly.append(center + p)
	return poly


func _draw() -> void:
	if board == null or board.tile_set == null:
		return
	for c in cells:
		var poly := _hex_polygon(c, 0.92)
		draw_colored_polygon(poly, fill)
		poly.append(poly[0])
		draw_polyline(poly, outline, 2.0)
	for c in preview_cells:
		draw_colored_polygon(_hex_polygon(c, 0.8), preview_color)
	if highlight_on:
		var poly := _hex_polygon(highlight_cell, 0.96)
		poly.append(poly[0])
		draw_polyline(poly, highlight_color, 5.0)


func show_preview(cells: Array[Vector2i], color: Color = Color(0.88, 0.47, 0.17, 0.5)) -> void:
	preview_cells = cells
	preview_color = color
	queue_redraw()


func clear_preview() -> void:
	preview_cells = []
	queue_redraw()
