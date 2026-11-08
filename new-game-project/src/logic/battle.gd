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


func _ready() -> void:
	hud = CombatHUD.new()
	add_child(hud)
	hud.action_selected.connect(_on_hud_action)
	if level_scene:
		load_level(level_scene)


# ---------- Nạp màn ----------
func load_level(scene: PackedScene) -> void:
	if level:
		level.queue_free()
	level = scene.instantiate() as Level
	level_container.add_child(level)           # _ready của Level chạy ngay tại đây
	level.unit_died.connect(_on_unit_died)

	_spawn_units()

	ai = EnemyAI.new(level)
	turn_manager = TurnManager.new(level)      # phải tạo SAU khi spawn xong
	turn_manager.turn_started.connect(_on_turn_started)
	turn_manager.start_battle()


func _spawn_units() -> void:
	var cells := level.get_player_spawn_cells()
	for i in range(cells.size()):
		level.spawn_unit(cells[i], Unit.Team.PLAYER, {"display_name": player_names[i]})
	for s in level.get_enemy_spawns():
		level.spawn_unit(s["cell"], Unit.Team.ENEMY, enemy_types[s["enemy_id"]])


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
			if unit.has_moved:
				return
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
	attacker.attack(target)
	turn_manager.end_turn(attacker)


# ---------- Lượt và AI ----------
func _on_turn_started(team: Unit.Team) -> void:
	select(null)
	if team == Unit.Team.ENEMY:
		_run_enemy_turn()


func _run_unit_ai(unit: Unit) -> void:
	var decision := ai.plan(unit)
	var target_cell: Vector2i = decision["cell"]
	if target_cell != unit.cell:
		var path := PathFinding.find_path(
			unit.cell, target_cell, level.board, unit.move_remain, level.get_blocked_cells(unit))
		if not path.is_empty():
			await unit.move_along(level.board, path)
	var target: Unit = decision["target"]
	if target != null and not target.is_dead and in_attack_range(unit, target):
		await unit.attack(target)
	await get_tree().create_timer(0.25).timeout   # nghỉ ngắn giữa các đơn vị


func _run_enemy_turn() -> void:
	await get_tree().create_timer(0.3).timeout
	if level.count_alive(Unit.Team.PLAYER) == 0:
		return
	for unit in level.get_alive_units(Unit.Team.ENEMY):
		if turn_manager.can_act(unit):
			await _run_unit_ai(unit)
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
