<#
.SYNOPSIS
  Install agent-kit: shared orchestrate + memory skills for Claude Code, Codex CLI and agy (Antigravity CLI).
.DESCRIPTION
  First run asks a few questions (data folder, which apps, CLI paths, default models, scheduled tasks,
  claude-mem) and saves the answers in <kit home>\config.json. Later runs reuse them without asking,
  so re-running after `git pull` (or the post-merge hook) just refreshes links, stubs and rules blocks.
  Nothing personal is stored in the repo; every user value lives in config.json.

  Steps:
  1. Detects claude / codex / agy.
  2. Seeds kit home (default ~/.agents): config.json, memory/core.md, memory/lessons.md, orchestrate/roster.md,
     orchestrate/learnings.md. Existing files are never overwritten.
  3. Links kit home\kit to this repo (directory junction).
  4. Links the skills into each app: junctions for Claude Code and Codex, generated pointer stubs for agy
     (agy does not follow junctions). Refuses to replace a non-kit skill folder unless -Force (then it is moved to kit home\backups).
  5. Adds a marker-delimited block (<!-- agent-kit:begin --> ... <!-- agent-kit:end -->) to each app's global rules file.
  6. Optional: wires an installed claude-mem into Codex (MCP) and agy (hooks).
  7. Optional: scheduled tasks for the daily health check and weekly consolidation.

  Kit home is taken from -KitHome, else $env:AGENT_KIT_HOME, else this clone's local git config
  `agentkit.home`, else ~/.agents.
.EXAMPLE
  .\install.ps1                 # first run: asks; later runs: reuse saved answers
  .\install.ps1 -WhatIf         # dry run, changes nothing
  .\install.ps1 -Reconfigure    # ask the questions again
  .\install.ps1 -Unattended -Apps claude,codex -NoSchedule
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [ValidateSet('claude', 'codex', 'agy')][string[]]$Apps,
    [string]$KitHome,
    [switch]$ConnectClaudeMem,
    [switch]$NoSchedule,
    [switch]$Force,
    # Never prompt; use saved answers, then detection and defaults.
    [switch]$Unattended,
    # Ask the setup questions again even if config.json exists.
    [switch]$Reconfigure,
    # Prompt even when input is redirected (scripted answers, tests).
    [switch]$Interactive,
    # Skip the final "Proceed?" confirmation.
    [switch]$Yes
)

$ErrorActionPreference = 'Stop'
$repo = $PSScriptRoot
Import-Module (Join-Path $repo 'lib\AgentKit.psm1') -Force

$userHome = Get-AgentKitUserHome
$defaultKit = Join-Path $userHome '.agents'
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$skillNames = @('orchestrate', 'memory', 'app-design')
$script:refused = @()
$script:done = @()
$isGitClone = Test-Path -LiteralPath (Join-Path $repo '.git')

function Step([string]$Target, [string]$Action, [scriptblock]$Do) {
    if ($PSCmdlet.ShouldProcess($Target, $Action)) {
        & $Do
        $script:done += "$Action : $Target"
    }
}
function Note([string]$m) { Write-Host "  $m" }
function Refuse([string]$m) { $script:refused += $m; Write-Warning $m }

$canAsk = (-not $Unattended) -and (-not $WhatIfPreference) -and ($Interactive -or -not [Console]::IsInputRedirected) -and
    -not ([Environment]::GetCommandLineArgs() -match '^-NonI')
function Ask([string]$Question, [string]$Default) {
    $a = Read-Host "  $Question [$Default]"
    if ([string]::IsNullOrWhiteSpace($a)) { return $Default }
    return $a.Trim().Trim('"')
}
function AskYes([string]$Question, [bool]$Default) {
    $d = if ($Default) { 'Y/n' } else { 'y/N' }
    while ($true) {
        $a = Read-Host "  $Question [$d]"
        if ([string]::IsNullOrWhiteSpace($a)) { return $Default }
        if ($a -match '^(y|yes)$') { return $true }
        if ($a -match '^(n|no)$') { return $false }
    }
}

