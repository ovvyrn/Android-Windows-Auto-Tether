@echo off
title Restart Shizuku (Android-Windows Auto Tether)
echo.
echo === Restarting Shizuku via USB ADB ===
echo Make sure Developer options + USB debugging are ON and your phone is plugged in.
echo.

set "ADB_EXE="
for /f "delims=" %%i in ('where adb 2^>nul') do (
    set "ADB_EXE=%%i"
    goto :found_adb
)

for /d %%d in ("%LOCALAPPDATA%\Microsoft\WinGet\Packages\Google.PlatformTools*") do (
    if exist "%%d\platform-tools\adb.exe" (
        set "ADB_EXE=%%d\platform-tools\adb.exe"
        goto :found_adb
    )
)

if exist "%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe" (
    set "ADB_EXE=%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe"
    goto :found_adb
)

if exist "C:\platform-tools\adb.exe" (
    set "ADB_EXE=C:\platform-tools\adb.exe"
    goto :found_adb
)

echo [ERROR] Could not find adb.exe!
echo Install Android SDK Platform-Tools first:
echo   winget install --id Google.PlatformTools -e
pause
exit /b 1

:found_adb
"%ADB_EXE%" start-server >nul 2>&1
ping -n 3 127.0.0.1 >nul

set "DEVICE_FOUND="
for /f "tokens=1,2" %%a in ('"%ADB_EXE%" devices') do (
    if "%%b"=="device" set "DEVICE_FOUND=1"
    if "%%b"=="unauthorized" (
        echo [!] Phone detected. Please unlock your phone and tap ALLOW on "Allow USB debugging?".
        pause
        exit /b 1
    )
    if "%%b"=="authorizing" (
        ping -n 3 127.0.0.1 >nul
    )
)

if not defined DEVICE_FOUND (
    for /f "tokens=1,2" %%a in ('"%ADB_EXE%" devices') do (
        if "%%b"=="device" set "DEVICE_FOUND=1"
    )
)

if not defined DEVICE_FOUND (
    echo [ERROR] No authorized Android device detected. Check your USB cable and USB debugging!
    "%ADB_EXE%" devices
    pause
    exit /b 1
)

set "SHIZUKU_PKG="
for /f "usebackq delims=" %%p in (`"%ADB_EXE%" shell pm path moe.shizuku.privileged.api`) do (
    set "SHIZUKU_PKG=%%p"
)

if not defined SHIZUKU_PKG (
    echo [ERROR] Shizuku is not installed on the connected phone!
    pause
    exit /b 1
)

set "CPU_ABI="
for /f "usebackq delims=" %%a in (`"%ADB_EXE%" shell getprop ro.product.cpu.abi`) do (
    set "CPU_ABI=%%a"
)

set "LIB_ARCH=arm64"
if /i "%CPU_ABI%"=="armeabi-v7a" set "LIB_ARCH=arm"
if /i "%CPU_ABI%"=="x86_64" set "LIB_ARCH=x86_64"
if /i "%CPU_ABI%"=="x86" set "LIB_ARCH=x86"

set "SHIZUKU_BIN=%SHIZUKU_PKG:package:=%"
set "SHIZUKU_BIN=%SHIZUKU_BIN:base.apk=lib/%%LIB_ARCH%%/libshizuku.so%"
call set "SHIZUKU_BIN=%SHIZUKU_BIN%"

echo Starting Shizuku (%LIB_ARCH%)...
"%ADB_EXE%" shell "%SHIZUKU_BIN%"
if errorlevel 1 (
    echo.
    echo [!] Direct binary start failed, trying start.sh fallback...
    "%ADB_EXE%" shell sh /sdcard/Android/data/moe.shizuku.privileged.api/start.sh
    if errorlevel 1 (
        echo.
        echo [ERROR] Failed to start Shizuku.
        pause
        exit /b 1
    )
)

"%ADB_EXE%" shell "dumpsys deviceidle whitelist +moe.shizuku.privileged.api >nul 2>&1; dumpsys deviceidle whitelist +com.arlosoft.macrodroid >nul 2>&1"
echo.
echo [OK] Shizuku is running! You can unplug your phone now.
echo.
pause
