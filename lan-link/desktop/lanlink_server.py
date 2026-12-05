#!/usr/bin/env python3
"""
LanLink Desktop Host — برنامج الكمبيوتر.

يعمل كخادم محلي على الشبكة (Wi-Fi/LAN) بدون أي خادم خارجي:
  * HTTP/REST + JSON على منفذ قابل للتخصيص (افتراضي 8765) لتطبيق الهاتف.
  * UDP على المنفذ 8766 للرد على طلبات الاكتشاف التلقائي من الهاتف.
  * لوحة تحكم محلية (http://127.0.0.1:<port>/) تعرض عنوان IP ورمز الاقتران
    وحالة الاتصال والسجل والملفات المستلمة، ولا تُفتح إلا من نفس الجهاز.

يعتمد على مكتبة Python القياسية فقط (Python 3.9+). التشغيل:
    python lanlink_server.py [--port 8765] [--data-dir ~/LanLink] [--name "مكتبي"]

البروتوكول موثق في lan-link/PROTOCOL.md.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import platform
import re
import secrets
import shutil
import socket
import subprocess
import sys
import threading
import time
import urllib.parse
import webbrowser
from datetime import datetime
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

VERSION = "1.0.0"
PROTOCOL = 1
APP_ID = "lanlink"
DEFAULT_PORT = 8765
DISCOVERY_PORT = 8766
DISCOVERY_MAGIC = b"LANLINK_DISCOVER_V1"

# حالة الجهاز حسب آخر نبضة (heartbeat): الهاتف يرسل /api/ping كل ثانيتين.
CONNECTED_WITHIN = 6.0     # أقل من 6 ث  => متصل
RETRYING_WITHIN = 30.0     # 6..30 ث      => انقطاع مؤقت / الهاتف يعيد المحاولة
                           # أكثر من 30 ث => غير متصل

MAX_JSON_BYTES = 256 * 1024
MAX_FILE_BYTES = 4 * 1024 ** 3   # 4 GB
MAX_EVENTS = 500
MAX_OUTBOX = 500
LONG_POLL_MAX = 25.0


# ---------------------------------------------------------------- utilities

def _utf8_console() -> None:
    """طرفية ويندوز قد تستخدم ترميزاً قديماً (cp1252) لا يدعم العربية."""
    for stream in (sys.stdout, sys.stderr):
        try:
            stream.reconfigure(encoding="utf-8", errors="replace")  # type: ignore[union-attr]
        except (AttributeError, ValueError, OSError):
            pass


def console(text: str) -> None:
    """طباعة لا يمكن أن تُسقط طلباً بسبب الترميز أو غياب الطرفية (exe بلا نافذة)."""
    try:
        print(text, flush=True)
    except (UnicodeEncodeError, OSError, ValueError, AttributeError):
        try:
            print(text.encode("ascii", "replace").decode("ascii"), flush=True)
        except Exception:  # noqa: BLE001
            pass


def now() -> float:
    return time.time()


def local_ipv4_addresses() -> list[str]:
    """عناوين IPv4 المحلية للجهاز، الأرجح (واجهة المسار الافتراضي) أولاً."""
    found: list[str] = []
    try:
        # لا تُرسل أي حزمة فعلياً؛ فقط نسأل النظام عن الواجهة التي سيستخدمها.
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
            s.connect(("10.255.255.255", 1))
            found.append(s.getsockname()[0])
    except OSError:
        pass
    try:
        for info in socket.getaddrinfo(socket.gethostname(), None, socket.AF_INET):
            ip = info[4][0]
            if ip not in found:
                found.append(ip)
    except OSError:
        pass
    usable = [ip for ip in found if not ip.startswith("127.")]
    return usable or ["127.0.0.1"]


_FORBIDDEN = re.compile(r'[<>:"/\\|?*\x00-\x1f]')


def safe_filename(raw: str) -> str:
    name = urllib.parse.unquote(raw or "").replace("\\", "/").split("/")[-1]
    name = _FORBIDDEN.sub("_", name).strip(" .")
    return name[:180] or "file"


def unique_path(folder: Path, name: str) -> Path:
    target = folder / name
    if not target.exists():
        return target
    stem, suffix = os.path.splitext(name)
    i = 1
    while True:
        candidate = folder / f"{stem} ({i}){suffix}"
        if not candidate.exists():
            return candidate
        i += 1


def open_path(path: Path) -> None:
    if sys.platform.startswith("win"):
        os.startfile(str(path))  # type: ignore[attr-defined]
    elif sys.platform == "darwin":
        subprocess.Popen(["open", str(path)])
    else:
        subprocess.Popen(["xdg-open", str(path)])


class ApiError(Exception):
    def __init__(self, status: int, code: str, message: str):
        super().__init__(message)
        self.status, self.code, self.message = status, code, message


# ---------------------------------------------------------------- state

class HostState:
    """كل حالة البرنامج، محمية بقفل واحد. الإعدادات تُحفظ في config.json."""

    def __init__(self, data_dir: Path, name: str | None, port: int):
        self.data_dir = data_dir
        self.files_dir = data_dir / "received"
        self.logs_dir = data_dir / "logs"
        for d in (self.data_dir, self.files_dir, self.logs_dir):
            d.mkdir(parents=True, exist_ok=True)
        self.config_path = data_dir / "config.json"
        self.lock = threading.RLock()
        self.outbox_cond = threading.Condition(self.lock)
        self.started = now()
        self.port = port

        cfg = {}
        if self.config_path.exists():
            try:
                cfg = json.loads(self.config_path.read_text("utf-8"))
            except (OSError, ValueError):
                cfg = {}
        self.name = name or cfg.get("name") or socket.gethostname()
        self.pair_code = cfg.get("pair_code") or self._new_code()
        # token -> {"id", "name", "paired_at"}
        self.devices: dict[str, dict] = cfg.get("devices", {})
        # بيانات حية غير محفوظة: id -> {...}
        self.live: dict[str, dict] = {}
        self.events: list[dict] = []
        self.outbox: list[dict] = []
        self._seq = 0
        self._save()

    # -- persistence
    @staticmethod
    def _new_code() -> str:
        return f"{secrets.randbelow(10**6):06d}"

    def _save(self) -> None:
        data = {"name": self.name, "port": self.port, "pair_code": self.pair_code, "devices": self.devices}
        tmp = self.config_path.with_suffix(".tmp")
        tmp.write_text(json.dumps(data, ensure_ascii=False, indent=2), "utf-8")
        os.replace(tmp, self.config_path)

    def _next_id(self) -> int:
        self._seq += 1
        return self._seq

    # -- logging
    def log(self, kind: str, text: str, device: str | None = None, extra: dict | None = None) -> dict:
        with self.lock:
            entry = {"id": self._next_id(), "ts": now(), "kind": kind, "device": device, "text": text}
            if extra:
                entry.update(extra)
            self.events.append(entry)
            del self.events[:-MAX_EVENTS]
        line = json.dumps({**entry, "time": datetime.now().isoformat(timespec="seconds")}, ensure_ascii=False)
        log_file = self.logs_dir / f"lanlink-{datetime.now():%Y-%m-%d}.jsonl"
        try:
            with log_file.open("a", encoding="utf-8") as f:
                f.write(line + "\n")
        except OSError:
            pass
        stamp = datetime.now().strftime("%H:%M:%S")
        console(f"[{stamp}] {kind:<10} {device or '-':<16} {text}")
        return entry

    # -- pairing / auth
    def pair(self, code: str, device_name: str, address: str) -> dict:
        with self.lock:
            if not secrets.compare_digest(str(code).strip(), self.pair_code):
                raise ApiError(403, "BAD_PAIR_CODE", "رمز الاقتران غير صحيح. انظر إلى الرمز المعروض في برنامج الكمبيوتر.")
            token = secrets.token_urlsafe(24)
            dev_id = secrets.token_hex(4)
            self.devices[token] = {"id": dev_id, "name": device_name[:60] or "هاتف", "paired_at": now()}
            self._save()
        self.log("pair", f"تم اقتران جهاز جديد من {address}", device_name)
        return {"token": token, "deviceId": dev_id, "serverName": self.name}

    def authenticate(self, token: str | None) -> dict:
        with self.lock:
            dev = self.devices.get(token or "")
            if not dev:
                raise ApiError(401, "UNAUTHORIZED", "الجهاز غير مقترن أو أُلغي اقترانه. أعد الاقتران برمز جديد.")
            return dev

    def touch(self, dev: dict, address: str, latency_ms: float | None) -> None:
        with self.lock:
            live = self.live.setdefault(dev["id"], {"first_seen": now()})
            was = self._status_of(live)
            live.update(last_seen=now(), address=address)
            if latency_ms is not None and 0 <= latency_ms < 60000:
                live["latency_ms"] = round(latency_ms, 1)
        if was != "connected":
            self.log("status", "متصل" if was == "disconnected" else "عاد الاتصال بعد انقطاع مؤقت", dev["name"])

    def revoke(self, dev_id: str) -> bool:
        with self.lock:
            for token, dev in list(self.devices.items()):
                if dev["id"] == dev_id:
                    del self.devices[token]
                    self.live.pop(dev_id, None)
                    self._save()
                    self.log("pair", "تم إلغاء الاقتران", dev["name"])
                    return True
        return False

    def regenerate_code(self) -> str:
        with self.lock:
            self.pair_code = self._new_code()
            self._save()
        self.log("pair", "تم توليد رمز اقتران جديد")
        return self.pair_code

    # -- status
    @staticmethod
    def _status_of(live: dict | None) -> str:
        if not live or "last_seen" not in live:
            return "disconnected"
        age = now() - live["last_seen"]
        if age < CONNECTED_WITHIN:
            return "connected"
        if age < RETRYING_WITHIN:
            return "retrying"
        return "disconnected"

    def snapshot(self) -> dict:
        with self.lock:
            devices = []
            for dev in self.devices.values():
                live = self.live.get(dev["id"], {})
                devices.append({
                    "id": dev["id"], "name": dev["name"],
                    "status": self._status_of(live),
                    "address": live.get("address"),
                    "latencyMs": live.get("latency_ms"),
                    "lastSeen": live.get("last_seen"),
                })
            statuses = {d["status"] for d in devices}
            overall = ("connected" if "connected" in statuses
                       else "retrying" if "retrying" in statuses else "disconnected")
            files = sorted(self.files_dir.iterdir(), key=lambda p: p.stat().st_mtime, reverse=True)[:30] \
                if self.files_dir.exists() else []
            return {
                "name": self.name, "version": VERSION, "port": self.port,
                "addresses": local_ipv4_addresses(), "pairCode": self.pair_code,
                "overall": overall, "devices": devices, "events": self.events[-150:],
                "outbox": self.outbox[-50:], "dataDir": str(self.data_dir),
                "files": [{"name": p.name, "size": p.stat().st_size} for p in files if p.is_file()],
                "uptime": round(now() - self.started),
            }

    # -- messages to phone (long-poll inbox)
    def push_to_phone(self, text: str) -> dict:
        with self.outbox_cond:
            msg = {"id": self._next_id(), "ts": now(), "text": text[:10000]}
            self.outbox.append(msg)
            del self.outbox[:-MAX_OUTBOX]
            self.outbox_cond.notify_all()
        self.log("to_phone", text[:200])
        return msg

    def wait_inbox(self, since: int, wait: float) -> list[dict]:
        deadline = now() + max(0.0, min(wait, LONG_POLL_MAX))
        with self.outbox_cond:
            while True:
                items = [m for m in self.outbox if m["id"] > since]
                remaining = deadline - now()
                if items or remaining <= 0:
                    return items
                self.outbox_cond.wait(remaining)


# ---------------------------------------------------------------- commands

def run_command(state: HostState, dev: dict, command: str, args: dict) -> dict:
    """الأوامر المسموحة فقط (قائمة بيضاء). لا يُنفَّذ أي أمر نظام عشوائي."""
    if command == "notify":
        text = str(args.get("text", "")).strip()[:500]
        if not text:
            raise ApiError(400, "BAD_REQUEST", "نص التنبيه فارغ.")
        state.log("notify", text, dev["name"])
        return {"shown": True}
    if command == "open_url":
        url = str(args.get("url", "")).strip()
        if not re.match(r"^https?://[^\s]+$", url, re.I):
            raise ApiError(400, "BAD_REQUEST", "الرابط يجب أن يبدأ بـ http:// أو https://")
        webbrowser.open(url)
        state.log("command", f"فتح الرابط {url}", dev["name"])
        return {"opened": url}
    if command == "open_received_folder":
        open_path(state.files_dir)
        state.log("command", "فتح مجلد الملفات المستلمة", dev["name"])
        return {"opened": str(state.files_dir)}
    if command == "system_info":
        usage = shutil.disk_usage(state.data_dir)
        state.log("command", "طلب معلومات النظام", dev["name"])
        return {
            "hostname": socket.gethostname(), "os": f"{platform.system()} {platform.release()}",
            "python": platform.python_version(), "uptimeSec": round(now() - state.started),
            "diskFreeGb": round(usage.free / 1024 ** 3, 1), "receivedDir": str(state.files_dir),
        }
    raise ApiError(400, "UNKNOWN_COMMAND",
                   f"أمر غير معروف: {command}. المتاح: notify, open_url, open_received_folder, system_info")


# ---------------------------------------------------------------- HTTP

# داخل ملف exe (PyInstaller) تُستخرج الملفات المرفقة إلى sys._MEIPASS
DASHBOARD_FILE = Path(getattr(sys, "_MEIPASS", Path(__file__).resolve().parent)) / "dashboard.html"


class Handler(BaseHTTPRequestHandler):
    server_version = f"LanLink/{VERSION}"
    protocol_version = "HTTP/1.1"
    state: HostState  # يُضبط عند الإنشاء

    def log_message(self, fmt, *args):  # نستخدم سجلنا الخاص
        pass

    # -- helpers
    @property
    def client_ip(self) -> str:
        return self.client_address[0]

    def is_local(self) -> bool:
        return self.client_ip in ("127.0.0.1", "::1", "::ffff:127.0.0.1")

    def send_json(self, status: int, payload: dict) -> None:
        body = json.dumps(payload, ensure_ascii=False).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(body)

    def send_error_json(self, err: ApiError) -> None:
        self.send_json(err.status, {"ok": False, "error": {"code": err.code, "message": err.message}})

    def read_json(self) -> dict:
        length = int(self.headers.get("Content-Length") or 0)
        if length > MAX_JSON_BYTES:
            raise ApiError(413, "PAYLOAD_TOO_LARGE", "حجم الطلب أكبر من المسموح.")
        raw = self.rfile.read(length) if length else b"{}"
        try:
            data = json.loads(raw.decode("utf-8") or "{}")
        except (UnicodeDecodeError, ValueError):
            raise ApiError(400, "BAD_JSON", "صيغة JSON غير صالحة.")
        if not isinstance(data, dict):
            raise ApiError(400, "BAD_JSON", "يجب أن يكون جسم الطلب كائن JSON.")
        return data

    def device(self) -> dict:
        auth = self.headers.get("Authorization", "")
        token = auth[7:].strip() if auth.lower().startswith("bearer ") else None
        dev = self.state.authenticate(token)
        lat = self.headers.get("X-Client-Latency-Ms")
        try:
            latency = float(lat) if lat else None
        except ValueError:
            latency = None
        self.state.touch(dev, self.client_ip, latency)
        return dev

    def require_local(self) -> None:
        if not self.is_local():
            raise ApiError(403, "LOCAL_ONLY", "لوحة التحكم متاحة من جهاز الكمبيوتر نفسه فقط.")

    def dispatch(self, method: str) -> None:
        parsed = urllib.parse.urlparse(self.path)
        route = (method, parsed.path.rstrip("/") or "/")
        query = urllib.parse.parse_qs(parsed.query)
        handler = ROUTES.get(route)
        try:
            if handler is None:
                if any(r[1] == route[1] for r in ROUTES):
                    raise ApiError(405, "METHOD_NOT_ALLOWED", "طريقة الطلب غير مدعومة لهذا المسار.")
                raise ApiError(404, "NOT_FOUND", "المسار غير موجود.")
            handler(self, query)
        except ApiError as e:
            self.drain()
            self.send_error_json(e)
        except (BrokenPipeError, ConnectionResetError):
            pass
        except Exception as e:  # noqa: BLE001
            self.state.log("error", f"خطأ داخلي: {e!r}")
            try:
                self.send_error_json(ApiError(500, "INTERNAL", "خطأ داخلي في برنامج الكمبيوتر."))
            except OSError:
                pass

    def drain(self) -> None:
        """إذا بقي جسم طلب غير مقروء (خطأ قبل القراءة) نغلق الاتصال حتى لا يفسد keep-alive."""
        if int(self.headers.get("Content-Length") or 0) > 0:
            self.close_connection = True

    def do_GET(self):
        self.dispatch("GET")

    def do_POST(self):
        self.dispatch("POST")

    def do_PUT(self):
        self.dispatch("PUT")

    def do_DELETE(self):
        self.dispatch("DELETE")

    # ------------------------------------------------ public API (phone)
    def api_info(self, q):
        self.send_json(200, {"ok": True, "app": APP_ID, "protocol": PROTOCOL, "version": VERSION,
                             "name": self.state.name, "requiresPairing": True})

    def api_pair(self, q):
        data = self.read_json()
        result = self.state.pair(str(data.get("code", "")), str(data.get("deviceName", "هاتف")), self.client_ip)
        self.send_json(200, {"ok": True, **result})

    def api_ping(self, q):
        dev = self.device()
        self.send_json(200, {"ok": True, "serverTime": int(now() * 1000), "deviceName": dev["name"]})

    def api_message(self, q):
        dev = self.device()
        data = self.read_json()
        text = str(data.get("text", "")).strip()
        if not text:
            raise ApiError(400, "BAD_REQUEST", "الرسالة فارغة.")
        entry = self.state.log("message", text[:10000], dev["name"], {"clientId": data.get("clientId")})
        self.send_json(200, {"ok": True, "id": entry["id"]})

    def api_command(self, q):
        dev = self.device()
        data = self.read_json()
        args = data.get("args") or {}
        if not isinstance(args, dict):
            raise ApiError(400, "BAD_REQUEST", "args يجب أن يكون كائناً.")
        result = run_command(self.state, dev, str(data.get("command", "")), args)
        self.send_json(200, {"ok": True, "result": result})

    def api_file(self, q):
        dev = self.device()
        try:
            length = int(self.headers.get("Content-Length", ""))
        except ValueError:
            raise ApiError(411, "LENGTH_REQUIRED", "يجب إرسال Content-Length مع الملف.")
        if length > MAX_FILE_BYTES:
            raise ApiError(413, "PAYLOAD_TOO_LARGE", "الملف أكبر من الحد المسموح (4GB).")
        name = safe_filename(self.headers.get("X-File-Name") or (q.get("name") or [""])[0])
        expected = (self.headers.get("X-Content-SHA256") or "").lower().strip()
        target = unique_path(self.state.files_dir, name)
        part = target.with_name(target.name + ".part")
        digest = hashlib.sha256()
        received = 0
        try:
            with part.open("wb") as f:
                while received < length:
                    chunk = self.rfile.read(min(1024 * 256, length - received))
                    if not chunk:
                        break
                    f.write(chunk)
                    digest.update(chunk)
                    received += len(chunk)
        except OSError:
            part.unlink(missing_ok=True)
            raise
        if received != length:
            part.unlink(missing_ok=True)
            self.state.log("error", f"انقطع رفع الملف {name} ({received}/{length} بايت)", dev["name"])
            self.close_connection = True
            return
        sha = digest.hexdigest()
        if expected and expected != sha:
            part.unlink(missing_ok=True)
            raise ApiError(422, "CHECKSUM_MISMATCH", "الملف وصل تالفاً (اختلاف SHA-256). أعد الإرسال.")
        os.replace(part, target)
        self.state.log("file", f"استلام ملف {target.name} ({received:,} بايت)", dev["name"],
                       {"file": target.name, "size": received})
        self.send_json(200, {"ok": True, "savedAs": target.name, "size": received, "sha256": sha})

    def api_inbox(self, q):
        self.device()
        try:
            since = int((q.get("since") or ["0"])[0])
            wait = float((q.get("wait") or ["0"])[0])
        except ValueError:
            raise ApiError(400, "BAD_REQUEST", "since/wait يجب أن تكون أرقاماً.")
        items = self.state.wait_inbox(since, wait)
        latest = self.state.outbox[-1]["id"] if self.state.outbox else 0
        self.send_json(200, {"ok": True, "messages": items, "latestId": latest})

    # ------------------------------------------------ local dashboard
    def local_page(self, q):
        self.require_local()
        try:
            body = DASHBOARD_FILE.read_bytes()
        except OSError:
            body = "<h1>dashboard.html مفقود</h1>".encode("utf-8")
        self.send_response(200)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def local_state(self, q):
        self.require_local()
        self.send_json(200, {"ok": True, **self.state.snapshot()})

    def local_send(self, q):
        self.require_local()
        text = str(self.read_json().get("text", "")).strip()
        if not text:
            raise ApiError(400, "BAD_REQUEST", "الرسالة فارغة.")
        self.send_json(200, {"ok": True, "message": self.state.push_to_phone(text)})

    def local_new_code(self, q):
        self.require_local()
        self.send_json(200, {"ok": True, "pairCode": self.state.regenerate_code()})

    def local_revoke(self, q):
        self.require_local()
        dev_id = str(self.read_json().get("id", ""))
        if not self.state.revoke(dev_id):
            raise ApiError(404, "NOT_FOUND", "الجهاز غير موجود.")
        self.send_json(200, {"ok": True})

    def local_open_folder(self, q):
        self.require_local()
        open_path(self.state.files_dir)
        self.send_json(200, {"ok": True})


ROUTES = {
    ("GET", "/api/info"): Handler.api_info,
    ("POST", "/api/pair"): Handler.api_pair,
    ("GET", "/api/ping"): Handler.api_ping,
    ("POST", "/api/messages"): Handler.api_message,
    ("POST", "/api/commands"): Handler.api_command,
    ("PUT", "/api/files"): Handler.api_file,
    ("GET", "/api/inbox"): Handler.api_inbox,
    ("GET", "/"): Handler.local_page,
    ("GET", "/local/state"): Handler.local_state,
    ("POST", "/local/send"): Handler.local_send,
    ("POST", "/local/pair-code"): Handler.local_new_code,
    ("POST", "/local/revoke"): Handler.local_revoke,
    ("POST", "/local/open-folder"): Handler.local_open_folder,
}


# ---------------------------------------------------------------- discovery

class DiscoveryResponder(threading.Thread):
    """يرد على بثّ UDP من الهاتف بمعلومات الخادم (الاسم والمنفذ)."""

    def __init__(self, state: HostState, port: int = DISCOVERY_PORT):
        super().__init__(daemon=True, name="discovery")
        self.state, self.port = state, port
        self.sock: socket.socket | None = None

    def run(self) -> None:
        try:
            self.sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
            self.sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
            self.sock.bind(("", self.port))
        except OSError as e:
            self.state.log("warning", f"تعذّر تشغيل الاكتشاف التلقائي على UDP {self.port}: {e}. "
                                      "سيبقى الإدخال اليدوي وفحص الشبكة متاحين.")
            return
        while True:
            try:
                data, addr = self.sock.recvfrom(1024)
            except OSError:
                return
            if data.strip() != DISCOVERY_MAGIC:
                continue
            reply = json.dumps({"app": APP_ID, "protocol": PROTOCOL, "name": self.state.name,
                                "port": self.state.port, "version": VERSION}, ensure_ascii=False)
            try:
                self.sock.sendto(reply.encode("utf-8"), addr)
            except OSError:
                pass


# ---------------------------------------------------------------- main

def build_server(port: int, data_dir: Path, name: str | None, host: str = "0.0.0.0"):
    state = HostState(data_dir, name, port)
    handler = type("BoundHandler", (Handler,), {"state": state})
    httpd = ThreadingHTTPServer((host, port), handler)
    httpd.daemon_threads = True
    state.port = httpd.server_address[1]  # لو طُلب المنفذ 0 (اختبارات)
    return httpd, state


def main(argv: list[str] | None = None) -> int:
    p = argparse.ArgumentParser(description="LanLink — برنامج الكمبيوتر (خادم محلي)")
    p.add_argument("--port", type=int, default=None, help=f"منفذ HTTP (افتراضي {DEFAULT_PORT})")
    p.add_argument("--data-dir", default=str(Path.home() / "LanLink"), help="مجلد الملفات والسجلات")
    p.add_argument("--name", default=None, help="اسم الجهاز الظاهر في الهاتف")
    p.add_argument("--no-browser", action="store_true", help="لا تفتح لوحة التحكم تلقائياً")
    p.add_argument("--no-discovery", action="store_true", help="تعطيل الرد على الاكتشاف التلقائي (UDP)")
    a = p.parse_args(argv)
    _utf8_console()

    data_dir = Path(a.data_dir).expanduser()
    port = a.port
    if port is None:
        try:
            port = int(json.loads((data_dir / "config.json").read_text("utf-8")).get("port", DEFAULT_PORT))
        except (OSError, ValueError):
            port = DEFAULT_PORT
    if not (1 <= port <= 65535):
        print("خطأ: المنفذ يجب أن يكون بين 1 و 65535", file=sys.stderr)
        return 2

    try:
        httpd, state = build_server(port, data_dir, a.name)
    except OSError as e:
        print(f"خطأ: تعذّر الاستماع على المنفذ {port} ({e}).\n"
              f"غالباً المنفذ مستخدم من برنامج آخر؛ جرّب: --port {port + 1}", file=sys.stderr)
        return 1

    if not a.no_discovery:
        DiscoveryResponder(state).start()

    ips = state.snapshot()["addresses"]
    banner = "\n".join([
        "=" * 56,
        f"  LanLink {VERSION} — {state.name}",
        "  أدخل في الهاتف أحد العناوين التالية:",
        *[f"      {ip}:{state.port}" for ip in ips],
        f"  رمز الاقتران: {state.pair_code}",
        f"  لوحة التحكم:  http://127.0.0.1:{state.port}/",
        f"  الملفات:      {state.files_dir}",
        "=" * 56,
    ])
    console(banner)
    state.log("server", f"بدأ الاستماع على المنفذ {state.port}")
    if not a.no_browser:
        threading.Timer(0.8, lambda: webbrowser.open(f"http://127.0.0.1:{state.port}/")).start()
    try:
        httpd.serve_forever(poll_interval=0.5)
    except KeyboardInterrupt:
        pass
    finally:
        state.log("server", "تم الإيقاف")
        httpd.server_close()
    return 0


if __name__ == "__main__":
    sys.exit(main())
