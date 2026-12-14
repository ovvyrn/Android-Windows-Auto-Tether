@echo off
title Setup MacroDroid + Shizuku Permissions (Android-Windows Auto Tether)
echo.
echo === First-Time ADB Permission Setup ===
echo Grants MacroDroid and Shizuku the permissions needed on Android 15-17.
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

echo [ERROR] Could not find adb.exe! Install Google.PlatformTools first.
pause
exit /b 1

:found_adb
"%ADB_EXE%" start-server >nul 2>&1
ping -n 3 127.0.0.1 >nul

set "DEVICE_FOUND="
for /f "tokens=1,2" %%a in ('"%ADB_EXE%" devices') do (
    if "%%b"=="device" set "DEVICE_FOUND=1"
)

if not defined DEVICE_FOUND (
    echo [ERROR] No authorized Android device detected.
    "%ADB_EXE%" devices
    pause
    exit /b 1
)

echo Granting MacroDroid permissions...
"%ADB_EXE%" shell pm grant com.arlosoft.macrodroid android.permission.WRITE_SECURE_SETTINGS
"%ADB_EXE%" shell pm grant com.arlosoft.macrodroid android.permission.NEARBY_WIFI_DEVICES
"%ADB_EXE%" shell pm grant com.arlosoft.macrodroid android.permission.ACCESS_FINE_LOCATION
"%ADB_EXE%" shell pm grant com.arlosoft.macrodroid moe.shizuku.manager.permission.API_V23

echo Granting Shizuku notification permission...
"%ADB_EXE%" shell pm grant moe.shizuku.privileged.api android.permission.POST_NOTIFICATIONS

echo Whitelisting Shizuku and MacroDroid from battery optimization...
"%ADB_EXE%" shell dumpsys deviceidle whitelist +moe.shizuku.privileged.api
"%ADB_EXE%" shell dumpsys deviceidle whitelist +com.arlosoft.macrodroid

echo Disabling ADB authorization timeout (keeps your PC trusted)...
"%ADB_EXE%" shell settings put global adb_allowed_connection_time 0

echo.
echo [OK] Setup complete! Now run Restart-Shizuku.bat to start Shizuku.
echo.
pause
