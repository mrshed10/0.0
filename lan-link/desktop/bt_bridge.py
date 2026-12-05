"""
جسر البلوتوث (Bluetooth Classic RFCOMM / SPP) — خيار احتياطي عندما لا توجد شبكة Wi-Fi مشتركة.

الفكرة: الهاتف يرسل نفس طلبات الـ API لكن داخل "إطارات" JSON سطرية عبر قناة بلوتوث تسلسلية،
والجسر يمررها إلى الخادم المحلي (127.0.0.1) ويعيد الرد. لذلك كل المنطق (الاقتران، الملفات،
الأوامر، السجل) واحد مهما كانت طريقة الاتصال. يُسمح فقط بمسارات /api/.

صيغة الإطار (سطر JSON واحد بترميز UTF-8 ينتهي بـ \\n):
    طلب:  {"i": 7, "m": "POST", "p": "/api/messages", "h": {"Authorization": "Bearer …"}, "b": "<base64>"}
    رد:   {"i": 7, "s": 200, "b": "<base64>"}

الخلفيات:
  * ويندوز: منفذ COM "وارد" (Incoming) للبلوتوث — يُنشأ من إعدادات بلوتوث ويندوز ← منافذ COM ← إضافة ← وارد.
    ويندوز يعلن خدمة SPP تلقائياً، والهاتف يتصل بها بـ UUID القياسي 00001101-0000-1000-8000-00805F9B34FB.
  * لينكس: مقبس RFCOMM أصلي (socket.AF_BLUETOOTH) على قناة محددة.
"""
from __future__ import annotations

import base64
import http.client
import json
import socket
import sys
import threading
import time

MAX_LINE = 40 * 1024 * 1024          # ~ ملف 28MB بعد base64
SPP_UUID = "00001101-0000-1000-8000-00805F9B34FB"


class FrameServer:
    """يقرأ إطارات من تدفق بايتات، ويعالج كل طلب في خيط مستقل (يدعم الاستطلاع الطويل بالتوازي)."""

    def __init__(self, http_port: int, on_activity=None):
        self.http_port = http_port
        self.on_activity = on_activity or (lambda: None)

    def forward(self, frame: dict) -> dict:
        fid = frame.get("i")
        path = str(frame.get("p", ""))
        method = str(frame.get("m", "GET")).upper()
        if not path.startswith("/api/") or method not in ("GET", "POST", "PUT"):
            return {"i": fid, "s": 403, "b": _b64({"ok": False, "error": {
                "code": "FORBIDDEN", "message": "مسار غير مسموح عبر البلوتوث."}})}
        body = base64.b64decode(frame.get("b") or "")
        headers = {str(k): str(v) for k, v in (frame.get("h") or {}).items()
                   if str(k).lower() not in ("host", "content-length", "connection")}
        headers["X-LanLink-Via"] = "bluetooth"
        timeout = 40 if path.startswith("/api/inbox") else 120
        conn = http.client.HTTPConnection("127.0.0.1", self.http_port, timeout=timeout)
        try:
            conn.request(method, path, body=body if body or method != "GET" else None, headers=headers)
            r = conn.getresponse()
            return {"i": fid, "s": r.status, "b": base64.b64encode(r.read()).decode("ascii")}
        except OSError as e:
            return {"i": fid, "s": 502, "b": _b64({"ok": False, "error": {"code": "BRIDGE", "message": str(e)}})}
        finally:
            conn.close()

    def serve(self, read, write, alive=lambda: True) -> None:
        """read(n) -> bytes ('' يعني لا جديد/انتهاء حسب الخلفية)، write(bytes)."""
        wlock = threading.Lock()
        buf = bytearray()

        def handle(frame: dict) -> None:
            resp = self.forward(frame)
            data = (json.dumps(resp, separators=(",", ":")) + "\n").encode("utf-8")
            with wlock:
                write(data)

        while alive():
            chunk = read(65536)
            if chunk is None:          # انتهى الاتصال
                return
            if not chunk:
                continue
            buf.extend(chunk)
            while True:
                nl = buf.find(b"\n")
                if nl < 0:
                    if len(buf) > MAX_LINE:
                        buf.clear()
                    break
                line = bytes(buf[:nl]).strip()
                del buf[:nl + 1]
                if not line:
                    continue
                try:
                    frame = json.loads(line.decode("utf-8"))
                except (UnicodeDecodeError, ValueError):
                    continue          # بقايا إطار من اتصال سابق
                if frame.get("t") == "ping":
                    with wlock:
                        write(b'{"t":"pong"}\n')
                    self.on_activity()
                    continue
                self.on_activity()
                threading.Thread(target=handle, args=(frame,), daemon=True).start()