# ---------------------------------------------------------------- 0. kit home
$kitSource = 'default'
if ($KitHome) { $kitSource = '-KitHome' }
elseif ($env:AGENT_KIT_HOME) { $kitSource = 'AGENT_KIT_HOME' }
elseif ($isGitClone) {
    $saved = (git -C $repo config --local --get agentkit.home 2>$null)
    if ($saved) { $KitHome = $saved; $kitSource = 'git config agentkit.home' }
}
$firstRunHere = -not (Test-Path -LiteralPath (Join-Path $(if ($KitHome) { $KitHome } elseif ($env:AGENT_KIT_HOME) { $env:AGENT_KIT_HOME } else { $defaultKit }) 'config.json'))
if ($kitSource -eq 'default' -and $firstRunHere -and $canAsk) {
    Write-Host 'agent-kit setup. Press Enter to accept the value in [brackets].'
    Write-Host '  Your data (config, core memory, roster, learnings, run logs) lives outside the repo.'
    $KitHome = Ask 'Folder for your agent-kit data' $defaultKit
    if ($KitHome.StartsWith('~')) { $KitHome = Expand-AgentKitPath $KitHome }
}
if ($KitHome) { $env:AGENT_KIT_HOME = [IO.Path]::GetFullPath($KitHome) }
$kit = Get-AgentKitHome

Write-Host 'agent-kit install'
Write-Host "  repo     : $repo"
Write-Host "  kit home : $kit ($kitSource)"

# ---------------------------------------------------------------- 1. detect and decide
$cfgPath = Get-AgentKitConfigPath
$firstRun = -not (Test-Path -LiteralPath $cfgPath)
$cfg = Get-AgentKitConfig
$userCfg = if ($firstRun) { Get-Content -LiteralPath (Join-Path $repo 'config\agent-kit.example.json') -Raw | ConvertFrom-Json }
           else { Get-Content -LiteralPath $cfgPath -Raw | ConvertFrom-Json }
$before = $userCfg | ConvertTo-Json -Depth 10
$ask = $canAsk -and ($firstRun -or $Reconfigure)

$detected = @{}
foreach ($a in 'claude', 'codex', 'agy') { $detected[$a] = [bool](Resolve-AgentKitCli $a $cfg) }
Write-Host ("  detected : " + (($detected.Keys | Sort-Object | ForEach-Object { "$_=" + $(if ($detected[$_]) { 'yes' } else { 'no' }) }) -join ', '))

$labels = @{ claude = 'Claude Code (claude)'; codex = 'Codex CLI (codex)'; agy = 'Antigravity CLI (agy)' }
# Official Windows install commands (see docs\INSTALL-CLIS.md for macOS/Linux, login and alternatives).
$installHints = @{
    claude = 'irm https://claude.ai/install.ps1 | iex'
    codex  = 'powershell -ExecutionPolicy ByPass -c "irm https://chatgpt.com/codex/install.ps1 | iex"'
    agy    = 'irm https://antigravity.google/cli/install.ps1 | iex'
}
$missing = @('claude', 'codex', 'agy' | Where-Object { -not $detected[$_] })
if ($missing.Count) {
    Write-Host '  Not installed (optional; each one adds a worker). To add one, run its installer, open a new terminal, log in once, then re-run install.ps1:'
    foreach ($a in $missing) { Write-Host "    $($labels[$a]): $($installHints[$a])" }
    Write-Host "    Details, macOS/Linux and login steps: $(Join-Path $repo 'docs\INSTALL-CLIS.md')"
}
if (-not (Get-Command graphify -ErrorAction SilentlyContinue)) {
    Write-Host '  Optional: graphify (code knowledge graph, used to write docs\FEATURES.md). Install: uv tool install graphifyy  (or: pipx install graphifyy)'
}
$savedApps = @($cfg.install.apps | Where-Object { $_ })
if (-not $Apps) {
    if ($ask) {
        $Apps = @()
        foreach ($a in 'claude', 'codex', 'agy') {
            $def = if ($savedApps.Count) { $savedApps -contains $a } else { $detected[$a] }
            if (AskYes "Set up $($labels[$a])$(if (-not $detected[$a]) { ' - not found on PATH' })?" $def) { $Apps += $a }
        }
    } elseif ($savedApps.Count) { $Apps = $savedApps }
    else { $Apps = @('claude', 'codex', 'agy' | Where-Object { $detected[$_] }) }
}
if (-not $Apps -or $Apps.Count -eq 0) { throw "No app selected and no supported CLI found (claude, codex, agy). Install at least one (commands above; see docs\INSTALL-CLIS.md), then run install.ps1 again." }

