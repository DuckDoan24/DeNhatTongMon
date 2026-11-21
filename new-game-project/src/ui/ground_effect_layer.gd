class_name GroundEffectLayer
extends Node2D

var board: HexMap
var fire := {}              # {ô: {"turns": số vòng còn lại, "dmg": sát thương mỗi lần}}
var flashes: Array = []     # [{"cells": Array, "color": Color, "alpha": float}]


func add_fire(cell: Vector2i, turns: int, dmg: int) -> void:
	var cur: Dictionary = fire.get(cell, {})
	fire[cell] = {
		"turns": maxi(turns, int(cur.get("turns", 0))),
		"dmg": maxi(dmg, int(cur.get("dmg", 0))),
	}
	queue_redraw()


func fire_damage_at(cell: Vector2i) -> int:
	return int(fire.get(cell, {}).get("dmg", 0))


# Hết một vòng: giảm thời gian cháy, bỏ ô hết hạn
func tick_round() -> void:
	for c in fire.keys():
		fire[c]["turns"] -= 1
		if fire[c]["turns"] <= 0:
			fire.erase(c)
	queue_redraw()


# Nháy sáng các ô rồi mờ dần
func flash(cells: Array, color: Color, duration: float = 0.4) -> void:
	var entry := {"cells": cells, "color": color, "alpha": 0.6}
	flashes.append(entry)
	var t := create_tween()
	t.tween_method(_set_flash_alpha.bind(entry), 0.6, 0.0, duration)
	t.tween_callback(_remove_flash.bind(entry))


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
		Vector2(0, -hh), Vector2(hw, -hh / 2.0), Vector2(hw, hh / 2.0),
		Vector2(0, hh), Vector2(-hw, hh / 2.0), Vector2(-hw, -hh / 2.0)]
	var poly := PackedVector2Array()
	for p in corners:
		poly.append(center + p)
	return poly


func _draw() -> void:
	if board == null or board.tile_set == null:
		return
	for c in fire:
		draw_colored_polygon(_hex(c, 0.9), Color(0.88, 0.47, 0.17, 0.55))
		draw_colored_polygon(_hex(c, 0.55), Color(0.95, 0.7, 0.25, 0.6))
	for f in flashes:
		var col: Color = f["color"]
		col.a = f["alpha"]
		for c in f["cells"]:
			draw_colored_polygon(_hex(c, 0.92), col)
