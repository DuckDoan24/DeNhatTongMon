class_name PathFinding
extends RefCounted


# Dijkstra có giới hạn chi phí.
# blocked: Dictionary {ô: true} gồm các ô bị chặn thêm (ví dụ ô có đơn vị đứng)
# goal: nếu có thì dừng khi tới đích, nếu null thì tính cho mọi ô trong phạm vi
static func _search(start: Vector2i, board: HexMap, max_cost: int,
		blocked: Dictionary, goal: Variant = null) -> Dictionary:
	var distance := {start: 0}
	var previous := {}
	var open_list: Array[Vector2i] = [start]

	while not open_list.is_empty():
		var min_index := 0
		for i in range(1, open_list.size()):
			if distance[open_list[i]] < distance[open_list[min_index]]:
				min_index = i

		var current: Vector2i = open_list.pop_at(min_index)
		if goal != null and current == goal:
			break

		for neighbor in board.neighbors(current):
			if blocked.has(neighbor) or not board.is_walkable(neighbor):
				continue
			var new_cost: int = distance[current] + board.move_cost(neighbor)
			if new_cost > max_cost:
				continue
			if not distance.has(neighbor) or new_cost < distance[neighbor]:
				distance[neighbor] = new_cost
				previous[neighbor] = current
				if not open_list.has(neighbor):
					open_list.append(neighbor)

	return {"distance": distance, "previous": previous}


# Đường đi từ start tới end (không gồm start). Rỗng nếu không tới được.
static func find_path(start: Vector2i, end: Vector2i, board: HexMap,
		max_cost: int = 9999, blocked: Dictionary = {}) -> Array[Vector2i]:
	var path: Array[Vector2i] = []
	if not board.is_walkable(start) or not board.is_walkable(end) or blocked.has(end):
		return path

	var result := _search(start, board, max_cost, blocked, end)
	var distance: Dictionary = result["distance"]
	var previous: Dictionary = result["previous"]
	if not distance.has(end):
		return path

	var current := end
	while current != start:
		path.push_front(current)
		if not previous.has(current):
			return []
		current = previous[current]
	return path


# Mọi ô có thể tới được trong phạm vi max_cost (không gồm start)
static func reachable_cells(start: Vector2i, board: HexMap, max_cost: int,
		blocked: Dictionary = {}) -> Array[Vector2i]:
	var result := _search(start, board, max_cost, blocked)
	var out: Array[Vector2i] = []
	for c in result["distance"].keys():
		if c != start:
			out.append(c)
	return out
