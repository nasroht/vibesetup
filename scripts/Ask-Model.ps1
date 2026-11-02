<#
.SYNOPSIS
    Query VibeSetup mesh models (local fast, local deep, cloud argon, cloud flash).

.DESCRIPTION
    Wraps the unified mesh gateway to dispatch prompts, code, and files to:
      - fast    / vibe-fast           (Local RTX 5080 14B on miniwin)
      - deep    / vibe-deep           (Local M2 Pro 30B MoE on mac-llm)
      - research / vibe-research      (Local Deep Research on mac-llm)
      - argon   / cloud-gemini-argon  (Google Gemini 4 Argon - Heavy reasoning)
      - flash   / cloud-gemini-flash  (Google Gemini 3.8 Flash - Fast cloud)

.EXAMPLE
    .\scripts\Ask-Model.ps1 -Model fast "What is 7 * 8?"
    .\scripts\Ask-Model.ps1 -Model deep -InputFile .\scripts\vibe-server.py "Review for edge cases"
    Get-Content .\spec.md | .\scripts\Ask-Model.ps1 -Model argon "Draft the initial ADR" -OutputFile .\docs\adr\draft.md
#>

[CmdletBinding()]
param(
    [Parameter(Position = 0, Mandatory = $false, ValueFromRemainingArguments = $true)]
    [string[]]$Prompt,

    [Parameter(Mandatory = $false)]
    [ValidateSet("fast", "vibe-fast", "14b", "miniwin", "gpt-4o", "gpt-4o-mini", "deep", "vibe-deep", "30b", "mac", "argon", "gemini-argon", "cloud-gemini-argon", "flash", "gemini-flash", "cloud", "gemini", "cloud-gemini-flash", "research", "vibe-research")]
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
        Write-Error "No prompt or input file provided. Usage: Ask-Model.ps1 [-Model fast|deep|argon|flash] 'Prompt...'"
        return
    }

    $color = switch -Wildcard ($Model) {
        "*fast*" { "Green" }
        "*14b*" { "Green" }
        "*deep*" { "Cyan" }
        "*30b*" { "Cyan" }
        "*argon*" { "Magenta" }
        "*flash*" { "Yellow" }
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
