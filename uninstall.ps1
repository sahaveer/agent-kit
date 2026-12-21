<#
.SYNOPSIS
  Remove agent-kit from Claude Code, Codex and agy. Keeps your data unless -RemoveData.
.DESCRIPTION
  Removes agent-kit registrations:
  - skill junctions that point into an agent-kit repo (removed with cmd rmdir; targets untouched)
  - agy pointer stubs (folders holding a .agent-kit marker; only SKILL.md and the marker are deleted)
  - registered third-party skill junctions and stubs (vendor checkouts and Claude plugins are kept)
  - the <!-- agent-kit:begin --> ... <!-- agent-kit:end --> block in each app's global rules file
  - scheduled tasks whose description mentions agent-kit
  - the kit home\kit junction
  -DisconnectClaudeMem also removes the claude-mem MCP server from Codex (only if it points at the agent-kit launcher).
  -RemoveData also deletes config.json, memory\, orchestrate\, runs\ and backups\ under kit home.
  Use -WhatIf for a dry run.
.EXAMPLE
  .\uninstall.ps1 -WhatIf
  .\uninstall.ps1
  .\uninstall.ps1 -RemoveData
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [string]$KitHome,
    [switch]$DisconnectClaudeMem,
    [switch]$RemoveData
)

$ErrorActionPreference = 'Stop'
$repo = $PSScriptRoot
$isGitClone = Test-Path -LiteralPath (Join-Path $repo '.git')
if (-not $KitHome -and -not $env:AGENT_KIT_HOME -and $isGitClone) { $KitHome = (git -C $repo config --local --get agentkit.home 2>$null) }
if ($KitHome) { $env:AGENT_KIT_HOME = [IO.Path]::GetFullPath($KitHome) }
Import-Module (Join-Path $repo 'lib\AgentKit.psm1') -Force

$kit = Get-AgentKitHome
$localSkills = [IO.Path]::GetFullPath((Join-Path $kit 'skills'))
$cfg = Get-AgentKitConfig
$script:done = @()
$script:kept = @()
function Step([string]$Target, [string]$Action, [scriptblock]$Do) {
    if ($PSCmdlet.ShouldProcess($Target, $Action)) { & $Do; $script:done += "$Action : $Target" }
}
function Note([string]$m) { Write-Host "  $m" }

Write-Host 'agent-kit uninstall'
Write-Host "  kit home : $kit"

