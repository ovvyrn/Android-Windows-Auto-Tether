param(
    [string]$Serial,
    [switch]$Wireless,
    [string]$ConnectTarget,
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

try {
    Write-Host ""
    Write-Host "=== Restarting Shizuku (Android-Windows Auto Tether) ===" -ForegroundColor Cyan

    $adb = Find-AdbExecutable
    if (-not $adb) {
        Write-Host "[ERROR] Could not find adb.exe!" -ForegroundColor Red
        Write-Host "Install Android SDK Platform-Tools first:"
        Write-Host "  winget install --id Google.PlatformTools -e"
        Exit-WithPause 1
    }

    if ($Wireless -or $ConnectTarget) {
        Write-Host "Wireless ADB mode selected (requires a trusted private Wi-Fi/hotspot without AP isolation)." -ForegroundColor Yellow
        $null = Invoke-AdbRaw -AdbExe $adb -Arguments @("start-server")

        if (-not $ConnectTarget) {
            $needPair = Read-Host "Pair a new wireless debugging port first? (y/N)"
            if ($needPair -match '^[Yy]') {
                $pairTarget = Read-Host "Enter pairing IP:Port (from Wireless debugging -> Pair with pairing code)"
                $pairCode = Read-Host "Enter 6-digit pairing code"
                $pairRes = Invoke-AdbRaw -AdbExe $adb -Arguments @("pair", $pairTarget.Trim(), $pairCode.Trim())
                Write-Host $pairRes.Text
                if ($pairRes.ExitCode -ne 0) {
                    throw "Wireless ADB pairing failed."
                }
            }
            $ConnectTarget = Read-Host "Enter Wireless debugging IP:Port (shown on main Wireless debugging screen)"
        }

        if (-not [string]::IsNullOrWhiteSpace($ConnectTarget)) {
            $connRes = Invoke-AdbRaw -AdbExe $adb -Arguments @("connect", $ConnectTarget.Trim())
            Write-Host $connRes.Text
            if ($connRes.ExitCode -ne 0 -or $connRes.Text -match 'failed|cannot|refused|unable') {
                throw "Failed to connect over Wireless ADB to '$ConnectTarget'. Try USB mode or check AP isolation."
            }
            if (-not $Serial) {
                $Serial = $ConnectTarget.Trim()
            }
        }
    }
    else {
        Write-Host "Make sure Developer options + USB debugging are ON and your phone is plugged in."
    }

    $device = Select-AdbDevice -AdbExe $adb -PreferredSerial $Serial -NonInteractive:$NoPause
    $devLabel = if ($device.Model) { "$($device.Model) [$($device.Serial)]" } else { $device.Serial }
    Write-Host "Using device: $devLabel" -ForegroundColor Gray

    $pmRes = Invoke-AdbRaw -AdbExe $adb -Serial $device.Serial -Arguments @("shell", "pm", "path", "moe.shizuku.privileged.api")
    if ($pmRes.ExitCode -ne 0 -or [string]::IsNullOrWhiteSpace($pmRes.Text)) {
        throw "Shizuku (moe.shizuku.privileged.api) is not installed on the connected phone."
    }

    $abiRes = Invoke-AdbRaw -AdbExe $adb -Serial $device.Serial -Arguments @("shell", "getprop", "ro.product.cpu.abi")
    $cpuAbi = if ($abiRes.Text) { $abiRes.Text } else { "arm64-v8a" }
    $libArch = Map-AbiToLibDir -Abi $cpuAbi
    $shizukuBin = Resolve-ShizukuBinaryPath -PmPathOutput $pmRes.Text -CpuAbi $cpuAbi

    if (-not $shizukuBin) {
        throw "Could not resolve libshizuku.so path from: $($pmRes.Text)"
    }

    Write-Host "Starting Shizuku ($libArch)..." -ForegroundColor Cyan
    $startRes = Invoke-AdbRaw -AdbExe $adb -Serial $device.Serial -Arguments @("shell", $shizukuBin)
    if ($startRes.Text) {
        Write-Host $startRes.Text
    }

    if ($startRes.ExitCode -ne 0) {
        Write-Host "[!] Direct binary start returned exit $($startRes.ExitCode), trying start.sh fallback..." -ForegroundColor Yellow
        $fallbackRes = Invoke-AdbRaw -AdbExe $adb -Serial $device.Serial -Arguments @("shell", "sh", "/sdcard/Android/data/moe.shizuku.privileged.api/start.sh")
        if ($fallbackRes.Text) {
            Write-Host $fallbackRes.Text
        }
        if ($fallbackRes.ExitCode -ne 0) {
            throw "Failed to start Shizuku via both libshizuku.so and start.sh."
        }
    }

    $null = Invoke-AdbRaw -AdbExe $adb -Serial $device.Serial -Arguments @("shell", "dumpsys deviceidle whitelist +moe.shizuku.privileged.api >/dev/null 2>&1; dumpsys deviceidle whitelist +com.arlosoft.macrodroid >/dev/null 2>&1")

    Start-Sleep -Seconds 1
    if (Test-ShizukuRunning -AdbExe $adb -Serial $device.Serial) {
        Write-Host ""
        Write-Host "[OK] Shizuku is running! You can unplug your phone now." -ForegroundColor Green
    }
    else {
        Write-Host ""
        Write-Host "[WARN] Start command succeeded, but shizuku_server process was not detected yet. Open Shizuku on your phone to confirm." -ForegroundColor Yellow
    }

    Exit-WithPause 0
}
catch {
    Write-Host ""
    Write-Host "[ERROR] $($_.Exception.Message)" -ForegroundColor Red
    Exit-WithPause 1
}
