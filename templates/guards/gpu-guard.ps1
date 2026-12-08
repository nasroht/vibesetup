# ==============================================================================
# Sovereign AI Mesh - Intelligent GPU & VRAM Guard for Windows (miniwin)
# Declarative recovery observer. Eviction requires ownership this runtime lacks.
# Recovery only; automatic failover and unproven model eviction are disabled.
# Requires PowerShell 7 and an already-running LM Studio loopback API.
param([switch]$Once)
$ErrorActionPreference = "Stop"
. "$PSScriptRoot/guard-lifecycle.ps1"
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
    throw 'Cannot acquire guard mutex; refusing recovery without exclusion'
}

# Resolve user paths reliably even when launched at system boot before interactive login
$TargetUserHome = if ($env:USERNAME -ne "SYSTEM" -and (Test-Path "$HOME\.lmstudio")) {
    $HOME
} else {
    $resolved = $null
    foreach ($u in @("nasroht")) {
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

if (-not $ConfigFile) { throw 'Missing guard.miniwin.json; refusing guessed recovery configuration' }
$cfg = Get-Content $ConfigFile -Raw | ConvertFrom-Json -ErrorAction Stop

$LogFile = $cfg.log_file
$RecoveryJournal = "$LogFile.recovery-pending.json"
if (Test-Path -LiteralPath $RecoveryJournal) {
    throw "Incomplete recovery journal $RecoveryJournal; reconcile actual models before restarting guard. No automatic retry."
}
function Save-GuardRecoveryJournal {
    param($Phase, $Config)
    if ($Phase -eq 'STARTED') {
        $record = @{
            status = 'IN_PROGRESS'; pid = $PID; at = (Get-Date).ToUniversalTime().ToString('o')
            model_key = $Config.model_key; identifier = $Config.model_identifier
            context = $Config.context_length; parallel = 1; original_models = @()
            quantization = $Config.expected_quantization
            deadline = (Get-Date).ToUniversalTime().AddMinutes(5).ToString('o')
            rollback = 'Do not unload or retry. Inspect lms ps --json and loopback metadata; reconcile manually. No server or unrelated model changes.'
        } | ConvertTo-Json -Depth 4
        [void]($record | ConvertFrom-Json -ErrorAction Stop)
        $stream = [IO.File]::Open("$RecoveryJournal.tmp", [IO.FileMode]::Create, [IO.FileAccess]::Write, [IO.FileShare]::None)
        try {
            $bytes = [Text.Encoding]::UTF8.GetBytes($record)
            $stream.Write($bytes, 0, $bytes.Length)
            $stream.Flush($true)
        } finally { $stream.Dispose() }
        Move-Item -LiteralPath "$RecoveryJournal.tmp" -Destination $RecoveryJournal -Force -ErrorAction Stop
    } elseif ($Phase -eq 'VERIFIED') {
        Remove-Item -LiteralPath $RecoveryJournal -ErrorAction Stop
    } else { throw 'Unknown recovery journal phase' }
}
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
            powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File $s -Title $t -Message $m -Sync 1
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
    if (Test-Path "$PSScriptRoot\vibe-image.maintenance") { return }
    $vibeProc = Get-CimInstance Win32_Process -ErrorAction SilentlyContinue | Where-Object { $_.CommandLine -like "*vibe-server.py*" }
    if (-not $vibeProc) {
        $serverScript = "C:\Scripts\vibe-server.py"
        if (Test-Path $serverScript) {
            $py = (Get-Command python.exe -ErrorAction SilentlyContinue).Source
            if (-not $py) { $py = "python.exe" }
            Start-Process -FilePath $py -ArgumentList "`"$serverScript`" --port 8801" -WindowStyle Hidden
            Log-Msg "vibe-img mobile gateway auto-started in background."
        }
    }
}

function Test-GuardTargetPathProcess {
    param([string]$ProcessName, [string]$ProcessPath, [string[]]$TargetPaths)
    if (-not $ProcessPath -or -not $TargetPaths) { return $false }
    $matched = $false
    foreach ($tp in $TargetPaths) {
        if ($ProcessPath.StartsWith($tp, [System.StringComparison]::OrdinalIgnoreCase) -or $ProcessPath -like "*$tp*") {
            $matched = $true
            break
        }
    }
    if (-not $matched) { return $false }
    if ($ProcessPath -match '(?i)[\\/]Epic Games[\\/](?:Launcher|Epic Online Services)[\\/]') {
        return $false
    }
    return ($ProcessName -notmatch 'Steam|EpicGamesLauncher|EpicWebHelper|EpicOnlineServices|EOSOverlayRenderer|UnrealCEFSubProcess|Battle\.net|CrashReport|WowVoiceProxy|Explorer')
}

function Test-GameOrExclusiveWorkload {
    # 0. Check coordinated image generation lease (vibe-image.active.json) and active diffusion runners
    $leaseFile = Join-Path $PSScriptRoot "vibe-image.active.json"
    if (Test-Path -LiteralPath $leaseFile) {
        try {
            $lease = Get-Content -LiteralPath $leaseFile -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
            if ($lease.pid -gt 0) {
                $leaseProc = Get-Process -Id ([int]$lease.pid) -ErrorAction SilentlyContinue
                if ($leaseProc -and (-not $lease.created_ticks -or $leaseProc.StartTime.ToUniversalTime().Ticks -eq [int64]$lease.created_ticks)) {
                    return "Coordinated Image Lease: $($lease.owner) (PID $($lease.pid))"
                }
            }
            Remove-Item -LiteralPath $leaseFile -Force -ErrorAction SilentlyContinue
        } catch {
            return "Coordinated Image Lease Active ($leaseFile)"
        }
    }

    $imgRunner = Get-CimInstance Win32_Process -Filter "Name = 'python.exe'" -ErrorAction SilentlyContinue | Where-Object {
        $_.CommandLine -match 'flux_runner\.py|sdxl_runner\.py'
    }
    if ($imgRunner) {
        return "Active Diffusion Runner (PID $($imgRunner[0].ProcessId))"
    }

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
            Test-GuardTargetPathProcess -ProcessName $_.Name -ProcessPath $_.Path -TargetPaths $cfg.target_paths
        }
        if ($gamePathProc) {
            return "Game Path Detected: $($gamePathProc[0].Path)"
        }
    }

    return $null
}

function Invoke-GuardBusyPreemption {
    param($Config, [string]$BusyReason)
    if (-not $BusyReason) { return @() }
    if (-not ($Config.PSObject.Properties['evict_on_busy'] -and $Config.evict_on_busy)) { return @() }
    $allowlist = @()
    if ($Config.PSObject.Properties['evict_models'] -and $Config.evict_models) {
        $allowlist = @($Config.evict_models)
    } elseif ($Config.model_identifier) {
        $allowlist = @($Config.model_identifier)
    }
    if (-not $allowlist.Count) { return @() }
    if (-not (Test-GuardApi)) { return @() }
    $unloaded = @()
    try {
        $models = @(Get-GuardModels)
        foreach ($m in $models) {
            $id = [string]$m.identifier
            $key = [string]$m.modelKey
            if (($id -and ($allowlist -contains $id)) -or ($key -and ($allowlist -contains $key))) {
                Invoke-GuardLms -Arguments @('unload', $id) -TimeoutSeconds 30 | Out-Null
                $unloaded += $id
                Log-Msg "Preempted owned LLM '$id' for workload ($BusyReason); LM Studio server preserved."
            }
        }
    } catch {
        Log-Msg "Busy preemption skipped/failed ($BusyReason): $($_.Exception.Message)"
    }
    return $unloaded
}

$GuardState = @{ Ready = $false; Halted = $false; LoadAttempted = $false; Error = $null }
$LastBusyTime = $null
Log-Msg "GPU guard started; existing models are not owned. No automatic failover is configured."
try {
    while ($true) {
        $busyReason = Test-GameOrExclusiveWorkload
        $freeVram = Get-FreeVRAM
        if ($busyReason -or $freeVram -lt 100) {
            if ($busyReason -and (-not $Once) -and $cfg.PSObject.Properties['evict_on_busy'] -and $cfg.evict_on_busy) {
                $evicted = @(Invoke-GuardBusyPreemption $cfg $busyReason)
                if ($evicted.Count -gt 0) {
                    $freeVram = Get-FreeVRAM
                }
            }
            $LastBusyTime = Get-Date
            $GuardState.Ready = $false
            Log-Msg "Recovery deferred for workload/pressure ($busyReason, $freeVram MB free); no model or server changed."
            if ($Once) { throw 'Once acceptance deferred: workload or memory pressure' }
            Start-Sleep -Seconds $cfg.poll_interval_seconds
            continue
        }
        if ($GuardState.Ready) {
            try {
                $resident = @(Get-GuardModels | Where-Object identifier -CEQ $cfg.model_identifier)
                if ($resident.Count -eq 0) {
                    $GuardState.Ready = $false
                    Log-Msg 'Target absent; readiness cleared and recovery will be reconsidered this poll.'
                } elseif ($resident.Count -ne 1 -or -not (Test-GuardIdentity $resident[0] $cfg)) {
                    throw 'Resident identity/configuration changed; manual reconciliation required'
                }
            } catch {
                if ($_.Exception.Message -like 'Resident identity/configuration changed*') { throw }
                $GuardState.Ready = $false
                Log-Msg "Unable to confirm target residency; readiness cleared and recovery deferred until status is available. $($_.Exception.Message)"
            }
        }
        $inCooldown = $LastBusyTime -and (((Get-Date) - $LastBusyTime).TotalSeconds -lt $cfg.resume_after_seconds)
        if (-not $inCooldown) {
            if ($GuardState.Ready) {
                if (-not (Test-GuardTarget $resident[0] $cfg)) {
                    Log-Msg 'Inference active/queued; observing without intervention.'
                }
            } else {
                if (-not (Test-GuardApi)) {
                    Log-Msg 'Waiting for existing loopback API; guard does not start or rebind the server.'
                } else {
                    $models = @(Get-GuardModels)
                    if ($Once -and -not @($models | Where-Object identifier -CEQ $cfg.model_identifier).Count) {
                        throw 'Once acceptance requires an already-loaded incumbent; no load attempted'
                    }
                    if ($models.Count -or $freeVram -ge $cfg.required_free_vram_mb) {
                    $result = Invoke-GuardRecovery $cfg $GuardState { [bool](Test-GameOrExclusiveWorkload) } ${function:Save-GuardRecoveryJournal}
                    Log-Msg "Recovery: $result. No automatic failover is configured."
                    if ($GuardState.Halted) { Log-Msg $GuardState.Error; break }
                    } else {
                    Log-Msg "Waiting for VRAM ($freeVram MB); configured gateway fallback may serve requests; observer does not verify routing."
                    }
                }
            }
        }
        if ($Once) {
            if (-not $GuardState.Ready) { throw 'Once acceptance not ready' }
            break
        }
        Start-Sleep -Seconds $cfg.poll_interval_seconds
    }
} finally {
    # No shutdown model cleanup: never assume ownership after an interruption.
    if ($createdNew -and $mutex) { $mutex.ReleaseMutex(); $mutex.Dispose() }
}
if ($GuardState.Halted) { throw $GuardState.Error }
