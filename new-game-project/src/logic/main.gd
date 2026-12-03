class_name Main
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

enum Screen { START, SECT, LEVELS, TEAM, BATTLE, CREATE }

@onready var battle: Battle = $Battle

var start_menu: StartMenu
var create_screen: CreateSectScreen
var sect: SectScreen
var team_select: TeamSelect
var pause_window: PauseWindow
#Fix: đang sử dụng index để đánh dấu các màn combat (0..4: bicanh_01..daihoi_ck), sửa lại thành mode
var pending_index := -1         # màn đang chờ xác nhận đội hình
var screen: Screen = Screen.START
var fall_disciples: Array[DiscipleData] = []

func _ready() -> void:
	GameState.tournament_end.connect(_on_tournament_end)
	
	sect = SectScreen.new()
	add_child(sect)
	sect.tournament_fight_requested.connect(func(round_index: int): _on_level_chosen(2 + round_index))
	
	start_menu = StartMenu.new()
	add_child(start_menu)
	start_menu.start_pressed.connect(_on_new_game)
	start_menu.save_loaded.connect(_on_save_loaded)
	
	create_screen = CreateSectScreen.new()
	add_child(create_screen)
	create_screen.confirmed.connect(_on_sect_created)
	create_screen.cancelled.connect(func(): _show_screen(Screen.START))
	
	# Cửa sổ tạm dừng (Esc): đặt ở lớp cao để phủ lên mọi màn hình
	var pause_layer := CanvasLayer.new()
	pause_layer.layer = 30
	add_child(pause_layer)
	pause_window = PauseWindow.new()
	pause_layer.add_child(pause_window)
	pause_window.save_requested.connect(func(): sect.open_save_window())
	pause_window.main_menu_requested.connect(_on_main_menu_requested)
	pause_window.surrender_requested.connect(_on_surrender_requested)
	
	team_select = TeamSelect.new()
	add_child(team_select)
	team_select.confirmed.connect(_on_team_confirmed)
	
	sect.dungeon_level_requested.connect(_on_level_chosen)
	battle.player_unit_died.connect(_mark_fall_disciple)
	battle.battle_finished.connect(_on_battle_finished)
	team_select.cancelled.connect(func(): _show_screen(Screen.SECT))
	
	TutorialManager.bind(self, sect, battle)
	NetworkService.auth_changed.connect(_on_auth_changed)
	NetworkService.session_expired.connect(_on_session_expired)
	_show_screen(Screen.START)
	_validate_session_in_background()


func _show_screen(s: Screen) -> void:
	screen = s
	if pause_window != null and pause_window.visible:
		pause_window.close()
	SaveService.autosave_enabled = (s == Screen.SECT)     # chỉ tự lưu ở màn Tông môn
	if s != Screen.BATTLE:
		battle.unload_level()
	start_menu.visible = s == Screen.START
	if s == Screen.CREATE:
		create_screen.open()
	else:
		create_screen.close()
	if s == Screen.START:
		_sync_owner()                 # chọn thư mục bản lưu theo tài khoản trước khi vẽ menu
		start_menu.refresh()
	if s == Screen.SECT:
		sect.open_screen()
	else:
		sect.close_screen()
	if s == Screen.TEAM:
		var is_dungeon := pending_index <= 1          # chỉ số 0, 1 là Bí Cảnh; 2..4 là Đại Hội
		var pool := GameState.get_free_disciples() if is_dungeon else GameState.get_available()
		var can_auto := is_dungeon and GameState.dungeon_cleared[pending_index]
		team_select.open(level_names[pending_index], pool, is_dungeon, can_auto)
	else:
		team_select.close()


func _on_new_game() -> void:
	_show_screen(Screen.CREATE)            # tạo tông môn trước, rồi hỏi có làm hướng dẫn không


func _on_sect_created(sect_name: String, schools: Array, with_tutorial: bool) -> void:
	GameState.new_game(sect_name, schools, with_tutorial)     # hướng dẫn tự bắt đầu ở màn Tông Môn
	fall_disciples.clear()
	pending_index = -1
	_show_screen(Screen.SECT)
	SaveService.autosave()


func _on_save_loaded() -> void:
	var from_backup := SaveService.last_load_from_backup
	fall_disciples.clear()
	pending_index = -1
	_show_screen(Screen.SECT)
	if from_backup:
		sect.show_message("Đã khôi phục bản lưu",
			"Bản lưu chính bị hỏng, game đã tải từ bản dự phòng (lần lưu trước đó).")


func _on_main_menu_requested() -> void:
	SaveService.autosave()                             # lưu rồi mới về menu
	_show_screen(Screen.START)


# ---------- Tài khoản ----------
# Mỗi tài khoản có thư mục bản lưu riêng (user://saves/u<id>/), khách dùng user://saves/guest/.
# Chỉ đổi thư mục khi đang ở menu chính, để ván đang chơi không bị chuyển bản lưu giữa chừng.
func _sync_owner() -> void:
	var owner_id := "guest"
	if NetworkService.is_logged_in():
		owner_id = "u%d" % NetworkService.user_id
	SaveService.set_owner_id(owner_id)


