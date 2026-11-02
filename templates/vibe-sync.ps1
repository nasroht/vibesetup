#!/usr/bin/env pwsh
<#
.SYNOPSIS
    Sovereign AI Mesh Synchronization Utility (Windows compatibility shim)
.DESCRIPTION
    Delegates to the canonical vibesetup.tools.sync module.
#>
[CmdletBinding()]
param([switch]$LocalOnly)

$argsList = @()
if ($LocalOnly) { $argsList += "--local-only" }
python -m vibesetup.tools.sync @argsList
