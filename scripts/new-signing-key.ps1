# Creates a NEW Orbit signing key and hands it to GitHub. Run by the owner,
# once, and only when the old key is lost for good: an app signed with a new
# key cannot update an installed Orbit, it needs one uninstall + restore
# (docs/RELEASING.md, "If the key is lost"). Prints no password.
# Pure ASCII (PowerShell 5.1).
#
# It searches every drive for the old key first and stops if it finds one.
#
# Usage:
#   powershell -NoProfile -ExecutionPolicy Bypass -File scripts/new-signing-key.ps1

param(
  [string]$KeyDir = (Join-Path $HOME 'keys'),
  [string]$BackupDir = (Join-Path ([Environment]::GetFolderPath('Desktop')) 'orbit-key-backup'),
  [string[]]$SearchRoots = @(Get-PSDrive -PSProvider FileSystem | Where-Object { $_.Free -gt 0 } | ForEach-Object { $_.Root }),
  [string]$Repo = 'skltn-ez/orbit'
)

$ErrorActionPreference = 'Continue'
$repoRoot = Split-Path -Parent $PSScriptRoot
$keystore = Join-Path $KeyDir 'orbit.jks'
$keyProperties = Join-Path $repoRoot 'android/key.properties'

function Stop-Setup {
  param([string]$Message)
  Write-Host "FAIL: $Message" -ForegroundColor Red
  exit 1
}

# Nothing is created until every tool it needs is there.
if (-not (Get-Command gh -ErrorAction SilentlyContinue)) { Stop-Setup 'gh CLI not found' }
gh auth status | Out-Null
if ($LASTEXITCODE -ne 0) { Stop-Setup 'gh is not signed in, run: gh auth login' }
$keytool = Get-Command keytool -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty Source
if (-not $keytool -and $env:ProgramFiles) {
  $keytool = Get-ChildItem -Path (Join-Path $env:ProgramFiles 'Microsoft\jdk-*\bin\keytool.exe') -ErrorAction SilentlyContinue |
    Select-Object -First 1 -ExpandProperty FullName
}
if (-not $keytool) { Stop-Setup 'keytool not found, install Java: winget install Microsoft.OpenJDK.17' }

foreach ($path in $keystore, $keyProperties, $BackupDir) {
  if (Test-Path -LiteralPath $path) { Stop-Setup "$path already exists, nothing was changed. Tell Claude." }
}

Write-Host "Looking for the old key on: $($SearchRoots -join ' ') (this can take a few minutes)"
$old = @(Get-ChildItem -Path $SearchRoots -Recurse -Force -File -Filter 'orbit.jks*' -ErrorAction SilentlyContinue)
if ($old.Count -gt 0) {
  $old | ForEach-Object { Write-Host "  $($_.FullName)" -ForegroundColor Yellow }
  Stop-Setup 'found an existing Orbit key, so a new one may not be needed. Nothing was changed. Tell Claude.'
}

# 32 random characters, letters and digits only, so no file format needs to
# escape them.
$alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789'
$rng = [Security.Cryptography.RandomNumberGenerator]::Create()
$password = ''
$one = New-Object byte[] 1
while ($password.Length -lt 32) {
  $rng.GetBytes($one)
  if ($one[0] -lt 4 * $alphabet.Length) { $password += $alphabet[$one[0] % $alphabet.Length] }
}

New-Item -ItemType Directory -Force -Path $KeyDir | Out-Null
$env:ORBIT_NEW_KEY_PASSWORD = $password
try {
  & $keytool -genkeypair -keystore $keystore -storetype PKCS12 -alias orbit '-storepass:env' ORBIT_NEW_KEY_PASSWORD -keyalg RSA -keysize 4096 -validity 18250 -dname 'CN=Sira, OU=Personal, O=Personal, C=NP'
  if ($LASTEXITCODE -ne 0) { Stop-Setup 'keytool could not create the key' }
  $listing = & $keytool -list -v -keystore $keystore -alias orbit '-storepass:env' ORBIT_NEW_KEY_PASSWORD | Out-String
} finally {
  Remove-Item Env:\ORBIT_NEW_KEY_PASSWORD
}
if ($listing -notmatch 'SHA256:\s*([0-9A-Fa-f:]{95})') { Stop-Setup 'could not read the new certificate' }
$fingerprint = ($Matches[1] -replace ':', '').ToLowerInvariant()

$ascii = New-Object System.Text.ASCIIEncoding
$lines = @("storeFile=$($keystore -replace '\\', '/')", "storePassword=$password", "keyPassword=$password", 'keyAlias=orbit')
[IO.File]::WriteAllLines($keyProperties, [string[]]$lines, $ascii)

New-Item -ItemType Directory -Path $BackupDir | Out-Null
Copy-Item -LiteralPath $keystore -Destination $BackupDir
$note = @('Orbit signing key. Losing it means Orbit has to be uninstalled to update.', 'File: orbit.jks  Alias: orbit', "Password: $password", "Certificate SHA-256: $fingerprint")
[IO.File]::WriteAllLines((Join-Path $BackupDir 'orbit-key-password.txt'), [string[]]$note, $ascii)
Write-Host 'OK: new key created' -ForegroundColor Green

& (Join-Path $PSScriptRoot 'setup-release-secrets.ps1') -KeyProperties $keyProperties -Repo $Repo
$secretsOk = ($LASTEXITCODE -eq 0)

Write-Host ''
if (-not $secretsOk) {
  Write-Host 'The key exists, but GitHub does not have it yet. Do not run this script again; tell Claude the FAIL line.' -ForegroundColor Red
}
Write-Host "1. Copy the folder $BackupDir somewhere off this PC NOW (Google Drive, USB stick)." -ForegroundColor Yellow
Write-Host '   Never send it in a chat or put it in the repo. Then delete it from the desktop.' -ForegroundColor Yellow
Write-Host '2. Send Claude this line. It is public, not a secret:' -ForegroundColor Yellow
Write-Host "   certificate $fingerprint"
if (-not $secretsOk) { exit 1 }
exit 0
