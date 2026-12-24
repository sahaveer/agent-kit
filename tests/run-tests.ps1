# Offline regression suite. Run from Windows PowerShell 5.1 or PowerShell 7.
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
Import-Module (Join-Path $repo 'lib\AgentKit.psm1') -Force

$powershell = (Get-Process -Id $PID).Path
$node = (Get-Command node.exe -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
$git = (Get-Command git.exe -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
$tempParent = Join-Path $repo '.test-tmp'
$stamp = "$(Get-Date -Format 'yyyyMMdd-HHmmss')-$([guid]::NewGuid().ToString('N').Substring(0, 8))"
$root = Join-Path $tempParent $stamp
$source = Join-Path $root 'source'
$shims = Join-Path $root 'shims'
$envNames = 'USERPROFILE', 'HOME', 'APPDATA', 'LOCALAPPDATA', 'AGENT_KIT_HOME', 'PATH', 'PATHEXT', 'CLAUDE_MEM_PLUGIN_DIR', 'NODE_OPTIONS',
    'AGENT_KIT_TEST_CASE', 'AGENT_KIT_TEST_NODE', 'AGENT_KIT_TEST_LAUNCHER', 'AGENT_KIT_TEST_GIT'
$savedEnv = @{}
foreach ($name in $envNames) { $savedEnv[$name] = [Environment]::GetEnvironmentVariable($name, 'Process') }
$failed = 0
$caseNumber = 0

function Assert([bool]$Condition, [string]$Message) {
    if (-not $Condition) { throw $Message }
}

function Invoke-Script([string]$Script, [string[]]$Options = @()) {
    $path = Join-Path $source $Script
    $start = New-Object System.Diagnostics.ProcessStartInfo
    $start.FileName = $powershell
    $start.Arguments = '-NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' + $path + '" ' + ($Options -join ' ')
    $start.WorkingDirectory = $source
    $start.UseShellExecute = $false
    $start.RedirectStandardInput = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $child = [Diagnostics.Process]::Start($start)
    try {
        $child.StandardInput.Close()
        $stdout = $child.StandardOutput.ReadToEndAsync()
        $stderr = $child.StandardError.ReadToEndAsync()
        if (-not $child.WaitForExit(60000)) {
            $child.Kill()
            $child.WaitForExit()
            throw "$Script timed out"
        }
        [pscustomobject]@{ Code = $child.ExitCode; Output = $stdout.Result + $stderr.Result }
    } finally { $child.Dispose() }
}

function Assert-Exit($Result, [int]$Expected) {
    Assert ($Result.Code -eq $Expected) "Expected exit $Expected, got $($Result.Code): $($Result.Output)"
}

function Invoke-Install([string]$App, [string[]]$Options = @()) {
    Invoke-Script 'install.ps1' (@('-NoSchedule', '-Unattended', '-Apps', $App) + $Options)
}

function Get-Calls {
    $log = Join-Path $env:AGENT_KIT_TEST_CASE 'calls.log'
    if (Test-Path -LiteralPath $log) { Get-Content -LiteralPath $log }
}

function Assert-Calls([string[]]$Expected) {
    $actual = @((Get-Calls) -replace '"', '')
    Assert (($actual -join [char]10) -ceq ($Expected -join [char]10)) "Unexpected CLI calls: $($actual -join ' | ')"
}

function Set-McpEntry([string]$Command, [string[]]$Arguments) {
    $json = @{
        name = 'claude-mem'
        enabled = $true
        transport = @{ type = 'stdio'; command = $Command; args = $Arguments; env = $null }
    } | ConvertTo-Json -Depth 5
    Write-AgentKitText (Join-Path $env:AGENT_KIT_TEST_CASE 'entry.json') $json
}

function Invoke-Test([string]$Name, [scriptblock]$Body) {
    $script:caseNumber++
    $env:AGENT_KIT_TEST_CASE = Join-Path $root "case-$script:caseNumber"
    $env:USERPROFILE = Join-Path $env:AGENT_KIT_TEST_CASE 'home'
    $env:HOME = $env:USERPROFILE
    $env:APPDATA = Join-Path $env:USERPROFILE 'AppData\Roaming'
    $env:LOCALAPPDATA = Join-Path $env:USERPROFILE 'AppData\Local'
    $env:AGENT_KIT_HOME = Join-Path $env:USERPROFILE '.agents'
    $env:AGENT_KIT_TEST_LAUNCHER = Join-Path $env:AGENT_KIT_HOME 'kit\skills\memory\scripts\claude-mem-mcp.cjs'
    try {
        New-Item -ItemType Directory -Path $env:USERPROFILE | Out-Null
        & $Body
        Write-Host "PASS $Name"
    } catch {
        $script:failed++
        Write-Host "FAIL $Name"
        Write-Host $_
    }
}

function Remove-TestDirectory([string]$Path) {
    foreach ($item in Get-ChildItem -LiteralPath $Path -Force) {
        if ($item.PSIsContainer) {
            if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { Remove-AgentKitJunction $item.FullName }
            else { Remove-TestDirectory $item.FullName }
        } else { Remove-Item -LiteralPath $item.FullName -Force }
    }
    Remove-Item -LiteralPath $Path -Force
}

$created = $false
try {
    if (-not (Test-Path -LiteralPath $tempParent)) { New-Item -ItemType Directory -Path $tempParent | Out-Null }
    $parent = Get-Item -LiteralPath $tempParent -Force
    Assert (-not ($parent.Attributes -band [IO.FileAttributes]::ReparsePoint)) 'Test parent must be a real directory.'
    New-Item -ItemType Directory -Path $root | Out-Null
    $created = $true
    New-Item -ItemType Directory -Path $source, $shims | Out-Null
    foreach ($entry in 'install.ps1', 'uninstall.ps1', 'config', 'lib', 'skills', 'templates') {
        Copy-Item -LiteralPath (Join-Path $repo $entry) -Destination $source -Recurse
    }
    New-Item -ItemType Directory -Path (Join-Path $source 'tools') | Out-Null
    Copy-Item -LiteralPath (Join-Path $repo 'tools\install-skills.ps1') -Destination (Join-Path $source 'tools')
    # The disposable source has no .git, so install and uninstall cannot write Git config.
    $env:CLAUDE_MEM_PLUGIN_DIR = Join-Path $root 'plugin'
    Write-AgentKitText (Join-Path $env:CLAUDE_MEM_PLUGIN_DIR '1.0.0\scripts\mcp-server.cjs') ''
    $env:AGENT_KIT_TEST_NODE = $node
    $env:AGENT_KIT_TEST_GIT = $git
    Remove-Item Env:NODE_OPTIONS -ErrorAction SilentlyContinue
    $env:PATH = "$shims;$(Join-Path $env:SystemRoot 'System32')"
    $env:PATHEXT = '.COM;.EXE;.BAT;.CMD'

    Write-AgentKitText (Join-Path $shims 'git.cmd') @'
@echo off
>>"%AGENT_KIT_TEST_CASE%\git.log" echo git %*
if "%~1" neq "-C" exit /b 9
if "%~3" neq "rev-parse" exit /b 9
"%AGENT_KIT_TEST_GIT%" %*
exit /b %errorlevel%
'@

    Write-AgentKitText (Join-Path $shims 'node.cmd') @'
@echo off
>>"%AGENT_KIT_TEST_CASE%\node.log" echo node %*
"%AGENT_KIT_TEST_NODE%" %*
exit /b %errorlevel%
'@
    Write-AgentKitText (Join-Path $shims 'codex.cmd') @'
@echo off
>>"%AGENT_KIT_TEST_CASE%\calls.log" echo codex %*
if "%~1" neq "mcp" exit /b 9
if "%~3" neq "claude-mem" exit /b 9
if "%~2"=="get" goto get
if "%~2"=="remove" goto remove
if "%~2"=="add" goto add
exit /b 9
:get
if "%~4" neq "--json" exit /b 9
if not exist "%AGENT_KIT_TEST_CASE%\entry.json" (
    >&2 echo No MCP entry
    exit /b 1
)
type "%AGENT_KIT_TEST_CASE%\entry.json"
exit /b 0
:remove
if not exist "%AGENT_KIT_TEST_CASE%\entry.json" exit /b 9
del "%AGENT_KIT_TEST_CASE%\entry.json"
exit /b %errorlevel%
:add
if "%~4" neq "--" exit /b 9
if "%~5"=="original-command" if "%~8" neq "two words" exit /b 9
if exist "%AGENT_KIT_TEST_CASE%\fail-add" if /i "%~6"=="%AGENT_KIT_TEST_LAUNCHER%" (
    >&2 echo Simulated add failure
    exit /b 1
)
exit /b 0
'@
    $cmemShim = Join-Path $shims 'claude-mem.cmd'
    Write-AgentKitText $cmemShim @'
@echo off
>>"%AGENT_KIT_TEST_CASE%\calls.log" echo claude-mem %*
if "%~1" neq "antigravity-cli" exit /b 9
if "%~2"=="install" exit /b 0
if "%~2" neq "status" exit /b 9
type "%AGENT_KIT_TEST_CASE%\hooks.txt"
exit /b %errorlevel%
'@
    Write-AgentKitText (Join-Path $shims 'npx.cmd') @'
@echo off
>>"%AGENT_KIT_TEST_CASE%\calls.log" echo npx %*
exit /b 9
'@
    Write-AgentKitText (Join-Path $shims 'claude.cmd') @'
@echo off
>>"%AGENT_KIT_TEST_CASE%\calls.log" echo claude %*
>"%AGENT_KIT_HOME%\memory\core.md" echo partial worker edit
>&2 echo Simulated worker failure
exit /b 1
'@
    Write-AgentKitText (Join-Path $shims 'python.cmd') @'
@echo off
>>"%AGENT_KIT_TEST_CASE%\calls.log" echo python %*
if exist "%AGENT_KIT_TEST_CASE%\stats.txt" type "%AGENT_KIT_TEST_CASE%\stats.txt"
exit /b 0
'@
    # Uninstall has no -NoSchedule switch. Shadow its scheduled-task query in the child session.
    Write-AgentKitText (Join-Path $shims 'Get-ScheduledTask.ps1') @'
param([string]$TaskName)
Add-Content -LiteralPath (Join-Path $env:AGENT_KIT_TEST_CASE 'schedule.log') -Value $TaskName
'@
    Write-AgentKitText (Join-Path $shims 'Unregister-ScheduledTask.ps1') "throw 'Unexpected scheduled-task change'"

    $get = 'codex mcp get claude-mem --json'
    $remove = 'codex mcp remove claude-mem'
    $legacy = '~\.agents\memory\scripts\claude-mem-mcp.cjs'
    $foreign = 'C:\other\server.js'
    $connect = @('-ConnectClaudeMem')

    Invoke-Test 'F1 missing entry adds the kit launcher' {
        Assert-Exit (Invoke-Install codex $connect) 0
        Assert-Calls @($get, "codex mcp add claude-mem -- node $env:AGENT_KIT_TEST_LAUNCHER")
    }
    Invoke-Test 'F1 legacy launcher migrates with backup' {
        Set-McpEntry node @($legacy)
        $before = Get-Content -LiteralPath (Join-Path $env:AGENT_KIT_TEST_CASE 'entry.json') -Raw
        Assert-Exit (Invoke-Install codex $connect) 0
        Assert-Calls @($get, $remove, "codex mcp add claude-mem -- node $env:AGENT_KIT_TEST_LAUNCHER")
        $backup = @(Get-ChildItem (Join-Path $env:AGENT_KIT_HOME 'backups') -Filter 'codex-mcp-claude-mem-*.json')
        Assert ($backup.Count -eq 1) 'Expected one MCP backup'
        Assert ((Get-Content -LiteralPath $backup[0].FullName -Raw) -ceq $before) 'Backup differs from the original entry'
    }
    Invoke-Test 'F1 current launcher is unchanged' {
        $current = $env:AGENT_KIT_TEST_LAUNCHER.ToUpperInvariant() -replace '\\scripts\\', '\scripts\.\'
        Set-McpEntry node @($current)
        Assert-Exit (Invoke-Install codex $connect) 0
        Assert-Calls @($get)
    }
    Invoke-Test 'F1 foreign entry requires Force and honors WhatIf' {
        Set-McpEntry node @($foreign)
        Assert-Exit (Invoke-Install codex $connect) 0
        Assert-Exit (Invoke-Install codex ($connect + '-Force' + '-WhatIf')) 0
        Assert-Calls @($get, $get)
        Assert (-not (Get-ChildItem (Join-Path $env:AGENT_KIT_HOME 'backups') -Filter 'codex-mcp-*.json')) 'Dry run wrote a backup'
        Assert-Exit (Invoke-Install codex ($connect + '-Force')) 0
        Assert-Calls @($get, $get, $get, $remove, "codex mcp add claude-mem -- node $env:AGENT_KIT_TEST_LAUNCHER")
    }
    Invoke-Test 'F1 failed add restores original command and arguments' {
        Set-McpEntry 'original-command' @($foreign, '--flag', 'two words')
        Write-AgentKitText (Join-Path $env:AGENT_KIT_TEST_CASE 'fail-add') ''
        $result = Invoke-Install codex ($connect + '-Force')
        Assert-Exit $result 2
        Assert-Calls @($get, $remove, "codex mcp add claude-mem -- node $env:AGENT_KIT_TEST_LAUNCHER",
            "codex mcp add claude-mem -- original-command $foreign --flag two words")
        Assert ($result.Output -match 'Original command and arguments restored') 'Missing rollback message'
    }
    Invoke-Test 'F2 agy complete, partial, and missing CLI cases' {
        $hooks = Join-Path $env:AGENT_KIT_TEST_CASE 'hooks.txt'
        $log = Join-Path $env:AGENT_KIT_TEST_CASE 'calls.log'
        $status = 'claude-mem antigravity-cli status'
        Write-AgentKitText $hooks 'Events: 5 of 5 mapped'
        $result = Invoke-Install agy $connect
        Assert-Exit $result 0
        Assert ($result.Output -match 'already installed') 'Missing already-installed message'
        Assert-Calls @($status)
        Write-AgentKitText $log ''
        Write-AgentKitText $hooks 'Events: 3 of 5 mapped'
        Assert-Exit (Invoke-Install agy $connect) 0
        Assert-Calls @($status, 'claude-mem antigravity-cli install')
        Write-AgentKitText $log ''
        Rename-Item -LiteralPath $cmemShim -NewName 'claude-mem.disabled'
        try {
            Assert (-not (Get-Command claude-mem -ErrorAction SilentlyContinue)) 'claude-mem must be absent from the isolated PATH'
            $result = Invoke-Install agy $connect
            Assert-Exit $result 2
            Assert ($result.Output -match 'install hooks yourself: claude-mem antigravity-cli install') 'Missing manual-install message'
            Assert-Calls @()
        } finally { Rename-Item -LiteralPath (Join-Path $shims 'claude-mem.disabled') -NewName 'claude-mem.cmd' }
    }
    Invoke-Test 'F4 failed consolidation restores core memory' {
        $core = Join-Path $env:AGENT_KIT_HOME 'memory\core.md'
        $before = @('# Core memory', '', 'Memory health: OK', '', '## Test', '- Keep this.', '') -join [char]10
        Write-AgentKitText $core $before
        Write-AgentKitText (Join-Path $env:AGENT_KIT_HOME 'config.json') '{"memory":{"consolidationOrder":["claude"]}}'
        Write-AgentKitText (Join-Path $env:AGENT_KIT_HOME 'orchestrate\learnings.md') 'Recent test learning'
        Assert-Exit (Invoke-Script 'skills\memory\scripts\consolidate.ps1') 1
        Assert ((Get-Calls) -match '^claude -p ') 'The fake Claude worker did not run'
        Assert ([IO.File]::ReadAllText($core) -ceq $before) 'core.md did not match its pre-run content'
        $log = Get-Content (Join-Path $env:AGENT_KIT_HOME 'memory\logs\consolidate-*.log') -Raw
        Assert ($log -match 'core.md restored from backup' -and $log -match 'RESULT: FAIL') 'Missing restore or failure log'
    }
    Invoke-Test 'F5 empty, invalid, and incomplete stats report a problem' {
        $core = Join-Path $env:AGENT_KIT_HOME 'memory\core.md'
        Write-AgentKitText $core ('Memory health: OK' + [char]10)
        Write-AgentKitText (Join-Path $env:AGENT_KIT_HOME 'config.json') '{"memory":{"python":"python.cmd","claudeMem":{"enabled":true}}}'
        Write-AgentKitText (Join-Path $env:USERPROFILE '.claude-mem\observer-health.json') '{"consecutiveFailures":0}'
        Write-AgentKitText (Join-Path $env:USERPROFILE '.claude-mem\claude-mem.db') ''
        foreach ($stats in '', 'not JSON', '{"newest_session":123}', '{"now":123}') {
            Write-AgentKitText (Join-Path $env:AGENT_KIT_TEST_CASE 'stats.txt') $stats
            Assert-Exit (Invoke-Script 'skills\memory\scripts\health-check.ps1') 0
            $health = [IO.File]::ReadAllText($core)
            if ($stats -eq '{"now":123}') {
                Assert ($health -match '^Memory health: OK') 'Valid stats did not report OK'
            } else {
                Assert ($health -match '^Memory health: PROBLEM .*claude-mem stats probe failed \(check memory.python\)') "Missing probe problem for '$stats': $health"
            }
        }
        Assert (@((Get-Calls) -match '^python .* --stats$').Count -eq 4) 'Expected four stats probe calls'
    }
    Invoke-Test 'Recommended skills catalog fields and methods' {
        $entries = Get-Content -LiteralPath (Join-Path $source 'config\skills.json') -Raw | ConvertFrom-Json
        Assert ($entries.Count -eq 15) 'Expected the fifteen catalog entries'
        Assert (@($entries.id | Sort-Object -Unique).Count -eq $entries.Count) 'Duplicate catalog id'
        foreach ($entry in $entries) {
            foreach ($field in 'id', 'name', 'summary', 'repo', 'license', 'cost', 'tier', 'method', 'scope') {
                Assert ($entry.$field -is [string] -and $entry.$field.Trim()) "Missing $field in $($entry.id)"
            }
            foreach ($project in $entry.projects.PSObject.Properties) {
                Assert ($project.Name -in 'any', 'web', 'mobile', 'desktop', 'backend', 'video', 'writing', 'launch' -and
                    $project.Value -in 'must', 'useful') "Invalid project mapping for $($entry.id)"
            }
            Assert ($entry.summary.Length -le 120) "Summary too long for $($entry.id)"
            Assert ($entry.id -match '^[a-z0-9]+(?:-[a-z0-9]+)*$') "Invalid id: $($entry.id)"
            Assert ($entry.repo -match '^https://github\.com/[\w.-]+/[\w.-]+$') "Invalid repo for $($entry.id)"
            Assert ($entry.cost -in 'free', 'free-limited', 'paid') "Invalid cost for $($entry.id)"
            Assert ($entry.tier -in 'default', 'research', 'design', 'launch', 'video', 'business', 'tools', 'parked') "Invalid tier for $($entry.id)"
            Assert ($entry.scope -in 'user', 'project') "Invalid scope for $($entry.id)"
            switch ($entry.method) {
                note { Assert ($entry.hint -is [string] -and $entry.hint.Trim()) "Missing hint for $($entry.id)" }
                skills { Assert ($entry.skillDirs -is [array] -and $entry.skillDirs.Count) "Missing skillDirs for $($entry.id)" }
                plugin {
                    Assert ($entry.marketplaceName -and $entry.pluginId -match '^[\w-]+@[\w-]+$' -and
                        ($entry.pluginId -split '@')[1] -eq $entry.marketplaceName) "Invalid plugin name for $($entry.id)"
                    Assert ($entry.enabledByDefault -is [bool] -and $entry.alsoSkills -is [bool]) "Missing plugin flags for $($entry.id)"
                    Assert ($entry.skillDirs -is [array] -and (-not $entry.alsoSkills -or $entry.skillDirs.Count)) "Invalid plugin skillDirs for $($entry.id)"
                }
                default { throw "Invalid method for $($entry.id)" }
            }
        }
        Assert (($entries | Where-Object id -eq 'last30days').method -eq 'skills') 'last30days must install without the plugin'
    }
    Invoke-Test 'Skill list shows a one-line summary per skill' {
        Write-AgentKitText (Join-Path $env:AGENT_KIT_HOME 'config.json') '{"workers":{"claude":{"enabled":false}}}'
        $result = Invoke-Script 'tools\install-skills.ps1' @('-List')
        Assert-Exit $result 0
        $entries = Get-Content -LiteralPath (Join-Path $source 'config\skills.json') -Raw | ConvertFrom-Json
        foreach ($entry in $entries) {
            Assert ($result.Output -match "(?m)^$([regex]::Escape($entry.id)) \| .*$([regex]::Escape($entry.summary))\r?$") "No full summary line for $($entry.id)"
        }
    }
    Invoke-Test 'Project type list shows needed skills and what each app is missing' {
        Write-AgentKitText (Join-Path $env:AGENT_KIT_HOME 'config.json') '{"workers":{"claude":{"enabled":false}}}'
        $script = 'tools\install-skills.ps1'
        $web = Invoke-Script $script @('-List', '-For', 'web')
        Assert-Exit $web 0
        foreach ($id in 'grill-me', 'superpowers', 'impeccable') {
            Assert ($web.Output -match "(?m)^$id \| must \| .*installed: codex=no agy=no") "$id is not listed as a missing must-have for web"
        }
        Assert ($web.Output -match '(?m)^claude-seo \| useful' -and $web.Output -notmatch '(?m)^material-3 ') 'Wrong web set'
        Assert ($web.Output.IndexOf('| useful |') -gt $web.Output.LastIndexOf('| must |')) 'Must-have skills are not first'
        $mobile = Invoke-Script $script @('-List', '-For', 'mobile')
        Assert ($mobile.Output -match '(?m)^material-3 \| must' -and $mobile.Output -match '(?m)^grill-me \| must' -and
            $mobile.Output -notmatch '(?m)^impeccable ') 'Wrong mobile set'
        foreach ($name in 'grill-me', 'grilling') {
            $target = Join-Path $env:AGENT_KIT_HOME "vendor\grill-me\skills\productivity\$name"
            Write-AgentKitText (Join-Path $target 'SKILL.md') '# Skill'
            New-AgentKitJunction (Join-Path $env:USERPROFILE ".codex\skills\$name") $target
            $after = Invoke-Script $script @('-List', '-For', 'backend')
            $expected = if ($name -eq 'grilling') { 'yes' } else { 'no' }
            Assert ($after.Output -match "(?m)^grill-me \| must \| .*codex=$expected agy=no") "Wrong status after linking $name"
        }
        Assert ($web.Output -match '(?m)^skillspector \| useful \| .*installed: (yes|no) \|' -and $web.Output -match '(?m)^graphify \| useful \| .*codex=no agy=no') 'Tool entries do not show their status'
        Write-AgentKitText (Join-Path $env:USERPROFILE '.codex\skills\graphify\SKILL.md') '# Skill'
        Write-AgentKitText (Join-Path $env:USERPROFILE '.codex\skills\archify\SKILL.md') '# Skill'
        Write-AgentKitText (Join-Path $env:USERPROFILE '.codex\skills\archify-pr\SKILL.md') '# Skill'
        $own = Invoke-Script $script @('-List', '-For', 'backend')
        foreach ($id in 'graphify', 'archify') { Assert ($own.Output -match "(?m)^$id \| useful \| .*codex=yes agy=no") "$id installed another way is offered again" }
        $hint = Invoke-Script $script @('-Ids', 'skillspector,graphify')
        Assert-Exit $hint 0
        Assert ($hint.Output -match 'uv tool install --python 3\.13 skillspector' -and $hint.Output -match 'uv tool install graphifyy') 'Tool entries do not print install commands'
        $guide = [IO.File]::ReadAllText((Join-Path $source 'skills\orchestrate\references\project-start.md'))
        Assert ($guide -match 'Never install, enable or download anything before the user says yes') 'Project start no longer asks before installing'
        $plan = Invoke-Script $script @('-Ids', 'impeccable', '-DryRun')
        Assert-Exit $plan 0
        Assert ($plan.Output.Contains('impeccable\.agents\skills\impeccable')) 'Impeccable skill folder was not accepted'
        Assert ((Invoke-Script $script @('-For', 'web')).Code -ne 0) '-For without -List must fail'
    }
    Invoke-Test 'Model routes follow all seven video phases and explicit choices' {
        $route = Join-Path $source 'skills/orchestrate/scripts/route.ps1'
        foreach ($i in 1..7) {
            $expected = if ($i -in 6,7) { 'haiku' } else { 'sonnet' }
            $lead = & $route -Lead claude -VideoPhase "P$i" | Where-Object role -eq lead
            Assert ($lead.model -eq $expected -and $lead.effort -eq 'medium') "Wrong P$i route"
        }
        $lead = & $route -Lead claude -VideoPhase P7 -Complexity complex | Where-Object role -eq lead
        Assert ($lead.model -eq 'opus') 'Complexity override lost'
        $lead = & $route -Lead codex -Complexity complex -PinnedModel fixed -Unavailable claude,agy
        Assert (@($lead).Count -eq 1 -and $lead.model -eq 'fixed') 'Pin or exclusion lost'
    }

    Invoke-Test 'Codex runner closes stdin when the caller leaves it open' {
        $runner = [IO.File]::ReadAllText((Join-Path $source 'skills/orchestrate/scripts/run-codex.ps1'))
        Assert ($runner -match '@\(\) \| & \$cli @codexArgs') 'Codex runner can hang on open stdin'
    }
    Invoke-Test 'Plans become tickets with owner, model and check' {
        $skill = [IO.File]::ReadAllText((Join-Path $source 'skills/orchestrate/SKILL.md'))
        $handoff = [IO.File]::ReadAllText((Join-Path $source 'templates/HANDOFF.md'))
        $header = '| ID | Outcome | Owner | Model / effort | Files | Needs | Done means | Status | Run folder |'
        Assert ($skill.Contains($header) -and $handoff.Contains($header)) 'Ticket table differs between skill and template'
        Assert ($skill -match 'Only the lead sets `done`' -and $skill -match '### When the user changes something') 'Ticket check or change rule missing'
    }

    Invoke-Test 'Codex steps down and Gemini uses embedded medium' {
        $route = Join-Path $source 'skills/orchestrate/scripts/route.ps1'
        foreach ($tier in 'complex','standard','routine') {
            $lead = & $route -Lead codex -Complexity $tier | Where-Object role -eq lead
            $expected = @{routine='gpt-6-luna';standard='gpt-6.2-sol';complex='gpt-6.2-astra'}[$tier]
            Assert ($lead.model -eq $expected -and $lead.effort -eq 'medium') "Wrong Codex $tier"
            $lead = & $route -Lead agy -Complexity $tier | Where-Object role -eq lead
            Assert ($lead.model -like '*-medium' -and $lead.effort -eq 'embedded') "Wrong Gemini $tier"
        }
    }

    Invoke-Test 'Global rules stay short, match across apps and point to on-demand detail' {
        $blocks = foreach ($app in 'claude', 'codex', 'agy') {
            Assert-Exit (Invoke-Install $app) 0
            $file = @{ claude = '.claude\CLAUDE.md'; codex = '.codex\AGENTS.md'; agy = '.gemini\config\GEMINI.md' }[$app]
            $text = [IO.File]::ReadAllText((Join-Path $env:USERPROFILE $file))
            $block = [regex]::Match($text, '(?s)<!-- agent-kit:begin -->.*<!-- agent-kit:end -->').Value
            Assert ($block.Contains('automatically use') -and $block.Contains('medium effort') -and $block.Contains('Assigned workers never delegate')) "$app missing automatic routing"
            Assert ($block.Length -gt 0 -and $block.Length -lt 2400) "$app rules block is $($block.Length) characters; move detail into a skill"
            [regex]::Match($block, '(?s)## Project requirements.*?(?=\r?\n\r?\n)').Value
            Assert ($block -match 'Use progressive disclosure' -and $block -match 'docs/REQUIREMENTS\.md' -and $block -match 'past fixes' -and $block -match 'Never install without a yes' -and $block -match 'ExecutionPolicy Bypass -File "\$HOME/' -and $block -match 'load the `app-design` skill in the first message') "$app rules block lost a rule"
        }
        Assert (@($blocks | Sort-Object -Unique).Count -eq 1 -and $blocks[0]) 'Requirements rules differ between apps'
        $skill = Join-Path $source 'skills\orchestrate'
        $body = [IO.File]::ReadAllText((Join-Path $skill 'SKILL.md'))
        foreach ($name in 'project-start', 'requirements', 'features') {
            Assert ($body.Contains("references/$name.md") -and (Test-Path -LiteralPath (Join-Path $skill "references\$name.md"))) "Missing reference: $name"
        }
    }
    Invoke-Test 'Recommended skills dry run uses configured apps and writes nothing' {
        $localRepo = Join-Path $env:AGENT_KIT_TEST_CASE 'local skills.git'
        & $git init --bare --quiet $localRepo
        Assert ($LASTEXITCODE -eq 0) 'Could not create the offline Git fixture'
        $catalogPath = Join-Path $source 'config\skills.json'
        $original = [IO.File]::ReadAllText($catalogPath)
        $entries = $original | ConvertFrom-Json
        ($entries | Where-Object id -eq 'llm-council').repo = $localRepo
        $configPath = Join-Path $env:AGENT_KIT_HOME 'config.json'
        Write-AgentKitText $configPath '{"workers":{"claude":{"enabled":false}}}'
        try {
            Write-AgentKitText $catalogPath (ConvertTo-Json -InputObject @($entries | ForEach-Object { $_ }) -Depth 5)
            $result = Invoke-Script 'tools\install-skills.ps1' @('-Ids', 'llm-council', '-DryRun')
            Assert-Exit $result 0
            Assert ($result.Output.Contains($localRepo) -and $result.Output -match 'git clone --depth 1') 'Missing clone plan'
            Assert ($result.Output -match 'Create junction' -and $result.Output -match 'Write agy pointer stub') 'Missing Codex or agy plan'
            Assert ($result.Output -notmatch '\\.claude\\skills' -and $result.Output -match 'Dry run: nothing was changed') 'Unexpected Claude or dry-run output'
            Assert (@(Get-ChildItem -LiteralPath $env:AGENT_KIT_HOME -Force).Count -eq 1) 'Dry run wrote files in kit home'
            Assert (-not (Test-Path (Join-Path $env:AGENT_KIT_TEST_CASE 'git.log'))) 'Dry run invoked Git'
            Assert (-not (Test-Path (Join-Path $env:USERPROFILE '.codex')) -and -not (Test-Path (Join-Path $env:USERPROFILE '.gemini'))) 'Dry run wrote skill directories'
        } finally { Write-AgentKitText $catalogPath $original }
    }
    Invoke-Test 'Main installer previews the saved recommended skills choice' {
        $configPath = Join-Path $env:AGENT_KIT_HOME 'config.json'
        $config = '{"install":{"apps":["codex"],"recommendedSkills":true},"workers":{"claude":{"enabled":false},"agy":{"enabled":false}}}'
        Write-AgentKitText $configPath $config
        $result = Invoke-Install codex @('-WhatIf')
        Assert-Exit $result 0
        Assert ($result.Output -match 'git clone --depth 1 https://github.com/blader/humanizer' -and
            $result.Output -match 'git clone --depth 1 https://github.com/juliusBrussee/caveman' -and
            $result.Output -match 'git clone --depth 1 https://github.com/obra/superpowers') 'Missing recommended default tier plan'
        Assert ([IO.File]::ReadAllText($configPath) -ceq $config -and
            -not (Test-Path (Join-Path $env:AGENT_KIT_HOME 'vendor'))) 'Main installer dry run wrote recommended skills data'
    }
    Invoke-Test 'Project dry run plans Claude links and local Git excludes' {
        $project = Join-Path $env:AGENT_KIT_TEST_CASE 'video project'
        & $git init --quiet $project
        Assert ($LASTEXITCODE -eq 0) 'Could not create the project Git fixture'
        $exclude = Join-Path $project '.git\info\exclude'
        $before = [IO.File]::ReadAllText($exclude)
        Assert-Exit (Invoke-Script 'tools\install-skills.ps1' @('-Ids', 'viral-content', '-DryRun')) 2
        $result = Invoke-Script 'tools\install-skills.ps1' @('-Ids', 'viral-content', '-Project', ('"' + $project + '"'), '-DryRun')
        Assert-Exit $result 0
        Assert ($result.Output -match '\\.claude\\skills\\viral-hooks' -and $result.Output -match '/.claude/skills/viral-hooks') 'Missing Claude junction or Git exclude plan'
        Assert ([IO.File]::ReadAllText($exclude) -ceq $before -and -not (Test-Path (Join-Path $project '.claude'))) 'Dry run changed the project'
    }
    Invoke-Test 'Uninstall removes registered vendor skill links and keeps targets' {
        $vendor = Join-Path $env:AGENT_KIT_HOME 'vendor'
        $target = Join-Path $vendor 'llm-council'
        Write-AgentKitText (Join-Path $target 'SKILL.md') '# Vendor fixture'
        $projectLink = Join-Path $env:AGENT_KIT_TEST_CASE 'project\.claude\skills\llm-council'
        New-AgentKitJunction $projectLink $target
        $agyStub = Join-Path $env:USERPROFILE '.gemini\config\skills\llm-council'
        Write-AgentKitText (Join-Path $agyStub '.agent-kit') "agent-kit vendor stub`n$target`n"
        Write-AgentKitText (Join-Path $agyStub 'SKILL.md') '# Pointer'
        Write-AgentKitText (Join-Path $agyStub 'keep.txt') 'User file'
        $record = @{
            id = 'llm-council'
            links = @(
                @{ path = $projectLink; target = $target; app = 'claude' },
                @{ path = $agyStub; target = $target; app = 'agy' }
            )
        }
        Write-AgentKitText (Join-Path $vendor 'vendor.lock.json') (ConvertTo-Json -InputObject @($record) -Depth 4)
        $result = Invoke-Script 'uninstall.ps1'
        Assert-Exit $result 0
        Assert ($result.Output -match 'claude plugin uninstall humanizer@humanizer') 'Missing manual uninstall command'
        Assert (-not (Test-Path -LiteralPath $projectLink) -and -not (Test-Path (Join-Path $agyStub 'SKILL.md'))) 'A vendor link or stub remains'
        Assert ((Test-Path (Join-Path $target 'SKILL.md')) -and (Test-Path (Join-Path $agyStub 'keep.txt'))) 'Uninstall removed the checkout or user file'
    }
    Invoke-Test 'Smoke install and uninstall round trip' {
        $links = 'orchestrate', 'memory', 'app-design' | ForEach-Object { Join-Path $env:USERPROFILE ".codex\skills\$_" }
        $rules = Join-Path $env:USERPROFILE '.codex\AGENTS.md'
        $before = '# Existing rules' + [char]10
        Write-AgentKitText $rules $before
        Assert-Exit (Invoke-Install codex) 0
        foreach ($link in $links) {
            Assert ((Get-Item -LiteralPath $link).LinkType -eq 'Junction') "Missing skill junction: $link"
        }
        Assert ([IO.File]::ReadAllText($rules) -match '<!-- agent-kit:begin -->') 'Missing installed rules block'
        Assert-Exit (Invoke-Script 'uninstall.ps1') 0
        foreach ($link in $links + (Join-Path $env:AGENT_KIT_HOME 'kit')) {
            Assert (-not (Get-Item -LiteralPath $link -ErrorAction SilentlyContinue)) "Junction was left behind: $link"
        }
        Assert ([IO.File]::ReadAllText($rules) -ceq $before) 'Original rules were not restored'
        $scheduleLog = Join-Path $env:AGENT_KIT_TEST_CASE 'schedule.log'
        Assert (Test-Path -LiteralPath $scheduleLog) 'Uninstall did not use the scheduled-task shim'
    }
    Invoke-Test 'Personal skills in kit home link into every app and stay on uninstall' {
        $personal = Join-Path $env:AGENT_KIT_HOME 'skills\my-skill'
        Write-AgentKitText (Join-Path $personal 'SKILL.md') ('---' + [char]10 + 'name: my-skill' + [char]10 + 'description: Test skill.' + [char]10 + '---' + [char]10 + '# My skill' + [char]10)
        foreach ($app in 'claude', 'codex', 'agy') { Assert-Exit (Invoke-Install $app) 0 }
        foreach ($dir in '.claude\skills', '.codex\skills') {
            $link = Join-Path $env:USERPROFILE "$dir\my-skill"
            Assert ((Get-Item -LiteralPath $link).LinkType -eq 'Junction') "Missing personal skill junction: $link"
        }
        $stub = Join-Path $env:USERPROFILE '.gemini\config\skills\my-skill\SKILL.md'
        Assert ((Test-Path -LiteralPath $stub) -and ([IO.File]::ReadAllText($stub) -match [regex]::Escape((Join-Path $personal 'SKILL.md')))) 'agy stub does not point at the personal skill'
        Assert-Exit (Invoke-Script 'uninstall.ps1') 0
        Assert (-not (Test-Path (Join-Path $env:USERPROFILE '.codex\skills\my-skill')) -and -not (Test-Path $stub)) 'Personal skill link or stub left behind'
        Assert (Test-Path -LiteralPath (Join-Path $personal 'SKILL.md')) 'Uninstall deleted the personal skill'
    }
} catch {
    $failed++
    Write-Host "FAIL test harness: $_"
} finally {
    try {
        if ($created) {
            $currentRoot = Get-Item -LiteralPath $root -Force
            $currentParent = Get-Item -LiteralPath $tempParent -Force
            Assert ($currentRoot.FullName -eq $root -and $currentRoot.Parent.FullName -eq $tempParent -and
                -not (($currentRoot.Attributes -bor $currentParent.Attributes) -band [IO.FileAttributes]::ReparsePoint)) 'Unsafe test cleanup path'
            Remove-TestDirectory $root
        }
    } catch {
        $failed++
        Write-Host "FAIL test cleanup: $_"
    } finally {
        foreach ($name in $envNames) { [Environment]::SetEnvironmentVariable($name, $savedEnv[$name], 'Process') }
    }
}

if ($failed) { exit 1 }
exit 0
