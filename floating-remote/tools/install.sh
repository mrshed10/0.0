#!/usr/bin/env bash
# =====================================================================
# الخطوة 3: تثبيت "مخصص الريموت العائم" على شاشة ImpeX وتفعيل صلاحياته عبر ADB
# الاستخدام:  ./install.sh [مسار-APK] [IP:PORT]
# - يضيف الخدمة إلى قائمة خدمات الإمكانية الحالية دون حذف غيرها.
# - لا يعطّل ولا يجمّد أي حزمة، ويتحقق أن الواجهة الأصلية سليمة.
# =====================================================================
set -eu
HERE="$(cd "$(dirname "$0")" && pwd)"
APK="${1:-$HERE/../dist/floating-remote-release.apk}"
TV="${2:-192.168.43.150:5555}"
PKG=com.floatremote.tv
SVC="$PKG/$PKG.RemoteService"
LAUNCHER=com.cvte.tv.launcher.saturn

[ -f "$APK" ] || { echo "لم يُعثر على الملف: $APK"; exit 1; }
adb connect "$TV"
adb -s "$TV" get-state >/dev/null || { echo "تعذر الاتصال بـ $TV"; exit 1; }
A=(adb -s "$TV")
tvsh() { "${A[@]}" shell "$@" | tr -d '\r'; }

echo "الجهاز: $(tvsh getprop ro.product.model) • أندرويد $(tvsh getprop ro.build.version.release) • ABI: $(tvsh getprop ro.product.cpu.abi)"

echo "== 1) تثبيت APK"
"${A[@]}" install -r "$APK"

echo "== 2) صلاحية الظهور فوق التطبيقات (SYSTEM_ALERT_WINDOW)"
tvsh appops set $PKG SYSTEM_ALERT_WINDOW allow
# أندرويد 13+: السماح بالإعدادات المقيدة للتطبيقات المثبتة يدوياً (يُتجاهل إن لم يكن مدعوماً)
tvsh appops set $PKG ACCESS_RESTRICTED_SETTINGS allow >/dev/null 2>&1 || true

echo "== 3) تفعيل خدمة إمكانية الوصول (مع الإبقاء على الخدمات الحالية)"
cur="$(tvsh settings get secure enabled_accessibility_services)"
if [ -z "$cur" ] || [ "$cur" = "null" ]; then new="$SVC"
elif echo "$cur" | grep -q "$SVC"; then new="$cur"
else new="$cur:$SVC"; fi
tvsh settings put secure enabled_accessibility_services "$new"
tvsh settings put secure accessibility_enabled 1
sleep 2

echo "== 4) التحقق"
if tvsh dumpsys accessibility | grep -q "$PKG"; then echo "✓ الخدمة تعمل"; else echo "✗ الخدمة لم تبدأ — فعّلها يدوياً من الإعدادات > إمكانية الوصول"; fi
tvsh appops get $PKG SYSTEM_ALERT_WINDOW
if tvsh pm list packages -d | grep -q "$LAUNCHER"; then
  echo "⚠ تحذير: الواجهة الأصلية $LAUNCHER معطّلة على الجهاز (ليس بسبب هذا التطبيق). لإعادتها: adb shell pm enable $LAUNCHER"
else
  echo "✓ الواجهة الأصلية $LAUNCHER سليمة ومفعّلة"
fi

echo "== 5) فتح شاشة الإعدادات على التلفاز"
tvsh am start -n $PKG/.SettingsActivity >/dev/null
echo "تم. الخدمة ستعمل تلقائياً بعد كل إقلاع للشاشة."
