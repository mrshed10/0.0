#!/usr/bin/env bash
# =====================================================================
# الخطوة 1: فحص أزرار ريموت ImpeX 2901-DE00MPEX على لوحة CVTE
# يقارن لكل زر بين:
#   (أ) مستوى النواة  : getevent -l   (هل يرسل الريموت شيئاً أصلاً؟)
#   (ب) مستوى الخدمة  : سجل FRemote من AccessibilityService
# النتيجة:  يصل للنواة + يصل للخدمة   => قابل للتخصيص
#           يصل للنواة + لا يصل للخدمة => محجوز على مستوى النظام (CVTE)
# الاستخدام:  ./scan_keys.sh [IP:PORT]      (الافتراضي 192.168.43.150:5555)
#             ./scan_keys.sh --live [IP:PORT]  عرض حي لـ getevent -l
# ملاحظة أمان: السكربت للقراءة فقط؛ لا يعطّل ولا يغيّر أي حزمة.
# =====================================================================
set -u
LIVE=0
if [ "${1:-}" = "--live" ]; then LIVE=1; shift; fi
TV="${1:-192.168.43.150:5555}"
WAIT="${WAIT:-6}"
PKG=com.floatremote.tv
OUT="keys_report_$(date +%Y%m%d_%H%M%S).md"
BUTTONS=("الأحمر" "الأخضر" "الأصفر" "الأزرق" "YOU" "NETFLIX" "QV" "INFO" "INDEX" "FAV" "SUBTITLE" "ASPECT" "TEXT/CC" "HOLD" "MIX" "SIZE" "REVEAL")

adb connect "$TV" >/dev/null 2>&1
if ! adb -s "$TV" get-state >/dev/null 2>&1; then
  echo "تعذر الاتصال بـ $TV — تأكد من تفعيل تصحيح USB/الشبكة على الشاشة ومن وجودك على نفس الشبكة."; exit 1
fi
A=(adb -s "$TV")

if [ $LIVE -eq 1 ]; then
  echo "عرض حي (Ctrl+C للخروج). اضغط أزرار الريموت:"
  exec "${A[@]}" shell -tt getevent -lt
fi

echo "الجهاز: $("${A[@]}" shell getprop ro.product.model | tr -d '\r')  •  أندرويد $("${A[@]}" shell getprop ro.build.version.release | tr -d '\r')  •  $("${A[@]}" shell getprop ro.product.cpu.abi | tr -d '\r')"
SVC_ON=0
if "${A[@]}" shell settings get secure enabled_accessibility_services | grep -q "$PKG"; then SVC_ON=1; fi
[ $SVC_ON -eq 0 ] && echo "تنبيه: خدمة $PKG غير مفعّلة — سيُفحص مستوى النواة فقط. ثبّت التطبيق أولاً عبر install.sh لتحديد الأزرار المحجوزة."

{
  echo "# تقرير أزرار الريموت 2901-DE00MPEX"
  echo
  echo "- الجهاز: $TV — $(date)"
  echo "- الخدمة مفعّلة أثناء الفحص: $([ $SVC_ON -eq 1 ] && echo نعم || echo لا)"
  echo
  echo "## أجهزة الإدخال"
  echo '```'
  "${A[@]}" shell getevent -lp 2>/dev/null | tr -d '\r' | grep -E "^add device|  name:"
  echo '```'
  echo
  echo "## النتائج"
  echo
  echo "| الزر | getevent (النواة) | MSC_SCAN | keyCode عند الخدمة | النافذة بعد الضغط | الحكم |"
  echo "|---|---|---|---|---|---|"
} > "$OUT"

echo "لا تحرك الماوس الهوائي أثناء الفحص. لكل زر لديك $WAIT ثوانٍ. اضغط Enter لتخطي التأكيد بين الأزرار."
for b in "${BUTTONS[@]}"; do
  read -r -p ">> جاهز للزر [$b]؟ اضغط Enter ثم اضغط الزر في الريموت مرة واحدة... " _
  "${A[@]}" logcat -c </dev/null >/dev/null 2>&1
  raw=$("${A[@]}" shell -tt "timeout $WAIT getevent -lq" </dev/null 2>/dev/null | tr -d '\r')
  key=$(echo "$raw" | grep "EV_KEY" | grep -E "DOWN|00000001" | head -1 | awk '{print $3}')
  scan=$(echo "$raw" | grep "MSC_SCAN" | head -1 | awk '{print $4}')
  sleep 0.7
  acc=$("${A[@]}" logcat -d -s FRemote:I </dev/null 2>/dev/null | tr -d '\r' | grep "KEY code=" | head -1 | sed 's/.*KEY //')
  win=$("${A[@]}" shell dumpsys window </dev/null 2>/dev/null | tr -d '\r' | grep -m1 mCurrentFocus | sed 's/.* \([^ ]*\)}.*/\1/')

  if [ -z "$key" ] && [ -z "$scan" ]; then verdict="⚪ لم يُلتقط شيء (الزر لا يرسل أو لم يُضغط)"
  elif [ $SVC_ON -eq 0 ]; then verdict="❔ يصل للنواة — فعّل الخدمة لتحديد الحجز"
  elif [ -n "$acc" ]; then verdict="✅ يصل لـ AccessibilityService (قابل للتخصيص)"
  else verdict="⛔ محجوز على مستوى النظام (CVTE)"; fi

  echo "   النواة: ${key:-—}  scan: ${scan:-—}  الخدمة: ${acc:-—}  =>  $verdict"
  echo "| $b | ${key:-—} | ${scan:-—} | ${acc:-—} | ${win:-—} | $verdict |" >> "$OUT"
  # إن فتح الزر تطبيقاً (مثل NETFLIX/YOU) نعود للخلف بأمان
done

echo
echo "تم حفظ التقرير في: $OUT"
echo "تلميح: لمعرفة ملف ربط الأزرار في النظام:  adb -s $TV shell dumpsys input | grep -i KeyLayoutFile"
