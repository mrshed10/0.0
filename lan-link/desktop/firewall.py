"""
جدار حماية ويندوز: فحص الحالة وإصلاحها بنقرة (بصلاحيات المسؤول عبر نافذة UAC).

أسباب شائعة لفشل الاتصال رغم أن البرنامج يعمل:
  1. لا توجد قاعدة سماح للمنفذ، والشبكة مصنفة "عامة" (Public).
  2. عند أول تشغيل ضغط المستخدم "إلغاء" في نافذة ويندوز، فأنشأ ويندوز قاعدة **حظر**
     لبرنامج python.exe / LanLink.exe — وقواعد الحظر تتغلب على أي قاعدة سماح.
الإصلاح يحذف قواعد الحظر الخاصة بالبرنامج ويضيف قاعدتي سماح محصورتين في الشبكة المحلية
(RemoteAddress = LocalSubnet) لكل أنواع الشبكات، فلا يُفتح المنفذ للإنترنت.
"""
from __future__ import annotations

import base64
import json
import subprocess
import sys

from netinfo import CREATE_NO_WINDOW, run_powershell

RULE_PREFIX = "LanLink"


def _q(s: str) -> str:
    """نص PowerShell بين علامتي ' مع تهريب العلامة نفسها."""
    return "'" + s.replace("'", "''") + "'"


def status_script(program: str, port: int, udp_port: int) -> str:
    return f"""
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$ErrorActionPreference = 'SilentlyContinue'
$rules = @(Get-NetFirewallRule -DisplayName {_q(RULE_PREFIX + '*')} | Where-Object {{ $_.Enabled -eq 'True' -and $_.Action -eq 'Allow' }})
$ports = @($rules | Get-NetFirewallPortFilter | ForEach-Object {{ "$($_.Protocol):$($_.LocalPort)" }})
$block = @(Get-NetFirewallApplicationFilter -Program {_q(program)} | Get-NetFirewallRule |
  Where-Object {{ $_.Enabled -eq 'True' -and $_.Action -eq 'Block' -and $_.Direction -eq 'Inbound' }})
$profiles = @(Get-NetConnectionProfile | ForEach-Object {{ [pscustomobject]@{{ alias = $_.InterfaceAlias; category = "$($_.NetworkCategory)" }} }})
$enabled = @(Get-NetFirewallProfile | Where-Object {{ $_.Enabled }} | ForEach-Object {{ "$($_.Name)" }})
[pscustomobject]@{{
  tcp = [bool]($ports -contains 'TCP:{port}'); udp = [bool]($ports -contains 'UDP:{udp_port}')
  blockRules = $block.Count; profiles = $profiles; enabledProfiles = $enabled
}} | ConvertTo-Json -Depth 4 -Compress
"""


def fix_script(program: str, port: int, udp_port: int) -> str:
    return f"""
$ErrorActionPreference = 'Continue'
Get-NetFirewallRule -DisplayName {_q(RULE_PREFIX + '*')} | Remove-NetFirewallRule
Get-NetFirewallApplicationFilter -Program {_q(program)} | Get-NetFirewallRule |
  Where-Object {{ $_.Action -eq 'Block' -and $_.Direction -eq 'Inbound' }} | Remove-NetFirewallRule
New-NetFirewallRule -DisplayName {_q(f'{RULE_PREFIX} TCP {port}')} -Direction Inbound -Action Allow -Protocol TCP `
  -LocalPort {port} -RemoteAddress LocalSubnet -Profile Any | Out-Null
New-NetFirewallRule -DisplayName {_q(f'{RULE_PREFIX} UDP {udp_port}')} -Direction Inbound -Action Allow -Protocol UDP `
  -LocalPort {udp_port} -RemoteAddress LocalSubnet -Profile Any | Out-Null
"""


def interpret(raw: dict) -> dict:
    """تحويل نتيجة الفحص إلى حالة + رسائل مفهومة (دالة نقية مُختبرة)."""
    problems = []
    if raw.get("blockRules", 0) > 0:
        problems.append("توجد قاعدة **حظر** في جدار الحماية لهذا البرنامج (غالباً بسبب ضغط \"إلغاء\" عند أول تشغيل). "
                        "قواعد الحظر تتغلب على السماح، فالهاتف لن يصل.")
    if not raw.get("tcp"):
        problems.append("لا توجد قاعدة تسمح بالمنفذ TCP للهاتف.")
    if not raw.get("udp"):
        problems.append("لا توجد قاعدة تسمح بالاكتشاف التلقائي (UDP)؛ البحث التلقائي قد لا يجد الكمبيوتر.")
    profiles = raw.get("profiles") or []
    if isinstance(profiles, dict):
        profiles = [profiles]
    public = [p.get("alias") for p in profiles if str(p.get("category")) == "Public"]
    enabled = raw.get("enabledProfiles") or []
    if public and "Public" in enabled and problems:
        problems.append(f"الشبكة ({', '.join(map(str, public))}) مصنفة \"عامة\" في ويندوز، وهي الأكثر تشدداً.")
    return {"supported": True, "ok": not problems, "problems": problems, "publicNetworks": public,
            "firewallOn": bool(enabled), "raw": raw}


def check(program: str, port: int, udp_port: int) -> dict:
    if sys.platform != "win32":
        return {
            "supported": False, "ok": None, "problems": [],
            "guide": ("لينكس: sudo ufw allow from 192.168.0.0/16 to any port {p} proto tcp && "
                      "sudo ufw allow {u}/udp   •   macOS: اختر \"السماح\" عند سؤال النظام عن الاتصالات الواردة."
                      ).format(p=port, u=udp_port),
        }
    try:
        raw = json.loads(run_powershell(status_script(program, port, udp_port)) or "{}")
    except (ValueError, OSError, subprocess.SubprocessError) as e:
        return {"supported": True, "ok": None, "problems": [f"تعذّر فحص جدار الحماية: {e}"]}
    return interpret(raw)


def fix(program: str, port: int, udp_port: int) -> tuple[bool, str]:
    """يشغّل الإصلاح بصلاحيات المسؤول (تظهر نافذة UAC للمستخدم)."""
    if sys.platform != "win32":
        return False, "الإصلاح التلقائي متاح في ويندوز فقط."
    inner = base64.b64encode(fix_script(program, port, udp_port).encode("utf-16-le")).decode("ascii")
    launcher = (
        "try { $p = Start-Process powershell -Verb RunAs -Wait -PassThru -WindowStyle Hidden "
        f"-ArgumentList '-NoProfile','-ExecutionPolicy','Bypass','-EncodedCommand','{inner}'; exit $p.ExitCode }} "
        "catch { exit 1223 }"
    )
    try:
        r = subprocess.run(
            ["powershell", "-NoProfile", "-Command", launcher],
            capture_output=True, timeout=120, creationflags=CREATE_NO_WINDOW,
        )
    except (OSError, subprocess.SubprocessError) as e:
        return False, f"تعذّر تشغيل PowerShell: {e}"
    if r.returncode == 1223:
        return False, "تم رفض صلاحيات المسؤول (UAC). اضغط \"نعم\" في نافذة ويندوز لإكمال الإصلاح."
    return True, "تم تحديث جدار الحماية."
