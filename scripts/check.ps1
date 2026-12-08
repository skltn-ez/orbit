# Orbit verification script - PowerShell 5.1 compatible.
# Runs: secrets scan -> flutter analyze -> flutter test -> flutter build apk --release --split-per-abi
# Stops on first failure. Optional -Install adb-installs the arm64-v8a APK
# on the first attached device (install -r only; never wipes app data).
#
# Usage:
#   powershell -NoProfile -ExecutionPolicy Bypass -File scripts/check.ps1
#   powershell -NoProfile -ExecutionPolicy Bypass -File scripts/check.ps1 -Install

param(
  [switch]$Install
)

$ErrorActionPreference = 'Continue'
$repoRoot = Split-Path -Parent $PSScriptRoot
Set-Location $repoRoot

$script:failed = $false
$script:steps = @()

function Invoke-Step {
  param([string]$Name, [scriptblock]$Action)
  Write-Host ""
  Write-Host "=== $Name ===" -ForegroundColor Cyan
  & $Action
  if ($LASTEXITCODE -ne 0) {
    Write-Host "FAIL: $Name (exit $LASTEXITCODE)" -ForegroundColor Red
    $script:failed = $true
    $script:steps += [pscustomobject]@{ Step = $Name; Result = 'FAIL' }
    return $false
  }
  Write-Host "PASS: $Name" -ForegroundColor Green
  $script:steps += [pscustomobject]@{ Step = $Name; Result = 'PASS' }
  return $true
}

# 0. secrets scan - a real-looking OpenRouter key must never be tracked.
#    The pattern needs 16+ key chars after "sk-or-" so the masked-display
#    literals in the source ("sk-or-...") do not match.
$ok = Invoke-Step 'secrets scan (sk-or- keys)' {
  $hits = @(git grep -n -E 'sk-or-[A-Za-z0-9_-]{16,}' 2>$null)
  if ($hits.Count -gt 0) {
    $hits | ForEach-Object { Write-Host "  $_" -ForegroundColor Red }
    $global:LASTEXITCODE = 1
  } else {
    $global:LASTEXITCODE = 0
  }
}
if (-not $ok) { exit 1 }

# 1. flutter analyze
$ok = Invoke-Step 'flutter analyze' { flutter analyze }
if (-not $ok) { exit 1 }

# 2. flutter test
$ok = Invoke-Step 'flutter test' { flutter test }
if (-not $ok) { exit 1 }

# 3. release APK build
$ok = Invoke-Step 'flutter build apk --release --split-per-abi' {
  flutter build apk --release --split-per-abi
}
if (-not $ok) { exit 1 }

# 4. optional device install
if ($Install) {
  $devicesOutput = adb devices 2>&1 | Out-String
  $serial = $null
  foreach ($line in ($devicesOutput -split "`r?`n")) {
    $trimmed = $line.Trim()
    if ($trimmed -match '^(\S+)\s+device$') {
      $serial = $Matches[1]
      break
    }
  }
  if (-not $serial) {
    Write-Host ""
    Write-Host "SKIP: no device listed by 'adb devices'" -ForegroundColor Yellow
    $script:steps += [pscustomobject]@{ Step = 'adb install -r'; Result = 'SKIP (no device)' }
  } else {
    $apk = Join-Path $repoRoot 'build\app\outputs\flutter-apk\app-arm64-v8a-release.apk'
    $ok = Invoke-Step "adb install -r ($serial)" {
      adb -s $serial install -r $apk
    }
    if (-not $ok) {
      Write-Host "Install failed - logged, continuing to summary." -ForegroundColor Yellow
      $script:failed = $false
      $script:steps[-1].Result = 'FAIL (non-fatal)'
    }
  }
}

# Summary
Write-Host ""
Write-Host "================ CHECK SUMMARY ================" -ForegroundColor Cyan
foreach ($s in $script:steps) {
  $color = if ($s.Result -like 'PASS*') { 'Green' } elseif ($s.Result -like 'SKIP*') { 'Yellow' } else { 'Red' }
  Write-Host ("{0,-45} {1}" -f $s.Step, $s.Result) -ForegroundColor $color
}
if ($script:failed) {
  Write-Host "OVERALL: FAIL" -ForegroundColor Red
  exit 1
}
Write-Host "OVERALL: PASS" -ForegroundColor Green
exit 0
