# Cách chạy:
#   1) Bật máy chủ:  cd server && uvicorn main:app --port 8000
#   2) Scene rỗng có một Node gắn script này, bấm F6.
# Lưu ý: test dùng một tài khoản tạm, chạy xong sẽ khôi phục phiên đăng nhập hiện có của bạn (nếu có).
# Mỗi lần chạy đăng ký 2 lần; máy chủ giới hạn 10 lần đăng ký / 10 phút / IP, nếu gặp 429 hãy chờ.
extends Node


func _ready() -> void:
	var ns := NetworkService
	var backup := {"token": ns.token, "username": ns.username, "user_id": ns.user_id,
			"expires_at": ns.token_expires_at}
	ns._clear_session()

	await _run(ns)

	ns._clear_session()
	if backup["token"] != "":
		ns._set_session(backup)
		print("(Đã khôi phục phiên đăng nhập của bạn.)")
	print("Xong. Mọi dòng phải là PASS.")


func _run(ns) -> void:
	var p: Dictionary = await ns.ping()
	_check("Máy chủ phản hồi /health", p["ok"])
	if not p["ok"]:
		print("  -> %s | Hãy bật máy chủ tại %s rồi chạy lại." % [p["error"], ns.server_url])
		return

	# 1) Chưa đăng nhập: không chạm mạng
	var r: Dictionary = await ns.list_saves()
	_check("Chưa đăng nhập -> not_logged_in", r["code"] == "not_logged_in" and r["status"] == 0)

	# 2) Đăng ký
	var acct := "gd_%d" % (Time.get_ticks_usec() % 100000000)
	var pw := "matkhau123"
	r = await ns.register(acct, pw)
	_check("Đăng ký thành công", r["ok"] and r["status"] == 201)
	_check("Đã có phiên (%s)" % ns.username, ns.is_logged_in() and ns.username == acct)

	r = await ns.register(acct, pw)
	_check("Đăng ký trùng tên -> username_taken", r["status"] == 409 and r["code"] == "username_taken")
	_check("Thông báo lỗi là tiếng Việt", r["error"] != "")
	r = await ns.register("a b", pw)
	_check("Tên sai định dạng -> 422", r["status"] == 422 and r["code"] == "invalid_request")
	_check("Phiên cũ không bị ảnh hưởng bởi đăng ký lỗi", ns.is_logged_in() and ns.username == acct)

	r = await ns.validate_session()
	_check("/api/me hợp lệ", r["ok"] and r["data"]["username"] == acct)

	# 3) Bản lưu: tạo, đọc, xung đột
	r = await ns.list_saves()
	_check("Danh sách bản lưu rỗng", r["ok"] and r["data"]["saves"].is_empty())

	GameState.new_game()
	GameState.spirit_stones = 400
	var env1: Dictionary = SaveService.build_envelope(1)
	r = await ns.put_save(1, env1, ns.NEW_SLOT)
	_check("Tạo slot 1 -> 201, revision 1", r["status"] == 201 and r["revision"] == 1)

	r = await ns.get_save(1)
	_check("Tải slot 1 -> revision 1", r["ok"] and r["revision"] == 1)
	_check("Envelope giống hệt bản đã gửi",
			r["data"]["checksum"] == env1["checksum"] and r["data"]["body"] == env1["body"])
	_check("sha256_text(body) khớp checksum máy chủ trả về",
			str(r["data"]["body"]).sha256_text() == r["data"]["checksum"])

	r = await ns.put_save(1, env1, ns.NEW_SLOT)
	_check("Tạo lên slot đã có -> 412", r["status"] == 412 and r["code"] == "precondition_failed")

	GameState.spirit_stones = 123
	var env2: Dictionary = SaveService.build_envelope(2)
	r = await ns.put_save(1, env2, 1)
	_check("Ghi đè đúng revision -> 200, revision 2", r["status"] == 200 and r["revision"] == 2)

	r = await ns.put_save(1, env2, 1)
	_check("Ghi đè revision cũ -> 412", r["status"] == 412 and r["code"] == "precondition_failed")
	_check("412 kèm revision hiện tại = 2", r["revision"] == 2 and int(r["data"]["current"]["revision"]) == 2)

	r = await ns.put_save(1, env2, ns.ANY_REVISION)
	_check("Ghi đè bất kể revision -> revision 3", r["ok"] and r["revision"] == 3)

	r = await ns.list_saves()
	_check("Danh sách có 1 slot, revision 3", r["ok"] and r["data"]["saves"].size() == 1
			and int(r["data"]["saves"][0]["revision"]) == 3)

	r = await ns.delete_save(1, 99)
	_check("Xóa sai revision -> 412", r["status"] == 412)
	r = await ns.delete_save(1, 3)
	_check("Xóa đúng revision -> 204", r["ok"] and r["status"] == 204)
	r = await ns.get_save(1)
	_check("Slot đã xóa -> 404 not_found", r["status"] == 404 and r["code"] == "not_found")

	# 4) Mất mạng: cổng không có ai lắng nghe
	var seen := {"offline": false, "online_again": false}
	ns.connectivity_changed.connect(func(on: bool): seen["online_again" if on else "offline"] = true)
	var good_url: String = ns.server_url
	ns.server_url = "http://127.0.0.1:1"
	var t0 := Time.get_ticks_msec()
	r = await ns.request_api("GET", "/health", null, {"auth": false, "timeout": 2.0, "retries": 1})
	_check("Mất mạng -> code network/timeout (%s)" % r["code"], r["code"] in ["network", "timeout"] and r["status"] == 0)
	_check("Có thử lại (mất ít nhất 0,5s: %d ms)" % (Time.get_ticks_msec() - t0), Time.get_ticks_msec() - t0 >= 450)
	_check("online = false và đã phát tín hiệu", not ns.online and seen["offline"])
	ns.server_url = good_url
	r = await ns.ping()
	_check("Có mạng lại -> online = true", r["ok"] and ns.online and seen["online_again"])

	# 5) Khôi phục phiên từ file
	var saved_token: String = ns.token
	ns.token = ""
	ns.restore_session()
	_check("restore_session đọc lại phiên từ file", ns.is_logged_in() and ns.token == saved_token)

	# 6) Token bị hủy ở máy chủ
	var flags := {"expired": false}
	ns.session_expired.connect(func(): flags["expired"] = true)
	ns.token = "token-rac"
	r = await ns.validate_session()
	_check("Token sai -> 401 unauthorized", r["status"] == 401 and r["code"] == "unauthorized")
	_check("Phiên tự bị xóa và phát session_expired", not ns.is_logged_in() and flags["expired"])

	# 7) Đăng nhập lại, sai mật khẩu, đăng xuất
	r = await ns.login(acct, "sai-mat-khau")
	_check("Sai mật khẩu -> 401 bad_credentials", r["status"] == 401 and r["code"] == "bad_credentials")
	r = await ns.login(acct, pw)
	_check("Đăng nhập lại thành công", r["ok"] and ns.is_logged_in())
	r = await ns.logout()
	_check("Đăng xuất", r["ok"] and not ns.is_logged_in())
	r = await ns.validate_session()
	_check("Sau đăng xuất -> not_logged_in", r["code"] == "not_logged_in")


func _check(label: String, cond: bool) -> void:
	print(("PASS  " if cond else "FAIL  ") + label)
