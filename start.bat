@echo off
chcp 65001 >nul
cd /d "%~dp0"
call powershell -NoProfile -File "%~dp0tool\start_local.ps1"
if errorlevel 1 pause
exit /b %errorlevel%
