# Offline regression suite. Run from Windows PowerShell 5.1 or PowerShell 7.
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
Import-Module (Join-Path $repo 'lib\AgentKit.psm1') -Force

$powershell = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
$node = (Get-Command node.exe -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
$tempParent = Join-Path $repo '.test-tmp'
$stamp = "$(Get-Date -Format 'yyyyMMdd-HHmmss')-$([guid]::NewGuid().ToString('N').Substring(0, 8))"
$root = Join-Path $tempParent $stamp
$source = Join-Path $root 'source'
$shims = Join-Path $root 'shims'
$envNames = 'USERPROFILE', 'HOME', 'APPDATA', 'LOCALAPPDATA', 'AGENT_KIT_HOME', 'PATH', 'PATHEXT', 'CLAUDE_MEM_PLUGIN_DIR', 'NODE_OPTIONS',
    'AGENT_KIT_TEST_CASE', 'AGENT_KIT_TEST_NODE', 'AGENT_KIT_TEST_LAUNCHER'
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
    # The disposable source has no .git, so install and uninstall cannot write Git config.
    $env:CLAUDE_MEM_PLUGIN_DIR = Join-Path $root 'plugin'
    Write-AgentKitText (Join-Path $env:CLAUDE_MEM_PLUGIN_DIR '1.0.0\scripts\mcp-server.cjs') ''
    $env:AGENT_KIT_TEST_NODE = $node
    Remove-Item Env:NODE_OPTIONS -ErrorAction SilentlyContinue
    $env:PATH = "$shims;$(Join-Path $env:SystemRoot 'System32')"
    $env:PATHEXT = '.COM;.EXE;.BAT;.CMD'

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
    Invoke-Test 'Smoke install and uninstall round trip' {
        $links = 'orchestrate', 'memory' | ForEach-Object { Join-Path $env:USERPROFILE ".codex\skills\$_" }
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
