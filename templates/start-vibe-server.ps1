<#
.SYNOPSIS
    Starts and manages the vibe-img Mobile Gateway Daemon on miniwin.
.DESCRIPTION
    Exposes FLUX.2 Klein image generation over Tailscale (port 8800) for iOS Shortcuts,
    Android, and mobile Web clients.
.PARAMETER Background
    Runs the server hidden in the background.
.PARAMETER AutoStart
    Configures the server to start automatically on login via the user Startup folder.
.PARAMETER RemoveAutoStart
    Removes the startup link.
.PARAMETER Stop
    Stops any running vibe-server process.
#>

[CmdletBinding()]
param(
    [switch]$Background,
    [switch]$AutoStart,
    [switch]$RemoveAutoStart,
    [switch]$Stop,
    [int]$Port = 8800
)

$ServerScript = "C:\Scripts\vibe-server.py"
$startupFolder = [Environment]::GetFolderPath('Startup')
$shortcutPath = Join-Path $startupFolder "VibeImgGateway.lnk"

function Test-ImageRuntimeProcess ($Process) {
    $exe = '^\s*(?:"[^"]+"|\S+)\s+'
    if ($Process.Name -in @('python.exe', 'pythonw.exe')) {
        $script = [regex]::Escape($ServerScript)
        return $Process.CommandLine -match ($exe + '"?' + $script + '"?(?:\s+(?:--port\s+)?\d+)?\s*$')
    }
    if ($Process.Name -in @('pwsh.exe', 'powershell.exe')) {
        $script = [regex]::Escape((Join-Path (Split-Path $ServerScript) 'run-vibe-server.ps1'))
        $options = '(?:(?:-NoProfile|-NonInteractive|-WindowStyle\s+Hidden|-ExecutionPolicy\s+\w+)\s+)*'
        return $Process.CommandLine -match ($exe + $options + '-File\s+"?' + $script + '"?\s*$')
    }
    return $false
}

if ($Stop) {
    if (-not (Test-Path (Join-Path (Split-Path $ServerScript) 'vibe-image.maintenance'))) {
        throw 'Set the image maintenance gate before stopping image processes.'
    }
    # Exact executable/script positions, not command-line substring matches or process trees.
    $candidates = @(Get-CimInstance Win32_Process -ErrorAction Stop |
        Where-Object { Test-ImageRuntimeProcess $_ } |
        Sort-Object { $_.Name -in @('python.exe', 'pythonw.exe') }) # Supervisors first.
    foreach ($candidate in $candidates) {
        try {
            $target = Get-Process -Id $candidate.ProcessId -ErrorAction Stop
        } catch {
            # A supervisor may exit after enumeration when its gated child stops.
            # Only a missing-PID error plus independent absence is a safe no-op.
            if ($_.FullyQualifiedErrorId -notmatch '^NoProcessFoundForGivenId(?:,|$)') { throw }
            $remaining = @(Get-CimInstance Win32_Process -Filter "ProcessId = $($candidate.ProcessId)" -ErrorAction Stop)
            if ($remaining.Count) { throw "Image process identity changed: $($candidate.ProcessId); stop and inspect." }
            continue
        }
        try {
            $null = $target.Handle # Pin the process handle before revalidating PID reuse.
            $fresh = Get-CimInstance Win32_Process -Filter "ProcessId = $($candidate.ProcessId)" -ErrorAction Stop
            if (-not $fresh -or $fresh.CreationDate -ne $candidate.CreationDate -or
                -not (Test-ImageRuntimeProcess $fresh)) {
                throw "Image process identity changed: $($candidate.ProcessId); stop and inspect."
            }
            $target.Kill() # Only this process, never its children or another port owner.
            if (-not $target.WaitForExit(5000)) { throw 'Image process did not exit within five seconds.' }
        } finally { $target.Dispose() }
    }
    return
}

if ($AutoStart) {
    Write-Host "Configuring user startup shortcut..." -ForegroundColor Yellow
    $py = (Get-Command python.exe).Source
    $wsh = New-Object -ComObject WScript.Shell
    $shortcut = $wsh.CreateShortcut($shortcutPath)
    $shortcut.TargetPath = $py
    $shortcut.Arguments = "`"$ServerScript`" --port $Port"
    $shortcut.WindowStyle = 7 # Minimized
    $shortcut.Save()
    Write-Host "Auto-start enabled: '$shortcutPath'" -ForegroundColor Green
    return
}

if ($RemoveAutoStart) {
    if (Test-Path $shortcutPath) {
        Remove-Item $shortcutPath -Force
        Write-Host "Removed auto-start shortcut." -ForegroundColor Green
    } else {
        Write-Host "No auto-start shortcut found." -ForegroundColor Yellow
    }
    return
}

if ($Background) {
    Write-Host "Starting vibe-server in background on port $Port..." -ForegroundColor Cyan
    $pyw = "$HOME\scoop\apps\python\current\pythonw.exe"
    if (-not (Test-Path $pyw)) {
        $pyw = (Get-Command pythonw.exe -ErrorAction SilentlyContinue).Source
    }
    if (-not $pyw -or -not (Test-Path $pyw)) {
        $pyw = (Get-Command python.exe).Source
    }
    Start-Process -FilePath $pyw -ArgumentList "`"$ServerScript`" --port $Port" -WindowStyle Hidden
    Write-Host "vibe-server started in background. Access at http://miniwin:$Port (Tailscale)" -ForegroundColor Green
    return
}

# Default: Run in foreground
Write-Host "Starting vibe-server in foreground (Ctrl+C to stop)..." -ForegroundColor Cyan
& python.exe $ServerScript --port $Port
