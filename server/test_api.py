import hashlib
import json
import os
import secrets
import tempfile

os.environ["GAME_DB"] = os.path.join(tempfile.mkdtemp(), "test.db")   # DB tạm, không đụng dữ liệu thật

import pytest
from fastapi.testclient import TestClient

import main


@pytest.fixture(scope="module")
def client():
    with TestClient(main.app) as c:
        yield c


@pytest.fixture(autouse=True)
def reset_throttle():
    main._attempts.clear()


def new_user(client, password="matkhau123"):
    name = "user_" + secrets.token_hex(4)
    r = client.post("/api/register", json={"username": name, "password": password})
    assert r.status_code == 201, r.text
    data = r.json()
    return name, password, {"Authorization": "Bearer " + data["token"]}


def envelope(state: dict, revision=1) -> dict:
    # Giống SaveService: body là chuỗi JSON UTF-8, checksum = sha256 của chuỗi đó
    body = json.dumps(state, sort_keys=True, separators=(",", ":"), ensure_ascii=False)
    return {
        "version": 1,
        "meta": {"sect_name": state.get("sect_name", ""), "month": state.get("month", 1), "revision": revision},
        "checksum": hashlib.sha256(body.encode("utf-8")).hexdigest(),
        "body": body,
    }


STATE = {"sect_name": "Huyền Thanh Môn", "month": 5, "spirit_stones": 777}


# ---------- Tài khoản ----------
def test_health(client):
    assert client.get("/health").json()["status"] == "ok"


def test_register_login_me_logout(client):
    name, pw, headers = new_user(client)
    assert client.get("/api/me", headers=headers).json()["username"] == name

    r = client.post("/api/login", json={"username": name.upper(), "password": pw})   # không phân biệt hoa thường
    assert r.status_code == 200
    token2 = {"Authorization": "Bearer " + r.json()["token"]}
    assert client.get("/api/me", headers=token2).status_code == 200

    assert client.post("/api/logout", headers=token2).status_code == 204
    assert client.get("/api/me", headers=token2).status_code == 401
    assert client.get("/api/me", headers=headers).status_code == 200      # phiên khác vẫn sống


def test_register_validation_and_duplicate(client):
    name, _, _ = new_user(client)
    r = client.post("/api/register", json={"username": name, "password": "matkhau123"})
    assert r.status_code == 409 and r.json()["error"] == "username_taken"
    r = client.post("/api/register", json={"username": "a b", "password": "matkhau123"})
    assert r.status_code == 422 and r.json()["error"] == "invalid_request"
    r = client.post("/api/register", json={"username": "hople123", "password": "ngan"})
    assert r.status_code == 422


def test_login_wrong_password_and_throttle(client):
    name, _, _ = new_user(client)
    for _ in range(5):
        r = client.post("/api/login", json={"username": name, "password": "sai-mat-khau"})
        assert r.status_code == 401 and r.json()["error"] == "bad_credentials"
    r = client.post("/api/login", json={"username": name, "password": "sai-mat-khau"})
    assert r.status_code == 429 and "Retry-After" in r.headers
    r = client.post("/api/login", json={"username": "khong_ton_tai", "password": "x"})
    assert r.status_code == 401        # tên lạ cho cùng thông báo như sai mật khẩu


def test_requires_token(client):
    assert client.get("/api/saves").status_code == 401
    assert client.get("/api/saves", headers={"Authorization": "Bearer rac"}).status_code == 401


