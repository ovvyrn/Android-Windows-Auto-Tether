@echo off
title Setup MacroDroid + Shizuku Permissions (Android-Windows Auto Tether)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Setup-MacroDroid-Perms.ps1" %*
exit /b %errorlevel%