foreach ($a in 'claude', 'codex', 'agy') {
    $on = $Apps -contains $a
    Set-AgentKitConfigValue $userCfg "workers.$a.enabled" $on
    if (-not $on) { continue }
    if (-not $detected[$a]) {
        if ($ask) {
            $p = Ask "Full path to the $a executable (blank = fix later in config.json)" ''
            if ($p) {
                $p = Expand-AgentKitPath $p
                if (Test-Path -LiteralPath $p) { Set-AgentKitConfigValue $userCfg "workers.$a.cli" $p; $detected[$a] = $true }
                else { Write-Warning "Not found: $p" }
            }
        }
        if (-not $detected[$a]) { Write-Warning "$a CLI not found; skills are linked, but runs need workers.$a.cli in config.json." }
    }
    if ($ask) {
        $m = Ask "Default model for $a workers (check the CLI's model list)" $cfg.workers.$a.defaultModel
        Set-AgentKitConfigValue $userCfg "workers.$a.defaultModel" $m
    }
}
Set-AgentKitConfigValue $userCfg 'install.apps' @($Apps)

# claude-mem: only offered when the plugin is present
$cmPresent = $false
if (Get-Command node -ErrorAction SilentlyContinue) {
    $ErrorActionPreference = 'Continue'
    $null = & node (Join-Path $repo 'skills\memory\scripts\claude-mem-mcp.cjs') --check 2>$null
    $cmPresent = ($LASTEXITCODE -eq 0)
    $ErrorActionPreference = 'Stop'
}
$doClaudeMem = [bool]$ConnectClaudeMem
if (-not $doClaudeMem -and $ask -and $cmPresent) {
    $doClaudeMem = AskYes 'claude-mem is installed. Use it as searchable memory for all apps (adds a Codex MCP server and agy hooks)?' ([bool]$cfg.install.connectClaudeMem)
}
if ($doClaudeMem) { Set-AgentKitConfigValue $userCfg 'install.connectClaudeMem' $true }

# scheduled tasks
$doSchedule = if ($NoSchedule) { $false } else { [bool]$cfg.install.schedule }
if (-not $NoSchedule -and $ask) {
    $doSchedule = AskYes 'Register scheduled tasks (daily memory health check, weekly consolidation)?' $doSchedule
    if ($doSchedule) {
        Set-AgentKitConfigValue $userCfg 'schedule.healthCheckTime' (Ask 'Daily health check time (HH:mm)' $cfg.schedule.healthCheckTime)
        Set-AgentKitConfigValue $userCfg 'schedule.consolidateDay' (Ask 'Weekly consolidation day' $cfg.schedule.consolidateDay)
        Set-AgentKitConfigValue $userCfg 'schedule.consolidateTime' (Ask 'Weekly consolidation time (HH:mm)' $cfg.schedule.consolidateTime)
    }
}
if (-not $NoSchedule) { Set-AgentKitConfigValue $userCfg 'install.schedule' $doSchedule }

Write-Host "  apps     : $($Apps -join ', ')"
Write-Host "  schedule : $(if ($doSchedule) { 'yes' } else { 'no' })    claude-mem: $(if ($doClaudeMem) { 'connect' } else { 'no' })"
if ($ask -and -not $Yes) {
    if (-not (AskYes 'Proceed with these settings?' $true)) { Write-Host 'Cancelled. Nothing was changed.'; exit 1 }
}

# ---------------------------------------------------------------- 2. seed config and data
foreach ($d in @('', 'runs', 'backups', 'orchestrate', 'memory', 'memory\digests', 'memory\logs', 'memory\.history', 'memory\work')) {
    $p = if ($d) { Join-Path $kit $d } else { $kit }
    if (-not (Test-Path -LiteralPath $p)) { Step $p 'Create folder' { New-Item -ItemType Directory -Path $p -Force | Out-Null } }
}

$after = $userCfg | ConvertTo-Json -Depth 10
if ($firstRun -or $after -ne $before) {
    $what = if ($firstRun) { 'Create config from config\agent-kit.example.json and your answers' } else { 'Save updated settings' }
    Step $cfgPath $what { Write-AgentKitText $cfgPath $after }
} else { Note "keep existing $cfgPath" }
if (-not $WhatIfPreference) { $cfg = Get-AgentKitConfig }

if ($isGitClone) {
    $want = if (Test-AgentKitSamePath $kit $defaultKit) { $null } else { $kit }
    $have = (git -C $repo config --local --get agentkit.home 2>$null)
    if ($want -and $have -ne $want) { Step 'git config agentkit.home' "Remember kit home $want for this clone" { git -C $repo config --local agentkit.home $want } }
    elseif (-not $want -and $have) { Step 'git config agentkit.home' 'Forget non-default kit home' { git -C $repo config --local --unset agentkit.home } }
}

