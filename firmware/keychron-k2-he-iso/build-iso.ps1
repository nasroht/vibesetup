#Requires -Version 5.1
<#
.SYNOPSIS
    Builds patched QMK firmware (v1.2.1 + 0xA4 KC_GET_BATTERY) for the Keychron K2 HE ISO (3434:0E21).
.DESCRIPTION
    Uses a space-free build directory under %LOCALAPPDATA%\vibesetup\qmk-build because
    GNU Make / QMK fails when paths contain spaces (such as "Projects GH").
#>
[CmdletBinding()]
param(
    [string]$BuildRoot = (Join-Path $env:LOCALAPPDATA "vibesetup\qmk-build"),
    [switch]$Clean
)

$ErrorActionPreference = "Stop"

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$Patches = @(
    (Join-Path $ScriptDir "patches\0001-k2he-battery-raw-hid.patch"),
    (Join-Path $ScriptDir "patches\0002-windows-make-response-files.patch")
)
$OutDir = Join-Path $ScriptDir "build"
$Target = "keychron/k2_he/iso:keychron"
$OutBinName = "keychron_k2_he_iso_keychron.bin"

$RepoUrl = "https://github.com/Keychron/qmk_firmware.git"
$Branch = "2025q3"
$BaseCommit = "2b493ff95f2665db719b1e95c91babb5036e72f3"

if ($BuildRoot -match "\s") {
    throw "BuildRoot must not contain whitespace (GNU Make / QMK requirement): $BuildRoot"
}
foreach ($p in $Patches) {
    if (-not (Test-Path -LiteralPath $p)) {
        throw "Patch not found: $p"
    }
}

function Convert-ToMsysPath([string]$WinPath) {
    $resolved = [System.IO.Path]::GetFullPath($WinPath)
    if ($resolved -match '^([A-Za-z]):(.*)$') {
        $drive = $matches[1].ToLowerInvariant()
        $rest = $matches[2] -replace '\\', '/'
        return "/$drive$rest"
    }
    throw "Cannot convert path to MSYS format: $WinPath"
}

function Find-ToolPath([string[]]$Candidates, [string]$FallbackCmd) {
    foreach ($c in $Candidates) {
        if (Test-Path -LiteralPath $c) {
            return $c
        }
    }
    $cmd = Get-Command $FallbackCmd -ErrorAction SilentlyContinue
    if ($cmd) {
        return (Split-Path -Parent $cmd.Source)
    }
    return $null
}

$GitExe = (Get-Command git -ErrorAction Stop).Source
$GitRoot = Split-Path -Parent (Split-Path -Parent $GitExe)
$GitBash = Join-Path $GitRoot "usr\bin\bash.exe"
if (-not (Test-Path -LiteralPath $GitBash)) {
    throw "Git for Windows usr\bin\bash.exe not found at $GitBash"
}

$ArmBin = Find-ToolPath @(
    (Join-Path $env:USERPROFILE "scoop\apps\gcc-arm-none-eabi10.3\current\bin"),
    (Join-Path $env:USERPROFILE "scoop\apps\gcc-arm-none-eabi\current\bin")
) "arm-none-eabi-gcc"
if (-not $ArmBin) {
    throw "arm-none-eabi-gcc not found. Install via: scoop install versions/gcc-arm-none-eabi10.3"
}

$MakeBin = Find-ToolPath @(
    (Join-Path $env:USERPROFILE "scoop\apps\make\current\bin")
) "make"
if (-not $MakeBin) {
    throw "GNU make not found. Install via: scoop install main/make"
}

$UvExe = (Get-Command uv -ErrorAction Stop).Source

$QmkDir = Join-Path $BuildRoot "keychron-qmk"
# qmk_cli on Windows explicitly permits virtualenvs whose path contains "\uv\".
$VenvDir = Join-Path $BuildRoot "uv\.venv"

New-Item -ItemType Directory -Path $BuildRoot -Force | Out-Null
New-Item -ItemType Directory -Path $OutDir -Force | Out-Null

Write-Host "=== 1. Preparing Keychron QMK source ($Branch @ $($BaseCommit.Substring(0,7))) ==="
if (-not (Test-Path -LiteralPath (Join-Path $QmkDir ".git"))) {
    & $GitExe clone --branch $Branch --single-branch $RepoUrl $QmkDir
    if ($LASTEXITCODE -ne 0) { throw "git clone failed with exit $LASTEXITCODE" }
}

function Test-GitCommand([string[]]$GitArgs) {
    $prevEAP = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try {
        & $GitExe @GitArgs 2>&1 | Out-Null
        return ($LASTEXITCODE -eq 0)
    }
    finally {
        $ErrorActionPreference = $prevEAP
    }
}

