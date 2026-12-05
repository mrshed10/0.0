#!/usr/bin/env python3
"""
LanLink Desktop Host — برنامج الكمبيوتر.

يعمل كخادم محلي على الشبكة (Wi-Fi/LAN) بدون أي خادم خارجي:
  * HTTP/REST + JSON على منفذ قابل للتخصيص (افتراضي 8765) لتطبيق الهاتف.
  * UDP على المنفذ 8766 للرد على طلبات الاكتشاف التلقائي من الهاتف.
  * يستمع على كل الواجهات (0.0.0.0): Wi-Fi، Ethernet، نقطة الاتصال، و USB (adb reverse).
  * جسر بلوتوث (SPP/RFCOMM) اختياري يمرر نفس الـ API.
  * لوحة تحكم محلية تعرض كل عناوين IP مع اسم المحول، رمز QR للاقتران، حالة جدار الحماية،
    والاتصال عبر USB/بلوتوث. لا تُفتح إلا من نفس الجهاز ومع مفتاح سري.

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

import firewall
import netinfo
import qrgen
from bt_bridge import BluetoothBridge
from usb_adb import AdbManager

VERSION = "1.1.0"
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
TRANSPORT_LABELS = {"wifi": "Wi-Fi", "usb": "USB", "bluetooth": "البلوتوث"}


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
        # معرّف ثابت للكمبيوتر: يتيح للهاتف إيجاده مجدداً لو تغيّر عنوان IP (DHCP)
        self.server_id = cfg.get("server_id") or secrets.token_hex(6)
        self.dashboard_key = cfg.get("dashboard_key") or secrets.token_urlsafe(18)
        self.preferred_ip: str | None = cfg.get("preferred_ip")
        self.usb_enabled = bool(cfg.get("usb_enabled", False))
        self.bt_target: str | None = cfg.get("bt_target")
        self.net: dict = {"interfaces": [], "excluded": []}
        self.net_checked = 0.0
        self.firewall: dict = {"supported": sys.platform == "win32", "ok": None, "problems": [], "checking": True}
        self.discovery_hits: dict[str, float] = {}   # IP الهاتف -> آخر طلب اكتشاف UDP
        self.tcp_seen: dict[str, float] = {}         # IP -> آخر طلب TCP على /api
        self.adb: AdbManager | None = None
        self.bt: BluetoothBridge | None = None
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
        data = {"name": self.name, "port": self.port, "pair_code": self.pair_code, "server_id": self.server_id,
                "dashboard_key": self.dashboard_key, "preferred_ip": self.preferred_ip,
                "usb_enabled": self.usb_enabled, "bt_target": self.bt_target, "devices": self.devices}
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

    def touch(self, dev: dict, address: str, latency_ms: float | None, transport: str = "wifi") -> None:
        with self.lock:
            live = self.live.setdefault(dev["id"], {"first_seen": now()})
            was = self._status_of(live)
            changed = live.get("transport") not in (None, transport)
            live.update(last_seen=now(), address=address, transport=transport)
            if latency_ms is not None and 0 <= latency_ms < 60000:
                live["latency_ms"] = round(latency_ms, 1)
        label = TRANSPORT_LABELS.get(transport, transport)
        if was != "connected":
            self.log("status", ("متصل" if was == "disconnected" else "عاد الاتصال بعد انقطاع مؤقت") + f" عبر {label}",
                     dev["name"])
        elif changed:
            self.log("status", f"تحوّل الاتصال إلى {label}", dev["name"])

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

    # -- network addresses
    def refresh_network(self, force: bool = False) -> dict:
        if force or now() - self.net_checked > 20:
            net = netinfo.scan()
            with self.lock:
                self.net, self.net_checked = net, now()
        return self.net

    def usable_ips(self) -> list[str]:
        return [i["ip"] for i in self.net["interfaces"] if i["kind"] not in ("virtual", "vpn")]

    def primary_ip(self) -> str | None:
        ifaces = self.net["interfaces"]
        ips = [i["ip"] for i in ifaces]
        if self.preferred_ip in ips:
            return self.preferred_ip
        rec = next((i["ip"] for i in ifaces if i["recommended"]), None)
        return rec or (ips[0] if ips else None)

    def select_ip(self, ip: str | None) -> None:
        with self.lock:
            self.preferred_ip = ip or None
            self._save()
        self.log("network", f"اختيار العنوان {ip} لعرضه للهاتف" if ip else "العودة للاختيار التلقائي للعنوان")

    def pair_uri(self) -> str | None:
        ip = self.primary_ip()
        if not ip:
            return None
        alt = [x for x in self.usable_ips() if x != ip][:4]
        q = {"v": "1", "h": ip, "p": str(self.port), "c": self.pair_code, "id": self.server_id}
        if alt:
            q["alt"] = ",".join(alt)
        name = urllib.parse.quote(self.name, safe="")
        uri = "lanlink://pair?" + urllib.parse.urlencode(q, safe=",")
        return uri + (f"&n={name}" if len(name) <= 48 else "")

    def note_discovery(self, ip: str) -> None:
        with self.lock:
            self.discovery_hits[ip] = now()

    def note_tcp(self, ip: str) -> None:
        if ip not in ("127.0.0.1", "::1"):
            with self.lock:
                self.tcp_seen[ip] = now()

    def hints(self) -> list[str]:
        """تشخيص تلقائي من جهة الكمبيوتر."""
        out = []
        t = now()
        for ip, ts in self.discovery_hits.items():
            if t - ts < 120 and self.tcp_seen.get(ip, 0) < ts - 5:
                out.append(f"الهاتف ({ip}) يجد الكمبيوتر عبر الاكتشاف (UDP) لكن اتصال TCP على المنفذ {self.port} "
                           "لا يصل: غالباً جدار الحماية يحجبه. اضغط \"إصلاح جدار الحماية\".")
        if not self.net["interfaces"]:
            out.append("لم يُعثر على أي شبكة محلية صالحة. تأكد أن الكمبيوتر متصل بـ Wi-Fi أو كابل.")
        elif not any(i["recommended"] for i in self.net["interfaces"]):
            out.append("كل العناوين المتاحة افتراضية أو VPN. اتصل بشبكة Wi-Fi الحقيقية أو استخدم USB.")
        for e in self.net["excluded"]:
            if e["ip"].startswith("169.254."):
                out.append(f"المحول \"{e['name']}\" بعنوان {e['ip']} (APIPA): لم يحصل على عنوان من الراوتر — تم تجاهله.")
        if self.firewall.get("problems") and self.firewall.get("ok") is False:
            out.append("جدار حماية ويندوز قد يمنع الهاتف من الاتصال (التفاصيل في بطاقة جدار الحماية).")
        return out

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
                    "transport": live.get("transport"),
                    "latencyMs": live.get("latency_ms"),
                    "lastSeen": live.get("last_seen"),
                })
            statuses = {d["status"] for d in devices}
            overall = ("connected" if "connected" in statuses
                       else "retrying" if "retrying" in statuses else "disconnected")
            files = sorted(self.files_dir.iterdir(), key=lambda p: p.stat().st_mtime, reverse=True)[:30] \
                if self.files_dir.exists() else []
            return {
                "name": self.name, "version": VERSION, "port": self.port, "serverId": self.server_id,
                "listen": "0.0.0.0", "interfaces": self.net["interfaces"], "excluded": self.net["excluded"],
                "primaryIp": self.primary_ip(), "preferredIp": self.preferred_ip,
                "addresses": self.usable_ips(), "pairCode": self.pair_code, "pairUri": self.pair_uri(),
                "firewall": self.firewall, "hints": self.hints(),
                "usb": self.adb.status() if self.adb else None,
                "bluetooth": self.bt.status() if self.bt else None,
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

    def transport(self) -> str:
        """الطلبات من 127.0.0.1 على مسارات /api تأتي إما من جسر البلوتوث أو من adb reverse (USB)."""
        if not self.is_local():
            return "wifi"
        return "bluetooth" if self.headers.get("X-LanLink-Via") == "bluetooth" else "usb"

    def cookie(self, name: str) -> str | None:
        for part in (self.headers.get("Cookie") or "").split(";"):
            k, _, v = part.strip().partition("=")
            if k == name:
                return v
        return None

    def has_dashboard_key(self) -> bool:
        key = self.state.dashboard_key
        given = self.headers.get("X-Dashboard-Key") or self.cookie("llk") or ""
        return secrets.compare_digest(given, key)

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
        transport = self.transport()
        address = self.client_ip if transport == "wifi" else TRANSPORT_LABELS[transport]
        self.state.touch(dev, address, latency, transport)
        return dev

    def require_local(self) -> None:
        # من نفس الجهاز فقط + مفتاح سري: يمنع تطبيقات الهاتف (عبر USB) ومواقع الويب من التحكم باللوحة
        if not self.is_local():
            raise ApiError(403, "LOCAL_ONLY", "لوحة التحكم متاحة من جهاز الكمبيوتر نفسه فقط.")
        if not self.has_dashboard_key():
            raise ApiError(403, "DASHBOARD_KEY", "افتح لوحة التحكم من الرابط الظاهر في نافذة البرنامج.")

    def dispatch(self, method: str) -> None:
        parsed = urllib.parse.urlparse(self.path)
        route = (method, parsed.path.rstrip("/") or "/")
        query = urllib.parse.parse_qs(parsed.query)
        handler = ROUTES.get(route)
        if route[1].startswith("/api/"):
            self.state.note_tcp(self.client_ip)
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
                             "name": self.state.name, "id": self.state.server_id, "port": self.state.port,
                             "addresses": self.state.usable_ips(), "requiresPairing": True})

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
        if not self.is_local():
            raise ApiError(403, "LOCAL_ONLY", "لوحة التحكم متاحة من جهاز الكمبيوتر نفسه فقط.")
        key = (q.get("k") or [""])[0]
        set_cookie = bool(key) and secrets.compare_digest(key, self.state.dashboard_key)
        if not (set_cookie or self.has_dashboard_key()):
            body = ("<html dir=rtl><meta charset=utf-8><body style='font-family:sans-serif;padding:40px'>"
                    "<h2>LanLink</h2><p>لأمانك، افتح لوحة التحكم من الرابط الظاهر في نافذة البرنامج "
                    "(يحتوي مفتاحاً سرياً)، أو أعد تشغيل البرنامج ليفتحها تلقائياً.</p></body></html>").encode("utf-8")
            status = 403
        else:
            status = 200
            try:
                body = DASHBOARD_FILE.read_bytes()
            except OSError:
                body = "<h1>dashboard.html مفقود</h1>".encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("Referrer-Policy", "no-referrer")
        if set_cookie:
            self.send_header("Set-Cookie", f"llk={self.state.dashboard_key}; Path=/; HttpOnly; SameSite=Strict")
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

    def local_select_ip(self, q):
        self.require_local()
        ip = self.read_json().get("ip")
        if ip and ip not in [i["ip"] for i in self.state.net["interfaces"]]:
            raise ApiError(400, "BAD_REQUEST", "العنوان غير موجود في قائمة عناوين هذا الكمبيوتر.")
        self.state.select_ip(ip)
        self.send_json(200, {"ok": True, "primaryIp": self.state.primary_ip()})

    def local_refresh_net(self, q):
        self.require_local()
        self.state.refresh_network(force=True)
        self.send_json(200, {"ok": True, "interfaces": self.state.net["interfaces"]})

    def local_qr(self, q):
        self.require_local()
        uri = self.state.pair_uri()
        if not uri:
            raise ApiError(404, "NO_ADDRESS", "لا يوجد عنوان شبكة صالح لعرضه في رمز QR.")
        body = qrgen.to_svg(uri, scale=6).encode("utf-8")
        self.send_response(200)
        self.send_header("Content-Type", "image/svg+xml")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(body)

    def local_firewall_check(self, q):
        self.require_local()
        self.send_json(200, {"ok": True, "firewall": refresh_firewall(self.state)})

    def local_firewall_fix(self, q):
        self.require_local()
        ok, msg = firewall.fix(sys.executable, self.state.port, DISCOVERY_PORT)
        self.state.log("firewall" if ok else "warning", msg)
        result = refresh_firewall(self.state)
        self.send_json(200, {"ok": True, "applied": ok, "message": msg, "firewall": result})

    def local_usb(self, q):
        self.require_local()
        data = self.read_json()
        adb = self.state.adb
        if "adbPath" in data and adb:
            adb.adb_path = str(data["adbPath"]).strip().strip('"') or None
        if "enabled" in data and adb:
            self.state.usb_enabled = bool(data["enabled"])
            with self.state.lock:
                self.state._save()
            adb.set_enabled(self.state.usb_enabled)
            self.state.log("usb", "تفعيل وضع USB" if self.state.usb_enabled else "إيقاف وضع USB")
        self.send_json(200, {"ok": True, "usb": adb.status() if adb else None})

    def local_bluetooth(self, q):
        self.require_local()
        target = self.read_json().get("target")
        target = str(target).strip() if target else None
        bt = self.state.bt
        if bt:
            bt.start(target)
        self.state.bt_target = target
        with self.state.lock:
            self.state._save()
        self.state.log("bluetooth", f"تفعيل جسر البلوتوث على {target}" if target else "إيقاف جسر البلوتوث")
        self.send_json(200, {"ok": True, "bluetooth": bt.status() if bt else None})


def refresh_firewall(state: HostState) -> dict:
    state.firewall = {**firewall.check(sys.executable, state.port, DISCOVERY_PORT), "checkedAt": now()}
    return state.firewall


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
    ("POST", "/local/select-ip"): Handler.local_select_ip,
    ("POST", "/local/refresh-net"): Handler.local_refresh_net,
    ("GET", "/local/qr.svg"): Handler.local_qr,
    ("POST", "/local/firewall/check"): Handler.local_firewall_check,
    ("POST", "/local/firewall/fix"): Handler.local_firewall_fix,
    ("POST", "/local/usb"): Handler.local_usb,
    ("POST", "/local/bluetooth"): Handler.local_bluetooth,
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
            self.state.note_discovery(addr[0])
            reply = json.dumps({"app": APP_ID, "protocol": PROTOCOL, "name": self.state.name,
                                "id": self.state.server_id, "port": self.state.port, "version": VERSION,
                                "addresses": self.state.usable_ips()}, ensure_ascii=False)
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
    state.refresh_network(force=True)
    state.adb = AdbManager(state.port, lambda kind, text, dev=None: state.log(kind, text, dev),
                           extra_dirs=[state.data_dir])
    state.bt = BluetoothBridge(state.port, lambda kind, text: state.log(kind, text))
    return httpd, state


class BackgroundChecks(threading.Thread):
    """تحديث قائمة الشبكات (كل 20 ث) وحالة جدار الحماية (كل دقيقتين) دون إبطاء اللوحة."""

    def __init__(self, state: HostState):
        super().__init__(daemon=True, name="checks")
        self.state = state

    def run(self) -> None:
        last_fw = 0.0
        last_ips: list[str] = self.state.usable_ips()
        while True:
            try:
                self.state.refresh_network(force=True)
                ips = self.state.usable_ips()
                if ips != last_ips:
                    self.state.log("network", "تغيّرت عناوين الشبكة: " + (", ".join(ips) or "لا يوجد"))
                    last_ips = ips
                if now() - last_fw > 120:
                    refresh_firewall(self.state)
                    last_fw = now()
            except Exception as e:  # noqa: BLE001
                self.state.log("warning", f"فشل فحص الشبكة: {e}")
            time.sleep(20)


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
    BackgroundChecks(state).start()
    if state.usb_enabled and state.adb:
        state.adb.set_enabled(True)
    if state.bt_target and state.bt:
        state.bt.start(state.bt_target)

    dashboard = f"http://127.0.0.1:{state.port}/?k={state.dashboard_key}"
    lines = []
    for i in state.net["interfaces"]:
        tag = "  ← موصى به" if i["recommended"] else ("  (افتراضي)" if i["kind"] in ("virtual", "vpn") else "")
        lines.append(f"      {i['ip']}:{state.port}   [{i['name']}]{tag}")
    for e in state.net["excluded"]:
        lines.append(f"      ✗ {e['ip']}  [{e['name']}] {e['reason']}")
    banner = "\n".join([
        "=" * 64,
        f"  LanLink {VERSION} — {state.name}",
        f"  يستمع على كل الواجهات 0.0.0.0:{state.port}. عناوين هذا الكمبيوتر:",
        *(lines or ["      (لا توجد شبكة محلية — استخدم USB أو البلوتوث)"]),
        f"  رمز الاقتران: {state.pair_code}",
        f"  لوحة التحكم:  {dashboard}",
        f"  الملفات:      {state.files_dir}",
        "=" * 64,
    ])
    console(banner)
    state.log("server", f"بدأ الاستماع على 0.0.0.0:{state.port}")
    if not a.no_browser:
        threading.Timer(0.8, lambda: webbrowser.open(dashboard)).start()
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
