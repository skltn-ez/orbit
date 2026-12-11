# Points git at the repo's .githooks directory so the commit-msg
# attribution guard runs on every commit.
#
# Sets core.hooksPath in REPO-LOCAL config only - never --global,
# never user.*. Run once per clone.
# Pure ASCII (PowerShell 5.1).
#
# Usage:
#   powershell -NoProfile -ExecutionPolicy Bypass -File scripts/install-hooks.ps1

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
Set-Location $repoRoot

git config core.hooksPath .githooks
if ($LASTEXITCODE -ne 0) {
  Write-Host "FAIL: git config core.hooksPath .githooks (exit $LASTEXITCODE)" -ForegroundColor Red
  exit 1
}

$current = git config --local core.hooksPath
Write-Host "OK: core.hooksPath set to '$current' (repo-local config only)"
exit 0