$seeds = @(
    @{ src = 'templates\core.md'; dst = 'memory\core.md' },
    @{ src = 'templates\roster.md'; dst = 'orchestrate\roster.md' },
    @{ src = 'templates\learnings.md'; dst = 'orchestrate\learnings.md' },
    @{ src = 'templates\lessons.md'; dst = 'memory\lessons.md' }
)
foreach ($s in $seeds) {
    $dst = Join-Path $kit $s.dst
    if (Test-Path -LiteralPath $dst) { Note "keep existing $dst"; continue }
    Step $dst "Seed from $($s.src)" {
        $text = [IO.File]::ReadAllText((Join-Path $repo $s.src))
        if ($s.dst -eq 'orchestrate\roster.md') {
            $map = @{ 'Codex CLI' = 'codex'; 'agy' = 'agy'; 'Claude Code CLI' = 'claude' }
            foreach ($k in $map.Keys) {
                $flag = if ($Apps -contains $map[$k]) { 'yes' } else { 'no' }
                $text = [regex]::Replace($text, '(?m)^(### ' + [regex]::Escape($k) + ' .*- enabled: )\w+', "`${1}$flag")
            }
        }
        Write-AgentKitText $dst $text
    }
}


# ---------------------------------------------------------------- 3. kit link -> repo
$kitLink = Join-Path $kit 'kit'
if (Test-AgentKitSamePath $kitLink $repo) {
    Note "repo lives at $kitLink; no link needed"
} else {
    $t = Get-AgentKitLinkTarget $kitLink
    if (-not (Test-Path -LiteralPath $kitLink) -and $null -eq $t) {
        Step $kitLink "Create junction -> $repo" { New-AgentKitJunction $kitLink $repo }
    } elseif ($null -ne $t) {
        if (Test-AgentKitSamePath $t $repo) { Note "ok $kitLink -> $repo" }
        else { Step $kitLink "Repoint junction from $t to $repo" { Remove-AgentKitJunction $kitLink; New-AgentKitJunction $kitLink $repo } }
    } else {
        Refuse "$kitLink is a real folder, not a link. Move it away, or clone the repo there."
    }
}
# Paths persisted outside the repo (scheduled tasks, MCP config) go through the stable kit link.
$kitCode = if (Test-AgentKitSamePath $kitLink $repo) { $repo } else { $kitLink }

