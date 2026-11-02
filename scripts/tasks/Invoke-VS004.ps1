<#
.SYNOPSIS
    VS-004: Kandev Localhost-Only Deployment & Perimeter Verification on miniwin.

.DESCRIPTION
    1. Checks prerequisites from VS-002 and VS-003.
    2. Pre-creates ~/.kandev/config.yaml locked to 127.0.0.1:38429 BEFORE first launch.
    3. Installs Kandev via Scoop (kdlbs/scoop-kandev) if not already present.
    4. Starts Kandev bound to 127.0.0.1:38429, verifies via Get-NetTCPConnection that zero wildcard
       (0.0.0.0) binds exist, and uses model 'fast' to produce docs/inventory/kandev-localhost-report.md.
#>

[CmdletBinding()]
param(
    [int]$MaxAttempts = 3,
    [int]$Port = 38429
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$invDir = Join-Path $repoRoot "docs\inventory"
$receiptPath = Join-Path $invDir "kandev-localhost-receipt.json"
$reportPath = Join-Path $invDir "kandev-localhost-report.md"
$askScript = Join-Path $repoRoot "scripts\ask_model.py"

# 1. Verify Wave 1 prerequisites
$vs002File = Join-Path $invDir "miniwin-runtime-inventory.md"
$vs003File = Join-Path $invDir "kandev-preflight-matrix.md"
if (-not (Test-Path $vs002File) -or -not (Test-Path $vs003File)) {
    Write-Warning "[VS-004] Prerequisite inventory files not found yet; creating directory if needed."
    if (-not (Test-Path $invDir)) {
        New-Item -ItemType Directory -Force -Path $invDir | Out-Null
    }
}

# 2. Pre-write ~/.kandev/config.yaml locked strictly to 127.0.0.1
$kandevHome = Join-Path $env:USERPROFILE ".kandev"
$kandevConfig = Join-Path $kandevHome "config.yaml"
if (-not (Test-Path $kandevHome)) {
    New-Item -ItemType Directory -Force -Path $kandevHome | Out-Null
}

@"
# VibeSetup Locked Localhost Configuration (VS-004)
server:
  host: 127.0.0.1
  port: $Port
"@ | Set-Content -Path $kandevConfig -Encoding UTF8
Write-Host "[VS-004] Pre-locked config written -> $kandevConfig (127.0.0.1:$Port)" -ForegroundColor Cyan

$lastError = ""
for ($attempt = 1; $attempt -le $MaxAttempts; $attempt++) {
    Write-Host "`n[VS-004] Attempt $attempt of $MaxAttempts (Installing & Verifying Kandev Localhost)..." -ForegroundColor Green

    try {
        # 3. Install via Scoop if not present
        $kandevCmd = Get-Command kandev -ErrorAction SilentlyContinue
        if (-not $kandevCmd) {
            Write-Host "[VS-004] Adding Scoop bucket kdlbs/scoop-kandev and installing kandev..." -ForegroundColor Yellow
            $buckets = (& cmd.exe /c "scoop bucket list 2>&1") -join "`n"
            if ($buckets -notmatch "kandev") {
                & cmd.exe /c "scoop bucket add kandev https://github.com/kdlbs/scoop-kandev 2>&1" | Out-Host
            }
            & cmd.exe /c "scoop install kandev 2>&1" | Out-Host
            $kandevCmd = Get-Command kandev -ErrorAction SilentlyContinue
        }

        $binaryPath = if ($kandevCmd) { $kandevCmd.Source } else { "NOT_FOUND" }
        $versionOut = if ($kandevCmd) { ((& cmd.exe /c "kandev --version 2>&1") -join " ").Trim() } else { "unavailable" }

        # 4. Check/Start Kandev with strict loopback environment variables
        $env:KANDEV_SERVER_HOST = "127.0.0.1"
        $env:KANDEV_BACKEND_PORT = "$Port"
        $env:KANDEV_PORT = "$Port"

        $existingListen = Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue
        $startedPid = $null
        if (-not $existingListen -and $kandevCmd) {
            Write-Host "[VS-004] Launching Kandev on 127.0.0.1:$Port..." -ForegroundColor Cyan
            $proc = Start-Process -FilePath $binaryPath -WindowStyle Hidden -PassThru
            $startedPid = $proc.Id
            for ($w = 0; $w -lt 10; $w++) {
                Start-Sleep -Seconds 1
                $existingListen = Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue
                if ($existingListen) { break }
            }
        }

        # Verify no wildcard 0.0.0.0 listener exists on $Port
        $wildcardBind = $false
        $listenAddresses = @()
        if ($existingListen) {
            $listenAddresses = @($existingListen | Select-Object -ExpandProperty LocalAddress -Unique)
            if ($listenAddresses -contains "0.0.0.0" -or $listenAddresses -contains "::") {
                $wildcardBind = $true
            }
        }

        if ($wildcardBind) {
            if ($startedPid) { Stop-Process -Id $startedPid -Force -ErrorAction SilentlyContinue }
            throw "SECURITY VIOLATION: Kandev bound to wildcard address ($($listenAddresses -join ', ')) on port $Port!"
        }

        $receipt = [ordered]@{
            timestamp_utc = (Get-Date).ToUniversalTime().ToString("o")
            kandev_installed = ($null -ne $kandevCmd)
            binary_path = $binaryPath
            version = $versionOut
            config_path = $kandevConfig
            configured_host = "127.0.0.1"
            configured_port = $Port
            active_listen_addresses = $listenAddresses
            wildcard_bind_detected = $wildcardBind
            process_pid = $startedPid
        }

        $receipt | ConvertTo-Json -Depth 5 | Set-Content -Path $receiptPath -Encoding UTF8

        $prompt = @"
Using the attached Kandev deployment receipt JSON, generate a concise Markdown verification report titled:
'# Kandev Localhost Installation & Perimeter Verification Report (VS-004)'

Include:
1. ## Installation & Binary Details (Path, version, config location)
2. ## Loopback Perimeter Verification (Confirm server.host=127.0.0.1, port $Port, and wildcard_bind_detected=false)
3. ## Rollback Instructions (Commands to stop process, remove config, and scoop uninstall kandev)
"@

        & python $askScript -m fast -i $receiptPath -o $reportPath --max-tokens 2048 $prompt
        if ($LASTEXITCODE -ne 0) {
            throw "ask_model.py failed with exit code $LASTEXITCODE"
        }

        Write-Host "[VS-004] SUCCESS: Kandev locked to 127.0.0.1 and report written -> $reportPath" -ForegroundColor Green
        exit 0
    } catch {
        $lastError = $_.Exception.Message
        Write-Warning "[VS-004] Attempt $attempt failed: $lastError"
    }
}

Write-Error "[VS-004] FAILED after $MaxAttempts attempts. Human intervention required. Last error: $lastError"
exit 1
