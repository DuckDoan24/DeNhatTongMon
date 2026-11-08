class_name HexMap
extends TileMapLayer

@export var extra_blocked_cells: Array[Vector2i] = []

# Chuyển tọa độ màn hình/thế giới sang ô
func world_to_cell(world_pos: Vector2) -> Vector2i:
	return local_to_map(to_local(world_pos))

# Tâm của một ô, theo tọa độ thế giới
func cell_to_world(cell: Vector2i) -> Vector2:
	return to_global(map_to_local(cell))

# Ô có thật trên bản đồ không (không bấm ra ngoài)
func is_on_board(cell: Vector2i) -> bool:
	return get_cell_source_id(cell) != -1

func is_blocked(cell: Vector2i) -> bool:
	if extra_blocked_cells.has(cell):
		return true
	if tile_set == null or tile_set.get_custom_data_layer_by_name("blocked") == -1:
		return false
	var data := get_cell_tile_data(cell)
	return data != null and bool(data.get_custom_data("blocked"))

# Tạm thời: mọi ô trên bản đồ đều đi được. Sau này thêm vật cản ở đây.
func is_walkable(cell: Vector2i) -> bool:
	return is_on_board(cell) and not is_blocked(cell)

func move_cost(_cell: Vector2i) -> int:
	return 1

# 6 ô láng giềng (Godot tự xử lý lưới lục giác so le)
func neighbors(cell: Vector2i) -> Array[Vector2i]:
	var all_surrounding = get_surrounding_cells(cell)
	return all_surrounding.filter(func(coord): return is_on_board(coord))


# ---------- Khoảng cách ----------
func distance_map(from: Vector2i, limit: int = 16) -> Dictionary:
	var dist := {from: 0}
	var frontier: Array[Vector2i] = [from]
	for step in range(1, limit + 1):
		var next: Array[Vector2i] = []
		for c in frontier:
			for n in get_surrounding_cells(c):
				if dist.has(n):
					continue
				dist[n] = step
				next.append(n)
		frontier = next
	return dist


# Khoảng cách giữa hai ô (đếm số bước qua các ô láng giềng, không phụ thuộc kiểu lưới)
func hex_distance(a: Vector2i, b: Vector2i, limit := 12) -> int:
	return distance_map(a, limit).get(b, limit + 1)


func cells_in_range(center: Vector2i, radius: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for c in distance_map(center, radius).keys():
		if c != center and is_on_board(c):
			out.append(c)
	return out
