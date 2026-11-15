class_name TechniqueData
extends Resource

const LEVEL_NAMES := ["Nhập môn", "Tinh thông", "Tiểu thành", "Đại thành", "Viên mãn"]
const MASTERY_THRESHOLDS := [0, 200, 500, 950, 1625]

@export var id := ""
@export var display_name := ""
@export var short_name := ""                       # hiện trong ô vuông nhỏ (ví dụ "Thanh\nPhong")
@export_enum("Kiếm thuật", "Hỏa tu") var school := "Kiếm thuật"
@export var skills: Array[SkillData] = []          # 5 kỹ năng, theo thứ tự cấp thành thục
@export var base_price := 350


func level_index(points: int) -> int:
	var idx := 0
	for i in MASTERY_THRESHOLDS.size():
		if points >= MASTERY_THRESHOLDS[i]:
			idx = i
	return idx


func level_name(points: int) -> String:
	return LEVEL_NAMES[level_index(points)]


# Kỹ năng đã mở: phải đủ cả cảnh giới lẫn cấp thành thục (đúng GDD)
func unlocked_skills(mastery_points: int, realm_index: int) -> Array[SkillData]:
	var out: Array[SkillData] = []
	for s in skills:
		if realm_index >= s.required_realm and level_index(mastery_points) >= s.required_mastery_level:
			out.append(s)
	return out
