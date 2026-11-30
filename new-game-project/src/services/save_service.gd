extends Node
# Autoload "SaveService" — đặt SAU Db và GameState trong Project Settings > Autoload.
#
# File bản lưu: user://saves/<save_owner>/slot_N.json
#   {"version": int, "meta": {...}, "checksum": sha256(body), "body": "<chuỗi JSON của GameState>"}
# Checksum chỉ phát hiện file hỏng/sửa tay, KHÔNG chống gian lận (ai cũng tính lại được).
# Cấu trúc này cũng là payload gửi lên máy chủ ở bước 4-6 (xem export_envelope / import_envelope).
#
# Quy ước như phần còn lại của dự án: hàm trả về chuỗi rỗng nếu thành công,
# ngược lại là lý do thất bại (hiển thị được cho người chơi).

signal saved(slot: int)
signal loaded(slot: int)

const SAVE_VERSION := 1
const SLOT_COUNT := 4              # 0 = tự lưu, 1..3 = thủ công (khớp GDD: 3 slot)
const AUTOSAVE_SLOT := 0
const ROOT := "user://saves"

var save_owner := "guest"          # "guest" hoặc id tài khoản (bước 5)
var autosave_enabled := false      # Main bật khi vào màn Tông môn, tắt khi về menu
var last_load_from_backup := false # true nếu lần tải gần nhất phải dùng file .bak


func _ready() -> void:
	GameState.month_advanced.connect(func(): autosave())


# ---------- Chủ sở hữu ----------
func set_owner_id(id: String) -> void:
	var clean := id.validate_filename()
	save_owner = clean if clean != "" else "guest"


func _dir() -> String:
	return "%s/%s" % [ROOT, save_owner]


func _path(slot: int) -> String:
	return "%s/slot_%d.json" % [_dir(), slot]


# ---------- Lưu ----------
# Gọi khi sang tháng (qua tín hiệu) và sau trận (Main gọi). Chỉ lưu khi đang chơi.
func autosave() -> String:
	if not autosave_enabled:
		return ""
	var err := save_to_slot(AUTOSAVE_SLOT)
	if err != "":
		push_warning("Tự lưu thất bại: " + err)
	return err


func save_to_slot(slot: int) -> String:
	if slot < 0 or slot >= SLOT_COUNT:
		return "Slot không hợp lệ."
	return write_envelope(slot, build_envelope(_next_revision(slot)))


func build_envelope(revision: int = 1) -> Dictionary:
	var body := JSON.stringify(GameState.to_dict(), "", true)
	return {
		"version": SAVE_VERSION,
		"meta": _make_meta(revision),
		"checksum": body.sha256_text(),
		"body": body,
	}


func _make_meta(revision: int) -> Dictionary:
	return {
		"sect_name": GameState.sect_name,
		"month": GameState.month,
		"sect_rank": GameState.sect_rank,
		"spirit_stones": GameState.spirit_stones,
		"disciples": GameState.roster.size(),
		"saved_at": int(Time.get_unix_time_from_system()),
		"revision": revision,       # tăng mỗi lần lưu; dùng cho If-Match ở bước 6
	}


func _next_revision(slot: int) -> int:
	var info := slot_info(slot)
	return int(info.get("revision", 0)) + 1


# Ghi an toàn: ghi file .tmp -> đọc lại kiểm tra -> đổi file cũ thành .bak -> đổi .tmp thành file chính.
# Nếu mất điện giữa chừng, luôn còn ít nhất một file hợp lệ (chính hoặc .bak).
func write_envelope(slot: int, env: Dictionary) -> String:
	if DirAccess.make_dir_recursive_absolute(_dir()) != OK:
		return "Không tạo được thư mục lưu."
	var final_path := _path(slot)
	var tmp := final_path + ".tmp"
	var bak := final_path + ".bak"

	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return "Không ghi được file (%s)." % error_string(FileAccess.get_open_error())
	f.store_string(JSON.stringify(env))
	f.close()

	var check := _read_envelope(tmp)
	if check.has("error"):
		DirAccess.remove_absolute(tmp)
		return "Ghi xong nhưng kiểm tra lại thất bại: " + str(check["error"])

	if FileAccess.file_exists(final_path):
		if FileAccess.file_exists(bak):
			DirAccess.remove_absolute(bak)
		DirAccess.rename_absolute(final_path, bak)
	if DirAccess.rename_absolute(tmp, final_path) != OK:
		if FileAccess.file_exists(bak):
			DirAccess.rename_absolute(bak, final_path)
		return "Không thay được file bản lưu."
	saved.emit(slot)
	return ""


