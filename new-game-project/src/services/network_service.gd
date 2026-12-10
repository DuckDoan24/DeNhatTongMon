extends Node
# Autoload "NetworkService" — đặt SAU SaveService trong Project Settings > Autoload.
#
# Lớp gọi máy chủ (REST/JSON) và giữ phiên đăng nhập. Mọi hàm gọi mạng là bất đồng bộ:
#     var r := await NetworkService.login("ten", "matkhau")
#     if r["ok"]: ... else: hien_thi(r["error"])
#
# Kết quả luôn là Dictionary cùng một dạng, KHÔNG BAO GIỜ ném lỗi:
#   ok: bool            thành công (HTTP 2xx)
#   status: int         mã HTTP, 0 nếu không nhận được phản hồi
#   code: String        "" nếu ok; mã lỗi máy chủ ("username_taken", "precondition_failed"...)
#                       hoặc mã phía client: "network", "timeout", "tls", "bad_response",
#                       "not_logged_in", "request_error"
#   error: String       thông báo tiếng Việt để hiển thị
#   data: Variant       JSON đã parse (Dictionary/Array) hoặc null
#   headers: Dictionary tên header viết thường -> giá trị
#   revision: int       số từ header ETag (-1 nếu không có); với lỗi 412 là revision hiện tại trên máy chủ
#   retry_after: int    giây cần chờ (khi bị 429), 0 nếu không có
#
# Chơi offline (khách) không cần gì ở đây: hàm cần đăng nhập trả ngay "not_logged_in" mà không chạm mạng.

signal auth_changed(logged_in: bool)     # đăng nhập, đăng xuất, hoặc phiên bị hủy
signal session_expired                   # máy chủ báo token hết hạn/bị hủy (đã tự xóa phiên)
signal connectivity_changed(online: bool)

const DEFAULT_SERVER_URL := "https://denhattongmon.onrender.com"   # TODO: đổi thành địa chỉ thật (https://...)
const SESSION_FILE := "user://account.cfg"
const REQUEST_TIMEOUT := 10.0            # giây cho mỗi lần gửi
const MAX_RETRIES_SAFE := 2              # số lần thử lại thêm cho GET khi lỗi mạng hoặc 502/503/504
const RETRY_BASE_DELAY := 0.5            # 0,5s rồi 1s (nhân đôi mỗi lần)

const NEW_SLOT := -1                     # put_save: tạo slot mới (If-None-Match: *)
const ANY_REVISION := -2                 # put_save / delete_save: bỏ qua kiểm tra revision (If-Match: *)

const HTTP_METHODS := {
	"GET": HTTPClient.METHOD_GET,
	"POST": HTTPClient.METHOD_POST,
	"PUT": HTTPClient.METHOD_PUT,
	"DELETE": HTTPClient.METHOD_DELETE,
}

var server_url := DEFAULT_SERVER_URL
var username := ""
var user_id := 0
var token := ""
var token_expires_at := 0
var online := true      # false khi lần gọi gần nhất lỗi mạng; true khi nhận được bất kỳ phản hồi nào


func _ready() -> void:
	server_url = DEFAULT_SERVER_URL.rstrip("/")
	restore_session()


# ---------------------------------------------------------------- Phiên đăng nhập
func is_logged_in() -> bool:
	return token != "" and token_expires_at > Time.get_unix_time_from_system()


# Đọc phiên đã lưu (token chỉ dùng được với đúng máy chủ đã cấp nó). Không gọi mạng.
func restore_session() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SESSION_FILE) != OK:
		return
	var expires := int(cfg.get_value("session", "expires_at", 0))
	if str(cfg.get_value("session", "server_url", "")) != server_url or expires <= Time.get_unix_time_from_system():
		_clear_session()
		return
	var was_logged_in := is_logged_in()
	token = str(cfg.get_value("session", "token", ""))
	username = str(cfg.get_value("session", "username", ""))
	user_id = int(cfg.get_value("session", "user_id", 0))
	token_expires_at = expires
	if is_logged_in() != was_logged_in:
		auth_changed.emit(is_logged_in())


func _set_session(data: Dictionary) -> void:
	token = str(data["token"])
	username = str(data["username"])
	user_id = int(data["user_id"])
	token_expires_at = int(data["expires_at"])
	var cfg := ConfigFile.new()
	cfg.set_value("session", "server_url", server_url)
	cfg.set_value("session", "token", token)
	cfg.set_value("session", "username", username)
	cfg.set_value("session", "user_id", user_id)
	cfg.set_value("session", "expires_at", token_expires_at)
	cfg.save(SESSION_FILE)       # token lưu dạng thường trong user://, như đa số game
	auth_changed.emit(true)