# ---------- Bản lưu ----------
def test_saves_flow_with_etag(client):
    _, _, h = new_user(client)
    assert client.get("/api/saves", headers=h).json() == {"saves": []}
    assert client.get("/api/saves/1", headers=h).status_code == 404

    env = envelope(STATE)
    # Thiếu điều kiện -> 428
    assert client.put("/api/saves/1", json=env, headers=h).status_code == 428
    # Tạo mới
    r = client.put("/api/saves/1", json=env, headers={**h, "If-None-Match": "*"})
    assert r.status_code == 201 and r.headers["ETag"] == '"1"' and r.json()["revision"] == 1

    # Đọc lại: giống hệt, kể cả tiếng Việt
    g = client.get("/api/saves/1", headers=h)
    assert g.status_code == 200 and g.headers["ETag"] == '"1"'
    assert g.json() == env
    assert hashlib.sha256(g.json()["body"].encode("utf-8")).hexdigest() == env["checksum"]

    # Danh sách
    lst = client.get("/api/saves", headers=h).json()["saves"]
    assert len(lst) == 1 and lst[0]["slot"] == 1 and lst[0]["meta"]["sect_name"] == "Huyền Thanh Môn"

    # Ghi đè đúng revision
    env2 = envelope({**STATE, "month": 6}, revision=2)
    r = client.put("/api/saves/1", json=env2, headers={**h, "If-Match": '"1"'})
    assert r.status_code == 200 and r.json()["revision"] == 2

    # Ghi đè với revision cũ -> 412 kèm thông tin bản hiện tại
    r = client.put("/api/saves/1", json=envelope({**STATE, "month": 7}), headers={**h, "If-Match": '"1"'})
    assert r.status_code == 412 and r.json()["error"] == "precondition_failed"
    assert r.json()["current"]["revision"] == 2 and r.headers["ETag"] == '"2"'

    # Tạo mới lên slot đã có -> 412; If-Match lên slot trống -> 412
    assert client.put("/api/saves/1", json=env2, headers={**h, "If-None-Match": "*"}).status_code == 412
    assert client.put("/api/saves/2", json=env2, headers={**h, "If-Match": '"1"'}).status_code == 412

    # Xóa có điều kiện
    assert client.delete("/api/saves/1", headers={**h, "If-Match": '"1"'}).status_code == 412
    assert client.delete("/api/saves/1", headers={**h, "If-Match": '"2"'}).status_code == 204
    assert client.get("/api/saves/1", headers=h).status_code == 404


def test_rejects_bad_payloads(client):
    _, _, h = new_user(client)
    create = {**h, "If-None-Match": "*"}

    bad = envelope(STATE)
    bad["body"] = bad["body"].replace("777", "999")                   # sửa tay, giữ checksum cũ
    r = client.put("/api/saves/1", json=bad, headers=create)
    assert r.status_code == 400 and r.json()["error"] == "bad_checksum"

    body = "không phải json"
    r = client.put("/api/saves/1", headers=create, json={
        "version": 1, "meta": {}, "checksum": hashlib.sha256(body.encode()).hexdigest(), "body": body})
    assert r.status_code == 400 and r.json()["error"] == "bad_body"

    assert client.put("/api/saves/4", json=envelope(STATE), headers=create).status_code == 422   # slot ngoài 0..3
    assert client.put("/api/saves/1", json={"foo": 1}, headers=create).status_code == 422

    big = envelope({"x": "a" * (main.MAX_BODY_CHARS + 10)})
    assert client.put("/api/saves/1", json=big, headers=create).status_code == 413


def test_saves_are_isolated_between_users(client):
    _, _, a = new_user(client)
    _, _, b = new_user(client)
    assert client.put("/api/saves/0", json=envelope(STATE), headers={**a, "If-None-Match": "*"}).status_code == 201
    assert client.get("/api/saves/0", headers=b).status_code == 404
    assert client.get("/api/saves", headers=b).json() == {"saves": []}
    assert client.delete("/api/saves/0", headers=b).status_code == 404
    # B tạo cùng slot không đụng tới A
    assert client.put("/api/saves/0", json=envelope({**STATE, "month": 9}),
                      headers={**b, "If-None-Match": "*"}).status_code == 201
    assert json.loads(client.get("/api/saves/0", headers=a).json()["body"])["month"] == 5
