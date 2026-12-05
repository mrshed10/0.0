"""
اكتشاف عناوين IPv4 الحقيقية للكمبيوتر مع اسم كل محول شبكة، وترتيبها حسب الأرجحية.

المشكلة التي يحلها: الاعتماد على عنوان واحد "تلقائي" كان يلتقط أحياناً
169.254.x.x (APIPA) أو محولاً افتراضياً (Hyper-V / WSL / VirtualBox / VPN)،
فيظن الهاتف أن الكمبيوتر على شبكة مختلفة.

الطريقة:
  * ويندوز: PowerShell (Get-NetIPAddress + Get-NetAdapter + Get-NetIPConfiguration) بصيغة JSON.
  * لينكس: socket.if_nameindex + ioctl + /proc/net/route + /sys/class/net (بدون أدوات خارجية).
  * macOS: ifconfig + route get default.
  * احتياطي لكل الأنظمة: عنوان المسار الافتراضي + getaddrinfo.
ثم rank_interfaces() (دالة نقية مُختبرة) تستبعد غير الصالح وترتب الباقي.
"""
from __future__ import annotations

import base64
import ipaddress
import json
import os
import re
import socket
import struct
import subprocess
import sys
from dataclasses import asdict, dataclass, field

CREATE_NO_WINDOW = 0x08000000

# الترتيب مهم: نقطة الاتصال (Hotspot) في ويندوز محول "افتراضي" لكنه صالح للهاتف.
_HOTSPOT = re.compile(r"Wi-?Fi Direct|Local Area Connection\*|Hosted Network|hotspot|^ap\d|^swlan|^uap", re.I)
_VPN = re.compile(r"VPN|WireGuard|Wintun|Tailscale|ZeroTier|OpenVPN|TAP-Windows|Hamachi|^tun|^utun|^wg|^tailscale|^zt|^ppp", re.I)
_VIRTUAL = re.compile(
    r"vEthernet|Hyper-V|VirtualBox|VMware|VMnet|Virtual Ethernet|Virtual Adapter|Docker|WSL|Npcap|Loopback|Pseudo|"
    r"Teredo|isatap|Bluetooth|^veth|^br-|^docker|^virbr|^vmnet|^vboxnet|^lo$|^lo\d|^awdl|^llw|^bridge|^anpi|^gif|^stf",
    re.I,
)
_WIFI = re.compile(r"Wi-?Fi|Wireless|WLAN|802\.11|^wl|^wlan|^wlp|^ath|^ra\d", re.I)
_ETHERNET = re.compile(r"Ethernet|Realtek|Intel.*Connection|^eth|^en[ops]|^eno|^em\d|^enx", re.I)

KIND_LABELS = {
    "wifi": "Wi-Fi", "ethernet": "Ethernet (كابل)", "hotspot": "نقطة اتصال (Hotspot)",
    "vpn": "VPN", "virtual": "محول افتراضي", "usb": "USB", "other": "شبكة",
}


@dataclass
class RawIface:
    name: str
    ip: str
    prefix: int | None = None
    description: str = ""
    gateway: str | None = None
    up: bool = True
    hardware: bool | None = None   # ويندوز: HardwareInterface
    wireless: bool | None = None   # لينكس: /sys/class/net/X/wireless


@dataclass
class Iface:
    name: str
    ip: str
    prefix: int | None
    description: str
    kind: str
    kindLabel: str
    gateway: str | None
    isDefaultRoute: bool
    score: int
    recommended: bool = False
    warnings: list = field(default_factory=list)


@dataclass
class Excluded:
    name: str
    ip: str
    reason: str


def classify(raw: RawIface) -> str:
    text = f"{raw.name} {raw.description}"
    if _HOTSPOT.search(raw.name) or _HOTSPOT.search(raw.description):
        return "hotspot"
    if _VPN.search(text):
        return "vpn"
    if _VIRTUAL.search(raw.name) or _VIRTUAL.search(raw.description):
        return "virtual"
    if raw.wireless or _WIFI.search(text):
        return "wifi"
    if re.search(r"RNDIS|USB", text, re.I):
        return "usb"
    if _ETHERNET.search(text):
        return "ethernet"
    if raw.hardware is False:
        return "virtual"
    return "other"


def _is_private(ip: str) -> bool:
    try:
        a = ipaddress.IPv4Address(ip)
    except ValueError:
        return False
    return a in ipaddress.IPv4Network("10.0.0.0/8") or a in ipaddress.IPv4Network("172.16.0.0/12") \
        or a in ipaddress.IPv4Network("192.168.0.0/16")


