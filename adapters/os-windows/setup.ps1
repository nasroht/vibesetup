<#
.SYNOPSIS
    Idempotent provisioning script for Sovereign AI Windows Nodes (miniwin / win-aux).
.DESCRIPTION
    Applies WinGet DSC, Scoop packages, VRAM Guard Scheduled Tasks, and terminal dotfiles.
.PARAMETER Node
    Target node identifier from inventory (e.g. miniwin, win-aux).
#>

[CmdletBinding()]
param (
    [string]$Node = "miniwin"
)

$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot = Split-Path -Parent (Split-Path -Parent $ScriptDir)

Write-Host "====================================================================" -ForegroundColor Cyan
Write-Host "Sovereign AI Vibe Coding - Windows Provisioning (Node: $Node)" -ForegroundColor Cyan
Write-Host "====================================================================" -ForegroundColor Cyan

# 1. Apply WinGet Desired State Configuration (DSC)
$dscFile = Join-Path $ScriptDir "configuration.dsc.yaml"
if (Get-Command winget -ErrorAction SilentlyContinue) {
    Write-Host "--> Applying WinGet Desired State Configuration..." -ForegroundColor Yellow
    winget configure --file $dscFile --accept-configuration-agreements --disable-interactivity
} else {
    Write-Warning "WinGet is not available. Please install App Installer from Microsoft Store."
}

# 2. Install Scoop & Developer Tools
if (-not (Get-Command scoop -ErrorAction SilentlyContinue)) {
    Write-Host "--> Installing Scoop package manager..." -ForegroundColor Yellow
    Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser -Force
    Invoke-RestMethod -Uri https://get.scoop.sh | Invoke-Expression
}

Write-Host "--> Ensuring Scoop buckets and developer tools..." -ForegroundColor Yellow
scoop bucket add extras 2>$null
scoop bucket add nerd-fonts https://github.com/matthewjberger/scoop-nerd-fonts 2>$null
scoop install starship eza clink mods aichat opencode go luacheck gitleaks uv 2>$null

# 3. Configure Machine-Wide Git Secret Protection (gitleaks)
Write-Host "--> Configuring global Git secret hooks..." -ForegroundColor Yellow
$gitHooksDir = "$HOME\.config\git\hooks"
New-Item -ItemType Directory -Path $gitHooksDir -Force | Out-Null
Copy-Item -Path "$RepoRoot\templates\configs\git\ignore" -Destination "$HOME\.config\git\ignore" -Force
Copy-Item -Path "$RepoRoot\templates\configs\git\hooks\pre-commit" -Destination "$gitHooksDir\pre-commit" -Force
Copy-Item -Path "$RepoRoot\templates\configs\git\hooks\pre-push" -Destination "$gitHooksDir\pre-push" -Force
git config --global core.hooksPath $gitHooksDir
git config --global core.excludesFile "$HOME\.config\git\ignore"

# 4. Install VRAM Guard & Register Scheduled Task
Write-Host "--> Installing VRAM Guard..." -ForegroundColor Yellow
$scriptsDir = "C:\Scripts"
New-Item -ItemType Directory -Path $scriptsDir -Force | Out-Null
# Install the complete shared guard bundle; do not run this broad setup just to update it.
foreach ($guardFile in @('vram-guard.ps1', 'gpu-guard.ps1', 'guard-lifecycle.ps1', 'guard.miniwin.json')) {
    Copy-Item -LiteralPath "$RepoRoot\templates\guards\$guardFile" -Destination "$scriptsDir\$guardFile" -Force
}

$taskAction = New-ScheduledTaskAction -Execute "pwsh.exe" -Argument "-WindowStyle Hidden -ExecutionPolicy Bypass -File C:\Scripts\vram-guard.ps1"
$triggerBoot = New-ScheduledTaskTrigger -AtStartup
$triggerLogon = New-ScheduledTaskTrigger -AtLogOn
$taskSettings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1)
$principal = New-ScheduledTaskPrincipal -UserId "SYSTEM" -LogonType ServiceAccount -RunLevel Highest

Register-ScheduledTask -TaskName "VibeSetup-VRAMGuard-Boot" -Action $taskAction -Trigger @($triggerBoot, $triggerLogon) -Settings $taskSettings -Principal $principal -Force | Out-Null
Write-Host "VRAM Guard scheduled task registered successfully." -ForegroundColor Green

# 4b. Install vibe-img Mobile Gateway & Register Scheduled Task
Write-Host "--> Installing vibe-img Mobile Gateway..." -ForegroundColor Yellow
Copy-Item -Path "$RepoRoot\templates\services\vibe-server.py" -Destination "$scriptsDir\vibe-server.py" -Force
Copy-Item -Path "$RepoRoot\templates\services\image_admission.py" -Destination "$scriptsDir\image_admission.py" -Force
Copy-Item -Path "$RepoRoot\templates\services\sdxl_runner.py" -Destination "$scriptsDir\sdxl_runner.py" -Force
Copy-Item -Path "$RepoRoot\templates\services\run-vibe-server.ps1" -Destination "$scriptsDir\run-vibe-server.ps1" -Force
$vibeAction = New-ScheduledTaskAction -Execute "pwsh.exe" -Argument '-NoProfile -File "C:\Scripts\run-vibe-server.ps1"'
Register-ScheduledTask -TaskName "VibeSetup-VibeServer-Boot" -Action $vibeAction -Trigger @($triggerBoot, $triggerLogon) -Settings $taskSettings -Principal $principal -Force | Out-Null
Write-Host "vibe-img Mobile Gateway scheduled task registered successfully." -ForegroundColor Green