func _clear_session() -> void:
	var was_logged_in := token != ""
	token = ""
	username = ""
	user_id = 0
	token_expires_at = 0
	if FileAccess.file_exists(SESSION_FILE):
		DirAccess.remove_absolute(SESSION_FILE)
	if was_logged_in:
		auth_changed.emit(false)


# ---------------------------------------------------------------- Tài khoản
func ping() -> Dictionary:
	return await request_api("GET", "/health", null, {"auth": false, "timeout": 5.0, "retries": 0})


func register(p_username: String, password: String) -> Dictionary:
	var r := await request_api("POST", "/api/register",
			{"username": p_username, "password": password}, {"auth": false})
	if r["ok"]:
		_set_session(r["data"])
	return r


func login(p_username: String, password: String) -> Dictionary:
	var r := await request_api("POST", "/api/login",
			{"username": p_username, "password": password}, {"auth": false})
	if r["ok"]:
		_set_session(r["data"])
	return r


# Luôn xóa phiên cục bộ, kể cả khi không báo được cho máy chủ (offline).
func logout() -> Dictionary:
	var r := _result()
	r["ok"] = true
	if is_logged_in():
		r = await request_api("POST", "/api/logout", null, {"timeout": 5.0, "retries": 0})
	_clear_session()
	return r


# Hỏi máy chủ token còn dùng được không (gọi khi mở game nếu đã đăng nhập).
# Nếu máy chủ trả 401, phiên bị xóa và session_expired được phát.
func validate_session() -> Dictionary:
	return await request_api("GET", "/api/me")


# ---------------------------------------------------------------- Bản lưu trên máy chủ
# quick = true: chờ tối đa 5 giây và không thử lại (dùng khi người chơi đang đợi, vd. mở cửa sổ Tải game)
func list_saves(quick: bool = false) -> Dictionary:
	var opts := {"timeout": 5.0, "retries": 0} if quick else {}
	return await request_api("GET", "/api/saves", null, opts)       # data["saves"]: [{slot, revision, updated_at, meta, checksum}]


# Thành công: data là envelope {version, meta, checksum, body}, revision là ETag.
func get_save(slot: int) -> Dictionary:
	return await request_api("GET", "/api/saves/%d" % slot)


# expected_revision:
#   NEW_SLOT      tạo mới; nếu slot đã có máy chủ trả 412
#   ANY_REVISION  ghi đè bất kể revision (người chơi đã chọn giữ bản máy chủ -> bản cục bộ)
#   N >= 0        ghi đè nếu máy chủ còn đúng revision N; khác thì 412 (data["current"] là bản trên máy chủ)
# Mặc định KHÔNG tự thử lại: nếu mất phản hồi sau khi máy chủ đã ghi, thử lại sẽ ra 412.
# Bước đồng bộ xử lý bằng cách so checksum của "current" với bản cục bộ.
func put_save(slot: int, envelope: Dictionary, expected_revision: int = NEW_SLOT) -> Dictionary:
	return await request_api("PUT", "/api/saves/%d" % slot, envelope,
			{"headers": _precondition_headers(expected_revision), "timeout": 20.0})


func delete_save(slot: int, expected_revision: int = ANY_REVISION) -> Dictionary:
	var headers := {}
	if expected_revision != NEW_SLOT:
		headers = _precondition_headers(expected_revision)
	return await request_api("DELETE", "/api/saves/%d" % slot, null, {"headers": headers})


func _precondition_headers(expected_revision: int) -> Dictionary:
	if expected_revision == NEW_SLOT:
		return {"If-None-Match": "*"}
	if expected_revision == ANY_REVISION:
		return {"If-Match": "*"}
	return {"If-Match": "\"%d\"" % expected_revision}