func _on_auth_changed(_logged_in: bool) -> void:
	if screen == Screen.START:
		_sync_owner()
		start_menu.refresh()


func _on_session_expired() -> void:
	if screen == Screen.START:
		start_menu.show_notice("Phiên đăng nhập đã hết hạn. Hãy đăng nhập lại.")
	elif screen == Screen.SECT:
		sect.show_message("Phiên đăng nhập hết hạn",
			"Game vẫn được lưu trên máy này. Hãy đăng nhập lại ở menu chính để tiếp tục dùng tài khoản.")


# Mở game với phiên đã lưu: hỏi máy chủ token còn dùng được không. Offline thì giữ nguyên.
func _validate_session_in_background() -> void:
	if NetworkService.is_logged_in():
		await NetworkService.validate_session()


func _on_level_chosen(index: int) -> void:
	pending_index = index
	_show_screen(Screen.TEAM)


func _on_team_confirmed(party: Array, auto: bool) -> void:
	var is_dungeon := pending_index <= 1
	if is_dungeon:
		GameState.mark_dungeon_party(party)           # đệ tử bận cho tới khi sang tháng
	if auto and is_dungeon:
		var r := GameState.resolve_auto_dungeon(pending_index)
		_show_screen(Screen.SECT)
		sect.show_message("Tự động chiến đấu",
			"Cả đội đã vượt qua %s.\nNhận được %d Linh thạch.\nCác đệ tử tham gia nghỉ ngơi cho tới hết tháng này." % [
				level_names[pending_index], r["reward"]])
		SaveService.autosave()
		return
	_show_screen(Screen.BATTLE)
	battle.start_level(levels[pending_index], party)


func _mark_fall_disciple(d: DiscipleData):
	fall_disciples.append(d)


func _on_battle_finished(won: bool) -> void:
	if screen != Screen.BATTLE:
		return
	var index := pending_index
	await get_tree().create_timer(1.2).timeout         # chờ hiệu ứng tiêu diệt kết thúc
	if screen != Screen.BATTLE:
		return                                         # người chơi đã đầu hàng trong lúc chờ
	_apply_battle_result(index, won, false)


# Đầu hàng từ cửa sổ tạm dừng (Esc): tính là thua trận. Đệ tử còn sống trở về an toàn,
# đệ tử đã gục trong trận vẫn chịu hậu quả như bình thường.
func _on_surrender_requested() -> void:
	if screen != Screen.BATTLE:
		return
	_apply_battle_result(pending_index, false, true)


func _apply_battle_result(index: int, won: bool, surrendered: bool) -> void:
	_show_screen(Screen.SECT)
	if index <= 1:                                     # Bí Cảnh
		if won:
			var r := GameState.report_dungeon_victory(index)
			var text := "Nhận được %d Linh thạch." % r["reward"]
			if r["first"]:
				text += "\nĐã mở khóa chế độ đánh tự động cho cấp độ này."
			if r["unlocked_next"]:
				text += "\nĐã mở khóa cấp độ %d." % (index + 2)
			sect.show_message("Chiến thắng", text)
		elif surrendered:
			var text := "Cả đội đã rút khỏi trận. Đệ tử còn sống trở về an toàn."
			if not fall_disciples.is_empty():
				text += "\nĐệ tử đã hy sinh trong Bí Cảnh sẽ không trở lại."
			sect.show_message("Đầu hàng", text)
		else:
			sect.show_message("Thất bại", "Cả đội đã gục ngã. Đệ tử hy sinh trong Bí Cảnh sẽ không trở lại.")
		for d in fall_disciples:
			GameState.on_disciple_fall(d, "bi_canh")
	else:          
		sect.open_tournament()                                    # Đại Hội
		GameState.report_tournament_match(won)
		for d in fall_disciples:
			GameState.on_disciple_fall(d, "dai_hoi")
	fall_disciples.clear()
	SaveService.autosave()                             # lưu sau khi đã áp dụng kết quả trận


func _on_tournament_end(result: int) -> void:
	sect.close_tournament()
	if result == 0:
		sect.show_message("Thất bại", "Tông môn của bạn đã bị loại ngay vòng đầu tiên. Tông môn đã bị giáng 1 bậc")
	elif result == 3:
		sect.show_message("Chiến thắng", "Tông môn của bạn đã vô địch Đại Hội Võ Lâm. Tông môn đã được thăng 1 bậc.")
	else:
		sect.show_message("Thất bại", "Tông môn đã bị loại khỏi Đại Hội Võ Lâm")


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo \
			and event.keycode == KEY_ESCAPE):
		return
	match screen:
		Screen.LEVELS:
			_show_screen(Screen.SECT)
		Screen.SECT:
			pause_window.open_for(PauseWindow.Mode.SECT)
		Screen.BATTLE:
			pause_window.open_for(PauseWindow.Mode.BATTLE)
