# Scoped scheduler registration. -Activate is separate and never starts a mission.
param([switch]$Activate)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$homeDir=Join-Path $root 'overnight/architecture-confidence/scheduler'
$name='VibeSetup-Codex-ArchitectureConfidence'
$receiptPath=Join-Path $homeDir 'task-receipt.json'
$config=Get-Content -LiteralPath "$homeDir/config.json" -Raw | ConvertFrom-Json -DateKind String
$sid=[Security.Principal.WindowsIdentity]::GetCurrent().User.Value
if($sid -ne 'S-1-5-21-2597135025-2105777266-1643815174-1002'){throw 'Unexpected existing user'}
if(([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)){throw 'Expected Limited non-elevated installation'}
$exe=(Get-Command pwsh).Source
$baseArgs='-NoProfile -NonInteractive -WindowStyle Hidden -File "'+(Join-Path $PSScriptRoot 'run_codex_worker.ps1')+'"'
function Save-Receipt($Data){$raw=$Data|ConvertTo-Json -Depth 7;[IO.File]::WriteAllText("$receiptPath.tmp",$raw);Move-Item -LiteralPath "$receiptPath.tmp" -Destination $receiptPath -Force}
function Verify-Task($Task,[bool]$Dry){
    $expected=$baseArgs+$(if($Dry){' -DryRun'}else{''})
    $actualSid=([Security.Principal.NTAccount]::new($Task.Principal.UserId)).Translate([Security.Principal.SecurityIdentifier]).Value
    if($actualSid -ne $sid -or $Task.Principal.LogonType -ne 'Interactive' -or $Task.Principal.RunLevel -ne 'Limited' -or $Task.Actions.Execute -ne $exe -or $Task.Actions.Arguments -ne $expected -or $Task.Settings.MultipleInstances -ne 'IgnoreNew'){throw 'Task identity/action/settings mismatch'}
    $time=@($Task.Triggers|Where-Object {$_.CimClass.CimClassName -eq 'MSFT_TaskTimeTrigger'})
    if($time.Count -ne 1 -or $Task.Triggers.Count -ne 2 -or
        ([DateTimeOffset]::Parse($time[0].StartBoundary)) -ne ([DateTimeOffset]::Parse($config.anchor_utc)) -or
        $time[0].StartBoundary -notmatch '(Z|[+-]\d{2}:\d{2})$' -or
        $time[0].Repetition.Interval -ne 'PT5H' -or $time[0].Repetition.Duration -or $time[0].EndBoundary){throw 'Continuous anchored repetition mismatch'}
    if(-not $Task.Settings.StartWhenAvailable -or $Task.Settings.RunOnlyIfIdle -or $Task.Settings.AllowHardTerminate){throw 'Unexpected idle/catch-up/termination policy'}
}
if($Activate){
    $receipt=Get-Content $receiptPath -Raw|ConvertFrom-Json
    $acceptance=Get-Content "$homeDir/acceptance.json" -Raw|ConvertFrom-Json
    if(-not $acceptance.passed -or $receipt.name -ne $name -or $receipt.sid -ne $sid){throw 'Acceptance/ownership not established'}
    $task=Get-ScheduledTask -TaskName $name -ErrorAction Stop
    Verify-Task $task $true
    if($task.State -eq 'Running'){throw 'Dry-run worker still active; do not interrupt it'}
    Disable-ScheduledTask -TaskName $name|Out-Null
    # Preserve the original phase. Missed-trigger catch-up may invoke the wrapper
    # immediately on enable; the worker must not start a mission during setup.
    $anchor=[DateTimeOffset]::Parse($config.anchor_utc)
    $slot=[math]::Max(0,[math]::Floor(([DateTimeOffset]::UtcNow-$anchor).TotalHours/5)+1)
    $notBefore=$anchor.AddHours(5*$slot)
    while($notBefore -le [DateTimeOffset]::UtcNow.AddMinutes(2)){$slot++;$notBefore=$anchor.AddHours(5*$slot)}
    $config|Add-Member -Force -NotePropertyName activation_not_before_utc -NotePropertyValue $notBefore.ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
    $raw=$config|ConvertTo-Json -Depth 6
    [IO.File]::WriteAllText("$homeDir/config.json.tmp",$raw)
    Move-Item -LiteralPath "$homeDir/config.json.tmp" -Destination "$homeDir/config.json" -Force
    $receipt.status='ACTIVATING';Save-Receipt $receipt
    $action=New-ScheduledTaskAction -Execute $exe -Argument $baseArgs -WorkingDirectory $root
    Set-ScheduledTask -TaskName $name -Action $action|Out-Null
    Verify-Task (Get-ScheduledTask -TaskName $name) $false
    Enable-ScheduledTask -TaskName $name|Out-Null
    $receipt.status='ACTIVE_WAITING_FIRST_OCCURRENCE';$receipt.arguments=$baseArgs
    $receipt|Add-Member -Force -NotePropertyName activation_not_before_utc -NotePropertyValue $config.activation_not_before_utc
    Save-Receipt $receipt
    Export-ScheduledTask -TaskName $name|Set-Content "$homeDir/task-active.xml"
    Get-ScheduledTask -TaskName $name|Select-Object TaskName,State
    return
}
if(Test-Path -LiteralPath $receiptPath){throw 'Existing receipt; reconcile, never replay registration'}
if(Get-ScheduledTask -TaskName $name -ErrorAction SilentlyContinue){throw 'Existing unowned task; do not overwrite'}
$anchor=[DateTimeOffset]::Parse($config.anchor_utc)
if($anchor -le [DateTimeOffset]::UtcNow){throw 'Anchor already due; no immediate mission or reanchoring during installation'}
$trigger=New-ScheduledTaskTrigger -Once -At $anchor.LocalDateTime -RepetitionInterval (New-TimeSpan -Hours 5)
$trigger.StartBoundary=$config.anchor_utc
$trigger.Repetition.StopAtDurationEnd=$false
# Catch up at login to latest due slot only. This never resets the UTC anchor;
# before the first anchor the worker returns NOT_DUE without launching Codex.
$login=New-ScheduledTaskTrigger -AtLogOn -User $sid
$principal=New-ScheduledTaskPrincipal -UserId $sid -LogonType Interactive -RunLevel Limited
$settings=New-ScheduledTaskSettingsSet -MultipleInstances IgnoreNew -StartWhenAvailable -ExecutionTimeLimit (New-TimeSpan -Minutes 40) -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
$settings.Enabled=$false;$settings.AllowHardTerminate=$false
$action=New-ScheduledTaskAction -Execute $exe -Argument ($baseArgs+' -DryRun') -WorkingDirectory $root
$definition=New-ScheduledTask -Action $action -Trigger @($trigger,$login) -Principal $principal -Settings $settings -Description 'Codex subscription-only staged read-only Architecture Confidence work; no interactive Codex activity gate; no OpenCode. Continuous PT5H UTC anchor; latest-slot catch-up.'
$receipt=[ordered]@{name=$name;sid=$sid;status='REGISTERING_DISABLED';anchor_utc=$config.anchor_utc;interval='PT5H';run_level='Limited';logon_type='Interactive';credentials='Existing saved ChatGPT; no password';before='No owned existing task; registration without Force';arguments=$baseArgs+' -DryRun';rollback='Disable/unregister ONLY this task after verifying SID and exact action; preserve interactive Codex and guard. No model/service cleanup.'}
Save-Receipt $receipt
Register-ScheduledTask -TaskName $name -InputObject $definition -ErrorAction Stop|Out-Null
Verify-Task (Get-ScheduledTask -TaskName $name) $true
$receipt.status='REGISTERED_DISABLED_DRY_RUN_ACTION';Save-Receipt $receipt
Export-ScheduledTask -TaskName $name|Set-Content "$homeDir/task-before-activation.xml"
Get-ScheduledTask -TaskName $name|Select-Object TaskName,State
