class_name SkillData
extends Resource

enum Shape { MELEE, SINGLE, LINE, ARC, POINT, SINGLE_AREA, ARC_AREA, POINT_AREA, SELF, DASH }

@export var id := ""                  # khóa tra cứu, không đổi sau khi đã có file lưu
@export var display_name := ""
@export_multiline var description := ""
@export var icon: Texture2D
@export var vfx: Texture2D
@export var energy_cost := 0
@export var shape: Shape = Shape.SINGLE
@export var range_cells := 1
@export var area_radius := 0
@export_range(0.0, 10.0, 0.05) var damage_ratio := 1.0    # 1.0 = 100% Sức mạnh
@export var hits := 1
@export var knockback := 0
@export var pierce := false           # xuyên mọi mục tiêu trên đường
@export var burn_ratio := 0.0         # sát thương thiêu đốt mỗi lượt (0.1 = 10% Sức mạnh)
@export var burn_turns := 0
@export var required_realm := 0       # chỉ số cảnh giới tối thiểu (0..5)
@export var required_mastery_level := 0   # cấp thành thục tối thiểu (0..4)
@export var special := ""             # hiệu ứng đặc biệt, code xử lý bằng match (ví dụ "fire_wall")
