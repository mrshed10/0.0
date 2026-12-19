@echo off
chcp 65001 >nul
rem الخطوة 3 لويندوز: install.bat [مسار-APK] [IP:PORT]
setlocal
set APK=%~1
if "%APK%"=="" set APK=%~dp0..\dist\floating-remote-release.apk
set TV=%~2
if "%TV%"=="" set TV=192.168.43.150:5555
set PKG=com.floatremote.tv
set SVC=%PKG%/%PKG%.RemoteService

adb connect %TV%
adb -s %TV% install -r "%APK%" || goto :err
adb -s %TV% shell appops set %PKG% SYSTEM_ALERT_WINDOW allow
adb -s %TV% shell appops set %PKG% ACCESS_RESTRICTED_SETTINGS allow 2>nul

rem إضافة الخدمة إلى الخدمات الحالية دون حذفها
for /f "delims=" %%i in ('adb -s %TV% shell settings get secure enabled_accessibility_services') do set CUR=%%i
set NEW=%SVC%
if not "%CUR%"=="" if not "%CUR%"=="null" set NEW=%CUR%:%SVC%
echo %CUR% | find "%SVC%" >nul && set NEW=%CUR%
adb -s %TV% shell settings put secure enabled_accessibility_services "%NEW%"
adb -s %TV% shell settings put secure accessibility_enabled 1

adb -s %TV% shell pm list packages -d | find "com.cvte.tv.launcher.saturn" >nul && echo تحذير: الواجهة الأصلية معطلة - adb shell pm enable com.cvte.tv.launcher.saturn
adb -s %TV% shell am start -n %PKG%/.SettingsActivity
echo تم.
goto :eof
:err
echo فشل التثبيت
exit /b 1
