@echo off
chcp 65001 >nul
powershell -NoProfile -File "%~dp0tool\build_web.ps1" %*
exit /b %errorlevel%
