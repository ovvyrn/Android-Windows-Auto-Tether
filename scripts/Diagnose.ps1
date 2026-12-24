param(
    [string]$Serial,
    [switch]$Unmasked,
    [switch]$NoPause
)

$ErrorActionPreference = "Stop"
. (Join-Path $PSScriptRoot "lib\adb-common.ps1")

function Get-AndroidPkgVersion {
    param(
        [string]$AdbExe,
        [string]$Serial,
        [string]$PackageName
    )

    $pathRes = Invoke-AdbRaw -AdbExe $AdbExe -Serial $Serial -Arguments @("shell", "pm", "path", $PackageName)
    if ($pathRes.ExitCode -ne 0 -or [string]::IsNullOrWhiteSpace($pathRes.Text)) {
        return [PSCustomObject]@{ Installed = $false; VersionName = $null; VersionCode = $null; Dump = "" }
    }

    $dumpRes = Invoke-AdbRaw -AdbExe $AdbExe -Serial $Serial -Arguments @("shell", "dumpsys", "package", $PackageName)
    $verName = $null
    $verCode = $null
    if ($dumpRes.Text -match 'versionName=([^\s]+)') { $verName = $Matches[1] }
    if ($dumpRes.Text -match 'versionCode=(\d+)') { $verCode = $Matches[1] }

    return [PSCustomObject]@{
        Installed   = $true
        VersionName = $verName
        VersionCode = $verCode
        Dump        = $dumpRes.Text
    }
}

function Test-AndroidPermissionGranted {
    param(
        [string]$PackageDump,
        [string]$Permission
    )
    if ([string]::IsNullOrWhiteSpace($PackageDump)) { return $false }
    $escaped = [regex]::Escape($Permission)
    return ($PackageDump -match "${escaped}:\s*granted=true")
}

$report = New-Object System.Collections.Generic.List[string]
$report.Add('```text')
$report.Add("=== Android-Windows Auto Tether Diagnostic Report ===")
$report.Add("Generated: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz')")

# Windows info
$os = Get-CimInstance Win32_OperatingSystem -ErrorAction SilentlyContinue
$osCaption = if ($os) { "$($os.Caption) (Build $($os.BuildNumber))" } else { [Environment]::OSVersion.VersionString }
$report.Add("")
$report.Add("[Windows Environment]")
$report.Add("OS         : $osCaption")
$report.Add("PowerShell : $($PSVersionTable.PSVersion)")

$adb = Find-AdbExecutable
if ($adb) {
    $adbVer = Invoke-AdbRaw -AdbExe $adb -Arguments @("version")
    $firstLine = ($adbVer.Lines | Select-Object -First 1)
    $report.Add("ADB Path   : $adb")
    $report.Add("ADB Version: $firstLine")
}
else {
    $report.Add("ADB Path   : NOT FOUND")
}

$btAdapters = @(Get-PnpDevice -Class Bluetooth -Status OK -ErrorAction SilentlyContinue | Where-Object { $_.InstanceId -match '^(USB|PCI|SD_BUS)\\' } | Select-Object -First 3)
if ($btAdapters.Count -gt 0) {
    $report.Add("BT Adapter : $(($btAdapters.FriendlyName) -join '; ')")
}
else {
    $report.Add("BT Adapter : None detected or unavailable")
}

$btPaired = @(Get-PnpDevice -Class Bluetooth -Status OK -ErrorAction SilentlyContinue | Where-Object { $_.InstanceId -match '^BTHENUM\\DEV_' } | Select-Object -ExpandProperty FriendlyName -Unique)
if ($btPaired.Count -gt 0) {
    $report.Add("BT Paired  : $(($btPaired | Select-Object -First 8) -join '; ')")
}

$wlanState = & netsh wlan show interfaces 2>$null | Select-String -Pattern '^\s*(Name|State)\s*:' | ForEach-Object { $_.Line.Trim() }
if ($wlanState) {
    $report.Add("Wi-Fi      : $($wlanState -join ' | ')")
}

# Android info
$report.Add("")
$report.Add("[Android Device]")

