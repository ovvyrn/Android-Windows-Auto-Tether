param(
    [string]$Serial,
    [switch]$NoPause
)

$ErrorActionPreference = "Stop"
. (Join-Path $PSScriptRoot "lib\adb-common.ps1")

function Exit-WithPause {
    param([int]$Code)
    if (-not $NoPause) {
        Write-Host ""
        Read-Host "Press Enter to exit" | Out-Null
    }
    exit $Code
}

function Invoke-CheckedAdbStep {
    param(
        [Parameter(Mandatory)][string]$AdbExe,
        [Parameter(Mandatory)][string]$Serial,
        [Parameter(Mandatory)][string]$Description,
        [Parameter(Mandatory)][string[]]$Arguments,
        [switch]$Optional
    )

    $res = Invoke-AdbRaw -AdbExe $AdbExe -Serial $Serial -Arguments $Arguments
    if ($res.ExitCode -eq 0 -and $res.Text -notmatch 'Exception|SecurityException|Unknown permission|Failure') {
        Write-Host "  [OK]   $Description" -ForegroundColor Green
        return $true
    }

    if ($Optional) {
        Write-Host "  [WARN] $Description (optional/non-fatal): $($res.Text)" -ForegroundColor Yellow
        return $true
    }

    Write-Host "  [FAIL] $Description -> $($res.Text)" -ForegroundColor Red
    return $false
}

try {
    Write-Host ""
    Write-Host "=== First-Time ADB Permission Setup ===" -ForegroundColor Cyan
    Write-Host "Grants MacroDroid and Shizuku the permissions needed on Android 13-17."
    Write-Host "Make sure Developer options + USB debugging are ON and your phone is plugged in."
    Write-Host ""

    $adb = Find-AdbExecutable
    if (-not $adb) {
        Write-Host "[ERROR] Could not find adb.exe! Install Google.PlatformTools first:" -ForegroundColor Red
        Write-Host "  winget install --id Google.PlatformTools -e"
        Exit-WithPause 1
    }

    $device = Select-AdbDevice -AdbExe $adb -PreferredSerial $Serial -NonInteractive:$NoPause
    $devLabel = if ($device.Model) { "$($device.Model) [$($device.Serial)]" } else { $device.Serial }
    Write-Host "Using device: $devLabel" -ForegroundColor Gray

    $sdkRes = Invoke-AdbRaw -AdbExe $adb -Serial $device.Serial -Arguments @("shell", "getprop", "ro.build.version.sdk")
    $sdkInt = 0
    [void][int]::TryParse($sdkRes.Text.Trim(), [ref]$sdkInt)
    if ($sdkInt -gt 0) {
        Write-Host "Detected Android SDK level: $sdkInt" -ForegroundColor Gray
    }

    $mdCheck = Invoke-AdbRaw -AdbExe $adb -Serial $device.Serial -Arguments @("shell", "pm", "path", "com.arlosoft.macrodroid")
    if ($mdCheck.ExitCode -ne 0 -or [string]::IsNullOrWhiteSpace($mdCheck.Text)) {
        throw "MacroDroid (com.arlosoft.macrodroid) is not installed on this phone. Install it from Google Play first."
    }

    $shCheck = Invoke-AdbRaw -AdbExe $adb -Serial $device.Serial -Arguments @("shell", "pm", "path", "moe.shizuku.privileged.api")
    $shInstalled = ($shCheck.ExitCode -eq 0 -and -not [string]::IsNullOrWhiteSpace($shCheck.Text))
    if (-not $shInstalled) {
        Write-Host "[WARN] Shizuku (moe.shizuku.privileged.api) is not installed yet. Shizuku-specific steps will be skipped/warned." -ForegroundColor Yellow
    }

    Write-Host ""
    Write-Host "Applying permissions & battery exemptions..." -ForegroundColor Cyan

    $allCriticalOk = $true

    $allCriticalOk = (Invoke-CheckedAdbStep -AdbExe $adb -Serial $device.Serial -Description "MacroDroid: WRITE_SECURE_SETTINGS" -Arguments @("shell", "pm", "grant", "com.arlosoft.macrodroid", "android.permission.WRITE_SECURE_SETTINGS")) -and $allCriticalOk
    $allCriticalOk = (Invoke-CheckedAdbStep -AdbExe $adb -Serial $device.Serial -Description "MacroDroid: ACCESS_FINE_LOCATION" -Arguments @("shell", "pm", "grant", "com.arlosoft.macrodroid", "android.permission.ACCESS_FINE_LOCATION")) -and $allCriticalOk

    $isAndroid13Plus = ($sdkInt -eq 0 -or $sdkInt -ge 33)
    if ($isAndroid13Plus) {
        $allCriticalOk = (Invoke-CheckedAdbStep -AdbExe $adb -Serial $device.Serial -Description "MacroDroid: NEARBY_WIFI_DEVICES" -Arguments @("shell", "pm", "grant", "com.arlosoft.macrodroid", "android.permission.NEARBY_WIFI_DEVICES")) -and $allCriticalOk
    }

    if ($shInstalled) {
        $allCriticalOk = (Invoke-CheckedAdbStep -AdbExe $adb -Serial $device.Serial -Description "MacroDroid: moe.shizuku.manager.permission.API_V23" -Arguments @("shell", "pm", "grant", "com.arlosoft.macrodroid", "moe.shizuku.manager.permission.API_V23")) -and $allCriticalOk
        if ($isAndroid13Plus) {
            [void](Invoke-CheckedAdbStep -AdbExe $adb -Serial $device.Serial -Description "Shizuku: POST_NOTIFICATIONS" -Arguments @("shell", "pm", "grant", "moe.shizuku.privileged.api", "android.permission.POST_NOTIFICATIONS") -Optional)
        }
        $allCriticalOk = (Invoke-CheckedAdbStep -AdbExe $adb -Serial $device.Serial -Description "Battery whitelist: Shizuku" -Arguments @("shell", "dumpsys", "deviceidle", "whitelist", "+moe.shizuku.privileged.api")) -and $allCriticalOk
    }

    $allCriticalOk = (Invoke-CheckedAdbStep -AdbExe $adb -Serial $device.Serial -Description "Battery whitelist: MacroDroid" -Arguments @("shell", "dumpsys", "deviceidle", "whitelist", "+com.arlosoft.macrodroid")) -and $allCriticalOk
    [void](Invoke-CheckedAdbStep -AdbExe $adb -Serial $device.Serial -Description "Disable ADB auth timeout (adb_allowed_connection_time=0)" -Arguments @("shell", "settings", "put", "global", "adb_allowed_connection_time", "0") -Optional)

    Write-Host ""
    if ($allCriticalOk) {
        Write-Host "[OK] Setup complete! Now run Restart-Shizuku.bat to start Shizuku." -ForegroundColor Green
        Exit-WithPause 0
    }
    else {
        Write-Host "[FAIL] One or more critical steps failed. Review the [FAIL] lines above or run Diagnose.bat." -ForegroundColor Red
        Exit-WithPause 1
    }
}
catch {
    Write-Host ""
    Write-Host "[ERROR] $($_.Exception.Message)" -ForegroundColor Red
    Exit-WithPause 1
}
