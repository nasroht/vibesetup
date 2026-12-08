# Dependency-free offline tests. No LM Studio processes or HTTP requests are run.
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../templates/guards/guard-lifecycle.ps1"
$cfg = [pscustomobject]@{ model_key='qwen/qwen3-14b'; model_identifier='qwen3-14b'; context_length=24576; expected_quantization='Q4_K_M' }
$script:Passed = @()
function Assert-Guard($Condition, $Message) { if (-not $Condition) { throw $Message } }
function New-Model {
    [pscustomobject]@{identifier='qwen3-14b';modelKey='qwen/qwen3-14b';quantization=[pscustomobject]@{name='Q4_K_M'};contextLength=24576;parallel=1;status='idle';queued=0}
}
function Reset-Fixture {
    $script:State=@{Ready=$false;Halted=$false;LoadAttempted=$false;Error=$null}
    $script:Models=@();$script:Commands=@();$script:FailLoad=$false;$script:FailRead=$false
    $script:Timeout=$false;$script:WrongLoad=$false;$script:FailCanary=$false;$script:ReplaceAfterProbe=$false
    $script:Busy=$false;$script:BusyOnLoad=$false;$script:Probes=0
    $script:JournalPhases=@();$script:JournalFailure=$false
    $script:FreeVRAM=14000;$script:ApiAvailable=$true;$script:Once=$false;$script:PartialLoad=$false
    $script:Reply=[pscustomobject]@{model='qwen3-14b';choices=@([pscustomobject]@{finish_reason='stop';message=[pscustomobject]@{content='READY'}})}
}
function Invoke-GuardLms {
    param([string[]]$Arguments,[int]$TimeoutSeconds=30)
    $script:Commands += ,$Arguments
    if ($Arguments[0] -eq 'ps') {
        if ($script:FailRead) { return '{malformed' }
        return ConvertTo-Json -InputObject @($script:Models) -Depth 8 -Compress
    }
    Assert-Guard ($Arguments[0] -eq 'load') 'Unexpected mutation (unload/server operation)'
    if ($script:Timeout) { $script:Models=@(New-Model);throw 'Guard CLI timeout' }
    if ($script:FailLoad) { throw 'Guard CLI failed with exit 1' }
    $script:Models=@(New-Model)
    if ($script:WrongLoad) { $script:Models[0].modelKey='unrelated/model' }
    if ($script:PartialLoad) { $script:Models[0].status='loading' }
    if ($script:BusyOnLoad) {$script:Busy=$true}
    return ''
}
function Invoke-RestMethod {
    param($Uri,$Method,$ContentType,$Body,$TimeoutSec,[switch]$NoProxy,$ErrorAction)
    Assert-Guard ($Uri -ceq 'http://127.0.0.1:1234/v1/chat/completions') 'Non-loopback canary'
    $request=$Body | ConvertFrom-Json
    Assert-Guard ($request.model -ceq 'qwen3-14b' -and $request.max_tokens -eq 32 -and -not $request.stream -and $TimeoutSec -le 20 -and $NoProxy) 'Canary not bounded/pinned'
    $script:Probes++
    if ($script:FailCanary) { throw 'mock inference timeout' }
    if ($script:ReplaceAfterProbe) { $script:Models[0].contextLength=32768 }
    return $script:Reply
}
function Run-Case($Name,[scriptblock]$Body) {
    Reset-Fixture; & $Body
    Assert-Guard (@($script:Commands | Where-Object {$_[0] -in @('unload','server')}).Count -eq 0) 'Destructive command issued'
    $script:Passed += $Name
}
function Mock-Journal {
    param($Phase,$Config)
    if ($script:JournalFailure) { throw 'Mock journal write failed' }
    $script:JournalPhases += $Phase
}
function Recover { Invoke-GuardRecovery $cfg $script:State { $script:Busy } ${function:Mock-Journal} }
Run-Case 'load verified with exact context and bounded inference' {
    Assert-Guard ((Recover) -eq 'READY_LOADED' -and $script:State.Ready -and $script:Probes -eq 1) 'No verified success'
    $load=@($script:Commands | Where-Object {$_[0] -eq 'load'})[0]
    Assert-Guard (($load -join ' ') -match '--context-length 24576 --parallel 1') 'Wrong load limits'
}
Run-Case 'preexisting model not adopted' {
    $script:Models=@(New-Model)
    Assert-Guard ((Recover) -eq 'READY_EXISTING' -and -not $script:State.LoadAttempted) 'Existing model reloaded'
    Assert-Guard ((Suspend-GuardModel $cfg $script:State) -eq 'OWNERSHIP_REQUIRED') 'Existing model evicted'
}
Run-Case 'failed CLI load halts' {$script:FailLoad=$true;Assert-Guard ((Recover) -eq 'HALTED' -and -not $script:State.Ready) 'False success'}
Run-Case 'wrong loaded model halts' {$script:WrongLoad=$true;Assert-Guard ((Recover) -eq 'HALTED' -and $script:Probes -eq 0) 'Wrong model probed'}
Run-Case 'wrong existing model key refuses mutation' {$script:Models=@(New-Model);$script:Models[0].modelKey='other';Assert-Guard ((Recover) -eq 'HALTED' -and -not $script:State.LoadAttempted) 'Wrong key accepted'}
Run-Case 'wrong context halts' {$script:Models=@(New-Model);$script:Models[0].contextLength=32768;Assert-Guard ((Recover) -eq 'HALTED') 'Wrong context accepted'}
Run-Case 'wrong parallelism halts' {$script:Models=@(New-Model);$script:Models[0].parallel=2;Assert-Guard ((Recover) -eq 'HALTED') 'Wrong parallelism accepted'}
Run-Case 'wrong quantization halts' {$script:Models=@(New-Model);$script:Models[0].quantization.name='Q8_0';Assert-Guard ((Recover) -eq 'HALTED') 'Wrong quantization accepted'}
Run-Case 'existing loading target defers' {$script:Models=@(New-Model);$script:Models[0].status='loading';Assert-Guard ((Recover) -eq 'BUSY' -and $script:Probes -eq 0) 'Loading target probed'}
Run-Case 'partial new load halts' {$script:PartialLoad=$true;Assert-Guard ((Recover) -eq 'HALTED') 'Partial recovery accepted'}
Run-Case 'CLI timeout unknown completion no rollback deletion or retry' {
    $script:Timeout=$true;Assert-Guard ((Recover) -eq 'HALTED') 'Timeout accepted'
    $n=$script:Commands.Count;Assert-Guard ((Recover) -eq 'HALTED' -and $script:Commands.Count -eq $n) 'Unknown operation retried'
    Assert-Guard ($script:Models.Count -eq 1) 'Late model destroyed'
}
Run-Case 'canary timeout preserves partial residency' {$script:FailCanary=$true;Assert-Guard ((Recover) -eq 'HALTED' -and $script:Models.Count -eq 1) 'Partial model lost'}
Run-Case 'response model attribution mismatch halts' {$script:Reply.model='other';Assert-Guard ((Recover) -eq 'HALTED') 'Wrong response accepted'}
Run-Case 'unfinished inference halts' {$script:Reply.choices[0].finish_reason='length';Assert-Guard ((Recover) -eq 'HALTED') 'Truncated canary accepted'}
Run-Case 'incorrect inference result halts' {$script:Reply.choices[0].message.content='NOT READY';Assert-Guard ((Recover) -eq 'HALTED') 'Incorrect canary accepted'}
Run-Case 'competing process prevents load' {$script:Busy=$true;Assert-Guard ((Recover) -eq 'BUSY' -and $script:Commands.Count -eq 0) 'Competing workload ignored'}
Run-Case 'unrelated resident prevents load' {$m=New-Model;$m.identifier='unrelated';$script:Models=@($m);Assert-Guard ((Recover) -eq 'BUSY' -and -not $script:State.LoadAttempted) 'Unrelated model disturbed'}
Run-Case 'queued unrelated inference prevents probe' {$m=New-Model;$m.identifier='embedding';$m.queued=1;$script:Models=@((New-Model),$m);Assert-Guard ((Recover) -eq 'BUSY' -and $script:Probes -eq 0) 'Queue ignored'}
Run-Case 'workload arriving during load halts without eviction' {$script:BusyOnLoad=$true;Assert-Guard ((Recover) -eq 'HALTED' -and $script:Probes -eq 0) 'Racing workload ignored'}
Run-Case 'post-canary residency mismatch halts' {$script:ReplaceAfterProbe=$true;Assert-Guard ((Recover) -eq 'HALTED') 'Changed model accepted'}
Run-Case 'malformed status cannot trigger load' {$script:FailRead=$true;Assert-Guard ((Recover) -eq 'HALTED' -and -not $script:State.LoadAttempted) 'Malformed state accepted'}
Run-Case 'eviction and rollback fail closed without ownership' {
    Assert-Guard ((Recover) -eq 'READY_LOADED') 'Precondition failed'
    $n=$script:Commands.Count;Assert-Guard ((Suspend-GuardModel $cfg $script:State) -eq 'OWNERSHIP_REQUIRED' -and $script:Commands.Count -eq $n -and $script:Models.Count -eq 1) 'Unproven owner deleted model'
}
Run-Case 'journal must precede load and complete after verification' {
    Assert-Guard ((Recover) -eq 'READY_LOADED' -and ($script:JournalPhases -join ',') -eq 'STARTED,VERIFIED') 'Missing durable transitions'
}
Run-Case 'journal write failure prevents model load' {
    $script:JournalFailure=$true
    Assert-Guard ((Recover) -eq 'HALTED' -and -not $script:State.LoadAttempted) 'Unjournaled mutation attempted'
}
Run-Case 'failed verification leaves started journal unresolved' {
    $script:FailCanary=$true
    Assert-Guard ((Recover) -eq 'HALTED' -and ($script:JournalPhases -join ',') -eq 'STARTED') 'Failed load journal cleared'
}
function Log-Msg($Message) { }
function Test-GuardApi { return $script:ApiAvailable }
function Get-FreeVRAM { return $script:FreeVRAM }
function Test-GameOrExclusiveWorkload { return $script:Workload }
function Start-Sleep { param($Seconds); throw 'fixture-loop-boundary' }
$tokens=$null;$errors=$null
$tree=[System.Management.Automation.Language.Parser]::ParseFile("$PSScriptRoot/../templates/guards/gpu-guard.ps1",[ref]$tokens,[ref]$errors)
Assert-Guard ($errors.Count -eq 0) 'Guard parse failed'
$script:Loop=$tree.Find({param($n) $n -is [System.Management.Automation.Language.WhileStatementAst]},$true).Extent.Text
$journalFunction=$tree.Find({param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Save-GuardRecoveryJournal'},$true)
Invoke-Expression $journalFunction.Extent.Text
$RecoveryJournal=Join-Path "$PSScriptRoot/../archive/overnight/architecture-confidence/evidence" ('guard-journal-fixture-'+[guid]::NewGuid()+'.json')
Run-Case 'durable journal restart gate and verified completion' {
    $RecoveryJournal=Join-Path "$PSScriptRoot/../archive/overnight/architecture-confidence/evidence" ('guard-journal-fixture-'+[guid]::NewGuid()+'.json')
    try {
        Save-GuardRecoveryJournal 'STARTED' $cfg
        $record=Get-Content -LiteralPath $RecoveryJournal -Raw | ConvertFrom-Json
        Assert-Guard ($record.status -eq 'IN_PROGRESS' -and $record.identifier -ceq $cfg.model_identifier) 'Journal not durable or not pinned'
        $gate=$tree.Find({param($n) $n -is [System.Management.Automation.Language.IfStatementAst] -and $n.Extent.Text -like '*throw "Incomplete recovery journal*'},$true)
        try {Invoke-Expression $gate.Extent.Text;throw 'Restart gate bypassed'}
        catch {Assert-Guard ($_.Exception.Message -like 'Incomplete recovery journal*') 'Incomplete operation accepted'}
        Save-GuardRecoveryJournal 'VERIFIED' $cfg
        Assert-Guard (-not (Test-Path -LiteralPath $RecoveryJournal)) 'Verified journal not closed'
    } finally {
        foreach($path in @($RecoveryJournal,"$RecoveryJournal.tmp")) {
            if(Test-Path -LiteralPath $path) {Remove-Item -LiteralPath $path}
        }
    }
}
$cfg | Add-Member -NotePropertyName poll_interval_seconds -NotePropertyValue 5
$cfg | Add-Member -NotePropertyName resume_after_seconds -NotePropertyValue 60
$cfg | Add-Member -NotePropertyName required_free_vram_mb -NotePropertyValue 13000
Run-Case 'watcher defers recovery during game' {
    $GuardState=$script:State;$script:Workload='game';$LastBusyTime=$null
    try { Invoke-Expression $script:Loop;throw 'Loop did not wait' }
    catch { Assert-Guard ($_.Exception.Message -eq 'fixture-loop-boundary') 'Unexpected watcher failure' }
    Assert-Guard ($script:Commands.Count -eq 0 -and -not $GuardState.Halted) 'Game triggered mutation or permanent halt'
}
Run-Case 'watcher workload and pressure wait without mutation' {
    foreach($scenario in @('game','pressure-before-canary')) {
        $GuardState=@{Ready=($scenario -eq 'game');Halted=$false};$LastBusyTime=$null
        $script:Workload=if($scenario -eq 'game'){'game'}else{$null}
        $script:FreeVRAM=if($scenario -eq 'game'){14000}else{50}
        try {Invoke-Expression $script:Loop;throw 'Loop did not wait'}
        catch {Assert-Guard ($_.Exception.Message -eq 'fixture-loop-boundary') 'Unexpected watcher failure'}
        Assert-Guard (-not $GuardState.Halted -and $script:Commands.Count -eq 0) 'Watcher evicted model or ran inference under pressure'
    }
}
Run-Case 'watcher ordinary active inference remains observing' {
    $GuardState=$script:State;$GuardState.Ready=$true;$script:Workload=$null;$LastBusyTime=$null;$script:FreeVRAM=5000
    $script:Models=@(New-Model);$script:Models[0].status='busy'
    try {Invoke-Expression $script:Loop;throw 'Loop exited during inference'}
    catch {Assert-Guard ($_.Exception.Message -eq 'fixture-loop-boundary') 'Active request stopped observer'}
    Assert-Guard ($GuardState.Ready -and $script:Probes -eq 0) 'Active request probed or lost'
}
Run-Case 'watcher missing API waits without load' {
    $GuardState=$script:State;$script:Workload=$null;$LastBusyTime=$null;$script:ApiAvailable=$false
    try {Invoke-Expression $script:Loop;throw 'Loop exited'}
    catch {Assert-Guard ($_.Exception.Message -eq 'fixture-loop-boundary') 'Missing API stopped observer'}
    Assert-Guard ($script:Commands.Count -eq 0) 'Missing API triggered lifecycle mutation'
}
Run-Case 'watcher disappeared target rechecks rather than exiting' {
    $GuardState=$script:State;$GuardState.Ready=$true;$script:Workload=$null;$LastBusyTime=$null;$script:FreeVRAM=5000
    try {Invoke-Expression $script:Loop;throw 'Loop exited'}
    catch {Assert-Guard ($_.Exception.Message -eq 'fixture-loop-boundary') 'Missing target stopped observer'}
    Assert-Guard (-not $GuardState.Ready -and -not $GuardState.Halted) 'Missing target not reconciled'
}
Run-Case 'watcher cooldown blocks load' {
    $GuardState=$script:State;$script:Workload=$null;$LastBusyTime=Get-Date
    try { Invoke-Expression $script:Loop;throw 'Loop did not wait' }
    catch { Assert-Guard ($_.Exception.Message -eq 'fixture-loop-boundary') 'Unexpected cooldown failure' }
    Assert-Guard ($script:Commands.Count -eq 0) 'Cooldown triggered load'
}
Run-Case 'once acceptance cannot load an absent model' {
    $GuardState=$script:State;$script:Once=$true;$script:Workload=$null;$LastBusyTime=$null
    try {Invoke-Expression $script:Loop;throw 'Absent model accepted'}
    catch {Assert-Guard ($_.Exception.Message -like 'Once acceptance requires*') 'Once mutated missing model'}
    Assert-Guard (-not $script:State.LoadAttempted) 'Acceptance loaded a model'
}
$busyFn = $tree.Find({param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Invoke-GuardBusyPreemption'}, $true)
Assert-Guard ($null -ne $busyFn) 'Missing Invoke-GuardBusyPreemption in gpu-guard.ps1'
Invoke-Expression $busyFn.Extent.Text
$script:AllowBusyUnload = $false
function Invoke-GuardLms {
    param([string[]]$Arguments, [int]$TimeoutSeconds = 30)
    $script:Commands += ,$Arguments
    if ($Arguments[0] -eq 'ps') {
        if ($script:FailRead) { return '{malformed' }
        return ConvertTo-Json -InputObject @($script:Models) -Depth 8 -Compress
    }
    if ($script:AllowBusyUnload -and $Arguments[0] -eq 'unload') {
        $target = $Arguments[1]
        Assert-Guard ($target -ne '--all') 'unload --all is forbidden'
        $script:Models = @($script:Models | Where-Object { $_.identifier -cne $target })
        return ''
    }
    Assert-Guard ($Arguments[0] -eq 'load') 'Unexpected mutation (unload/server operation)'
    if ($script:Timeout) { $script:Models=@(New-Model);throw 'Guard CLI timeout' }
    if ($script:FailLoad) { throw 'Guard CLI failed with exit 1' }
    $script:Models=@(New-Model)
    if ($script:WrongLoad) { $script:Models[0].modelKey='unrelated/model' }
    if ($script:PartialLoad) { $script:Models[0].status='loading' }
    if ($script:BusyOnLoad) {$script:Busy=$true}
    return ''
}
$busyCfg = [pscustomobject]@{
    model_identifier='qwen3-14b'; evict_on_busy=$true
    evict_models=@('qwen3-14b','qwen/qwen3-14b','google/gemma-4-26b-a4b','gemma-4-26b-a4b')
}
Reset-Fixture
$script:AllowBusyUnload = $true
$gemma = [pscustomobject]@{identifier='google/gemma-4-26b-a4b';modelKey='google/gemma-4-26b-a4b';quantization=[pscustomobject]@{name='Q4_K_M'};contextLength=16384;parallel=1;status='idle';queued=0}
$embed = [pscustomobject]@{identifier='text-embedding-nomic-embed-text-v1.5';modelKey='nomic-embed-text-v1.5';quantization=[pscustomobject]@{name='F16'};contextLength=8192;parallel=1;status='idle';queued=0}
$script:Models = @((New-Model), $gemma, $embed)
$evicted = @(Invoke-GuardBusyPreemption $busyCfg 'Active Process: Wow')
Assert-Guard (($evicted -join ',') -eq 'qwen3-14b,google/gemma-4-26b-a4b') "Expected only owned LLMs evicted, got: $($evicted -join ',')"
Assert-Guard ($script:Models.Count -eq 1 -and $script:Models[0].identifier -eq 'text-embedding-nomic-embed-text-v1.5') 'Embeddings were not preserved'
$script:Passed += 'busy preemption evicts owned LLMs only and preserves embeddings'
$disabledCfg = [pscustomobject]@{ model_identifier='qwen3-14b'; evict_on_busy=$false; evict_models=@('qwen3-14b') }
Reset-Fixture
$script:Models = @((New-Model))
$evictedOff = @(Invoke-GuardBusyPreemption $disabledCfg 'Active Process: Wow')
Assert-Guard ($evictedOff.Count -eq 0 -and $script:Commands.Count -eq 0) 'Disabled evict_on_busy mutated models'
$script:Passed += 'busy preemption does nothing when evict_on_busy is false'
$pathFn = $tree.Find({param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Test-GuardTargetPathProcess'}, $true)
Assert-Guard ($null -ne $pathFn) 'Missing Test-GuardTargetPathProcess in gpu-guard.ps1'
Invoke-Expression $pathFn.Extent.Text
$targetPaths = @('D:\World of Warcraft\', 'steamapps\common', 'Epic Games', 'Roblox')
Assert-Guard (-not (Test-GuardTargetPathProcess 'EOSOverlayRenderer-Win64-Shipping' 'C:\Program Files (x86)\Epic Games\Epic Online Services\managedArtifacts\98bc\EOSOverlayRenderer-Win64-Shipping.exe' $targetPaths)) 'EOS overlay triggered false-positive busy detection'
Assert-Guard (-not (Test-GuardTargetPathProcess 'EpicOnlineServicesUserHelper' 'C:\Program Files (x86)\Epic Games\Epic Online Services\EpicOnlineServicesUserHelper.exe' $targetPaths)) 'EpicOnlineServicesUserHelper triggered false-positive busy detection'
Assert-Guard (-not (Test-GuardTargetPathProcess 'EpicWebHelper' 'C:\Program Files\Epic Games\Launcher\Engine\Binaries\Win64\EpicWebHelper.exe' $targetPaths)) 'EpicWebHelper triggered false-positive busy detection'
Assert-Guard (-not (Test-GuardTargetPathProcess 'EpicGamesLauncher' 'C:\Program Files\Epic Games\Launcher\Portal\Binaries\Win64\EpicGamesLauncher.exe' $targetPaths)) 'EpicGamesLauncher triggered false-positive busy detection'
Assert-Guard (Test-GuardTargetPathProcess 'FortniteClient-Win64-Shipping' 'C:\Program Files\Epic Games\Fortnite\FortniteGame\Binaries\Win64\FortniteClient-Win64-Shipping.exe' $targetPaths) 'Real Epic game was not detected'
Assert-Guard (Test-GuardTargetPathProcess 'Wow' 'D:\World of Warcraft\_retail_\Wow.exe' $targetPaths) 'Real WoW game was not detected'
$script:Passed += 'target_paths excludes Epic launcher and EOS helpers while keeping real games'
[pscustomobject]@{status='PASS';count=$script:Passed.Count;cases=$script:Passed;runtime_effects='ALL MOCKED'} | ConvertTo-Json -Depth 5
