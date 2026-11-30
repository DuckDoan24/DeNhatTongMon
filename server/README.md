# Máy chủ Đệ Nhất Tông Môn (FastAPI + SQLite)

Cần Python 3.9 trở lên.

## Chạy trên máy bạn
```bash
cd server
python -m venv .venv
.venv\Scripts\activate          # Windows;  macOS/Linux: source .venv/bin/activate
pip install -r requirements-dev.txt
pytest -q                        # 8 test phải qua
uvicorn main:app --host 127.0.0.1 --port 8000
```
Dữ liệu nằm ở `data/game.db` (đổi bằng biến môi trường `GAME_DB`). Tài liệu API tự sinh: http://127.0.0.1:8000/docs

Biến môi trường: `GAME_DB` (đường dẫn DB), `SESSION_TTL_DAYS` (mặc định 30).

## Giao thức
REST + JSON UTF-8. Lỗi luôn có dạng `{"error": "<mã>", "message": "<tiếng Việt>"}`.
Xác thực: `Authorization: Bearer <token>` (token ngẫu nhiên, máy chủ chỉ lưu băm SHA-256, hết hạn sau 30 ngày).

| Phương thức, đường dẫn | Việc | Mã trả về |
|---|---|---|
| GET `/health` | Kiểm tra máy chủ sống (client dùng để phát hiện offline) | 200 |
| POST `/api/register` `{username, password}` | Đăng ký, trả token luôn | 201, 409 tên trùng, 422 sai định dạng, 429 |
| POST `/api/login` `{username, password}` | Đăng nhập | 200, 401, 429 (5 lần sai / 5 phút) |
| POST `/api/logout` | Hủy token hiện tại | 204 |
| GET `/api/me` | Kiểm tra token còn hiệu lực | 200, 401 |
| GET `/api/saves` | Danh sách slot đã có: slot, revision, updated_at, meta, checksum | 200 |
| GET `/api/saves/{slot}` | Tải bản lưu (đúng cấu trúc file `{version, meta, checksum, body}`), header `ETag` | 200, 404 |
| PUT `/api/saves/{slot}` | Ghi bản lưu, có điều kiện (bên dưới) | 201 tạo mới, 200 ghi đè, 400, 412, 413, 428 |
| DELETE `/api/saves/{slot}` | Xóa, `If-Match` tùy chọn | 204, 404, 412 |

Slot 0..3 khớp `SaveService` (0 = tự lưu, 1-3 = thủ công).

### Xung đột bản lưu (ETag)
`revision` do máy chủ tăng mỗi lần ghi và trả trong header `ETag: "N"`.
- Tạo slot mới: gửi `If-None-Match: *`.
- Ghi đè: gửi `If-Match: "N"` (N là revision client đã biết).
- Không khớp: máy chủ trả **412** kèm `current` (revision, updated_at, meta, checksum của bản trên máy chủ) để client hỏi người chơi giữ bản nào. Muốn ghi đè bản máy chủ, gửi lại với `If-Match` bằng revision trong `current`.
- Thiếu cả hai header: **428**.
- Kiểm tra và ghi nằm trong một transaction `BEGIN IMMEDIATE`, nên hai thiết bị ghi cùng lúc không đè nhau.

Máy chủ cũng kiểm tra `sha256(body) == checksum` và `body` là JSON object; sai thì trả 400.

## Thử nhanh bằng curl
```bash
curl -X POST http://127.0.0.1:8000/api/register -H "Content-Type: application/json" \
     -d '{"username":"toi_test","password":"matkhau123"}'
curl http://127.0.0.1:8000/api/saves -H "Authorization: Bearer <token>"
```

## Triển khai (HTTPS)
Chạy uvicorn ở 127.0.0.1 và đặt Caddy phía trước (tự cấp chứng chỉ Let's Encrypt, cần một tên miền trỏ về máy chủ):
```
game.example.com {
    reverse_proxy 127.0.0.1:8000
}
```
Chạy uvicorn với `--proxy-headers` để bộ giới hạn thử đăng nhập thấy IP thật:
`uvicorn main:app --host 127.0.0.1 --port 8000 --proxy-headers`
Dùng một tiến trình uvicorn duy nhất (bộ giới hạn thử lưu trong bộ nhớ). Sao lưu bằng cách chép `data/game.db`.

## Giới hạn đã biết
- Giới hạn kích thước request dựa vào Content-Length; reverse proxy nên đặt thêm giới hạn (Caddy: `request_body { max_size 2MB }`).
- Chưa có đổi mật khẩu, quên mật khẩu, xóa tài khoản.
- Bản lưu không được ký: ai có tài khoản đều tự sửa bản lưu của mình được (checksum chỉ chống hỏng file).
