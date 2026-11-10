class_name Battle
extends Node2D

enum Mode { NONE, MOVE, ATTACK }

signal unit_died(unit: Unit)

@export var level_scene: PackedScene    # màn cần chơi (level_01.tscn ...)

@onready var level_container: Node2D = $LevelContainer

var enemy_types := {
	"yeu_lang": {
		"display_name": "Yêu Lang", "max_health": 70, "strength": 15,
		"move_range": 5, "attack_range": 1,
		"ai_profile": Unit.AIProfile.AGGRESSIVE, "color": Color("#C0392B")},
	"linh_xa": {
		"display_name": "Linh Xà", "max_health": 55, "strength": 20,
		"move_range": 3, "attack_range": 3,
		"ai_profile": Unit.AIProfile.KEEP_DISTANCE, "color": Color("#8E1B1B")},
}
var player_names := ["Lăng Phong", "Hàn Nguyệt", "Mộ Tuyết"]

var move_fill := Color(0.24, 0.43, 0.56, 0.35)
var move_outline := Color(0.24, 0.43, 0.56, 0.9)
var attack_fill := Color(0.75, 0.22, 0.17, 0.35)
var attack_outline := Color(0.75, 0.22, 0.17, 0.9)

var level: Level
var hud: CombatHUD
var ai: EnemyAI
var turn_manager: TurnManager
var unit_selected: Unit = null
var mode: Mode = Mode.NONE
var _session := 0 
var party: Array[DiscipleData] = []

enum Phase { NONE, DEPLOY, COMBAT }

var phase: Phase = Phase.NONE
var deploy_bar: DeployBar
var deploy_zone: Array[Vector2i] = []
var drag_unit: Unit = null
var drag_origin := Vector2i.ZERO
var drag_prev_z := 0

var deploy_fill := Color(0.24, 0.43, 0.56, 0.45)
var deploy_outline := Color(0.24, 0.43, 0.56, 1.0)

func _ready() -> void:
	hud = CombatHUD.new()
	add_child(hud)
	hud.visible = false
	hud.action_selected.connect(_on_hud_action)

	deploy_bar = DeployBar.new()
	add_child(deploy_bar)
	deploy_bar.confirmed.connect(_confirm_deploy)

	if level_scene:                 
		load_level(level_scene)


# ---------- Nạp màn ----------
func start_level(scene: PackedScene, new_party: Array = []) -> void:
	level_scene = scene
	party.clear()
	for d in new_party:
		party.append(d)
	load_level(scene)


func load_level(scene: PackedScene) -> void:
	unload_level()
	level = scene.instantiate() as Level
	level_container.add_child(level)           
	level.unit_died.connect(_on_unit_died)
	_spawn_units()
	_enter_deploy()


func unload_level() -> void:
	_session += 1                  # coroutine của trận cũ thấy session khác sẽ dừng
	phase = Phase.NONE
	drag_unit = null
	unit_selected = null
	mode = Mode.NONE
	turn_manager = null
	ai = null
	if level:
		level_container.remove_child(level)
		level.queue_free()
		level = null
	hud.set_unit(null)
	hud.visible = false
	deploy_bar.visible = false


func _spawn_units() -> void:
	var members: Array[DiscipleData] = []
	members.append_array(party)
	if members.is_empty():     # chạy riêng battle.tscn để thử: dùng đội mẫu
		for n in player_names:
			members.append(DiscipleData.create(n, "Kiếm thuật", "Phàm phẩm"))
	var cells := _initial_cells(members.size())
	for i in mini(cells.size(), members.size()):
		level.spawn_unit(cells[i], Unit.Team.PLAYER, members[i].to_unit_props())
	for s in level.get_enemy_spawns():
		level.spawn_unit(s["cell"], Unit.Team.ENEMY, enemy_types[s["enemy_id"]])


# Vị trí ban đầu: marker trong PlayerSpawns nếu nằm trong vùng xếp quân, thiếu thì lấy
# các ô gần giữa vùng xếp quân
func _initial_cells(count: int) -> Array[Vector2i]:
	var zone := level.get_deploy_cells()
	var out: Array[Vector2i] = []
	for c in level.get_player_spawn_cells():
		if out.size() < count and zone.has(c) and not out.has(c):
			out.append(c)
	var center := Vector2.ZERO
	for c in zone:
		center += Vector2(c)
	center /= maxf(1.0, zone.size())
	var rest := zone.duplicate()
	rest.sort_custom(func(a, b):
		return Vector2(a).distance_squared_to(center) < Vector2(b).distance_squared_to(center))
	for c in rest:
		if out.size() >= count:
			break
		if not out.has(c):
			out.append(c)
	return out


