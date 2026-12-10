class_name EnemyDiscipleData
extends EnemyData

const QUALITIES := ["Hạ phẩm", "Phàm phẩm", "Trung phẩm", "Thượng phẩm", "Cực phẩm"]
const QUALITY_MULT := {
	"Hạ phẩm": 0.85, "Phàm phẩm": 1.0, "Trung phẩm": 1.15,
	"Thượng phẩm": 1.3, "Cực phẩm": 1.5,
}

const REALM_NAMES := [
	"Luyện Khí Sơ kỳ", "Luyện Khí Trung kỳ", "Luyện Khí Hậu kỳ",
	"Trúc Cơ Sơ kỳ", "Trúc Cơ Trung kỳ", "Trúc Cơ Hậu kỳ",
	"Kim Đan Sơ kỳ", "Kim Đan Trung kỳ", "Kim Đan Hậu kỳ",
	"Nguyên Anh Sơ kỳ", "Nguyên Anh Trung kỳ", "Nguyên Anh Hậu kỳ",
	"Hóa Thần Sơ kỳ", "Hóa Thần Trung kỳ", "Hóa Thần Hậu kỳ",
]

@export var school: SchoolData
@export_enum("Hạ phẩm", "Phàm phẩm", "Trung phẩm", "Thượng phẩm", "Cực phẩm") \
	var quality: String = "Phàm phẩm"
@export var realm_index := 0
@export var max_energy := 50
@export var skills: Array[String] = []

# ---------- Chỉ số ----------
# M(tu vi) = 1,8^(đại cảnh giới đã lên) × 1,1^(tiểu cảnh giới đã lên)
func _realm_multiplier(index: int) -> float:
	return pow(1.8, floori(index / 3.0)) * pow(1.1, index % 3)


# Chỉ số = Base × T(tư chất) × M(tu vi) × C(hệ phái). Base: Máu 100, Sức mạnh 25, Linh lực 50.
func _recompute_stats() -> void:
	var t: float = QUALITY_MULT[quality]
	var m := _realm_multiplier(realm_index)
	var hp_c := school.hp_mul
	var atk_c := school.atk_mul
	var en_c := school.en_mul
	move_range = school.move_range
	attack_range = school.atk_range
	max_health = roundi(100 * t * m * hp_c)
	strength = roundi(25 * t * m * atk_c)
	max_energy = roundi(50 * t * m * en_c)


# Thuộc tính đặt cho Unit khi spawn (khóa trùng tên biến của Unit)
func to_unit_props() -> Dictionary:
	_recompute_stats()
	return {
		"display_name": display_name,
		"max_health": max_health,
		"strength": strength,
		"max_energy": max_energy,
		"move_range": move_range,
		"attack_range": attack_range,
		"ai_profile": ai_profile,
		"skills": skills,
		"color": color,
		"avatar": school.avatar,
		"sprite_texture": school.sprite,
		"sfx_name": school.sfx_name,
	}
