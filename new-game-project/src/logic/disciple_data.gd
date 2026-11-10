class_name DiscipleData
extends Resource

# Hệ số tư chất áp lên Máu, Sức mạnh, Linh lực
const QUALITY_MULT := {
	"Hạ phẩm": 0.85, "Phàm phẩm": 1.0, "Trung phẩm": 1.15,
	"Thượng phẩm": 1.3, "Cực phẩm": 1.5,
}

@export var display_name := "Đệ tử"
@export_enum("Kiếm thuật", "Hỏa tu") var school: String = "Kiếm thuật"
@export_enum("Hạ phẩm", "Phàm phẩm", "Trung phẩm", "Thượng phẩm", "Cực phẩm") \
	var quality: String = "Phàm phẩm"
@export var max_health := 100
@export var strength := 25
@export var max_energy := 50
@export var move_range := 5
@export var attack_range := 1
@export var color := Color("#3E6D8E")
@export var avatar: Texture2D
var id: int
var alive: bool = true
var injury: bool = false

# Tạo đệ tử từ hệ phái và tư chất. Cơ sở: Máu 100, Sức mạnh 25, Linh lực 50.
# Kiếm thuật: x1,0 x1,0 x1,0, MOV 5, tầm 1.  Hỏa tu: x0,8 x1,1 x1,1, MOV 3, tầm 4.
# (Chỉnh các hệ số này theo GDD nếu khác.)
static func create(p_name: String, p_school: String, p_quality: String) -> DiscipleData:
	var d := DiscipleData.new()
	d.display_name = p_name
	d.school = p_school
	d.quality = p_quality
	var t: float = QUALITY_MULT[p_quality]
	if p_school == "Hỏa tu":
		d.max_health = roundi(100 * 0.8 * t)
		d.strength = roundi(25 * 1.1 * t)
		d.max_energy = roundi(50 * 1.1 * t)
		d.move_range = 3
		d.attack_range = 4
		d.color = Color("#E0782B")     # cam, tạm thời, để khác màu kẻ địch (đỏ)
	else:
		d.max_health = roundi(100 * t)
		d.strength = roundi(25 * t)
		d.max_energy = roundi(50 * t)
		d.move_range = 5
		d.attack_range = 1
		d.color = Color("#3E6D8E")     # lam thép
	return d


# Thuộc tính đặt cho Unit khi spawn (khóa trùng tên biến của Unit)
func to_unit_props() -> Dictionary:
	return {
		"display_name": display_name,
		"max_health": max_health,
		"strength": strength,
		"max_energy": max_energy,
		"move_range": move_range,
		"attack_range": attack_range,
		"color": color,
		"avatar": avatar,
	}