# ---------------------------------------------------------------- 4. skills
$localSkills = [IO.Path]::GetFullPath((Join-Path $kit 'skills'))
function Test-KitOwnedLink([string]$Path) {
    $t = Get-AgentKitLinkTarget $Path
    if ($null -eq $t) { return $false }
    if (-not $t -or -not (Test-Path -LiteralPath $t)) { return $true }   # broken link: safe to replace (only the link is removed)
    if ([IO.Path]::GetFullPath($t).StartsWith($localSkills + '\', [StringComparison]::OrdinalIgnoreCase)) { return $true }
    return (Test-Path -LiteralPath (Join-Path $t '..\..\lib\AgentKit.psm1'))
}

function Move-ToBackup([string]$Path, [string]$Label) {
    $dest = Join-Path $kit "backups\$Label-$stamp"
    Step $Path "Move existing non-kit folder to $dest" {
        New-Item -ItemType Directory -Path (Split-Path -Parent $dest) -Force | Out-Null
        Move-Item -LiteralPath $Path -Destination $dest
    }
}

function Get-SkillFrontmatter([string]$SkillMd) {
    $text = [IO.File]::ReadAllText($SkillMd)
    $m = [regex]::Match($text, '(?s)^---\r?\n(.*?)\r?\n---')
    if (-not $m.Success) { throw "No frontmatter in $SkillMd" }
    return $m.Groups[1].Value
}

# Kit skills come from the repo. Personal skills live in kit home\skills (never committed) and are linked into every app too.
$skillSources = @(foreach ($name in $skillNames) { [pscustomobject]@{ Name = $name; Src = (Join-Path $repo "skills\$name"); Real = (Join-Path $kitCode "skills\$name\SKILL.md") } })
if (Test-Path -LiteralPath $localSkills) {
    foreach ($d in Get-ChildItem -LiteralPath $localSkills -Directory) {
        if ($skillNames -contains $d.Name) { Refuse "$($d.FullName) has the same name as a kit skill; rename it."; continue }
        if (-not (Test-Path -LiteralPath (Join-Path $d.FullName 'SKILL.md'))) { continue }
        $skillSources += [pscustomobject]@{ Name = $d.Name; Src = $d.FullName; Real = (Join-Path $d.FullName 'SKILL.md') }
    }
}

foreach ($app in $Apps) {
    $skillsDir = Expand-AgentKitPath $cfg.apps.$app.skillsDir
    foreach ($skillSource in $skillSources) {
        $name = $skillSource.Name
        $src = $skillSource.Src
        $dst = Join-Path $skillsDir $name
        $exists = (Test-Path -LiteralPath $dst) -or ($null -ne (Get-AgentKitLinkTarget $dst))

        if ($app -eq 'agy') {
            # agy does not follow junctions: write a real folder with a pointer stub.
            $marker = Join-Path $dst '.agent-kit'
            if ($exists -and -not (Test-Path -LiteralPath $marker)) {
                if (Test-KitOwnedLink $dst) { Step $dst 'Remove old kit junction (agy needs a stub)' { Remove-AgentKitJunction $dst } }
                elseif ($Force) {
                    if ($null -ne (Get-AgentKitLinkTarget $dst)) { Step $dst 'Remove non-kit junction (-Force)' { Remove-AgentKitJunction $dst } }
                    else { Move-ToBackup $dst "agy-skill-$name" }
                } else { Refuse "$dst exists and is not from agent-kit. Re-run with -Force to move it to $kit\backups."; continue }
            }
            $fm = Get-SkillFrontmatter (Join-Path $src 'SKILL.md')
            $real = $skillSource.Real
            $stub = "---`n$fm`n---`n`n# $name (pointer)`n`nGenerated by agent-kit install.ps1. agy does not follow folder junctions, so this is a stub.`n`nRead and follow ``$real``. Its scripts are in the same folder. Do not edit this stub; re-run install.ps1 to regenerate it.`n"
            $cur = if (Test-Path -LiteralPath (Join-Path $dst 'SKILL.md')) { [IO.File]::ReadAllText((Join-Path $dst 'SKILL.md')) } else { $null }
            if ($cur -ne $stub) {
                Step $dst 'Write agy pointer stub' {
                    Write-AgentKitText (Join-Path $dst 'SKILL.md') $stub
                    Write-AgentKitText $marker "agent-kit stub; safe to delete with uninstall.ps1`n"
                }
            } else { Note "ok $dst (stub current)" }
            continue
        }

        if ($exists) {
            $t = Get-AgentKitLinkTarget $dst
            if ($null -ne $t -and (Test-AgentKitSamePath $t $src)) { Note "ok $dst -> $src"; continue }
            if (Test-KitOwnedLink $dst) {
                Step $dst "Repoint kit junction to $src" { Remove-AgentKitJunction $dst; New-AgentKitJunction $dst $src }
                continue
            }
            if (-not $Force) { Refuse "$dst exists and is not from agent-kit. Re-run with -Force to replace it (a folder is moved to $kit\backups; a link is removed, its target untouched)."; continue }
            if ($null -ne $t) { Step $dst "Remove non-kit junction (-Force), target $t untouched" { Remove-AgentKitJunction $dst } }
            else { Move-ToBackup $dst "$app-skill-$name" }
        }
        Step $dst "Create junction -> $src" { New-AgentKitJunction $dst $src }
    }
}

# ---------------------------------------------------------------- 5. global rules blocks
$coreFile = Join-Path (Get-AgentKitDataPath Memory $cfg) 'core.md'
$coreShown = ConvertTo-AgentKitDisplayPath $coreFile
$kitShown = ConvertTo-AgentKitDisplayPath (Join-Path $kit 'kit')
# powershell -File does not expand ~, so commands use $HOME.
$kitRun = $kitShown -replace '^~', '$HOME'
# This block loads in every session of every app. Keep it to triggers and pointers; detail belongs in a skill or its references.
$orchPara = 'On the first project request and each new task, automatically use `orchestrate` to choose the lead and worker models at medium effort where supported and dispatch useful independent work to available apps. Respect overrides. Assigned workers never delegate. Keep replies brief. For new projects open it first for skill checks and grilling. Maintain HANDOFF.md, docs/DEVLOG.md and shared lessons.'
if (-not (Test-AgentKitSamePath $kit $defaultKit)) {
    $orchPara += " Kit home is ``$(ConvertTo-AgentKitDisplayPath $kit)`` (not the default ~/.agents)."
}
$orchPara += "`n`n## Project requirements and regression checks`nRecord every user request and correction in the project's ``docs/REQUIREMENTS.md``. Create it before coding and read it before every change. Only the user can supersede an entry. Before completion, verify the change against all active entries, including past fixes, and report any you could not verify. When creating or editing that file, read ``$kitShown/skills/orchestrate/references/requirements.md``."
$orchPara += "`n`n## App design`nWhen a request builds or changes anything with a user interface (web app, page, dashboard, desktop GUI, Android, iOS, Expo, Flutter), load the ``app-design`` skill in the first message, together with ``brainstorming`` or ``orchestrate``, even if the user does not mention design. Skip it for work with no screen."
$skillsPara = "## Skills (agent-kit)`nUse progressive disclosure: choose by short description, open a skill's full text only when the task needs it, and open its references only when a step calls for them. Never read skills in bulk or in advance. If no installed skill fits, list the catalog's one-line summaries with ``powershell -NoProfile -ExecutionPolicy Bypass -File `"$kitRun/tools/install-skills.ps1`" -List``, then say what the match adds and ask before installing it with ``-Ids <id>`` (project-scope skills also need ``-Project <dir>``). Never install without a yes. Installed but disabled Claude plugin: offer ``claude plugin enable <pluginId> --scope project``. Not in the catalog: ask the user and read its repo first."
foreach ($app in $Apps) {
    $rules = Expand-AgentKitPath $cfg.apps.$app.rulesFile
    if ($app -eq 'claude') {
        $body = "## Orchestration and shared memory (agent-kit)`n$orchPara`n`nCore memory is imported below. If its ``Memory health:`` line is not OK, tell the user first. For saving or recalling anything beyond it, use the ``memory`` skill.`n`n$skillsPara`n`n@$coreShown"
    } else {
        $body = "## Orchestration and shared memory (agent-kit)`n$orchPara`n`nAt the start of every session, read ``$coreShown`` (core memory). If its ``Memory health:`` line is not OK, tell the user first. For saving or recalling anything beyond it, use the ``memory`` skill.`n`n$skillsPara"
    }
    if ($PSCmdlet.ShouldProcess($rules, 'Add or update agent-kit block')) {
        $r = Set-AgentKitMarkerBlock -Path $rules -Body $body
        Note "$r block in $rules"
        if ($r -ne 'unchanged') { $script:done += "Rules block $r : $rules" }
    }
}

