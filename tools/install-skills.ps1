<#
.SYNOPSIS
  List, install or update third-party skills from config\skills.json.
.EXAMPLE
  .\tools\install-skills.ps1 -List
.EXAMPLE
  .\tools\install-skills.ps1 -List -For web
  Skills a web project must have, or may find useful, and whether each app has them.
.EXAMPLE
  .\tools\install-skills.ps1 -Tier research -DryRun
.EXAMPLE
  .\tools\install-skills.ps1 -Ids viral-content -Project .
.EXAMPLE
  .\tools\install-skills.ps1 -Update
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [switch]$List,
    [string[]]$Ids,
    [ValidateSet('default', 'research', 'design', 'launch', 'video', 'business', 'tools', 'parked')][string]$Tier,
    [ValidateSet('web', 'mobile', 'desktop', 'backend', 'video', 'writing', 'launch')][string]$For,
    [string]$Project,
    [switch]$Update,
    [switch]$Force,
    [switch]$DryRun
)

$ErrorActionPreference = 'Stop'
if ($DryRun) { $WhatIfPreference = $true }
$repo = Split-Path -Parent $PSScriptRoot
if (-not $env:AGENT_KIT_HOME -and (Test-Path -LiteralPath (Join-Path $repo '.git'))) {
    $saved = git -C $repo config --local --get agentkit.home
    if ($saved) { $env:AGENT_KIT_HOME = $saved }
}
Import-Module (Join-Path $repo 'lib\AgentKit.psm1') -Force
$kit = Get-AgentKitHome
$cfg = Get-AgentKitConfig
$vendor = Join-Path $kit 'vendor'
$lockPath = Join-Path $vendor 'vendor.lock.json'
$catalog = Get-Content -LiteralPath (Join-Path $repo 'config\skills.json') -Raw | ConvertFrom-Json
$apps = @('claude', 'codex', 'agy' | Where-Object { Test-AgentKitWorkerEnabled $_ $cfg })
$claude = if ($apps -contains 'claude') { Resolve-AgentKitCli claude $cfg }
$script:refused = @()

function Step([string]$Target, [string]$Action, [scriptblock]$Do) {
    if ($PSCmdlet.ShouldProcess($Target, $Action)) { & $Do }
}
function Note([string]$Message) { Write-Host "  $Message" }
function Refuse([string]$Message) { $script:refused += $Message; Write-Warning $Message }

function Invoke-Tool([string]$Command, [string[]]$Arguments) {
    $ErrorActionPreference = 'Continue'
    $PSNativeCommandUseErrorActionPreference = $false
    $output = ((& $Command @Arguments 2>&1 | ForEach-Object { "$_" }) -join "`n").Trim()
    if ($LASTEXITCODE -ne 0) { throw "$Command $($Arguments -join ' ') failed (exit $LASTEXITCODE): $output" }
    return $output
}

function Get-SkillPaths($Entry) {
    $checkout = Join-Path $vendor $Entry.id
    foreach ($dir in $Entry.skillDirs) {
        if ($dir -ne '.' -and ($dir -notmatch '^\.?[a-zA-Z0-9_-]+(?:/\.?[a-zA-Z0-9_-]+)*$')) {
            throw "Invalid skill directory for $($Entry.id): $dir"
        }
        if ($dir -eq '.') { [pscustomobject]@{ Name = $Entry.id; Source = $checkout } }
        else { [pscustomobject]@{ Name = Split-Path -Leaf $dir; Source = Join-Path $checkout $dir } }
    }
}

function Get-SkillApps($Entry) {
    if ($Entry.scope -eq 'project') { 'claude' }
    elseif ($Entry.method -eq 'skills') { $apps }
    elseif ($Entry.alsoSkills) { $apps | Where-Object { $_ -ne 'claude' } }
}

function Get-SkillsDir([string]$App, $Entry) {
    if ($Entry.scope -eq 'project') { Join-Path $projectPath '.claude\skills' }
    else { Expand-AgentKitPath $cfg.apps.$App.skillsDir }
}