def rank_interfaces(raws: list[RawIface], default_route_ip: str | None) -> tuple[list[Iface], list[Excluded]]:
    """يستبعد العناوين غير الصالحة ويرتب الباقي: الأعلى نقاطاً هو الموصى به."""
    good: list[Iface] = []
    excluded: list[Excluded] = []
    seen: set[str] = set()
    for r in raws:
        ip = (r.ip or "").split("%")[0].strip()
        try:
            addr = ipaddress.IPv4Address(ip)
        except ValueError:
            continue
        if ip in seen:
            continue
        seen.add(ip)
        if addr.is_loopback:
            continue  # 127.x لا يُعرض إطلاقاً
        if addr.is_link_local:
            excluded.append(Excluded(r.name, ip, "عنوان 169.254 (APIPA): المحول لم يحصل على عنوان من الراوتر"))
            continue
        if addr.is_unspecified or addr.is_multicast:
            continue
        if not r.up:
            excluded.append(Excluded(r.name, ip, "المحول غير متصل"))
            continue
        kind = classify(r)
        is_default = ip == default_route_ip
        score = 0
        score += 40 if _is_private(ip) else 0
        score += 30 if r.gateway else 0
        score += 25 if is_default else 0
        score += {"wifi": 20, "ethernet": 20, "hotspot": 12, "usb": 5, "other": 5, "vpn": -45, "virtual": -60}[kind]
        warnings = []
        if kind == "virtual":
            warnings.append("محول افتراضي (آلة افتراضية/WSL/Docker): الهاتف لا يصل إليه عادة")
        elif kind == "vpn":
            warnings.append("شبكة VPN: لا تُستخدم للاتصال المحلي عادة")
        elif not _is_private(ip):
            warnings.append("ليس عنواناً محلياً خاصاً")
        elif not r.gateway and kind not in ("hotspot",):
            warnings.append("لا يوجد راوتر (Gateway) على هذا المحول")
        good.append(Iface(r.name, ip, r.prefix, r.description, kind, KIND_LABELS[kind],
                          r.gateway or None, is_default, score, warnings=warnings))
    good.sort(key=lambda i: -i.score)
    for i in good:
        if i.kind not in ("virtual", "vpn"):
            i.recommended = True
            break
    return good, excluded


# ---------------------------------------------------------------- platform readers

def default_route_ip() -> str | None:
    """عنوان الواجهة التي يستخدمها النظام للوصول للإنترنت/الراوتر (لا تُرسل أي حزمة)."""
    for target in ("8.8.8.8", "10.255.255.255", "192.168.255.255"):
        try:
            with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
                s.connect((target, 80))
                ip = s.getsockname()[0]
                if ip and not ip.startswith(("127.", "0.")):
                    return ip
        except OSError:
            continue
    return None


_PS_SCRIPT = r"""
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$ErrorActionPreference = 'SilentlyContinue'
$out = @()
foreach ($ip in Get-NetIPAddress -AddressFamily IPv4) {
  $a = Get-NetAdapter -InterfaceIndex $ip.InterfaceIndex
  $c = Get-NetIPConfiguration -InterfaceIndex $ip.InterfaceIndex
  $out += [pscustomobject]@{
    name = $ip.InterfaceAlias; ip = $ip.IPAddress; prefix = [int]$ip.PrefixLength
    description = "$($a.InterfaceDescription)"; status = "$($a.Status)"
    hardware = if ($a) { [bool]$a.HardwareInterface } else { $null }
    gateway = "$(@($c.IPv4DefaultGateway)[0].NextHop)"
  }
}
ConvertTo-Json -InputObject @($out) -Compress
"""


def run_powershell(script: str, timeout: float = 15) -> str:
    encoded = base64.b64encode(script.encode("utf-16-le")).decode("ascii")
    out = subprocess.run(
        ["powershell", "-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-EncodedCommand", encoded],
        capture_output=True, timeout=timeout, creationflags=CREATE_NO_WINDOW if sys.platform == "win32" else 0,
    )
    return out.stdout.decode("utf-8", "replace").strip()


def parse_windows_json(text: str) -> list[RawIface]:
    data = json.loads(text or "[]")
    if isinstance(data, dict):
        data = [data]
    result = []
    for d in data:
        status = str(d.get("status") or "")
        result.append(RawIface(
            name=str(d.get("name") or "?"), ip=str(d.get("ip") or ""), prefix=d.get("prefix"),
            description=str(d.get("description") or ""), gateway=(str(d.get("gateway") or "").strip() or None),
            up=(status in ("", "Up")), hardware=d.get("hardware"),
        ))
    return result


def _windows() -> list[RawIface]:
    return parse_windows_json(run_powershell(_PS_SCRIPT))


def _linux_gateways() -> dict[str, str]:
    gws: dict[str, str] = {}
    try:
        with open("/proc/net/route") as f:
            for line in f.readlines()[1:]:
                parts = line.split()
                if len(parts) > 2 and parts[1] == "00000000":
                    gws[parts[0]] = socket.inet_ntoa(struct.pack("<L", int(parts[2], 16)))
    except OSError:
        pass
    return gws


