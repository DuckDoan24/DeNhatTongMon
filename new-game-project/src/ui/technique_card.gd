extends PanelContainer

const INFO_ROW := preload("res://src/view/ui/info_row.tscn")

@onready var title_label: Label = %TitleLabel
@onready var school_label: Label = %SchoolLabel
@onready var skills_box: VBoxContainer = %SkillsBox


func setup(tech_id: String) -> void:
	title_label.text = Db.technique(tech_id).display_name
	school_label.text = "Hệ phái: %s" % Db.technique(tech_id).school
	for c in skills_box.get_children():
		c.queue_free()
	var skills := Db.technique(tech_id).skills
	for i in skills.size():
		var s: SkillData = skills[i]
		var row := INFO_ROW.instantiate()
		skills_box.add_child(row)          # add_child TRƯỚC, rồi mới setup
		row.setup("%d. %s  (Linh lực %d)" % [i + 1, s.display_name, s.energy_cost],
			"%s · %s" % [DiscipleData.REALM_NAMES[s.required_realm], TechniqueData.LEVEL_NAMES[i]])
