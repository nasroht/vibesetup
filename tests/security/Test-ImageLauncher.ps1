# Offline fixture: all process creation, termination, COM writes and delays are intercepted.
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$global:VibeImageLauncherFixture = @{ Launch=$null; Killed=@(); Gate=$false; Candidates=@(); Queries=0; Fresh=$null; Runs=0; Pause=$false }
function Assert-Fixture($Condition, $Message) { if (-not $Condition) { throw $Message } }
function Start-Process { param($FilePath,$ArgumentList,$WindowStyle); $global:VibeImageLauncherFixture.Launch=$ArgumentList }
function Get-Command { param($Name,$ErrorAction); [pscustomobject]@{Source='fixture-python.exe'} }
function Test-Path {
    param($Path)
    if ($Path -like '*vibe-image.maintenance') { return $global:VibeImageLauncherFixture.Gate }
    return Microsoft.PowerShell.Management\Test-Path -LiteralPath $Path
}
function Get-CimInstance {
    param($ClassName,$Filter,$ErrorAction)
    $global:VibeImageLauncherFixture.Queries++
    if ($Filter) {
        if ($global:VibeImageLauncherFixture.Vanished -and -not $global:VibeImageLauncherFixture.StillPresent) { return }
        if ($global:VibeImageLauncherFixture.Fresh) { return $global:VibeImageLauncherFixture.Fresh }
        return $global:VibeImageLauncherFixture.Candidates | Where-Object ProcessId -eq ([int]($Filter -replace '\D',''))
    }
    return $global:VibeImageLauncherFixture.Candidates
}
function Get-Process {
    param($Id,$ErrorAction)
    if ($global:VibeImageLauncherFixture.Vanished) {
        throw [System.Management.Automation.ErrorRecord]::new([ArgumentException]::new('Fixture process exited'), 'NoProcessFoundForGivenId', [System.Management.Automation.ErrorCategory]::ObjectNotFound, $Id)
    }
    $obj=[pscustomobject]@{Id=$Id;Handle=1}
    $obj | Add-Member ScriptMethod Kill { $global:VibeImageLauncherFixture.Killed += $this.Id }
    $obj | Add-Member ScriptMethod WaitForExit { param($Timeout); return $true }
    $obj | Add-Member ScriptMethod Dispose {}
    return $obj
}
function python.exe { $global:VibeImageLauncherFixture.Foreground=@($args) }
function New-Object {
    param($ComObject)
    if ($ComObject -ne 'WScript.Shell') { throw 'Unexpected object creation' }
    $shell=[pscustomobject]@{}
    $shell | Add-Member ScriptMethod CreateShortcut {
        param($Path)
        $link=[pscustomobject]@{TargetPath='';Arguments='';WindowStyle=0}
        $link | Add-Member ScriptMethod Save { $global:VibeImageLauncherFixture.Shortcut=$this.Arguments }
        return $link
    }
    return $shell
}
function Log-Msg { param($Message) }
function Start-Sleep { param($Seconds,$Milliseconds); if ($global:VibeImageLauncherFixture.Pause) { throw 'fixture-pause' } }
function Out-File { param($FilePath,[switch]$Append,$Encoding); process {} }
function FixtureImageRunner {
    $global:VibeImageLauncherFixture.Runs++
    Assert-Fixture ($args[0] -eq 'C:\Scripts\vibe-server.py' -and $args[1] -eq 8801) 'Supervisor changed target/port'
    if ($global:VibeImageLauncherFixture.Runs -eq 2) { throw 'fixture-restart-complete' }
    $global:LASTEXITCODE=1
}
try {
    & "$repo/templates/services/start-vibe-server.ps1" -Background -Port 18801
    Assert-Fixture ($global:VibeImageLauncherFixture.Launch -match '--port 18801$') 'Background port lost'
    & "$repo/templates/services/start-vibe-server.ps1" -Port 18802
    Assert-Fixture (($global:VibeImageLauncherFixture.Foreground -join ' ') -match '--port 18802$') 'Foreground port lost'
    & "$repo/templates/services/start-vibe-server.ps1" -AutoStart -Port 18803
    Assert-Fixture ($global:VibeImageLauncherFixture.Shortcut -match '--port 18803$') 'Shortcut port lost'
    try { & "$repo/templates/services/start-vibe-server.ps1" -Stop; throw 'Gate bypassed' }
    catch { Assert-Fixture ($_.Exception.Message -like 'Set the image maintenance*') 'Missing gate accepted' }
    Assert-Fixture ($global:VibeImageLauncherFixture.Queries -eq 0) 'Stop queried processes without gate'
    $global:VibeImageLauncherFixture.Gate=$true
    $lines=@(
        @('python.exe','python.exe C:\Scripts\vibe-server.py --port 8801'),
        @('powershell.exe','powershell.exe -WindowStyle Hidden -ExecutionPolicy Bypass -File C:\Scripts\run-vibe-server.ps1'),
        @('python.exe','python.exe D:\AI-Models\open-webui-env\app.py'),
        @('python.exe','python.exe unrelated.py --arg C:\Scripts\vibe-server.py'),
        @('pwsh.exe','pwsh.exe -Command "echo -File C:\Scripts\run-vibe-server.ps1"'),
        @('LM Studio.exe','LM Studio.exe C:\Scripts\vibe-server.py'),
        @('sshd.exe','sshd.exe'), @('tailscaled.exe','tailscaled.exe'),
        @('python.exe','python.exe C:\Scripts\vibe-server.py.bak')
    )
    $id=100
    $global:VibeImageLauncherFixture.Candidates=@(foreach($line in $lines) {
        [pscustomobject]@{ProcessId=$id;Name=$line[0];CommandLine=$line[1];CreationDate=[datetime]'2026-10-28'}
        $id++
    })
    & "$repo/templates/services/start-vibe-server.ps1" -Stop
    Assert-Fixture (($global:VibeImageLauncherFixture.Killed -join ',') -eq '101,100') 'Unrelated process selected, supervisor not stopped first, or expected image process missed'
    $global:VibeImageLauncherFixture.Killed=@()
    $global:VibeImageLauncherFixture.Fresh=[pscustomobject]@{Name='python.exe';CommandLine=$lines[0][1];CreationDate=[datetime]'2026-10-29'}
    try { & "$repo/templates/services/start-vibe-server.ps1" -Stop; throw 'PID reuse accepted' }
    catch { Assert-Fixture ($_.Exception.Message -like 'Image process identity changed*') 'PID reuse did not fail safely' }
    Assert-Fixture ($global:VibeImageLauncherFixture.Killed.Count -eq 0) 'Reused PID killed'
    $global:VibeImageLauncherFixture.Fresh=$null
    $global:VibeImageLauncherFixture.Vanished=$true
    $global:VibeImageLauncherFixture.StillPresent=$false
    & "$repo/templates/services/start-vibe-server.ps1" -Stop
    Assert-Fixture ($global:VibeImageLauncherFixture.Killed.Count -eq 0) 'Exited PID triggered termination'
    $global:VibeImageLauncherFixture.StillPresent=$true
    try { & "$repo/templates/services/start-vibe-server.ps1" -Stop; throw 'Unverified disappearance accepted' }
    catch { Assert-Fixture ($_.Exception.Message -like 'Image process identity changed*') 'Remaining/reused PID did not fail safely' }
    Assert-Fixture ($global:VibeImageLauncherFixture.Killed.Count -eq 0) 'Remaining/reused PID killed'
    $global:VibeImageLauncherFixture.Vanished=$false
    $global:VibeImageLauncherFixture.Candidates=@()
    $tokens=$null; $errors=$null
    $guard=[System.Management.Automation.Language.Parser]::ParseFile("$repo/templates/guards/gpu-guard.ps1",[ref]$tokens,[ref]$errors)
    $ensure=$guard.Find({param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Ensure-VibeServer'},$true)
    Invoke-Expression $ensure.Extent.Text
    $global:VibeImageLauncherFixture.Launch=$null
    Ensure-VibeServer
    Assert-Fixture ($null -eq $global:VibeImageLauncherFixture.Launch) 'Guard bypassed gate'
    $global:VibeImageLauncherFixture.Gate=$false
    # Mock existence only for the guard's canonical server path.
    function Test-Path { param($Path); return $Path -eq 'C:\Scripts\vibe-server.py' }
    Ensure-VibeServer
    Assert-Fixture ($global:VibeImageLauncherFixture.Launch -match '--port 8801$') 'Guard recovery lost port 8801'
    function Test-Path { param($Path); return $global:VibeImageLauncherFixture.Gate }
    $tree=[System.Management.Automation.Language.Parser]::ParseFile("$repo/templates/services/run-vibe-server.ps1",[ref]$tokens,[ref]$errors)
    $loop=$tree.Find({param($n) $n -is [System.Management.Automation.Language.WhileStatementAst]},$true)
    $py='FixtureImageRunner'; $serverScript='C:\Scripts\vibe-server.py'; $port=8801; $logFile='fixture-log'
    try { Invoke-Expression $loop.Extent.Text } catch { Assert-Fixture ($_.Exception.Message -eq 'fixture-restart-complete') 'Supervisor retry failed' }
    Assert-Fixture ($global:VibeImageLauncherFixture.Runs -eq 2) 'Supervisor did not retry'
    $global:VibeImageLauncherFixture.Gate=$true; $global:VibeImageLauncherFixture.Pause=$true
    try { Invoke-Expression $loop.Extent.Text } catch { Assert-Fixture ($_.Exception.Message -eq 'fixture-pause') 'Supervisor maintenance gate failed' }
    Assert-Fixture ($global:VibeImageLauncherFixture.Runs -eq 2) 'Supervisor launched while gated'
    foreach($file in @('templates/services/start-vibe-server.ps1','templates/services/run-vibe-server.ps1','templates/guards/gpu-guard.ps1','adapters/os-windows/setup.ps1','scripts/update_vibe_server_task.ps1')) {
        [void][System.Management.Automation.Language.Parser]::ParseFile((Join-Path $repo $file),[ref]$tokens,[ref]$errors)
        Assert-Fixture (-not $errors.Count) "Syntax error in $file"
    }
    Write-Output 'PASS: three launch modes, exact stop filtering/PID reuse, guard recovery/gate, supervisor retry/gate, PowerShell syntax. All side effects mocked.'
} finally { Remove-Variable VibeImageLauncherFixture -Scope Global }

