#requires -Version 7.2
# Extract only pure scanner functions; NEVER invoke the operator deployment body.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$source = Join-Path $PSScriptRoot '..\..\scripts\Invoke-Phase3AContainment.ps1'
$tokens = $null
$parseErrors = $null
$ast = [System.Management.Automation.Language.Parser]::ParseFile(
    [IO.Path]::GetFullPath($source), [ref]$tokens, [ref]$parseErrors)
if ($parseErrors.Count) { throw 'Operator script syntax failed.' }
foreach ($name in @('Get-ExecActions','Test-ImageTaskReference')) {
    $functions = @($ast.FindAll({ param($node)
        $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name
    }, $true))
    if ($functions.Count -ne 1) { throw "Missing/duplicate scanner function: $name" }
    . ([scriptblock]::Create($functions[0].Extent.Text))
}
$com = [pscustomobject]@{ ClassId='{OFFLINE-FIXTURE}'; Data='fixture' }
$exec = [pscustomobject]@{ Execute='pwsh.exe'; Arguments='-NoProfile -File C:\Scripts\run-vibe-server.ps1' }
$unrelated = [pscustomobject]@{ Execute='fixture.exe'; Arguments='--offline-fixture' }
$nullArgs = [pscustomobject]@{ Execute='fixture.exe'; Arguments=$null }
$cases = @(
    @{ Name='COM-only action'; Actions=@($com); Match=$false; ExecCount=0 },
    @{ Name='Empty action list'; Actions=@(); Match=$false; ExecCount=0 },
    @{ Name='Unrelated executable'; Actions=@($unrelated); Match=$false; ExecCount=1 },
    @{ Name='Image executable'; Actions=@($exec); Match=$true; ExecCount=1 },
    @{ Name='Mixed COM/image actions'; Actions=@($com,$exec); Match=$true; ExecCount=1 },
    @{ Name='Mixed COM/unrelated actions'; Actions=@($com,$unrelated); Match=$false; ExecCount=1 },
    @{ Name='Null argument value'; Actions=@($nullArgs); Match=$false; ExecCount=1 }
)
foreach ($case in $cases) {
    $task = [pscustomobject]@{ Actions=$case.Actions }
    if ((Test-ImageTaskReference $task) -ne $case.Match -or
        @(Get-ExecActions $task).Count -ne $case.ExecCount) { throw "Scanner regression: $($case.Name)" }
    Write-Output "PASS: $($case.Name)"
}
Write-Output '7 offline scanner cases passed; deployment/task/network commands NOT EXECUTED.'
