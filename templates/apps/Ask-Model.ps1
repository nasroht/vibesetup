<#
.SYNOPSIS
    Query local VibeSetup mesh models (gpt-oss-20b and Tavily + Gemma 4 26B-A4B research).

.DESCRIPTION
    Wraps the unified mesh gateway to dispatch prompts, code, and files to:
      - local    / vibe-local     (Local RTX 5080 gpt-oss-20b on miniwin)
      - fast     / vibe-fast      (Local RTX 5080 gpt-oss-20b on miniwin)
      - research / vibe-research  (Tavily web search + local Gemma 4 26B-A4B synthesis)

.EXAMPLE
    .\scripts\Ask-Model.ps1 -Model fast "What is 7 * 8?"
    .\scripts\Ask-Model.ps1 -Model local -InputFile .\scripts\vibe-server.py "Review for edge cases"
    Get-Content .\spec.md | .\scripts\Ask-Model.ps1 -Model research "Latest Go release notes" -OutputFile .\docs\notes.md
#>

[CmdletBinding()]
param(
    [Parameter(Position = 0, Mandatory = $false, ValueFromRemainingArguments = $true)]
    [string[]]$Prompt,

    [Parameter(Mandatory = $false)]
    [ValidateSet("local", "vibe-local", "fast", "vibe-fast", "14b", "miniwin", "gpt-4o", "gpt-4o-mini", "research", "vibe-research", "gemma4")]
    [string]$Model = "fast",

    [Parameter(Mandatory = $false)]
    [string]$SystemPrompt,

    [Parameter(Mandatory = $false)]
    [string]$InputFile,

    [Parameter(Mandatory = $false)]
    [string]$OutputFile,

    [Parameter(Mandatory = $false)]
    [double]$Temperature = 0.2,

    [Parameter(Mandatory = $false)]
    [int]$MaxTokens = 4096,

    [Parameter(Mandatory = $false)]
    [switch]$ShowReasoning,

    [Parameter(ValueFromPipeline = $true)]
    [string]$PipelineInput
)

begin {
    $pipelineAccumulator = [System.Collections.Generic.List[string]]::new()
    $pythonScript = Join-Path $PSScriptRoot "ask_model.py"
    if (-not (Test-Path $pythonScript)) {
        # Fallback to repo root scripts
        $repoRoot = Split-Path $PSScriptRoot -Parent
        $pythonScript = Join-Path $repoRoot "scripts\ask_model.py"
    }
}

process {
    if ($null -ne $PipelineInput -and $PipelineInput.Length -gt 0) {
        $pipelineAccumulator.Add($PipelineInput)
    }
}

end {
    $promptText = if ($Prompt) { $Prompt -join " " } else { "" }
    
    # If pipeline input was provided, join it and prepend/append
    if ($pipelineAccumulator.Count -gt 0) {
        $pipedData = $pipelineAccumulator -join "`n"
        if ($promptText.Length -gt 0) {
            $promptText = "$promptText`n`n[Piped Content]:`n$pipedData"
        } else {
            $promptText = $pipedData
        }
    }

    if ([string]::IsNullOrWhiteSpace($promptText) -and [string]::IsNullOrWhiteSpace($InputFile)) {
        Write-Error "No prompt or input file provided. Usage: Ask-Model.ps1 [-Model local|fast|research] 'Prompt...'"
        return
    }

    $color = switch -Wildcard ($Model) {
        "*fast*" { "Green" }
        "*local*" { "Green" }
        "*14b*" { "Green" }
        "*research*" { "Cyan" }
        "*gemma*" { "Cyan" }
        default { "White" }
    }

    Write-Host "--> Querying model [$Model]..." -ForegroundColor $color

    $cmdArgs = @(
        $pythonScript,
        "-m", $Model,
        "-t", $Temperature.ToString([System.Globalization.CultureInfo]::InvariantCulture),
        "--max-tokens", $MaxTokens
    )

    if ($SystemPrompt) {
        $cmdArgs += @("-s", $SystemPrompt)
    }
    if ($InputFile) {
        $cmdArgs += @("-i", (Resolve-Path $InputFile).Path)
    }
    if ($OutputFile) {
        $cmdArgs += @("-o", $OutputFile)
    }
    if ($ShowReasoning) {
        $cmdArgs += "--show-reasoning"
    }

    if ($promptText) {
        $cmdArgs += $promptText
    }

    & python $cmdArgs
}
