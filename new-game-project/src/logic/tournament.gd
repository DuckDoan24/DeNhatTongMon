class_name Tournament
extends RefCounted

const ROUND_NAMES := ["Tứ kết", "Bán kết", "Chung kết"]
# TẠM: tên các tông môn đối thủ (lấy 7 trong số này)
const RIVALS := ["Thanh Vân Tông", "Xích Hà Môn", "Huyền Cơ Các", "Bạch Liên Giáo",
	"Thiết Kiếm Môn", "Lạc Hà Cung", "Phong Lôi Các", "Ngọc Hư Quan"]

var player_name := ""
# levels[0] = 8 đội ở hàng dưới cùng, levels[1] = 4 đội thắng tứ kết, levels[2] = 2 đội
# vào chung kết, levels[3] = nhà vô địch. "" nghĩa là chưa biết.
var levels: Array = []
var current_level := 0          # 0 = tứ kết, 1 = bán kết, 2 = chung kết
var finished := false
var eliminated := false
var champion := ""


func _init(p_player_name: String) -> void:
	player_name = p_player_name
	var pool: Array = []
	for r in RIVALS:
		if r != player_name:
			pool.append(r)
	pool.shuffle()
	var names: Array = [player_name]
	for i in 7:
		names.append(pool[i])
	names.shuffle()                                   # bốc thăm vị trí
	levels = [names, ["", "", "", ""], ["", ""], [""]]


func round_name() -> String:
	return ROUND_NAMES[current_level]


# Vị trí của người chơi trong hàng hiện tại, -1 nếu không còn
func _player_index() -> int:
	return (levels[current_level] as Array).find(player_name)


func opponent() -> String:
	var idx := _player_index()
	if idx < 0:
		return ""
	return levels[current_level][idx ^ 1]               # ô còn lại trong cặp


# Ghi kết quả trận của người chơi ở vòng hiện tại, mô phỏng các trận còn lại
func report_player_result(player_won: bool) -> void:
	if finished:
		return
	var lvl := current_level
	var current: Array = levels[lvl]
	var next: Array = levels[lvl + 1]
	for m in range(current.size() >> 1):
		var a: String = current[2 * m]
		var b: String = current[2 * m + 1]
		if a == player_name or b == player_name:
			var rival := b if a == player_name else a
			next[m] = player_name if player_won else rival
		else:
			next[m] = a if randf() < 0.5 else b
	if not player_won:
		eliminated = true
		finished = true
		_simulate_rest(lvl + 1)
	elif lvl + 1 == levels.size() - 1:
		champion = player_name
		finished = true
	else:
		current_level += 1


# Người chơi bị loại: mô phỏng nốt các vòng còn lại để sơ đồ có nhà vô địch
func _simulate_rest(from_level: int) -> void:
	for lvl in range(from_level, levels.size() - 1):
		var current: Array = levels[lvl]
		var next: Array = levels[lvl + 1]
		for m in range(current.size() >> 1):
			next[m] = current[2 * m] if randf() < 0.5 else current[2 * m + 1]
	champion = levels[levels.size() - 1][0]


# Vô địch trả về 3, thua trả về số thứ tự vòng thua (0, 1, 2)
func get_tournament_result() -> int:
	if finished:
		if champion == player_name:
			return 3 
		else:
			return current_level
	else:
		return -1


# ---------- Lưu / tải ----------
func to_dict() -> Dictionary:
	return {
		"player_name": player_name,
		"levels": levels.duplicate(true),
		"current_level": current_level,
		"finished": finished,
		"eliminated": eliminated,
		"champion": champion,
	}


static func from_dict(d: Dictionary) -> Tournament:
	var t := Tournament.new(str(d.get("player_name", "")))   # _init bắt buộc có tên; levels bị ghi đè ngay sau
	var raw_levels: Array = d.get("levels", [])
	if raw_levels.size() == t.levels.size():
		var rebuilt: Array = []
		for row in raw_levels:
			var r: Array = []
			for n in row:
				r.append(str(n))
			rebuilt.append(r)
		t.levels = rebuilt
	t.current_level = clampi(int(d.get("current_level", 0)), 0, ROUND_NAMES.size() - 1)
	t.finished = bool(d.get("finished", false))
	t.eliminated = bool(d.get("eliminated", false))
	t.champion = str(d.get("champion", ""))
	return t
