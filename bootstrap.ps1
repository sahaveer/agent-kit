<#
.SYNOPSIS
  One-command setup for agent-kit: clone (or update) the repo, turn on auto-refresh after git pull, run install.ps1.
.DESCRIPTION
  Paste in PowerShell (review the script first if you prefer: open the URL in a browser):
    irm https://raw.githubusercontent.com/sahaveer/agent-kit/main/bootstrap.ps1 | iex

  Or download it and run with options:
    powershell -ExecutionPolicy Bypass -File .\bootstrap.ps1 -Dir D:\tools\agent-kit

  Options can also come from environment variables (handy with irm | iex):
    AGENT_KIT_REPO  repo URL to clone            AGENT_KIT_DIR  where to keep the code
  Everything personal is asked by install.ps1 and saved in your own config.json, never in the repo.
#>
param(
    [string]$RepoUrl,
    [string]$Dir,
    [string]$Branch = 'main',
    # No questions: default folder, hooks on, install.ps1 -Unattended.
    [switch]$Unattended
)

& {
    # Continue, not Stop: git writes progress to stderr, which PowerShell 5.1 would turn into a terminating error.
    # Every native call below checks $LASTEXITCODE instead.
    $ErrorActionPreference = 'Continue'
    # Filled in when the repository is published. Override with -RepoUrl or AGENT_KIT_REPO.
    $defaultRepo = 'https://github.com/sahaveer/agent-kit.git'

    if (-not $RepoUrl) { $RepoUrl = if ($env:AGENT_KIT_REPO) { $env:AGENT_KIT_REPO } else { $defaultRepo } }
    if (-not $Dir -and $env:AGENT_KIT_DIR) { $Dir = $env:AGENT_KIT_DIR }
    $home0 = if ($env:USERPROFILE) { $env:USERPROFILE } else { $HOME }
    $canAsk = (-not $Unattended) -and -not [Console]::IsInputRedirected

    function Ask([string]$q, [string]$d) { $a = Read-Host "  $q [$d]"; if ([string]::IsNullOrWhiteSpace($a)) { $d } else { $a.Trim().Trim('"') } }
    function AskYes([string]$q, [bool]$d) {
        $hint = if ($d) { 'Y/n' } else { 'y/N' }
        while ($true) {
            $a = Read-Host "  $q [$hint]"
            if ([string]::IsNullOrWhiteSpace($a)) { return $d }
            if ($a -match '^(y|yes)$') { return $true }
            if ($a -match '^(n|no)$') { return $false }
        }
    }

    Write-Host 'agent-kit bootstrap'
    if ($RepoUrl -match '/OWNER/') { Write-Warning 'No repository URL set. Pass -RepoUrl <url> or set AGENT_KIT_REPO.'; return }
    if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
        Write-Warning 'git is required. Install it (for example: winget install --id Git.Git -e), open a new PowerShell, and run this again.'
        return
    }

    if (-not $Dir) {
        $Dir = Join-Path $home0 'agent-kit'
        if ($canAsk) {
            Write-Host '  Choose where to keep the agent-kit code. Keep it there: your apps link to it.'
            $Dir = Ask 'Code folder' $Dir
        }
    }
    if ($Dir.StartsWith('~')) { $Dir = Join-Path $home0 $Dir.Substring(1).TrimStart('\', '/') }
    $Dir = [IO.Path]::GetFullPath($Dir)

    if (Test-Path -LiteralPath (Join-Path $Dir '.git')) {
        $origin = (git -C $Dir config --get remote.origin.url 2>$null)
        if ($origin -and $origin -ne $RepoUrl) { Write-Warning "$Dir is a clone of $origin (expected $RepoUrl); updating it anyway." }
        Write-Host "  updating $Dir"
        git -C $Dir pull --ff-only
        if ($LASTEXITCODE -ne 0) { Write-Warning "git pull failed in $Dir. Resolve it, then run install.ps1 there."; return }
    } elseif ((Test-Path -LiteralPath $Dir) -and (Get-ChildItem -LiteralPath $Dir -Force | Select-Object -First 1)) {
        Write-Warning "$Dir exists and is not an agent-kit clone. Choose another folder (-Dir)."; return
    } else {
        Write-Host "  cloning $RepoUrl -> $Dir"
        git clone --branch $Branch $RepoUrl $Dir
        if ($LASTEXITCODE -ne 0) { Write-Warning 'git clone failed.'; return }
    }

    $hooks = $true
    if ($canAsk) { $hooks = AskYes 'Refresh the install automatically after every git pull (recommended)?' $true }
    if ($hooks) { git -C $Dir config core.hooksPath .githooks; Write-Host '  auto-refresh on: git pull re-runs install.ps1 with your saved answers' }

    # Run the installer in a child process so the execution policy and its exit do not affect this shell.
    $ps = (Get-Process -Id $PID).Path
    $installArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $Dir 'install.ps1'))
    if ($Unattended) { $installArgs += '-Unattended' }
    & $ps @installArgs
    if ($LASTEXITCODE -eq 0) {
        Write-Host ''
        Write-Host "agent-kit is installed. Code: $Dir"
        Write-Host '  Update later with: git -C "<code folder>" pull   (or run install.ps1 there again)'
        Write-Host '  Open Claude Code, Codex or agy in any project and ask for what you want built.'
    } else { Write-Warning "install.ps1 finished with exit code $LASTEXITCODE; see the messages above." }
}