def _linux() -> list[RawIface]:
    import fcntl  # لينكس فقط
    gws = _linux_gateways()
    result = []
    for _, name in socket.if_nameindex():
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
            req = struct.pack("256s", name.encode()[:15])
            try:
                ip = socket.inet_ntoa(fcntl.ioctl(s.fileno(), 0x8915, req)[20:24])        # SIOCGIFADDR
                mask = socket.inet_ntoa(fcntl.ioctl(s.fileno(), 0x891B, req)[20:24])      # SIOCGIFNETMASK
            except OSError:
                continue
        try:
            oper = open(f"/sys/class/net/{name}/operstate").read().strip()
        except OSError:
            oper = "unknown"
        virtual = os.path.exists(f"/sys/devices/virtual/net/{name}")
        result.append(RawIface(
            name=name, ip=ip, prefix=ipaddress.IPv4Network(f"0.0.0.0/{mask}").prefixlen,
            description="virtual" if virtual and name != "lo" else "", gateway=gws.get(name),
            up=oper in ("up", "unknown"), hardware=not virtual,
            wireless=os.path.exists(f"/sys/class/net/{name}/wireless"),
        ))
    return result


def parse_ifconfig(text: str, default_iface: str | None, gateway: str | None) -> list[RawIface]:
    result, cur, active = [], None, {}
    ips: dict[str, list[tuple[str, int]]] = {}
    for line in text.splitlines():
        m = re.match(r"^(\S+?):\s+flags=", line)
        if m:
            cur = m.group(1)
            ips.setdefault(cur, [])
            continue
        if cur is None:
            continue
        m = re.match(r"^\s+inet (\d+\.\d+\.\d+\.\d+) netmask (0x[0-9a-f]+)", line)
        if m:
            prefix = bin(int(m.group(2), 16)).count("1")
            ips[cur].append((m.group(1), prefix))
        m = re.match(r"^\s+status: (\w+)", line)
        if m:
            active[cur] = m.group(1) == "active"
    for name, lst in ips.items():
        for ip, prefix in lst:
            result.append(RawIface(name=name, ip=ip, prefix=prefix, up=active.get(name, True),
                                   gateway=gateway if name == default_iface else None,
                                   wireless=(name == "en0") or None))
    return result


def _macos() -> list[RawIface]:
    text = subprocess.run(["ifconfig"], capture_output=True, text=True, timeout=5).stdout
    route = subprocess.run(["route", "-n", "get", "default"], capture_output=True, text=True, timeout=5).stdout
    iface = re.search(r"interface: (\S+)", route)
    gw = re.search(r"gateway: (\S+)", route)
    return parse_ifconfig(text, iface.group(1) if iface else None, gw.group(1) if gw else None)


def _fallback() -> list[RawIface]:
    result = []
    dr = default_route_ip()
    if dr:
        result.append(RawIface(name="الشبكة الافتراضية", ip=dr, gateway="?"))
    try:
        for info in socket.getaddrinfo(socket.gethostname(), None, socket.AF_INET):
            result.append(RawIface(name="?", ip=info[4][0]))
    except OSError:
        pass
    return result


def read_raw() -> list[RawIface]:
    try:
        if sys.platform == "win32":
            raws = _windows()
        elif sys.platform == "darwin":
            raws = _macos()
        elif sys.platform.startswith("linux"):
            raws = _linux()
        else:
            raws = []
    except Exception:  # noqa: BLE001 — أي فشل يعود للطريقة الاحتياطية
        raws = []
    if not raws:
        raws = _fallback()
    return raws


def scan() -> dict:
    """القائمة الكاملة الجاهزة للعرض: usable مرتبة + excluded مع السبب."""
    good, excluded = rank_interfaces(read_raw(), default_route_ip())
    return {"interfaces": [asdict(i) for i in good], "excluded": [asdict(e) for e in excluded]}


def same_subnet(ip_a: str, ip_b: str, prefix: int | None) -> bool:
    try:
        net = ipaddress.IPv4Network(f"{ip_a}/{prefix or 24}", strict=False)
        return ipaddress.IPv4Address(ip_b) in net
    except ValueError:
        return False


if __name__ == "__main__":  # أداة تشخيص سريعة: python netinfo.py
    import sys
    for stream in (sys.stdout, sys.stderr):
        try:  # كونسول ويندوز (cp1252) لا يطبع العربية
            stream.reconfigure(encoding="utf-8", errors="replace")
        except (AttributeError, ValueError):
            pass
    print(json.dumps(scan(), ensure_ascii=False, indent=2))
