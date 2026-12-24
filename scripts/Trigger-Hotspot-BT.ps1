param(
    [string]$DeviceName,
    [switch]$OnlyWhenOffline,
    [switch]$Watch,
    [int]$PollSeconds = 15,
    [int]$CooldownSeconds = 60,
    [switch]$NoPause
)

$ErrorActionPreference = "Stop"

Add-Type -AssemblyName System.Runtime.WindowsRuntime
[Windows.Devices.Enumeration.DeviceInformation, Windows.Devices.Enumeration, ContentType = WindowsRuntime] | Out-Null
[Windows.Devices.Bluetooth.BluetoothDevice, Windows.Devices.Bluetooth, ContentType = WindowsRuntime] | Out-Null
[Windows.Devices.Bluetooth.BluetoothCacheMode, Windows.Devices.Bluetooth, ContentType = WindowsRuntime] | Out-Null
[Windows.Devices.Bluetooth.BluetoothConnectionStatus, Windows.Devices.Bluetooth, ContentType = WindowsRuntime] | Out-Null
[Windows.Networking.Sockets.StreamSocket, Windows.Networking.Sockets, ContentType = WindowsRuntime] | Out-Null

$script:AsTaskGeneric = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
    $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1'
})[0]

$script:AsTaskAction = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
    $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncAction'
})[0]

function Await-WinRtOperation {
    param([Parameter(Mandatory)]$Operation, [Parameter(Mandatory)][Type]$ResultType)
    $method = $script:AsTaskGeneric.MakeGenericMethod($ResultType)
    $task = $method.Invoke($null, @($Operation))
    $task.Wait()
    return $task.Result
}

function Await-WinRtAction {
    param([Parameter(Mandatory)]$Action)
    $task = $script:AsTaskAction.Invoke($null, @($Action))
    $task.Wait()
}

function Test-WindowsOnline {
    $profiles = @(Get-NetConnectionProfile -ErrorAction SilentlyContinue)
    foreach ($p in $profiles) {
        if ($p.IPv4Connectivity -eq 'Internet' -or $p.IPv6Connectivity -eq 'Internet') {
            return $true
        }
    }
    return $false
}

function Get-PairedBluetoothDevices {
    $selector = [Windows.Devices.Bluetooth.BluetoothDevice]::GetDeviceSelectorFromPairingState($true)
    $collection = Await-WinRtOperation -Operation ([Windows.Devices.Enumeration.DeviceInformation]::FindAllAsync($selector)) -ResultType ([Windows.Devices.Enumeration.DeviceInformationCollection])
    return @($collection)
}

function Select-TargetPhone {
    param([string]$NameFilter)

    $paired = @(Get-PairedBluetoothDevices)
    if ($paired.Count -eq 0) {
        throw "No paired Classic Bluetooth devices found. Pair your Android phone in Windows Settings -> Bluetooth first."
    }

    if ($NameFilter) {
        $nameMatches = @($paired | Where-Object { $_.Name -like "*$NameFilter*" })
        if ($nameMatches.Count -eq 1) { return $nameMatches[0] }
        if ($nameMatches.Count -gt 1) { $paired = $nameMatches }
        else { throw "No paired Bluetooth device matched '$NameFilter'. Paired devices: $(($paired.Name) -join ', ')" }
    }

    if ($paired.Count -eq 1) {
        return $paired[0]
    }

    if ($NoPause) {
        throw "Multiple paired Bluetooth devices found ($($paired.Name -join ', ')). Pass -DeviceName '<name>'."
    }

    Write-Host ""
    Write-Host "Select your paired Android phone:" -ForegroundColor Yellow
    for ($i = 0; $i -lt $paired.Count; $i++) {
        Write-Host "  [$($i + 1)] $($paired[$i].Name)"
    }
    while ($true) {
        $choice = Read-Host "Enter number (1-$($paired.Count))"
        $idx = 0
        if ([int]::TryParse($choice, [ref]$idx) -and $idx -ge 1 -and $idx -le $paired.Count) {
            return $paired[$idx - 1]
        }
        Write-Host "Invalid selection." -ForegroundColor Red
    }
}