# ---------------------------------------------------------------- 6. claude-mem (optional)
if ($doClaudeMem) {
    $launcher = Join-Path $kitCode 'skills\memory\scripts\claude-mem-mcp.cjs'
    $node = Get-Command node -ErrorAction SilentlyContinue
    if (-not $node) { Refuse 'node not found; cannot connect claude-mem.' }
    else {
        if (-not $cmPresent) { Refuse 'claude-mem plugin not found (install claude-mem in Claude Code first, or set CLAUDE_MEM_PLUGIN_DIR).' }
        else {
            if ($Apps -contains 'codex') {
                $codex = Resolve-AgentKitCli codex $cfg
                if (-not $codex) { Refuse 'codex not found; cannot connect claude-mem.' }
                else {
                    $ErrorActionPreference = 'Continue'
                    try {
                        $entryJson = (& $codex mcp get claude-mem --json 2>$null) -join [Environment]::NewLine
                        $hasEntry = ($LASTEXITCODE -eq 0)
                    } finally { $ErrorActionPreference = 'Stop' }

                    $entry = $null
                    $entryArgs = @()
                    $entryPath = $null
                    if ($hasEntry) {
                        try {
                            $entry = ConvertFrom-Json -InputObject $entryJson -ErrorAction Stop
                            if ($null -ne $entry.transport.args) { $entryArgs = @($entry.transport.args) }
                        } catch { $entry = $null }
                        if ($entryArgs.Count -eq 1 -and $entryArgs[0]) {
                            try { $entryPath = Expand-AgentKitPath $entryArgs[0] }
                            catch { $entryPath = $null }  # A foreign argument may be something other than a path.
                        }
                    }

                    $knownLauncher = $entryPath -match '\\(?:\.agents\\memory|skills\\memory)\\scripts\\claude-mem-mcp\.cjs$'
                    if ($hasEntry -and $entry -isnot [pscustomobject]) { Refuse 'Could not read the existing Codex claude-mem MCP entry.' }
                    elseif (Test-AgentKitSamePath $entryPath $launcher) { Note "ok Codex claude-mem MCP launcher: $launcher" }
                    elseif ($hasEntry -and -not $knownLauncher -and -not $Force) {
                        Note 'Codex has a foreign MCP server named claude-mem (use -Force to replace).'
                    } elseif ($hasEntry -and -not $entry.transport.command) {
                        Refuse 'Cannot replace the existing Codex claude-mem MCP entry because it has no command to restore.'
                    } else {
                        Step 'codex mcp' "Set claude-mem MCP launcher to $launcher" {
                            if ($hasEntry) {
                                $backupStamp = Get-Date -Format 'yyyyMMdd-HHmmss-fffffff'
                                $backup = Join-Path $kit "backups\codex-mcp-claude-mem-$backupStamp.json"
                                Write-AgentKitText $backup $entryJson
                            }
                            $ErrorActionPreference = 'Continue'
                            try {
                                if ($hasEntry) {
                                    & $codex mcp remove claude-mem | Out-Null
                                    if ($LASTEXITCODE -ne 0) { Refuse "codex mcp remove claude-mem failed. Backup: $backup"; return }
                                }
                                & $codex mcp add claude-mem -- node $launcher
                                if ($LASTEXITCODE -ne 0) {
                                    if ($hasEntry) {
                                        $originalCommand = $entry.transport.command
                                        & $codex mcp add claude-mem -- $originalCommand @entryArgs
                                        if ($LASTEXITCODE -eq 0) { Refuse "codex mcp add claude-mem failed. Original command and arguments restored. Backup: $backup" }
                                        else { Refuse "codex mcp add claude-mem failed, and restoring the original entry also failed. Backup: $backup" }
                                    } else { Refuse 'codex mcp add claude-mem failed' }
                                }
                            } finally { $ErrorActionPreference = 'Stop' }
                        }
                    }
                }
            }
            if ($Apps -contains 'agy') {
                $cmem = Get-Command claude-mem -ErrorAction SilentlyContinue
                if (-not $cmem) { Refuse 'claude-mem CLI not found; install hooks yourself: claude-mem antigravity-cli install' }
                else {
                    $ErrorActionPreference = 'Continue'
                    try { $status = (& $cmem.Source antigravity-cli status 2>&1) | Out-String }
                    finally { $ErrorActionPreference = 'Stop' }
                    if ($status -match 'Events:\s*(\d+)\s+of\s+(\d+)\s+mapped' -and
                        [int]$Matches[1] -gt 0 -and [int]$Matches[1] -eq [int]$Matches[2]) {
                        Note 'claude-mem agy hooks already installed'
                    } else {
                        Step 'agy' 'Install claude-mem hooks (claude-mem antigravity-cli install)' {
                            $ErrorActionPreference = 'Continue'
                            try {
                                & $cmem.Source antigravity-cli install
                                if ($LASTEXITCODE -ne 0) { Refuse 'claude-mem antigravity-cli install failed' }
                            } finally { $ErrorActionPreference = 'Stop' }
                        }
                    }
                }
            }
            $cmDir = Expand-AgentKitPath $cfg.memory.claudeMem.dataDir
            $settings = Join-Path $cmDir 'settings.json'
            if (($Apps -contains 'codex') -and (Test-Path -LiteralPath $settings)) {
                $raw = [IO.File]::ReadAllText($settings)
                $rx = '("CLAUDE_MEM_CODEX_TRANSCRIPT_INGESTION"\s*:\s*)"(true|false)"'
                if ($raw -match ($rx -replace '\(true\|false\)', 'true')) { Note 'claude-mem Codex transcript ingestion already on' }
                else {
                    Step $settings 'Enable CLAUDE_MEM_CODEX_TRANSCRIPT_INGESTION (backup kept as settings.json.agent-kit.bak)' {
                        Copy-Item -LiteralPath $settings -Destination "$settings.agent-kit.bak" -Force
                        if ($raw -match $rx) { $new = [regex]::Replace($raw, $rx, '${1}"true"') }
                        else {
                            $obj = $raw | ConvertFrom-Json
                            $obj | Add-Member -NotePropertyName CLAUDE_MEM_CODEX_TRANSCRIPT_INGESTION -NotePropertyValue 'true' -Force
                            $new = $obj | ConvertTo-Json -Depth 20
                        }
                        Write-AgentKitText $settings $new
                        Note 'restart claude-mem for this to apply: npx claude-mem restart'
                    }
                }
            }
            Step $cfgPath 'Set memory.claudeMem.enabled = true' {
                $c = Get-Content -LiteralPath $cfgPath -Raw | ConvertFrom-Json
                if (-not $c.PSObject.Properties['memory']) { $c | Add-Member -NotePropertyName memory -NotePropertyValue ([pscustomobject]@{}) }
                if (-not $c.memory.PSObject.Properties['claudeMem']) { $c.memory | Add-Member -NotePropertyName claudeMem -NotePropertyValue ([pscustomobject]@{}) }
                $c.memory.claudeMem | Add-Member -NotePropertyName enabled -NotePropertyValue $true -Force
                Write-AgentKitText $cfgPath ($c | ConvertTo-Json -Depth 10)
            }
        }
    }
}

