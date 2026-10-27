# ==============================================================================
# Sovereign AI Mesh - Intelligent GPU & VRAM Guard for Windows (miniwin)
# Declarative, JSON-configured game eviction and lazy recovery engine.
# Includes Coffee Mode notifications and cross-device mesh alerts.
# ==============================================================================

# Single-instance mutex so boot tasks and login tasks never duplicate the watcher
$mutexName = "Local\VibeSetupGPUGuardMutex"
$createdNew = $false
try {
    $mutex = New-Object System.Threading.Mutex($true, $mutexName, [ref]$createdNew)
    if (-not $createdNew) {
        exit 0
    }
} catch {
    $existing = Get-CimInstance Win32_Process | Where-Object { $_.ProcessId -ne $PID -and $_.CommandLine -match "gpu-guard\.ps1" }
    if ($existing) {
        exit 0
    }
}

# Resolve user paths reliably even when launched at system boot before interactive login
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

# Locate declarative configuration file
$ConfigFile = if (Test-Path "$PSScriptRoot\guard.miniwin.json") {
    "$PSScriptRoot\guard.miniwin.json"
} elseif (Test-Path "C:\Scripts\guard.miniwin.json") {
    "C:\Scripts\guard.miniwin.json"
} else {
    $null
}

if ($ConfigFile) {
    $cfg = Get-Content $ConfigFile -Raw | ConvertFrom-Json
} else {
    $cfg = [PSCustomObject]@{
        required_free_vram_mb = 11000
        model_key = "qwen2.5-coder-14b-instruct@q5_k_m"
        model_identifier = "qwen2.5-coder-14b-instruct"
        context_length = 16384
        resume_after_seconds = 60
        poll_interval_seconds = 5
        target_games = @("Wow", "WowClassic", "WowT", "WowB", "RobloxPlayerBeta", "Roblox", "Minecraft.Windows", "javaw", "FortniteClient-Win64-Shipping", "FortniteLauncher", "flux", "comfyui")
        target_paths = @("D:\World of Warcraft\", "steamapps\common", "Epic Games", "Roblox")
        log_file = "C:\Scripts\gpu-guard.log"
    }
}

$LogFile = $cfg.log_file
function Log-Msg ($msg) {
    $line = "[$((Get-Date).ToString('yyyy-MM-dd HH:mm:ss'))] $msg"
    Write-Host $line
    Add-Content -Path $LogFile -Value $line -Encoding UTF8 -ErrorAction SilentlyContinue
}

function Send-MeshNotification ($title, $msg) {
    $notifyScript = "C:\Scripts\vibe-notify.ps1"
    if (Test-Path $notifyScript) {
        Start-Job -ScriptBlock {
            param($s, $t, $m)
            powershell.exe -NoProfile -ExecutionPolicy Bypass -File $s -Title $t -Message $m -Sync 1
        } -ArgumentList $notifyScript, $title, $msg | Out-Null
    }
}

function Get-FreeVRAM {
    $freeMb = & nvidia-smi --query-gpu=memory.free --format=csv,noheader,nounits 2>$null
    if ($freeMb) {
        return [int]($freeMb.Trim())
    }
    return 0
}

function Ensure-VibeServer {
    $vibeProc = Get-CimInstance Win32_Process -ErrorAction SilentlyContinue | Where-Object { $_.CommandLine -like "*vibe-server.py*" }
    if (-not $vibeProc) {
        $serverScript = "C:\Scripts\vibe-server.py"
        if (Test-Path $serverScript) {
            $py = (Get-Command python.exe -ErrorAction SilentlyContinue).Source
            if (-not $py) { $py = "python.exe" }
            Start-Process -FilePath $py -ArgumentList "`"$serverScript`"" -WindowStyle Hidden
            Log-Msg "vibe-img mobile gateway auto-started in background."
        }
    }
}

function Test-GameOrExclusiveWorkload {
    # 1. Check known process names (Games + Image Generation Pipelines)
    if ($cfg.target_games) {
        $proc = Get-Process -Name $cfg.target_games -ErrorAction SilentlyContinue
        if ($proc) {
            return "Active Process: $($proc[0].Name)"
        }
    }

    # 2. Check Steam active game registry key
    $steamReg = Get-ItemProperty -Path "HKCU:\Software\Valve\Steam" -Name "RunningAppID" -ErrorAction SilentlyContinue
    if ($steamReg -and $steamReg.RunningAppID -gt 0) {
        return "Steam Game Active (AppID: $($steamReg.RunningAppID))"
    }

    # 3. Check processes originating from known game / workload directories
    if ($cfg.target_paths) {
        $gamePathProc = Get-Process | Where-Object {
            if (-not $_.Path) { return $false }
            $p = $_.Path
            $matched = $false
            foreach ($tp in $cfg.target_paths) {
                if ($p.StartsWith($tp, [System.StringComparison]::OrdinalIgnoreCase) -or $p -like "*$tp*") {
                    $matched = $true
                    break
                }
            }
            $matched -and ($_.Name -notmatch "Steam|EpicGamesLauncher|Battle\.net|CrashReport|WowVoiceProxy|Explorer")
        }
        if ($gamePathProc) {
            return "Game Path Detected: $($gamePathProc[0].Path)"
        }
    }

    return $null
}

$ServerActive = [bool]((& lms ps 2>$null) -match $cfg.model_identifier)
$initialFree = Get-FreeVRAM
$LastBusyTime = $null
$LastCooldownLogged = $null
$LastVibeCheck = $null

# Ensure vibe-img mobile server is running hands-off on boot
Ensure-VibeServer
$LastVibeCheck = Get-Date

Log-Msg "=== GPU Guard Started (miniwin, PID: $PID, Active: $ServerActive, FreeVRAM: $initialFree MB, Cooldown: $($cfg.resume_after_seconds)s) ==="

while ($true) {
    if (-not $LastVibeCheck -or ((Get-Date) - $LastVibeCheck).TotalSeconds -ge 60) {
        Ensure-VibeServer
        $LastVibeCheck = Get-Date
    }

    $busyReason = Test-GameOrExclusiveWorkload
    $freeVram = Get-FreeVRAM

    if ($busyReason) {
        $LastBusyTime = Get-Date
        if ($ServerActive) {
            Log-Msg "$busyReason -> Stopping LM Studio Server & freeing 100% VRAM. Instant failover active."
            Send-MeshNotification "Sovereign AI Mesh 🎮" "$busyReason. Freeing RTX 5080 — coding routed to Mac."
            lms unload --all 2>$null
            lms server stop 2>$null
            $ServerActive = $false
        }
    } else {
        # Check if we are in lazy recovery cooldown period
        $inCooldown = $false
        if ($LastBusyTime) {
            $elapsedSec = ((Get-Date) - $LastBusyTime).TotalSeconds
            if ($elapsedSec -lt $cfg.resume_after_seconds) {
                $inCooldown = $true
                $remainingSec = [math]::Ceiling($cfg.resume_after_seconds - $elapsedSec)
                if (-not $LastCooldownLogged -or ((Get-Date) - $LastCooldownLogged).TotalSeconds -ge 15) {
                    Log-Msg "Lazy Recovery: Game/workload ended. Waiting ${remainingSec}s before re-evaluating VRAM..."
                    $LastCooldownLogged = Get-Date
                }
            } else {
                $LastBusyTime = $null
                $LastCooldownLogged = $null
            }
        }

        if (-not $inCooldown) {
            if (-not $ServerActive) {
                if ($freeVram -ge $cfg.required_free_vram_mb) {
                    Log-Msg "GPU Free ($freeVram MB available). Starting LM Studio Server & loading $($cfg.model_identifier)..."
                    lms server start --port 1234 --bind 0.0.0.0 2>$null
                    lms load $cfg.model_key --identifier $cfg.model_identifier --gpu max --context-length $cfg.context_length --parallel 1 -y 2>$null
                    $ServerActive = $true
                    Log-Msg "LM Studio Server active on 0.0.0.0:1234 ($($cfg.model_identifier) loaded)."
                    Send-MeshNotification "Sovereign AI Mesh ⚡" "RTX 5080 speed node restored ($($cfg.model_identifier) loaded)."
                } else {
                    if (-not $LastCooldownLogged -or ((Get-Date) - $LastCooldownLogged).TotalSeconds -ge 30) {
                        Log-Msg "Waiting for VRAM: Only $freeVram MB free (need $($cfg.required_free_vram_mb) MB). Mesh failover active."
                        $LastCooldownLogged = Get-Date
                    }
                }
            } elseif ($ServerActive -and $freeVram -lt 100) {
                Log-Msg "VRAM pressure detected ($freeVram MB free). Evicting model to protect system stability..."
                lms unload --all 2>$null
                lms server stop 2>$null
                $ServerActive = $false
            }
        }
    }

    Start-Sleep -Seconds $cfg.poll_interval_seconds
}
