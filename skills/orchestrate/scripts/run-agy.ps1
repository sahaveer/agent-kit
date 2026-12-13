<#
.SYNOPSIS
  Run one delegated task through agy (Antigravity CLI / Gemini) headlessly and keep a run folder.
.DESCRIPTION
  Model, mode and the agy executable default to the agent-kit config (workers.agy).
  Note: agy print mode cannot use MCP tools; put any needed context in the brief.
.EXAMPLE
  .\run-agy.ps1 -Dir C:\proj -Slug review-auth -BriefFile C:\tmp\brief.md -Mode plan
#>
param(
    [Parameter(Mandatory = $true)][string]$Dir,
    [string]$Brief,
    [string]$BriefFile,
    [string]$Model,
    # accept-edits = may edit files; plan = read-only style analysis/review
    [ValidateSet('', 'accept-edits', 'plan')][string]$Mode = '',
    [string]$Slug = 'task',
    [int]$TimeoutMinutes = 0
)

$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false)
Import-Module (Join-Path $PSScriptRoot '..\..\..\lib\AgentKit.psm1') -Force

$cfg = Get-AgentKitConfig
$w = $cfg.workers.agy
if (-not $w.enabled) { Write-Warning 'agy is disabled in agent-kit config (workers.agy.enabled).' }
$cli = Resolve-AgentKitCli agy $cfg
if (-not $cli) { throw "agy CLI not found. Install it or set workers.agy.cli in $(Get-AgentKitConfigPath)." }
if (-not $Model) { $Model = $w.defaultModel }
if (-not $Mode) { $Mode = $w.defaultMode }

if ($w.showQuotaBeforeRun) {
    "QUOTA (agy usage; treat below $($w.lowWeeklyQuotaPercent)% weekly as last resort):"
    & $cli usage
}

$run = New-AgentKitRun -Worker agy -Dir $Dir -Brief $Brief -BriefFile $BriefFile -Slug $Slug -Config $cfg `
    -Meta @{ model = $Model; mode = $Mode }

$agyArgs = @('-p', $run.Prompt, '--model', $Model, '--mode', $Mode, '--add-dir', $run.RunDir, '--output-format', 'text')
if ($TimeoutMinutes -gt 0) { $agyArgs += @('--print-timeout', "$($TimeoutMinutes)m") }

$sw = [Diagnostics.Stopwatch]::StartNew()
$ErrorActionPreference = 'Continue'
Push-Location -LiteralPath $run.Dir
try { & $cli @agyArgs 2> $run.StderrPath | Out-File -LiteralPath $run.ResultPath -Encoding utf8; $code = $LASTEXITCODE }
finally { Pop-Location }
$sw.Stop()

"RUN_DIR: $($run.RunDir)"
"EXIT: $code   MINUTES: $([Math]::Round($sw.Elapsed.TotalMinutes, 1))   MODEL: $Model   MODE: $Mode"
if ($code -ne 0) { 'STDERR (tail):'; Get-Content -LiteralPath $run.StderrPath -Tail 15 -ErrorAction SilentlyContinue }
'----- result.md -----'
Get-Content -LiteralPath $run.ResultPath -Raw
exit $code
