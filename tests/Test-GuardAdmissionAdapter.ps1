# Offline adapter tests. No model calls, child termination, ACL or policy changes.
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../templates/guards/guard-lifecycle.ps1"
$passed=@()
function Assert-Admission($Condition,$Message) { if(-not $Condition){throw $Message} }
function Case($Name,[scriptblock]$Body) { & $Body; $script:passed += $Name }
Case 'native mutex acquired and released without ACL change' {
    $lease=Enter-GuardAdmissionMutex -Name ('Local\VibeSetup-Fixture-'+[guid]::NewGuid())
    try { Assert-Admission ($lease.Acquired -and -not $lease.Reconcile) 'Native mutex unavailable' }
    finally { Exit-GuardAdmissionMutex $lease }
    Assert-Admission (-not $lease.Acquired -and $null -eq $lease.Handle) 'Owned handle leaked'
    Exit-GuardAdmissionMutex $lease
}
Case 'denied mutex creation fails closed' {
    $lease=Enter-GuardAdmissionMutex -Factory { throw [UnauthorizedAccessException]::new('fixture') }
    Assert-Admission (-not $lease.Acquired -and $lease.Reconcile) 'Denied mutex accepted'
}
Case 'busy mutex disposed without releasing foreign lease' {
    $fake=[pscustomobject]@{disposed=$false}
    $fake|Add-Member ScriptMethod WaitOne {param($Timeout) return $false}
    $fake|Add-Member ScriptMethod Dispose {$this.disposed=$true}
    $lease=Enter-GuardAdmissionMutex -Factory {$fake}
    Assert-Admission (-not $lease.Acquired -and $fake.disposed) 'Busy handle leaked or acquired'
}
Case 'abandoned mutex requires durable reconciliation' {
    $fake=[pscustomobject]@{disposed=$false;released=$false}
    $fake|Add-Member ScriptMethod WaitOne {param($Timeout) throw [Threading.AbandonedMutexException]::new()}
    $fake|Add-Member ScriptMethod Dispose {$this.disposed=$true}
    $fake|Add-Member ScriptMethod ReleaseMutex {$this.released=$true}
    $lease=Enter-GuardAdmissionMutex -Factory {$fake}
    try { Assert-Admission ($lease.Acquired -and $lease.Reconcile) 'Abandoned owner adopted' }
    finally {Exit-GuardAdmissionMutex $lease}
    Assert-Admission ($fake.disposed -and $fake.released) 'Abandoned handle leaked'
}
Case 'create-new durable intent rejects owner overwrite' {
    $path=Join-Path "$PSScriptRoot/../archive/overnight/architecture-confidence/evidence" ('admission-fixture-'+[guid]::NewGuid()+'.json')
    try {
        $intent=New-GuardLaunchIntent -Path $path -Owner 'fixture-owner'
        try {New-GuardLaunchIntent -Path $path -Owner 'foreign';throw 'Intent overwrite allowed'}
        catch {Assert-Admission ($_.Exception.Message -ne 'Intent overwrite allowed') 'Overwrite accepted'}
        $saved=Get-Content -LiteralPath $path -Raw|ConvertFrom-Json
        Assert-Admission ($saved.owner -ceq 'fixture-owner' -and $saved.phase -ceq 'INTENT') 'Intent lost'
    } finally {if(Test-Path -LiteralPath $path){Remove-Item -LiteralPath $path}}
}
Case 'PID reuse running and unknown state distinguished' {
    $record=@{phase='CHILD_STARTED';pid=$PID;created_ticks=(Get-Process -Id $PID).StartTime.ToUniversalTime().Ticks}
    Assert-Admission ((Get-GuardChildIdentityStatus $record) -ceq 'RUNNING') 'Own PID identity not matched'
    $record.created_ticks--
    Assert-Admission ((Get-GuardChildIdentityStatus $record) -ceq 'FOREIGN_PID_REUSE') 'PID reuse accepted'
    Assert-Admission ((Get-GuardChildIdentityStatus $record {throw 'denied'}) -ceq 'UNKNOWN') 'Denied probe accepted'
    Assert-Admission ((Get-GuardChildIdentityStatus $record {$null}) -ceq 'EXITED') 'Absent PID not distinguished'
    $record.phase='INTENT'
    Assert-Admission ((Get-GuardChildIdentityStatus $record {throw 'Must not probe'}) -ceq 'UNKNOWN') 'Launch gap adopted'
}
Case 'admission requires every independent prerequisite' {
    $lease=@{Acquired=$true;Reconcile=$false}
    Assert-Admission ((Get-GuardAdmissionDecision $lease $null @() $true $true) -ceq 'OFFLINE_CONTRACT_ELIGIBLE') 'Synthetic control failed'
    Assert-Admission ((Get-GuardAdmissionDecision $lease @{phase='INTENT'} @() $true $true) -ceq 'RECONCILE_INTENT') 'Launch gap ignored'
    Assert-Admission ((Get-GuardAdmissionDecision $lease $null @() $true $false) -ceq 'SECURITY_REQUIRED') 'Security ignored'
    Assert-Admission ((Get-GuardAdmissionDecision $lease $null @() $false $true) -ceq 'LOADER_COVERAGE_REQUIRED') 'Loader bypass ignored'
    Assert-Admission ((Get-GuardAdmissionDecision $lease $null @('incumbent') $true $true) -ceq 'RESIDENT_MODEL') 'Resident eviction allowed'
    $lease.Reconcile=$true
    Assert-Admission ((Get-GuardAdmissionDecision $lease $null @() $true $true) -ceq 'OWNERSHIP_REQUIRED') 'Abandoned state adopted'
}
Case 'native missing PID differs from observation failure' {
    $record=@{phase='CHILD_STARTED';pid=2147483647;created_ticks=1}
    Assert-Admission ((Get-GuardChildIdentityStatus $record) -ceq 'EXITED') 'Definite missing PID not recognized'
    Assert-Admission ((Get-GuardChildIdentityStatus $record {throw [UnauthorizedAccessException]::new()}) -ceq 'UNKNOWN') 'Denied observation counted as exit'
}
@{status='PASS';count=$passed.Count;cases=$passed;scope='OFFLINE_ADAPTER_ONLY_NOT_PRODUCTION_ADMISSION'}|ConvertTo-Json -Depth 4
