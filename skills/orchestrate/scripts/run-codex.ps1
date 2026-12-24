<#
.SYNOPSIS
  Run one delegated task through Codex CLI headlessly and keep a run folder.
.DESCRIPTION
  Model, effort, sandbox and the codex executable default to the agent-kit config (workers.codex).
.EXAMPLE
  .\run-codex.ps1 -Dir C:\proj -Effort medium -Slug add-login -BriefFile C:\tmp\brief.md
#>
param(
    [Parameter(Mandatory = $true)][string]$Dir,
    [string]$Brief,
    [string]$BriefFile,
    [string]$Model,
    [ValidateSet('', 'minimal', 'low', 'medium', 'high', 'xhigh', 'max', 'ultra')][string]$Effort = '',
    [ValidateSet('', 'read-only', 'workspace-write')][string]$Sandbox = '',
    [string]$Slug = 'task',
    [switch]$Worktree
)

$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false)
Import-Module (Join-Path $PSScriptRoot '..\..\..\lib\AgentKit.psm1') -Force

$cfg = Get-AgentKitConfig
$w = $cfg.workers.codex
if (-not $w.enabled) { Write-Warning 'codex is disabled in agent-kit config (workers.codex.enabled).' }
$cli = Resolve-AgentKitCli codex $cfg
if (-not $cli) { throw "codex CLI not found. Install it or set workers.codex.cli in $(Get-AgentKitConfigPath)." }
if (-not $Model) { $Model = $w.defaultModel }
if (-not $Effort) { $Effort = $w.defaultEffort }
if (-not $Sandbox) { $Sandbox = $w.defaultSandbox }

$run = New-AgentKitRun -Worker codex -Dir $Dir -Brief $Brief -BriefFile $BriefFile -Slug $Slug -Config $cfg `
    -Meta @{ model = $Model; effort = $Effort; sandbox = $Sandbox; worktree = [bool]$Worktree }
$eventsPath = Join-Path $run.RunDir 'events.jsonl'

$codexArgs = @('exec', '-m', $Model, '-c', "model_reasoning_effort=$Effort", '-s', $Sandbox, '-C', $run.Dir,
    '--skip-git-repo-check', '--json', '-o', $run.ResultPath)
# --ephemeral: no Codex session file, so memory tools that ingest Codex transcripts skip worker runs (events.jsonl keeps the record).
if ($w.ephemeral) { $codexArgs += '--ephemeral' }
if ($Worktree) { $codexArgs += '--worktree' }
$codexArgs += $run.Prompt

$sw = [Diagnostics.Stopwatch]::StartNew()
$ErrorActionPreference = 'Continue'
# Empty pipeline input closes stdin. Without it codex waits forever when the caller leaves stdin open (Git Bash, 2026-12-24).
@() | & $cli @codexArgs 2> $run.StderrPath | Out-File -LiteralPath $eventsPath -Encoding utf8
$code = $LASTEXITCODE
$sw.Stop()

$usage = Get-Content -LiteralPath $eventsPath -ErrorAction SilentlyContinue |
    Where-Object { $_ -match '"turn.completed"' } | Select-Object -Last 1
$errors = Get-Content -LiteralPath $eventsPath -ErrorAction SilentlyContinue |
    Where-Object { $_ -match '"type":"(error|turn.failed)"' }

"RUN_DIR: $($run.RunDir)"
"EXIT: $code   MINUTES: $([Math]::Round($sw.Elapsed.TotalMinutes, 1))   MODEL: $Model/$Effort"
if ($usage) { "USAGE: $usage" }
if ($errors) { 'ERRORS:'; $errors | Select-Object -Last 5 }
if ($code -ne 0) { 'STDERR (tail):'; Get-Content -LiteralPath $run.StderrPath -Tail 15 -ErrorAction SilentlyContinue }
'----- result.md -----'
if (Test-Path -LiteralPath $run.ResultPath) { Get-Content -LiteralPath $run.ResultPath -Raw } else { '(no result.md written)' }
exit $code
