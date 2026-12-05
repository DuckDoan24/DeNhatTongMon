class_name SkillRunner
extends RefCounted

const HIT_GAP := 0.2              # nghỉ giữa các đòn của kỹ năng nhiều lần đánh
const COLLISION_RATIO := 0.05     # sát thương va chạm = 5% Máu tối đa × số ô không đẩy được
const VFX_LIFT := Vector2(0, -40) # nâng điểm bắn/đích lên ngang thân nhân vật (gốc Unit nằm ở chân)
const VFX_Z := 20

var level          # node Level: board, ground_effects, find_unit_at_cell, add_fire_tile, on_unit_moved

var board: HexMap:
	get:
		return level.board


func _init(p_level) -> void:
	level = p_level


# "splash:0.4,fire_wall" -> {"splash": 0.4, "fire_wall": 1.0}
static func parse_special(text: String) -> Dictionary:
	var out := {}
	for token in text.split(",", false):
		var parts := token.strip_edges().split(":")
		if parts[0] == "":
			continue
		out[parts[0]] = float(parts[1]) if parts.size() > 1 else 1.0
	return out


# ---------- Hình học lưới (không phụ thuộc kiểu lưới của TileSet) ----------

func _vec(a: Vector2i, b: Vector2i) -> Vector2:
	return board.cell_to_world(b) - board.cell_to_world(a)


# Một trong 6 hướng (vector tới ô kề) gần nhất với hướng từ `from` tới `to`
func direction_vector(from: Vector2i, to: Vector2i) -> Vector2:
	var want := _vec(from, to)
	if want == Vector2.ZERO:
		return Vector2.ZERO
	var best := Vector2.ZERO
	var best_dot := -INF
	for n in board.get_surrounding_cells(from):
		var v := _vec(from, n)
		var d := v.normalized().dot(want.normalized())
		if d > best_dot:
			best_dot = d
			best = v
	return best


# Ô kề của `cell` theo hướng `dir`
func _step_dir(cell: Vector2i, dir: Vector2) -> Vector2i:
	var best := cell
	var best_dot := -INF
	for n in board.get_surrounding_cells(cell):
		var d := _vec(cell, n).normalized().dot(dir.normalized())
		if d > best_dot:
			best_dot = d
			best = n
	return best