# ---------- Tải ----------
func load_from_slot(slot: int) -> String:
	if slot < 0 or slot >= SLOT_COUNT:
		return "Slot không hợp lệ."
	var env := read_slot(slot)
	if env.has("error"):
		return str(env["error"])
	return apply_envelope(env, slot)


func apply_envelope(env: Dictionary, slot: int = -1) -> String:
	var body = JSON.parse_string(str(env["body"]))
	if not (body is Dictionary):
		return "Nội dung bản lưu hỏng."
	body = _migrate(body, int(env["version"]))
	if not GameState.load_from_dict(body):
		return "Bản lưu thiếu dữ liệu hoặc không tương thích."
	loaded.emit(slot)
	return ""


# Chỗ nâng cấp cấu trúc khi SAVE_VERSION tăng: if from_version < 2: body["new_field"] = ...
func _migrate(body: Dictionary, _from_version: int) -> Dictionary:
	return body


# Đọc file chính; nếu hỏng thì thử .bak. Trả {"error": ...} nếu cả hai đều không dùng được.
func read_slot(slot: int) -> Dictionary:
	last_load_from_backup = false
	var main := _read_envelope(_path(slot))
	if not main.has("error"):
		return main
	var bak := _read_envelope(_path(slot) + ".bak")
	if not bak.has("error"):
		last_load_from_backup = true
		return bak
	return main     # báo lỗi của file chính


func _read_envelope(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"error": "Không có bản lưu."}
	var env = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (env is Dictionary):
		return {"error": "File bản lưu hỏng (không đọc được)."}
	for key in ["version", "meta", "checksum", "body"]:
		if not env.has(key):
			return {"error": "File bản lưu thiếu trường '%s'." % key}
	if not (env["body"] is String) or not (env["meta"] is Dictionary):
		return {"error": "File bản lưu sai định dạng."}
	if str(env["checksum"]) != (env["body"] as String).sha256_text():
		return {"error": "Sai checksum: bản lưu bị hỏng hoặc bị sửa."}
	if int(env["version"]) > SAVE_VERSION:
		return {"error": "Bản lưu do phiên bản game mới hơn tạo ra."}
	return env


# ---------- Thông tin slot (cho giao diện) ----------
# {} nếu trống; {"corrupt": true, "error": ...} nếu hỏng; ngược lại là meta.
func slot_info(slot: int) -> Dictionary:
	if not FileAccess.file_exists(_path(slot)) and not FileAccess.file_exists(_path(slot) + ".bak"):
		return {}
	var env := read_slot(slot)
	last_load_from_backup = false
	if env.has("error"):
		return {"corrupt": true, "error": env["error"]}
	return (env["meta"] as Dictionary).duplicate()


func has_any_save() -> bool:
	return latest_slot() >= 0


# Slot hợp lệ có thời gian lưu mới nhất, -1 nếu chưa có bản lưu nào
func latest_slot() -> int:
	var best := -1
	var best_time := -1
	for s in SLOT_COUNT:
		var info := slot_info(s)
		if info.is_empty() or info.get("corrupt", false):
			continue
		var t := int(info.get("saved_at", 0))
		if t > best_time:
			best_time = t
			best = s
	return best


func delete_slot(slot: int) -> void:
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(_path(slot) + suffix):
			DirAccess.remove_absolute(_path(slot) + suffix)


# ---------- Dành cho đồng bộ máy chủ (bước 4-6) ----------
func export_envelope(slot: int) -> Dictionary:
	return read_slot(slot)


# Nhận payload từ máy chủ: kiểm tra checksum/version rồi ghi vào slot, KHÔNG nạp vào game.
func import_envelope(slot: int, env: Dictionary) -> String:
	if slot < 0 or slot >= SLOT_COUNT:
		return "Slot không hợp lệ."
	if not (env.get("body") is String) or str(env.get("checksum", "")) != (env["body"] as String).sha256_text():
		return "Dữ liệu từ máy chủ sai checksum."
	return write_envelope(slot, env)
