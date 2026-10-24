# Single-instance mutex so boot tasks and login tasks never duplicate the watcher
$mutexName = "Global\VibeSetupVRAMGuardMutex"
$createdNew = $false
$mutex = New-Object System.Threading.Mutex($true, $mutexName, [ref]$createdNew)
if (-not $createdNew) {
    Write-Host "vram-guard.ps1 is already running. Exiting duplicate instance."
    exit 0
}

# Resolve user paths reliably even when launched at system boot before interactive login
$TargetUserHome = if ($env:USERNAME -eq "SYSTEM" -or -not (Test-Path "$HOME\.lmstudio")) { "C:\Users\tingh" } else { $HOME }
$TargetLocalAppData = "$TargetUserHome\AppData\Local"
$env:USERPROFILE = $TargetUserHome
$env:HOME = $TargetUserHome
$env:LOCALAPPDATA = $TargetLocalAppData
$env:PATH = "$TargetUserHome\.lmstudio\bin;$TargetLocalAppData\Programs\LM Studio\resources\app\.webpack;$env:PATH"

# Thresholds for RTX 5080 (16,384 MB Total VRAM)
# Qwen 14B Q6_K (12.12 GB) + 16k context takes ~14,000 MB (~15,650 MB total with Windows DWM, leaving ~320 MB free).
# Require at least 12,500 MB of FREE VRAM before loading the model from an unloaded state.
$RequiredFreeVRAM_MB = 12500
$ModelIdentifier = "qwen2.5-coder-14b-instruct"
$WoWInstallPath = "D:\World of Warcraft\"
$ServerActive = [bool]((& lms ps 2>$null) -match $ModelIdentifier)

function Test-GameOrVramBusy {
    # Check if World of Warcraft is running from D:\World of Warcraft\ (or by process name)
    $wowProc = Get-Process -Name @("Wow", "WowClassic", "WowT", "WowB") -ErrorAction SilentlyContinue
    if ($wowProc) {
        return "World of Warcraft Active ($($wowProc[0].Name))"
    }

    # Check if ANY Steam game is running via Steam's official Registry key
    $steamReg = Get-ItemProperty -Path "HKCU:\Software\Valve\Steam" -Name "RunningAppID" -ErrorAction SilentlyContinue
    if ($steamReg -and $steamReg.RunningAppID -gt 0) {
        return "Steam Game Active (AppID: $($steamReg.RunningAppID))"
    }

    # Check if any running executable is launched from D:\World of Warcraft\, Steamapps, or Epic Games
    $gamePathProc = Get-Process | Where-Object {
        $_.Path -and (
            $_.Path.StartsWith($WoWInstallPath, [System.StringComparison]::OrdinalIgnoreCase) -or
            $_.Path -match "steamapps\\common|Epic Games"
        ) -and $_.Name -notmatch "Steam|EpicGamesLauncher|Battle\.net|CrashReport|WowVoiceProxy"
    }
    if ($gamePathProc) {
        return "Game Path Detected ($($gamePathProc[0].Path))"
    }

    return $null
}

function Get-FreeVRAM {
    # Queries RTX 5080 free VRAM in megabytes via nvidia-smi
    $freeMb = & nvidia-smi --query-gpu=memory.free --format=csv,noheader,nounits 2>$null
    return [int]($freeMb.Trim())
}

Write-Host "Starting RTX 5080 Smart VRAM & Game Guard (Model already active: $ServerActive)..."

while ($true) {
    $busyReason = Test-GameOrVramBusy
    $freeVram = Get-FreeVRAM

    if ($busyReason) {
        if ($ServerActive) {
            Write-Host "[$((Get-Date).ToString('HH:mm:ss'))] $busyReason -> Stopping LM Studio Server & freeing 100% VRAM. Routing to MacBook..."
            lms unload --all 2>$null
            lms server stop 2>$null
            $ServerActive = $false
        }
    } else {
        # No game is running. Check if the RTX 5080 has enough free VRAM
        if (-not $ServerActive) {
            if ($freeVram -ge $RequiredFreeVRAM_MB) {
                Write-Host "[$((Get-Date).ToString('HH:mm:ss'))] GPU Free ($freeVram MB available). Starting LM Studio Server & loading 14B..."
                lms server start --port 1234 --bind 0.0.0.0 2>$null
                lms load $ModelIdentifier --gpu max --context-length 16384 --parallel 1 -y 2>$null
                $ServerActive = $true
            } else {
                Write-Host "[$((Get-Date).ToString('HH:mm:ss'))] Waiting for VRAM: Only $freeVram MB free (need $RequiredFreeVRAM_MB MB). Staying on MacBook..."
            }
        } elseif ($ServerActive -and $freeVram -lt 100) {
            # Safety valve: If free VRAM drops below 100MB while loaded, evict immediately
            Write-Host "[$((Get-Date).ToString('HH:mm:ss'))] VRAM pressure detected ($freeVram MB free). Unloading LLM to protect system stability..."
            lms unload --all 2>$null
            lms server stop 2>$null
            $ServerActive = $false
        }
    }

    Start-Sleep -Seconds 5
}
