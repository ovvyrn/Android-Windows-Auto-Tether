@echo off
title Trigger Phone Hotspot via Bluetooth (Android-Windows Auto Tether)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Trigger-Hotspot-BT.ps1" %*
exit /b %errorlevel%