function Invoke-BluetoothWakeNudge {
    param([Parameter(Mandatory)]$DeviceInfo)

    $btDev = Await-WinRtOperation -Operation ([Windows.Devices.Bluetooth.BluetoothDevice]::FromIdAsync($DeviceInfo.Id)) -ResultType ([Windows.Devices.Bluetooth.BluetoothDevice])
    if (-not $btDev) {
        throw "Could not open BluetoothDevice handle for '$($DeviceInfo.Name)'."
    }

    try {
        Write-Host "[$(Get-Date -Format 'HH:mm:ss')] Querying RFCOMM services on '$($btDev.Name)' to trigger BT handshake..." -ForegroundColor Cyan
        $svcResult = Await-WinRtOperation -Operation ($btDev.GetRfcommServicesAsync([Windows.Devices.Bluetooth.BluetoothCacheMode]::Uncached)) -ResultType ([Windows.Devices.Bluetooth.Rfcomm.RfcommDeviceServicesResult])

        $nudged = $false
        if ($svcResult -and $svcResult.Services -and $svcResult.Services.Count -gt 0) {
            foreach ($svc in $svcResult.Services) {
                $socket = New-Object Windows.Networking.Sockets.StreamSocket
                try {
                    Await-WinRtAction -Action ($socket.ConnectAsync($svc.ConnectionHostName, $svc.ConnectionServiceName))
                    $nudged = $true
                    Write-Host "[OK] Bluetooth handshake established via $($svc.ConnectionServiceName)." -ForegroundColor Green
                    Start-Sleep -Milliseconds 700
                    break
                }
                catch {
                    # Some RFCOMM profiles reject raw sockets while still initiating the ACL BT link
                    if ($btDev.ConnectionStatus -eq [Windows.Devices.Bluetooth.BluetoothConnectionStatus]::Connected) {
                        $nudged = $true
                        Write-Host "[OK] Phone Bluetooth ACL connected." -ForegroundColor Green
                        break
                    }
                }
                finally {
                    $socket.Dispose()
                }
            }
        }

        if (-not $nudged) {
            if ($btDev.ConnectionStatus -eq [Windows.Devices.Bluetooth.BluetoothConnectionStatus]::Connected) {
                Write-Host "[OK] Phone is Bluetooth-connected." -ForegroundColor Green
            }
            else {
                Write-Host "[WARN] Handshake attempted, but phone did not report Connected (is phone Bluetooth ON and in range?)." -ForegroundColor Yellow
            }
        }
    }
    finally {
        $btDev.Dispose()
    }
}

try {
    Write-Host ""
    Write-Host "=== Windows Bluetooth Hotspot Trigger (Phone Link Alternative) ===" -ForegroundColor Cyan

    $target = Select-TargetPhone -NameFilter $DeviceName
    Write-Host "Target phone: $($target.Name)" -ForegroundColor Gray

    if ($Watch) {
        Write-Host "Watching network state every $PollSeconds s (Ctrl+C to stop)..." -ForegroundColor Gray
        $lastNudge = [DateTime]::MinValue
        while ($true) {
            $online = Test-WindowsOnline
            $elapsed = ([DateTime]::UtcNow - $lastNudge).TotalSeconds
            if (-not $online -and $elapsed -ge $CooldownSeconds) {
                Write-Host "[$(Get-Date -Format 'HH:mm:ss')] Windows is offline -> nudging '$($target.Name)'..." -ForegroundColor Yellow
                Invoke-BluetoothWakeNudge -DeviceInfo $target
                $lastNudge = [DateTime]::UtcNow
            }
            Start-Sleep -Seconds $PollSeconds
        }
    }
    else {
        if ($OnlyWhenOffline -and (Test-WindowsOnline)) {
            Write-Host "[SKIP] Windows already has Internet connectivity (-OnlyWhenOffline)." -ForegroundColor Green
        }
        else {
            Invoke-BluetoothWakeNudge -DeviceInfo $target
        }
    }

    if (-not $NoPause -and -not $Watch) {
        Write-Host ""
        Read-Host "Press Enter to exit" | Out-Null
    }
    exit 0
}
catch {
    Write-Host ""
    Write-Host "[ERROR] $($_.Exception.Message)" -ForegroundColor Red
    if (-not $NoPause) {
        Write-Host ""
        Read-Host "Press Enter to exit" | Out-Null
    }
    exit 1
}
