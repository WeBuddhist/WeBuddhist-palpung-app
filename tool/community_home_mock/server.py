#!/usr/bin/env python3
"""A pretend backend for trying the community's section on Home.

Local testing only: it listens on this computer, keeps everything in memory
and checks nothing properly. Never put it online. See README.md.
"""
import base64
import io
import json
import math
import re
import secrets
import struct
import time
import uuid
import wave
from datetime import date, timedelta
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from threading import Lock
from urllib.parse import urlparse

HOST, PORT = "127.0.0.1", 8790
BRAND = Path(__file__).resolve().parents[2] / "brand/palpungacademy/brand.json"
SPACE_ID = json.loads(BRAND.read_text())["BRAND_SPACE_ID"]
LOCK = Lock()


def new_id():
    return str(uuid.uuid4())


# ---- people -----------------------------------------------------------------
PASSWORD = "practice"
MEMBER = {"id": new_id(), "name": "Test Member", "email": "admin@example.com", "status": "member"}
OTHER = {"id": new_id(), "name": "Test Visitor", "email": "visitor@example.com", "status": None}
USERS = {u["id"]: u for u in (MEMBER, OTHER)}

# ---- practices --------------------------------------------------------------
TODAY = date.today()


def make_plan(title, start, days, series=None):
    plan = {"id": new_id(), "title": title, "days": {}, "start": start, "total": days, "series": series}
    for n in range(1, days + 1):
        tasks = []
        for order, (name, text) in enumerate([
            ("སྐྱབས་འགྲོ།", "སངས་རྒྱས་ཆོས་དང་ཚོགས་ཀྱི་མཆོག་རྣམས་ལ།\n\nབྱང་ཆུབ་བར་དུ་བདག་ནི་སྐྱབས་སུ་མཆི།"),
            ("སྨོན་ལམ།", "སེམས་ཅན་ཐམས་ཅད་བདེ་བ་དང་བདེ་བའི་རྒྱུ་དང་ལྡན་པར་གྱུར་ཅིག"),
        ], 1):
            tasks.append({"id": new_id(), "title": name, "display_order": order, "sub": new_id(),
                          "text": text, "tone": 180 + 30 * n + 60 * order})
        plan["days"][n] = tasks
    return plan


SERIES_ID = new_id()
PLANS = {p["id"]: p for p in [
    make_plan("སངས་རྒྱས་ནང་ནས་རྙེད་པ། (ཚོད་ལྟ།)", TODAY - timedelta(days=1), 30, SERIES_ID),
    make_plan("དགོང་མོའི་སྨོན་ལམ། (ཚོད་ལྟ།)", TODAY - timedelta(days=3), 7),
]}
JOINED = {}  # user id -> plan ids
DONE = {}  # user id -> sub-task ids


