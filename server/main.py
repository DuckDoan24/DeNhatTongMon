"""Máy chủ tài khoản và lưu tiến trình cho "Đệ Nhất Tông Môn" (FastAPI + SQLite).

Chạy:  uvicorn main:app --host 127.0.0.1 --port 8000
Giao thức: REST, JSON (UTF-8). Dùng HTTPS khi triển khai thật (xem README.md).
Xác thực: Authorization: Bearer <token>. Xử lý xung đột bản lưu: ETag / If-Match / If-None-Match.
"""
import hashlib
import hmac
import json
import os
import secrets
import sqlite3
import time
from collections import defaultdict, deque
from contextlib import asynccontextmanager
from typing import Optional

from fastapi import Depends, FastAPI, Header, HTTPException, Path, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse, Response
from pydantic import BaseModel, Field
from starlette.exceptions import HTTPException as StarletteHTTPException

DB_PATH = os.environ.get("GAME_DB", "data/game.db")
SESSION_TTL = int(os.environ.get("SESSION_TTL_DAYS", "30")) * 86400
SLOT_MAX = 3                      # slot 0..3 khớp SaveService phía client (0 = tự lưu)
MAX_BODY_CHARS = 1_000_000        # nội dung một bản lưu
MAX_REQUEST_BYTES = 2_000_000     # kích thước request tối đa (kiểm tra qua Content-Length)

SCHEMA = """
CREATE TABLE IF NOT EXISTS users (
    id         INTEGER PRIMARY KEY AUTOINCREMENT,
    username   TEXT NOT NULL UNIQUE COLLATE NOCASE,
    pw_hash    TEXT NOT NULL,
    created_at INTEGER NOT NULL
);
CREATE TABLE IF NOT EXISTS sessions (
    token_hash TEXT PRIMARY KEY,
    user_id    INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    created_at INTEGER NOT NULL,
    expires_at INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_sessions_user ON sessions(user_id);
CREATE TABLE IF NOT EXISTS saves (
    user_id    INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    slot       INTEGER NOT NULL CHECK (slot BETWEEN 0 AND 3),
    revision   INTEGER NOT NULL,      -- do máy chủ tăng, dùng làm ETag
    version    INTEGER NOT NULL,      -- version cấu trúc bản lưu của client
    meta       TEXT NOT NULL,
    checksum   TEXT NOT NULL,
    body       TEXT NOT NULL,
    updated_at INTEGER NOT NULL,
    PRIMARY KEY (user_id, slot)
);
"""


# ---------------------------------------------------------------- Cơ sở dữ liệu
def connect() -> sqlite3.Connection:
    db = sqlite3.connect(DB_PATH, isolation_level=None, check_same_thread=False)  # tự quản lý transaction
    db.row_factory = sqlite3.Row
    db.execute("PRAGMA foreign_keys=ON")
    db.execute("PRAGMA busy_timeout=5000")
    return db


def init_db() -> None:
    folder = os.path.dirname(DB_PATH)
    if folder:
        os.makedirs(folder, exist_ok=True)
    db = connect()
    db.execute("PRAGMA journal_mode=WAL")
    db.executescript(SCHEMA)
    db.close()


def get_db():
    db = connect()
    try:
        yield db
    finally:
        db.close()


@asynccontextmanager
async def lifespan(_app: FastAPI):
    init_db()
    yield


app = FastAPI(title="Đệ Nhất Tông Môn API", version="1.0", lifespan=lifespan)


# ---------------------------------------------------------------- Lỗi thống nhất
# Mọi lỗi trả về {"error": "<mã>", "message": "<tiếng Việt>"} để client hiển thị trực tiếp.
def fail(status: int, code: str, message: str, headers: Optional[dict] = None, **extra):
    raise HTTPException(status_code=status, detail={"error": code, "message": message, **extra}, headers=headers)


@app.exception_handler(StarletteHTTPException)
async def http_error_handler(_request: Request, exc: StarletteHTTPException):
    detail = exc.detail if isinstance(exc.detail, dict) else {"error": "http_error", "message": str(exc.detail)}
    return JSONResponse(detail, status_code=exc.status_code, headers=getattr(exc, "headers", None))


