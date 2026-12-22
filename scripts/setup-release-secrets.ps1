# One-time setup: stores the Orbit signing key as GitHub secrets so the
# release workflow can sign builds. Run by the owner, on the PC that has the
# key. Prints no secret values. Pure ASCII (PowerShell 5.1).
#
# The secrets go into a GitHub environment named "release" that only the
# main branch can use, so no other branch or pull request can read them.
# Needs the gh CLI, signed in as the repo owner. Safe to run again.
#
# Usage:
#   powershell -NoProfile -ExecutionPolicy Bypass -File scripts/setup-release-secrets.ps1

param(
  [string]$KeyProperties = (Join-Path (Split-Path -Parent $PSScriptRoot) 'android/key.properties'),
  [string]$Repo = 'skltn-ez/orbit'
)

$ErrorActionPreference = 'Continue'
$OutputEncoding = New-Object System.Text.ASCIIEncoding

function Stop-Setup {
  param([string]$Message)
  Write-Host "FAIL: $Message" -ForegroundColor Red
  exit 1
}

function Set-ReleaseSecret {
  param([string]$Name, [string]$Value)
  if ($Value -match '[^\x20-\x7E]') { Stop-Setup "$Name has non-ASCII characters; tell Claude, do not paste it" }
  # Through stdin, so the value never shows up in a process list.
  $Value | gh secret set $Name --repo $Repo --env release | Out-Null
  if ($LASTEXITCODE -ne 0) { Stop-Setup "gh could not store $Name" }
  Write-Host "OK: $Name stored" -ForegroundColor Green
}

if (-not (Get-Command gh -ErrorAction SilentlyContinue)) { Stop-Setup 'gh CLI not found' }
gh auth status | Out-Null
if ($LASTEXITCODE -ne 0) { Stop-Setup 'gh is not signed in, run: gh auth login' }
if (-not (Test-Path -LiteralPath $KeyProperties)) { Stop-Setup "$KeyProperties not found" }

$props = @{}
foreach ($line in (Get-Content -LiteralPath $KeyProperties -Encoding UTF8)) {
  if ($line -match '^\s*(storeFile|storePassword|keyPassword|keyAlias)\s*[=:]\s*(.*)$') {
    $props[$Matches[1]] = $Matches[2]
  }
}
foreach ($name in 'storeFile', 'storePassword', 'keyPassword', 'keyAlias') {
  if (-not $props[$name]) { Stop-Setup "$name is missing in key.properties" }
}
$keystore = $props['storeFile'].Trim() -replace '\\\\', '\' -replace '\\:', ':'
if (-not [IO.Path]::IsPathRooted($keystore)) {
  $keystore = Join-Path (Join-Path (Split-Path -Parent $KeyProperties) 'app') $keystore
}
if (-not (Test-Path -LiteralPath $keystore)) { Stop-Setup "keystore not found at $keystore" }

# The environment has to be limited to main before any secret goes in.
gh api -X PUT "repos/$Repo/environments/release" -F 'deployment_branch_policy[protected_branches]=false' -F 'deployment_branch_policy[custom_branch_policies]=true' | Out-Null
if ($LASTEXITCODE -ne 0) { Stop-Setup 'could not create the release environment' }
$policyPath = "repos/$Repo/environments/release/deployment-branch-policies"
$branches = @(gh api $policyPath --jq '.branch_policies[].name')
if ($LASTEXITCODE -ne 0) { Stop-Setup 'could not read the branch rule' }
if ($branches -notcontains 'main') {
  gh api -X POST $policyPath -f name=main | Out-Null
  if ($LASTEXITCODE -ne 0) { Stop-Setup 'could not limit the environment to main' }
}
$extra = @($branches | Where-Object { $_ -and $_ -ne 'main' })
if ($extra.Count -gt 0) { Stop-Setup "the release environment also allows: $($extra -join ', '); remove that first" }
Write-Host 'OK: release environment, main only' -ForegroundColor Green

$bytes = [IO.File]::ReadAllBytes((Resolve-Path -LiteralPath $keystore).ProviderPath)
Set-ReleaseSecret 'ORBIT_KEYSTORE_BASE64' ([Convert]::ToBase64String($bytes))
Set-ReleaseSecret 'ORBIT_STORE_PASSWORD' $props['storePassword']
Set-ReleaseSecret 'ORBIT_KEY_PASSWORD' $props['keyPassword']
Set-ReleaseSecret 'ORBIT_KEY_ALIAS' $props['keyAlias']

Write-Host ''
Write-Host 'DONE. Releases can now be signed on GitHub. Keep your own backup of the key.' -ForegroundColor Green
exit 0
