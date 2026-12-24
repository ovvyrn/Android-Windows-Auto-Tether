@echo off
title Restart Shizuku (Android-Windows Auto Tether)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Restart-Shizuku.ps1" %*
exit /b %errorlevel%