# Các ô trên đường thẳng từ `from`, dài tối đa `length`; dừng ở ô bị chặn hoặc biên bản đồ
func line_cells(from: Vector2i, dir: Vector2, length: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if dir == Vector2.ZERO:
		return out
	var c := from
	for i in length:
		c = _step_dir(c, dir)
		if not board.is_walkable(c):
			break
		out.append(c)
	return out


func _disc(center: Vector2i, radius: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = [center]
	if radius > 0:
		out.append_array(board.cells_in_range(center, radius))
	return out


# Kỹ năng có hiệu ứng lan quanh ô đích khi chạm mục tiêu
static func is_area_shape(shape: int) -> bool:
	return shape == SkillData.Shape.SINGLE_AREA \
		or shape == SkillData.Shape.ARC_AREA \
		or shape == SkillData.Shape.POINT_AREA


# Các ô nằm giữa `from` và `to` (không tính hai đầu), đi từng bước về phía `to`
func cells_between(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var c := from
	for i in 64:                                            # chặn vòng lặp vô hạn
		var v := _vec(c, to)
		if v == Vector2.ZERO:
			break
		c = _step_dir(c, v)
		if c == to:
			break
		out.append(c)
	return out


func is_path_blocked(from: Vector2i, to: Vector2i) -> bool:
	for c in cells_between(from, to):
		if not board.is_walkable(c):
			return true
	return false


# ---------- Điều kiện dùng, nhắm mục tiêu, xem trước ----------

# Chuỗi rỗng nếu dùng được, ngược lại là lý do
func can_use(skill: SkillData, caster: Unit) -> String:
	if caster.energy < skill.energy_cost:
		return "Không đủ Linh lực (cần %d)" % skill.energy_cost
	if target_cells(skill, caster).is_empty():
		return "Không có mục tiêu trong tầm"
	return ""


# Các ô người chơi được phép bấm
func target_cells(skill: SkillData, caster: Unit) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	match skill.shape:
		SkillData.Shape.SELF:
			out.append(caster.cell)
		SkillData.Shape.MELEE:
			for c in board.cells_in_range(caster.cell, 1):      # tầm cố định 1, bỏ qua range_cells
				var u: Unit = level.find_unit_at_cell(c)
				if u != null and u.team != caster.team:
					out.append(c)
		SkillData.Shape.SINGLE, SkillData.Shape.SINGLE_AREA:
			for c in board.cells_in_range(caster.cell, skill.range_cells):
				var u: Unit = level.find_unit_at_cell(c)
				if u != null and u.team != caster.team and not is_path_blocked(caster.cell, c):
					out.append(c)
		_:
			# LINE, ARC, ARC_AREA, POINT, POINT_AREA, DASH: bấm được mọi ô đi được trong tầm
			# (ARC và POINT không bị chặn đường đạn)
			for c in board.cells_in_range(caster.cell, skill.range_cells):
				if board.is_walkable(c):
					out.append(c)
	return out


func is_valid_target(skill: SkillData, caster: Unit, cell: Vector2i) -> bool:
	return target_cells(skill, caster).has(cell)


# Các ô sẽ bị ảnh hưởng nếu bấm vào `cell` (dùng cho xem trước và cho chính việc thực thi)
func affected_cells(skill: SkillData, caster: Unit, cell: Vector2i) -> Array[Vector2i]:
	return affected_cells_from(skill, caster.cell, cell)


# Như affected_cells nhưng người dùng đứng ở `from` (AI dùng để xem trước từ ô nó sắp đứng)
func affected_cells_from(skill: SkillData, from: Vector2i, cell: Vector2i) -> Array[Vector2i]:
	var sp := parse_special(skill.special)
	if sp.has("fire_wall"):
		return _fire_wall_cells(from, cell)
	var out: Array[Vector2i] = []
	match skill.shape:
		SkillData.Shape.MELEE, SkillData.Shape.SINGLE, SkillData.Shape.ARC, SkillData.Shape.POINT:
			out.append(cell)
		SkillData.Shape.SELF:
			out.append(from)
		SkillData.Shape.SINGLE_AREA, SkillData.Shape.ARC_AREA, SkillData.Shape.POINT_AREA:
			out = _disc(cell, skill.area_radius)
		SkillData.Shape.LINE:
			# Chỉ bị vật cản chặn (line_cells dừng ở ô không đi được); mọi mục tiêu trên đường đều bị ảnh hưởng
			var dir := direction_vector(from, cell)
			out = line_cells(from, dir, skill.range_cells)
		SkillData.Shape.DASH:
			out = line_cells(from, direction_vector(from, cell), skill.range_cells)
	return out


# Hỏa tường: 3 ô thẳng hàng: ô nhắm ở giữa, hai ô kề hai bên vuông góc với hướng bắn
func _fire_wall_cells(from: Vector2i, cell: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = [cell]
	var dir := direction_vector(from, cell)
	if dir == Vector2.ZERO:
		dir = Vector2.RIGHT
	# Hướng vuông góc, snap về bội số của 60° (hướng kề trên lưới hex)
	var step := PI / 3.0
	var side_angle := roundf(dir.rotated(PI / 2.0).angle() / step) * step
	var side_dir := Vector2.from_angle(side_angle)
	for d in [side_dir, -side_dir]:
		var n := _step_dir(cell, d)
		if board.is_walkable(n) and not out.has(n):
			out.append(n)
	return out


# ---------- Thực thi ----------

# Dùng kỹ năng lên ô `target_cell`. Trả về khi mọi hiệu ứng đã xong.
func execute(skill: SkillData, caster: Unit, target_cell: Vector2i) -> void:
	caster.busy = true
	caster.spend_energy(skill.energy_cost)
	var sp := parse_special(skill.special)
	var cells := affected_cells(skill, caster, target_cell)

	if skill.shape == SkillData.Shape.DASH:
		await _run_dash(skill, caster, cells, sp)
	else:
		await _play_cast(skill, caster, target_cell, cells)
		await _apply_effects(skill, caster, target_cell, cells, sp, true)
		await level.get_tree().create_timer(0.15).timeout
	caster.busy = false


func _alive(u) -> bool:
	return is_instance_valid(u) and not u.is_dead


# Sát thương, thiêu đốt, ô lửa, đẩy lùi
func _apply_effects(skill: SkillData, caster: Unit, target_cell: Vector2i,
		cells: Array[Vector2i], sp: Dictionary, allow_push: bool) -> void:
	var victims: Array[Unit] = []
	for c in cells:
		var u: Unit = level.find_unit_at_cell(c)
		if u != null and u.team != caster.team and not victims.has(u):
			victims.append(u)

	# 1) Sát thương trực tiếp
	var base := roundi(caster.strength * skill.damage_ratio)
	if base > 0:
		var splash := float(sp.get("splash", 1.0))
		for h in maxi(1, skill.hits):
			for u in victims:
				if not _alive(u):
					continue
				var ratio := splash if (sp.has("splash") and u.cell != target_cell) else 1.0
				u.take_damage(maxi(1, roundi(base * ratio)))
			if h < skill.hits - 1:
				await level.get_tree().create_timer(HIT_GAP).timeout

	# 2) Thiêu đốt lên đơn vị, hoặc ô lửa trên mặt đất
	var makes_fire := sp.has("fire_wall") or sp.has("ground_fire")
	if skill.burn_turns > 0 and skill.burn_ratio > 0.0:
		var burn := maxi(1, roundi(caster.strength * skill.burn_ratio))
		if makes_fire:
			for c in cells:
				if c != caster.cell:
					level.add_fire_tile(skill, c, skill.burn_turns, burn)
		else:
			for u in victims:
				if _alive(u):
					u.apply_burn(burn, skill.burn_turns)

	# 3) Đẩy lùi (sau đòn cuối), đơn vị xa nguồn nhất đẩy trước để không chặn nhau
	if allow_push and skill.knockback > 0:
		var origin := target_cell if is_area_shape(skill.shape) else caster.cell
		var pushes: Array = []
		for u in victims:
			if _alive(u):
				pushes.append({"unit": u, "dir": push_direction(skill, caster.cell, u, target_cell)})
		pushes.sort_custom(func(a, b):
			return _vec(origin, a["unit"].cell).length() > _vec(origin, b["unit"].cell).length())
		for p in pushes:
			if _alive(p["unit"]):
				await _push(p["unit"], p["dir"], skill.knockback)


# Hướng đẩy của `u` khi người dùng đứng ở `from`: ra xa tâm nổ (kỹ năng lan) hoặc ra xa người dùng
func push_direction(skill: SkillData, from: Vector2i, u: Unit, target_cell: Vector2i) -> Vector2:
	if is_area_shape(skill.shape) and u.cell != target_cell:
		return direction_vector(target_cell, u.cell)
	return direction_vector(from, u.cell)


# Xem trước kết quả đẩy lùi, không có tác dụng phụ (AI dùng để chấm điểm đẩy lùi).
# Trả về {"dest": ô đến, "moved": số ô đã đẩy, "unmoved": số ô bị cản, "blocker": Unit hoặc null,
# "damage": sát thương va chạm mỗi bên}
func push_preview(target: Unit, dir: Vector2, cells: int) -> Dictionary:
	var result := {"dest": target.cell, "moved": 0, "unmoved": 0, "blocker": null, "damage": 0}
	if cells <= 0 or dir == Vector2.ZERO:
		return result
	var dest := target.cell
	var moved := 0
	var blocker: Unit = null
	var c := target.cell
	for i in cells:
		var n := _step_dir(c, dir)
		if not board.is_walkable(n):
			break                                           # biên bản đồ hoặc ô bị chặn
		var other: Unit = level.find_unit_at_cell(n)
		if other != null and other != target:
			blocker = other
			break
		c = n
		dest = n
		moved += 1
	var unmoved := cells - moved
	result["dest"] = dest
	result["moved"] = moved
	result["unmoved"] = unmoved
	result["blocker"] = blocker
	if unmoved > 0:
		result["damage"] = maxi(1, roundi(target.max_health * COLLISION_RATIO * unmoved))
	return result


# Đẩy lùi theo GDD: bị cản thì nhận 5% Máu tối đa × số ô không đẩy được, đơn vị chặn nhận cùng lượng
func _push(target: Unit, dir: Vector2, cells: int) -> void:
	if cells <= 0 or dir == Vector2.ZERO or not _alive(target):
		return
	var pv := push_preview(target, dir, cells)
	if pv["moved"] > 0:
		await target.move_to(board, pv["dest"], 0.06 * pv["moved"] + 0.06)
		level.on_unit_moved(target, [pv["dest"]])
	if pv["unmoved"] > 0 and _alive(target):
		var dmg: int = pv["damage"]
		target.take_damage(dmg)
		var blocker: Unit = pv["blocker"]
		if blocker != null and _alive(blocker):
			blocker.take_damage(dmg)


# Lao tới: vừa lao vừa đánh mọi kẻ địch trên đường, đáp xuống ô trống cuối đường
func _run_dash(skill: SkillData, caster: Unit, cells: Array[Vector2i], sp: Dictionary) -> void:
	var landing := caster.cell
	for c in cells:
		if level.find_unit_at_cell(c) == null:
			landing = c
	level.ground_effects.flash(cells, caster.color, 0.4)
	if landing != caster.cell:
		caster.move_to(board, landing, 0.22)                # không await: lao và gây sát thương cùng lúc
	await level.get_tree().create_timer(0.11).timeout
	await _apply_effects(skill, caster, landing, cells, sp, false)
	await level.get_tree().create_timer(0.15).timeout
	level.on_unit_moved(caster, [landing])


# ---------- Hiệu ứng hình ảnh đơn giản ----------

func _play_cast(skill: SkillData, caster: Unit, target_cell: Vector2i, cells: Array[Vector2i]) -> void:
	var from := caster.global_position
	var to: Vector2 = board.cell_to_world(target_cell)
	var color := caster.color

	# Kỹ năng có ảnh VFX thì dùng ảnh; không có (hoặc hình dạng chưa hỗ trợ) thì vẽ bằng code như cũ
	if skill.vfx != null:
		var handled: bool = await _play_vfx(skill, skill.vfx, caster, target_cell, cells)
		if handled:
			level.ground_effects.flash(cells, color, 0.4)
			return

	match skill.shape:
		SkillData.Shape.MELEE:
			await caster.lunge(to)
		SkillData.Shape.SINGLE, SkillData.Shape.SINGLE_AREA:
			await _fly(from, to, color, 0.2, false)             # đường đạn thẳng
		SkillData.Shape.LINE:
			var end: Vector2 = to
			if not cells.is_empty():
				end = board.cell_to_world(cells[cells.size() - 1])
			_beam(from, end, color)
			await level.get_tree().create_timer(0.15).timeout
		SkillData.Shape.ARC, SkillData.Shape.ARC_AREA:
			await _fly(from, to, color, 0.3, true)              # đường đạn vòng cung
		SkillData.Shape.POINT, SkillData.Shape.POINT_AREA:
			await level.get_tree().create_timer(0.1).timeout    # không đường đạn: đòn xuất hiện tại ô đích
	level.ground_effects.flash(cells, color, 0.4)


# ---------- VFX bằng ảnh (một texture, chuyển động bằng Tween) ----------
# Ảnh vẽ hướng sang PHẢI (+X); code tự xoay theo hướng bắn.
# - Cầu lửa (Hỏa Cầu Thuật): bay vòng cung (ARC) hoặc bay thẳng (SINGLE)
# - Nổ lửa (Liệt Diễm Bạo): bung to tại ô đích, phủ cả bán kính lan
# - Kiếm khí (Kiếm Khí Phi Tuyến): bay thẳng dọc đường rồi mờ dần
# - Tia lửa xuyên thấu (Viêm Long Quyển): kéo dài từ người dùng tới cuối đường rồi mờ dần
# Trả về true nếu đã xử lý (để _play_cast bỏ qua đường vẽ bằng code).
func _play_vfx(skill: SkillData, tex: Texture2D, caster: Unit, target_cell: Vector2i,
		cells: Array[Vector2i]) -> bool:
	var from := caster.global_position + VFX_LIFT
	var to: Vector2 = board.cell_to_world(target_cell) + VFX_LIFT
	match skill.shape:
		SkillData.Shape.ARC:
			await _vfx_projectile(tex, from, to, 0.35, true)
		SkillData.Shape.SINGLE:
			await _vfx_projectile(tex, from, to, 0.22, false)
		SkillData.Shape.ARC_AREA, SkillData.Shape.SINGLE_AREA, SkillData.Shape.POINT, SkillData.Shape.POINT_AREA:
			await _vfx_explosion(tex, board.cell_to_world(target_cell) + VFX_LIFT * 0.5, skill.area_radius)
		SkillData.Shape.LINE:
			if cells.is_empty():
				return true                                     # bị chặn ngay trước mặt: không có gì để vẽ
			var end: Vector2 = board.cell_to_world(cells[cells.size() - 1]) + VFX_LIFT
			if _vfx_is_beam(skill):
				await _vfx_beam(tex, from, end)
			else:
				await _vfx_travel(tex, from, end)
		_:
			return false                                        # MELEE, SELF, DASH: giữ hiệu ứng cũ
	return true


# LINE có hai kiểu: tia kéo dài (mặc định nếu có thiêu đốt, như Viêm Long Quyển) hoặc vật thể bay
# (như Kiếm Khí Phi Tuyến). Ghi đè trong cột special bằng "vfx_beam" hoặc "vfx_travel".
func _vfx_is_beam(skill: SkillData) -> bool:
	var sp := parse_special(skill.special)
	if sp.has("vfx_beam"):
		return true
	if sp.has("vfx_travel"):
		return false
	return skill.burn_turns > 0


# Khoảng cách giữa hai ô kề nhau (px), dùng để co giãn VFX theo kích thước lưới
func _cell_px() -> float:
	var n: Array = board.get_surrounding_cells(Vector2i.ZERO)
	return _vec(Vector2i.ZERO, n[0]).length() if not n.is_empty() else 64.0


# Hệ số scale để cạnh dài nhất của ảnh bằng `px`
func _fit(tex: Texture2D, px: float) -> float:
	return px / maxf(1.0, float(maxi(tex.get_width(), tex.get_height())))


func _make_vfx(tex: Texture2D) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = tex
	s.z_index = VFX_Z
	level.add_child(s)
	return s


# Cầu lửa: bay từ `from` tới `to`, xoay theo hướng bay
func _vfx_projectile(tex: Texture2D, from: Vector2, to: Vector2, duration: float, arc: bool) -> void:
	var s := _make_vfx(tex)
	var k := _fit(tex, _cell_px() * 0.9)
	s.scale = Vector2(k, k)
	s.global_position = from
	s.rotation = (to - from).angle()
	var t := s.create_tween()
	t.tween_method(_set_vfx_pos.bind(s, from, to, arc), 0.0, 1.0, duration)
	await t.finished
	s.queue_free()


func _set_vfx_pos(p: float, s: Sprite2D, from: Vector2, to: Vector2, arc: bool) -> void:
	var pos := from.lerp(to, p)
	if arc:
		pos.y -= sin(p * PI) * 70.0
	if pos != s.global_position:
		s.rotation = (pos - s.global_position).angle()          # đầu ảnh luôn hướng theo quỹ đạo
	s.global_position = pos


# Nổ lửa: bung từ nhỏ ra lớn tại `at`, phủ bán kính lan rồi mờ dần.
# Chỉ chờ đến lúc nổ bung ra để sát thương hiện ra đúng nhịp; phần mờ dần chạy tiếp ở nền.
func _vfx_explosion(tex: Texture2D, at: Vector2, radius: int) -> void:
	var s := _make_vfx(tex)
	var k := _fit(tex, _cell_px() * (2.0 * radius + 1.5))
	s.scale = Vector2(k, k) * 0.25
	s.global_position = at
	var t := s.create_tween()
	t.set_parallel(true)
	var grow := t.tween_property(s, "scale", Vector2(k, k), 0.22)
	grow.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(s, "modulate:a", 0.0, 0.2).set_delay(0.2)
	t.chain().tween_callback(s.queue_free)
	await level.get_tree().create_timer(0.2).timeout


# Kiếm khí: bay thẳng dọc đường, to dần lúc xuất phát, mờ dần ở cuối
func _vfx_travel(tex: Texture2D, from: Vector2, to: Vector2) -> void:
	var s := _make_vfx(tex)
	var k := _fit(tex, _cell_px() * 1.2)
	var dur := clampf(from.distance_to(to) / 1100.0, 0.15, 0.4)
	s.scale = Vector2(k, k) * 0.6
	s.global_position = from
	s.rotation = (to - from).angle()
	var t := s.create_tween()
	t.set_parallel(true)
	t.tween_property(s, "global_position", to, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	t.tween_property(s, "scale", Vector2(k, k), dur * 0.3)
	t.tween_property(s, "modulate:a", 0.0, dur * 0.3).set_delay(dur * 0.7)
	await t.finished
	s.queue_free()


# Tia lửa xuyên thấu: ảnh được kéo dài ra từ người dùng tới cuối đường, giữ một nhịp rồi mờ dần.
# Gốc ảnh đặt ở mép trái giữa chiều cao nên ảnh dài ra đúng một phía.
func _vfx_beam(tex: Texture2D, from: Vector2, to: Vector2) -> void:
	var length := from.distance_to(to)
	if length < 1.0:
		return
	var s := _make_vfx(tex)
	s.centered = false
	s.offset = Vector2(0.0, -tex.get_height() / 2.0)
	s.global_position = from
	s.rotation = (to - from).angle()
	var sx := length / maxf(1.0, float(tex.get_width()))
	var sy := _cell_px() * 0.9 / maxf(1.0, float(tex.get_height()))
	s.scale = Vector2(0.0, sy)
	var t := s.create_tween()
	t.tween_property(s, "scale:x", sx, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_interval(0.08)
	t.tween_property(s, "modulate:a", 0.0, 0.25)
	t.tween_callback(s.queue_free)
	await level.get_tree().create_timer(0.12).timeout


# ---------- Đường vẽ bằng code (dùng khi kỹ năng không có ảnh VFX) ----------

func _fly(from: Vector2, to: Vector2, color: Color, duration: float, arc: bool) -> void:
	var dot := Polygon2D.new()
	var pts := PackedVector2Array()
	for i in 12:
		pts.append(Vector2.from_angle(TAU * i / 12.0) * 9.0)
	dot.polygon = pts
	dot.color = color
	dot.z_index = 20
	level.add_child(dot)
	dot.global_position = from
	var t := dot.create_tween()
	t.tween_method(_set_dot.bind(dot, from, to, arc), 0.0, 1.0, duration)
	await t.finished
	dot.queue_free()


func _set_dot(p: float, dot: Polygon2D, from: Vector2, to: Vector2, arc: bool) -> void:
	var pos := from.lerp(to, p)
	if arc:
		pos.y -= sin(p * PI) * 70.0
	dot.global_position = pos


func _beam(from: Vector2, to: Vector2, color: Color) -> void:
	var line := Line2D.new()
	line.width = 10.0
	line.default_color = color
	line.z_index = 20
	level.add_child(line)
	line.add_point(level.to_local(from))
	line.add_point(level.to_local(to))
	var t := line.create_tween()
	t.tween_property(line, "modulate:a", 0.0, 0.3)
	t.tween_callback(line.queue_free)
