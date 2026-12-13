<#
.SYNOPSIS
  Weekly memory consolidation. Exports recent claude-mem memory (read-only, if enabled), then has the
  first enabled worker update core.md and write a weekly digest per consolidate-brief.md.
.DESCRIPTION
  All paths, models, worker order and limits come from the agent-kit config (memory section).
.EXAMPLE
  .\consolidate.ps1 -Days 7
  .\consolidate.ps1 -Days 3 -Worker codex
#>
param(
    [int]$Days = 0,
    [ValidateSet('auto', 'claude', 'codex')][string]$Worker = 'auto',
    # Used by scheduled tasks when kit home is not the default.
    [string]$KitHome
)

$ErrorActionPreference = 'Continue'
[Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false)
if ($KitHome) { $env:AGENT_KIT_HOME = $KitHome }
Import-Module (Join-Path $PSScriptRoot '..\..\..\lib\AgentKit.psm1') -Force

$cfg = Get-AgentKitConfig
$mc = $cfg.memory
if ($Days -le 0) { $Days = [int]$mc.consolidateDays }
$mem = Get-AgentKitDataPath Memory $cfg
$orch = Get-AgentKitDataPath Orchestrate $cfg
$core = Join-Path $mem 'core.md'
$learnings = Join-Path $orch 'learnings.md'
$brief = Join-Path (Split-Path -Parent $PSScriptRoot) 'consolidate-brief.md'
if (-not (Test-Path -LiteralPath $core)) { throw "core.md not found at $core. Run install.ps1 first." }
foreach ($d in 'work', 'digests', '.history', 'logs') { New-Item -ItemType Directory -Force -Path (Join-Path $mem $d) | Out-Null }
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$log = Join-Path $mem "logs\consolidate-$stamp.log"
function Write-Log([string]$m) { $l = "$(Get-Date -Format 'HH:mm:ss') $m"; Add-Content -LiteralPath $log -Value $l -Encoding UTF8; $l }

# 1. Back up core.md, keep the newest N backups
$backup = Join-Path $mem ".history\core-$stamp.md"
Copy-Item -LiteralPath $core -Destination $backup
Get-ChildItem -LiteralPath (Join-Path $mem '.history') -Filter 'core-*.md' | Sort-Object Name -Descending |
    Select-Object -Skip ([int]$mc.backupsToKeep) | Remove-Item -Force
Write-Log "backup: $backup"

# 2. Export recent memory (read-only)
$recent = Join-Path $mem 'work\recent.md'
Remove-Item -LiteralPath $recent -Force -ErrorAction SilentlyContinue
$count = 0
if ($mc.claudeMem.enabled) {
    $db = Join-Path (Expand-AgentKitPath $mc.claudeMem.dataDir) 'claude-mem.db'
    if (Test-Path -LiteralPath $db) {
        $count = & $mc.python -I (Join-Path $PSScriptRoot 'export-recent.py') $db $Days $recent ([int]$mc.exportMaxChars)
        Write-Log "exported records: $count"
    } else { Write-Log "claude-mem db not found: $db" }
} else { Write-Log 'claude-mem not enabled in config; using learnings only' }

$learningsRecent = (Test-Path -LiteralPath $learnings) -and ((Get-Item -LiteralPath $learnings).LastWriteTime -gt (Get-Date).AddDays(-$Days))
if ((-not $count -or [int]$count -eq 0) -and -not $learningsRecent) {
    Write-Log 'nothing new; skipping model call'; Write-Log 'RESULT: SKIP'; exit 0
}

# 3. Pick a worker (respects enabled flags in config)
$order = if ($Worker -eq 'auto') { @($mc.consolidationOrder) } else { @($Worker) }
$prompt = "Read the file $brief and follow it exactly. Today is $(Get-Date -Format 'yyyy-MM-dd'); the export covers the last $Days days. " +
    "The memory folder is the current directory. The learnings file is $learnings . Keep core.md under $($mc.coreMaxLines) lines."

$ok = $false
Push-Location -LiteralPath $mem
try {
    foreach ($w in $order) {
        if (-not (Test-AgentKitWorkerEnabled $w $cfg)) { Write-Log "$w disabled in config"; continue }
        $cli = Resolve-AgentKitCli $w $cfg
        if (-not $cli) { Write-Log "$w CLI not found"; continue }
        $mm = $mc.consolidationModels.PSObject.Properties[$w]
        $model = if ($mm) { $mm.Value.model } else { $cfg.workers.$w.defaultModel }
        $effort = if ($mm) { $mm.Value.effort } else { $cfg.workers.$w.defaultEffort }
        Write-Log "running worker: $w ($model/$effort)"
        if ($w -eq 'claude') {
            $out = & $cli -p $prompt --model $model --effort $effort --permission-mode acceptEdits `
                --add-dir $orch --add-dir (Split-Path -Parent $brief) --output-format text 2>&1
        } elseif ($w -eq 'codex') {
            $out = & $cli exec -m $model -c "model_reasoning_effort=$effort" -s workspace-write -C $mem --skip-git-repo-check --ephemeral $prompt 2>&1
        } else { Write-Log "unsupported consolidation worker: $w"; continue }
        $code = $LASTEXITCODE
        Add-Content -LiteralPath $log -Value ($out | Out-String) -Encoding UTF8
        if ($code -eq 0) { $ok = $true; break }
        Write-Log "worker $w failed (exit $code), trying next"
    }
} finally { Pop-Location }

# 4. Restore the backup after a failed run or if core.md fails its sanity check.
if (-not $ok) {
    Copy-Item -LiteralPath $backup -Destination $core -Force -ErrorAction Stop
    Write-Log 'core.md restored from backup'
    Write-Log 'RESULT: FAIL (no worker succeeded)'
    exit 1
}
$lines = (Get-Content -LiteralPath $core -ErrorAction SilentlyContinue | Measure-Object -Line).Lines
$hasHealth = Select-String -LiteralPath $core -Pattern '^Memory health:' -Quiet
if (-not $hasHealth -or $lines -gt [int]$mc.coreSanityMaxLines -or $lines -lt [int]$mc.coreSanityMinLines) {
    Copy-Item -LiteralPath $backup -Destination $core -Force
    Write-Log "core.md failed sanity check (lines=$lines, health line=$hasHealth); restored backup"
    Write-Log 'RESULT: FAIL (restored core.md)'
    exit 1
}
Remove-Item -LiteralPath $recent -Force -ErrorAction SilentlyContinue
Write-Log "core.md lines: $lines"
Write-Log 'RESULT: OK'