# ---------- Xếp quân ----------
func _enter_deploy() -> void:
	phase = Phase.DEPLOY
	hud.visible = false
	hud.set_unit(null)
	deploy_zone = level.get_deploy_cells()
	level.overlay.show_cells(deploy_zone, deploy_fill, deploy_outline)
	deploy_bar.visible = true


# Bấm Xác nhận: kết thúc xếp quân, bắt đầu trận
func _confirm_deploy() -> void:
	if phase != Phase.DEPLOY:
		return
	if drag_unit:
		_drop_drag()
	deploy_bar.visible = false
	level.overlay.clear()
	level.overlay.clear_highlight()
	hud.visible = true
	phase = Phase.COMBAT

	ai = EnemyAI.new(level)
	turn_manager = TurnManager.new(level)      # phải tạo SAU khi xếp quân xong
	turn_manager.turn_started.connect(_on_turn_started)
	turn_manager.start_battle()


func _mouse_cell() -> Vector2i:
	return level.board.world_to_cell(get_global_mouse_position())


func _start_drag(u: Unit) -> void:
	drag_unit = u
	drag_origin = u.cell
	drag_prev_z = u.z_index
	u.z_index = 50                  # vẽ đè lên các đơn vị khác khi đang kéo
	u.modulate = Color(1, 1, 1, 0.85)
	_update_drag()


func _update_drag() -> void:
	var world := get_global_mouse_position()
	drag_unit.global_position = world
	var cell := level.board.world_to_cell(world)
	var ok := deploy_zone.has(cell)
	level.overlay.show_highlight(cell, Color("#C9A227") if ok else Color("#C0392B"))


func _drop_drag() -> void:
	var u := drag_unit
	drag_unit = null
	u.z_index = drag_prev_z
	u.modulate = Color.WHITE
	level.overlay.clear_highlight()

	var cell := _mouse_cell()
	if not deploy_zone.has(cell) or cell == drag_origin:
		u.move_to(level.board, drag_origin, 0.1)      # trả về chỗ cũ
		return
	var other := level.find_unit_at_cell(cell)        # u.cell vẫn là ô cũ nên không tự trùng
	if other != null and other != u:
		other.move_to(level.board, drag_origin, 0.15)  # đổi chỗ
	u.move_to(level.board, cell, 0.1)


# Theo dõi kéo và thả ở _input để nhận được cả khi thả chuột lên thanh dưới màn hình
func _input(event: InputEvent) -> void:
	if drag_unit == null:
		return
	if event is InputEventMouseMotion:
		_update_drag()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT \
			and not event.pressed:
		_drop_drag()
		get_viewport().set_input_as_handled()


# ---------- Chọn đơn vị và chế độ hành động ----------
func select(unit: Unit) -> void:
	if turn_manager.is_mid_turn:
		return
	if unit_selected:
		unit_selected.set_selected(false)
	unit_selected = unit
	if unit_selected:
		unit_selected.set_selected(true)
	hud.set_unit(unit_selected)
	_set_mode(Mode.NONE)


func _set_mode(new_mode: Mode) -> void:
	mode = new_mode
	match mode:
		Mode.MOVE:
			hud.set_active_action(CombatHUD.Action.MOVE)
		Mode.ATTACK:
			hud.set_active_action(CombatHUD.Action.BASIC_ATTACK)
		_:
			hud.set_active_action(-1)
	_refresh_overlay()


# Tô sáng các ô mà đơn vị đang chọn có thể di chuyển tới
func _refresh_overlay() -> void:
	if unit_selected == null or unit_selected.is_dead:
		level.overlay.clear()
		return
	match mode:
		Mode.MOVE:
			var cells := PathFinding.reachable_cells(
				unit_selected.cell, level.board, unit_selected.move_remain,
				level.get_blocked_cells(unit_selected))
			level.overlay.show_cells(cells, move_fill, move_outline)
		Mode.ATTACK:
			level.overlay.show_cells(level.board.cells_in_range(unit_selected.cell, unit_selected.attack_range), attack_fill, attack_outline)
		_:
			level.overlay.clear()


# ---------- Hành động chọn trên HUD ----------
func _on_hud_action(action_id: int) -> void:
	var unit := unit_selected
	if unit == null or unit.busy or not turn_manager.can_act(unit):
		return
	match action_id:
		CombatHUD.Action.MOVE:
			_set_mode(Mode.NONE if mode == Mode.MOVE else Mode.MOVE)   # bấm lại để hủy
		CombatHUD.Action.BASIC_ATTACK:
			_set_mode(Mode.NONE if mode == Mode.ATTACK else Mode.ATTACK)
		CombatHUD.Action.ENERGIZE:
			_set_mode(Mode.NONE)
			await unit.energize()
			turn_manager.end_turn(unit)
		CombatHUD.Action.WAIT:
			_set_mode(Mode.NONE)
			turn_manager.end_turn(unit)


