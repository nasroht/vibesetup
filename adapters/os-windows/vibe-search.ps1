#!/usr/bin/env pwsh
[CmdletBinding()]
param(
    [Parameter(Position = 0, Mandatory = $false, ValueFromRemainingArguments = $true)]
    [string[]]$QueryArgs
)

$query = ($QueryArgs -join " ").Trim()
if (-not $query) {
    python -m vibesetup.tools.search --help
    exit 1
}
python -m vibesetup.tools.search $query
