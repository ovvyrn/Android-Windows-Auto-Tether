Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

. (Join-Path $PSScriptRoot "..\scripts\lib\adb-common.ps1")

$script:Passed = 0
$script:Failed = 0

function Assert-Equal {
    param($Expected, $Actual, [string]$Name)
    if ($Expected -ceq $Actual) {
        $script:Passed++
    }
    else {
        $script:Failed++
        Write-Host "FAIL: $Name" -ForegroundColor Red
        Write-Host "  Expected: '$Expected'" -ForegroundColor Red
        Write-Host "  Actual  : '$Actual'" -ForegroundColor Red
    }
}

function Assert-True {
    param([bool]$Condition, [string]$Name)
    if ($Condition) {
        $script:Passed++
    }
    else {
        $script:Failed++
        Write-Host "FAIL: $Name" -ForegroundColor Red
    }
}

# Parse-AdbDevicesOutput: normal multi-device output with extra metadata
$raw = @"
* daemon not running; starting now at tcp:5037
* daemon started successfully
List of devices attached
R5CT12345AB             device product:a52x model:SM_A525F device:a52x transport_id:3
192.168.1.50:5555       device product:panther model:Pixel_7 device:panther transport_id:4
EMULATOR-5554           offline transport_id:5
"@
$devs = @(Parse-AdbDevicesOutput -RawOutput $raw)
Assert-Equal 3 $devs.Count "Parses 3 devices and ignores daemon banner"
Assert-Equal "R5CT12345AB" $devs[0].Serial "Serial parsed for first device"
Assert-Equal "device" $devs[0].State "State parsed for first device"
Assert-Equal "SM_A525F" $devs[0].Model "Model parsed for first device"
Assert-Equal "192.168.1.50:5555" $devs[1].Serial "TCP serial parsed"
Assert-Equal "Pixel_7" $devs[1].Model "Model parsed for TCP device"
Assert-Equal "offline" $devs[2].State "Offline state parsed"

# Parse-AdbDevicesOutput: unauthorized / CRLF / empty
$unauth = "List of devices attached`r`nABC123`tunauthorized`r`n"
$u = @(Parse-AdbDevicesOutput -RawOutput $unauth)
Assert-Equal 1 $u.Count "Parses unauthorized device"
Assert-Equal "unauthorized" $u[0].State "Unauthorized state parsed"

$empty = @(Parse-AdbDevicesOutput -RawOutput "")
Assert-Equal 0 $empty.Count "Empty output returns empty array"

# Map-AbiToLibDir
Assert-Equal "arm64" (Map-AbiToLibDir -Abi "arm64-v8a") "arm64-v8a maps to arm64 (was previously falling back incorrectly)"
Assert-Equal "arm" (Map-AbiToLibDir -Abi "armeabi-v7a") "armeabi-v7a maps to arm"
Assert-Equal "x86_64" (Map-AbiToLibDir -Abi "x86_64") "x86_64 maps to x86_64"
Assert-Equal "x86" (Map-AbiToLibDir -Abi "x86") "x86 maps to x86"
Assert-Equal "arm64" (Map-AbiToLibDir -Abi "") "Empty ABI defaults to arm64"
Assert-Equal "arm64" (Map-AbiToLibDir -Abi "ARM64-V8A") "ABI mapping is case-insensitive"

# Resolve-ShizukuBinaryPath: single base.apk
$single = "package:/data/app/~~randommoe/moe.shizuku.privileged.api-xyz/base.apk"
Assert-Equal "/data/app/~~randommoe/moe.shizuku.privileged.api-xyz/lib/arm64/libshizuku.so" (Resolve-ShizukuBinaryPath -PmPathOutput $single -CpuAbi "arm64-v8a") "Single base.apk path resolves with arm64"

# Resolve-ShizukuBinaryPath: split APKs (base.apk not last) + CRLF
$split = "package:/data/app/~~abc/moe.shizuku.privileged.api-abc/base.apk`r`npackage:/data/app/~~abc/moe.shizuku.privileged.api-abc/split_config.arm64_v8a.apk`r`npackage:/data/app/~~abc/moe.shizuku.privileged.api-abc/split_config.xxhdpi.apk`r`n"
Assert-Equal "/data/app/~~abc/moe.shizuku.privileged.api-abc/lib/arm64/libshizuku.so" (Resolve-ShizukuBinaryPath -PmPathOutput $split -CpuAbi "arm64-v8a") "Split APK output resolves base.apk directory correctly"

# Resolve-ShizukuBinaryPath: armeabi-v7a device
$split32 = "package:/data/app/com.example/base.apk"
Assert-Equal "/data/app/com.example/lib/arm/libshizuku.so" (Resolve-ShizukuBinaryPath -PmPathOutput $split32 -CpuAbi "armeabi-v7a") "32-bit ARM path resolves arm"

# Resolve-ShizukuBinaryPath: missing package output
Assert-Equal $null (Resolve-ShizukuBinaryPath -PmPathOutput "" -CpuAbi "arm64-v8a") "Empty pm path returns null"
Assert-Equal $null (Resolve-ShizukuBinaryPath -PmPathOutput "None" -CpuAbi "arm64-v8a") "Non-package output returns null"

# Mask-SensitiveValue
Assert-Equal "R5*****AB" (Mask-SensitiveValue -Value "R5CT123AB") "Mask keeps first 2 and last 2 chars"
Assert-Equal "****" (Mask-SensitiveValue -Value "ABCD") "Short value masks fully"
Assert-Equal "" (Mask-SensitiveValue -Value "") "Empty value stays empty"

Write-Host ""
Write-Host "Passed: $script:Passed  Failed: $script:Failed"
if ($script:Failed -gt 0) {
    exit 1
}
exit 0
