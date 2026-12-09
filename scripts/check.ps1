# Orbit verification script - PowerShell 5.1 compatible.
# Runs: secrets scan -> flutter analyze -> flutter test -> flutter build apk --release --split-per-abi
# Stops on first failure. Optional -Install adb-installs the arm64-v8a APK
# on the first attached device (install -r only; never wipes app data).
#
# Usage:
#   powershell -NoProfile -ExecutionPolicy Bypass -File scripts/check.ps1
#   powershell -NoProfile -ExecutionPolicy Bypass -File scripts/check.ps1 -Install
#   powershell -NoProfile -ExecutionPolicy Bypass -File scripts/check.ps1 -SelfTest

param(
  [switch]$Install,
  [switch]$SelfTest
)

$ErrorActionPreference = 'Continue'
$repoRoot = Split-Path -Parent $PSScriptRoot
Set-Location $repoRoot

$script:failed = $false
$script:steps = @()

# adb prints "<serial>`t<state>" per line. mDNS serials contain SPACES
# (e.g. "adb-XXXX (2)._adb-tls-connect._tcp"), so splitting on whitespace
# is wrong - the tab is the only safe separator. Returns the first serial
# whose state is exactly "device", or $null.
function Get-FirstAdbSerial {
  param([string]$DevicesOutput)
  foreach ($line in ($DevicesOutput -split "`r?`n")) {
    $parts = $line -split "`t"
    if ($parts.Count -ge 2 -and
        $parts[0].Trim().Length -gt 0 -and
        $parts[1].Trim() -eq 'device') {
      return $parts[0].Trim()
    }
  }
  return $null
}

if ($SelfTest) {
  $cases = @(
    @{ Name = 'mDNS serial with spaces';
       Input = "List of devices attached`r`n" +
               "adb-RZ8W40GBDSA-9WxFDU (2)._adb-tls-connect._tcp`tdevice`r`n" +
               "`r`n";
       Expected = 'adb-RZ8W40GBDSA-9WxFDU (2)._adb-tls-connect._tcp' },
    @{ Name = 'skips unauthorized/offline, picks first device';
       Input = "List of devices attached`r`n" +
               "emulator-5554`tunauthorized`r`n" +
               "emulator-5556`toffline`r`n" +
               "pixel-7`tdevice`r`n" +
               "emulator-5558`tdevice`r`n";
       Expected = 'pixel-7' },
    @{ Name = 'usb serial';
       Input = "List of devices attached`r`nRZ8W40GBDSA`tdevice`r`n";
       Expected = 'RZ8W40GBDSA' },
    @{ Name = 'no devices';
       Input = "List of devices attached`r`n`r`n";
       Expected = $null },
    @{ Name = 'header only, no tab';
       Input = "List of devices attached`n";
       Expected = $null }
  )
  $allOk = $true
  foreach ($case in $cases) {
    $got = Get-FirstAdbSerial $case.Input
    $pass = ($got -eq $case.Expected)
    if (-not $pass) { $allOk = $false }
    Write-Host ("{0}  {1}  (got: {2})" -f ($(if ($pass) { 'PASS' } else { 'FAIL' })), $case.Name, $(if ($null -eq $got) { '<null>' } else { $got }))
  }
  if ($allOk) { Write-Host "SELFTEST: PASS"; exit 0 }
  Write-Host "SELFTEST: FAIL"; exit 1
}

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

# 0b. main manifest must declare INTERNET - release builds do not inherit
#     the debug/profile permission, so without it every Coach request
#     fails with a socket permission error.
$ok = Invoke-Step 'main manifest INTERNET permission' {
  $manifest = Join-Path $repoRoot 'android\app\src\main\AndroidManifest.xml'
  if (Select-String -Path $manifest -Pattern 'android\.permission\.INTERNET' -Quiet) {
    $global:LASTEXITCODE = 0
  } else {
    Write-Host "  missing <uses-permission android:name=""android.permission.INTERNET"">" -ForegroundColor Red
    $global:LASTEXITCODE = 1
  }
}
if (-not $ok) { exit 1 }

# 1. app version must match pubspec - kAppVersion (lib/core/app_version.dart)
#    is the version the update check compares against; a stale constant
#    makes the banner nag or stay silent. Pure ASCII on purpose.
$ok = Invoke-Step 'app version matches pubspec' {
  $pubspecVersion = $null
  $kAppVersion = $null
  foreach ($line in (Get-Content -Encoding UTF8 'pubspec.yaml')) {
    if ($line -match '^version:\s*(\d+\.\d+\.\d+)') {
      $pubspecVersion = $Matches[1]
    }
  }
  $versionFile = Join-Path $repoRoot 'lib\core\app_version.dart'
  foreach ($line in (Get-Content -Encoding UTF8 $versionFile)) {
    if ($line -match "kAppVersion\s*=\s*'(\d+\.\d+\.\d+)'") {
      $kAppVersion = $Matches[1]
    }
  }
  if ($null -eq $pubspecVersion -or $null -eq $kAppVersion) {
    Write-Host "  could not read pubspec version or kAppVersion" -ForegroundColor Red
    $global:LASTEXITCODE = 1
  } elseif ($pubspecVersion -ne $kAppVersion) {
    Write-Host "  pubspec version $pubspecVersion differs from kAppVersion $kAppVersion - bump lib/core/app_version.dart" -ForegroundColor Red
    $global:LASTEXITCODE = 1
  } else {
    Write-Host "  kAppVersion $kAppVersion matches pubspec"
    $global:LASTEXITCODE = 0
  }
}
if (-not $ok) { exit 1 }

# 2. flutter analyze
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
  $serial = Get-FirstAdbSerial $devicesOutput
  if (-not $serial) {
    Write-Host ""
    Write-Host "SKIP: no device listed by 'adb devices'" -ForegroundColor Yellow
    $script:steps += [pscustomobject]@{ Step = 'adb install -r'; Result = 'SKIP (no device)' }
  } else {
    $apk = Join-Path $repoRoot 'build\app\outputs\flutter-apk\app-arm64-v8a-release.apk'
    $ok = Invoke-Step "adb install -r ($serial)" {
      adb -s "$serial" install -r "$apk"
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
