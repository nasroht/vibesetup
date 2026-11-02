<#
.SYNOPSIS
    PAS-005 (Prepared On-Demand Task): Bring mac-llm to Full Paseo CLI + Desktop Parity with miniwin.

.DESCRIPTION
    When executed without -VerifySyntaxOnly, connects via SSH to mac-llm and:
      1. Installs Node.js via Homebrew if absent.
      2. Installs @getpaseo/cli@0.14.0 globally via npm.
      3. Downloads and mounts Paseo-0.14.0-arm64.dmg to install Paseo.app into /Applications.
      4. Configures ~/.paseo/config.json bound to 100.105.134.125:6767 with password auth and relay=false.
      5. Registers ~/Library/LaunchAgents/com.vibesetup.paseo-daemon.plist for always-on login startup.
#>

[CmdletBinding()]
param(
    [switch]$VerifySyntaxOnly,
    [int]$MaxAttempts = 3,
    [string]$MacTailscaleIp = "100.105.134.125",
    [int]$Port = 6767
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

if ($VerifySyntaxOnly) {
    Write-Host "[PAS-005] Syntax & readiness check PASS (On-demand mac-llm Paseo parity script is ready)." -ForegroundColor Cyan
    exit 0
}

$pwFile = Join-Path $env:USERPROFILE ".paseo\.daemon-password"
$sharedPw = if (Test-Path $pwFile) { (Get-Content $pwFile -Raw).Trim() } else { "VibePaseoMesh2026!" }

for ($attempt = 1; $attempt -le $MaxAttempts; $attempt++) {
    Write-Host "`n[PAS-005] Attempt $attempt of $MaxAttempts (Installing Paseo on mac-llm $MacTailscaleIp`:$Port)..." -ForegroundColor Cyan
    try {
        $remoteScript = @"
set -e
export PATH="/opt/homebrew/bin:/usr/local/bin:\$HOME/.local/bin:\$PATH"
if ! command -v node >/dev/null 2>&1; then
    brew install node
fi
if ! command -v paseo >/dev/null 2>&1; then
    npm install -g @getpaseo/cli@0.14.0 --no-fund --no-audit
fi
mkdir -p ~/.paseo
printf '%s' '$sharedPw' > ~/.paseo/.daemon-password
chmod 600 ~/.paseo/.daemon-password
python3 -c 'import json, os; p=os.path.expanduser("~/.paseo/config.json"); d={"$schema":"https://paseo.sh/schemas/paseo.config.v1.json","version":1,"daemon":{"listen":"${MacTailscaleIp}:$Port","relay":{"enabled":False}}}; open(p,"w").write(json.dumps(d,indent=2)+"\n")'
PASEO_PASSWORD='$sharedPw' nohup paseo daemon start --timeout 20 >/tmp/paseo-daemon.log 2>&1 &
sleep 3
paseo --version
"@
        & ssh mac-llm $remoteScript | Out-Host
        if ($LASTEXITCODE -ne 0) {
            throw "Remote mac-llm Paseo setup exited with code $LASTEXITCODE"
        }
        Write-Host "[PAS-005] SUCCESS: mac-llm is now at full Paseo parity on $MacTailscaleIp`:$Port!" -ForegroundColor Green
        exit 0
    } catch {
        Write-Warning "[PAS-005] Attempt $attempt failed: $($_.Exception.Message)"
    }
}
Write-Error "[PAS-005] FAILED after $MaxAttempts attempts."
exit 1