# 4c. Install Open WebUI & Register Scheduled Task (Runs at machine BOOT)
Write-Host "--> Installing Open WebUI Boot Service..." -ForegroundColor Yellow
Copy-Item -Path "$RepoRoot\templates\services\run-open-webui.ps1" -Destination "$scriptsDir\run-open-webui.ps1" -Force
$webuiAction = New-ScheduledTaskAction -Execute "powershell.exe" -Argument "-WindowStyle Hidden -ExecutionPolicy Bypass -File C:\Scripts\run-open-webui.ps1"
Register-ScheduledTask -TaskName "VibeSetup-OpenWebUI-Boot" -Action $webuiAction -Trigger @($triggerBoot) -Settings $taskSettings -Principal $principal -Force | Out-Null
Write-Host "Open WebUI scheduled task registered successfully." -ForegroundColor Green

# 5. Terminal & Shell Profiles
Write-Host "--> Linking PowerShell 7 & Clink profiles..." -ForegroundColor Yellow
$pwshProfileDir = "$HOME\Documents\PowerShell"
New-Item -ItemType Directory -Path $pwshProfileDir -Force | Out-Null
Copy-Item -Path "$RepoRoot\templates\Microsoft.PowerShell_profile.ps1" -Destination "$pwshProfileDir\Microsoft.PowerShell_profile.ps1" -Force
Copy-Item -Path "$RepoRoot\templates\starship.toml" -Destination "$HOME\.config\starship.toml" -Force

# 6. Deprecated Peripherals Cleanup (Deskflow & KDE Connect)
$deprecatedProcs = Get-Process -Name *deskflow*,*kdeconnect* -ErrorAction SilentlyContinue
if ($deprecatedProcs) {
    Write-Host "--> Terminating deprecated Deskflow / KDE Connect processes..." -ForegroundColor Yellow
    $deprecatedProcs | Stop-Process -Force -ErrorAction SilentlyContinue
}
if (Get-Service -Name Deskflow -ErrorAction SilentlyContinue) {
    Write-Host "--> Removing deprecated Deskflow Windows service..." -ForegroundColor Yellow
    Stop-Service -Name Deskflow -Force -ErrorAction SilentlyContinue
    sc.exe delete Deskflow | Out-Null
}
if (Get-Command winget -ErrorAction SilentlyContinue) {
    $wingetList = winget list 2>$null
    if ($wingetList -match "Deskflow\.Deskflow") {
        Write-Host "--> Uninstalling Deskflow via winget..." -ForegroundColor Yellow
        winget uninstall --id Deskflow.Deskflow --silent --accept-source-agreements 2>$null | Out-Null
    }
    if ($wingetList -match "KDE\.KDEConnect") {
        Write-Host "--> Uninstalling KDE Connect via winget..." -ForegroundColor Yellow
        winget uninstall --id KDE.KDEConnect --silent --accept-source-agreements 2>$null | Out-Null
    }
}
if (Test-Path "C:\Program Files\KDE Connect\uninstall.exe") {
    Write-Host "--> Executing KDE Connect silent uninstaller..." -ForegroundColor Yellow
    Start-Process -FilePath "C:\Program Files\KDE Connect\uninstall.exe" -ArgumentList "/S" -Wait
    Remove-Item -Recurse -Force "C:\Program Files\KDE Connect" -ErrorAction SilentlyContinue
}

Write-Host "=== Windows Node ($Node) Provisioning Complete ===" -ForegroundColor Green

# 7. Hyprland-Like Tiling Environment (Komorebi, WHKD, Flow Launcher)
Write-Host "--> Deploying Komorebi & Flow Launcher configurations..." -ForegroundColor Yellow
$configDir = "$HOME\.config"
New-Item -ItemType Directory -Path $configDir -Force | Out-Null
$komorebiJunction = "$configDir\komorebi"
$komorebiSource = "$RepoRoot\templates\configs\komorebi"

if (-not (Test-Path $komorebiJunction)) {
    New-Item -ItemType Junction -Path $komorebiJunction -Target $komorebiSource | Out-Null
}

# Compatibility hardlink for whkd default location
if (-not (Test-Path "$configDir\whkdrc")) {
    New-Item -ItemType HardLink -Path "$configDir\whkdrc" -Target "$komorebiJunction\whkdrc" | Out-Null
}

[Environment]::SetEnvironmentVariable("KOMOREBI_CONFIG_HOME", $komorebiJunction, "User")
[Environment]::SetEnvironmentVariable("WHKD_CONFIG_HOME", $komorebiJunction, "User")

$flowSettingsDir = "$env:APPDATA\FlowLauncher\Settings"
if (Test-Path $flowSettingsDir) {
    Copy-Item -Path "$RepoRoot\templates\configs\flow-launcher\Settings.json" -Destination "$flowSettingsDir\Settings.json" -Force
}

Copy-Item -Path "$RepoRoot\templates\configs\windows\launch_workspaces.cmd" -Destination "$HOME\launch_workspaces.cmd" -Force
Copy-Item -Path "$RepoRoot\templates\configs\windows\launch_workspaces.vbs" -Destination "$HOME\launch_workspaces.vbs" -Force

# Disable Windows Aero Shake (prevent window drags from minimizing background windows / topbar)
Set-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' -Name 'DisallowShaking' -Value 1 -Type DWord -Force | Out-Null

# Hyprland-like Zero-Latency UI Responsiveness Tuning
Set-ItemProperty -Path 'HKCU:\Control Panel\Desktop' -Name 'MenuShowDelay' -Value 0 -Force | Out-Null
Set-ItemProperty -Path 'HKCU:\Control Panel\Desktop\WindowMetrics' -Name 'MinAnimate' -Value '0' -Force | Out-Null
Set-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' -Name 'TaskbarAnimations' -Value 0 -Force | Out-Null
Write-Host "Komorebi & Flow Launcher configurations deployed successfully." -ForegroundColor Green
