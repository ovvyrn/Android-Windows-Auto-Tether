@echo off
title Restart Shizuku via Wireless ADB (Android-Windows Auto Tether)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Restart-Shizuku.ps1" -Wireless %*
exit /b %errorlevel%