function Test-KitOwnedLink([string]$Target) {
    if ($null -eq $Target) { return $false }
    if (-not $Target -or -not (Test-Path -LiteralPath $Target)) { return $true }
    return [IO.Path]::GetFullPath($Target).StartsWith($vendor + '\', [StringComparison]::OrdinalIgnoreCase)
}

function Test-VendorStub([string]$Destination, [string]$Source) {
    $marker = Join-Path $Destination '.agent-kit'
    return ($null -eq (Get-AgentKitLinkTarget $Destination) -and (Test-Path -LiteralPath $marker -PathType Leaf) -and
        [IO.File]::ReadAllText($marker) -ceq "agent-kit vendor stub`n$Source`n")
}

function Test-SkillInstalled([string]$App, [string]$Destination, [string]$Source) {
    if ($App -ne 'agy') { return (Test-AgentKitSamePath (Get-AgentKitLinkTarget $Destination) $Source) }
    return ((Test-VendorStub $Destination $Source) -and
        (Test-Path -LiteralPath (Join-Path $Destination 'SKILL.md') -PathType Leaf))
}

# For -List: a copy the user installed another way counts as present, so agents do not offer it again.
function Test-SkillPresent([string]$App, [string]$Name, $Entry) {
    return (Test-Path -LiteralPath (Join-Path (Join-Path (Get-SkillsDir $App $Entry) $Name) 'SKILL.md') -PathType Leaf)
}

function Move-ToBackup([string]$Path, [string]$Label) {
    $suffix = (Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + [guid]::NewGuid().ToString('N').Substring(0, 8)
    $backup = Join-Path $kit "backups\$Label-$suffix"
    Step $Path "Move existing skill to $backup (-Force)" {
        New-Item -ItemType Directory -Path (Split-Path -Parent $backup) -Force | Out-Null
        Move-Item -LiteralPath $Path -Destination $backup
    }
}

function Save-VendorLock {
    Step $lockPath 'Write vendor lock' {
        $temp = Join-Path $vendor ([guid]::NewGuid().ToString('N') + '.tmp')
        try {
            Write-AgentKitText $temp (ConvertTo-Json -InputObject @($records.Values | Sort-Object id) -Depth 6)
            if ([IO.File]::Exists($lockPath)) { [IO.File]::Replace($temp, $lockPath, [NullString]::Value) }
            else { [IO.File]::Move($temp, $lockPath) }
        } finally {
            if ([IO.File]::Exists($temp)) { Remove-Item -LiteralPath $temp -Force }
        }
    }
}

function Install-ClaudePlugin($Entry, [string]$Checkout) {
    if (-not $claude) {
        Write-Warning "Claude CLI not found. Skipping plugin $($Entry.pluginId)."
        return
    }
    $plugin = $null
    if (-not $WhatIfPreference) {
        $installedPlugins = Invoke-Tool $claude @('plugin', 'list', '--json') | ConvertFrom-Json
        $plugin = $installedPlugins | Where-Object { $_.id -eq $Entry.pluginId -and $_.scope -eq 'user' } |
            Select-Object -First 1
    }
    if (-not $plugin) {
        Step $Checkout "claude plugin marketplace add ($($Entry.marketplaceName))" {
            $marketplaces = Invoke-Tool $claude @('plugin', 'marketplace', 'list', '--json') | ConvertFrom-Json
            $existing = $marketplaces | Where-Object { $_.name -eq $Entry.marketplaceName } | Select-Object -First 1
            if (-not $existing) {
                # marketplaceSource: a published marketplace (owner/repo) when the plugin is not served from its own repo.
                $source = if ($Entry.marketplaceSource) { $Entry.marketplaceSource } else { $Checkout }
                Note (Invoke-Tool $claude @('plugin', 'marketplace', 'add', $source))
            } elseif (-not ((Test-AgentKitSamePath $existing.path $Checkout) -or
                    ($Entry.marketplaceSource -and $existing.repo -eq $Entry.marketplaceSource) -or
                    $existing.repo -eq ($Entry.repo -replace '^https://github\.com/', '') -or $existing.url -eq $Entry.repo)) {
                throw "Claude marketplace '$($Entry.marketplaceName)' already points to a different source."
            }
        }
        Step $Entry.pluginId 'claude plugin install --scope user' {
            Note (Invoke-Tool $claude @('plugin', 'install', $Entry.pluginId, '--scope', 'user'))
        }
    } else { Note "$($Entry.pluginId) is already installed" }
    if (-not $Entry.enabledByDefault -and (-not $plugin -or $plugin.enabled)) {
        Step $Entry.pluginId 'claude plugin disable --scope user' {
            Note (Invoke-Tool $claude @('plugin', 'disable', $Entry.pluginId, '--scope', 'user'))
        }
    }
}

$projectPath = $null
$excludePath = $null
if ($Project) {
    if (-not (Test-Path -LiteralPath $Project -PathType Container)) { throw "Project folder not found: $Project" }
    $projectPath = (Get-Item -LiteralPath $Project).FullName
}
# powershell -File passes 'a,b' as one string; split it.
if ($Ids) { $Ids = @($Ids | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ }) }
foreach ($id in $Ids) {
    if ($id -notin $catalog.id) { throw "Unknown skill id: $id. Use -List to see the catalog." }
}
$selected = @($catalog | Where-Object { (-not $Ids -or $_.id -in $Ids) -and (-not $Tier -or $_.tier -eq $Tier) })
# 'must' or 'useful' for the -For project type; 'any' applies to every type.
function Get-SkillNeed($Entry) {
    $needs = @($Entry.projects.any, $Entry.projects.$For | Where-Object { $_ })
    if ($needs -contains 'must') { 'must' } elseif ($needs) { 'useful' }
}

if ($For) {
    if (-not $List) { throw 'Use -For with -List, then install what is missing with -Ids.' }
    $selected = @($selected | Where-Object { Get-SkillNeed $_ } | Sort-Object { Get-SkillNeed $_ }, id)
}
if ($List) {
    $plugins = $null
    if ($claude -and -not $WhatIfPreference) {
        try { $plugins = @(Invoke-Tool $claude @('plugin', 'list', '--json') | ConvertFrom-Json | ForEach-Object { $_ }) }
        catch { Write-Warning "Could not list Claude plugins: $_" }
    }
    foreach ($entry in $selected) {
        $status = if ($entry.scope -eq 'project' -and -not $projectPath) { 'check with -Project' }
        elseif ($entry.command) { if (Get-Command $entry.command -ErrorAction SilentlyContinue) { 'yes' } else { 'no' } }
        elseif ($entry.skillNames) {
            $states = foreach ($app in $apps) {
                $missing = @($entry.skillNames | Where-Object { -not (Test-SkillPresent $app $_ $entry) })
                "$app=$(if ($missing.Count) { 'no' } else { 'yes' })"
            }
            $states -join ' '
        }
        else {
            $linkApps = @(Get-SkillApps $entry)
            $states = foreach ($app in $apps) {
                if ($app -eq 'claude' -and $entry.method -eq 'plugin') {
                    $plugin = $plugins | Where-Object { $_.id -eq $entry.pluginId } | Sort-Object enabled -Descending | Select-Object -First 1
                    $state = if ($null -eq $plugins) { 'unknown' } elseif (-not $plugin) { 'no' } elseif ($plugin.enabled) { 'yes' } else { 'disabled' }
                } elseif ($app -in $linkApps) {
                    $missing = @(Get-SkillPaths $entry | Where-Object { -not (Test-SkillPresent $app $_.Name $entry) })
                    $state = if ($missing.Count) { 'no' } else { 'yes' }
                } else { $state = 'n/a' }
                "$app=$state"
            }
            $states -join ' '
        }
        $need = if ($For) { "$(Get-SkillNeed $entry) | " }
        # One plain line per skill: agents read this index instead of the full skill files, and a table would truncate summaries.
        "$($entry.id) | $need$($entry.tier), $($entry.cost), $($entry.method) | installed: $status | $($entry.summary)"
    }
    exit 0
}

if (-not $Ids -and -not $Tier -and -not $Update) { throw 'Select skills with -Ids or -Tier, or use -List.' }
if (-not $selected.Count) { Note 'No skills match the selection.'; exit 0 }
if ($projectPath -and (Test-Path -LiteralPath (Join-Path $projectPath '.git'))) {
    $excludePath = Invoke-Tool git @('-C', $projectPath, 'rev-parse', '--path-format=absolute', '--git-path', 'info/exclude')
}
if ((Get-AgentKitLinkTarget $vendor) -ne $null) { throw "Vendor directory must be a real directory: $vendor" }

$records = @{}
$guard = $null
try {
    if (-not $WhatIfPreference -and ($selected | Where-Object { $_.method -ne 'note' -and
                ($_.scope -ne 'project' -or $projectPath -or $Update) })) {
        New-Item -ItemType Directory -Path $vendor -Force -WhatIf:$false -Confirm:$false | Out-Null
        $guard = [IO.File]::Open((Join-Path $vendor 'install.lock'), 'OpenOrCreate', 'Write', 'None')
    }
    if (Test-Path -LiteralPath $lockPath -PathType Leaf) {
        foreach ($record in (Get-Content -LiteralPath $lockPath -Raw | ConvertFrom-Json)) {
            $records[$record.id] = $record
        }
    }
    foreach ($entry in $selected) {
        try {
            if ($entry.method -eq 'note') { Note $entry.hint; continue }
            if ($entry.id -notmatch '^[a-z0-9]+(?:-[a-z0-9]+)*$') { throw "Invalid catalog id: $($entry.id)" }
            if (-not $WhatIfPreference -and $entry.repo -notmatch '^https://github\.com/[\w.-]+/[\w.-]+$') {
                throw "Expected an HTTPS GitHub repo for $($entry.id)."
            }
            $checkout = Join-Path $vendor $entry.id
            if ((Get-AgentKitLinkTarget $checkout) -ne $null) { throw "Vendor checkout must be a real directory: $checkout" }
            $exists = Test-Path -LiteralPath $checkout
            if ($entry.scope -eq 'project' -and -not $projectPath -and (-not $Update -or -not $exists)) {
                if ($Ids -and -not $Update) { Refuse "$($entry.id) requires -Project <dir>." }
                else { Note "$($entry.id) requires -Project <dir> to install." }
                continue
            }
            if ($Update -and -not $exists) { Note "Skip $($entry.id): no checkout to update"; continue }
            $record = $records[$entry.id]
            if ($exists) {
                $gitRoot = Invoke-Tool git @('-C', $checkout, 'rev-parse', '--show-toplevel')
                $origin = Invoke-Tool git @('-C', $checkout, 'config', '--local', '--get', 'remote.origin.url')
                if (-not (Test-AgentKitSamePath $gitRoot $checkout) -or (($origin -replace '\.git/?$', '').TrimEnd('/') -ne ($entry.repo -replace '\.git/?$', '').TrimEnd('/'))) {
                    throw "Existing vendor checkout has a different root or origin: $checkout"
                }
                Note "Reuse $checkout"
                if ($Update) {
                    $old = Invoke-Tool git @('-C', $checkout, 'rev-parse', '--short', 'HEAD')
                    Step $checkout "git pull --ff-only (from $old)" {
                        Note (Invoke-Tool git @('-c', 'core.hooksPath=/dev/null', '-C', $checkout, 'pull', '--ff-only', '--no-recurse-submodules'))
                        $new = Invoke-Tool git @('-C', $checkout, 'rev-parse', '--short', 'HEAD')
                        Note "$($entry.id): $old -> $new"
                    }
                }
            } else {
                Note "Repository: $($entry.repo)"
                Note 'Read third-party skills and their scripts before use.'
                Step $checkout "git clone --depth 1 $($entry.repo)" {
                    Note (Invoke-Tool git @('-c', 'core.hooksPath=/dev/null', 'clone', '--depth', '1', '--no-recurse-submodules', '--', $entry.repo, $checkout))
                }
            }
            $sha = if (Test-Path -LiteralPath $checkout -PathType Container) {
                Invoke-Tool git @('-C', $checkout, 'rev-parse', 'HEAD')
            }
            if (-not $record -or $record.repo -ne $entry.repo -or $record.sha -ne $sha) {
                $record = [pscustomobject]@{
                    id = $entry.id
                    repo = $entry.repo
                    sha = $sha
                    installedAt = if ($record.installedAt) { $record.installedAt } else { [DateTime]::UtcNow.ToString('o') }
                    links = @($record.links | Where-Object { $_ })
                }
                $records[$entry.id] = $record
                Save-VendorLock
            }
            if ($Update) { continue }
            if ($entry.method -eq 'plugin' -and $apps -contains 'claude') { Install-ClaudePlugin $entry $checkout }
            foreach ($app in Get-SkillApps $entry) {
                $skillsDir = Get-SkillsDir $app $entry
                foreach ($skill in Get-SkillPaths $entry) {
                    $dst = Join-Path $skillsDir $skill.Name
                    $target = Get-AgentKitLinkTarget $dst
                    $skillMd = Join-Path $skill.Source 'SKILL.md'
                    $frontmatter = $null
                    if (-not $WhatIfPreference -or (Test-Path -LiteralPath $checkout)) {
                        if (-not (Test-Path -LiteralPath $skillMd -PathType Leaf)) { throw "Missing skill file: $skillMd" }
                        if ($app -eq 'agy') {
                            $match = [regex]::Match([IO.File]::ReadAllText($skillMd), '(?s)^---\r?\n(.*?)\r?\n---')
                            if (-not $match.Success) { throw "No frontmatter in $skillMd" }
                            $frontmatter = $match.Groups[1].Value
                        }
                    }
                    $stub = "---`n$frontmatter`n---`n`n# $($skill.Name) (pointer)`n`nGenerated by agent-kit tools/install-skills.ps1. agy does not follow folder junctions, so this is a stub.`n`nRead and follow ``$skillMd``. Its scripts are in the same folder. Do not edit this stub; re-run tools/install-skills.ps1 to regenerate it.`n"
                    $installed = Test-SkillInstalled $app $dst $skill.Source
                    $ownedStub = $app -eq 'agy' -and (Test-VendorStub $dst $skill.Source)
                    if ($installed -and $ownedStub) { $installed = [IO.File]::ReadAllText((Join-Path $dst 'SKILL.md')) -ceq $stub }
                    if (-not $installed -and -not $ownedStub -and ($null -ne $target -or (Test-Path -LiteralPath $dst))) {
                        if ((Test-KitOwnedLink $target) -or ($Force -and $null -ne $target)) {
                            Step $dst 'Remove existing junction (target untouched)' { Remove-AgentKitJunction $dst }
                        } elseif ($Force) { Move-ToBackup $dst "$app-skill-$($skill.Name)" }
                        else { Refuse "$dst exists. Re-run with -Force to replace it."; continue }
                    }
                    if (-not ($record.links | Where-Object { $_.path -eq $dst -and $_.target -eq $skill.Source })) {
                        $record.links += [pscustomobject]@{ path = $dst; target = $skill.Source; app = $app }
                        Save-VendorLock
                    }
                    if ($entry.scope -eq 'project' -and $excludePath) {
                        $line = "/.claude/skills/$($skill.Name)"
                        $lines = if (Test-Path -LiteralPath $excludePath) { Get-Content -LiteralPath $excludePath }
                        if ($line -cnotin $lines) {
                            Step $excludePath "Add $line" {
                                $text = if ([IO.File]::Exists($excludePath)) { [IO.File]::ReadAllText($excludePath) } else { '' }
                                $separator = if ($text -and -not $text.EndsWith("`n")) { "`n" } else { '' }
                                Write-AgentKitText $excludePath "$text$separator$line`n"
                            }
                        }
                    }
                    if ($installed) { Note "$dst is already installed" }
                    elseif ($app -eq 'agy') {
                        Step $dst "Write agy pointer stub -> $skillMd" {
                            Write-AgentKitText (Join-Path $dst '.agent-kit') "agent-kit vendor stub`n$($skill.Source)`n"
                            Write-AgentKitText (Join-Path $dst 'SKILL.md') $stub
                        }
                    } else {
                        Step $dst "Create junction -> $($skill.Source)" { New-AgentKitJunction $dst $skill.Source }
                    }
                }
            }
        } catch { Refuse "$($entry.id): $_" }
    }
} finally {
    if ($guard) { $guard.Dispose() }
}
if ($WhatIfPreference) { Note 'Dry run: nothing was changed.' }
if ($script:refused.Count) { exit 2 }
exit 0
