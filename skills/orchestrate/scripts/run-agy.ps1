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

# agy print mode soft-denies ReadFile on the brief file even with allow rules (2026-12-14),
# so pass the brief inline. Very long briefs fall back to the file prompt (Windows command-line limit).
$briefText = [IO.File]::ReadAllText($run.BriefPath)
$prompt = $run.Prompt
if ($briefText.Length -le 24000) {
    $prompt = "Assigned agent-kit worker. Never delegate or update shared orchestration logs. Task brief (full text below; you do not need to open any brief file). Carry it out with $($run.Dir) as the working directory. Do not git commit or push. End with the final message the brief asks for.`n`n----- BRIEF -----`n$briefText`n----- END BRIEF -----"
} else {
    Write-Warning "Brief is $($briefText.Length) chars; passing it by file path (read via the per-run read_file(*) rule)."
}
# Windows PowerShell before 7.3 does not escape embedded quotes for native exes: do it here.
if ($PSVersionTable.PSVersion -lt [version]'7.3') {
    $prompt = ($prompt -replace '(\\*)"', '$1$1\"') -replace '(\\+)$', '$1$1'
}

# Headless agy soft-denies every file read unless read_file(*) is allowed; path-scoped rules are
# ignored (2026-12-14). Allow reads for this run only (not saved). Writes, commands, web and MCP still need rules.
$runSettings = '{"permissions":{"allow":["read_file(*)"]}}'
if ($PSVersionTable.PSVersion -lt [version]'7.3') { $runSettings = $runSettings -replace '"', '\"' }

$agyArgs = @('-p', $prompt, '--model', $Model, '--mode', $Mode, '--add-dir', $run.RunDir, '--output-format', 'text', '--settings', $runSettings)
if ($TimeoutMinutes -gt 0) { $agyArgs += @('--print-timeout', "$($TimeoutMinutes)m") }

$sw = [Diagnostics.Stopwatch]::StartNew()
$ErrorActionPreference = 'Continue'
Push-Location -LiteralPath $run.Dir
try { & $cli @agyArgs 2> $run.StderrPath | Out-File -LiteralPath $run.ResultPath -Encoding utf8; $code = $LASTEXITCODE }
finally { Pop-Location }
$sw.Stop()

# agy can exit 0 with no output when a tool is auto-denied; report that as a failure.
$resultText = if (Test-Path -LiteralPath $run.ResultPath) { (Get-Content -LiteralPath $run.ResultPath -Raw) } else { '' }
$stderrText = if (Test-Path -LiteralPath $run.StderrPath) { (Get-Content -LiteralPath $run.StderrPath -Raw) } else { '' }
if ($code -eq 0 -and ([string]::IsNullOrWhiteSpace($resultText) -or $stderrText -match 'no output produced')) { $code = 1 }

"RUN_DIR: $($run.RunDir)"
"EXIT: $code   MINUTES: $([Math]::Round($sw.Elapsed.TotalMinutes, 1))   MODEL: $Model   MODE: $Mode"
if ($code -ne 0) { 'STDERR (tail):'; Get-Content -LiteralPath $run.StderrPath -Tail 15 -ErrorAction SilentlyContinue }
'----- result.md -----'
Get-Content -LiteralPath $run.ResultPath -Raw
exit $code
