extends Node

signal roster_changed
signal stats_changed       # đổi tên tông môn, Linh thạch, tháng

var sect_name := "Huyền Thanh Môn":
	set(value):
		sect_name = value
		stats_changed.emit()

var spirit_stones := 400:
	set(value):
		spirit_stones = value
		stats_changed.emit()

var month := 1:
	set(value):
		month = value
		stats_changed.emit()

var roster: Array[DiscipleData] = []     # đệ tử còn sống
var fallen: Array[DiscipleData] = []     # đã hy sinh (cho Linh Vị Đường)
var _next_id := 1


func _ready() -> void:
	# Tạm thời: danh sách mẫu. Sau này đệ tử đến từ Chiêu Hiền Đường.
	add_disciple(DiscipleData.create("Lăng Phong", "Kiếm thuật", "Phàm phẩm"))
	add_disciple(DiscipleData.create("Hàn Nguyệt", "Hỏa tu", "Phàm phẩm"))
	add_disciple(DiscipleData.create("Mộ Tuyết", "Kiếm thuật", "Trung phẩm"))
	add_disciple(DiscipleData.create("Thanh Vân", "Hỏa tu", "Trung phẩm"))
	add_disciple(DiscipleData.create("Tiêu Dật", "Kiếm thuật", "Hạ phẩm"))
	add_disciple(DiscipleData.create("Lạc Hà", "Hỏa tu", "Thượng phẩm"))


func advance_month() -> void:
	month += 1


func add_disciple(d: DiscipleData) -> void:
	d.id = _next_id
	_next_id += 1
	roster.append(d)
	roster_changed.emit()


func mark_dead(d: DiscipleData) -> void:
	d.alive = false
	roster.erase(d)
	fallen.append(d)
	roster_changed.emit()


# Đệ tử có thể ra trận: còn sống và không bị Ngoại thương
func get_available() -> Array:
	var out: Array = []
	for d in roster:
		if d.alive and not d.injury:
			out.append(d)
	return out