$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------- 7. scheduled tasks (optional)
if ($doSchedule) {
    if (-not (Get-Command Register-ScheduledTask -ErrorAction SilentlyContinue)) { Refuse 'ScheduledTasks module not available; skipped scheduling.' }
    else {
        $sc = $cfg.schedule
        $ps = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
        $memScripts = Join-Path $kitCode 'skills\memory\scripts'
        $tasks = @(
            @{ name = "$($sc.taskPrefix)-HealthCheck"; script = 'health-check.ps1'; trigger = { New-ScheduledTaskTrigger -Daily -At $sc.healthCheckTime } },
            @{ name = "$($sc.taskPrefix)-Consolidate"; script = 'consolidate.ps1'; trigger = { New-ScheduledTaskTrigger -Weekly -DaysOfWeek $sc.consolidateDay -At $sc.consolidateTime } }
        )
        foreach ($t in $tasks) {
            $existing = Get-ScheduledTask -TaskName $t.name -ErrorAction SilentlyContinue
            if ($existing -and ($existing.Description -notlike '*agent-kit*') -and -not $Force) { Refuse "Scheduled task $($t.name) exists and is not from agent-kit (use -Force)."; continue }
            Step $t.name 'Register scheduled task' {
                $arg = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$(Join-Path $memScripts $t.script)`" -KitHome `"$kit`""
                $taskAction = New-ScheduledTaskAction -Execute $ps -Argument $arg
                $settingsSet = New-ScheduledTaskSettingsSet -StartWhenAvailable -DontStopIfGoingOnBatteries -AllowStartIfOnBatteries
                Register-ScheduledTask -TaskName $t.name -Action $taskAction -Trigger (& $t.trigger) -Settings $settingsSet `
                    -Description 'agent-kit memory task (remove with uninstall.ps1)' -Force | Out-Null
            }
        }
    }
} else { Note 'scheduled tasks: not registered (enable with install.ps1 -Reconfigure)' }

# ---------------------------------------------------------------- 9. recommended skills
$doRecommended = [bool]$cfg.install.recommendedSkills
if ($ask) {
    $doRecommended = AskYes 'Install recommended skills (caveman, superpowers, humanizer for every app)?' $true
    Step $cfgPath 'Save recommended skills preference' {
        $currentCfg = Get-Content -LiteralPath $cfgPath -Raw | ConvertFrom-Json
        Set-AgentKitConfigValue $currentCfg 'install.recommendedSkills' $doRecommended
        Write-AgentKitText $cfgPath ($currentCfg | ConvertTo-Json -Depth 10)
    }
}
if ($doRecommended) {
    & (Join-Path $repo 'tools\install-skills.ps1') -Tier default -Force:$Force -DryRun:$WhatIfPreference
    if ($LASTEXITCODE -ne 0) { Refuse 'Recommended skills setup failed. Re-run tools\install-skills.ps1 -Tier default to retry.' }
}

# ---------------------------------------------------------------- summary
Write-Host ''
if ($WhatIfPreference) { Write-Host 'Dry run (-WhatIf): nothing was changed.' }
else {
    Write-Host "Done. $($script:done.Count) change(s)."
    $script:done | ForEach-Object { Write-Host "  - $_" }
}
if (-not (Test-AgentKitSamePath $kit $defaultKit)) {
    $userEnv = [Environment]::GetEnvironmentVariable('AGENT_KIT_HOME', 'User')
    if (-not (Test-AgentKitSamePath $userEnv $kit)) {
        Write-Host ''
        Write-Host 'Kit home is not the default. Scripts and scheduled tasks find it on their own, but agents read AGENT_KIT_HOME.'
        if ($canAsk -and (AskYes "Set your user environment variable AGENT_KIT_HOME to $kit now?" $true)) {
            [Environment]::SetEnvironmentVariable('AGENT_KIT_HOME', $kit, 'User')
            Write-Host '  Set. Restart open terminals and apps to pick it up.'
        } else {
            Write-Host '  Set it once with:'
            Write-Host "  [Environment]::SetEnvironmentVariable('AGENT_KIT_HOME', '$kit', 'User')"
        }
    }
}
Write-Host ''
Write-Host 'Next: edit your config and data (never committed to the repo):'
Write-Host "  $cfgPath"
Write-Host "  $(Join-Path $kit 'memory\core.md')"
Write-Host "  $(Join-Path $kit 'orchestrate\roster.md')"
if ($script:refused.Count) {
    Write-Host ''
    Write-Warning "$($script:refused.Count) step(s) refused or failed:"
    $script:refused | ForEach-Object { Write-Warning "  $_" }
    exit 2
}
exit 0
