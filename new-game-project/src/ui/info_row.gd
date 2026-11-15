extends HBoxContainer

@onready var key_label: Label = %KeyLabel
@onready var value_label: Label = %ValueLabel


func setup(key: String, value: String) -> void:
	key_label.text = key
	value_label.text = value