# ---------------------------------------------------------------- Gửi yêu cầu
# opts: auth (mặc định true), timeout (giây), retries (số lần thử lại thêm),
#       headers (Dictionary header bổ sung).
# Mặc định chỉ GET được tự thử lại; POST/PUT/DELETE không (tránh thực hiện hai lần).
func request_api(method: String, path: String, body = null, opts: Dictionary = {}) -> Dictionary:
	var use_auth: bool = opts.get("auth", true)
	if use_auth and not is_logged_in():
		return _fail("not_logged_in", "Bạn chưa đăng nhập.")

	var timeout: float = opts.get("timeout", REQUEST_TIMEOUT)
	var retries: int = opts.get("retries", MAX_RETRIES_SAFE if method == "GET" else 0)

	var headers := PackedStringArray(["Accept: application/json"])
	var payload := ""
	if body != null:
		payload = JSON.stringify(body)
		headers.append("Content-Type: application/json")
	if use_auth:
		headers.append("Authorization: Bearer " + token)
	var extra: Dictionary = opts.get("headers", {})
	for key in extra:
		headers.append("%s: %s" % [key, extra[key]])

	var url := server_url + path
	var attempt := 0
	var result := {}
	while true:
		result = await _send_once(method, url, headers, payload, timeout)
		if attempt >= retries or not _should_retry(result):
			break
		attempt += 1
		await get_tree().create_timer(RETRY_BASE_DELAY * pow(2.0, attempt - 1)).timeout

	_update_online(result)
	if use_auth and result["status"] == 401 and result["code"] == "unauthorized":
		_clear_session()                 # token hết hạn hoặc bị hủy ở máy chủ
		session_expired.emit()
	return result


func _should_retry(result: Dictionary) -> bool:
	if result["ok"]:
		return false
	return result["code"] in ["network", "timeout"] or result["status"] in [502, 503, 504]


func _send_once(method: String, url: String, headers: PackedStringArray, payload: String, timeout: float) -> Dictionary:
	var http := HTTPRequest.new()
	http.timeout = timeout
	add_child(http)
	var err := http.request(url, headers, HTTP_METHODS[method], payload)
	if err != OK:
		http.queue_free()
		return _fail("request_error", "Không gửi được yêu cầu (%s)." % error_string(err))
	var res: Array = await http.request_completed       # [result, response_code, headers, body]
	http.queue_free()
	return _parse_response(int(res[0]), int(res[1]), res[2], res[3])


func _parse_response(result_code: int, status: int, raw_headers: PackedStringArray, raw_body: PackedByteArray) -> Dictionary:
	if result_code != HTTPRequest.RESULT_SUCCESS:
		if result_code == HTTPRequest.RESULT_TIMEOUT:
			return _fail("timeout", "Máy chủ phản hồi quá lâu.")
		if result_code == HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR:
			return _fail("tls", "Không thiết lập được kết nối an toàn (HTTPS).")
		return _fail("network", "Không kết nối được máy chủ.")

	var r := _result()
	r["status"] = status
	for line in raw_headers:
		var i := line.find(":")
		if i > 0:
			r["headers"][line.substr(0, i).strip_edges().to_lower()] = line.substr(i + 1).strip_edges()
	r["revision"] = _revision_from(r["headers"])
	r["retry_after"] = int(r["headers"].get("retry-after", "0"))

	var text := raw_body.get_string_from_utf8()
	var parsed := false
	if text != "":
		var json := JSON.new()           # dùng JSON.new() để không in lỗi ra console khi không phải JSON
		if json.parse(text) == OK:
			r["data"] = json.data
			parsed = true

	if status >= 200 and status < 300:
		if text != "" and not parsed:
			return _fail("bad_response", "Phản hồi từ máy chủ không hợp lệ.", status)
		r["ok"] = true
		return r

	if r["data"] is Dictionary:
		r["code"] = str(r["data"].get("error", "http_%d" % status))
		r["error"] = str(r["data"].get("message", "Máy chủ báo lỗi (%d)." % status))
	else:
		r["code"] = "http_%d" % status
		r["error"] = "Máy chủ báo lỗi (%d)." % status
	return r


func _revision_from(headers: Dictionary) -> int:
	var raw: String = str(headers.get("etag", "")).trim_prefix("W/").strip_edges().trim_prefix("\"").trim_suffix("\"")
	return int(raw) if raw.is_valid_int() else -1


func _update_online(result: Dictionary) -> void:
	var now_online := online
	if int(result["status"]) > 0:
		now_online = true
	elif result["code"] in ["network", "timeout", "tls"]:
		now_online = false
	if now_online != online:
		online = now_online
		connectivity_changed.emit(online)


func _result() -> Dictionary:
	return {"ok": false, "status": 0, "code": "", "error": "", "data": null,
			"headers": {}, "revision": -1, "retry_after": 0}


func _fail(code: String, message: String, status: int = 0) -> Dictionary:
	var r := _result()
	r["code"] = code
	r["error"] = message
	r["status"] = status
	return r
