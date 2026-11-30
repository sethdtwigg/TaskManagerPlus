<#
.SYNOPSIS
    Builds the TaskManagerPlus setup exe with Inno Setup 6 (ISCC.exe). Local only; nothing is downloaded.

.PARAMETER SourceDir
    Folder holding SystemInformer.exe, plugins\ and Resources\. Defaults to bin\Release64.
    Point it at a signed stage folder for a release build (see docs/signing.md).

.PARAMETER OutputDir
    Where the setup exe goes. Defaults to build\output.

.PARAMETER IsccPath
    Path to ISCC.exe if it is not in a standard Inno Setup 6 install location.
#>
param(
    [string]$SourceDir,
    [string]$OutputDir,
    [string]$IsccPath
)

$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
if (-not $SourceDir) { $SourceDir = Join-Path $repo 'bin\Release64' }
if (-not $OutputDir) { $OutputDir = Join-Path $repo 'build\output' }
$SourceDir = (Resolve-Path $SourceDir).Path

if (-not $IsccPath) {
    $IsccPath = @(
        "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe",
        "$env:ProgramFiles\Inno Setup 6\ISCC.exe",
        "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe"
    ) | Where-Object { Test-Path $_ } | Select-Object -First 1
    if (-not $IsccPath) { $IsccPath = (Get-Command ISCC.exe -ErrorAction SilentlyContinue).Source }
}
if (-not $IsccPath -or -not (Test-Path $IsccPath)) {
    throw 'ISCC.exe (Inno Setup 6) not found. Install Inno Setup 6 or pass -IsccPath.'
}

foreach ($required in 'SystemInformer.exe', 'plugins', 'Resources') {
    if (-not (Test-Path (Join-Path $SourceDir $required))) { throw "Missing $required in $SourceDir (build Release x64 first)." }
}

# Product version from SystemInformer\include\phappres.h (MAJOR.MINOR.BUILD, as the app shows it).
$header = Get-Content (Join-Path $repo 'SystemInformer\include\phappres.h') -Raw
$parts = foreach ($name in 'MAJOR', 'MINOR', 'BUILD') {
    if ($header -notmatch "#define PHAPP_VERSION_$name (\d+)") { throw "PHAPP_VERSION_$name not found" }
    $Matches[1]
}
$version = $parts -join '.'

New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null
& $IsccPath /Q `
    "/DAppVersion=$version" `
    "/DSourceDir=$SourceDir" `
    "/DRepoDir=$repo" `
    "/DOutputDir=$OutputDir" `
    (Join-Path $PSScriptRoot 'TaskManagerPlus.iss')
if ($LASTEXITCODE -ne 0) { throw "ISCC failed with exit code $LASTEXITCODE" }

Get-Item (Join-Path $OutputDir "TaskManagerPlus-$version-setup.exe")
