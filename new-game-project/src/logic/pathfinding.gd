class_name PathFinding
extends TileMapLayer

static func find_path(start: Vector2i, end: Vector2i, board: HexMap) -> Array[Vector2i]:
	var distance = {}
	var path: Array[Vector2i] = []
	var previous = {}
	
	if not board.is_walkable(start) or not board.is_walkable(end):
		return path
	
	distance[start] = 0
	
	var open_list = [start]
	while not open_list.is_empty():
		var min_index = 0
		for i in range(1, open_list.size()):
			if distance[open_list[i]] < distance[open_list[min_index]]:
				min_index = i
		
		var current = open_list.pop_at(min_index)
		if current == end: 
			break
		
		for neighbor in board.neighbors(current):
			var new_cost = distance[current] + 1
		
			if not distance.has(neighbor) or new_cost < distance[neighbor]:
				distance[neighbor] = new_cost
				previous[neighbor] = current
				if not open_list.has(neighbor):
					open_list.append(neighbor)
	
	if not distance.has(end):
		return path
	
	var current = end
	while current != start:
		path.push_front(current)
		if not previous.has(current):
			return []
		current = previous[current]
	
	return path
