extends Node
# Autoload "SyncService" — đặt SAU NetworkService trong Project Settings > Autoload.
#
# Đồng bộ bản lưu giữa máy này và máy chủ (chỉ khi đã đăng nhập; khách không bao giờ gọi mạng):
#   - Mỗi lần SaveService lưu xong, tự đẩy slot đó lên máy chủ.
#   - Nhớ "revision máy chủ lần cuối đã đồng bộ" của từng slot (file sync.json cạnh bản lưu),
#     để gửi If-Match khi ghi đè.
#   - Xung đột (máy chủ đã đổi bởi thiết bị khác): KHÔNG ghi đè, chỉ đánh dấu và để người chơi chọn
#     resolve_keep_local() hoặc resolve_use_remote().
#   - Không có hàng đợi bền: đẩy thất bại thì slot ở trạng thái "chưa đồng bộ" và được đẩy lại
#     khi lưu lần nữa, khi có mạng lại, hoặc khi đăng nhập.

signal status_changed(slot: int)        # slot -1 = nhiều slot / danh sách máy chủ vừa làm mới

const ST_OFF := "off"                   # khách hoặc chưa đăng nhập
const ST_NONE := "none"                 # không có bản lưu ở đâu cả
const ST_SYNCED := "synced"
const ST_PENDING := "pending"           # bản trên máy chưa lên máy chủ
const ST_REMOTE_NEWER := "remote_newer" # máy chủ có bản mới hơn, bản trên máy chưa đổi
const ST_REMOTE_ONLY := "remote_only"   # chỉ có trên máy chủ
const ST_CONFLICT := "conflict"         # cả hai bên cùng đổi

const UNSET := -99                      # push_slot: dùng revision đã nhớ

var remote := {}                        # slot -> tóm tắt trên máy chủ {slot, revision, updated_at, meta, checksum}
var remote_known := false               # true nếu lần refresh_remote() gần nhất thành công

var _state := {}                        # slot -> {revision, checksum} của lần đồng bộ cuối
var _state_owner := ""                  # chủ sở hữu mà _state đang giữ
var _conflicts := {}                    # slot -> tóm tắt bản trên máy chủ gây xung đột
var _busy := {}                         # slot đang đẩy
var _dirty := {}                        # slot được lưu lại trong lúc đang đẩy
var _suppress_push := false             # true khi đang ghi bản tải từ máy chủ (đừng đẩy ngược lên)


func _ready() -> void:
	SaveService.saved.connect(_on_saved)
	NetworkService.auth_changed.connect(_on_auth_changed)
	NetworkService.connectivity_changed.connect(_on_connectivity_changed)


# Chỉ đồng bộ khi đã đăng nhập VÀ thư mục bản lưu đúng của tài khoản đó
func can_sync() -> bool:
	return NetworkService.is_logged_in() and SaveService.save_owner == "u%d" % NetworkService.user_id


func is_busy() -> bool:
	return not _busy.is_empty()


# ---------------------------------------------------------------- Trạng thái đã nhớ (sync.json)
func _state_path() -> String:
	return "%s/%s/sync.json" % [SaveService.ROOT, SaveService.save_owner]


func _ensure_state() -> void:
	if _state_owner == SaveService.save_owner:
		return
	_state_owner = SaveService.save_owner
	_state = {}
	remote = {}
	remote_known = false
	_conflicts = {}
	var path := _state_path()
	if not FileAccess.file_exists(path):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (data is Dictionary) or str(data.get("server_url", "")) != NetworkService.server_url:
		return                          # file hỏng hoặc của máy chủ khác -> coi như chưa đồng bộ lần nào
	var slots: Dictionary = data.get("slots", {})
	for key in slots:
		_state[int(key)] = {"revision": int(slots[key]["revision"]), "checksum": str(slots[key]["checksum"])}


func _save_state() -> void:
	var slots := {}
	for slot in _state:
		slots[str(slot)] = _state[slot]
	DirAccess.make_dir_recursive_absolute(_state_path().get_base_dir())
	var f := FileAccess.open(_state_path(), FileAccess.WRITE)
	if f == null:
		push_warning("Không ghi được sync.json")
		return
	f.store_string(JSON.stringify({"server_url": NetworkService.server_url, "slots": slots}))
	f.close()