def _b64(obj: dict) -> str:
    return base64.b64encode(json.dumps(obj, ensure_ascii=False).encode("utf-8")).decode("ascii")


# ---------------------------------------------------------------- ويندوز: منفذ COM

def list_com_ports() -> list[dict]:
    if sys.platform != "win32":
        return []
    import winreg
    ports = []
    try:
        key = winreg.OpenKey(winreg.HKEY_LOCAL_MACHINE, r"HARDWARE\DEVICEMAP\SERIALCOMM")
    except OSError:
        return []
    i = 0
    while True:
        try:
            dev, com, _ = winreg.EnumValue(key, i)
        except OSError:
            break
        ports.append({"port": str(com), "device": str(dev), "bluetooth": "bth" in str(dev).lower()})
        i += 1
    ports.sort(key=lambda p: (not p["bluetooth"], int("".join(filter(str.isdigit, p["port"])) or 0)))
    return ports


class _WinSerial:
    def __init__(self, port: str):
        import ctypes
        from ctypes import wintypes
        self.ct, self.wt = ctypes, wintypes
        k = ctypes.WinDLL("kernel32", use_last_error=True)
        k.CreateFileW.restype = wintypes.HANDLE
        k.CreateFileW.argtypes = [wintypes.LPCWSTR, wintypes.DWORD, wintypes.DWORD, wintypes.LPVOID,
                                  wintypes.DWORD, wintypes.DWORD, wintypes.HANDLE]
        k.ReadFile.argtypes = [wintypes.HANDLE, wintypes.LPVOID, wintypes.DWORD,
                               ctypes.POINTER(wintypes.DWORD), wintypes.LPVOID]
        k.WriteFile.argtypes = [wintypes.HANDLE, wintypes.LPCVOID, wintypes.DWORD,
                                ctypes.POINTER(wintypes.DWORD), wintypes.LPVOID]
        k.CloseHandle.argtypes = [wintypes.HANDLE]
        self.k = k
        h = k.CreateFileW("\\\\.\\" + port, 0xC0000000, 0, None, 3, 0, None)
        if h in (None, wintypes.HANDLE(-1).value):
            raise OSError(ctypes.get_last_error(), f"تعذّر فتح {port} (قد يكون مستخدماً من برنامج آخر)")
        self.h = h

        class COMMTIMEOUTS(ctypes.Structure):
            _fields_ = [(n, wintypes.DWORD) for n in ("ReadIntervalTimeout", "ReadTotalTimeoutMultiplier",
                                                       "ReadTotalTimeoutConstant", "WriteTotalTimeoutMultiplier",
                                                       "WriteTotalTimeoutConstant")]
        # يعود فوراً بالبيانات المتاحة أو بعد 50ms إن لم توجد (حتى لا يعطّل الكتابة طويلاً)
        k.SetCommTimeouts(h, ctypes.byref(COMMTIMEOUTS(0xFFFFFFFF, 0xFFFFFFFF, 50, 0, 15000)))
        self.buf = ctypes.create_string_buffer(65536)

    def read(self, n: int) -> bytes | None:
        got = self.wt.DWORD(0)
        if not self.k.ReadFile(self.h, self.buf, min(n, 65536), self.ct.byref(got), None):
            return None
        return self.buf.raw[:got.value]

    def write(self, data: bytes) -> None:
        view = memoryview(data)
        while view:
            done = self.wt.DWORD(0)
            if not self.k.WriteFile(self.h, bytes(view[:65536]), min(len(view), 65536), self.ct.byref(done), None):
                raise OSError(self.ct.get_last_error(), "فشل الكتابة على منفذ البلوتوث")
            view = view[done.value:]

    def close(self) -> None:
        self.k.CloseHandle(self.h)


