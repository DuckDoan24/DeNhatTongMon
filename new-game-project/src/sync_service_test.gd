# Cách chạy: bật máy chủ (uvicorn main:app --port 8000), scene rỗng có một Node gắn script này, bấm F6.
# Mô phỏng hai thiết bị bằng cách xóa bản lưu cục bộ + sync.json (như máy mới) và dùng NetworkService
# gửi thẳng lên máy chủ (như thiết bị kia). Dùng tài khoản tạm; xong sẽ khôi phục phiên của bạn.
extends Node

var acct_owner := ""


func _ready() -> void:
	var ns := NetworkService
	var backup := {"token": ns.token, "username": ns.username, "user_id": ns.user_id,
			"expires_at": ns.token_expires_at}
	var old_owner: String = SaveService.save_owner
	ns._clear_session()

	await _run(ns)

	_wipe_local()
	ns._clear_session()
	SaveService.set_owner_id(old_owner)
	if backup["token"] != "":
		ns._set_session(backup)
		print("(Đã khôi phục phiên đăng nhập của bạn.)")
	print("Xong. Mọi dòng phải là PASS.")


func _run(ns) -> void:
	if not (await ns.ping())["ok"]:
		print("FAIL  Không kết nối được máy chủ tại %s" % ns.server_url)
		return
	var sync := SyncService

	# ---- Khách: không đồng bộ ----
	SaveService.set_owner_id("guest")
	_check("Khách: can_sync = false", not sync.can_sync() and sync.slot_status(1) == sync.ST_OFF)

	# ---- Đăng ký tài khoản tạm, chuyển sang thư mục của tài khoản (như Main._sync_owner) ----
	var r: Dictionary = await ns.register("sy_%d" % (Time.get_ticks_usec() % 100000000), "matkhau123")
	_check("Đăng ký tài khoản tạm", r["ok"])
	acct_owner = "u%d" % ns.user_id
	SaveService.set_owner_id(acct_owner)
	_wipe_local()
	_check("Tài khoản: can_sync = true", sync.can_sync())
	await _idle()                                   # push_pending do đăng nhập kích hoạt (chưa có gì để đẩy)

	# ---- 1. Lưu -> tự đẩy lên máy chủ ----
	GameState.new_game()
	GameState.spirit_stones = 400
	_check("Lưu slot 1", SaveService.save_to_slot(1) == "")
	_check("Đang đẩy nền ngay sau khi lưu", sync.is_busy())
	await _idle()
	await sync.refresh_remote()
	_check("Slot 1 đã lên máy chủ, revision 1", sync.remote.has(1) and int(sync.remote[1]["revision"]) == 1)
	_check("Trạng thái: đã đồng bộ", sync.slot_status(1) == sync.ST_SYNCED)
	_check("Slot 2 trống ở cả hai nơi", sync.slot_status(2) == sync.ST_NONE)

	# ---- 2. Lưu lần hai -> If-Match đúng, revision 2 ----
	GameState.spirit_stones = 450
	SaveService.save_to_slot(1)
	await _idle()
	await sync.refresh_remote()
	_check("Lưu lần hai: revision 2, vẫn đồng bộ", int(sync.remote[1]["revision"]) == 2 and sync.slot_status(1) == sync.ST_SYNCED)

	# ---- 3. Máy mới: chỉ có trên máy chủ -> tải về ----
	_wipe_local()
	await sync.refresh_remote()
	_check("Máy mới: chỉ có trên máy chủ", sync.slot_status(1) == sync.ST_REMOTE_ONLY)
	r = await sync.pull_slot(1)
	_check("Tải về từ máy chủ", r["ok"])
	_check("Sau khi tải: đã đồng bộ", sync.slot_status(1) == sync.ST_SYNCED)
	_check("Tải xong không bị đẩy ngược lên (revision vẫn 2)", await _remote_revision(1) == 2)
	GameState.spirit_stones = 1
	_check("Nạp vào game được", SaveService.load_from_slot(1) == "" and GameState.spirit_stones == 450)

	# ---- 4. Thiết bị kia cập nhật -> máy này thấy bản mới hơn ----
	GameState.spirit_stones = 500
	var other_env: Dictionary = SaveService.build_envelope(9)
	r = await ns.put_save(1, other_env, 2)          # "thiết bị kia" ghi revision 3
	_check("Thiết bị kia ghi revision 3", r["ok"] and r["revision"] == 3)
	GameState.spirit_stones = 450
	await sync.refresh_remote()
	_check("Máy này thấy 'máy chủ có bản mới hơn'", sync.slot_status(1) == sync.ST_REMOTE_NEWER)

	# ---- 5. Xung đột: máy này cũng đổi khi chưa kéo bản mới ----
	GameState.spirit_stones = 999
	SaveService.save_to_slot(1)
	await _idle()
	_check("Xung đột được phát hiện, KHÔNG ghi đè máy chủ", sync.slot_status(1) == sync.ST_CONFLICT and await _remote_revision(1) == 3)
	_check("conflict_info có revision 3", int(sync.conflict_info(1)["revision"]) == 3)

	# ---- 6. Giải quyết: giữ bản trên máy ----
	r = await sync.resolve_keep_local(1)
	_check("Giữ bản trên máy -> ghi lên máy chủ", r["ok"] and r["revision"] == 4)
	_check("Máy chủ giờ có 999", await _remote_stones(1) == 999)
	await sync.refresh_remote()
	_check("Hết xung đột, đã đồng bộ", sync.slot_status(1) == sync.ST_SYNCED)

	# ---- 7. Xung đột lần nữa, giải quyết: dùng bản máy chủ ----
	GameState.spirit_stones = 111
	r = await ns.put_save(1, SaveService.build_envelope(9), 4)       # thiết bị kia ghi revision 5 (111)
	GameState.spirit_stones = 222
	SaveService.save_to_slot(1)
	await _idle()
	_check("Lại xung đột", sync.slot_status(1) == sync.ST_CONFLICT)
	r = await sync.resolve_use_remote(1)
	_check("Dùng bản máy chủ -> thành công", r["ok"])
	GameState.spirit_stones = 0
	SaveService.load_from_slot(1)
	_check("Bản trên máy giờ là 111", GameState.spirit_stones == 111)
	_check("Không đẩy ngược (revision vẫn 5) và đã đồng bộ", await _remote_revision(1) == 5 and sync.slot_status(1) == sync.ST_SYNCED)

	# ---- 8. Mất phản hồi sau khi máy chủ đã ghi: cùng checksum thì không phải xung đột ----
	sync.forget_slot(1)
	r = await sync.push_slot(1)
	_check("Máy chủ đã có đúng bản này -> coi là đã đồng bộ", r["ok"] and r.get("recovered", false) and sync.slot_status(1) == sync.ST_SYNCED)

	# ---- 9. Offline: lưu được, đánh dấu chưa đồng bộ, có mạng lại thì tự đẩy ----
	var good_url: String = ns.server_url
	ns.server_url = "http://127.0.0.1:1"
	GameState.spirit_stones = 700
	_check("Offline: vẫn lưu cục bộ được", SaveService.save_to_slot(2) == "")
	await _idle()
	sync.remote_known = false
	_check("Offline: slot 2 'chưa đồng bộ'", sync.slot_status(2) == sync.ST_PENDING)
	ns.server_url = good_url
	await sync.push_pending()
	await sync.refresh_remote()
	_check("Có mạng lại: push_pending đẩy slot 2 lên", sync.remote.has(2) and sync.slot_status(2) == sync.ST_SYNCED)

	# ---- 10. Dọn dẹp máy chủ ----
	for s in [1, 2]:
		await ns.delete_save(s)
	_check("Đã dọn máy chủ", (await ns.list_saves())["data"]["saves"].is_empty())
	await ns.logout()
	_check("Đăng xuất: can_sync = false", not sync.can_sync())


# ---------- Phụ trợ ----------
func _idle() -> void:
	for i in 200:
		if not SyncService.is_busy():
			return
		await get_tree().create_timer(0.05).timeout


func _remote_revision(slot: int) -> int:
	var r: Dictionary = await NetworkService.get_save(slot)
	return int(r["revision"])


func _remote_stones(slot: int) -> int:
	var r: Dictionary = await NetworkService.get_save(slot)
	return int(JSON.parse_string(r["data"]["body"])["spirit_stones"])


func _wipe_local() -> void:
	for s in SaveService.SLOT_COUNT:
		SaveService.delete_slot(s)
	var sync_file: String = "%s/%s/sync.json" % [SaveService.ROOT, SaveService.save_owner]
	if FileAccess.file_exists(sync_file):
		DirAccess.remove_absolute(sync_file)
	SyncService._state_owner = ""                   # buộc SyncService đọc lại trạng thái


func _check(label: String, cond: bool) -> void:
	print(("PASS  " if cond else "FAIL  ") + label)