Push-Location $QmkDir
try {
    $anyApplied = $false
    foreach ($p in $Patches) {
        if (Test-GitCommand @("apply", "--check", "--reverse", $p)) {
            $anyApplied = $true
        }
    }

    if (-not $anyApplied) {
        & $GitExe checkout --quiet $BaseCommit
        if ($LASTEXITCODE -ne 0) { throw "git checkout $BaseCommit failed with exit $LASTEXITCODE" }
    }

    foreach ($p in $Patches) {
        $pName = Split-Path -Leaf $p
        if (Test-GitCommand @("apply", "--check", "--reverse", $p)) {
            Write-Host "Patch already applied: $pName"
            continue
        }
        & $GitExe apply --check $p
        if ($LASTEXITCODE -ne 0) { throw "Patch does not apply cleanly: $pName" }

        & $GitExe apply $p
        if ($LASTEXITCODE -ne 0) { throw "git apply failed: $pName (exit $LASTEXITCODE)" }
        Write-Host "Applied patch: $pName"
    }

    & $GitExe submodule update --init --depth 1 lib/chibios lib/chibios-contrib lib/printf lib/lufa
    if ($LASTEXITCODE -ne 0) { throw "git submodule update failed with exit $LASTEXITCODE" }
}
finally {
    Pop-Location
}

Write-Host "`n=== 2. Preparing isolated QMK Python environment ==="
$VenvScripts = Join-Path $VenvDir "Scripts"
$VenvPython = Join-Path $VenvScripts "python.exe"
$VenvPython3 = Join-Path $VenvScripts "python3.exe"
$VenvQmk = Join-Path $VenvScripts "qmk.exe"

if (-not (Test-Path -LiteralPath $VenvQmk)) {
    & $UvExe venv $VenvDir
    if ($LASTEXITCODE -ne 0) { throw "uv venv failed with exit $LASTEXITCODE" }
    & $UvExe pip install --python $VenvPython qmk -r (Join-Path $QmkDir "requirements.txt")
    if ($LASTEXITCODE -ne 0) { throw "uv pip install failed with exit $LASTEXITCODE" }
} else {
    Write-Host "Using existing QMK venv at $VenvDir"
}
if (-not (Test-Path -LiteralPath $VenvPython3)) {
    Copy-Item -LiteralPath $VenvPython -Destination $VenvPython3 -Force
}

Write-Host "`n=== 3. Compiling $Target ==="
$PosixVenv = Convert-ToMsysPath $VenvScripts
$PosixArm = Convert-ToMsysPath $ArmBin
$PosixMake = Convert-ToMsysPath $MakeBin
$PosixQmk = Convert-ToMsysPath $QmkDir

$CleanCmd = ""
if ($Clean) {
    $CleanCmd = "make -r -R -f builddefs/build_keyboard.mk clean KEYBOARD=keychron/k2_he/iso KEYMAP=keychron QMK_BIN=qmk SILENT=false SKIP_GIT=yes && "
}

$BashScript = @"
set -euo pipefail
export PATH="$PosixVenv`:$PosixArm`:$PosixMake`:/usr/bin:/bin:`$PATH"
export SHELL=/usr/bin/bash
export MSYSTEM=MINGW64
export QMK_HOME="$PosixQmk"
cd "$PosixQmk"
${CleanCmd}make -j"`$(nproc)" -r -R -f builddefs/build_keyboard.mk KEYBOARD=keychron/k2_he/iso KEYMAP=keychron QMK_BIN=qmk SILENT=false SKIP_GIT=yes
"@

& $GitBash -c $BashScript
if ($LASTEXITCODE -ne 0) { throw "Firmware build failed with exit $LASTEXITCODE" }

$BuiltBin = Join-Path $QmkDir $OutBinName
if (-not (Test-Path -LiteralPath $BuiltBin)) {
    throw "Expected firmware binary missing: $BuiltBin"
}

$DestBin = Join-Path $OutDir $OutBinName
Copy-Item -LiteralPath $BuiltBin -Destination $DestBin -Force
$Hash = (Get-FileHash -LiteralPath $DestBin -Algorithm SHA256).Hash.ToLowerInvariant()
[System.IO.File]::WriteAllText((Join-Path $OutDir "$OutBinName.sha256"), "$Hash  $OutBinName`n", [System.Text.UTF8Encoding]::new($false))

Write-Host "`n=== Build succeeded ==="
Write-Host "Binary : $DestBin ($((Get-Item $DestBin).Length) bytes)"
Write-Host "SHA256 : $Hash"
