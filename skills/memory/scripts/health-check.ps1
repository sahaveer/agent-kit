<#
.SYNOPSIS
  Daily memory health check. No model calls, no tokens.
  Rewrites the "Memory health:" line in core.md so every app sees problems at session start.
.DESCRIPTION
  Paths and thresholds come from the agent-kit config (memory section).
  claude-mem checks run only when memory.claudeMem.enabled is true.
#>
param(
    # Used by scheduled tasks when kit home is not the default.
    [string]$KitHome
)

$ErrorActionPreference = 'Continue'
if ($KitHome) { $env:AGENT_KIT_HOME = $KitHome }
Import-Module (Join-Path $PSScriptRoot '..\..\..\lib\AgentKit.psm1') -Force

$cfg = Get-AgentKitConfig
$mc = $cfg.memory
$mem = Get-AgentKitDataPath Memory $cfg
$core = Join-Path $mem 'core.md'
$logDir = Join-Path $mem 'logs'
New-Item -ItemType Directory -Force -Path $logDir | Out-Null
$problems = @()

if (-not (Test-Path -LiteralPath $core)) { $problems += "core.md missing at $core (run install.ps1)" }

if ($mc.claudeMem.enabled) {
    $cm = Expand-AgentKitPath $mc.claudeMem.dataDir

    # 1. claude-mem observer errors (expired login, quota, etc.)
    $healthFile = Join-Path $cm 'observer-health.json'
    if (Test-Path -LiteralPath $healthFile) {
        try {
            $h = Get-Content -LiteralPath $healthFile -Raw | ConvertFrom-Json
            $fails = 0
            if ($h.PSObject.Properties['consecutiveFailures']) { $fails = $h.consecutiveFailures -as [int] }
            $since = if ($h.PSObject.Properties['failingSinceAt']) { $h.failingSinceAt } else { $null }
            if ($fails -gt 0 -or $since) {
                $msg = if ($h.PSObject.Properties['lastErrorMessage']) { "$($h.lastErrorMessage)" } else { '' }
                if ($msg.Length -gt 160) { $msg = $msg.Substring(0, 160) + '...' }
                $codeTxt = if ($h.PSObject.Properties['lastErrorCode']) { $h.lastErrorCode } else { '?' }
                $problems += "claude-mem observer failing ($codeTxt): $msg"
            }
        } catch { $problems += 'cannot read claude-mem observer-health.json' }
    } else { $problems += 'claude-mem observer-health.json missing (is claude-mem installed?)' }

    # 2. Sessions happening but nothing saved for N+ days
    $db = Join-Path $cm 'claude-mem.db'
    if (Test-Path -LiteralPath $db) {
        $statsJson = (& $mc.python -I (Join-Path $PSScriptRoot 'export-recent.py') $db --stats 2>$null) -join "`n"
        $statsExitCode = $LASTEXITCODE
        $s = $null
        try {
            if ($statsExitCode -eq 0 -and -not [string]::IsNullOrWhiteSpace($statsJson)) {
                $s = ConvertFrom-Json -InputObject $statsJson -ErrorAction Stop
            }
        } catch { $s = $null }
        if ($null -eq $s -or $null -eq $s.PSObject.Properties['now'].Value) {
            $problems += 'claude-mem stats probe failed (check memory.python)'
        } else {
            $limit = [int]$mc.staleObservationDays * 86400
            if ($s.newest_session -and ($s.now - $s.newest_session) -lt $limit) {
                if (-not $s.newest_observation -or ($s.now - $s.newest_observation) -gt $limit) {
                    $problems += "sessions ran in the last $($mc.staleObservationDays) days but claude-mem saved no observations"
                }
            }
        }
    } else { $problems += 'claude-mem.db missing' }
}

# 3. Last consolidation result
$lastCons = Get-ChildItem -LiteralPath $logDir -Filter 'consolidate-*.log' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime | Select-Object -Last 1
if ($lastCons) {
    $tail = Get-Content -LiteralPath $lastCons.FullName -Tail 3 -ErrorAction SilentlyContinue
    if ($tail -match 'RESULT: FAIL') { $problems += "last consolidation failed (see logs\$($lastCons.Name))" }
    if (((Get-Date) - $lastCons.LastWriteTime).TotalDays -gt [int]$mc.consolidationMaxAgeDays) { $problems += "no consolidation in $($mc.consolidationMaxAgeDays)+ days" }
}

$stamp = Get-Date -Format 'yyyy-MM-dd HH:mm'
$line = if ($problems.Count) { "Memory health: PROBLEM ($stamp): " + ($problems -join ' | ') } else { "Memory health: OK (checked $stamp)" }

if (Test-Path -LiteralPath $core) {
    $text = [IO.File]::ReadAllText($core)
    $new = [regex]::new('(?m)^Memory health:[^\r\n]*').Replace($text, [System.Text.RegularExpressions.MatchEvaluator] { param($m) $line }, 1)
    Write-AgentKitText $core $new
}
Add-Content -LiteralPath (Join-Path $logDir 'health.log') -Value $line -Encoding UTF8
$line
