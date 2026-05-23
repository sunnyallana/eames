# Installer for the humanize skill (Windows).
# Copies skill\ into %USERPROFILE%\.claude\skills\humanize\ and optionally installs Node deps.

[CmdletBinding()]
param(
    [switch]$Force,
    [switch]$SkipNpm
)

$ErrorActionPreference = 'Stop'

$ScriptDir   = Split-Path -Parent $MyInvocation.MyCommand.Path
$SourceDir   = Join-Path $ScriptDir 'skill'
$TargetRoot  = Join-Path $env:USERPROFILE '.claude\skills'
$TargetDir   = Join-Path $TargetRoot 'humanize'
$BackupRoot  = Join-Path $env:USERPROFILE '.claude\skill-backups'

function Write-Bold($msg)   { Write-Host $msg -ForegroundColor White }
function Write-OK($msg)     { Write-Host $msg -ForegroundColor Green }
function Write-Warn2($msg)  { Write-Host $msg -ForegroundColor Yellow }
function Write-Err($msg)    { Write-Host $msg -ForegroundColor Red }

Write-Bold 'Humanize skill installer'
Write-Host "OS:     Windows ($([Environment]::OSVersion.VersionString))"
Write-Host "Source: $SourceDir"
Write-Host "Target: $TargetDir"
Write-Host ''

if (-not (Test-Path $SourceDir)) {
    Write-Err "ERROR: skill\ directory not found at $SourceDir"
    Write-Err 'Run this script from the repo root.'
    exit 1
}

if (-not (Test-Path (Join-Path $SourceDir 'SKILL.md'))) {
    Write-Err 'ERROR: skill\SKILL.md is missing. Repo looks incomplete.'
    exit 1
}

if (-not (Test-Path $TargetRoot)) {
    New-Item -ItemType Directory -Path $TargetRoot -Force | Out-Null
}

if (Test-Path $TargetDir) {
    Write-Warn2 "A humanize skill is already installed at $TargetDir"
    if (-not $Force) {
        $ans = Read-Host 'Overwrite? [y/N]'
        if ($ans -notmatch '^(y|yes)$') {
            Write-Err 'Aborted.'
            exit 1
        }
    }
    if (-not (Test-Path $BackupRoot)) {
        New-Item -ItemType Directory -Path $BackupRoot -Force | Out-Null
    }
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $backup = Join-Path $BackupRoot "humanize.bak.$stamp"
    Move-Item -Path $TargetDir -Destination $backup
    Write-Warn2 "Existing install moved to $backup"
}

New-Item -ItemType Directory -Path $TargetDir -Force | Out-Null
Copy-Item -Path (Join-Path $SourceDir '*') -Destination $TargetDir -Recurse -Force
Write-OK "Copied skill files to $TargetDir"

$ScriptsDir   = Join-Path $TargetDir 'scripts'
$PackageJson  = Join-Path $ScriptsDir 'package.json'
$DetectDir    = Join-Path $ScriptsDir 'detect'
$RequirementsTxt = Join-Path $DetectDir 'requirements.txt'

if ((Test-Path $ScriptsDir) -and (Test-Path $PackageJson)) {
    $npm = Get-Command npm -ErrorAction SilentlyContinue
    if ($null -ne $npm) {
        if ($SkipNpm) {
            Write-Warn2 'Skipped npm install (--SkipNpm). Run it later with:'
            Write-Host "  cd `"$ScriptsDir`"; npm install"
        } else {
            Write-Host ''
            $ans = Read-Host 'Install Node dependencies for the CLI scripts? [Y/n]'
            if ($ans -match '^(n|no)$') {
                Write-Warn2 'Skipped npm install. Run it later with:'
                Write-Host "  cd `"$ScriptsDir`"; npm install"
            } else {
                Push-Location $ScriptsDir
                try {
                    npm install
                    if ($LASTEXITCODE -ne 0) {
                        Write-Warn2 'npm install exited non-zero. The skill itself still works; CLI may not.'
                    } else {
                        Write-OK 'Node dependencies installed.'
                    }
                } finally {
                    Pop-Location
                }
            }
        }
    } else {
        Write-Warn2 'Node/npm not found. The /humanize skill works without them.'
        Write-Warn2 'To use the analyze/transform CLI, install Node, then run:'
        Write-Host "  cd `"$ScriptsDir`"; npm install"
    }
}

$PythonCmd = $null
foreach ($candidate in @('python', 'python3', 'py')) {
    $cmd = Get-Command $candidate -ErrorAction SilentlyContinue
    if ($null -ne $cmd) {
        $verCheck = & $candidate -c "import sys; sys.exit(0 if sys.version_info[0] >= 3 else 1)" 2>$null
        if ($LASTEXITCODE -eq 0) { $PythonCmd = $candidate; break }
    }
}

if ($null -ne $PythonCmd -and (Test-Path $RequirementsTxt)) {
    Write-Host ''
    Write-Host 'Detection layer: open-source AI-text detectors (Zippy / RADAR / Binoculars).'
    Write-Host '  Tier 1 (Zippy):      ~5MB,  CPU-only,             installs below if you opt in.'
    Write-Host '  Tier 2 (RADAR):      ~600MB once model downloads, CPU OK / GPU faster, optional.'
    Write-Host '  Tier 3 (Binoculars): ~14GB model download,         GPU required, optional.'
    Write-Host ''
    if ($SkipNpm) {
        Write-Warn2 'Skipped Python deps (--SkipNpm also skips pip). Install later with:'
        Write-Host "  $PythonCmd -m pip install thinkst-zippy"
    } else {
        $ans = Read-Host 'Install Tier 1 (Zippy)? [Y/n]'
        if ($ans -match '^(n|no)$') {
            Write-Warn2 'Skipped Tier 1. Install later with:'
            Write-Host "  $PythonCmd -m pip install thinkst-zippy"
        } else {
            & $PythonCmd -m pip install --user thinkst-zippy
            if ($LASTEXITCODE -eq 0) {
                Write-OK 'Tier 1 (Zippy) installed.'
            } else {
                Write-Err 'pip install failed - retry manually or see scripts/detect/README.md'
            }
        }
        Write-Host ''
        Write-Warn2 'Tier 2 (RADAR) - install with:'
        Write-Host "  $PythonCmd -m pip install transformers torch"
        Write-Warn2 'Tier 3 (Binoculars) - install with:'
        Write-Host "  $PythonCmd -m pip install git+https://github.com/ahans30/Binoculars.git"
    }
} elseif (Test-Path $RequirementsTxt) {
    Write-Host ''
    Write-Warn2 'Python 3 not found. /humanize will skip detection scoring.'
    Write-Warn2 'To enable later, install Python 3 then run:'
    Write-Host '  python -m pip install thinkst-zippy'
}

Write-Host ''
Write-OK 'Done.'
Write-Host ''
Write-Bold 'Usage:'
Write-Host '  In Claude Code, type:  /humanize'
Write-Host "  CLI scan:              npx ts-node `"$ScriptsDir\analyze.ts`" draft.txt"
Write-Host "  CLI rewrite:           npx ts-node `"$ScriptsDir\transform.ts`" draft.txt -o clean.txt"
$pyForUsage = if ($PythonCmd) { $PythonCmd } else { 'python' }
Write-Host "  CLI detect:            $pyForUsage `"$DetectDir\detect.py`" draft.txt"
