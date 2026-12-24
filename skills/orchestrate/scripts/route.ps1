# Read-only recommendations. The host controls its session and actual dispatch.
param(
    [Parameter(Mandatory)][ValidateSet('claude','codex','agy')][string]$Lead,
    [ValidateSet('routine','standard','editorial','complex')][string]$Complexity,
    [ValidateSet('P1','P2','P3','P4','P5','P6','P7')][string]$VideoPhase,
    [string]$PinnedModel,
    [string[]]$Unavailable = @()
)
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '../../../lib/AgentKit.psm1') -Force
$cfg = Get-AgentKitConfig
if (!$Complexity) {
    $Complexity = if ($VideoPhase -in 'P6','P7') { 'routine' } else { 'standard' }
}
if ($Complexity -eq 'editorial') { $Complexity = 'standard' }
$path = Join-Path (Get-AgentKitDataPath Orchestrate $cfg) 'roster.md'
$roster = if (Test-Path -LiteralPath $path) { Get-Content -LiteralPath $path -Raw }
foreach ($app in 'claude','codex','agy') {
    $role = if ($app -eq $Lead) { 'lead' } else { 'worker' }
    if ($role -eq 'worker') {
        if ($app -in $Unavailable -or !(Test-AgentKitWorkerEnabled $app $cfg)) { continue }
        if ($roster -match "(?im)^###\s+$app\b.*enabled:\s*no\b") { continue }
        if (!(Resolve-AgentKitCli $app $cfg)) { continue }
    }
    $worker = $cfg.workers.$app
    $model = $worker.routing.$Complexity
    if (!$model) { $model = $worker.defaultModel }
    if ($role -eq 'lead' -and $PinnedModel) { $model = $PinnedModel }
    $effort = if ($app -eq 'agy') { 'embedded' } else { $worker.defaultEffort }
    [pscustomobject]@{role=$role; app=$app; model=$model; effort=$effort}
}
