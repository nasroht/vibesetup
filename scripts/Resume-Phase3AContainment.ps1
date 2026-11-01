#requires -Version 7.2
# Approved repair-forward recovery after FAILED_CLOSED_IMAGE_UNAVAILABLE.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
$root = Split-Path -Parent $PSScriptRoot
$mission = "$root/overnight/architecture-confidence"
$taskName = 'VibeSetup-VibeServer-Boot'
$gate = 'C:/Scripts/vibe-image.maintenance'
$target = 'C:/Scripts'
$candidate = "$root/templates/start-vibe-server.ps1"
$candidateHash = 'b559e1f67f30fed40cdb4c9412f61d9c82845fface5b2157835aa0a23ee5c951'
$id = 'phase3a-repair-forward-' + (Get-Date -Format yyyyMMddTHHmmss) + '-' + [guid]::NewGuid().ToString('N').Substring(0,8)
$leases = @(); $backup=$null; $registered=$false; $gateRemoved=$false; $taskStarted=$false
$result = [ordered]@{id=$id;status='PREFLIGHT';started=(Get-Date).ToUniversalTime().ToString('o');runtime_changed=$false}
function Hash([string]$path) {[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([IO.File]::ReadAllBytes($path))).ToLowerInvariant()}
function SaveJson($value,[string]$path) {
    $tmp="$path.$([guid]::NewGuid().ToString('N')).tmp"
    [IO.File]::WriteAllText($tmp,(ConvertTo-Json -InputObject $value -Depth 100))
    if(Test-Path -LiteralPath $path){[IO.File]::Replace($tmp,$path,[System.Management.Automation.Language.NullString]::Value)}else{[IO.File]::Move($tmp,$path)}
}
function ImageProc($p) {
    if($p.Name -in @('python.exe','pythonw.exe')){return $p.CommandLine -match '^\s*(?:"[^"]+"|\S+)\s+"?C:\\Scripts\\vibe-server\.py"?(?:\s+(?:--port\s+)?\d+)?\s*$'}
    if($p.Name -in @('pwsh.exe','powershell.exe')){return $p.CommandLine -match '^\s*(?:"[^"]+"|\S+)\s+(?:(?:-NoProfile|-NonInteractive|-WindowStyle\s+Hidden|-ExecutionPolicy\s+\w+)\s+)*-File\s+"?C:\\Scripts\\run-vibe-server\.ps1"?\s*$'}
    return $false
}
function Probe($mode,[switch]$mac) {
    $argsProbe=@('--mode',$mode,'--image-url',"http://$tailIP`:8801")
    if($mode -eq 'pre'){$argsProbe+='--metadata-only'}
    if($mac){$argsProbe+=@('--control-url','http://127.0.0.1:1234/api/v0/models');if($mode -eq 'post'){$argsProbe+=@('--blocked-host','192.168.86.31')};$out=@((Get-Content "$backup/probe.py" -Raw | & $ssh @sshOpt mac python3 - @argsProbe))}
    else{$argsProbe+=@('--image-url','http://127.0.0.1:8801','--control-url','http://127.0.0.1:8080/health');$out=@(& $python -B "$backup/probe.py" @argsProbe)}
    $label=if($mac){'mac'}else{'windows'}
    $out|Set-Content "$backup/$label-$mode.json" -Encoding utf8
    if($LASTEXITCODE -ne 0){throw "$mode probe failed; inspect private evidence"}
    $parsed=($out -join "`n")|ConvertFrom-Json
    if(-not $parsed.passed){throw "$mode probe acceptance failed"};return $parsed
}
try {
    if($env:COMPUTERNAME -ine 'MINIWIN' -or -not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)){throw 'Requires existing MINIWIN Administrator session'}
    foreach($path in @("$mission/mission-write.lock","$mission/scheduler/worker.lock")){$s=[IO.File]::Open($path,'Open','ReadWrite','ReadWrite');try{$s.Lock(0,1)}catch{$s.Dispose();throw 'Mission or worker lock unavailable'};$leases+=$s}
    $opsPath="$mission/operations.json";$ops=Get-Content $opsPath -Raw|ConvertFrom-Json;$child=Get-Content "$mission/scheduler/active-child.json" -Raw|ConvertFrom-Json
    if(@($ops.active).Count -or $child.status -ne 'TERMINAL'){throw 'Concurrent mission operation'}
    if((Hash $candidate) -ne $candidateHash){throw 'Repair candidate drift'}
    if(-not (Test-Path $gate)){throw 'Fail-closed maintenance gate absent'}
    $task=Get-ScheduledTask -TaskPath '\' -TaskName $taskName
    if($task.Settings.Enabled -or $task.State -eq 'Running'){throw 'Image task must remain disabled and stopped'}
    $pins=@{'image_admission.py'='b6bc771fad2881c19373b01254c412e18370f204e9a344aa05b809fcd91f2d45';'vibe-server.py'='36dfd02fe4dc650c71bb8751705eca43ec44442eabd3044a345e5127629d1fd2';'sdxl_runner.py'='9c968749dc78342591786d6947da2e32fa1ee08695baec286d338e6dcd211ff3';'run-vibe-server.ps1'='eb98ad7ba759f5d94a7222a3e92677fe06e42e108d62530895b1da63edc8bc6b'}
    foreach($n in $pins.Keys){if((Hash "$target/$n") -ne $pins[$n]){throw "Secure runtime drift: $n"}}
    if((Hash "$target/gpu-guard.ps1") -ne 'aed220d59f2960fe004b5225f29f1081dcc0a82e99c02efe9012c6840c9b3dae'){throw 'Protected guard drift'}
    if(@(Get-CimInstance Win32_Process|Where-Object{ImageProc $_}).Count){throw 'Image process unexpectedly active'}
    $allProcesses=@(Get-CimInstance Win32_Process -ErrorAction Stop)
    $base=@($allProcesses|Where-Object{$_.Name -match '^(?:pythonw?\.exe|llmster\.exe|LM Studio\.exe|sshd\.exe|tailscaled\.exe|open-webui\.exe|codex(?:-[\w.-]+)?\.exe)$' -or $_.CommandLine -match '(?i)C:\\Scripts\\(?:gpu-guard|vram-guard(?:-miniwin)?)\.ps1' }|Where-Object{-not(ImageProc $_)}|Select-Object ProcessId,CreationDate,Name)
    $loaded=(Invoke-RestMethod http://127.0.0.1:1234/api/v0/models -TimeoutSec 5).data|Where-Object state -eq 'loaded'|ConvertTo-Json -Compress
    $webui=(Invoke-WebRequest http://127.0.0.1:8080/health -TimeoutSec 5).StatusCode;if($webui -ne 200){throw 'WebUI baseline unhealthy'}
    $tailIP=(& 'C:/Program Files/Tailscale/tailscale.exe' ip -4).Trim();if($LASTEXITCODE -ne 0){throw 'Cannot read Tailscale address'}
    $python=(Get-Command python.exe).Source;$ssh=(Get-Command ssh.exe).Source;$sshOpt=@('-o','BatchMode=yes','-o','StrictHostKeyChecking=yes','-o','UpdateHostKeys=no','-o','ConnectTimeout=5','-o','ConnectionAttempts=1','-o','ServerAliveInterval=5','-o','ServerAliveCountMax=1')
    $backup=Join-Path $env:LOCALAPPDATA $id;New-Item -ItemType Directory $backup|Out-Null
    $acl=[Security.AccessControl.DirectorySecurity]::new();$acl.SetAccessRuleProtection($true,$false);$sid=[Security.Principal.WindowsIdentity]::GetCurrent().User
    $acl.AddAccessRule([Security.AccessControl.FileSystemAccessRule]::new($sid,'FullControl','ContainerInherit,ObjectInherit','None','Allow'));$acl.AddAccessRule([Security.AccessControl.FileSystemAccessRule]::new([Security.Principal.SecurityIdentifier]::new('S-1-5-18'),'FullControl','ContainerInherit,ObjectInherit','None','Allow'));Set-Acl $backup $acl
    Copy-Item "$root/scripts/phase3a_operator_probe.py" "$backup/probe.py";$originalLauncherHash=Hash "$target/start-vibe-server.ps1";Copy-Item "$target/start-vibe-server.ps1" "$backup/original-start-vibe-server.ps1";Copy-Item $candidate "$backup/candidate-start-vibe-server.ps1"
    if((Hash "$backup/original-start-vibe-server.ps1") -ne $originalLauncherHash -or (Hash "$backup/candidate-start-vibe-server.ps1") -ne $candidateHash){throw 'Repair backup hash failure'}
    $result.backup_directory=$backup;$result.protected_loaded_models_before=($loaded|ConvertFrom-Json);$result.image_task_xml_before=Export-ScheduledTask -TaskPath '\' -TaskName $taskName
    $op=[pscustomobject]@{id=$id;status='IN_PROGRESS';owner='human-authorized repair-forward';scope='Install tested image stop fix; start only image task; verify closed admission/perimeter';started=$result.started;deadline=(Get-Date).AddMinutes(10).ToUniversalTime().ToString('o');rollback='Keep repair and secure image files; gate; disable only image task; exact image-only stop; never restore wildcard originals.'}
    $ops.active=@($ops.active)+@($op);SaveJson $ops $opsPath;$registered=$true
    $staged="$backup/install-start-vibe-server.ps1";Copy-Item $candidate $staged;if((Hash $staged) -ne $candidateHash){throw 'Staged fix drift'}
    [IO.File]::Replace($staged,"$target/start-vibe-server.ps1",[System.Management.Automation.Language.NullString]::Value);$result.runtime_changed=$true
    if((Hash "$target/start-vibe-server.ps1") -ne $candidateHash){throw 'Installed launcher fix hash mismatch'}
    Probe pre|Out-Null;Probe pre -mac|Out-Null
    Remove-Item -LiteralPath $gate;$gateRemoved=$true
    Enable-ScheduledTask -TaskPath '\' -TaskName $taskName|Out-Null;Start-ScheduledTask -TaskPath '\' -TaskName $taskName;$taskStarted=$true
    $ready=$false;for($i=0;$i -lt 45;$i++){Start-Sleep -Seconds 1;try{$health=Invoke-RestMethod "http://127.0.0.1:8801/health" -TimeoutSec 1;if($health.node -eq 'miniwin' -and $health.status -in @('ready','available') -and (Get-ScheduledTask -TaskPath '\' -TaskName $taskName).State -eq 'Running'){$ready=$true;break}}catch{}}
    if(-not $ready){throw 'Image task/listener did not become ready within45 seconds'}
    $result.windows_post=Probe post;$result.mac_post=Probe post -mac
    $loadedAfter=(Invoke-RestMethod http://127.0.0.1:1234/api/v0/models -TimeoutSec 5).data|Where-Object state -eq 'loaded'|ConvertTo-Json -Compress
    if($loadedAfter -cne $loaded){throw 'Windows model metadata changed'}
    if((Invoke-WebRequest http://127.0.0.1:8080/health -TimeoutSec 5).StatusCode -ne 200){throw 'WebUI health changed'}
    foreach($p in $base){$fresh=Get-CimInstance Win32_Process -Filter "ProcessId=$($p.ProcessId)";if(-not $fresh -or $fresh.CreationDate -ne $p.CreationDate){throw "Protected process identity changed: $($p.ProcessId)"}}
    if((Hash "$target/gpu-guard.ps1") -ne 'aed220d59f2960fe004b5225f29f1081dcc0a82e99c02efe9012c6840c9b3dae'){throw 'Guard changed'}
    $afterTaskXml=Export-ScheduledTask -TaskPath '\' -TaskName $taskName
    [xml]$beforeDocument=$result.image_task_xml_before
    [xml]$afterDocument=$afterTaskXml
    foreach($document in @($beforeDocument,$afterDocument)){
        $enabledNode=$document.SelectSingleNode("/*[local-name()='Task']/*[local-name()='Settings']/*[local-name()='Enabled']")
        if($null -ne $enabledNode){[void]$enabledNode.ParentNode.RemoveChild($enabledNode)}
    }
    if($beforeDocument.DocumentElement.OuterXml -cne $afterDocument.DocumentElement.OuterXml){$result.task_xml_after=$afterTaskXml;throw 'Image task definition changed outside its enabled state'}
    $result.status='DEPLOYED_AND_VERIFIED';$result.bindings='Loopback and Tailscale independently HTTP verified; LAN rejected from Mac while allowed paths healthy';$result.protected='Model inventory, WebUI, task definition, guard hash and protected process identities unchanged'
} catch {
    $result.error=$_.Exception.Message;$result.status=if($result.runtime_changed){'FAILED_CLOSED_IMAGE_UNAVAILABLE'}else{'BLOCKED'}
    if($result.runtime_changed){try{if(-not(Test-Path $gate)){New-Item -ItemType File -Path $gate|Out-Null};Disable-ScheduledTask -TaskPath '\' -TaskName $taskName|Out-Null;& "$target/start-vibe-server.ps1" -Stop;$result.safe_unavailable_verified=(@(Get-CimInstance Win32_Process|Where-Object{ImageProc $_}).Count -eq 0 -and @(Get-NetTCPConnection -State Listen -LocalPort 8801 -ErrorAction SilentlyContinue).Count -eq 0 -and -not(Get-ScheduledTask -TaskPath '\' -TaskName $taskName).Settings.Enabled)}catch{$result.containment_error=$_.Exception.Message}}
} finally {
    $result.finished=(Get-Date).ToUniversalTime().ToString('o')
    if($registered){try{$ops=Get-Content $opsPath -Raw|ConvertFrom-Json;$owned=@($ops.active|Where-Object id -eq $id);if($owned.Count -eq 1){$ops.active=@($ops.active|Where-Object id -ne $id);$ops.completed=@($ops.completed)+@($owned[0]);SaveJson $ops $opsPath}}catch{$result.journal_error=$_.Exception.Message}}
    if($backup){SaveJson $result "$backup/result.json"}
    foreach($l in $leases){$l.Dispose()}
}
$result|ConvertTo-Json -Depth 12
if($result.status -ne 'DEPLOYED_AND_VERIFIED'){throw "Phase3A recovery $($result.status): $($result.error)"}
