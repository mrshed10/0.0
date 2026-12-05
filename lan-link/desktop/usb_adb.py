"""
الاتصال عبر كابل USB باستخدام ADB Port Forwarding:
    adb reverse tcp:8765 tcp:8765
بعدها يتصل تطبيق الهاتف بـ 127.0.0.1:8765 فيصل مباشرة لبرنامج الكمبيوتر عبر الكابل،
بدون Wi-Fi ولا راوتر ولا جدار حماية. يعيد البرنامج تطبيق التحويل تلقائياً كلما أُعيد توصيل الهاتف.
يتطلب تفعيل "تصحيح USB" (USB debugging) في خيارات المطوّر على الهاتف.
"""
from __future__ import annotations

import os
import shutil
import subprocess
import sys
import threading
import time
from pathlib import Path

from netinfo import CREATE_NO_WINDOW

PLATFORM_TOOLS_URL = "https://developer.android.com/tools/releases/platform-tools"


def find_adb(extra_dirs: list[Path] | None = None) -> str | None:
    exe = "adb.exe" if sys.platform == "win32" else "adb"
    found = shutil.which("adb")
    if found:
        return found
    candidates = [Path(d) / "platform-tools" / exe for d in (extra_dirs or [])] + [Path(d) / exe for d in (extra_dirs or [])]
    home = Path.home()
    local = os.environ.get("LOCALAPPDATA")
    for sdk in filter(None, [os.environ.get("ANDROID_HOME"), os.environ.get("ANDROID_SDK_ROOT"),
                             local and str(Path(local) / "Android" / "Sdk"),
                             str(home / "Library" / "Android" / "sdk"), str(home / "Android" / "Sdk")]):
        candidates.append(Path(sdk) / "platform-tools" / exe)
    if getattr(sys, "frozen", False):
        candidates.append(Path(sys.executable).parent / "platform-tools" / exe)
    for c in candidates:
        if c.is_file():
            return str(c)
    return None


def parse_devices(output: str) -> list[dict]:
    """تحليل ناتج `adb devices -l` (دالة نقية مُختبرة)."""
    devices = []
    for line in output.splitlines():
        line = line.strip()
        if not line or line.startswith(("List of devices", "*", "adb server")):
            continue
        parts = line.split()
        if len(parts) < 2:
            continue
        info = dict(p.split(":", 1) for p in parts[2:] if ":" in p)
        devices.append({"serial": parts[0], "state": parts[1],
                        "model": info.get("model", "").replace("_", " ") or parts[0]})
    return devices


STATE_HELP = {
    "device": "متصل",
    "unauthorized": "بانتظار الموافقة: اضغط \"سماح\" لتصحيح USB على شاشة الهاتف",
    "offline": "غير مستجيب: افصل الكابل وأعد توصيله",
    "no permissions": "لا توجد صلاحية USB (لينكس: قواعد udev)",
}


class AdbManager:
    def __init__(self, port: int, log, extra_dirs: list[Path] | None = None, adb_path: str | None = None):
        self.port = port
        self.log = log
        self.extra_dirs = extra_dirs or []
        self.adb_path = adb_path
        self.enabled = False
        self.devices: list[dict] = []
        self.error: str | None = None
        self._reversed: set[str] = set()
        self._wake = threading.Event()
        self._thread: threading.Thread | None = None
        self._lock = threading.Lock()

    def _adb(self, *args: str, timeout: float = 10) -> subprocess.CompletedProcess:
        return subprocess.run([self.adb_path or "adb", *args], capture_output=True, text=True, timeout=timeout,
                              creationflags=CREATE_NO_WINDOW if sys.platform == "win32" else 0)

    def set_enabled(self, on: bool) -> None:
        self.enabled = on
        if on and (self._thread is None or not self._thread.is_alive()):
            self._thread = threading.Thread(target=self._loop, daemon=True, name="adb")
            self._thread.start()
        if not on:
            self._remove_all()
        self._wake.set()

    def _remove_all(self) -> None:
        for serial in list(self._reversed):
            try:
                self._adb("-s", serial, "reverse", "--remove", f"tcp:{self.port}", timeout=5)
            except (OSError, subprocess.SubprocessError):
                pass
        self._reversed.clear()

    def poll_once(self) -> None:
        self.adb_path = self.adb_path if self.adb_path and Path(self.adb_path).exists() else find_adb(self.extra_dirs)
        if not self.adb_path:
            self.devices, self.error = [], "لم يُعثر على أداة adb على هذا الكمبيوتر."
            return
        try:
            devices = parse_devices(self._adb("devices", "-l").stdout)
        except (OSError, subprocess.SubprocessError) as e:
            self.devices, self.error = [], f"تعذّر تشغيل adb: {e}"
            return
        self.error = None
        current = {d["serial"] for d in devices}
        self._reversed &= current                     # جهاز فُصل: ننسى حالته ليُعاد التحويل عند عودته
        for d in devices:
            d["reversed"] = False
            d["help"] = STATE_HELP.get(d["state"], d["state"])
            if d["state"] != "device":
                continue
            try:
                listed = self._adb("-s", d["serial"], "reverse", "--list", timeout=5).stdout
                if f"tcp:{self.port}" not in listed:
                    r = self._adb("-s", d["serial"], "reverse", f"tcp:{self.port}", f"tcp:{self.port}", timeout=8)
                    if r.returncode != 0:
                        d["help"] = f"فشل التحويل: {(r.stderr or r.stdout).strip()[:120]}"
                        continue
                    self.log("usb", f"تفعيل الاتصال عبر USB (adb reverse tcp:{self.port})", d["model"])
                self._reversed.add(d["serial"])
                d["reversed"] = True
                d["help"] = f"جاهز: التطبيق يتصل عبر 127.0.0.1:{self.port}"
            except (OSError, subprocess.SubprocessError) as e:
                d["help"] = f"خطأ adb: {e}"
        self.devices = devices

    def _loop(self) -> None:
        while self.enabled:
            with self._lock:
                self.poll_once()
            self._wake.wait(3)
            self._wake.clear()

    def status(self) -> dict:
        return {"enabled": self.enabled, "adbPath": self.adb_path or find_adb(self.extra_dirs),
                "devices": self.devices, "error": self.error, "downloadUrl": PLATFORM_TOOLS_URL,
                "port": self.port, "checkedAt": time.time()}