func _state_of(slot: int) -> Dictionary:
	_ensure_state()
	return _state.get(slot, {})


func _record(slot: int, revision: int, checksum: String, meta: Dictionary = {}) -> void:
	_ensure_state()
	_state[slot] = {"revision": revision, "checksum": checksum}
	_conflicts.erase(slot)
	if remote_known:
		remote[slot] = {"slot": slot, "revision": revision, "checksum": checksum, "meta": meta,
				"updated_at": int(Time.get_unix_time_from_system())}
	_save_state()
	status_changed.emit(slot)


func forget_slot(slot: int) -> void:
	_ensure_state()
	_state.erase(slot)
	_save_state()


# ---------------------------------------------------------------- Đẩy lên máy chủ
func _on_saved(slot: int) -> void:
	if _suppress_push or not can_sync():
		return
	push_slot(slot)                     # không await: chạy nền, kết quả báo qua status_changed


# Đẩy một slot. Nếu slot đang được đẩy, đánh dấu để đẩy lại ngay sau đó (không chạy hai lần song song).
func push_slot(slot: int, expected: int = UNSET) -> Dictionary:
	if not can_sync():
		return _fail("not_logged_in", "Chưa đăng nhập.")
	if _busy.get(slot, false):
		_dirty[slot] = true
		return _fail("busy", "Slot đang được đồng bộ.")
	_busy[slot] = true
	var r := await _push_once(slot, expected)
	_busy.erase(slot)
	if _dirty.get(slot, false):
		_dirty.erase(slot)
		if _needs_push(slot):           # chỉ đẩy lại nếu còn thay đổi chưa lên (lần đang chạy có thể đã đủ)
			push_slot(slot)
	return r


func _push_once(slot: int, expected: int) -> Dictionary:
	var env := SaveService.read_slot(slot)
	if env.has("error"):
		return _fail("no_local", str(env["error"]))
	if expected == UNSET:
		var st := _state_of(slot)
		expected = int(st["revision"]) if not st.is_empty() else NetworkService.NEW_SLOT

	var r: Dictionary = await NetworkService.put_save(slot, env, expected)
	if r["ok"]:
		_record(slot, r["revision"], str(env["checksum"]), env["meta"])
		return r

	if r["status"] == 412 and r["code"] == "precondition_failed":
		var current = r["data"].get("current") if r["data"] is Dictionary else null
		if current == null:
			# Máy chủ không còn bản nào (đã xóa/đặt lại): không có gì để xung đột, tạo mới
			forget_slot(slot)
			if expected != NetworkService.NEW_SLOT:
				return await _push_once(slot, NetworkService.NEW_SLOT)
			return r
		if str(current.get("checksum", "")) == str(env["checksum"]):
			# Máy chủ đã có đúng bản này (lần đẩy trước ghi xong nhưng mất phản hồi)
			_record(slot, int(current["revision"]), str(env["checksum"]), current.get("meta", {}))
			r["ok"] = true
			r["recovered"] = true
			return r
		_conflicts[slot] = current
		status_changed.emit(slot)
		r["conflict"] = true
	return r


# Đẩy mọi slot có thay đổi chưa lên máy chủ (bỏ qua slot đang xung đột). Gọi khi đăng nhập / có mạng lại.
# Slot đang bận thì push_slot chỉ đánh dấu: ngay khi lần đang chạy xong (kể cả thất bại do mạng
# treo/hết giờ) slot sẽ được đẩy lại nếu vẫn chưa đồng bộ.
func push_pending() -> void:
	if not can_sync():
		return
	for slot in SaveService.SLOT_COUNT:
		if _needs_push(slot):
			await push_slot(slot)


# Slot có bản cục bộ chưa lên máy chủ (và không đang xung đột)?
func _needs_push(slot: int) -> bool:
	if _conflicts.has(slot):
		return false
	var local := SaveService.read_slot(slot)
	if local.has("error"):
		return false
	var st := _state_of(slot)
	return st.is_empty() or str(st["checksum"]) != str(local["checksum"])


