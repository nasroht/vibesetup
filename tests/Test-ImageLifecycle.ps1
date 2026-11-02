# Offline policy/extracted-function fixture. Never runs either image script.
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
$checks=@()
function Assert-Image($Value,$Message){if(-not $Value){throw $Message}}
# Any accidentally invoked external operation fails this extracted admission test.
function lms {throw 'Unexpected LM Studio operation'}
function nvidia-smi {throw 'Unexpected GPU query'}
function Stop-Process {throw 'Unexpected process termination'}
foreach($name in @('vibe-img.ps1','vibe-image.ps1')){
    $path=Join-Path $repo "templates/apps/$name"
    $tokens=$null;$errors=$null
    $tree=[System.Management.Automation.Language.Parser]::ParseFile($path,[ref]$tokens,[ref]$errors)
    Assert-Image ($errors.Count -eq 0) "$name parse failed"
    $text=$tree.Extent.Text
    Assert-Image ($text -notmatch '(?i)unload\s+--all|lms\s+server\s+stop|Restoring coding model|will perform lazy recovery|Coding queued') "$name retains unsafe lifecycle or false recovery promises"
    $gate=$tree.Find({param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Assert-VibeImageAdmission'},$true)
    Assert-Image ($null -ne $gate) "$name has no ownership admission gate"
    Invoke-Expression $gate.Extent.Text
    try {Assert-VibeImageAdmission;throw 'Live admission unexpectedly accepted'}
    catch {Assert-Image ($_.Exception.Message -like 'Image generation blocked:*') "$name failed to reject unowned GPU admission"}
    Assert-VibeImageAdmission -DryRun
    $statements=@($tree.EndBlock.Statements)
    $call=@($statements|Where-Object {$_.Extent.Text -eq 'Assert-VibeImageAdmission'})
    Assert-Image ($call.Count -eq 1) "$name must gate live execution once"
    $dry=@($statements|Where-Object {$_ -is [System.Management.Automation.Language.IfStatementAst] -and $_.Clauses[0].Item1.Extent.Text -eq '$DryRun'})[0]
    Assert-Image ($null -ne $dry -and $dry.Extent.EndOffset -lt $call[0].Extent.StartOffset) "$name dry branch must precede live admission"
    Assert-Image ($null -ne $dry.Find({param($node) $node -is [System.Management.Automation.Language.ReturnStatementAst]},$true)) "$name dry run must stop before pipeline/archive"
    foreach($command in $dry.FindAll({param($node) $node -is [System.Management.Automation.Language.CommandAst]},$true)){
        Assert-Image ($command.GetCommandName() -eq 'Write-Host') "$name dry run invokes an external operation"
    }
    $external=$tree.FindAll({param($node) $node -is [System.Management.Automation.Language.CommandAst] -and ($node.InvocationOperator -eq 'Ampersand' -or $node.GetCommandName() -eq 'Send-MeshNotification')},$true)
    foreach($command in $external){
        # Definitions do not execute until called; require every top-level external
        # pipeline/notification to be after the gate, including nested main blocks.
        $parent=$command.Parent;$insideFunction=$false
        while($parent){if($parent -is [System.Management.Automation.Language.FunctionDefinitionAst]){$insideFunction=$true;break};$parent=$parent.Parent}
        if(-not $insideFunction){Assert-Image ($command.Extent.StartOffset -gt $call[0].Extent.EndOffset) "$name performs external action before admission"}
    }
    $checks += [pscustomobject]@{file=$name;parse='PASS';no_eviction_or_shared_server_stop='PASS';live_unowned_admission='BLOCKED_AS_EXPECTED';dry_run='PLAN_ONLY';pipeline_execution='NOT_RUN'}
}
[pscustomobject]@{status='PASS';scripts=$checks.Count;checks=$checks;effects='AST parsing and extracted admission function only; all lifecycle operations mocked/trapped'}|ConvertTo-Json -Depth 5
