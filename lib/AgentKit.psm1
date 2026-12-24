<#
  AgentKit.psm1 - shared helpers for agent-kit scripts.

  Every script imports this module instead of hardcoding paths or user values:
      Import-Module (Join-Path $PSScriptRoot '..\..\..\lib\AgentKit.psm1') -Force
      $cfg = Get-AgentKitConfig

  Resolution order:
    kit home   : $env:AGENT_KIT_HOME, else <user home>\.agents
    user home  : $env:USERPROFILE, else $HOME
    config     : <kit home>\config.json merged over config\agent-kit.example.json (repo defaults)
  Works on Windows PowerShell 5.1 and PowerShell 7+.
#>

Set-StrictMode -Version 2.0

$script:RepoRoot = Split-Path -Parent $PSScriptRoot
$script:Utf8NoBom = New-Object System.Text.UTF8Encoding($false)

function Get-AgentKitRepoRoot { $script:RepoRoot }

function Get-AgentKitUserHome {
    if ($env:USERPROFILE) { return $env:USERPROFILE }
    return $HOME
}

function Get-AgentKitHome {
    if ($env:AGENT_KIT_HOME) { return [IO.Path]::GetFullPath($env:AGENT_KIT_HOME) }
    return (Join-Path (Get-AgentKitUserHome) '.agents')
}

