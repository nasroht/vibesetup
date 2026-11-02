#!/usr/bin/env pwsh
[CmdletBinding()]
param([switch]$LocalOnly)

$argsList = @()
if ($LocalOnly) { $argsList += "--local-only" }
python -m vibesetup.tools.sync @argsList