def tone(freq, seconds=6, rate=16000):
    """A soft bell-like sound standing in for a recording."""
    out = io.BytesIO()
    with wave.open(out, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes(b"".join(
            struct.pack("<h", int(9000 * math.exp(-(i % (2 * rate)) / rate) * math.sin(2 * math.pi * freq * i / rate)))
            for i in range(seconds * rate)))
    return out.getvalue()


# ---- answers ----------------------------------------------------------------
def token(uid, minutes):
    def part(data):
        return base64.urlsafe_b64encode(json.dumps(data).encode()).decode().rstrip("=")
    exp = int(time.time()) + minutes * 60
    return f"{part({'alg': 'none'})}.{part({'sub': uid, 'exp': exp, 'jti': secrets.token_hex(4)})}.test"


def subject(tok):
    try:
        body = tok.split(".")[1]
        claims = json.loads(base64.urlsafe_b64decode(body + "=" * (-len(body) % 4)))
        return claims["sub"] if claims["exp"] > time.time() else None
    except (IndexError, KeyError, ValueError):
        return None


def space(uid, space_id):
    status = USERS[uid]["status"] if uid else None
    return {"id": space_id, "slug": "test-community", "group_type": "COMMUNITY", "is_public": False,
            "metadata": {"title": "Discovering the Buddha within (test)", "description": "A sample community."},
            "avatar_url": None, "banner_url": None, "is_following": status == "member", "tags": [],
            "social_links": [], "series": [], "joiner_count": 2, "member_count": 2, "follower_count": 0,
            "my_join_request_status": "PENDING" if status == "pending" else None}


def session(uid):
    user = USERS[uid]
    return {"user": {"name": user["name"], "avatar_url": None},
            "auth": {"access_token": token(uid, 60), "refresh_token": token(uid, 60 * 24), "token_type": "Bearer"}}


def practice_plan(p):
    return {"id": p["id"], "title": p["title"], "description": "", "language": "bo", "total_days": p["total"],
            "start_date": f"{p['start']}T00:00:00Z", "series_id": p["series"]}


def practices():
    main = next(p for p in PLANS.values() if p["series"])
    items = [{"type": "series", "series": {"id": SERIES_ID, "metadata": {"title": main["title"]}, "plan_count": 1,
                                           "total_days": main["total"], "start_date": f"{main['start']}T00:00:00Z"}}]
    items += [{"type": "plan", "plan": practice_plan(p)} for p in PLANS.values() if not p["series"]]
    return {"practices": items, "total": len(items), "skip": 0, "limit": 50}


def day_json(uid, plan, n):
    done = DONE.get(uid, set())
    tasks = [{"id": t["id"], "title": t["title"], "estimated_time": 1, "display_order": t["display_order"],
              "is_completed": t["sub"] in done,
              "sub_tasks": [{"id": t["sub"], "is_completed": t["sub"] in done, "content_type": "TEXT",
                             "content": t["text"], "display_order": 1,
                             "audio_url": f"http://localhost:{PORT}/audio/{t['tone']}.wav"}]}
             for t in plan["days"][n]]
    return {"id": f"{plan['id']}-{n}", "day_number": n, "tasks": tasks,
            "is_completed": all(t["is_completed"] for t in tasks), "audio_url": None, "videos": []}


class Refuse(Exception):
    def __init__(self, status, detail):
        self.status, self.detail = status, detail


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt, *args):
        print(f"{self.command} {self.path.split('?')[0]} {args[1] if len(args) > 1 else ''}", flush=True)

    def _cors(self):
        self.send_header("Access-Control-Allow-Origin", self.headers.get("Origin", "*"))
        self.send_header("Access-Control-Allow-Headers", self.headers.get("Access-Control-Request-Headers", "*"))
        self.send_header("Access-Control-Allow-Methods", "GET, POST, PUT, PATCH, DELETE, OPTIONS")

    def _send(self, status, body=b"", kind="application/json", extra=()):
        self.send_response(status)
        self._cors()
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(body)))
        for k, v in extra:
            self.send_header(k, v)
        self.end_headers()
        self.wfile.write(body)

    def do_OPTIONS(self):
        self._send(204)

    def _handle(self):
        length = int(self.headers.get("Content-Length") or 0)
        raw = self.rfile.read(length) if length else b""
        path = urlparse(self.path).path
        audio = re.fullmatch(r"/audio/(\d+)\.wav", path)
        if audio:
            return self._audio(tone(int(audio[1])))
        try:
            body = json.loads(raw) if raw else {}
        except ValueError:
            body = {}
        try:
            with LOCK:
                status, data = self._route(re.sub(r"^/api/v\d+", "", path), body)
        except Refuse as r:
            status, data = r.status, {"detail": r.detail}
        self._send(status, b"" if data is None else json.dumps(data, ensure_ascii=False).encode())

    do_GET = do_POST = do_PUT = do_PATCH = do_DELETE = _handle

    def _audio(self, data):
        rng = re.match(r"bytes=(\d+)-(\d*)", self.headers.get("Range") or "")
        if not rng:
            return self._send(200, data, "audio/wav", [("Accept-Ranges", "bytes")])
        start = int(rng[1])
        end = min(int(rng[2]) if rng[2] else len(data) - 1, len(data) - 1)
        self._send(206, data[start:end + 1], "audio/wav",
                   [("Accept-Ranges", "bytes"), ("Content-Range", f"bytes {start}-{end}/{len(data)}")])

    def _user(self):
        uid = subject((self.headers.get("Authorization") or "").removeprefix("Bearer "))
        if uid not in USERS:
            raise Refuse(401, "Invalid or expired token")
        return uid

    def _route(self, path, body):
        get, post = self.command == "GET", self.command == "POST"
        if path == "/health":
            return 204, None
        if post and path == "/auth/login":
            uid = next((u["id"] for u in USERS.values() if u["email"] == body.get("email")), None)
            if uid is None or body.get("password") != PASSWORD:
                raise Refuse(401, "Invalid email or password")
            return 200, session(uid)
        if post and path == "/auth/refresh-token":
            uid = subject(str(body.get("token") or body.get("refresh_token") or ""))
            if not uid or uid not in USERS:
                raise Refuse(401, "Invalid refresh token")
            return 200, {"access_token": token(uid, 60), "token_type": "Bearer"}
        if path.startswith("/auth/"):
            raise Refuse(503, "Not part of the test server")

        if path == "/spaces/practices":
            self._user()
            return 200, practices()
        if path == "/users/info":
            user = USERS[self._user()]
            return 200, {"id": user["id"], "firstname": user["name"], "lastname": "", "email": user["email"],
                         "username": user["name"].lower().replace(" ", "_"), "educations": [],
                         "social_profiles": [], "followers": 0, "following": 0, "onboarding_completed": True}
        if path == "/users/me/joined/author/groups":
            uid = self._user()
            groups = [space(uid, SPACE_ID)] if USERS[uid]["status"] == "member" else []
            return 200, {"groups": groups, "total": len(groups), "skip": 0, "limit": 20}
        m = re.fullmatch(r"/author/groups/([^/]+)", path)
        if m and get and m[1] == SPACE_ID:
            return 200, space(subject((self.headers.get("Authorization") or "").removeprefix("Bearer ")), SPACE_ID)
        if post and path == f"/author/groups/{SPACE_ID}/join-requests":
            USERS[self._user()]["status"] = "pending"
            return 201, {"status": "PENDING"}
        found = self._plans(path, body, get, post)
        if found:
            return found
        # The rest of Home shows its own empty or error state.
        raise Refuse(404, "Not part of the test server")

    def _plans(self, path, body, get, post):
        if path in ("/users/me/series", "/users/me/plans"):
            uid = self._user()
            mine = JOINED.setdefault(uid, set())
            if post and path.endswith("series"):
                mine.update(p["id"] for p in PLANS.values() if p["series"] == body.get("series_id"))
                return 204, None
            if post:
                mine.add(body.get("plan_id"))
                return 204, None
            if path.endswith("series"):
                return 200, {"enrollments": [], "series": [], "total": 0, "skip": 0, "limit": 20}
            series = re.search(r"series_id=([^&]+)", self.path)
            plans = [{**practice_plan(p), "difficulty_level": "BEGINNER", "started_at": f"{p['start']}T00:00:00Z",
                      "tags": []}
                     for p in PLANS.values() if p["id"] in mine and (not series or p["series"] == series[1])]
            return 200, {"plans": plans, "total": len(plans), "skip": 0, "limit": 50}
        m = re.fullmatch(r"/users/me/plan/([^/]+)/days/(\d+)", path)
        if m and get:
            uid = self._user()
            if m[1] not in JOINED.get(uid, ()) or int(m[2]) not in PLANS[m[1]]["days"]:
                raise Refuse(404, "Not enrolled")
            return 200, day_json(uid, PLANS[m[1]], int(m[2]))
        m = re.fullmatch(r"/users/me/plans/([^/]+)/days/completion_status", path)
        if m and get and m[1] in PLANS:
            uid = self._user()
            return 200, {"days": [{"day_number": n, "is_completed": day_json(uid, PLANS[m[1]], n)["is_completed"]}
                                  for n in PLANS[m[1]]["days"]]}
        m = re.fullmatch(r"/users/me/sub-tasks/([^/]+)/complete", path)
        if m and post:
            DONE.setdefault(self._user(), set()).add(m[1])
            return 204, None
        return None


if __name__ == "__main__":
    print(f"Test server on http://localhost:{PORT}/api/v1", flush=True)
    print(f"Sign in with email: {MEMBER['email']} (member) or {OTHER['email']} (not yet), password {PASSWORD}", flush=True)
    ThreadingHTTPServer((HOST, PORT), Handler).serve_forever()
