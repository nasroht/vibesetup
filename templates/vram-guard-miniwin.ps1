# ==============================================================================
# VRAM Guard for miniwin (NVIDIA GeForce RTX 5080 - 16303 MB VRAM)
# Automatically rendered by scripts/render_configs.py
# ==============================================================================

$mutexName = "Global\VibeSetupVRAMGuardMutex"
$createdNew = $false
$mutex = New-Object System.Threading.Mutex($true, $mutexName, [ref]$createdNew)
if (-not $createdNew) { exit 0 }

$TargetUserHome = if ($env:USERNAME -ne "SYSTEM" -and (Test-Path "$HOME\.lmstudio")) {
    $HOME
} else {
    $resolved = $null
    foreach ($u in @("nasroht", "tingh")) {
        if (Test-Path "C:\Users\$u\.lmstudio") {
            $resolved = "C:\Users\$u"
            break
        }
    }
    if (-not $resolved) {
        $candidate = Get-ChildItem -Directory "C:\Users" -ErrorAction SilentlyContinue | Where-Object { Test-Path "$($_.FullName)\.lmstudio" } | Select-Object -First 1
        $resolved = if ($candidate) { $candidate.FullName } else { "$HOME" }
    }
    $resolved
}
$TargetLocalAppData = "$TargetUserHome\AppData\Local"
$env:USERPROFILE = $TargetUserHome
$env:HOME = $TargetUserHome
$env:LOCALAPPDATA = $TargetLocalAppData
$env:PATH = "$TargetUserHome\.lmstudio\bin;$TargetLocalAppData\Programs\LM Studio\resources\app\.webpack;$env:PATH"

$LogFile = "C:\\Scripts\\vram-guard.log"
function Log-Msg ($msg) {
    $line = "[$((Get-Date).ToString('yyyy-MM-dd HH:mm:ss'))] $msg"
    Write-Host $line
    Add-Content -Path $LogFile -Value $line -Encoding UTF8 -ErrorAction SilentlyContinue
}

$RequiredFreeVRAM_MB = 11000
$ModelKey = "qwen2.5-coder-14b-instruct@q5_k_m"
$ModelIdentifier = "qwen2.5-coder-14b-instruct"
$ContextLength = 16384
$WoWInstallPath = "D:\World of Warcraft\"
$ServerActive = [bool]((& lms ps 2>$null) -match $ModelIdentifier)

function Test-GameOrVramBusy {
    $wowProc = Get-Process -Name @("Wow", "WowClassic", "WowT", "WowB") -ErrorAction SilentlyContinue
    if ($wowProc) { return "World of Warcraft Active ($($wowProc[0].Name))" }

    $steamReg = Get-ItemProperty -Path "HKCU:\Software\Valve\Steam" -Name "RunningAppID" -ErrorAction SilentlyContinue
    if ($steamReg -and $steamReg.RunningAppID -gt 0) { return "Steam Game Active (AppID: $($steamReg.RunningAppID))" }

    $gamePathProc = Get-Process | Where-Object {
        $_.Path -and (
            $_.Path.StartsWith($WoWInstallPath, [System.StringComparison]::OrdinalIgnoreCase) -or
            $_.Path -match "steamapps\\common|Epic Games"
        ) -and $_.Name -notmatch "Steam|EpicGamesLauncher|Battle\.net|CrashReport|WowVoiceProxy"
    }
    if ($gamePathProc) { return "Game Path Detected ($($gamePathProc[0].Path))" }

    return $null
}

function Get-FreeVRAM {
    $freeMb = & nvidia-smi --query-gpu=memory.free --format=csv,noheader,nounits 2>$null
    return [int]($freeMb.Trim())
}

$initialFree = Get-FreeVRAM
Log-Msg "=== VRAM Guard Started (miniwin, PID: $PID, Active: $ServerActive, FreeVRAM: $initialFree MB) ==="

while ($true) {
    $busyReason = Test-GameOrVramBusy
    $freeVram = Get-FreeVRAM

    if ($busyReason) {
        if ($ServerActive) {
            Log-Msg "$busyReason -> Stopping LM Studio Server & freeing 100% VRAM. Routing to Mesh..."
            lms unload --all 2>$null
            lms server stop 2>$null
            $ServerActive = $false
        }
    } else {
        if (-not $ServerActive) {
            if ($freeVram -ge $RequiredFreeVRAM_MB) {
                Log-Msg "GPU Free ($freeVram MB available). Starting LM Studio Server & loading $ModelIdentifier..."
                lms server start --port 1234 --bind 0.0.0.0 2>$null
                lms load $ModelKey --identifier $ModelIdentifier --gpu max --context-length $ContextLength --parallel 1 -y 2>$null
                $ServerActive = $true
                Log-Msg "LM Studio Server active on 0.0.0.0:1234 ($ModelIdentifier loaded)."
            } else {
                Log-Msg "Waiting for VRAM: Only $freeVram MB free (need $RequiredFreeVRAM_MB MB). Staying on Mesh..."
            }
        } elseif ($ServerActive -and $freeVram -lt 100) {
            Log-Msg "VRAM pressure detected ($freeVram MB free). Evicting model to protect system stability..."
            lms unload --all 2>$null
            lms server stop 2>$null
            $ServerActive = $false
        }
    }

    Start-Sleep -Seconds 5
}
