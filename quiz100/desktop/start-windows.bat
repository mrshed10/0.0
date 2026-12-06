@echo off
chcp 65001 >nul
title Quiz100 - من سيربح 100 ريال
cd /d "%~dp0"
where node >nul 2>nul
if errorlevel 1 (
  echo.
  echo  يلزم تثبيت Node.js من https://nodejs.org  ثم أعد تشغيل هذا الملف.
  echo  او استخدم نسخة Quiz100.exe الجاهزة.
  echo.
  pause
  exit /b
)
node server.js
pause
