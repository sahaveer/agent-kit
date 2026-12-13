<#
.SYNOPSIS
  Run one delegated task through Claude Code CLI headlessly and keep a run folder.
  Use when Claude Code is NOT the orchestrator (Claude Code itself should use its Agent tool).
.DESCRIPTION
  Model, effort, mode and the claude executable default to the agent-kit config (workers.claude).
.EXAMPLE
  .\run-claude.ps1 -Dir C:\proj -Model sonnet -Effort medium -Slug add-login -BriefFile C:\tmp\brief.md
#>
param(
    [Parameter(Mandatory = $true)][string]$Dir,
    [string]$Brief,
    [string]$BriefFile,
    [string]$Model,
    [ValidateSet('', 'low', 'medium', 'high', 'xhigh', 'max')][string]$Effort = '',
    # acceptEdits = may edit files; plan = read-only analysis/review
    [ValidateSet('', 'acceptEdits', 'plan')][string]$Mode = '',
    [string]$Slug = 'task'
)

$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false)
Import-Module (Join-Path $PSScriptRoot '..\..\..\lib\AgentKit.psm1') -Force

$cfg = Get-AgentKitConfig
$w = $cfg.workers.claude
if (-not $w.enabled) { Write-Warning 'claude is disabled in agent-kit config (workers.claude.enabled).' }
$cli = Resolve-AgentKitCli claude $cfg
if (-not $cli) { throw "claude CLI not found. Install it or set workers.claude.cli in $(Get-AgentKitConfigPath)." }
if (-not $Model) { $Model = $w.defaultModel }
if (-not $Effort) { $Effort = $w.defaultEffort }
if (-not $Mode) { $Mode = $w.defaultMode }

$run = New-AgentKitRun -Worker claude -Dir $Dir -Brief $Brief -BriefFile $BriefFile -Slug $Slug -Config $cfg `
    -Meta @{ model = $Model; effort = $Effort; mode = $Mode }

$claudeArgs = @('-p', $run.Prompt, '--model', $Model, '--effort', $Effort, '--permission-mode', $Mode,
    '--add-dir', $run.RunDir, '--output-format', 'text')

$sw = [Diagnostics.Stopwatch]::StartNew()
$ErrorActionPreference = 'Continue'
Push-Location -LiteralPath $run.Dir
try { & $cli @claudeArgs 2> $run.StderrPath | Out-File -LiteralPath $run.ResultPath -Encoding utf8; $code = $LASTEXITCODE }
finally { Pop-Location }
$sw.Stop()

"RUN_DIR: $($run.RunDir)"
"EXIT: $code   MINUTES: $([Math]::Round($sw.Elapsed.TotalMinutes, 1))   MODEL: $Model/$Effort   MODE: $Mode"
if ($code -ne 0) { 'STDERR (tail):'; Get-Content -LiteralPath $run.StderrPath -Tail 15 -ErrorAction SilentlyContinue }
'----- result.md -----'
Get-Content -LiteralPath $run.ResultPath -Raw
exit $code
