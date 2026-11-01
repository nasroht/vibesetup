#Requires -Version 7.0
# Executes only the output/receipt helper extracted from the AST. No host queries.
$ErrorActionPreference = 'Stop'
$source = Join-Path (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)) 'scripts/Export-SecurityEvidence.ps1'
$tokens = $null
$parseErrors = $null
$tree = [Management.Automation.Language.Parser]::ParseFile($source, [ref]$tokens, [ref]$parseErrors)
if ($parseErrors.Count) { throw 'Collector syntax errors.' }
$helper = $tree.FindAll({param($node)
    $node -is [Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Save-Section'
}, $true)
if ($helper.Count -ne 1) { throw 'Expected one receipt helper.' }
$destination = Join-Path ([IO.Path]::GetTempPath()) ('security-evidence-fixture-' + [guid]::NewGuid())
$null = New-Item -ItemType Directory -Path $destination
$receipts = [Collections.Generic.List[object]]::new()
try {
    . ([scriptblock]::Create($helper[0].Extent.Text))
    Save-Section 'ok' { [ordered]@{ name='fixture'; run_level='Limited' } }
    Save-Section 'denied' { throw 'SECRET_MUST_NOT_APPEAR' }
    $ok = Get-Content -LiteralPath (Join-Path $destination 'ok.json') -Raw | ConvertFrom-Json
    $failedText = Get-Content -LiteralPath (Join-Path $destination 'denied.json') -Raw
    $failed = $failedText | ConvertFrom-Json
    if ($ok.status -ne 'collected' -or $ok.data.Count -ne 1) { throw 'Success receipt lost data.' }
    if ($failed.status -ne 'failed' -or $failedText.Contains('SECRET_MUST_NOT_APPEAR')) {
        throw 'Failure receipt missing or exception text leaked.'
    }
    if ($receipts.Count -ne 2 -or $receipts[1].status -ne 'failed') { throw 'Manifest receipt mismatch.' }
    $null = $receipts.ToArray() | ConvertTo-Json -Depth 16
    'PASS: parse, success receipt, sanitized failure receipt and manifest list; no live collection.'
} finally {
    # Remove only the known fixture files and empty fixture directory, no recursive deletion.
    foreach ($name in @('ok.json', 'denied.json')) {
        $file = Join-Path $destination $name
        if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file }
    }
    Remove-Item -LiteralPath $destination
}
