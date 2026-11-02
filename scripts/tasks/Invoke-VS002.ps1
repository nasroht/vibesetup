<#
.SYNOPSIS
    VS-002: Capture Runtime Topology, Component & Trust Inventory using deterministic probes + vibe-fast (miniwin).

.DESCRIPTION
    Collects live system state from miniwin and mac-llm (GPU VRAM, listening ports, port 38429 availability,
    LM Studio residency, LiteLLM gateway status, and host drift check), saves raw telemetry to
    docs/inventory/runtime-telemetry-snapshot.json, and uses model 'fast' (vibe-fast on RTX 5080)
    with a 3-attempt validation loop to produce docs/inventory/miniwin-runtime-inventory.md.
#>

[CmdletBinding()]
param(
    [int]$MaxAttempts = 3
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$invDir = Join-Path $repoRoot "docs\inventory"
$jsonSnapshotPath = Join-Path $invDir "runtime-telemetry-snapshot.json"
$mdInventoryPath = Join-Path $invDir "miniwin-runtime-inventory.md"
$askScript = Join-Path $repoRoot "scripts\ask_model.py"
$renderScript = Join-Path $repoRoot "scripts\render_configs.py"

if (-not (Test-Path $invDir)) {
    New-Item -ItemType Directory -Force -Path $invDir | Out-Null
}

Write-Host "`n[VS-002] Collecting deterministic telemetry from miniwin and mac-llm..." -ForegroundColor Cyan

# 1. GPU Telemetry on miniwin
$gpuInfo = try {
    (& nvidia-smi --query-gpu=name,memory.total,memory.used,memory.free,driver_version --format=csv,noheader 2>$null) -join "; "
} catch { "Unavailable" }

# 2. Listening ports of interest on miniwin
$targetPorts = @(1234, 4000, 8080, 8188, 18801, 38429)
$portStates = [ordered]@{}
foreach ($p in $targetPorts) {
    $conns = Get-NetTCPConnection -LocalPort $p -State Listen -ErrorAction SilentlyContinue
    if ($conns) {
        $addrs = ($conns | Select-Object -ExpandProperty LocalAddress -Unique) -join ","
        $pids = ($conns | Select-Object -ExpandProperty OwningProcess -Unique) -join ","
        $portStates["$p"] = "LISTENING on [$addrs] (PID: $pids)"
    } else {
        $portStates["$p"] = "FREE"
    }
}

# 3. Local LM Studio status on miniwin
$miniwinLms = try { (& lms status 2>$null) -join " | " } catch { "Unavailable" }

# 4. Host Drift Check
$driftOut = try { (& python $renderScript --check-drift 2>&1) -join "`n" } catch { "Error running drift check" }
$driftClean = ($driftOut -match "0 drift detected")

# 5. Remote mac-llm status via SSH
$macStatus = try {
    (& ssh -o ConnectTimeout=5 mac-llm 'export PATH="$HOME/.local/bin:$HOME/.lmstudio/bin:$PATH"; echo "LMS:"; lms status; echo "LITELLM:"; pgrep -lf litellm' 2>$null) -join "`n"
} catch { "SSH unreachable" }

$snapshot = [ordered]@{
    captured_utc = (Get-Date).ToUniversalTime().ToString("o")
    miniwin = [ordered]@{
        hostname = $env:COMPUTERNAME
        os = [System.Environment]::OSVersion.VersionString
        gpu = $gpuInfo
        lms_status = $miniwinLms
        ports = $portStates
        kandev_port_38429_available = ($portStates["38429"] -eq "FREE")
        host_drift_zero = $driftClean
    }
    mac_llm = [ordered]@{
        raw_status = $macStatus
    }
}

$snapshot | ConvertTo-Json -Depth 6 | Set-Content -Path $jsonSnapshotPath -Encoding UTF8
Write-Host "[VS-002] Saved telemetry snapshot -> $jsonSnapshotPath" -ForegroundColor Gray

$lastError = ""
for ($attempt = 1; $attempt -le $MaxAttempts; $attempt++) {
    Write-Host "[VS-002] Attempt $attempt of $MaxAttempts (Model: fast / miniwin)..." -ForegroundColor Green

    $prompt = @"
Using the attached runtime telemetry JSON snapshot, generate a structured Markdown document titled:
'# VibeSetup Runtime Topology & Trust Inventory (Phase 0 Baseline)'

Include the following exact sections:
1. ## Executive Summary & Timestamp
2. ## Node 1: miniwin (Windows 11 / RTX 5080) — Hardware, Resident Models, and Listening Ports Table
3. ## Node 2: mac-llm (macOS M2 Pro) — Gateway, Dispatcher, and Resident MLX Models
4. ## Kandev Candidate Port & Perimeter Verification (Confirm port 38429 status and 127.0.0.1 loopback requirement)
5. ## Template vs. Deployed Host Drift Status (Report the result of render_configs.py --check-drift)
6. ## Security & Trust Boundaries (Owner-only administrative identity, family WebUI isolation, zero automatic cloud spending)
"@

    if ($lastError) {
        $prompt += "`n`nCORRECTION REQUIRED: $lastError"
    }

    try {
        & python $askScript -m fast -i $jsonSnapshotPath -o $mdInventoryPath --max-tokens 4096 $prompt
        if ($LASTEXITCODE -ne 0) {
            throw "ask_model.py exited with code $LASTEXITCODE"
        }

        if (-not (Test-Path $mdInventoryPath)) {
            throw "Markdown inventory was not created at $mdInventoryPath"
        }

        $content = Get-Content $mdInventoryPath -Raw -Encoding UTF8
        if ($content.Length -lt 600) {
            throw "Inventory report is too short ($($content.Length) chars)."
        }

        foreach ($req in @("miniwin", "mac-llm", "38429", "127.0.0.1")) {
            if ($content -notmatch [regex]::Escape($req)) {
                throw "Inventory report missing required reference: $req"
            }
        }

        Write-Host "[VS-002] SUCCESS: Validated $mdInventoryPath ($($content.Length) chars)." -ForegroundColor Green
        exit 0
    } catch {
        $lastError = $_.Exception.Message
        Write-Warning "[VS-002] Attempt $attempt failed: $lastError"
    }
}

Write-Error "[VS-002] FAILED after $MaxAttempts attempts. Human intervention required. Last error: $lastError"
exit 1
