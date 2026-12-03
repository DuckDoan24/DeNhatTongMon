extends Node

var enemies := {}
var skills := {}
var techniques := {}
var schools := {} 
var items := {}

func _ready() -> void:
	enemies = _load_folder("res://data/enemies")
	skills = _load_folder("res://data/skills")
	techniques = _load_folder("res://data/techniques")
	schools = _load_folder("res://data/schools")
	items = _load_folder("res://data/items")


func enemy(id: String) -> EnemyData:
	return enemies.get(id)


func skill(id: String) -> SkillData:
	return skills.get(id)


func technique(id: String) -> TechniqueData:
	return techniques.get(id)


func school(id: String) -> SchoolData:
	return schools.get(id)


func item(id: String) -> ItemData:
	return items.get(id)


func _load_folder(path: String) -> Dictionary:
	var out := {}
	# list_directory (Godot 4.4+) chạy đúng cả khi xuất game, khác với DirAccess
	for file in ResourceLoader.list_directory(path):
		if file.ends_with("/"):
			continue
		var res := load(path.path_join(file))
		if res == null or not ("id" in res) or res.id == "":
			push_warning("Bỏ qua %s: không phải dữ liệu hợp lệ hoặc thiếu id" % file)
			continue
		if out.has(res.id):
			push_warning("Trùng id '%s' trong %s" % [res.id, path])
		out[res.id] = res
	return out
