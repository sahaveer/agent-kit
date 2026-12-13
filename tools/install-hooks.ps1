<#
.SYNOPSIS
  Optional: run tools\check-public.ps1 on staged files before every commit in this repo.
  Sets this clone's git config core.hooksPath to .githooks (local setting, not committed).
.EXAMPLE
  .\tools\install-hooks.ps1
  .\tools\install-hooks.ps1 -Remove
#>
param([switch]$Remove)
$repo = Split-Path -Parent $PSScriptRoot
if ($Remove) { git -C $repo config --unset core.hooksPath; 'pre-commit hook disabled'; exit 0 }
git -C $repo config core.hooksPath .githooks
if ($LASTEXITCODE -ne 0) { throw 'git config failed' }
'pre-commit hook enabled (core.hooksPath = .githooks). Bypass only with care: git commit --no-verify'
