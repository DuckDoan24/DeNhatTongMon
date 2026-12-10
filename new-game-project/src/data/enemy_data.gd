class_name EnemyData
extends Resource

@export var id := ""
@export var display_name := ""
@export var max_health := 100
@export var strength := 25
@export var move_range := 5
@export var attack_range := 1
@export var ai_profile: Unit.AIProfile = Unit.AIProfile.AGGRESSIVE
@export var color := Color("#C0392B")
@export var avatar: Texture2D
@export var sprite: Texture2D

# Thuộc tính đặt cho Unit khi spawn (khóa trùng tên biến của Unit)
func to_unit_props() -> Dictionary:
	return {
		"display_name": display_name,
		"max_health": max_health,
		"strength": strength,
		"move_range": move_range,
		"attack_range": attack_range,
		"ai_profile": ai_profile,
		"color": color,
		"avatar": avatar,
		"sprite_texture": sprite,
		"sfx_name": "monster"
	}
