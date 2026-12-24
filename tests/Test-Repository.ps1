Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$script:Passed = 0
$script:Failed = 0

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

# 1. Validate MacroDroid macro JSON files
$macroFiles = @(Get-ChildItem -Path (Join-Path $repoRoot "macrodroid") -Filter *.macro -ErrorAction SilentlyContinue)
Assert-True ($macroFiles.Count -gt 0) "Found at least one .macro file"

foreach ($mf in $macroFiles) {
    $validJson = $true
    $parsed = $null
    try {
        $parsed = Get-Content -LiteralPath $mf.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
    }
    catch {
        $validJson = $false
        Write-Host "  JSON error in $($mf.Name): $($_.Exception.Message)" -ForegroundColor Red
    }
    Assert-True $validJson "$($mf.Name) is valid JSON"
    if ($parsed) {
        Assert-True ($null -ne $parsed.PSObject.Properties["macro"]) "$($mf.Name) has top-level 'macro' property"
        if ($parsed.macro) {
            Assert-True (-not [string]::IsNullOrWhiteSpace($parsed.macro.m_name)) "$($mf.Name) has macro name"
            Assert-True (@($parsed.macro.m_triggerList).Count -ge 1) "$($mf.Name) defines at least one trigger"
            Assert-True (@($parsed.macro.m_actionList).Count -ge 1) "$($mf.Name) defines at least one action"
        }
    }
}

# 2. Parse all PowerShell scripts with the AST parser (catches syntax errors)
$psFiles = @(Get-ChildItem -Path $repoRoot -Recurse -Filter *.ps1)
Assert-True ($psFiles.Count -ge 4) "Found PowerShell scripts to validate"

$psErrorCount = 0
foreach ($psFile in $psFiles) {
    $tokens = $null
    $errors = $null
    [void][System.Management.Automation.Language.Parser]::ParseFile($psFile.FullName, [ref]$tokens, [ref]$errors)
    if ($errors.Count -gt 0) {
        $psErrorCount++
        Write-Host "  Parse error in $($psFile.Name):" -ForegroundColor Red
        foreach ($err in $errors) {
            Write-Host "    line $($err.Extent.StartLineNumber): $($err.Message)" -ForegroundColor Red
        }
    }
}
Assert-True ($psErrorCount -eq 0) "All .ps1 files parse without syntax errors"

# 3. Validate batch files exist and start with @echo off
$batFiles = @(Get-ChildItem -Path $repoRoot -Recurse -Filter *.bat)
Assert-True ($batFiles.Count -ge 3) "Found batch launchers"

$batIssues = 0
foreach ($bat in $batFiles) {
    $firstLine = (Get-Content -LiteralPath $bat.FullName -TotalCount 1)
    if ($firstLine -notmatch '^@echo off') {
        $batIssues++
        Write-Host "  $($bat.Name) does not start with @echo off" -ForegroundColor Red
    }
    $content = Get-Content -LiteralPath $bat.FullName -Raw
    if ($content -notmatch 'Restart-Shizuku\.ps1|Setup-MacroDroid-Perms\.ps1|Diagnose\.ps1|Trigger-Hotspot-BT\.ps1') {
        $batIssues++
        Write-Host "  $($bat.Name) does not delegate to a .ps1 script" -ForegroundColor Red
    }
}
Assert-True ($batIssues -eq 0) "All .bat launchers are well-formed"

# 4. Validate relative links/image paths in Markdown docs
$mdFiles = @(Get-ChildItem -Path $repoRoot -Recurse -Filter *.md | Where-Object { $_.FullName -notmatch '\\node_modules\\|\\.git\\' })
$brokenLinks = 0
$checkedLinks = 0

foreach ($md in $mdFiles) {
    $mdDir = $md.DirectoryName
    $content = Get-Content -LiteralPath $md.FullName -Raw -Encoding UTF8

    # Markdown links: [label](path)
    $linkMatches = [regex]::Matches($content, '\[[^\]]*\]\(([^)]+)\)')
    foreach ($m in $linkMatches) {
        $rawTarget = $m.Groups[1].Value.Trim()
        if ($rawTarget -match '^(https?:|mailto:|#)') { continue }
        $target = $rawTarget
        if ($target -match '#') { $target = $target.Split('#')[0] }
        if ([string]::IsNullOrWhiteSpace($target)) { continue }
        $target = [Uri]::UnescapeDataString($target)
        $fullPath = [System.IO.Path]::GetFullPath((Join-Path $mdDir $target))
        $checkedLinks++
        if (-not (Test-Path -LiteralPath $fullPath)) {
            $brokenLinks++
            Write-Host "  Broken link in $($md.Name): $rawTarget -> $fullPath" -ForegroundColor Red
        }
    }

    # HTML img src: <img src="path">
    $imgMatches = [regex]::Matches($content, '<img[^>]+src="([^"]+)"')
    foreach ($m in $imgMatches) {
        $rawTarget = $m.Groups[1].Value.Trim()
        if ($rawTarget -match '^https?:') { continue }
        $fullPath = [System.IO.Path]::GetFullPath((Join-Path $mdDir $rawTarget))
        $checkedLinks++
        if (-not (Test-Path -LiteralPath $fullPath)) {
            $brokenLinks++
            Write-Host "  Broken image in $($md.Name): $rawTarget -> $fullPath" -ForegroundColor Red
        }
    }
}
Assert-True ($checkedLinks -gt 0) "Checked relative Markdown links ($checkedLinks found)"
Assert-True ($brokenLinks -eq 0) "All relative Markdown links/images resolve"

# 5. Ensure no secrets/APKs/private screenshots are committed
$forbidden = @(Get-ChildItem -Path $repoRoot -Recurse -Include *.apk, *.aab, *_private*, *.raw.png, *.raw.jpg -ErrorAction SilentlyContinue | Where-Object { $_.FullName -notmatch '\\\.git\\' })
Assert-True ($forbidden.Count -eq 0) "No forbidden binaries/private artifacts in repo"

Write-Host ""
Write-Host "Passed: $script:Passed  Failed: $script:Failed"
if ($script:Failed -gt 0) {
    exit 1
}
exit 0
