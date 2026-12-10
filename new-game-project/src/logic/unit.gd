class_name Unit
extends Node2D

signal died(unit: Unit)

enum Team { PLAYER, ENEMY }
enum AIProfile { NONE, AGGRESSIVE, KEEP_DISTANCE }

# Đánh thường = 85% Sức mạnh (chỉnh lại theo GDD nếu khác)
const BASIC_ATTACK_RATIO := 0.85
const ENERGIZE_RATIO := 0.25

@export var team: Team = Team.PLAYER
@export var radius := 25
@export var color := Color("#3E6D8E")   # lam thép (Kiếm thuật)
@export var max_health := 100
@export var attack_range := 1           # số ô: Kiếm thuật 1, Hỏa tu 4
@export var move_range := 5             # Bước di chuyển: Kiếm thuật 5, Hỏa tu 3
@export var ai_profile: AIProfile = AIProfile.NONE
@export var display_name := "Đệ tử"
@export var avatar: Texture2D           
@export var max_energy := 50

var sprite_texture: Texture2D
var sprite_height := 96.0       
var sprite: Sprite2D
var _half_h := 25.0
var foot_offset := Vector2(0, 20)

var sfx_name := ""

var data: DiscipleData = null

var skills: Array[String] = [] # Id các skill unit sở hữu

var cell := Vector2i.ZERO
var unit_class = null
var quality = null
var exp_point := 0
var exp_level = null
var mastery_point = {}
var health := 100
var energy := 0
var strength := 25
var move_remain := move_range

var burn_damage := 0
var burn_turns := 0

var is_dead := false
var busy := false        # đang di chuyển hoặc tấn công
var selected := false

# Khi đơn vị hết lượt thì mờ đi; sang vòng mới thì sáng lại và được di chuyển lại
var is_taken_turn := false:
	set(value):
		is_taken_turn = value
		if not is_dead:
			modulate = Color(0.6, 0.6, 0.6) if value else Color.WHITE

var _move_tween: Tween


func _ready() -> void:
	health = max_health
	energy = max_energy
	_setup_sprite()


func _setup_sprite() -> void:
	if sprite_texture == null:
		return
	sprite = Sprite2D.new()
	sprite.texture = sprite_texture
	var s := sprite_height / sprite_texture.get_height()
	sprite.scale = Vector2(s, s)
	sprite.offset = Vector2(0, -sprite_texture.get_height() / 2.0)  # đáy ảnh = gốc của sprite
	sprite.position = foot_offset                                   # đặt chân lên ô
	add_child(sprite)
	if team == Team.ENEMY:
		sprite.flip_h = true


func _top() -> float:
	return sprite_height - foot_offset.y if sprite else float(radius)


func _draw() -> void:
	if sprite == null:
		draw_circle(Vector2.ZERO, radius, color)
		draw_arc(Vector2.ZERO, radius, 0.0, TAU, 32, Color("#1E1E24"), 3.0)
		if selected:
			draw_arc(Vector2.ZERO, radius + 6, 0.0, TAU, 32, Color("#C9A227"), 3.0)
	else:
		draw_set_transform(foot_offset, 0.0, Vector2(1.0, 0.35))
		draw_circle(Vector2.ZERO, 30.0, Color(0, 0, 0, 0.25))
		if selected:
			draw_arc(Vector2.ZERO, 36.0, 0.0, TAU, 32, Color("#C9A227"), 3.0)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if burn_turns > 0:
		var t := _top()
		draw_circle(Vector2(t * 0.35, -t * 0.7), 7.0, Color("#E0782B"))
	_draw_health_bar()


func _draw_health_bar() -> void:
	var w := 50.0
	var h := 6.0
	var pos := Vector2(-w / 2.0, -_top() - 16.0)
	draw_rect(Rect2(pos, Vector2(w, h)), Color("#1E1E24"))
	var ratio := float(health) / float(max_health)
	if team == Team.PLAYER:
		draw_rect(Rect2(pos, Vector2(w * ratio, h)), Color("#2F8F7B"))
	else:
		draw_rect(Rect2(pos, Vector2(w * ratio, h)), Color("#C0392B"))


func set_selected(value: bool) -> void:
	selected = value
	queue_redraw()


func new_round_reset():
	is_taken_turn = false
	move_remain = move_range


# ---------- Di chuyển ----------
func face_towards(world_pos: Vector2) -> void:
	if sprite and absf(world_pos.x - global_position.x) > 1.0:
		sprite.flip_h = world_pos.x < global_position.x


# Đặt đơn vị vào một ô (tức thì)
func place(board: HexMap, new_cell: Vector2i) -> void:
	cell = new_cell
	global_position = board.cell_to_world(new_cell)


func move_to(board: HexMap, goal: Vector2i, step_time := 0.12) -> void:
	var target := board.cell_to_world(goal)
	if goal == cell and global_position.is_equal_approx(target):
		return
	busy = true
	if _move_tween:
		_move_tween.kill()
	_move_tween = create_tween()
	_move_tween.tween_property(self, "global_position", board.cell_to_world(goal), step_time)
	cell = goal
	await _move_tween.finished
	busy = false