function Test-KitOwnedLink([string]$Path) {
    $t = Get-AgentKitLinkTarget $Path
    if ($null -eq $t) { return $false }
    if (-not $t -or -not (Test-Path -LiteralPath $t)) { return $true }
    if ([IO.Path]::GetFullPath($t).StartsWith($localSkills + '\', [StringComparison]::OrdinalIgnoreCase)) { return $true }
    return (Test-Path -LiteralPath (Join-Path $t '..\..\lib\AgentKit.psm1'))
}

# 1. skills (kit skills, plus links to personal skills in kit home\skills; the personal skills themselves are kept)
$skillNames = @('orchestrate', 'memory', 'app-design')
if (Test-Path -LiteralPath $localSkills) { $skillNames += @(Get-ChildItem -LiteralPath $localSkills -Directory | ForEach-Object Name) }
foreach ($app in 'claude', 'codex', 'agy') {
    $skillsDir = Expand-AgentKitPath $cfg.apps.$app.skillsDir
    foreach ($name in $skillNames | Select-Object -Unique) {
        $dst = Join-Path $skillsDir $name
        $t = Get-AgentKitLinkTarget $dst
        if ($null -ne $t) {
            if (Test-KitOwnedLink $dst) { Step $dst 'Remove skill junction' { Remove-AgentKitJunction $dst } }
            else { $script:kept += "$dst (junction to $t, not agent-kit)" }
            continue
        }
        $marker = Join-Path $dst '.agent-kit'
        if (Test-Path -LiteralPath $marker) {
            Step $dst 'Remove agy pointer stub' {
                Remove-Item -LiteralPath (Join-Path $dst 'SKILL.md') -Force -ErrorAction SilentlyContinue
                Remove-Item -LiteralPath $marker -Force
                if (-not (Get-ChildItem -LiteralPath $dst -Force)) { Remove-Item -LiteralPath $dst -Force }
                else { $script:kept += "$dst (has other files; left in place)" }
            }
        } elseif (Test-Path -LiteralPath $dst) { $script:kept += "$dst (not from agent-kit)" }
    }
}

# Recommended skills can also be installed outside the configured user skill directories.
$vendor = Join-Path $kit 'vendor'
$vendorLock = Join-Path $vendor 'vendor.lock.json'
if (Test-Path -LiteralPath $vendorLock -PathType Leaf) {
    $records = Get-Content -LiteralPath $vendorLock -Raw | ConvertFrom-Json
    foreach ($link in ($records | ForEach-Object { $_.links })) {
        if (-not $link.path -or -not $link.target -or
            -not [IO.Path]::GetFullPath($link.target).StartsWith($vendor + '\', [StringComparison]::OrdinalIgnoreCase)) { continue }
        $dst = $link.path
        $target = Get-AgentKitLinkTarget $dst
        if (Test-AgentKitSamePath $target $link.target) {
            Step $dst 'Remove recommended skill junction' { Remove-AgentKitJunction $dst }
        } elseif ($null -eq $target -and $link.app -eq 'agy') {
            $marker = Join-Path $dst '.agent-kit'
            if ((Test-Path -LiteralPath $marker -PathType Leaf) -and
                [IO.File]::ReadAllText($marker) -ceq "agent-kit vendor stub`n$($link.target)`n") {
                Step $dst 'Remove recommended agy pointer stub' {
                    Remove-Item -LiteralPath (Join-Path $dst 'SKILL.md') -Force -ErrorAction SilentlyContinue
                    Remove-Item -LiteralPath $marker -Force
                    if (-not (Get-ChildItem -LiteralPath $dst -Force)) { Remove-Item -LiteralPath $dst -Force }
                    else { $script:kept += "$dst (has other files; left in place)" }
                }
            }
        }
    }
}
Note 'Claude plugins can be uninstalled manually:'
$catalog = Get-Content -LiteralPath (Join-Path $repo 'config\skills.json') -Raw | ConvertFrom-Json
$catalog | Where-Object method -eq 'plugin' | ForEach-Object { Note "claude plugin uninstall $($_.pluginId) --scope user" }

# 2. rules blocks
foreach ($app in 'claude', 'codex', 'agy') {
    $rules = Expand-AgentKitPath $cfg.apps.$app.rulesFile
    if (-not (Test-Path -LiteralPath $rules)) { continue }
    if (-not (Select-String -LiteralPath $rules -SimpleMatch (Get-AgentKitMarker Begin) -Quiet)) { continue }
    Step $rules 'Remove agent-kit block' { $null = Remove-AgentKitMarkerBlock -Path $rules }
}

# 3. scheduled tasks
if (Get-Command Get-ScheduledTask -ErrorAction SilentlyContinue) {
    foreach ($suffix in 'HealthCheck', 'Consolidate') {
        $name = "$($cfg.schedule.taskPrefix)-$suffix"
        $task = Get-ScheduledTask -TaskName $name -ErrorAction SilentlyContinue
        if (-not $task) { continue }
        if ($task.Description -like '*agent-kit*') { Step $name 'Unregister scheduled task' { Unregister-ScheduledTask -TaskName $name -Confirm:$false } }
        else { $script:kept += "scheduled task $name (not from agent-kit)" }
    }
}

# 4. claude-mem MCP in Codex (optional)
if ($DisconnectClaudeMem) {
    $codex = Resolve-AgentKitCli codex $cfg
    if ($codex) {
        $ErrorActionPreference = 'Continue'
        $info = (& $codex mcp get claude-mem 2>&1) | Out-String
        $has = ($LASTEXITCODE -eq 0)
        $ErrorActionPreference = 'Stop'
        if ($has -and $info -match 'claude-mem-mcp\.cjs') { Step 'codex mcp' 'Remove claude-mem MCP server' { $ErrorActionPreference = 'Continue'; & $codex mcp remove claude-mem 2>&1 | Out-Null } }
        elseif ($has) { $script:kept += 'codex MCP server claude-mem (not using the agent-kit launcher)' }
    }
    Note 'agy claude-mem hooks are left in place; remove them with: claude-mem antigravity-cli uninstall'
}

# 5. kit link
$kitLink = Join-Path $kit 'kit'
if ($null -ne (Get-AgentKitLinkTarget $kitLink)) { Step $kitLink 'Remove kit junction' { Remove-AgentKitJunction $kitLink } }

# 5b. auto-refresh hook: otherwise the next git pull would install again
if ($isGitClone -and ((git -C $repo config --local --get core.hooksPath 2>$null) -eq '.githooks')) {
    Step 'git config core.hooksPath' 'Turn off auto-refresh after git pull' { git -C $repo config --local --unset core.hooksPath }
}

# 6. data (optional)
if ($RemoveData) {
    $items = @('config.json', 'memory', 'orchestrate', 'runs', 'backups') | ForEach-Object { Join-Path $kit $_ } | Where-Object { Test-Path -LiteralPath $_ }
    foreach ($p in $items) {
        if ((Get-Item -LiteralPath $p -Force).PSIsContainer) {
            # Never recurse into links: a recursive delete through a junction would delete its target.
            $links = @(Get-ChildItem -LiteralPath $p -Recurse -Force -Attributes ReparsePoint -ErrorAction SilentlyContinue)
            if ($null -ne (Get-AgentKitLinkTarget $p) -or $links.Count) { $script:kept += "$p (contains links; delete by hand)"; continue }
            Step $p 'Delete data folder' { Remove-Item -LiteralPath $p -Recurse -Force }
        } else { Step $p 'Delete file' { Remove-Item -LiteralPath $p -Force } }
    }
    if ((Test-Path -LiteralPath $kit) -and -not (Get-ChildItem -LiteralPath $kit -Force)) { Step $kit 'Remove empty kit home' { Remove-Item -LiteralPath $kit -Force } }
    if ($isGitClone -and (git -C $repo config --local --get agentkit.home 2>$null)) {
        Step 'git config agentkit.home' 'Forget kit home' { git -C $repo config --local --unset agentkit.home }
    }
} else { Note "data kept in $kit (use -RemoveData to delete it)" }

Write-Host ''
if ($WhatIfPreference) { Write-Host 'Dry run (-WhatIf): nothing was changed.' }
else { Write-Host "Done. $($script:done.Count) change(s)."; $script:done | ForEach-Object { Write-Host "  - $_" } }
if ($script:kept.Count) { Write-Host 'Left in place:'; $script:kept | ForEach-Object { Write-Host "  - $_" } }
exit 0
