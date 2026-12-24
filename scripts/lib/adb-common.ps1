Set-StrictMode -Version Latest

function Find-AdbExecutable {
    [CmdletBinding()]
    param()

    $cmd = Get-Command adb -ErrorAction SilentlyContinue
    if ($cmd -and $cmd.Source -and (Test-Path -LiteralPath $cmd.Source)) {
        return $cmd.Source
    }

    $candidates = @()

    if ($env:LOCALAPPDATA) {
        $wingetGlob = Join-Path $env:LOCALAPPDATA "Microsoft\WinGet\Packages\Google.PlatformTools*\platform-tools\adb.exe"
        $wingetMatches = @(Get-ChildItem -Path $wingetGlob -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending)
        foreach ($m in $wingetMatches) {
            $candidates += $m.FullName
        }
        $candidates += (Join-Path $env:LOCALAPPDATA "Android\Sdk\platform-tools\adb.exe")
    }

    $candidates += "C:\platform-tools\adb.exe"

    if ($env:USERPROFILE) {
        $candidates += (Join-Path $env:USERPROFILE "scoop\apps\adb\current\adb.exe")
    }

    if ($env:ProgramData) {
        $candidates += (Join-Path $env:ProgramData "chocolatey\bin\adb.exe")
    }

    foreach ($path in $candidates) {
        if ($path -and (Test-Path -LiteralPath $path)) {
            return $path
        }
    }

    return $null
}

function Parse-AdbDevicesOutput {
    [CmdletBinding()]
    param(
        [AllowEmptyString()]
        [string]$RawOutput
    )

    $devices = @()
    if ([string]::IsNullOrWhiteSpace($RawOutput)) {
        return $devices
    }

    $lines = $RawOutput -split "`r?`n"
    foreach ($rawLine in $lines) {
        $line = $rawLine.Trim()
        if (-not $line) { continue }
        if ($line -eq "List of devices attached") { continue }
        if ($line -like "*daemon not running*" -or $line -like "*daemon started*") { continue }

        if ($line -match '^(\S+)\s+(\S+)(.*)$') {
            $serial = $Matches[1]
            $state = $Matches[2]
            $rest = $Matches[3].Trim()

            $model = $null
            $product = $null
            $deviceName = $null
            $transportId = $null

            if ($rest -match 'model:(\S+)') { $model = $Matches[1] }
            if ($rest -match 'product:(\S+)') { $product = $Matches[1] }
            if ($rest -match 'device:(\S+)') { $deviceName = $Matches[1] }
            if ($rest -match 'transport_id:(\S+)') { $transportId = $Matches[1] }

            $devices += [PSCustomObject]@{
                Serial      = $serial
                State       = $state
                Model       = $model
                Product     = $product
                Device      = $deviceName
                TransportId = $transportId
            }
        }
    }

    return $devices
}

function Invoke-AdbRaw {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$AdbExe,

        [string]$Serial,

        [Parameter(Mandatory)]
        [string[]]$Arguments
    )

    $fullArgs = @()
    if ($Serial) {
        $fullArgs += @("-s", $Serial)
    }
    $fullArgs += $Arguments

    $prevEap = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try {
        $outputLines = & $AdbExe @fullArgs 2>&1
        $exitCode = $LASTEXITCODE
    }
    finally {
        $ErrorActionPreference = $prevEap
    }

    $cleaned = @(
        foreach ($item in @($outputLines)) {
            if ($null -ne $item) {
                $item.ToString().Replace("`r", "")
            }
        }
    )

    return [PSCustomObject]@{
        ExitCode = $exitCode
        Lines    = $cleaned
        Text     = ($cleaned -join "`n").Trim()
    }
}