function Expand-AgentKitPath {
    <# ~ -> user home; relative -> under kit home; absolute stays. #>
    param([Parameter(Mandatory = $true)][string]$Path, [string]$Base)
    if (-not $Base) { $Base = Get-AgentKitHome }
    $p = $Path
    if ($p -eq '~') { return (Get-AgentKitUserHome) }
    if ($p.StartsWith('~/') -or $p.StartsWith('~\')) { $p = Join-Path (Get-AgentKitUserHome) $p.Substring(2) }
    elseif (-not [IO.Path]::IsPathRooted($p)) { $p = Join-Path $Base $p }
    return [IO.Path]::GetFullPath(($p -replace '/', '\'))
}

function ConvertTo-AgentKitDisplayPath {
    <# Show a path as ~/... when it is under the user home (for rules files and messages). #>
    param([Parameter(Mandatory = $true)][string]$Path)
    $h = (Get-AgentKitUserHome).TrimEnd('\')
    if ($Path.StartsWith($h + '\', [StringComparison]::OrdinalIgnoreCase)) {
        return '~/' + ($Path.Substring($h.Length + 1) -replace '\\', '/')
    }
    return ($Path -replace '\\', '/')
}

function Merge-AgentKitObject {
    <# Deep-merge $Override onto $Base (PSCustomObject trees). Arrays and scalars replace. #>
    param($Base, $Override)
    if ($null -eq $Override) { return $Base }
    if ($null -eq $Base) { return $Override }
    if (-not ($Base -is [System.Management.Automation.PSCustomObject]) -or -not ($Override -is [System.Management.Automation.PSCustomObject])) { return $Override }
    $out = [ordered]@{}
    foreach ($p in $Base.PSObject.Properties) { $out[$p.Name] = $p.Value }
    foreach ($p in $Override.PSObject.Properties) {
        if ($out.Contains($p.Name)) { $out[$p.Name] = Merge-AgentKitObject $out[$p.Name] $p.Value }
        else { $out[$p.Name] = $p.Value }
    }
    return [pscustomobject]$out
}

function Set-AgentKitConfigValue {
    <# Set a dotted path (e.g. 'workers.codex.cli') on a config object, creating missing levels. #>
    param([Parameter(Mandatory = $true)]$Config, [Parameter(Mandatory = $true)][string]$Path, [AllowNull()]$Value)
    $parts = $Path.Split('.')
    $node = $Config
    for ($i = 0; $i -lt $parts.Count - 1; $i++) {
        $p = $node.PSObject.Properties[$parts[$i]]
        if (-not $p -or -not ($p.Value -is [System.Management.Automation.PSCustomObject])) {
            $node | Add-Member -NotePropertyName $parts[$i] -NotePropertyValue ([pscustomobject]@{}) -Force
        }
        $node = $node.PSObject.Properties[$parts[$i]].Value
    }
    # Set in place when the key exists, so key order (and therefore the saved file) stays stable.
    $leaf = $node.PSObject.Properties[$parts[-1]]
    if ($leaf) { $leaf.Value = $Value }
    else { $node | Add-Member -NotePropertyName $parts[-1] -NotePropertyValue $Value }
}

function Get-AgentKitConfigPath { Join-Path (Get-AgentKitHome) 'config.json' }

function Get-AgentKitConfig {
    $examplePath = Join-Path $script:RepoRoot 'config\agent-kit.example.json'
    $cfg = Get-Content -LiteralPath $examplePath -Raw | ConvertFrom-Json
    $userPath = Get-AgentKitConfigPath
    if (Test-Path -LiteralPath $userPath) {
        try { $user = Get-Content -LiteralPath $userPath -Raw | ConvertFrom-Json }
        catch { throw "agent-kit: cannot parse $userPath : $($_.Exception.Message)" }
        $cfg = Merge-AgentKitObject $cfg $user
    }
    return $cfg
}

function Get-AgentKitDataPath {
    <# Named data locations: Runs, Orchestrate, Memory. #>
    param([Parameter(Mandatory = $true)][ValidateSet('Runs', 'Orchestrate', 'Memory')][string]$Name, $Config)
    if (-not $Config) { $Config = Get-AgentKitConfig }
    switch ($Name) {
        'Runs' { Expand-AgentKitPath $Config.paths.runs }
        'Orchestrate' { Expand-AgentKitPath $Config.paths.orchestrateData }
        'Memory' { Expand-AgentKitPath $Config.paths.memoryData }
    }
}

function Test-AgentKitWorkerEnabled {
    param([Parameter(Mandatory = $true)][string]$Worker, $Config)
    if (-not $Config) { $Config = Get-AgentKitConfig }
    $w = $Config.workers.PSObject.Properties[$Worker]
    if (-not $w) { return $false }
    return [bool]$w.Value.enabled
}

function Resolve-AgentKitCli {
    <# Returns the command to run for a worker (config 'cli' may be a name on PATH or a full path), or $null. #>
    param([Parameter(Mandatory = $true)][string]$Worker, $Config)
    if (-not $Config) { $Config = Get-AgentKitConfig }
    $w = $Config.workers.PSObject.Properties[$Worker]
    $cli = if ($w -and $w.Value.cli) { [string]$w.Value.cli } else { $Worker }
    if ($cli.Contains('\') -or $cli.Contains('/') -or $cli.StartsWith('~')) {
        $full = Expand-AgentKitPath $cli
        if (Test-Path -LiteralPath $full) { return $full }
        return $null
    }
    $cmd = Get-Command $cli -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd) { return $cmd.Source }
    return $null
}

function Write-AgentKitText {
    <# UTF-8 without BOM, creating the parent folder. #>
    param([Parameter(Mandatory = $true)][string]$Path, [Parameter(Mandatory = $true)][AllowEmptyString()][string]$Text)
    $dir = Split-Path -Parent $Path
    if ($dir -and -not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    [IO.File]::WriteAllText($Path, $Text, $script:Utf8NoBom)
}

function New-AgentKitRun {
    <#
      Creates <runs>\<stamp>-<worker>-<slug>\ with brief.md and meta.json.
      Returns an object with RunDir, BriefPath, ResultPath, StderrPath, Dir, Prompt.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$Worker,
        [Parameter(Mandatory = $true)][string]$Dir,
        [string]$Brief,
        [string]$BriefFile,
        [string]$Slug = 'task',
        [hashtable]$Meta = @{},
        $Config
    )
    if (-not $Config) { $Config = Get-AgentKitConfig }
    if (-not (Test-Path -LiteralPath $Dir -PathType Container)) { throw "Project dir not found: $Dir" }
    $Dir = (Resolve-Path -LiteralPath $Dir).Path
    if (-not $Brief -and -not $BriefFile) { throw 'Give -Brief text or -BriefFile path.' }

    $safeSlug = ($Slug -replace '[^A-Za-z0-9._-]', '-')
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $runDir = Join-Path (Get-AgentKitDataPath Runs $Config) "$stamp-$Worker-$safeSlug"
    New-Item -ItemType Directory -Path $runDir -Force | Out-Null

    $briefPath = Join-Path $runDir 'brief.md'
    if ($BriefFile) { Copy-Item -LiteralPath $BriefFile -Destination $briefPath }
    else { Write-AgentKitText $briefPath $Brief }

    $m = @{ worker = $Worker; dir = $Dir; slug = $Slug; started = (Get-Date).ToString('o') }
    foreach ($k in $Meta.Keys) { $m[$k] = $Meta[$k] }
    Write-AgentKitText (Join-Path $runDir 'meta.json') ($m | ConvertTo-Json)

    $prompt = "Assigned agent-kit worker. Never delegate or update shared orchestration logs. Your task brief is in the file $briefPath . Read it fully and carry it out with $Dir as the working directory. Do not git commit or push. End with the final message the brief asks for."
    return [pscustomobject]@{
        RunDir     = $runDir
        BriefPath  = $briefPath
        ResultPath = (Join-Path $runDir 'result.md')
        StderrPath = (Join-Path $runDir 'stderr.log')
        Dir        = $Dir
        Prompt     = $prompt
    }
}

function Get-AgentKitMarker {
    param([ValidateSet('Begin', 'End')][string]$Which)
    if ($Which -eq 'Begin') { '<!-- agent-kit:begin -->' } else { '<!-- agent-kit:end -->' }
}

function Set-AgentKitMarkerBlock {
    <# Insert or replace the marker-delimited block in a text file. Returns 'added', 'updated' or 'unchanged'. #>
    param([Parameter(Mandatory = $true)][string]$Path, [Parameter(Mandatory = $true)][string]$Body)
    $b = Get-AgentKitMarker Begin; $e = Get-AgentKitMarker End
    $text = if (Test-Path -LiteralPath $Path) { [IO.File]::ReadAllText($Path) } else { '' }
    # Match the file's dominant line ending so the block does not create mixed endings.
    $crlf = ([regex]::Matches($text, "`r`n")).Count
    $nl = if ($crlf -gt 0 -and $crlf -ge (([regex]::Matches($text, "`n")).Count - $crlf)) { "`r`n" } else { "`n" }
    $block = "$b$nl$(($Body.TrimEnd()) -replace '\r?\n', $nl)$nl$e"
    $rx = '(?s)' + [regex]::Escape($b) + '.*?' + [regex]::Escape($e)
    if ([regex]::IsMatch($text, $rx)) {
        $new = [regex]::new($rx).Replace($text, [System.Text.RegularExpressions.MatchEvaluator] { param($m) $block }, 1)
        if ($new -eq $text) { return 'unchanged' }
        Write-AgentKitText $Path $new
        return 'updated'
    }
    $sep = if ($text.Length -eq 0) { '' } elseif ($text.EndsWith("`n")) { $nl } else { "$nl$nl" }
    Write-AgentKitText $Path ($text + $sep + $block + $nl)
    return 'added'
}

function Remove-AgentKitMarkerBlock {
    <# Remove the marker block (and one blank line before it). Returns $true if removed. #>
    param([Parameter(Mandatory = $true)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { return $false }
    $b = Get-AgentKitMarker Begin; $e = Get-AgentKitMarker End
    $text = [IO.File]::ReadAllText($Path)
    $rx = '(?s)(\r?\n)?(\r?\n)?' + [regex]::Escape($b) + '.*?' + [regex]::Escape($e) + '(\r?\n)?'
    if (-not [regex]::IsMatch($text, $rx)) { return $false }
    $eval = [System.Text.RegularExpressions.MatchEvaluator] { param($m) if ($m.Groups[1].Success) { $m.Groups[1].Value } else { '' } }
    $new = [regex]::new($rx).Replace($text, $eval, 1)
    Write-AgentKitText $Path $new
    return $true
}

function Get-AgentKitLinkTarget {
    <# Target of a junction/symlink, or $null if the path is not a reparse point. #>
    param([Parameter(Mandatory = $true)][string]$Path)
    $item = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
    if (-not $item) { return $null }
    if (-not ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { return $null }
    $t = $item.Target
    if ($t -is [array]) { $t = $t | Select-Object -First 1 }
    if (-not $t) { return '' }
    $t = [string]$t
    if ($t.StartsWith('\??\')) { $t = $t.Substring(4) }
    return $t.TrimEnd('\')
}

function Remove-AgentKitJunction {
    <# Removes only the link itself (cmd rmdir), never the target's contents. #>
    param([Parameter(Mandatory = $true)][string]$Path)
    if ($null -eq (Get-AgentKitLinkTarget $Path)) { throw "Not a junction: $Path" }
    cmd /c rmdir "$Path" | Out-Null
    if (Test-Path -LiteralPath $Path) { throw "Could not remove junction: $Path" }
}

function New-AgentKitJunction {
    param([Parameter(Mandatory = $true)][string]$Path, [Parameter(Mandatory = $true)][string]$Target)
    $parent = Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
    $out = cmd /c mklink /J "$Path" "$Target" 2>&1
    if (-not (Test-Path -LiteralPath $Path)) { throw "mklink failed for $Path : $out" }
}

function Test-AgentKitSamePath {
    param([string]$A, [string]$B)
    if (-not $A -or -not $B) { return $false }
    $a = [IO.Path]::GetFullPath($A).TrimEnd('\'); $b = [IO.Path]::GetFullPath($B).TrimEnd('\')
    return [string]::Equals($a, $b, [StringComparison]::OrdinalIgnoreCase)
}

Export-ModuleMember -Function *-AgentKit*
