#!/usr/bin/env bash
# إزالة الخدمة من قائمة الإمكانية ثم حذف التطبيق (دون لمس أي خدمة أو حزمة أخرى)
set -eu
TV="${1:-192.168.43.150:5555}"
PKG=com.floatremote.tv
adb connect "$TV"
A=(adb -s "$TV")
cur="$("${A[@]}" shell settings get secure enabled_accessibility_services | tr -d '\r')"
new="$(echo "$cur" | tr ':' '\n' | grep -v "^$PKG/" | paste -sd: -)"
if [ -z "$new" ]; then "${A[@]}" shell settings delete secure enabled_accessibility_services
else "${A[@]}" shell settings put secure enabled_accessibility_services "$new"; fi
"${A[@]}" uninstall "$PKG"
