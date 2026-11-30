# Cách chạy: bật máy chủ (uvicorn main:app --port 8000), scene rỗng có một Node gắn script này, bấm F6.
# Test dùng tài khoản tạm và khôi phục phiên đăng nhập hiện có của bạn khi xong.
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
	if not (await ns.ping())["ok"]:
		print("FAIL  Không kết nối được máy chủ tại %s" % ns.server_url)
		return

	var win := AccountWindow.new()
	add_child(win)
	var signed := {"count": 0}
	win.signed_in.connect(func(): signed["count"] += 1)
	win.open_window()
	_check("Cửa sổ mở ở tab Đăng nhập", win.visible and win.tab == AccountWindow.Tab.LOGIN and not win.confirm_box.visible)
	_check("Nút đóng tên 'Chơi khách'", win.close_button.text == "Chơi khách")

	# Kiểm tra phía client, không chạm mạng
	await win._submit()
	_check("Bỏ trống -> nhắc nhập tên", win.footer_hint.text == "Hãy nhập tên tài khoản.")
	win.user_edit.text = "abc"
	await win._submit()
	_check("Thiếu mật khẩu -> nhắc nhập", win.footer_hint.text == "Hãy nhập mật khẩu.")

	# Chuyển sang Đăng ký
	win._set_tab(AccountWindow.Tab.REGISTER)
	_check("Tab Đăng ký hiện ô nhập lại", win.confirm_box.visible and win.submit_button.text == "Đăng ký")
	var acct := "ui_%d" % (Time.get_ticks_usec() % 100000000)
	win.user_edit.text = "a b"
	win.pass_edit.text = "matkhau123"
	win.confirm_edit.text = "matkhau123"
	await win._submit()
	_check("Tên sai định dạng bị chặn", win.footer_hint.text.contains("3-20 ký tự"))
	win.user_edit.text = acct
	win.pass_edit.text = "ngan"
	win.confirm_edit.text = "ngan"
	await win._submit()
	_check("Mật khẩu ngắn bị chặn", win.footer_hint.text.contains("ít nhất"))
	win.pass_edit.text = "matkhau123"
	win.confirm_edit.text = "khac-nhau-1"
	await win._submit()
	_check("Hai mật khẩu không khớp bị chặn", win.footer_hint.text.contains("không khớp"))
	_check("Chưa có yêu cầu nào tới máy chủ", not ns.is_logged_in())

	# Đăng ký thật
	win.confirm_edit.text = "matkhau123"
	await win._submit()
	_check("Đăng ký thành công, đã có phiên", ns.is_logged_in() and ns.username == acct)
	_check("Cửa sổ tự đóng và phát signed_in", not win.visible and signed["count"] == 1)
	_check("Ô mật khẩu được xóa", win.pass_edit.text == "")
	await ns.logout()

	# Đăng nhập sai rồi đúng
	win.open_window()
	_check("Mở lại: về tab Đăng nhập, ô trống", win.tab == AccountWindow.Tab.LOGIN and win.user_edit.text == "")
	win.user_edit.text = acct
	win.pass_edit.text = "sai-mat-khau"
	await win._submit()
	_check("Sai mật khẩu -> thông báo, cửa sổ vẫn mở", win.visible and win.footer_hint.text.contains("Sai tên") and not ns.is_logged_in())
	_check("Sau lỗi nút bấm được lại", not win.submit_button.disabled and win.user_edit.editable)
	win.pass_edit.text = "matkhau123"
	await win._submit()
	_check("Đăng nhập đúng -> thành công", ns.is_logged_in() and not win.visible and signed["count"] == 2)

	# Mất mạng: báo lỗi và gợi ý chơi khách
	await ns.logout()
	var good_url: String = ns.server_url
	ns.server_url = "http://127.0.0.1:1"
	win.open_window()
	win.user_edit.text = acct
	win.pass_edit.text = "matkhau123"
	await win._submit()
	_check("Mất mạng -> gợi ý chế độ khách", win.visible and win.footer_hint.text.contains("chế độ khách"))
	ns.server_url = good_url
	win.queue_free()


func _check(label: String, cond: bool) -> void:
	print(("PASS  " if cond else "FAIL  ") + label)
