class_name HexMap
extends TileMapLayer

# Chuyển tọa độ màn hình/thế giới sang ô
func world_to_cell(world_pos: Vector2) -> Vector2i:
	return local_to_map(to_local(world_pos))

# Tâm của một ô, theo tọa độ thế giới
func cell_to_world(cell: Vector2i) -> Vector2:
	return to_global(map_to_local(cell))

# Ô có thật trên bản đồ không (không bấm ra ngoài)
func is_on_board(cell: Vector2i) -> bool:
	return get_cell_source_id(cell) != -1

# Tạm thời: mọi ô trên bản đồ đều đi được. Sau này thêm vật cản ở đây.
func is_walkable(cell: Vector2i) -> bool:
	return is_on_board(cell)

# 6 ô láng giềng (Godot tự xử lý lưới lục giác so le)
func neighbors(cell: Vector2i) -> Array[Vector2i]:
	var all_surrounding = get_surrounding_cells(cell)
	return all_surrounding.filter(func(coord): return is_on_board(coord))