if (-not $adb) {
    $report.Add("Status     : Skipped (adb.exe not installed)")
}
else {
    try {
        $device = Select-AdbDevice -AdbExe $adb -PreferredSerial $Serial -NonInteractive:$NoPause
        $shownSerial = if ($Unmasked) { $device.Serial } else { Mask-SensitiveValue $device.Serial }
        $manufacturer = (Invoke-AdbRaw -AdbExe $adb -Serial $device.Serial -Arguments @("shell", "getprop", "ro.product.manufacturer")).Text
        $model = (Invoke-AdbRaw -AdbExe $adb -Serial $device.Serial -Arguments @("shell", "getprop", "ro.product.model")).Text
        $androidVer = (Invoke-AdbRaw -AdbExe $adb -Serial $device.Serial -Arguments @("shell", "getprop", "ro.build.version.release")).Text
        $sdkVer = (Invoke-AdbRaw -AdbExe $adb -Serial $device.Serial -Arguments @("shell", "getprop", "ro.build.version.sdk")).Text
        $abi = (Invoke-AdbRaw -AdbExe $adb -Serial $device.Serial -Arguments @("shell", "getprop", "ro.product.cpu.abi")).Text

        $report.Add("Serial     : $shownSerial")
        $report.Add("Device     : $manufacturer $model")
        $report.Add("Android    : $androidVer (SDK $sdkVer), ABI: $abi")

        $shInfo = Get-AndroidPkgVersion -AdbExe $adb -Serial $device.Serial -PackageName "moe.shizuku.privileged.api"
        $mdInfo = Get-AndroidPkgVersion -AdbExe $adb -Serial $device.Serial -PackageName "com.arlosoft.macrodroid"
        $shRunning = if ($shInfo.Installed) { Test-ShizukuRunning -AdbExe $adb -Serial $device.Serial } else { $false }

        $report.Add("")
        $report.Add("[Shizuku]")
        if ($shInfo.Installed) {
            $report.Add("Installed  : Yes (versionName=$($shInfo.VersionName), versionCode=$($shInfo.VersionCode))")
            $report.Add("Running    : $shRunning")
            if ($androidVer -match '^17' -and $shInfo.VersionName -and $shInfo.VersionName -match '^13\.[0-6]\.') {
                $report.Add("WARNING    : Shizuku $($shInfo.VersionName) on Android 17 may fail binder handoff! Use thedjchi/Shizuku v13.7.0+.")
            }
        }
        else {
            $report.Add("Installed  : No")
        }

        $report.Add("")
        $report.Add("[MacroDroid]")
        if ($mdInfo.Installed) {
            $report.Add("Installed  : Yes (versionName=$($mdInfo.VersionName), versionCode=$($mdInfo.VersionCode))")
            $perms = @(
                "android.permission.WRITE_SECURE_SETTINGS",
                "android.permission.NEARBY_WIFI_DEVICES",
                "android.permission.ACCESS_FINE_LOCATION",
                "moe.shizuku.manager.permission.API_V23"
            )
            foreach ($p in $perms) {
                $granted = Test-AndroidPermissionGranted -PackageDump $mdInfo.Dump -Permission $p
                $report.Add("Perm $p : $granted")
            }
        }
        else {
            $report.Add("Installed  : No")
        }

        $whitelistRes = Invoke-AdbRaw -AdbExe $adb -Serial $device.Serial -Arguments @("shell", "dumpsys", "deviceidle", "whitelist")
        $shWhitelisted = ($whitelistRes.Text -match 'moe\.shizuku\.privileged\.api')
        $mdWhitelisted = ($whitelistRes.Text -match 'com\.arlosoft\.macrodroid')
        $adbTimeout = (Invoke-AdbRaw -AdbExe $adb -Serial $device.Serial -Arguments @("shell", "settings", "get", "global", "adb_allowed_connection_time")).Text

        $report.Add("")
        $report.Add("[Battery & ADB Stability]")
        $report.Add("Battery Whitelist (Shizuku)   : $shWhitelisted")
        $report.Add("Battery Whitelist (MacroDroid): $mdWhitelisted")
        $report.Add("adb_allowed_connection_time   : $adbTimeout")
    }
    catch {
        $report.Add("Status     : $($_.Exception.Message)")
    }
}

$report.Add('```')
$finalText = $report -join "`r`n"

Write-Host ""
Write-Host $finalText
Write-Host ""

try {
    Set-Clipboard -Value $finalText -ErrorAction Stop
    Write-Host "[OK] Diagnostic report copied to clipboard (serial masked)." -ForegroundColor Green
}
catch {
    Write-Host "[INFO] Copy the block above when opening a GitHub issue." -ForegroundColor Gray
}

if (-not $NoPause) {
    Write-Host ""
    Read-Host "Press Enter to exit" | Out-Null
}
