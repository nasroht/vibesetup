# Shared lifecycle policy. Dot-sourcing defines functions only; no runtime side effects.
# No server start/stop: the LM Studio HTTP server is shared infrastructure.
# Admission adapters below are intentionally NOT wired to production load paths.
# Passing synthetic coverage/security flags cannot open either image-script gate.
function Enter-GuardAdmissionMutex {
    param([string]$Name = 'Global\VibeSetup-GPU-Admission-v1',
        [scriptblock]$Factory = { param($Name) [Threading.Mutex]::new($false, $Name) })
    $handle = $null
    try {
        $handle = & $Factory $Name
        $abandoned = $false
        try { $acquired = $handle.WaitOne(0) }
        catch {
            $cause = $_.Exception
            while ($null -ne $cause.InnerException) { $cause = $cause.InnerException }
            if ($cause -is [Threading.AbandonedMutexException]) { $acquired = $true; $abandoned = $true }
            else { throw }
        }
        if (-not $acquired) { $handle.Dispose(); return @{ Acquired=$false; Reconcile=$true; Handle=$null } }
        return @{ Acquired=$true; Reconcile=$abandoned; Handle=$handle }
    } catch {
        if ($null -ne $handle) { $handle.Dispose() }
        return @{ Acquired=$false; Reconcile=$true; Handle=$null }
    }
}

function Exit-GuardAdmissionMutex {
    param($Lease)
    if ($Lease.Acquired -and $null -ne $Lease.Handle) {
        try { $Lease.Handle.ReleaseMutex() }
        finally { $Lease.Handle.Dispose(); $Lease.Handle=$null; $Lease.Acquired=$false }
    }
}

function New-GuardLaunchIntent {
    param([string]$Path, [string]$Owner)
    if ($Owner -notmatch '^[a-zA-Z0-9_-]{1,128}$') { throw 'Invalid launch owner' }
    $intent = @{ version=1; owner=$Owner; phase='INTENT'; created_utc=[DateTimeOffset]::UtcNow.ToString('o') }
    # CreateNew, not an exists-then-write race. An existing marker survives crashes.
    $stream = [IO.File]::Open($Path, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::None)
    try {
        $bytes = [Text.Encoding]::UTF8.GetBytes(($intent | ConvertTo-Json -Compress))
        $stream.Write($bytes,0,$bytes.Length); $stream.Flush($true)
    } finally { $stream.Dispose() }
    return $intent
}

function Get-GuardChildIdentityStatus {
    param($Record, [scriptblock]$Probe = {
        param($Id)
        try { Get-Process -Id $Id -ErrorAction Stop }
        catch {
            if ($_.FullyQualifiedErrorId -like 'NoProcessFoundForGivenId,*') { return $null }
            throw # Access denied and unknown observations are not exit proof.
        }
    })
    if ($Record.phase -cne 'CHILD_STARTED' -or $Record.pid -le 0 -or $Record.created_ticks -le 0) { return 'UNKNOWN' }
    try {
        $child = & $Probe $Record.pid
        if ($null -eq $child) { return 'EXITED' }
        if ($child.StartTime.ToUniversalTime().Ticks -ne $Record.created_ticks) { return 'FOREIGN_PID_REUSE' }
        return 'RUNNING'
    } catch { return 'UNKNOWN' }
}

function Get-GuardAdmissionDecision {
    param($Lease, $Intent, [object[]]$Models, [bool]$AllLoadersExcluded, [bool]$SecurityAccepted)
    if (-not $Lease.Acquired -or $Lease.Reconcile) { return 'OWNERSHIP_REQUIRED' }
    if ($null -ne $Intent) { return 'RECONCILE_INTENT' }
    if (-not $SecurityAccepted) { return 'SECURITY_REQUIRED' }
    if (-not $AllLoadersExcluded) { return 'LOADER_COVERAGE_REQUIRED' }
    if ($Models.Count) { return 'RESIDENT_MODEL' }
    return 'OFFLINE_CONTRACT_ELIGIBLE'
}

function Invoke-GuardLms {
    param([string[]]$Arguments, [int]$TimeoutSeconds = 30)
    $info = [Diagnostics.ProcessStartInfo]::new()
    $info.FileName = (Get-Command lms -ErrorAction Stop).Source
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    foreach ($arg in $Arguments) { $info.ArgumentList.Add($arg) }
    $child = [Diagnostics.Process]::new(); $child.StartInfo = $info
    try {
        if (-not $child.Start()) { throw 'Guard CLI could not start' }
        $stdout = $child.StandardOutput.ReadToEndAsync()
        $stderr = $child.StandardError.ReadToEndAsync()
        if (-not $child.WaitForExit($TimeoutSeconds * 1000)) {
            # Only our CLI child, never the server, model worker or other processes.
            $child.Kill()
            if (-not $child.WaitForExit(1000)) { throw 'Guard CLI did not exit after timeout; manual reconciliation required' }
            throw 'Guard CLI timeout; backend completion unknown; manual reconciliation required'
        }
        if (-not $stdout.Wait(1000) -or -not $stderr.Wait(1000)) { throw 'Guard CLI output timeout; manual reconciliation required' }
        if ($child.ExitCode -ne 0) { throw "Guard CLI failed with exit $($child.ExitCode)" }
        return $stdout.GetAwaiter().GetResult()
    } finally { $child.Dispose() }
}

