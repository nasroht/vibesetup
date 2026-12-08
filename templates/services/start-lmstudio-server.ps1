<#
.SYNOPSIS
    Starts LM Studio loopback server headlessly on miniwin (port 1234, localhost only).
.DESCRIPTION
    Runs lms server start --bind 127.0.0.1 --port 1234 without showing a terminal window.
    Ensures the loopback API is ready for GPU guard and LiteLLM to load/serve models on demand.
#>

$ErrorActionPreference = "Stop"

$LmsExe = "$env:USERPROFILE\.lmstudio\bin\lms.exe"
if (-not (Test-Path $LmsExe)) {
    $found = Get-Command lms.exe -ErrorAction SilentlyContinue
    if ($found) {
        $LmsExe = $found.Source
    } else {
        throw "lms.exe not found in $LmsExe or PATH."
    }
}

# Check if server is already responding
try {
    $res = Invoke-RestMethod -Uri "http://127.0.0.1:1234/v1/models" -TimeoutSec 2 -NoProxy -ErrorAction Stop
    if ($res) {
        exit 0
    }
} catch {
    # Not running, proceed with starting
}

& $LmsExe server start --bind 127.0.0.1 --port 1234