func _on_auth_changed(logged_in: bool) -> void:
	remote = {}
	remote_known = false
	_conflicts = {}
	if logged_in:
		push_pending.call_deferred()    # chờ Main đổi thư mục bản lưu xong rồi mới đẩy


func _on_connectivity_changed(online: bool) -> void:
	if online:
		push_pending()


# ---------------------------------------------------------------- Tải từ máy chủ
# Ghi bản trên máy chủ vào slot cục bộ (bản cũ được giữ lại thành .bak). Không nạp vào game:
# gọi SaveService.load_from_slot() sau đó.
func pull_slot(slot: int) -> Dictionary:
	if not can_sync():
		return _fail("not_logged_in", "Chưa đăng nhập.")
	var r: Dictionary = await NetworkService.get_save(slot)
	if not r["ok"]:
		return r
	var env: Dictionary = r["data"]
	env["version"] = int(env["version"])         # JSON trả số dạng float
	_suppress_push = true                        # ghi file đồng bộ, không có await xen giữa
	var err := SaveService.import_envelope(slot, env)
	_suppress_push = false
	if err != "":
		return _fail("import_failed", err)
	_record(slot, r["revision"], str(env["checksum"]), env["meta"])
	return r


func refresh_remote(quick: bool = false) -> Dictionary:
	if not can_sync():
		return _fail("not_logged_in", "Chưa đăng nhập.")
	var r: Dictionary = await NetworkService.list_saves(quick)
	_ensure_state()
	if r["ok"]:
		remote = {}
		for s in r["data"]["saves"]:
			remote[int(s["slot"])] = s
		remote_known = true
		for slot in _conflicts.keys():           # xung đột đã được giải quyết ở nơi khác thì bỏ
			if not remote.has(slot):
				_conflicts.erase(slot)
	else:
		remote_known = false
	status_changed.emit(-1)
	return r


# ---------------------------------------------------------------- Xử lý xung đột
func resolve_keep_local(slot: int) -> Dictionary:
	var rem := remote_summary(slot)
	if rem.is_empty():
		return await push_slot(slot)
	return await push_slot(slot, int(rem["revision"]))     # ghi đè đúng bản đã thấy, không đè bản mới hơn nữa


func resolve_use_remote(slot: int) -> Dictionary:
	return await pull_slot(slot)


func remote_summary(slot: int) -> Dictionary:
	return _conflicts.get(slot, remote.get(slot, {}))


func conflict_info(slot: int) -> Dictionary:
	return _conflicts.get(slot, {})


# ---------------------------------------------------------------- Trạng thái hiển thị
func slot_status(slot: int) -> String:
	if not can_sync():
		return ST_OFF
	_ensure_state()
	if _conflicts.has(slot):
		return ST_CONFLICT
	var local := SaveService.read_slot(slot)
	var has_local := not local.has("error")
	var st := _state_of(slot)
	var local_changed := has_local and (st.is_empty() or str(st["checksum"]) != str(local["checksum"]))

	if not remote_known:                         # chưa biết máy chủ có gì: chỉ nói theo những gì đã nhớ
		if not has_local:
			return ST_NONE
		return ST_PENDING if local_changed else ST_SYNCED

	var rem: Dictionary = remote.get(slot, {})
	if rem.is_empty():
		return ST_PENDING if has_local else ST_NONE
	if not has_local:
		return ST_REMOTE_ONLY
	if str(rem.get("checksum", "")) == str(local["checksum"]):
		return ST_SYNCED                         # hai bên giống hệt
	if st.is_empty():
		return ST_CONFLICT                       # chưa từng đồng bộ mà hai bên khác nhau
	var remote_changed := int(st["revision"]) != int(rem["revision"])
	if remote_changed and local_changed:
		return ST_CONFLICT
	if remote_changed:
		return ST_REMOTE_NEWER
	return ST_PENDING if local_changed else ST_SYNCED


func _fail(code: String, message: String) -> Dictionary:
	return {"ok": false, "status": 0, "code": code, "error": message, "data": null,
			"headers": {}, "revision": -1, "retry_after": 0}
