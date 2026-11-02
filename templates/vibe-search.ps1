#!/usr/bin/env pwsh
<#
.SYNOPSIS
    Sovereign AI Mesh - CLI Web Research Tool (Windows compatibility shim)
.DESCRIPTION
    Delegates to canonical vibesetup.tools.search module.
#>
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