function Select-AdbDevice {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$AdbExe,

        [string]$PreferredSerial,

        [switch]$NonInteractive
    )

    $null = Invoke-AdbRaw -AdbExe $AdbExe -Arguments @("start-server")
    Start-Sleep -Seconds 1

    $attempts = 0
    $maxAttempts = 3
    $devices = @()

    while ($attempts -lt $maxAttempts) {
        $attempts++
        $res = Invoke-AdbRaw -AdbExe $AdbExe -Arguments @("devices", "-l")
        $devices = @(Parse-AdbDevicesOutput -RawOutput $res.Text)

        $authorizing = @($devices | Where-Object { $_.State -eq "authorizing" })
        if ($authorizing.Count -gt 0 -and $attempts -lt $maxAttempts) {
            Start-Sleep -Seconds 2
            continue
        }
        break
    }

    $authorized = @($devices | Where-Object { $_.State -eq "device" })
    $unauthorized = @($devices | Where-Object { $_.State -eq "unauthorized" })
    $offline = @($devices | Where-Object { $_.State -eq "offline" })

    if ($PreferredSerial) {
        $match = @($authorized | Where-Object { $_.Serial -eq $PreferredSerial })
        if ($match.Count -eq 1) {
            return $match[0]
        }
        throw "Requested device serial '$PreferredSerial' is not connected/authorized."
    }

    if ($authorized.Count -eq 1) {
        return $authorized[0]
    }

    if ($authorized.Count -gt 1) {
        if ($NonInteractive) {
            throw "Multiple ADB devices connected ($($authorized.Serial -join ', ')). Re-run with -Serial <id>."
        }

        Write-Host ""
        Write-Host "Multiple authorized Android devices detected:" -ForegroundColor Yellow
        for ($i = 0; $i -lt $authorized.Count; $i++) {
            $d = $authorized[$i]
            $label = if ($d.Model) { "$($d.Serial) ($($d.Model))" } else { $d.Serial }
            Write-Host "  [$($i + 1)] $label"
        }

        while ($true) {
            $choice = Read-Host "Select device number (1-$($authorized.Count))"
            $idx = 0
            if ([int]::TryParse($choice, [ref]$idx) -and $idx -ge 1 -and $idx -le $authorized.Count) {
                return $authorized[$idx - 1]
            }
            Write-Host "Invalid selection. Enter a number between 1 and $($authorized.Count)." -ForegroundColor Red
        }
    }

    if ($unauthorized.Count -gt 0) {
        throw "Phone detected ($($unauthorized[0].Serial)) as 'unauthorized'. Unlock your phone and tap ALLOW on 'Allow USB debugging?'."
    }

    if ($offline.Count -gt 0) {
        throw "Phone detected ($($offline[0].Serial)) as 'offline'. Reconnect USB cable or toggle USB debugging OFF/ON."
    }

    throw "No Android device detected. Check USB cable, Developer options, and USB debugging."
}

function Map-AbiToLibDir {
    [CmdletBinding()]
    param(
        [AllowEmptyString()]
        [string]$Abi
    )

    if (-not $Abi) { return "arm64" }
    $normalized = $Abi.Trim().ToLowerInvariant()
    switch ($normalized) {
        "arm64-v8a"   { return "arm64" }
        "armeabi-v7a" { return "arm" }
        "armeabi"     { return "arm" }
        "x86_64"      { return "x86_64" }
        "x86"         { return "x86" }
        default       { return "arm64" }
    }
}

function Resolve-ShizukuBinaryPath {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$PmPathOutput,

        [AllowEmptyString()]
        [string]$CpuAbi = "arm64-v8a"
    )

    if ([string]::IsNullOrWhiteSpace($PmPathOutput)) {
        return $null
    }

    $lines = @(
        $PmPathOutput -split "`r?`n" |
            ForEach-Object { $_.Trim() } |
            Where-Object { $_ -match '^package:' }
    )

    if ($lines.Count -eq 0) {
        return $null
    }

    # Prefer base.apk when split APKs are present
    $baseLine = $lines | Where-Object { $_ -match '/base\.apk$' } | Select-Object -First 1
    if (-not $baseLine) {
        $baseLine = $lines | Select-Object -First 1
    }

    $apkPath = ($baseLine -replace '^package:', '').Trim()
    if (-not $apkPath) {
        return $null
    }

    $libArch = Map-AbiToLibDir -Abi $CpuAbi
    $apkDir = $apkPath -replace '/[^/]+$', ''
    return "$apkDir/lib/$libArch/libshizuku.so"
}

function Test-ShizukuRunning {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$AdbExe,

        [Parameter(Mandatory)]
        [string]$Serial
    )

    $pidRes = Invoke-AdbRaw -AdbExe $AdbExe -Serial $Serial -Arguments @("shell", "pidof shizuku_server 2>/dev/null || ps -A | grep -E 'shizuku_server|moe\.shizuku\.privileged\.api:shizuku'")
    if ($pidRes.ExitCode -eq 0 -and -not [string]::IsNullOrWhiteSpace($pidRes.Text)) {
        return $true
    }
    return $false
}

function Mask-SensitiveValue {
    [CmdletBinding()]
    param(
        [AllowEmptyString()]
        [string]$Value
    )

    if ([string]::IsNullOrWhiteSpace($Value)) {
        return $Value
    }
    if ($Value.Length -le 4) {
        return "****"
    }
    return ($Value.Substring(0, 2) + ("*" * ($Value.Length - 4)) + $Value.Substring($Value.Length - 2))
}