# ---------------------------------------------------------------- المدير

class BluetoothBridge:
    def __init__(self, http_port: int, log):
        self.http_port = http_port
        self.log = log
        self.target: str | None = None     # "COM5" في ويندوز، أو رقم قناة RFCOMM في لينكس
        self.error: str | None = None
        self.last_activity = 0.0
        self._stop = threading.Event()
        self._thread: threading.Thread | None = None
        self._closer = None

    @staticmethod
    def supported() -> tuple[bool, str]:
        if sys.platform == "win32":
            return True, "serial"
        if hasattr(socket, "AF_BLUETOOTH") and hasattr(socket, "BTPROTO_RFCOMM"):
            return True, "rfcomm"
        return False, "none"

    def start(self, target: str | None) -> None:
        self.stop()
        self.target = target
        if not target:
            return
        self._stop = threading.Event()
        self._thread = threading.Thread(target=self._run, daemon=True, name="bluetooth")
        self._thread.start()

    def stop(self) -> None:
        self._stop.set()
        if self._closer:
            try:
                self._closer()
            except OSError:
                pass
        self.target = None

    def _touch(self) -> None:
        self.last_activity = time.time()

    def _run(self) -> None:
        stop = self._stop
        server = FrameServer(self.http_port, self._touch)
        ok, backend = self.supported()
        while not stop.is_set():
            try:
                if backend == "serial":
                    port = _WinSerial(str(self.target))
                    self._closer = port.close
                    self.error = None
                    self.log("bluetooth", f"جاهز على {self.target}: بانتظار اتصال الهاتف")
                    server.serve(port.read, port.write, alive=lambda: not stop.is_set())
                    port.close()
                elif backend == "rfcomm":
                    srv = socket.socket(socket.AF_BLUETOOTH, socket.SOCK_STREAM, socket.BTPROTO_RFCOMM)
                    self._closer = srv.close
                    srv.bind((getattr(socket, "BDADDR_ANY", "00:00:00:00:00:00"), int(str(self.target))))
                    srv.listen(1)
                    self.error = None
                    self.log("bluetooth", f"جاهز على قناة RFCOMM {self.target}")
                    while not stop.is_set():
                        client, addr = srv.accept()
                        self.log("bluetooth", f"اتصال بلوتوث من {addr[0]}")
                        client.settimeout(None)

                        def rd(n, c=client):
                            data = c.recv(n)
                            return data if data else None
                        server.serve(rd, client.sendall, alive=lambda: not stop.is_set())
                        client.close()
                else:
                    self.error = "البلوتوث غير مدعوم في هذا النظام (يدعم ويندوز ولينكس)."
                    return
            except (OSError, ValueError) as e:
                if stop.is_set():
                    return
                self.error = f"{e}"
                stop.wait(3)          # إعادة المحاولة بعد قليل (مثلاً منفذ COM مشغول أو البلوتوث مطفأ)

    def status(self) -> dict:
        ok, backend = self.supported()
        return {
            "supported": ok, "backend": backend, "target": self.target, "error": self.error,
            "active": time.time() - self.last_activity < 15, "lastActivity": self.last_activity or None,
            "ports": list_com_ports(), "uuid": SPP_UUID,
        }
