class_name TongChuWindow
extends Control

signal closed

const INFO_ROW := preload("res://src/view/ui/info_row.tscn")
const TECH_CARD := preload("res://src/view/ui/technique_card.tscn")

const BUILDING_NAMES := {
	"chieu_hien": "Chiêu Hiền Đường", "bach_bao": "Bách Bảo Điện", "tu_linh": "Tụ Linh Đài",
	"dien_vo": "Diễn Võ Trường", "de_tu": "Đệ Tử Viện",
}
const ITEM_NAMES := {
	"tu_khi_dan": "Tụ Khí Đan", "dai_tu_khi_dan": "Đại Tụ Khí Đan",
	"quyen_thanh_thuc": "Quyển Thành Thục", "dot_pha_dan": "Đột Phá Đan",
	"truc_co_dan": "Trúc Cơ Đan",
}

@onready var tabs: TabContainer = %Tabs
@onready var overview_box: VBoxContainer = %OverviewBox
@onready var building_box: VBoxContainer = %BuildingBox
@onready var item_box: VBoxContainer = %ItemBox
@onready var item_empty: Label = %ItemEmpty
@onready var tech_box: VBoxContainer = %TechBox
@onready var tech_empty: Label = %TechEmpty


func _ready() -> void:
	theme = UiTheme.build()                 # một Theme cho cả cửa sổ, con tự kế thừa
	tabs.set_tab_title(0, "Tổng quan")      # tên tab (tránh phải đặt tên node có dấu)
	tabs.set_tab_title(1, "Vật phẩm")
	tabs.set_tab_title(2, "Công pháp")
	visible = false
	GameState.stats_changed.connect(_refresh)
	GameState.buildings_changed.connect(_refresh)
	GameState.roster_changed.connect(_refresh)


func open_window() -> void:
	tabs.current_tab = 0
	_refresh()
	visible = true


func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func _on_close_button_pressed() -> void:
	close()


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and not event.echo \
			and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close()


# ---------- Đổ dữ liệu vào các tab ----------

func _refresh() -> void:
	_fill_overview()
	_fill_buildings()
	_fill_items()
	_fill_techniques()


func _clear(box: Control) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()


# Instantiate khuôn InfoRow, add_child rồi mới setup (để các @onready của khuôn đã sẵn sàng)
func _add_row(box: Control, key: String, value: String) -> void:
	var row := INFO_ROW.instantiate()
	box.add_child(row)
	row.setup(key, value)


func _fill_overview() -> void:
	_clear(overview_box)
	var next_event := int(ceil(GameState.month / 18.0)) * 18
	var event_text := "Đang mở" if next_event == GameState.month \
		else "Còn %d tháng" % (next_event - GameState.month)
	_add_row(overview_box, "Tên tông môn", GameState.sect_name)
	_add_row(overview_box, "Bậc tông môn", "Bậc %d" % GameState.sect_rank)
	_add_row(overview_box, "Trường phái", ", ".join(GameState.sect_schools))
	_add_row(overview_box, "Linh thạch", str(GameState.spirit_stones))
	_add_row(overview_box, "Tháng hiện tại", "Tháng %d" % GameState.month)
	_add_row(overview_box, "Đại Hội Võ Lâm", event_text)
	_add_row(overview_box, "Đệ tử", "%d / %d" % [
		GameState.roster.size(), GameState.disciple_capacity()])
	_add_row(overview_box, "Đệ tử đã hy sinh", str(GameState.fallen.size()))


func _fill_buildings() -> void:
	_clear(building_box)
	for bid in BUILDING_NAMES:
		_add_row(building_box, BUILDING_NAMES[bid], "Cấp %d / %d" % [
			GameState.get_level(bid), GameState.max_building_level()])


func _fill_items() -> void:
	_clear(item_box)
	item_empty.visible = GameState.inventory.is_empty()
	for id in GameState.inventory:
		_add_row(item_box, ITEM_NAMES.get(id, id), "x%d" % int(GameState.inventory[id]))


func _fill_techniques() -> void:
	_clear(tech_box)
	tech_empty.visible = GameState.owned_techniques.is_empty()
	for tid in GameState.owned_techniques:
		var card := TECH_CARD.instantiate()
		tech_box.add_child(card)
		card.setup(tid)
