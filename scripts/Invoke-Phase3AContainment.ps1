#requires -Version 7.2
<# Operator only: run manually in the already-elevated MINIWIN terminal.
   Never run from the Codex sandbox. No self-elevation, policy changes, installs,
   model inference, guard restart, wildcard restoration or unrelated task changes.
#>
[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false

if ($env:COMPUTERNAME -ine 'MINIWIN' -or -not $IsWindows) { throw 'Run only on MINIWIN Windows.' }
$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
if (-not ([Security.Principal.WindowsPrincipal]$identity).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'Requires your existing administrator terminal. No self-elevation is performed.'
}
$root = Split-Path -Parent $PSScriptRoot
$mission = Join-Path $root 'overnight\architecture-confidence'
$taskName = 'VibeSetup-VibeServer-Boot'
$target = 'C:\Scripts'
$gate = Join-Path $target 'vibe-image.maintenance'
$id = 'phase3a-operator-' + (Get-Date -Format 'yyyyMMddTHHmmss') + '-' + [guid]::NewGuid().ToString('N').Substring(0,8)
$pins = [ordered]@{
    'image_admission.py' = 'b6bc771fad2881c19373b01254c412e18370f204e9a344aa05b809fcd91f2d45'
    'vibe-server.py' = '36dfd02fe4dc650c71bb8751705eca43ec44442eabd3044a345e5127629d1fd2'
    'sdxl_runner.py' = '9c968749dc78342591786d6947da2e32fa1ee08695baec286d338e6dcd211ff3'
    'run-vibe-server.ps1' = 'eb98ad7ba759f5d94a7222a3e92677fe06e42e108d62530895b1da63edc8bc6b'
    'start-vibe-server.ps1' = 'b28673d1271df8e74c22681457c6a55c2b656155f8b515eb78dec76dfdf67904'
}
$guardPin = 'aed220d59f2960fe004b5225f29f1081dcc0a82e99c02efe9012c6840c9b3dae'
$probePin = '5171c344fbceff25a52cac2ffc8e5058bad4adbe67b4aba4d4c4f3431186bcc9'
$receiptPin = '9f01e4deb52704e1fa87dc7747ce7380e72f02f8841fbabac654b79e28eac9b8'
$leases = @()
$backup = $null
$touched = $false
$registered = $false
$manifest = @()
$result = [ordered]@{ id=$id; status='PREFLIGHT'; task=$taskName; started=(Get-Date).ToUniversalTime().ToString('o'); runtime_changed=$false }

function Hash([string]$Path) { [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([IO.File]::ReadAllBytes($Path))).ToLowerInvariant() }
function Save-Json($Value, [string]$Path) {
    $temp = $Path + '.' + [guid]::NewGuid().ToString('N') + '.tmp'
    [IO.File]::WriteAllText($temp, (ConvertTo-Json -InputObject $Value -Depth 100), [Text.UTF8Encoding]::new($false))
    if (Test-Path -LiteralPath $Path) { [IO.File]::Replace($temp, $Path, [System.Management.Automation.Language.NullString]::Value) }
    else { [IO.File]::Move($temp, $Path) }
}
function Image-Process($Process) {
    $exe = '^\s*(?:"[^"]+"|\S+)\s+'
    if ($Process.Name -in @('python.exe','pythonw.exe')) {
        return $Process.CommandLine -match ($exe + '"?C:\\Scripts\\vibe-server\.py"?(?:\s+(?:--port\s+)?\d+)?\s*$')
    }
    if ($Process.Name -in @('pwsh.exe','powershell.exe')) {
        $options = '(?:(?:-NoProfile|-NonInteractive|-WindowStyle\s+Hidden|-ExecutionPolicy\s+\w+)\s+)*'
        return $Process.CommandLine -match ($exe + $options + '-File\s+"?C:\\Scripts\\run-vibe-server\.ps1"?\s*$')
    }
    return $false
}
function Get-ExecActions($Task) {
    # MSFT_TaskComHandlerAction has ClassId/Data, not Execute/Arguments.
    foreach ($action in @($Task.Actions)) {
        if ($null -eq $action) { continue }
        if ($null -ne $action.PSObject.Properties['Execute'] -and
            $null -ne $action.PSObject.Properties['Arguments']) { $action }
    }
}
function Test-ImageTaskReference($Task) {
    foreach ($action in @(Get-ExecActions $Task)) {
        if ($action.Arguments -match '(?i)C:\\Scripts\\(?:vibe-server\.py|run-vibe-server\.ps1|start-vibe-server\.ps1)') { return $true }
    }
    return $false
}
function Task-Definitions {
    $map = @{}
    foreach ($task in @(Get-ScheduledTask)) {
        if ($task.TaskName -eq $taskName -and $task.TaskPath -eq '\') { continue }
        $xml = Export-ScheduledTask -TaskName $task.TaskName -TaskPath $task.TaskPath
        $map[$task.TaskPath + $task.TaskName] = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($xml)))
    }
    return ,$map
}
function Assert-Protected {
    if ((Hash (Join-Path $target 'gpu-guard.ps1')) -ne $guardPin) { throw 'Guard file changed.' }
    if ([string](Get-ScheduledTask -TaskPath '\' -TaskName 'VibeSetup-RecoveryOnly-Guard').State -cne $script:guardTaskState) { throw 'Recovery guard task state changed.' }
    if ((Hash (Join-Path $mission 'scheduler\config.json')) -ne $script:schedulerConfigHash) { throw 'Scheduler configuration changed.' }
    $now = Task-Definitions
    if (($now | ConvertTo-Json -Compress) -ne ($script:taskBaseline | ConvertTo-Json -Compress)) {
        # Hashtable enumeration order is not a definition change.
        if ($now.Count -ne $script:taskBaseline.Count) { throw 'Unrelated task set changed.' }
        foreach ($key in $script:taskBaseline.Keys) {
            if ($now[$key] -cne $script:taskBaseline[$key]) { throw "Unrelated task definition changed: $key" }
        }
    }
    foreach ($p in $script:protectedProcesses) {
        $fresh = Get-CimInstance Win32_Process -Filter "ProcessId=$($p.ProcessId)"
        if (-not $fresh -or $fresh.CreationDate -ne $p.CreationDate) { throw "Protected process changed: $($p.ProcessId)" }
    }
}
function Run-Probe([string]$Mode, [switch]$Mac) {
    $arguments = @('--mode',$Mode,'--image-url',"http://$($script:tailIP):8801")
    if ($Mac) {
        $arguments += @('--control-url',"http://$($script:tailIP):8080/health")
        if ($Mode -eq 'post') { $arguments += @('--blocked-host','192.168.86.31') }
        $text = Get-Content -LiteralPath (Join-Path $backup 'probe.py') -Raw
        $output = @($text | & $script:ssh @script:sshOptions mac python3 - @arguments 2> (Join-Path $backup "mac-$Mode.stderr.txt"))
    } else {
        $arguments += @('--image-url','http://127.0.0.1:8801','--control-url','http://127.0.0.1:8080/health')
        $output = @(& $script:python -B (Join-Path $backup 'probe.py') @arguments 2> (Join-Path $backup "windows-$Mode.stderr.txt"))
    }
    $exitCode = $LASTEXITCODE
    $label = if ($Mac) { 'mac' } else { 'windows' }
    $output | Set-Content -LiteralPath (Join-Path $backup "$label-$Mode.json") -Encoding utf8
    if ($exitCode -ne 0) { throw "$label $Mode probe failed; inspect private evidence." }
    $parsed = ($output -join "`n") | ConvertFrom-Json
    if (-not $parsed.passed) { throw "$label $Mode probe not accepted." }
    return $parsed
}
try {
    # Cooperative mission ownership: never disable/reconfigure the five-hour task.
    foreach ($path in @((Join-Path $mission 'mission-write.lock'), (Join-Path $mission 'scheduler\worker.lock'))) {
        $stream = [IO.File]::Open($path,[IO.FileMode]::Open,[IO.FileAccess]::ReadWrite,[IO.FileShare]::ReadWrite)
        try { $stream.Lock(0,1) } catch { $stream.Dispose(); throw 'Mission/worker busy; no deployment performed.' }
        $leases += $stream
    }
    $opsPath = Join-Path $mission 'operations.json'
    $ops = Get-Content -LiteralPath $opsPath -Raw | ConvertFrom-Json
    $child = Get-Content -LiteralPath (Join-Path $mission 'scheduler\active-child.json') -Raw | ConvertFrom-Json
    if (@($ops.active).Count -or $child.status -ne 'TERMINAL') { throw 'Active/unreconciled operation; stop.' }
    if (Test-Path -LiteralPath $gate) { throw 'Existing maintenance gate; do not overwrite another operation.' }
    $receiptPath = Join-Path $mission 'results\s3-phase3a-containment-preflight-022.json'
    if ((Hash $receiptPath) -ne $receiptPin) { throw 'Preflight-022 evidence drift.' }
    $receipt = Get-Content -LiteralPath $receiptPath -Raw | ConvertFrom-Json
    foreach ($name in $pins.Keys) {
        if ((Hash (Join-Path $root "templates\$name")) -ne $pins[$name]) { throw "Candidate drift: $name" }
        $old = @($receipt.files | Where-Object { (Split-Path -Leaf $_.target) -eq $name })
        if ($old.Count -ne 1) { throw "Incomplete baseline: $name" }
        $installed = Join-Path $target $name
        if ($null -eq $old[0].installed_before_sha256) {
            if (Test-Path -LiteralPath $installed) { throw "Previously absent file now exists: $name" }
        } elseif ((Hash $installed) -ne $old[0].installed_before_sha256) { throw "Installed baseline drift: $name; review private settings before overwrite." }
    }
    if ((Hash (Join-Path $target 'gpu-guard.ps1')) -ne $guardPin) { throw 'Protected guard drift; no guard change allowed.' }
    $probeSource = Join-Path $PSScriptRoot 'phase3a_operator_probe.py'
    if ((Hash $probeSource) -ne $probePin) { throw 'Acceptance probe drift.' }
    $task = Get-ScheduledTask -TaskPath '\' -TaskName $taskName
    $actions = @(Get-ExecActions $task)
    $allowedExecutables = @('powershell.exe','pwsh.exe',
        "$env:WINDIR\System32\WindowsPowerShell\v1.0\powershell.exe",
        "$env:ProgramFiles\PowerShell\7\pwsh.exe")
    if ($task.State -ne 'Running' -or -not $task.Settings.Enabled -or @($task.Actions).Count -ne 1 -or $actions.Count -ne 1 -or
        $task.Principal.UserId -notin @('SYSTEM','NT AUTHORITY\SYSTEM','S-1-5-18') -or
        [string]$task.Principal.RunLevel -ne 'Highest' -or
        $actions[0].Execute -notin $allowedExecutables -or
        $actions[0].Arguments -notmatch '^(?:(?:-NoProfile|-NonInteractive|-WindowStyle\s+Hidden|-ExecutionPolicy\s+\w+)\s+)*-File\s+"?C:\\Scripts\\run-vibe-server\.ps1"?\s*$') {
        throw 'Image task differs from reviewed principal/action/state; stop.'
    }
    $allTasks = @(Get-ScheduledTask)
    $otherImageTasks = @($allTasks | Where-Object {
        -not ($_.TaskName -eq $taskName -and $_.TaskPath -eq '\') -and
        (Test-ImageTaskReference $_)
    })
    if ($otherImageTasks.Count) { throw 'Additional image task found; stop.' }
    $processes = @(Get-CimInstance Win32_Process)
    $imageProcesses = @($processes | Where-Object { Image-Process $_ })
    if (-not $imageProcesses.Count) { throw 'Cannot positively identify running image processes.' }
    foreach ($p in $processes) {
        if ($p.CommandLine -match '(?i)C:\\Scripts\\(?:vibe-server\.py|run-vibe-server\.ps1)' -and -not (Image-Process $p)) { throw 'Unrecognized image process command; stop.' }
        if ($p.CommandLine -match '(?i)C:\\Scripts\\(?:flux_runner\.py|sdxl_runner\.py|vibe-img\.ps1|vibe-image\.ps1)') { throw 'Image workload active; stop before deployment.' }
    }
    $protectedProcesses = @($processes | Where-Object {
        -not (Image-Process $_) -and ($_.Name -match '^(?:pythonw?|llmster|LM Studio|sshd|tailscaled|open-webui|codex(?:-[\w.-]+)?)\.exe$' -or
        $_.CommandLine -match '(?i)C:\\Scripts\\(?:gpu-guard|vram-guard(?:-miniwin)?)\.ps1')
    } | Select-Object ProcessId,CreationDate,Name)
    $taskBaseline = Task-Definitions
    $guardTaskState = [string](Get-ScheduledTask -TaskPath '\' -TaskName 'VibeSetup-RecoveryOnly-Guard').State
    $schedulerConfigHash = Hash (Join-Path $mission 'scheduler\config.json')
    $python = (Get-Command python.exe -ErrorAction Stop).Source
    $ssh = (Get-Command ssh.exe -ErrorAction Stop).Source
    $sshOptions = @('-o','BatchMode=yes','-o','StrictHostKeyChecking=yes','-o','UpdateHostKeys=no','-o','ConnectTimeout=5','-o','ConnectionAttempts=1','-o','ServerAliveInterval=5','-o','ServerAliveCountMax=1')
    $tail = @(& 'C:\Program Files\Tailscale\tailscale.exe' ip -4)
    if ($LASTEXITCODE -ne 0 -or $tail.Count -ne 1) { throw 'Cannot determine current Tailscale IPv4.' }
    $tailIP = $tail[0].Trim()
    $parsedIP = [Net.IPAddress]::Parse($tailIP)
    $bytes = $parsedIP.GetAddressBytes()
    if ($bytes.Length -ne 4 -or $bytes[0] -ne 100 -or $bytes[1] -lt 64 -or $bytes[1] -gt 127) { throw 'Invalid tailnet address.' }
    if (-not (Get-NetIPAddress -AddressFamily IPv4 -IPAddress '192.168.86.31')) { throw 'Reviewed LAN address has changed.' }
    $backup = Join-Path $env:LOCALAPPDATA $id
    if ([IO.Path]::GetPathRoot($backup) -ine [IO.Path]::GetPathRoot($target)) { throw 'Private staging must share the target volume for atomic installs.' }
    New-Item -ItemType Directory -Path $backup | Out-Null
    $acl = [Security.AccessControl.DirectorySecurity]::new()
    $acl.SetAccessRuleProtection($true,$false)
    foreach ($sid in @($identity.User,[Security.Principal.SecurityIdentifier]::new('S-1-5-18'))) {
        $acl.AddAccessRule([Security.AccessControl.FileSystemAccessRule]::new($sid,'FullControl','ContainerInherit,ObjectInherit','None','Allow'))
    }
    Set-Acl -LiteralPath $backup -AclObject $acl
    $result.backup_directory = $backup
    $taskXML = Export-ScheduledTask -TaskPath '\' -TaskName $taskName
    [IO.File]::WriteAllText((Join-Path $backup 'image-task-before.xml'),$taskXML)
    Save-Json $protectedProcesses (Join-Path $backup 'protected-processes.json')
    Save-Json $taskBaseline (Join-Path $backup 'unrelated-task-hashes.json')
    Copy-Item -LiteralPath $probeSource -Destination (Join-Path $backup 'probe.py')
    $manifest = @()
    foreach ($name in $pins.Keys) {
        $installed = Join-Path $target $name
        $oldHash = if (Test-Path -LiteralPath $installed) { Hash $installed } else { $null }
        if ($null -ne $oldHash) {
            Copy-Item -LiteralPath $installed -Destination (Join-Path $backup "original-$name")
            if ((Hash (Join-Path $backup "original-$name")) -ne $oldHash) { throw 'Backup verification failed.' }
        }
        Copy-Item -LiteralPath (Join-Path $root "templates\$name") -Destination (Join-Path $backup "candidate-$name")
        if ((Hash (Join-Path $backup "candidate-$name")) -ne $pins[$name]) { throw 'Staged candidate hash mismatch.' }
        $manifest += [pscustomobject]@{ name=$name; before=$oldHash; candidate=$pins[$name]; after=$null }
    }
    Save-Json $manifest (Join-Path $backup 'manifest.json')
    $preWindows = Run-Probe pre
    $preMac = Run-Probe pre -Mac
    Assert-Protected
    # Journal before touching the image runtime. Backlog/checkpoint acceptance is deferred.
    $operation = [pscustomobject]@{ id=$id; status='IN_PROGRESS'; owner='human-administrator'; scope='Five pinned Phase3A image files and image task only'; started=$result.started; deadline=(Get-Date).AddMinutes(10).ToUniversalTime().ToString('o'); evidence_directory=$backup; rollback='Retain secure code; maintenance gate; image task disabled; exact image-only stop. Never restore old server.' }
    $ops.active = @($ops.active) + @($operation)
    Save-Json $ops $opsPath
    $registered = $true
    # Recheck originals immediately before mutation; raw host-specific drift aborts.
    foreach ($entry in $manifest) {
        $path = Join-Path $target $entry.name
        if ($null -eq $entry.before) { if (Test-Path -LiteralPath $path) { throw 'New helper appeared concurrently.' } }
        elseif ((Hash $path) -ne $entry.before) { throw 'Installed file changed during preflight.' }
    }
    New-Item -ItemType File -Path $gate | Out-Null
    $touched = $true
    foreach ($entry in $manifest) {
        $staged = Join-Path $backup "install-$($entry.name)"
        Copy-Item -LiteralPath (Join-Path $backup "candidate-$($entry.name)") -Destination $staged
        if ((Hash $staged) -ne $entry.candidate) { throw 'Install staging hash mismatch.' }
        $destination = Join-Path $target $entry.name
        if ($null -eq $entry.before) { [IO.File]::Move($staged,$destination) }
        else { [IO.File]::Replace($staged,$destination,[System.Management.Automation.Language.NullString]::Value) }
        $result.runtime_changed = $true
        $entry.after = Hash $destination
        Save-Json $manifest (Join-Path $backup 'manifest.json')
        if ($entry.after -ne $entry.candidate) { throw 'Installed file hash mismatch.' }
    }
    Disable-ScheduledTask -TaskPath '\' -TaskName $taskName | Out-Null
    & (Join-Path $backup 'candidate-start-vibe-server.ps1') -Stop
    if (@(Get-CimInstance Win32_Process | Where-Object { Image-Process $_ }).Count) { throw 'Image processes remain after exact stop.' }
    Remove-Item -LiteralPath $gate
    Enable-ScheduledTask -TaskPath '\' -TaskName $taskName | Out-Null
    Start-ScheduledTask -TaskPath '\' -TaskName $taskName
    $ready = $false
    for ($attempt=0; $attempt -lt 10; $attempt++) {
        Start-Sleep -Seconds 1
        if ((Get-ScheduledTask -TaskPath '\' -TaskName $taskName).State -eq 'Running' -and
            @(Get-NetTCPConnection -State Listen -LocalPort 8801 -ErrorAction SilentlyContinue).Count -eq 2) { $ready=$true; break }
    }
    if (-not $ready) { throw 'Image task/listeners did not become ready within 10 seconds.' }
    $bindings = @(Get-NetTCPConnection -State Listen -LocalPort 8801)
    if (@($bindings | Where-Object LocalAddress -notin @('127.0.0.1',$tailIP)).Count -or
        @($bindings.LocalAddress | Sort-Object -Unique).Count -ne 2) { throw 'Unexpected image bind address.' }
    foreach ($owner in @($bindings.OwningProcess | Sort-Object -Unique)) {
        if (-not (Image-Process (Get-CimInstance Win32_Process -Filter "ProcessId=$owner"))) { throw 'Unexpected listener owner.' }
        if ($owner -in $imageProcesses.ProcessId) { throw 'Old image PID still owns listener; inspect.' }
    }
    Save-Json @($bindings | Select-Object LocalAddress,LocalPort,OwningProcess) (Join-Path $backup 'bindings-after.json')
    $postWindows = Run-Probe post
    $postMac = Run-Probe post -Mac
    if ((ConvertTo-Json -InputObject @($preWindows.loaded_models) -Compress) -cne (ConvertTo-Json -InputObject @($postWindows.loaded_models) -Compress) -or
        (ConvertTo-Json -InputObject @($preMac.loaded_models) -Compress) -cne (ConvertTo-Json -InputObject @($postMac.loaded_models) -Compress)) { throw 'Coding model residency/context changed.' }
    Assert-Protected
    $afterXML = Export-ScheduledTask -TaskPath '\' -TaskName $taskName
    if ($afterXML -cne $taskXML) { throw 'Image task definition/principal changed unexpectedly.' }
    foreach ($entry in $manifest) { if ((Hash (Join-Path $target $entry.name)) -ne $entry.candidate) { throw 'Postvalidation runtime file drift.' } }
    $result.status = 'DEPLOYED_LOCAL_AND_MAC_CHECKS_PASSED_PENDING_REVIEW'
    $result.lan = 'Mac TCP rejection with healthy allowed image and unrelated controls'
    $result.admission = 'Disabled health, empty image models, POST 503 on loopback/tailnet'
    $result.protected = 'Unrelated task definitions/process identities, guard hash and both model inventories unchanged'
    $result.files = $manifest
    $result.guard_task_state_before_and_after = $guardTaskState
    $result.windows_loaded_models_before_and_after = @($postWindows.loaded_models)
    $result.mac_loaded_models_before_and_after = @($postMac.loaded_models)
} catch {
    $result.status = if ($touched) { 'FAILED_REQUIRES_REVIEW' } else { 'BLOCKED_BEFORE_RUNTIME_CHANGE' }
    $result.error = $_.Exception.Message
    $result.error_location = $_.InvocationInfo.PositionMessage
    if ($touched) {
        $containmentErrors = @()
        foreach ($action in @(
            { if (-not (Test-Path -LiteralPath $gate)) { New-Item -ItemType File -Path $gate | Out-Null } },
            { Disable-ScheduledTask -TaskPath '\' -TaskName $taskName | Out-Null },
            { & (Join-Path $backup 'candidate-start-vibe-server.ps1') -Stop }
        )) {
            try { & $action } catch { $containmentErrors += $_.Exception.Message }
        }
        $result.failure_containment_errors = $containmentErrors
        try {
            $remaining = @(Get-CimInstance Win32_Process | Where-Object { Image-Process $_ })
            $listeners = @(Get-NetTCPConnection -State Listen -LocalPort 8801 -ErrorAction SilentlyContinue)
            $disabled = -not (Get-ScheduledTask -TaskPath '\' -TaskName $taskName).Settings.Enabled
            $result.safe_unavailable_verified = -not $remaining.Count -and -not $listeners.Count -and $disabled -and (Test-Path -LiteralPath $gate)
            if ($result.safe_unavailable_verified -and -not $containmentErrors.Count) { $result.status = 'FAILED_CLOSED_IMAGE_UNAVAILABLE' }
        } catch { $result.safe_unavailable_verified = $false }
    }
} finally {
    $result.finished = (Get-Date).ToUniversalTime().ToString('o')
    if ($manifest.Count) {
        foreach ($entry in $manifest) {
            try { $entry.after = if (Test-Path -LiteralPath (Join-Path $target $entry.name)) { Hash (Join-Path $target $entry.name) } else { $null } }
            catch { $entry.after = 'UNREADABLE' }
        }
        $result.files = $manifest
    }
    if ($registered) {
        try {
            $ops = Get-Content -LiteralPath $opsPath -Raw | ConvertFrom-Json
            $owned = @($ops.active | Where-Object id -eq $id)
            if ($owned.Count -ne 1) { throw 'Owned operation record missing/duplicated.' }
            $done = $owned[0]
            if ($result.status -eq 'FAILED_REQUIRES_REVIEW') {
                $done.status = 'RECOVERY_REQUIRED' # Keep unresolved runtime ownership active.
            } else {
                $done.status = $result.status
                $done | Add-Member -NotePropertyName finished -NotePropertyValue $result.finished
                $ops.active = @($ops.active | Where-Object id -ne $id)
                $ops.completed = @($ops.completed) + @($done)
            }
            Save-Json $ops $opsPath
        } catch { $result.journal_error = $_.Exception.Message; Write-Warning "Operation journal requires reconciliation: $($_.Exception.Message)" }
    }
    if ($backup) {
        try { Save-Json $result (Join-Path $backup 'result.json') } catch { Write-Warning "Could not save private result: $($_.Exception.Message)" }
    }
    foreach ($lease in $leases) { $lease.Dispose() }
}
$result | ConvertTo-Json -Depth 10
if ($result.status -ne 'DEPLOYED_LOCAL_AND_MAC_CHECKS_PASSED_PENDING_REVIEW') {
    $detail = if ($result.Contains('error')) { $result.error } else { 'Acceptance incomplete.' }
    throw "Phase3A $($result.status): $detail Inspect the result; do not restart old code or rerun blindly."
}