func _try_move(unit: Unit, cell: Vector2i) -> void:
	var path := PathFinding.find_path(
		unit.cell, cell, level.board, unit.move_remain, level.get_blocked_cells(unit))
	if path.is_empty():
		unit.show_floating_text("Không tới được", Color("#8B9199"))
		return
	level.overlay.clear()
	await unit.move_along(level.board, path)
	turn_manager.take_turn()
	if unit == unit_selected and not unit.is_dead:
		_refresh_overlay()


func in_attack_range(attacker: Unit, target: Unit) -> bool:
	return level.board.hex_distance(attacker.cell, target.cell, attacker.attack_range) <= attacker.attack_range


func _try_attack(attacker: Unit, target: Unit) -> void:
	if not in_attack_range(attacker, target):
		target.show_floating_text("Ngoài tầm", Color("#8B9199"))
		return
	_set_mode(Mode.NONE)
	var session := _session
	await attacker.attack(target)
	if session != _session:
		return
	turn_manager.end_turn(attacker)


# ---------- Lượt và AI ----------
func _on_turn_started(team: Unit.Team) -> void:
	select(null)
	if team == Unit.Team.ENEMY:
		_run_enemy_turn()


func _run_unit_ai(unit: Unit, session: int) -> void:
	var decision := ai.plan(unit)
	var target_cell: Vector2i = decision["cell"]
	if target_cell != unit.cell:
		var path := PathFinding.find_path(
			unit.cell, target_cell, level.board, unit.move_remain, level.get_blocked_cells(unit))
		if not path.is_empty():
			await unit.move_along(level.board, path)
			if session != _session:
				return
	var target: Unit = decision["target"]
	if target != null and not target.is_dead and in_attack_range(unit, target):
		await unit.attack(target)
		if session != _session:
				return
	await get_tree().create_timer(0.25).timeout   # nghỉ ngắn giữa các đơn vị


func _run_enemy_turn() -> void:
	var session := _session
	await get_tree().create_timer(0.3).timeout
	if session != _session or level.count_alive(Unit.Team.PLAYER) == 0:
		return
	for unit in level.get_alive_units(Unit.Team.ENEMY):
		if turn_manager.can_act(unit):
			await _run_unit_ai(unit, session)
			if session != _session:
				return
			turn_manager.end_turn(unit)
			return


func _on_unit_died(unit: Unit) -> void:
	if unit == unit_selected:
		unit_selected = null
	_refresh_overlay()   # kẻ địch chết thì ô bị chặn thay đổi
	turn_manager.remove_unit(unit)
	unit.queue_free()
	if level.count_alive(Unit.Team.ENEMY) == 0:
		print("Chiến thắng!")      # tạm thời, sau này mở màn hình kết quả
	elif level.count_alive(Unit.Team.PLAYER) == 0:
		print("Thất bại!")


func _unhandled_input(event: InputEvent) -> void:
	if level == null:
		return
	
	# Giai đoạn xếp quân: bấm vào đệ tử của mình để bắt đầu kéo
	if phase == Phase.DEPLOY:
		if event is InputEventMouseButton and event.pressed \
				and event.button_index == MOUSE_BUTTON_LEFT:
			var u := level.find_unit_at_cell(_mouse_cell())
			if u and u.team == Unit.Team.PLAYER:
				_start_drag(u)
		return
	
	if phase != Phase.COMBAT or turn_manager == null \
			or turn_manager.current_turn != Unit.Team.PLAYER:
		return
	
	if not (event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT):
		return
	
	var cell := level.board.world_to_cell(get_global_mouse_position())
	var clicked := level.find_unit_at_cell(cell)
	
	# Chưa chọn ai: chỉ chọn được đơn vị của người chơi
	if unit_selected == null:
		if clicked and clicked.team == turn_manager.current_turn and not clicked.is_taken_turn:
			select(clicked)
		return
	
	# Đang di chuyển hoặc tấn công thì bỏ qua thao tác
	if unit_selected.busy:
		return
	
	# Bấm lại chính nó: bỏ chọn
	if clicked == unit_selected:
		select(null)
		return
	
	if clicked:
		if clicked.team == turn_manager.current_turn and not clicked.is_taken_turn:
			select(clicked)                        # đổi sang đơn vị khác của mình
		elif mode == Mode.ATTACK:
			_try_attack(unit_selected, clicked)     # bấm vào kẻ địch: tấn công
		return
	
	# Ô trống: di chuyển
	if level.board.is_walkable(cell) and mode == Mode.MOVE:
		_try_move(unit_selected, cell)
	elif level.board.is_on_board(cell):
		unit_selected.show_floating_text("Ô bị chặn", Color("#8B9199"))
