<#
.SYNOPSIS
  Scan the repo for personal data before publishing or committing.
.DESCRIPTION
  Checks every file git would publish (tracked + untracked, minus .gitignore'd), or only staged content with -Staged.
  Generic patterns: user-profile paths with a real name, email addresses, private IPv4 addresses, token-like strings.
  Plus a local denylist (tools\denylist.local.txt, gitignored; one literal per line, case-insensitive, # comments;
  a line starting with ! is an allowed literal, e.g. !github.com/you/agent-kit, removed from a line before denylist matching).
  Exit code 0 = clean, 1 = findings, 2 = setup error.
.EXAMPLE
  .\tools\check-public.ps1
  .\tools\check-public.ps1 -Staged          # used by the pre-commit hook
  .\tools\check-public.ps1 -Denylist D:\private\names.txt
#>
param(
    [switch]$Staged,
    [string]$Denylist
)

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
if (-not $Denylist) { $Denylist = Join-Path $PSScriptRoot 'denylist.local.txt' }

# Placeholders that may follow \Users\ or /home/ without being a real name.
$okUserNames = '(?:<[^>]+>|you|your-?name|username|user|name|example|me|Public|Default|All Users|\$env:USERNAME|%USERNAME%|\$USER|\$\{?HOME\}?)'
$rules = @(
    @{ name = 'windows user path'; rx = "(?i)[A-Za-z]:(?:\\\\|\\|/)+Users(?:\\\\|\\|/)+(?!$okUserNames(?:[\\/""'\s``]|$))[^\\/""'\s``<>]+" },
    @{ name = 'posix user path'; rx = "(?i)(?:/c/Users|/Users|/home)/(?!$okUserNames(?:[/""'\s``]|$))[A-Za-z0-9._-]+" },
    @{ name = 'email address'; rx = '(?i)\b[A-Z0-9._%+-]+@(?!example\.(?:com|org|net)\b)[A-Z0-9.-]+\.[A-Z]{2,}\b' },
    @{ name = 'private IPv4'; rx = '\b(?:10\.\d{1,3}\.\d{1,3}\.\d{1,3}|192\.168\.\d{1,3}\.\d{1,3}|172\.(?:1[6-9]|2\d|3[01])\.\d{1,3}\.\d{1,3})\b' },
    @{ name = 'token-like string'; rx = '\b(?:sk-[A-Za-z0-9_-]{20,}|ghp_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{30,}|gho_[A-Za-z0-9]{30,}|xox[abprs]-[A-Za-z0-9-]{10,}|AKIA[0-9A-Z]{16}|AIza[0-9A-Za-z_-]{35}|glpat-[A-Za-z0-9_-]{20,})\b' },
    @{ name = 'secret assignment'; rx = '(?i)\b(?:api[_-]?key|secret|token|password|passwd)\b\s*[:=]\s*[''"][^''"\s]{12,}[''"]' }
)

$deny = @(); $allow = @()
if (Test-Path -LiteralPath $Denylist) {
    $entries = Get-Content -LiteralPath $Denylist | ForEach-Object { $_.Trim() } | Where-Object { $_ -and -not $_.StartsWith('#') }
    $allow = @($entries | Where-Object { $_.StartsWith('!') } | ForEach-Object { $_.Substring(1) } | Where-Object { $_ })
    $deny = @($entries | Where-Object { -not $_.StartsWith('!') })
} else {
    Write-Warning "No denylist at $Denylist. Copy tools\denylist.example.txt to tools\denylist.local.txt and add your own names, emails, hosts."
}

Push-Location -LiteralPath $repo
try {
    $ErrorActionPreference = 'Continue'
    if ($Staged) { $files = @(git diff --cached --name-only --diff-filter=ACMR) }
    else { $files = @(git ls-files --cached --others --exclude-standard) }
    $ErrorActionPreference = 'Stop'
    if ($LASTEXITCODE -ne 0) { Write-Error 'git failed; run inside the agent-kit repo.'; exit 2 }

    $findings = @()
    foreach ($f in $files) {
        if (-not $f) { continue }
        if ($Staged) { $text = (git show ":$f" 2>$null) -join "`n" }
        else {
            $full = Join-Path $repo $f
            if (-not (Test-Path -LiteralPath $full -PathType Leaf)) { continue }
            $text = [IO.File]::ReadAllText($full)
        }
        if ($text -match "`0") { continue }   # binary
        $lines = $text -split "`r?`n"
        for ($i = 0; $i -lt $lines.Count; $i++) {
            $l = $lines[$i]
            foreach ($r in $rules) {
                foreach ($m in [regex]::Matches($l, $r.rx)) { $findings += "{0}:{1}: {2}: {3}" -f $f, ($i + 1), $r.name, $m.Value }
            }
            $ld = $l
            foreach ($a in $allow) { $ld = [regex]::Replace($ld, [regex]::Escape($a), '', 'IgnoreCase') }
            foreach ($d in $deny) {
                if ($ld.IndexOf($d, [StringComparison]::OrdinalIgnoreCase) -ge 0) { $findings += "{0}:{1}: denylist: {2}" -f $f, ($i + 1), $d }
            }
        }
        foreach ($d in $deny) {
            if ($f.IndexOf($d, [StringComparison]::OrdinalIgnoreCase) -ge 0) { $findings += "{0}: denylist in file name: {1}" -f $f, $d }
        }
    }
} finally { Pop-Location }

$mode = if ($Staged) { 'staged files' } else { 'files' }
if ($findings.Count) {
    Write-Host "check-public: $($findings.Count) finding(s) in $($files.Count) $mode" -ForegroundColor Red
    $findings | ForEach-Object { Write-Host "  $_" }
    exit 1
}
Write-Host "check-public: clean ($($files.Count) $mode, $($deny.Count) denylist entries)" -ForegroundColor Green
exit 0
