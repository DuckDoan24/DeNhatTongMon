class_name ItemData
extends Resource

enum Use {TU_VI, MASTERY, BREAKTHROUGH}

@export var id := ""
@export var name := ""
@export var short:= ""
@export var price: int
@export var use: Use
@export var value: int
@export var desc:= ""
@export var icon: Texture2D
