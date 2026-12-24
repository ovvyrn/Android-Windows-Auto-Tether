@echo off
title Diagnose Setup (Android-Windows Auto Tether)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Diagnose.ps1" %*
exit /b %errorlevel%
