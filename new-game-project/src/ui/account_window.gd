class_name AccountWindow
extends BaseWindow
# Cửa sổ Đăng nhập / Đăng ký. Nút đóng đặt tên "Chơi khách": đóng cửa sổ = tiếp tục ở chế độ khách.
# Việc đổi thư mục bản lưu theo tài khoản do Main làm (nghe NetworkService.auth_changed).

signal signed_in          # đăng nhập hoặc đăng ký thành công (cửa sổ đã tự đóng)

enum Tab { LOGIN, REGISTER }

const COLOR_ERROR := Color("#C0392B")
const COLOR_OK := Color("#2E7D32")
const USERNAME_PATTERN := "^[A-Za-z0-9_]{3,20}$"     # khớp quy tắc của máy chủ
const MIN_PASSWORD := 8

var tab: Tab = Tab.LOGIN
var user_edit: LineEdit
var pass_edit: LineEdit
var confirm_edit: LineEdit
var confirm_box: VBoxContainer
var submit_button: Button
var switch_button: Button
var _busy := false


func _init() -> void:
	window_size = Vector2(640, 540)


func _build_content(parent: VBoxContainer) -> void:
	close_button.text = "Chơi khách"
	footer_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	footer_hint.custom_minimum_size = Vector2(200, 0)

	parent.add_child(_make_caption("Tên tài khoản"))
	user_edit = _make_edit("3-20 ký tự: chữ không dấu, số, dấu gạch dưới", false)
	parent.add_child(user_edit)

	parent.add_child(_make_caption("Mật khẩu"))
	pass_edit = _make_edit("Tối thiểu %d ký tự" % MIN_PASSWORD, true)
	parent.add_child(pass_edit)

	confirm_box = VBoxContainer.new()
	confirm_box.add_theme_constant_override("separation", 6)
	confirm_box.add_child(_make_caption("Nhập lại mật khẩu"))
	confirm_edit = _make_edit("", true)
	confirm_box.add_child(confirm_edit)
	parent.add_child(confirm_box)

	submit_button = _make_button("Đăng nhập", 24, _submit)
	submit_button.custom_minimum_size = Vector2(0, 60)
	parent.add_child(submit_button)

	switch_button = _make_button("", 20, func(): _set_tab(Tab.REGISTER if tab == Tab.LOGIN else Tab.LOGIN))
	parent.add_child(switch_button)

	user_edit.text_submitted.connect(func(_t: String): pass_edit.grab_focus())
	pass_edit.text_submitted.connect(_on_pass_submitted)
	confirm_edit.text_submitted.connect(func(_t: String): _submit())
	_set_tab(Tab.LOGIN)


# Enter ở ô mật khẩu: đăng ký thì sang ô nhập lại, đăng nhập thì gửi luôn
func _on_pass_submitted(_text: String) -> void:
	if tab == Tab.REGISTER:
		confirm_edit.grab_focus()
	else:
		_submit()


func _on_open() -> void:
	user_edit.text = ""
	pass_edit.text = ""
	confirm_edit.text = ""
	_set_tab(Tab.LOGIN)
	user_edit.grab_focus.call_deferred()


func _set_tab(new_tab: Tab) -> void:
	tab = new_tab
	var is_register := tab == Tab.REGISTER
	title_label.text = "Đăng ký tài khoản" if is_register else "Đăng nhập"
	confirm_box.visible = is_register
	submit_button.text = "Đăng ký" if is_register else "Đăng nhập"
	switch_button.text = "Đã có tài khoản? Đăng nhập" if is_register else "Chưa có tài khoản? Đăng ký"
	confirm_edit.text = ""
	_set_hint("", false)


# Trả về chuỗi lỗi, rỗng nếu hợp lệ. Kiểm tra trước để khỏi tốn một lượt gọi mạng.
func _validate(u: String, p: String) -> String:
	if u == "":
		return "Hãy nhập tên tài khoản."
	if p == "":
		return "Hãy nhập mật khẩu."
	if tab == Tab.REGISTER:
		var re := RegEx.new()
		re.compile(USERNAME_PATTERN)
		if re.search(u) == null:
			return "Tên tài khoản gồm 3-20 ký tự: chữ không dấu, số hoặc dấu gạch dưới."
		if p.length() < MIN_PASSWORD:
			return "Mật khẩu cần ít nhất %d ký tự." % MIN_PASSWORD
		if p != confirm_edit.text:
			return "Hai lần nhập mật khẩu không khớp."
	return ""


func _submit() -> void:
	if _busy:
		return
	var u := user_edit.text.strip_edges()
	var p := pass_edit.text
	var problem := _validate(u, p)
	if problem != "":
		_set_hint(problem, true)
		return

	_set_busy(true)
	_set_hint("Đang kết nối máy chủ...", false)
	var r: Dictionary
	if tab == Tab.LOGIN:
		r = await NetworkService.login(u, p)
	else:
		r = await NetworkService.register(u, p)
	_set_busy(false)

	if r["ok"]:
		pass_edit.text = ""
		confirm_edit.text = ""
		_set_hint("", false)
		close()
		signed_in.emit()
		return
	var msg: String = r["error"]
	if r["code"] in ["network", "timeout", "tls"]:
		msg += " Bạn vẫn có thể chơi ở chế độ khách."
	_set_hint(msg, true)


func _set_busy(busy: bool) -> void:
	_busy = busy
	submit_button.disabled = busy
	switch_button.disabled = busy
	for e in [user_edit, pass_edit, confirm_edit]:
		e.editable = not busy


func _set_hint(msg: String, is_error: bool) -> void:
	footer_hint.text = msg
	footer_hint.add_theme_color_override("font_color", COLOR_ERROR if is_error else UiStyle.MIST)


# ---------- Dựng giao diện ----------
func _make_caption(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 20)
	l.add_theme_color_override("font_color", UiStyle.INK)
	return l


func _make_edit(placeholder: String, secret: bool) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = placeholder
	e.secret = secret
	e.max_length = 128 if secret else 20
	e.custom_minimum_size = Vector2(0, 52)
	e.add_theme_font_size_override("font_size", 22)
	e.add_theme_color_override("font_color", UiStyle.INK)
	e.add_theme_color_override("font_placeholder_color", UiStyle.MIST)
	e.add_theme_color_override("caret_color", UiStyle.INK)
	e.add_theme_stylebox_override("normal", _edit_style(false))
	e.add_theme_stylebox_override("focus", _edit_style(true))
	e.add_theme_stylebox_override("read_only", _edit_style(false))
	return e


func _edit_style(focused: bool) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(1, 1, 1, 0.55)
	s.border_color = UiStyle.INK if focused else UiStyle.MIST
	s.set_border_width_all(2)
	s.set_corner_radius_all(4)
	s.content_margin_left = 12
	s.content_margin_right = 12
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s


func _make_button(text: String, font_size: int, on_pressed: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 48)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", font_size)
	UiStyle.apply_button(b)
	b.pressed.connect(on_pressed)
	return b