function Get-GuardModels {
    $raw = Invoke-GuardLms -Arguments @('ps', '--json')
    $models = ConvertFrom-Json -InputObject $raw -ErrorAction Stop
    if (-not $raw.TrimStart().StartsWith('[')) { throw 'Expected LM Studio model array' }
    return @($models)
}

function Test-GuardIdentity {
    param($Model, $Config)
    return ($Model.identifier -ceq $Config.model_identifier -and
        $Model.modelKey -ceq $Config.model_key -and
        $Model.quantization.name -ceq $Config.expected_quantization -and
        $Model.contextLength -eq $Config.context_length -and $Model.parallel -eq 1)
}

function Test-GuardTarget {
    param($Model, $Config)
    return ((Test-GuardIdentity $Model $Config) -and $Model.status -ceq 'idle' -and
        $null -ne $Model.queued -and $Model.queued -eq 0)
}

function Test-GuardApi {
    try {
        $response = Invoke-RestMethod -Uri 'http://127.0.0.1:1234/v1/models' -TimeoutSec 5 -NoProxy -ErrorAction Stop
        return ($null -ne $response.data)
    } catch { return $false }
}

function Invoke-GuardCanary {
    param($Config)
    $body = @{
        model = $Config.model_identifier
        messages = @(@{ role = 'user'; content = '/no_think Output exactly READY with no punctuation or other text.' })
        max_tokens = 32; temperature = 0; stream = $false
    } | ConvertTo-Json -Depth 5 -Compress
    # Fixed loopback endpoint; no gateway, proxy fallback, or model substitution.
    $r = Invoke-RestMethod -Uri 'http://127.0.0.1:1234/v1/chat/completions' -Method Post `
        -ContentType 'application/json' -Body $body -TimeoutSec 20 -NoProxy -ErrorAction Stop
    if ($r.model -cne $Config.model_identifier -or @($r.choices).Count -ne 1 -or
        $r.choices[0].finish_reason -cne 'stop' -or
        $r.choices[0].message.content.Trim() -cne 'READY') { throw 'Guard inference verification failed' }
}

function Invoke-GuardRecovery {
    param($Config, $State, [scriptblock]$CompetingWorkload = { $false },
        [scriptblock]$Journal = { throw 'A durable recovery journal is required before loading' })
    if ($State.Halted) { return 'HALTED' }
    try {
        if (& $CompetingWorkload) { return 'BUSY' }
        $models = @(Get-GuardModels)
        $target = @($models | Where-Object identifier -CEQ $Config.model_identifier)
        if ($target.Count) {
            # Existing models are NEVER adopted for eviction or rollback.
            if ($target.Count -ne 1 -or -not (Test-GuardIdentity $target[0] $Config)) { throw 'Existing target identity/context mismatch' }
            if (@($models | Where-Object { $_.status -cne 'idle' -or $null -eq $_.queued -or $_.queued -ne 0 }).Count) { return 'BUSY' }
            Invoke-GuardCanary $Config
            $after = @(Get-GuardModels | Where-Object identifier -CEQ $Config.model_identifier)
            if ($after.Count -ne 1 -or -not (Test-GuardTarget $after[0] $Config)) { throw 'Target changed during verification' }
            $State.Ready = $true
            return 'READY_EXISTING'
        }
        # Do not load alongside ANY existing model (including embeddings) or workload.
        if ($models.Count -or (& $CompetingWorkload)) { return 'BUSY' }
        if (-not $Config.expected_quantization) { throw 'Expected quantization is required before recovery load' }
        $State.Ready = $false
        & $Journal 'STARTED' $Config
        $State.LoadAttempted = $true
        Invoke-GuardLms -Arguments @('load', $Config.model_key, '--identifier', $Config.model_identifier,
            '--gpu', 'max', '--context-length', [string]$Config.context_length, '--parallel', '1', '-y') -TimeoutSeconds 120 | Out-Null
        $loaded = @(Get-GuardModels)
        if ($loaded.Count -ne 1 -or -not (Test-GuardTarget $loaded[0] $Config)) { throw 'Loaded model identity/context/readiness mismatch' }
        if (& $CompetingWorkload) { throw 'Workload appeared during recovery' }
        Invoke-GuardCanary $Config
        $loaded = @(Get-GuardModels)
        if ($loaded.Count -ne 1 -or -not (Test-GuardTarget $loaded[0] $Config)) { throw 'Model changed after inference verification' }
        & $Journal 'VERIFIED' $Config
        $State.Ready = $true
        return 'READY_LOADED'
    } catch {
        $State.Ready = $false; $State.Halted = $true; $State.Error = $_.Exception.Message
        # A failed/late load may still finish. Never retry or delete unknown residency.
        return 'HALTED'
    }
}

function Suspend-GuardModel {
    param($Config, $State)
    $State.Ready = $false
    # lms ps supplies no immutable per-load ownership token or atomic lease.
    # Identifier/key/context alone cannot prove ownership after a concurrent reload.
    # Until the runtime provides that proof, eviction and automatic rollback MUST
    # fail closed. No unload --all, named unload, server stop or process termination.
    $State.Halted = $true
    $State.Error = 'Eviction deferred: exclusive model ownership cannot be proven. Reconcile manually.'
    return 'OWNERSHIP_REQUIRED'
}
