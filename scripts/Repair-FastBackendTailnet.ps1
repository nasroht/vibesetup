#requires -Version 7.2
<# User-authorized single Tailscale TCP forward; no firewall/model/task changes. #>
[CmdletBinding()]
param([switch]$Apply)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
if (-not $Apply) { throw 'Review proposal029 and use -Apply only with explicit scoped user authorization.' }
$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
if ($env:COMPUTERNAME -ine 'MINIWIN' -or -not ([Security.Principal.WindowsPrincipal]$identity).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw 'Requires the existing MINIWIN Administrator context.' }
$root = Split-Path -Parent $PSScriptRoot
$mission = Join-Path $root 'overnight/architecture-confidence'
$tailIP = '100.96.121.73'
$id = 'fast-tailnet-repair-' + (Get-Date -Format yyyyMMddTHHmmss) + '-' + [guid]::NewGuid().ToString('N').Substring(0,8)
$leases = @(); $backup = $null; $registered = $false; $ownedForward = $false
$result = [ordered]@{id=$id;status='PREFLIGHT';started=(Get-Date).ToUniversalTime().ToString('o');runtime_changed=$false;scope='One Tailscale IPv4 TCP1234 forward to loopback1234; no model reload or firewall edits'}
$applyArgs = @('interface','portproxy','add','v4tov4',"listenaddress=$tailIP",'listenport=1234','connectaddress=127.0.0.1','connectport=1234','protocol=tcp')
$rollbackArgs = @('interface','portproxy','delete','v4tov4',"listenaddress=$tailIP",'listenport=1234','protocol=tcp')
function Save-Json($value, [string]$path) {
    $tmp = "$path.$([guid]::NewGuid().ToString('N')).tmp"
    [IO.File]::WriteAllText($tmp,(ConvertTo-Json -InputObject $value -Depth 100))
    if (Test-Path -LiteralPath $path) { [IO.File]::Replace($tmp,$path,[System.Management.Automation.Language.NullString]::Value) }
    else { [IO.File]::Move($tmp,$path) }
}
function Hash([string]$path) { (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant() }
function Forward-Rows {
    $out = @(& netsh.exe interface portproxy show v4tov4)
    if ($LASTEXITCODE -ne 0) { throw 'Cannot read current forwarding configuration.' }
    @($out | Where-Object { $_ -match '^\s*(?:\d{1,3}\.){3}\d{1,3}\s+\d+\s+' })
}
function Models {
    $r = Invoke-RestMethod http://127.0.0.1:1234/api/v0/models -TimeoutSec 4
    @($r.data | Where-Object state -eq 'loaded' | Select-Object id,loaded_context_length,max_context_length,quantization | Sort-Object id)
}
function Protected-Tasks {
    $map = [ordered]@{}
    foreach ($name in @('VibeSetup-VibeServer-Boot','VibeSetup-RecoveryOnly-Guard','VibeSetup-OpenWebUI-Boot','VibeSetup-VRAMGuard-Boot','VibeSetup-Codex-ArchitectureConfidence')) {
        $map[$name] = Export-ScheduledTask -TaskPath '\' -TaskName $name
    }
    return $map
}
function Mac-Probe([string]$phase) {
    $probe = @'
import json,socket,urllib.request,urllib.error,errno
op=urllib.request.build_opener(urllib.request.ProxyHandler({}))
def get(url):
 with op.open(url,timeout=4) as r:
  if r.status!=200:raise RuntimeError('Unhealthy HTTP control')
  return json.load(r)
remote=get('http://miniwin:1234/api/v0/models')
models=sorted([{'id':r.get('id'),'context':r.get('loaded_context_length'),'quantization':r.get('quantization')} for r in remote['data'] if r.get('state')=='loaded'],key=lambda r:r['id'])
local=get('http://127.0.0.1:1234/api/v0/models')
mac=sorted([{'id':r.get('id'),'context':r.get('loaded_context_length')} for r in local['data'] if r.get('state')=='loaded'],key=lambda r:r['id'])
image=get('http://100.96.121.73:8801/health')
if image.get('image_generation')!='disabled_pending_security_and_ownership_acceptance':raise RuntimeError('Image admission state changed')
try:
 s=socket.create_connection(('192.168.86.31',1234),timeout=4);s.close()
except OSError as e:
 if not(isinstance(e,(ConnectionRefusedError,TimeoutError,socket.timeout)) or e.errno in (errno.ECONNREFUSED,errno.ETIMEDOUT)):raise
 lan='refused_or_timeout_with_healthy_tailnet_control'
else:raise RuntimeError('Normal LAN unexpectedly accepts model API')
print(json.dumps({'passed':True,'configured_backend':'miniwin:1234','windows_models':models,'mac_models':mac,'image_admission':'CLOSED','lan':lan}))
'@
    $out = @($probe | & ssh.exe -o BatchMode=yes -o StrictHostKeyChecking=yes -o UpdateHostKeys=no -o ConnectTimeout=5 -o ServerAliveInterval=5 -o ServerAliveCountMax=1 mac python3 - 2> "$backup/mac-$phase.stderr.txt")
    $code = $LASTEXITCODE
    $out | Set-Content "$backup/mac-$phase.json" -Encoding utf8
    if ($code -ne 0) { throw 'Mac metadata/LAN acceptance failed; inspect private evidence.' }
    $parsed = ($out -join "`n") | ConvertFrom-Json
    if (-not $parsed.passed) { throw 'Mac probe did not accept forwarding.' }
    return $parsed
}
try {
    foreach ($path in @("$mission/mission-write.lock","$mission/scheduler/worker.lock")) {
        $s=[IO.File]::Open($path,'Open','ReadWrite','ReadWrite')
        try { $s.Lock(0,1) } catch { $s.Dispose(); throw 'Mission/worker busy.' }
        $leases += $s
    }
    $opsPath="$mission/operations.json"; $ops=Get-Content $opsPath -Raw|ConvertFrom-Json
    $child=Get-Content "$mission/scheduler/active-child.json" -Raw|ConvertFrom-Json
    if (@($ops.active).Count -or $child.status -ne 'TERMINAL') { throw 'Concurrent/unreconciled operation.' }
    $actualIP=@(& 'C:/Program Files/Tailscale/tailscale.exe' ip -4)
    if ($LASTEXITCODE -ne 0 -or $actualIP.Count -ne 1 -or $actualIP[0].Trim() -ne $tailIP) { throw 'Reviewed Tailscale address changed.' }
    if ((Get-Service iphlpsvc).Status -ne 'Running') { throw 'IP Helper not already running; no service restart authorized.' }
    if (@(Forward-Rows).Count) { throw 'Forward configuration changed; review before any mutation.' }
    $modelsBefore = Models
    if (@($modelsBefore).Count -ne 1 -or $modelsBefore[0].id -ne 'qwen3-14b' -or $modelsBefore[0].loaded_context_length -ne 24576) { throw 'Expected incumbent model baseline changed.' }
    $tasksBefore = Protected-Tasks
    $guardBefore = Hash 'C:/Scripts/gpu-guard.ps1'
    $configBefore = Hash "$mission/scheduler/config.json"
    if ((Invoke-WebRequest http://127.0.0.1:8080/health -TimeoutSec 4).StatusCode -ne 200) { throw 'WebUI baseline failed.' }
    if (Test-Path C:/Scripts/vibe-image.maintenance) { throw 'Unexpected image maintenance operation.' }
    $backup = Join-Path $env:LOCALAPPDATA $id
    New-Item -ItemType Directory -Path $backup | Out-Null
    $acl=[Security.AccessControl.DirectorySecurity]::new(); $acl.SetAccessRuleProtection($true,$false)
    foreach($sid in @($identity.User,[Security.Principal.SecurityIdentifier]::new('S-1-5-18'))) { $acl.AddAccessRule([Security.AccessControl.FileSystemAccessRule]::new($sid,'FullControl','ContainerInherit,ObjectInherit','None','Allow')) }
    Set-Acl -LiteralPath $backup -AclObject $acl
    $result.backup_directory=$backup; $result.before_models=$modelsBefore
    Save-Json $tasksBefore "$backup/tasks-before.json"
    & netsh.exe interface portproxy dump | Set-Content "$backup/portproxy-before.txt" -Encoding utf8
    if ($LASTEXITCODE -ne 0) { throw 'Cannot capture forwarding rollback baseline.' }
    Save-Json @{apply=$applyArgs;rollback=$rollbackArgs;guard=$guardBefore;scheduler=$configBefore} "$backup/plan.json"
    $op=[pscustomobject]@{id=$id;status='IN_PROGRESS';owner='user-approved-fast-route-repair';started=$result.started;deadline=(Get-Date).ToUniversalTime().AddMinutes(5).ToString('o');scope=$result.scope;rollback=($rollbackArgs -join ' ');private_directory=$backup}
    $ops.active=@($ops.active)+@($op); Save-Json $ops $opsPath; $registered=$true
    if (@(Forward-Rows).Count) { throw 'Forwarding configuration changed immediately before mutation.' }
    $ownedForward=$true
    $applyOutput=@(& netsh.exe @applyArgs); $applyCode=$LASTEXITCODE
    $applyOutput|Set-Content "$backup/apply.txt" -Encoding utf8
    if ($applyCode -ne 0) { throw 'Forwarding add failed; no alternate executor or security change will be attempted.' }
    $result.runtime_changed=$true
    $rows=@(Forward-Rows)
    if ($rows.Count -ne 1 -or $rows[0] -notmatch '^\s*100\.96\.121\.73\s+1234\s+127\.0\.0\.1\s+1234\s*$') { throw 'Resulting forwarding configuration differs from the approved scope.' }
    $result.mac_acceptance = Mac-Probe 'post'
    $modelsAfter=Models
    if ((ConvertTo-Json -InputObject $modelsBefore -Compress) -cne (ConvertTo-Json -InputObject $modelsAfter -Compress)) { throw 'Loaded model identity/context changed.' }
    if ((ConvertTo-Json -InputObject (Protected-Tasks) -Compress) -cne (ConvertTo-Json -InputObject $tasksBefore -Compress)) { throw 'Protected task definition changed.' }
    if ((Hash C:/Scripts/gpu-guard.ps1) -cne $guardBefore -or (Hash "$mission/scheduler/config.json") -cne $configBefore) { throw 'Protected guard/scheduler changed.' }
    if ((Invoke-WebRequest http://127.0.0.1:8080/health -TimeoutSec 4).StatusCode -ne 200) { throw 'WebUI no longer healthy.' }
    $result.status='RESTORED_AND_VERIFIED'; $result.forward=@{listen_address=$tailIP;listen_port=1234;connect_address='127.0.0.1';connect_port=1234}; $result.models_after=$modelsAfter
    $result.rollback=($rollbackArgs -join ' '); $result.no_firewall_model_task_changes=$true
} catch {
    $result.error=$_.Exception.Message; $result.status='BLOCKED_BEFORE_CHANGE'
    if ($ownedForward) {
        $result.status='FAILED_REQUIRES_REVIEW'
        try {
            & netsh.exe @rollbackArgs | Set-Content "$backup/rollback.txt" -Encoding utf8
            if ($LASTEXITCODE -ne 0) { throw 'Exact rollback deletion failed.' }
            if (@(Forward-Rows).Count) { throw 'Unexpected forwarding rows after rollback.' }
            $null=Models
            $result.status='FAILED_ROLLED_BACK_LOOPBACK_HEALTHY'
        } catch { $result.rollback_error=$_.Exception.Message }
    }
} finally {
    $result.finished=(Get-Date).ToUniversalTime().ToString('o')
    if ($registered) {
        try {
            $ops=Get-Content $opsPath -Raw|ConvertFrom-Json; $owned=@($ops.active|Where-Object id -eq $id)
            if($owned.Count -ne 1){throw 'Owned operation record missing/duplicated.'}
            $owned[0].status=$result.status
            if($result.status -ne 'FAILED_REQUIRES_REVIEW'){
                $owned[0]|Add-Member -NotePropertyName finished -NotePropertyValue $result.finished
                $ops.active=@($ops.active|Where-Object id -ne $id);$ops.completed=@($ops.completed)+@($owned[0])
            }
            Save-Json $ops $opsPath
        }catch{$result.journal_error=$_.Exception.Message}
    }
    if($backup){Save-Json $result "$backup/result.json"}
    foreach($s in $leases){$s.Dispose()}
}
$result|ConvertTo-Json -Depth 12
if($result.status -ne 'RESTORED_AND_VERIFIED'){throw "Fast backend $($result.status): $($result.error)"}
