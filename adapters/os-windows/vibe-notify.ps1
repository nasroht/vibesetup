#!/usr/bin/env pwsh
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [string]$Title = "Sovereign AI Mesh",

    [Parameter(Position = 1)]
    [string]$Message = "Notification",

    [Parameter(Position = 2)]
    [int]$Sync = 1
)

python -m vibesetup.tools.notify $Title $Message --sync $Sync