@app.exception_handler(RequestValidationError)
async def validation_error_handler(_request: Request, _exc: RequestValidationError):
    return JSONResponse({"error": "invalid_request", "message": "Dữ liệu gửi lên không hợp lệ."}, status_code=422)


@app.middleware("http")
async def limit_request_size(request: Request, call_next):
    length = request.headers.get("content-length")
    if length and length.isdigit() and int(length) > MAX_REQUEST_BYTES:
        return JSONResponse({"error": "too_large", "message": "Dữ liệu gửi lên quá lớn."}, status_code=413)
    return await call_next(request)


# ---------------------------------------------------------------- Mật khẩu, token, giới hạn thử
def hash_password(password: str) -> str:
    salt = secrets.token_bytes(16)
    dk = hashlib.scrypt(password.encode(), salt=salt, n=2**14, r=8, p=1, dklen=32)
    return f"scrypt$16384$8$1${salt.hex()}${dk.hex()}"


def verify_password(password: str, stored: str) -> bool:
    try:
        _, n, r, p, salt, dk = stored.split("$")
        calc = hashlib.scrypt(password.encode(), salt=bytes.fromhex(salt),
                              n=int(n), r=int(r), p=int(p), dklen=len(dk) // 2)
    except (ValueError, TypeError):
        return False
    return hmac.compare_digest(calc.hex(), dk)


DUMMY_HASH = hash_password("khong-ton-tai")     # để đăng nhập tên không tồn tại cũng tốn thời gian như tên có thật


def token_digest(token: str) -> str:
    return hashlib.sha256(token.encode()).hexdigest()    # DB chỉ giữ băm của token


def issue_token(db: sqlite3.Connection, user_id: int):
    token = secrets.token_urlsafe(32)
    now = int(time.time())
    expires = now + SESSION_TTL
    db.execute("INSERT INTO sessions(token_hash, user_id, created_at, expires_at) VALUES (?,?,?,?)",
               (token_digest(token), user_id, now, expires))
    return token, expires


_attempts = defaultdict(deque)      # khóa -> thời điểm các lần thử (bộ nhớ, mất khi khởi động lại)


def throttle(key: str, limit: int, window: int) -> None:
    now = time.time()
    q = _attempts[key]
    while q and now - q[0] > window:
        q.popleft()
    if len(q) >= limit:
        retry = int(window - (now - q[0])) + 1
        fail(429, "too_many_attempts", "Thử quá nhiều lần, vui lòng đợi %d giây." % retry,
             headers={"Retry-After": str(retry)})


def record_attempt(key: str) -> None:
    _attempts[key].append(time.time())


def client_ip(request: Request) -> str:
    return request.client.host if request.client else "unknown"


def current_user(authorization: Optional[str] = Header(None), db: sqlite3.Connection = Depends(get_db)):
    if not authorization or not authorization.startswith("Bearer "):
        fail(401, "unauthorized", "Cần đăng nhập.", headers={"WWW-Authenticate": "Bearer"})
    digest = token_digest(authorization[7:].strip())
    row = db.execute(
        "SELECT u.id, u.username, s.expires_at FROM sessions s JOIN users u ON u.id = s.user_id "
        "WHERE s.token_hash = ?", (digest,)).fetchone()
    if row is None or row["expires_at"] < time.time():
        fail(401, "unauthorized", "Phiên đăng nhập không hợp lệ hoặc đã hết hạn.",
             headers={"WWW-Authenticate": "Bearer"})
    return {"id": row["id"], "username": row["username"], "token_hash": digest}


# ---------------------------------------------------------------- Tài khoản
class RegisterIn(BaseModel):
    username: str = Field(pattern=r"^[A-Za-z0-9_]{3,20}$")
    password: str = Field(min_length=8, max_length=128)


class LoginIn(BaseModel):
    username: str = Field(min_length=1, max_length=64)
    password: str = Field(min_length=1, max_length=128)


@app.get("/health")
def health():
    return {"status": "ok", "time": int(time.time())}


@app.post("/api/register", status_code=201)
def register(body: RegisterIn, request: Request, db: sqlite3.Connection = Depends(get_db)):
    key = "register:" + client_ip(request)
    throttle(key, limit=10, window=600)
    record_attempt(key)
    try:
        cur = db.execute("INSERT INTO users(username, pw_hash, created_at) VALUES (?,?,?)",
                         (body.username, hash_password(body.password), int(time.time())))
    except sqlite3.IntegrityError:
        fail(409, "username_taken", "Tên tài khoản đã tồn tại.")
    token, expires = issue_token(db, cur.lastrowid)
    return {"user_id": cur.lastrowid, "username": body.username, "token": token, "expires_at": expires}


@app.post("/api/login")
def login(body: LoginIn, request: Request, db: sqlite3.Connection = Depends(get_db)):
    key = "login:%s:%s" % (client_ip(request), body.username.lower())
    throttle(key, limit=5, window=300)
    row = db.execute("SELECT id, username, pw_hash FROM users WHERE username = ?", (body.username,)).fetchone()
    ok = verify_password(body.password, row["pw_hash"] if row else DUMMY_HASH)
    if row is None or not ok:
        record_attempt(key)
        fail(401, "bad_credentials", "Sai tên tài khoản hoặc mật khẩu.")
    _attempts.pop(key, None)
    db.execute("DELETE FROM sessions WHERE expires_at < ?", (int(time.time()),))
    token, expires = issue_token(db, row["id"])
    return {"user_id": row["id"], "username": row["username"], "token": token, "expires_at": expires}


@app.post("/api/logout", status_code=204)
def logout(user=Depends(current_user), db: sqlite3.Connection = Depends(get_db)):
    db.execute("DELETE FROM sessions WHERE token_hash = ?", (user["token_hash"],))
    return Response(status_code=204)


@app.get("/api/me")
def me(user=Depends(current_user)):
    return {"user_id": user["id"], "username": user["username"]}


# ---------------------------------------------------------------- Bản lưu
class Envelope(BaseModel):
    """Đúng cấu trúc file của SaveService: {version, meta, checksum, body}."""
    version: int = Field(ge=1)
    meta: dict
    checksum: str = Field(min_length=64, max_length=64)
    body: str = Field(min_length=2)


def etag(revision: int) -> str:
    return '"%d"' % revision


def parse_etag(value: Optional[str]):
    """None nếu không có header, '*' hoặc số revision."""
    if value is None:
        return None
    v = value.strip()
    if v == "*":
        return "*"
    if v.startswith("W/"):
        v = v[2:]
    v = v.strip('"')
    if not v.isdigit():
        fail(400, "bad_etag", "Giá trị If-Match / If-None-Match không hợp lệ.")
    return int(v)


def save_summary(row: sqlite3.Row) -> dict:
    return {"slot": row["slot"], "revision": row["revision"], "updated_at": row["updated_at"],
            "meta": json.loads(row["meta"]), "checksum": row["checksum"]}


@app.get("/api/saves")
def list_saves(user=Depends(current_user), db: sqlite3.Connection = Depends(get_db)):
    rows = db.execute("SELECT slot, revision, updated_at, meta, checksum FROM saves "
                      "WHERE user_id = ? ORDER BY slot", (user["id"],)).fetchall()
    return {"saves": [save_summary(r) for r in rows]}


@app.get("/api/saves/{slot}")
def get_save(slot: int = Path(ge=0, le=SLOT_MAX), user=Depends(current_user),
             db: sqlite3.Connection = Depends(get_db)):
    row = db.execute("SELECT * FROM saves WHERE user_id = ? AND slot = ?", (user["id"], slot)).fetchone()
    if row is None:
        fail(404, "not_found", "Slot này chưa có bản lưu trên máy chủ.")
    envelope = {"version": row["version"], "meta": json.loads(row["meta"]),
                "checksum": row["checksum"], "body": row["body"]}
    return JSONResponse(envelope, headers={"ETag": etag(row["revision"])})


@app.put("/api/saves/{slot}")
def put_save(env: Envelope, slot: int = Path(ge=0, le=SLOT_MAX),
             if_match: Optional[str] = Header(None), if_none_match: Optional[str] = Header(None),
             user=Depends(current_user), db: sqlite3.Connection = Depends(get_db)):
    # 1) Kiểm tra nội dung
    if len(env.body) > MAX_BODY_CHARS:
        fail(413, "too_large", "Bản lưu quá lớn.")
    if hashlib.sha256(env.body.encode("utf-8")).hexdigest() != env.checksum.lower():
        fail(400, "bad_checksum", "Checksum không khớp nội dung bản lưu.")
    try:
        parsed = json.loads(env.body)
    except ValueError:
        parsed = None
    if not isinstance(parsed, dict):
        fail(400, "bad_body", "Nội dung bản lưu không phải JSON hợp lệ.")

    im = parse_etag(if_match)
    inm = parse_etag(if_none_match)
    now = int(time.time())

    # 2) Kiểm tra điều kiện và ghi trong một transaction để hai thiết bị không ghi chồng nhau
    db.execute("BEGIN IMMEDIATE")
    try:
        row = db.execute("SELECT slot, revision, updated_at, meta, checksum FROM saves "
                         "WHERE user_id = ? AND slot = ?", (user["id"], slot)).fetchone()

        def conflict():
            current = save_summary(row) if row else None
            headers = {"ETag": etag(row["revision"])} if row else None
            fail(412, "precondition_failed",
                 "Bản lưu trên máy chủ đã thay đổi hoặc không khớp với bản bạn đang giữ.",
                 headers=headers, current=current)

        if row is None:
            if im is not None:
                conflict()                      # client tưởng slot đã có, thực tế trống
            if inm != "*":
                fail(428, "precondition_required", "Thiếu If-None-Match: * khi tạo bản lưu mới.")
            revision, created = 1, True
        else:
            if inm == "*":
                conflict()                      # client tưởng slot trống, thực tế đã có
            if im is None:
                fail(428, "precondition_required", "Thiếu If-Match khi ghi đè bản lưu.")
            if im != "*" and im != row["revision"]:
                conflict()
            revision, created = row["revision"] + 1, False

        db.execute("INSERT OR REPLACE INTO saves(user_id, slot, revision, version, meta, checksum, body, updated_at) "
                   "VALUES (?,?,?,?,?,?,?,?)",
                   (user["id"], slot, revision, env.version, json.dumps(env.meta, ensure_ascii=False),
                    env.checksum.lower(), env.body, now))
        db.execute("COMMIT")
    except BaseException:
        if db.in_transaction:
            db.execute("ROLLBACK")
        raise

    return JSONResponse({"slot": slot, "revision": revision, "updated_at": now},
                        status_code=201 if created else 200, headers={"ETag": etag(revision)})


@app.delete("/api/saves/{slot}", status_code=204)
def delete_save(slot: int = Path(ge=0, le=SLOT_MAX), if_match: Optional[str] = Header(None),
                user=Depends(current_user), db: sqlite3.Connection = Depends(get_db)):
    im = parse_etag(if_match)
    db.execute("BEGIN IMMEDIATE")
    try:
        row = db.execute("SELECT revision FROM saves WHERE user_id = ? AND slot = ?",
                         (user["id"], slot)).fetchone()
        if row is None:
            fail(404, "not_found", "Slot này chưa có bản lưu trên máy chủ.")
        if im is not None and im != "*" and im != row["revision"]:
            fail(412, "precondition_failed", "Bản lưu trên máy chủ đã thay đổi.",
                 headers={"ETag": etag(row["revision"])})
        db.execute("DELETE FROM saves WHERE user_id = ? AND slot = ?", (user["id"], slot))
        db.execute("COMMIT")
    except BaseException:
        if db.in_transaction:
            db.execute("ROLLBACK")
        raise
    return Response(status_code=204)
