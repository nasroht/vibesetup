#requires -Version 7.2
# User-authorized prerequisite recovery; no installs, task edits or model swaps.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$mission = Join-Path $root 'overnight/architecture-confidence'
$id = 'phase3a-lmstudio-recovery-' + (Get-Date -Format yyyyMMddTHHmmss)
$leases = @()
$registered = $false
$private = $null
$result = [ordered]@{id=$id;status='PREFLIGHT';started=(Get-Date).ToUniversalTime().ToString('o');rollback='Leave failed/unavailable server stopped; do not restore wildcard binding or unload models automatically. Review private config backup before further changes.'}
function Save-Json($value,$path) {
    $temp = "$path.$([guid]::NewGuid().ToString('N')).tmp"
    [IO.File]::WriteAllText($temp, (ConvertTo-Json -InputObject $value -Depth 100))
    [IO.File]::Move($temp,$path,$true)
}
try {
    foreach ($path in @("$mission/mission-write.lock","$mission/scheduler/worker.lock")) {
        $stream = [IO.File]::Open($path,'Open','ReadWrite','ReadWrite')
        try { $stream.Lock(0,1) } catch { $stream.Dispose(); throw }
        $leases += $stream
    }
    $opsPath = "$mission/operations.json"
    $ops = Get-Content $opsPath -Raw | ConvertFrom-Json
    $child = Get-Content "$mission/scheduler/active-child.json" -Raw | ConvertFrom-Json
    if (@($ops.active).Count -or $child.status -ne 'TERMINAL') { throw 'Mission busy; no start.' }
    $private = Join-Path $env:LOCALAPPDATA $id
    New-Item -ItemType Directory -Path $private | Out-Null
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $acl = [Security.AccessControl.DirectorySecurity]::new()
    $acl.SetAccessRuleProtection($true,$false)
    foreach ($sid in @($identity.User,[Security.Principal.SecurityIdentifier]::new('S-1-5-18'))) {
        $acl.AddAccessRule([Security.AccessControl.FileSystemAccessRule]::new($sid,'FullControl','ContainerInherit,ObjectInherit','None','Allow'))
    }
    Set-Acl -LiteralPath $private -AclObject $acl
    $result.private_directory = $private
    foreach ($name in @('http-server-config.json','http-server.json','cli-pref.json')) {
        Copy-Item -LiteralPath "$env:USERPROFILE/.lmstudio/.internal/$name" -Destination $private
    }
    $op = [pscustomobject]@{id=$id;status='IN_PROGRESS';owner='Codex current user authorization';scope='Start existing Windows LM Studio API on loopback 1234 only; no model swap';started=$result.started;deadline=(Get-Date).AddMinutes(5).ToUniversalTime().ToString('o');rollback=$result.rollback;private_directory=$private}
    $ops.active = @($ops.active) + @($op)
    Save-Json $ops $opsPath
    $registered = $true
    & "$env:USERPROFILE/.lmstudio/bin/lms.exe" server start --port 1234 --bind 127.0.0.1 *> "$private/start-output.txt"
    $result.start_exit = $LASTEXITCODE
    if ($LASTEXITCODE -ne 0) { throw 'LM Studio start failed; inspect private output; no alternate startup attempted.' }
    $result.status = 'START_COMMAND_SUCCEEDED_PENDING_METADATA_VERIFICATION'
} catch {
    $result.status = 'FAILED_REQUIRES_REVIEW'
    $result.error = $_.Exception.Message
} finally {
    $result.finished = (Get-Date).ToUniversalTime().ToString('o')
    if ($registered) {
        $ops = Get-Content $opsPath -Raw | ConvertFrom-Json
        $owned = @($ops.active | Where-Object id -eq $id)
        if ($owned.Count -eq 1) {
            $owned[0].status = $result.status
            $owned[0] | Add-Member -NotePropertyName finished -NotePropertyValue $result.finished
            $ops.active = @($ops.active | Where-Object id -ne $id)
            $ops.completed = @($ops.completed) + @($owned[0])
            Save-Json $ops $opsPath
        }
    }
    if ($private) { Save-Json $result "$private/result.json" }
    foreach ($lease in $leases) { $lease.Dispose() }
}
$result | ConvertTo-Json
