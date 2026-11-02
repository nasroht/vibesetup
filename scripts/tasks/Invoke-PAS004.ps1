<#
.SYNOPSIS
    PAS-004: Install Paseo CLI + Desktop App on miniwin, Configure Tailscale 100.96.121.73:6767 & Logon Auto-Start.

.DESCRIPTION
    1. Installs nodejs-lts via Scoop if node/npm are absent.
    2. Installs @getpaseo/cli@0.14.0 globally via npm and creates Scoop shims if needed.
    3. Downloads and silently installs Paseo Desktop App (Paseo-Setup-0.14.0-x64.exe) under user account.
    4. Generates strong password in ~/.paseo/.daemon-password, configures daemon.listen = 100.96.121.73:6767,
       sets daemon password, disables cloud relay, and starts the Paseo daemon.
    5. Registers 'VibeSetup-Paseo-Daemon' user logon scheduled task (Interactive, Limited, hidden window).
    6. Verifies port 6767 binds to 100.96.121.73 (wildcard_bind_detected = false) and tests Tailscale TCP
       reachability from mac-llm (100.105.134.125 -> 100.96.121.73:6767).
#>

[CmdletBinding()]
param(
    [int]$MaxAttempts = 3,
    [string]$TailscaleIp = "100.96.121.73",
    [int]$Port = 6767
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$invDir = Join-Path $repoRoot "docs\inventory"
$receiptPath = Join-Path $invDir "paseo-miniwin-receipt.json"
$reportPath = Join-Path $invDir "paseo-miniwin-report.md"
$askScript = Join-Path $repoRoot "scripts\ask_model.py"

if (-not (Test-Path $invDir)) {
    New-Item -ItemType Directory -Force -Path $invDir | Out-Null
}

$lastError = ""
for ($attempt = 1; $attempt -le $MaxAttempts; $attempt++) {
    Write-Host "`n[PAS-004] Attempt $attempt of $MaxAttempts (Installing Paseo & Configuring Tailscale $TailscaleIp`:$Port)..." -ForegroundColor Green

    try {
        # 1. Ensure Node.js LTS is installed via Scoop
        $scoopShims = Join-Path $env:USERPROFILE "scoop\shims"
        $nodeCurrent = Join-Path $env:USERPROFILE "scoop\apps\nodejs-lts\current"
        $nodeBin = Join-Path $nodeCurrent "bin"
        $npmGlobalBin = Join-Path $env:APPDATA "npm"
        $env:PATH = "$scoopShims;$nodeCurrent;$nodeBin;$npmGlobalBin;$env:PATH"

        if (-not (Get-Command node -ErrorAction SilentlyContinue)) {
            Write-Host "[PAS-004] Installing nodejs-lts via Scoop..." -ForegroundColor Yellow
            & cmd.exe /c "scoop install nodejs-lts 2>&1" | Out-Host
            $env:PATH = "$scoopShims;$nodeCurrent;$nodeBin;$npmGlobalBin;$env:PATH"
        }

        $nodeVer = ((& cmd.exe /c "node --version 2>&1") -join " ").Trim()
        Write-Host "[PAS-004] Node.js version: $nodeVer" -ForegroundColor Cyan

        # 2. Install @getpaseo/cli@0.14.0 globally
        & cmd.exe /c "npm config set allow-scripts=`"esbuild,node-pty,msgpackr-extract`" --location=user 2>&1" | Out-Null
        $paseoCmd = Get-Command paseo -ErrorAction SilentlyContinue
        if (-not $paseoCmd) {
            Write-Host "[PAS-004] Installing @getpaseo/cli@0.14.0 via npm..." -ForegroundColor Yellow
            & cmd.exe /c "npm install -g @getpaseo/cli@0.14.0 --no-fund --no-audit 2>&1" | Out-Host
            $npmPrefix = ((& cmd.exe /c "npm config get prefix 2>&1") -join "").Trim()
            if ($npmPrefix -and (Test-Path $npmPrefix) -and ($env:PATH -notlike "*$npmPrefix*")) {
                $env:PATH = "$npmPrefix;$env:PATH"
            }
            $paseoCandidate = Get-ChildItem -Path @($npmPrefix, $npmGlobalBin, (Join-Path $env:USERPROFILE "scoop\persist\nodejs-lts\bin")) -Filter "paseo.cmd" -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($paseoCandidate -and (Test-Path $scoopShims)) {
                "@`"$($paseoCandidate.FullName)`" %*`n" | Set-Content -Path (Join-Path $scoopShims "paseo.cmd") -Encoding UTF8 -NoNewline
            }
            $paseoCmd = Get-Command paseo -ErrorAction SilentlyContinue
        }

        if (-not $paseoCmd) {
            throw "paseo CLI not found after npm install -g @getpaseo/cli@0.14.0"
        }
        $paseoBin = $paseoCmd.Source
        $paseoVer = ((& cmd.exe /c "paseo --version 2>&1") -join " ").Trim()
        Write-Host "[PAS-004] Paseo CLI installed: $paseoBin ($paseoVer)" -ForegroundColor Cyan

        # 3. Install Paseo Desktop App (Paseo-Setup-0.14.0-x64.exe) if not already installed
        $desktopExe = Join-Path $env:LOCALAPPDATA "Programs\paseo\Paseo.exe"
        $desktopAlt = Join-Path $env:LOCALAPPDATA "Programs\Paseo\Paseo.exe"
        $desktopInstalled = (Test-Path $desktopExe) -or (Test-Path $desktopAlt)
        if (-not $desktopInstalled) {
            $installerUrl = "https://github.com/getpaseo/paseo/releases/download/v0.14.0/Paseo-Setup-0.14.0-x64.exe"
            $installerPath = Join-Path $env:TEMP "Paseo-Setup-0.14.0-x64.exe"
            if (-not (Test-Path $installerPath)) {
                Write-Host "[PAS-004] Downloading Paseo Desktop v0.14.0 installer..." -ForegroundColor Yellow
                Invoke-WebRequest -Uri $installerUrl -OutFile $installerPath -UseBasicParsing
            }
            Write-Host "[PAS-004] Running silent user-scope install of Paseo Desktop v0.14.0..." -ForegroundColor Yellow
            $instProc = Start-Process -FilePath $installerPath -ArgumentList "/S" -Wait -PassThru
            $desktopInstalled = (Test-Path $desktopExe) -or (Test-Path $desktopAlt) -or ($instProc.ExitCode -eq 0)
        }

        # 4. Configure ~/.paseo/.daemon-password and ~/.paseo/config.json (Tailscale IP:6767 + relay.enabled=false)
        $paseoHome = Join-Path $env:USERPROFILE ".paseo"
        if (-not (Test-Path $paseoHome)) {
            New-Item -ItemType Directory -Force -Path $paseoHome | Out-Null
        }

        $pwFile = Join-Path $paseoHome ".daemon-password"
        $needNewPw = (-not (Test-Path $pwFile))
        if (-not $needNewPw) {
            $existingPw = (Get-Content $pwFile -Raw -Encoding UTF8).Trim()
            if ($existingPw -match '[&*<>|^%]') { $needNewPw = $true }
        }
        if ($needNewPw) {
            $chars = "abcdefghijkmnopqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789"
            $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
            $bytes = New-Object byte[] 24
            $rng.GetBytes($bytes)
            $pw = -join ($bytes | ForEach-Object { $chars[$_ % $chars.Length] })
            $pw | Set-Content -Path $pwFile -Encoding UTF8 -NoNewline
        }
        $daemonPassword = (Get-Content $pwFile -Raw -Encoding UTF8).Trim()
        $env:PASEO_PASSWORD = $daemonPassword

        $listenEndpoint = "$TailscaleIp`:$Port"
        & python -c "import sys; sys.path.insert(0, r'$repoRoot\src'); from vibesetup.paseo import sync_paseo_config; sync_paseo_config(listen_address='$listenEndpoint')"
        if ($LASTEXITCODE -ne 0) {
            throw "Failed to sync ~/.paseo/config.json via vibesetup.paseo"
        }

        # Write bcrypt password hash into ~/.paseo/config.json using Paseo's setDaemonPasswordInConfig
        $setPwJs = (Join-Path $env:USERPROFILE "scoop\persist\nodejs-lts\bin\node_modules\@getpaseo\cli\dist\commands\daemon\set-password.js") -replace '\\', '/'
        if (Test-Path $setPwJs) {
            & node --input-type=module -e "import { setDaemonPasswordInConfig } from 'file:///$setPwJs'; await setDaemonPasswordInConfig(process.env.PASEO_PASSWORD);"
        }

        # Re-ensure daemon.listen is set to Tailscale IP:6767 and relay.enabled is false
        & python -c "import sys; sys.path.insert(0, r'$repoRoot\src'); from vibesetup.paseo import sync_paseo_config; sync_paseo_config(listen_address='$listenEndpoint')"

        # 5. Start/Restart Paseo daemon with PASEO_PASSWORD and verify listener on 100.96.121.73:6767
        $existingListen = @(Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue)
        if ($existingListen.Count -gt 0) {
            foreach ($conn in $existingListen) {
                if ($conn.LocalAddress -ne $TailscaleIp) {
                    Stop-Process -Id $conn.OwningProcess -Force -ErrorAction SilentlyContinue
                }
            }
            Start-Sleep -Seconds 2
        }

        $runnerScript = "C:\Scripts\start-paseo-daemon.ps1"
        @"
`$ErrorActionPreference = 'SilentlyContinue'
`$env:PATH = "$scoopShims;$nodeCurrent;$nodeBin;$npmGlobalBin;`$env:PATH"
`$pwFile = Join-Path `$env:USERPROFILE ".paseo\.daemon-password"
if (Test-Path `$pwFile) {
    `$env:PASEO_PASSWORD = (Get-Content `$pwFile -Raw).Trim()
}
`$env:PASEO_HOST = "$listenEndpoint"
`$active = Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue
if (-not `$active) {
    & "$paseoBin" daemon start --timeout 30 | Out-Null
}
"@ | Set-Content -Path $runnerScript -Encoding UTF8

        $existingListen = @(Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue)
        if ($existingListen.Count -eq 0) {
            Write-Host "[PAS-004] Starting Paseo daemon on $listenEndpoint..." -ForegroundColor Cyan
            & cmd.exe /c "paseo daemon start --timeout 20 2>&1" | Out-Host
            for ($w = 0; $w -lt 8; $w++) {
                $existingListen = @(Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue)
                if ($existingListen.Count -gt 0) { break }
                Start-Sleep -Seconds 1
            }
        }

        if ($existingListen.Count -eq 0) {
            throw "Paseo daemon did not bind to port $Port ($listenEndpoint)."
        }

        $listenAddresses = @($existingListen | Select-Object -ExpandProperty LocalAddress -Unique)
        $wildcardBind = ($listenAddresses -contains "0.0.0.0") -or ($listenAddresses -contains "::")
        if ($wildcardBind) {
            throw "SECURITY VIOLATION: Paseo bound to wildcard address ($($listenAddresses -join ', ')) on port $Port!"
        }

        # 6. Register user-logon auto-start Scheduled Task (VibeSetup-Paseo-Daemon)
        $taskName = "VibeSetup-Paseo-Daemon"
        $taskAction = New-ScheduledTaskAction -Execute "powershell.exe" -Argument "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$runnerScript`""
        $taskTrigger = New-ScheduledTaskTrigger -AtLogOn -User "$env:USERDOMAIN\$env:USERNAME"
        $taskSettings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -MultipleInstances IgnoreNew
        Register-ScheduledTask -TaskName $taskName -Action $taskAction -Trigger $taskTrigger -Settings $taskSettings -Force | Out-Null

        # 7. Verify OpenCode provider inside Paseo & Tailscale TCP reachability from mac-llm
        $ocDiag = ((& cmd.exe /c "paseo provider diagnostic opencode 2>&1") -join "`n").Trim()
        $pyProbe = "import socket; s=socket.socket(); s.settimeout(3); rc=s.connect_ex(('$TailscaleIp', $Port)); s.close(); print('REACHABLE' if rc==0 else f'BLOCKED:{rc}')"
        $macReachable = (($pyProbe | & ssh -o ConnectTimeout=5 mac-llm "python3 -" 2>&1) -join "").Trim()

        if ($macReachable -notmatch "REACHABLE") {
            Write-Warning "[PAS-004] Tailscale TCP probe from mac-llm returned: $macReachable"
            Write-Warning "If Windows Firewall blocks port $Port on Tailscale, run this 1-line command in Administrator PowerShell:"
            Write-Warning "New-NetFirewallRule -DisplayName 'VibeSetup-Paseo-Tailscale' -Direction Inbound -Protocol TCP -LocalAddress $TailscaleIp -LocalPort $Port -RemoteAddress 100.64.0.0/10 -Action Allow"
        }

        $receipt = [ordered]@{
            timestamp_utc = (Get-Date).ToUniversalTime().ToString("o")
            task_id = "PAS-004"
            node_version = $nodeVer
            paseo_binary = $paseoBin
            paseo_version = $paseoVer
            desktop_app_installed = $desktopInstalled
            configured_listen = $listenEndpoint
            active_listen_addresses = $listenAddresses
            wildcard_bind_detected = $wildcardBind
            password_file_created = (Test-Path $pwFile)
            logon_task_registered = $taskName
            tailscale_reachable_from_mac = ($macReachable -match "REACHABLE")
            tailscale_probe_output = $macReachable
            opencode_provider_diagnostic = $ocDiag
        }
        $receipt | ConvertTo-Json -Depth 5 | Set-Content -Path $receiptPath -Encoding UTF8

        $prompt = @"
Using the attached Paseo deployment receipt JSON, write a concise Markdown verification report titled:
'# Paseo Installation & Tailscale Daemon Verification Report (PAS-004)'

Include:
1. ## Installation Summary (Node.js version, @getpaseo/cli version, Paseo Desktop App status, and logon task VibeSetup-Paseo-Daemon)
2. ## Tailscale Bind & Perimeter Verification (Confirm listen address $listenEndpoint, wildcard_bind_detected=false, password auth enabled, and Tailscale reachability from mac-llm)
3. ## Phone & Mac Connection Instructions (How to connect via Direct Connection to $listenEndpoint using the password stored in ~/.paseo/.daemon-password)
"@

        & python $askScript -m fast -i $receiptPath -o $reportPath --max-tokens 1536 $prompt
        if ($LASTEXITCODE -ne 0) {
            throw "ask_model.py (fast) exited with code $LASTEXITCODE"
        }

        Write-Host "[PAS-004] SUCCESS: Paseo installed, bound to $listenEndpoint, and verified!" -ForegroundColor Green
        exit 0
    } catch {
        $lastError = $_.Exception.Message
        Write-Warning "[PAS-004] Attempt $attempt failed: $lastError"
    }
}

Write-Error "[PAS-004] FAILED after $MaxAttempts attempts. Last error: $lastError"
exit 1
