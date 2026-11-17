extends Node

# Gán 5 scene màn chơi trong Inspector (level_01.tscn ... level_05.tscn)
@export var levels: Array[PackedScene] = []
@export var level_names: PackedStringArray = PackedStringArray([
	"Bí Cảnh 1: Rừng Mê",
	"Bí Cảnh 2: Cửa Cốc",
	"Đại Hội: Tứ kết",
	"Đại Hội: Bán kết",
	"Đại Hội: Chung kết",
])

enum Screen { START, SECT, LEVELS, TEAM, BATTLE }

@onready var battle: Battle = $Battle
@onready var menu: MainMenu = $MainMenu       # menu chọn màn (tạm, để thử nghiệm Battle)

var start_menu: StartMenu
var sect: SectScreen
var team_select: TeamSelect
var pending_index := -1         # màn đang chờ xác nhận đội hình
var screen: Screen = Screen.START


func _ready() -> void:
	menu.setup(level_names, levels)
	menu.level_chosen.connect(_on_level_chosen)
	
	sect = SectScreen.new()
	add_child(sect)
	sect.level_menu_requested.connect(func(): _show_screen(Screen.LEVELS))
	sect.tournament_fight_requested.connect(func(round_index: int): _on_level_chosen(2 + round_index))
	
	start_menu = StartMenu.new()
	add_child(start_menu)
	start_menu.start_pressed.connect(func(): _show_screen(Screen.SECT))
	
	team_select = TeamSelect.new()
	add_child(team_select)
	team_select.confirmed.connect(_on_team_confirmed)
	team_select.cancelled.connect(func(): _show_screen(Screen.LEVELS))
	
	_show_screen(Screen.START)


func _show_screen(s: Screen) -> void:
	screen = s
	if s != Screen.BATTLE:
		battle.unload_level()
	start_menu.visible = s == Screen.START
	menu.visible = s == Screen.LEVELS
	if s == Screen.SECT:
		sect.open_screen()
	else:
		sect.close_screen()
	if s == Screen.TEAM:
		team_select.open(level_names[pending_index], GameState.get_available())
	else:
		team_select.close()


func _on_level_chosen(index: int) -> void:
	pending_index = index
	_show_screen(Screen.TEAM)


func _on_team_confirmed(party: Array) -> void:
	_show_screen(Screen.BATTLE)
	battle.start_level(levels[pending_index], party)


# Esc: menu chọn màn -> về Tông môn; trong trận -> bỏ trận về menu chọn màn.
# (Cửa sổ công trình và cửa sổ chọn đội tự xử lý Esc của chúng.)
func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo \
			and event.keycode == KEY_ESCAPE):
		return
	match screen:
		Screen.LEVELS:
			_show_screen(Screen.SECT)
		Screen.BATTLE:
			_show_screen(Screen.LEVELS)