func move_along(board: HexMap, path: Array[Vector2i], step_time := 0.12) -> void:
	if path.is_empty() or busy or is_dead:
		return
	move_remain -= path.size()
	busy = true
	if _move_tween:
		_move_tween.kill()
	_move_tween = create_tween()
	for c in path:
		var wp := board.cell_to_world(c)
		_move_tween.tween_callback(face_towards.bind(wp))
		_move_tween.tween_property(self, "global_position", board.cell_to_world(c), step_time)
	cell = path[-1]
	await _move_tween.finished
	busy = false


# ---------- Chiến đấu ----------

func get_attack_damage() -> int:
	return maxi(1, roundi(strength * BASIC_ATTACK_RATIO))


func attack(target: Unit) -> void:
	if busy or is_dead or target.is_dead:
		return
	busy = true
	var origin := global_position
	var dir := (target.global_position - origin).normalized()
	var t := create_tween()
	t.tween_property(self, "global_position", origin + dir * 22.0, 0.08) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_callback(target.take_damage.bind(get_attack_damage()))
	t.tween_property(self, "global_position", origin, 0.12) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await t.finished
	busy = false


func take_damage(amount: int) -> void:
	if is_dead:
		return
	health = maxi(health - amount, 0)
	queue_redraw()
	show_floating_text(str(amount), Color("#C0392B"))
	if health <= 0:
		die()
	else:
		_flash_hit()


func _flash_hit() -> void:
	modulate = Color(1.0, 0.45, 0.45)
	create_tween().tween_property(self, "modulate", Color.WHITE, 0.2)


func get_energize_amount() -> int:
	return roundi(max_energy * ENERGIZE_RATIO)


func energize() -> void:
	if busy or is_dead:
		return
	busy = true
	var amount := mini(get_energize_amount(), max_energy - energy)
	energy += amount
	show_floating_text("+%d LL" % amount, Color("#3E6D8E"))
	var t := create_tween()
	t.tween_property(self, "scale", Vector2(1.15, 1.15), 0.12)
	t.tween_property(self, "scale", Vector2.ONE, 0.12)
	await t.finished
	busy = false


func spend_energy(amount: int) -> void:
	energy = maxi(0, energy - amount)


# Lao ra rồi lùi về, không gây sát thương (hoạt ảnh tung chiêu cận chiến)
func lunge(world_target: Vector2, distance := 22.0) -> void:
	if is_dead:
		return
	var origin := global_position
	var dir := (world_target - origin).normalized()
	var t := create_tween()
	t.tween_property(self, "global_position", origin + dir * distance, 0.08) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(self, "global_position", origin, 0.12) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await t.finished


# Thiêu đốt: không cộng dồn, lấy sát thương cao hơn và thời gian dài hơn
func apply_burn(dmg: int, turns: int) -> void:
	burn_damage = maxi(burn_damage, dmg)
	burn_turns = maxi(burn_turns, turns)
	show_floating_text("Thiêu đốt", Color("#E0782B"))
	queue_redraw()


# Gọi mỗi đầu vòng
func tick_burn() -> void:
	if burn_turns <= 0 or is_dead:
		return
	take_damage(burn_damage)
	burn_turns -= 1
	if burn_turns <= 0:
		burn_damage = 0
	queue_redraw()


# ---------- Hiệu ứng tiêu diệt ----------
func die() -> void:
	if is_dead:
		return
	is_dead = true
	busy = true
	selected = false
	died.emit(self)
	_spawn_death_burst()

	var t := create_tween().set_parallel(true)
	# Pha 1: đỏ lên và phình nhẹ
	t.tween_property(self, "scale", Vector2(1.25, 1.25), 0.08)
	t.tween_property(self, "modulate", Color(1.0, 0.3, 0.3), 0.08)
	# Pha 2: xoay, thu nhỏ, mờ dần
	t.chain().tween_property(self, "scale", Vector2.ZERO, 0.3).set_ease(Tween.EASE_IN)
	t.tween_property(self, "modulate:a", 0.0, 0.3)
	t.tween_property(self, "rotation", 0.8, 0.3)
	t.chain().tween_callback(queue_free)


func _spawn_death_burst() -> void:
	var p := CPUParticles2D.new()
	p.one_shot = true
	p.emitting = false
	p.amount = 16
	p.lifetime = 0.5
	p.explosiveness = 1.0
	p.spread = 180.0
	p.gravity = Vector2.ZERO
	p.initial_velocity_min = 90.0
	p.initial_velocity_max = 190.0
	p.scale_amount_min = 4.0
	p.scale_amount_max = 8.0
	p.color = color
	p.z_index = 5
	get_parent().add_child(p)
	p.global_position = global_position + Vector2(0, -_top() * 0.5)
	p.emitting = true
	get_tree().create_timer(1.0).timeout.connect(p.queue_free)


# ---------- Chữ nổi (số sát thương, thông báo) ----------

func show_floating_text(text: String, text_color: Color) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 22)
	label.add_theme_color_override("font_color", text_color)
	label.add_theme_color_override("font_outline_color", Color("#1E1E24"))
	label.add_theme_constant_override("outline_size", 4)
	label.z_index = 10
	get_parent().add_child(label)
	label.global_position = global_position + Vector2(-16, -_top() - 36)
	var t := label.create_tween().set_parallel(true)
	t.tween_property(label, "global_position:y", label.global_position.y - 40.0, 0.7)
	t.tween_property(label, "modulate:a", 0.0, 0.7)
	t.chain().tween_callback(label.queue_free)


# ---------- SFX ----------
func play_sfx() -> void:
	AudioManager.play_sfx(sfx_name)
