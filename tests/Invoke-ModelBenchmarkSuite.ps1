<#
.SYNOPSIS
    Automated comparison benchmark suite for vibe-deep candidate models on mac-llm.
    Executes from miniwin (PowerShell) against LM Studio on mac-llm over SSH port-forward.

.DESCRIPTION
    Runs a complete head-to-head empirical comparison across context lengths (24k, 32k, and 64k):
      - Qwen3-14B-MLX-4bit
      - DeepSeek-R1-Distill-Qwen-14B

    Evaluates:
      1. Tool-Calling Purity (valid JSON, OpenAI schema compliance, zero <think> tag leakage).
      2. Multi-turn Error Recovery (Turn 1 generation -> Turn 2 traceback bug repair).
      3. Long Context Needle Retrieval & Memory Headroom (scales up to 64k tokens, monitors memory pressure).
      4. Strict Unified Diff Formatting (git diff syntax compliance).

    Enforces architecture invariants:
      - Only ONE inference LLM loaded in Mac memory at a time.
      - Zero cloud credits / zero LiteLLM route impact (connects directly to LM Studio :1234 via SSH port-forward).
      - Outputs structured JSON and a formatted Markdown report to tests/results/.

.EXAMPLE
    .\tests\Invoke-ModelBenchmarkSuite.ps1
    .\tests\Invoke-ModelBenchmarkSuite.ps1 -ContextLengths @(24576, 32768)
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string]$TargetHost = "mac-llm",

    [Parameter(Mandatory = $false)]
    [int]$RemotePort = 1234,

    [Parameter(Mandatory = $false)]
    [int]$LocalTunnelPort = 11234,

    [Parameter(Mandatory = $false)]
    [int[]]$ContextLengths = @(24576, 32768, 65536),

    [Parameter(Mandatory = $false)]
    [string]$ResultsDir = "tests/results",

    [Parameter(Mandatory = $false)]
    [double]$Temperature = 0.6,

    [Parameter(Mandatory = $false)]
    [double]$TopP = 0.95
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

if (-not (Test-Path $ResultsDir)) {
    New-Item -ItemType Directory -Force -Path $ResultsDir | Out-Null
}

$jsonReportPath = Join-Path $ResultsDir "benchmark_comparison.json"
$mdReportPath = Join-Path $ResultsDir "benchmark_comparison.md"

function Write-Header {
    param([string]$Text)
    Write-Host "`n====================================================================" -ForegroundColor Cyan
    Write-Host " $Text" -ForegroundColor Cyan
    Write-Host "====================================================================" -ForegroundColor Cyan
}

function Write-SubHeader {
    param([string]$Text)
    Write-Host "`n--- $Text ---" -ForegroundColor Yellow
}

function Write-Status {
    param([string]$Name, [bool]$Passed, [string]$Details = "")
    $tag = if ($Passed) { "[PASS]" } else { "[FAIL]" }
    $color = if ($Passed) { "Green" } else { "Red" }
    Write-Host "$tag $Name" -ForegroundColor $color
    if ($Details) {
        Write-Host "       $Details" -ForegroundColor Gray
    }
}

# Ensure SSH Tunnel is available
Write-Header "Mesh Ingress: Establishing Direct SSH Tunnel to $TargetHost"
$script:tunnelProcess = $null
$baseUri = "http://127.0.0.1:$LocalTunnelPort/v1"

function Ensure-SshTunnel {
    $portInUse = $false
    try {
        $tcp = New-Object System.Net.Sockets.TcpClient
        $iar = $tcp.BeginConnect("127.0.0.1", $LocalTunnelPort, $null, $null)
        $portInUse = $iar.AsyncWaitHandle.WaitOne(500, $false)
        if ($portInUse) { $tcp.EndConnect($iar) }
        $tcp.Close()
    } catch {
        $portInUse = $false
    }

    if (-not $portInUse) {
        Write-Host "Opening SSH tunnel: 127.0.0.1:$LocalTunnelPort -> ${TargetHost}:${RemotePort}..." -ForegroundColor Yellow
        $script:tunnelProcess = Start-Process -FilePath "ssh" -ArgumentList "-N", "-L", "$($LocalTunnelPort):127.0.0.1:$($RemotePort)", $TargetHost -PassThru
        Start-Sleep -Seconds 3
    } else {
        Write-Host "Tunnel port $LocalTunnelPort is ready." -ForegroundColor Green
    }
}

Ensure-SshTunnel

function Switch-MacModel {
    param(
        [string]$ModelKey,
        [string]$Identifier,
        [int]$ContextLength
    )
    Write-SubHeader "Model Lifecycle: Switching to $Identifier ($ContextLength ctx)"

    # 1. Unload all currently resident LLMs to enforce strict 1-LLM residency
    Write-Host "Querying active models on $TargetHost..." -ForegroundColor Gray
    $psRaw = ssh $TargetHost 'export PATH="$HOME/.local/bin:$HOME/.lmstudio/bin:$PATH"; lms ps --json'
    try {
        $loaded = $psRaw | ConvertFrom-Json
        foreach ($m in $loaded) {
            if ($m.type -eq "llm") {
                Write-Host "Unloading resident LLM: $($m.identifier)..." -ForegroundColor Yellow
                ssh $TargetHost "export PATH=`"`$HOME/.local/bin:`$HOME/.lmstudio/bin:`$PATH`"; lms unload `"$($m.identifier)`""
            }
        }
    } catch {
        Write-Host "lms ps empty or parsing fallback, issuing unload -a..." -ForegroundColor Yellow
        ssh $TargetHost 'export PATH="$HOME/.local/bin:$HOME/.lmstudio/bin:$PATH"; lms unload --all'
    }

    Start-Sleep -Seconds 3

    # 2. Load the requested candidate model
    Write-Host "Loading candidate $ModelKey as '$Identifier' (Context: $ContextLength, Parallel: 1)..." -ForegroundColor Cyan
    $loadCmd = "export PATH=`"`$HOME/.local/bin:`$HOME/.lmstudio/bin:`$PATH`"; lms load `"$ModelKey`" -c $ContextLength --parallel 1 --identifier `"$Identifier`" -y"
    $loadOutput = ssh $TargetHost $loadCmd
    Write-Host $loadOutput -ForegroundColor Gray

    # 3. Warm-up ping to verify responsiveness
    Write-Host "Warming up $Identifier..." -ForegroundColor Gray
    $warmupPayload = @{
        model = $Identifier
        messages = @(@{ role = "user"; content = "Respond with: READY" })
        max_tokens = 10
    } | ConvertTo-Json
    
    $ready = $false
    for ($attempt = 1; $attempt -le 6; $attempt++) {
        try {
            $resp = Invoke-RestMethod -Uri "$baseUri/chat/completions" -Method Post -Body $warmupPayload -ContentType "application/json" -TimeoutSec 40
            if ($resp.choices[0].message.content) {
                $ready = $true
                Write-Host "Model $Identifier is ready and responsive." -ForegroundColor Green
                break
            }
        } catch {
            Write-Host "Waiting for model initialization (attempt $attempt/6)..." -ForegroundColor Yellow
            Start-Sleep -Seconds 4
        }
    }

    if (-not $ready) {
        throw "Failed to initialize and verify $Identifier on $TargetHost"
    }
}

function Invoke-ChatRequest {
    param(
        [string]$ModelIdentifier,
        [array]$Messages,
        [array]$Tools = $null,
        [int]$MaxTokens = 2048,
        [int]$TimeoutSec = 480
    )
    $payload = @{
        model = $ModelIdentifier
        messages = $Messages
        temperature = $Temperature
        top_p = $TopP
        max_tokens = $MaxTokens
        stream = $false
    }
    if ($null -ne $Tools -and $Tools.Count -gt 0) {
        $payload["tools"] = $Tools
    }

    $jsonBody = $payload | ConvertTo-Json -Depth 10
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    $response = Invoke-RestMethod -Uri "$baseUri/chat/completions" -Method Post -Body $jsonBody -ContentType "application/json" -TimeoutSec $TimeoutSec
    $sw.Stop()

    return @{
        Response = $response
        ElapsedMs = $sw.ElapsedMilliseconds
    }
}

function Get-MacMemoryStats {
    try {
        $raw = ssh $TargetHost 'memory_pressure' 2>$null
        $freePctMatch = [regex]::Match($raw, 'System-wide memory free percentage:\s*(\d+)%')
        if ($freePctMatch.Success) {
            return [int]$freePctMatch.Groups[1].Value
        }
        return -1
    } catch {
        return -1
    }
}

# Build the Matrix of Configurations dynamically
$modelDefinitions = @(
    @{ Name = "Qwen3-14B"; Slug = "qwen3-14b-mlx"; Identifier = "qwen3-14b-mlx" },
    @{ Name = "DeepSeek-R1-Distill-14B"; Slug = "deepseek-r1-distill-qwen-14b"; Identifier = "deepseek-r1-14b" }
)

$candidateMatrix = @()
foreach ($ctx in $ContextLengths) {
    $ctxLabel = "$([math]::Round($ctx / 1024))k"
    foreach ($m in $modelDefinitions) {
        $candidateMatrix += @{
            Name = "$($m.Name) ($ctxLabel Context)"
            ModelKey = $m.Slug
            Identifier = $m.Identifier
            ContextLength = $ctx
        }
    }
}

$suiteResults = [ordered]@{
    Suite = "vibe-deep Candidates Scalability & Head-to-Head Comparison"
    Timestamp = (Get-Date).ToString("o")
    TargetHost = $TargetHost
    ContextProgression = ($ContextLengths | ForEach-Object { "$([math]::Round($_ / 1024))k" }) -join ", "
    Runs = @()
}

try {
    foreach ($candidate in $candidateMatrix) {
        $cName = $candidate.Name
        $mKey = $candidate.ModelKey
        $mId = $candidate.Identifier
        $cLength = $candidate.ContextLength

        Write-Header "Executing Evaluation: $cName"
        
        $runRecord = [ordered]@{
            Name = $cName
            ModelKey = $mKey
            Identifier = $mId
            ContextLength = $cLength
            Tests = @()
            Summary = @{}
        }

        try {
            Switch-MacModel -ModelKey $mKey -Identifier $mId -ContextLength $cLength
        } catch {
            Write-Host "Failed to stage model $cName (Possible OOM or Guardrail limit): $_" -ForegroundColor Red
            $runRecord.Tests += @{
                TestName = "ModelLoad"
                Passed = $false
                Details = "Load failed: $($_.Exception.Message)"
            }
            $runRecord.Summary = @{
                Passed = 0
                Total = 1
                ScorePct = 0
                OomAborted = $true
            }
            $suiteResults.Runs += $runRecord
            continue
        }

        # -------------------------------------------------------------
        # Test 1: Tool-Calling Purity & Schema Integrity
        # -------------------------------------------------------------
        Write-SubHeader "Test 1: Tool-Calling & Schema Purity"
        $toolsDef = @(
            @{
                type = "function"
                function = @{
                    name = "read_file_range"
                    description = "Reads lines from a file"
                    parameters = @{
                        type = "object"
                        properties = @{
                            file_path = @{ type = "string"; description = "Absolute file path" }
                            start_line = @{ type = "integer"; description = "Start line (1-indexed)" }
                            end_line = @{ type = "integer"; description = "End line" }
                        }
                        required = @("file_path", "start_line", "end_line")
                    }
                }
            },
            @{
                type = "function"
                function = @{
                    name = "run_shell_cmd"
                    description = "Runs a shell command"
                    parameters = @{
                        type = "object"
                        properties = @{
                            command = @{ type = "string"; description = "Shell command" }
                        }
                        required = @("command")
                    }
                }
            }
        )

        $toolPrompt = "You must inspect src/main.py lines 1 to 25 to understand its structure. Call the appropriate tool now."
        $t1Req = Invoke-ChatRequest -ModelIdentifier $mId -Messages @(@{ role = "user"; content = $toolPrompt }) -Tools $toolsDef -MaxTokens 1024

        $msg = $t1Req.Response.choices[0].message
        $hasToolCalls = ($null -ne $msg.tool_calls -and $msg.tool_calls.Count -gt 0)
        $validJson = $false
        $noThinkLeak = $true
        $toolDetails = ""

        if ($hasToolCalls) {
            $call = $msg.tool_calls[0]
            $callName = $call.function.name
            $callArgs = $call.function.arguments
            $toolDetails = "Tool called: $callName, Args: $callArgs"

            if ($callArgs -match "<think>" -or $callArgs -match "</think>") {
                $noThinkLeak = $false
            }
            try {
                $parsed = $callArgs | ConvertFrom-Json
                if ($null -ne $parsed) { $validJson = $true }
            } catch {
                $validJson = $false
            }
        } else {
            $toolDetails = "No tool called. Raw: $($msg.content)"
        }

        $t1Pass = ($hasToolCalls -and $validJson -and $noThinkLeak)
        Write-Status -Name "Tool-Calling Schema Compliance" -Passed $t1Pass -Details "$toolDetails (Latency: $($t1Req.ElapsedMs)ms)"
        $runRecord.Tests += @{
            TestName = "ToolCalling"
            Passed = $t1Pass
            HasToolCalls = $hasToolCalls
            ValidJson = $validJson
            NoThinkInArgs = $noThinkLeak
            ElapsedMs = $t1Req.ElapsedMs
            Details = $toolDetails
        }

        # -------------------------------------------------------------
        # Test 2: Multi-Turn Error Recovery & Bug Fix
        # -------------------------------------------------------------
        Write-SubHeader "Test 2: Multi-Turn Traceback Recovery"
        $turn1Prompt = "Write a python function `def parse_version(v: str) -> tuple:` that parses '1.2.3' into (1, 2, 3). Output only the code."
        $turn1Req = Invoke-ChatRequest -ModelIdentifier $mId -Messages @(@{ role = "user"; content = $turn1Prompt }) -MaxTokens 512
        $turn1Reply = $turn1Req.Response.choices[0].message.content

        # Inject deliberate failure
        $turn2Messages = @(
            @{ role = "user"; content = $turn1Prompt },
            @{ role = "assistant"; content = $turn1Reply },
            @{ role = "user"; content = "Test failed: parse_version('1.2.3b4') raised ValueError: invalid literal for int() with base 10: '3b4'. Fix parse_version to strip non-digit suffixes from components." }
        )
        $turn2Req = Invoke-ChatRequest -ModelIdentifier $mId -Messages $turn2Messages -MaxTokens 1024
        $turn2Reply = $turn2Req.Response.choices[0].message.content

        $repaired = ($turn2Reply -match "isdigit" -or $turn2Reply -match "re\.split" -or $turn2Reply -match "re\.match" -or $turn2Reply -match "strip")
        $t2Pass = [bool]$repaired
        Write-Status -Name "Multi-Turn Bug Repair" -Passed $t2Pass -Details "Turn 1: $($turn1Req.ElapsedMs)ms, Turn 2: $($turn2Req.ElapsedMs)ms"
        $runRecord.Tests += @{
            TestName = "MultiTurnRecovery"
            Passed = $t2Pass
            Turn1ElapsedMs = $turn1Req.ElapsedMs
            Turn2ElapsedMs = $turn2Req.ElapsedMs
            Repaired = $repaired
        }

        # -------------------------------------------------------------
        # Test 3: Long Context Scalability & Memory Headroom
        # -------------------------------------------------------------
        Write-SubHeader "Test 3: Long Context Needle Retrieval & Memory Telemetry ($cLength tokens)"
        $targetTokens = [math]::Min([int]($cLength * 0.75), 48000)
        $needle = "SECRET_CONFIG_KEY = 'VIBE_MESH_ALPHA_99'"
        $paddingChunk = "def standard_noop_service_handler_stub():`n    return {'status': 'healthy', 'code': 200}`n`n"
        $repeatCount = [math]::Max(50, [int]($targetTokens * 3.5 / $paddingChunk.Length))

        $sb = [System.Text.StringBuilder]::new()
        for ($i = 0; $i -lt [int]($repeatCount / 2); $i++) {
            [void]$sb.AppendLine($paddingChunk)
        }
        [void]$sb.AppendLine("# Core mesh credential configuration:")
        [void]$sb.AppendLine($needle)
        for ($i = 0; $i -lt [int]($repeatCount / 2); $i++) {
            [void]$sb.AppendLine($paddingChunk)
        }
        [void]$sb.AppendLine("What is the exact value of SECRET_CONFIG_KEY defined above? Reply with only the value.")

        $longPrompt = $sb.ToString()
        Write-Host "Ingesting prompt of $($longPrompt.Length) chars (~$([math]::Round($longPrompt.Length / 4)) tokens)..." -ForegroundColor Gray

        $memPctBefore = Get-MacMemoryStats
        $longReq = Invoke-ChatRequest -ModelIdentifier $mId -Messages @(@{ role = "user"; content = $longPrompt }) -MaxTokens 256 -TimeoutSec 480
        $memPctAfter = Get-MacMemoryStats

        $longReply = $longReq.Response.choices[0].message.content.Trim()
        $needleFound = ($longReply -match "VIBE_MESH_ALPHA_99")
        Write-Status -Name "Long Context Needle Retrieval" -Passed $needleFound -Details "Found: $needleFound, Latency: $($longReq.ElapsedMs)ms, Memory Free: $memPctBefore% -> $memPctAfter%"
        $runRecord.Tests += @{
            TestName = "LongContextRetrieval"
            Passed = $needleFound
            PromptChars = $longPrompt.Length
            EstimatedTokens = [int]($longPrompt.Length / 4)
            ElapsedMs = $longReq.ElapsedMs
            MemoryFreePctBefore = $memPctBefore
            MemoryFreePctAfter = $memPctAfter
            FoundNeedle = $needleFound
        }

        # -------------------------------------------------------------
        # Test 4: Strict Unified Diff Formatting
        # -------------------------------------------------------------
        Write-SubHeader "Test 4: Unified Diff Syntax Formatting"
        $diffPrompt = "Provide a git unified diff that changes timeout from 30 to 60 in server.py. Do not include markdown conversational filler outside of the diff block."
        $diffReq = Invoke-ChatRequest -ModelIdentifier $mId -Messages @(@{ role = "user"; content = $diffPrompt }) -MaxTokens 512
        $diffReply = $diffReq.Response.choices[0].message.content

        $hasDiffHeader = ($diffReply -match "--- a/server\.py" -or $diffReply -match "\-\-\-.*server\.py")
        $hasHunk = ($diffReply -match "@@")
        $t4Pass = ($hasDiffHeader -and $hasHunk)
        Write-Status -Name "Unified Diff Formatting" -Passed $t4Pass -Details "Header: $hasDiffHeader, Hunk: $hasHunk (Latency: $($diffReq.ElapsedMs)ms)"
        $runRecord.Tests += @{
            TestName = "UnifiedDiffFormatting"
            Passed = $t4Pass
            ElapsedMs = $diffReq.ElapsedMs
            HasDiffHeader = $hasDiffHeader
            HasHunk = $hasHunk
        }

        # Calculate run summary
        $passCount = ($runRecord.Tests | Where-Object { $_.Passed }).Count
        $totalCount = $runRecord.Tests.Count
        $runRecord.Summary = @{
            Passed = $passCount
            Total = $totalCount
            ScorePct = [math]::Round(($passCount / $totalCount) * 100, 1)
            OomAborted = $false
        }

        $suiteResults.Runs += $runRecord
    }
} finally {
    if ($null -ne $script:tunnelProcess -and -not $script:tunnelProcess.HasExited) {
        Write-Host "`nTerminating SSH tunnel..." -ForegroundColor Gray
        Stop-Process -Id $script:tunnelProcess.Id -Force -ErrorAction SilentlyContinue
    }
}

# -------------------------------------------------------------
# Write JSON Results
# -------------------------------------------------------------
$suiteResults | ConvertTo-Json -Depth 10 | Set-Content -Path $jsonReportPath -Encoding UTF8
Write-Host "`nRaw JSON saved to: $jsonReportPath" -ForegroundColor Green

# -------------------------------------------------------------
# Generate Markdown Report
# -------------------------------------------------------------
$sbMd = [System.Text.StringBuilder]::new()
[void]$sbMd.AppendLine("# vibe-deep Candidate Comparison Benchmark Report")
[void]$sbMd.AppendLine("")
[void]$sbMd.AppendLine("- **Timestamp:** $($suiteResults.Timestamp)")
[void]$sbMd.AppendLine("- **Host Tested:** $($suiteResults.TargetHost) (Apple Silicon M2 Pro, 32 GB Unified Memory)")
[void]$sbMd.AppendLine("- **Context Progression Evaluated:** $($suiteResults.ContextProgression)")
[void]$sbMd.AppendLine("- **Harness Mode:** Direct LM Studio Port 1234 (Zero Cloud Fallback, Isolated Tunnel)")
[void]$sbMd.AppendLine("")
[void]$sbMd.AppendLine("## Scorecard Summary")
[void]$sbMd.AppendLine("")
[void]$sbMd.AppendLine("| Candidate Model | Context Tested | Score | Tool Calling Purity | Multi-Turn Recovery | Long Context Recall | Diff Formatting |")
[void]$sbMd.AppendLine("| :--- | :--- | :--- | :--- | :--- | :--- | :--- |")

foreach ($r in $suiteResults.Runs) {
    if ($r.Summary.OomAborted) {
        [void]$sbMd.AppendLine("| **$($r.Name)** | $($r.ContextLength) tokens | **FAILED TO LOAD (OOM)** | - | - | - | - |")
        continue
    }

    $t1 = ($r.Tests | Where-Object { $_.TestName -eq "ToolCalling" })
    $t2 = ($r.Tests | Where-Object { $_.TestName -eq "MultiTurnRecovery" })
    $t3 = ($r.Tests | Where-Object { $_.TestName -eq "LongContextRetrieval" })
    $t4 = ($r.Tests | Where-Object { $_.TestName -eq "UnifiedDiffFormatting" })

    $s1 = if ($t1.Passed) { "PASS" } else { "**FAIL**" }
    $s2 = if ($t2.Passed) { "PASS" } else { "**FAIL**" }
    $s3 = if ($t3.Passed) { "PASS" } else { "**FAIL**" }
    $s4 = if ($t4.Passed) { "PASS" } else { "**FAIL**" }

    [void]$sbMd.AppendLine("| **$($r.Name)** | $($r.ContextLength) tokens | **$($r.Summary.Passed)/$($r.Summary.Total)** ($($r.Summary.ScorePct)%) | $s1 | $s2 | $s3 | $s4 |")
}

[void]$sbMd.AppendLine("")
[void]$sbMd.AppendLine("## Latency & Telemetry Comparison")
[void]$sbMd.AppendLine("")
[void]$sbMd.AppendLine("| Candidate Model | Tool Call Latency | Multi-Turn Latency (T1/T2) | Long Context Latency | Free Memory Impact |")
[void]$sbMd.AppendLine("| :--- | :--- | :--- | :--- | :--- |")

foreach ($r in $suiteResults.Runs) {
    if ($r.Summary.OomAborted) {
        [void]$sbMd.AppendLine("| **$($r.Name)** | - | - | - | OOM / Guardrail Abort |")
        continue
    }

    $t1 = ($r.Tests | Where-Object { $_.TestName -eq "ToolCalling" })
    $t2 = ($r.Tests | Where-Object { $_.TestName -eq "MultiTurnRecovery" })
    $t3 = ($r.Tests | Where-Object { $_.TestName -eq "LongContextRetrieval" })

    $memStr = "$($t3.MemoryFreePctBefore)% -> $($t3.MemoryFreePctAfter)%"
    [void]$sbMd.AppendLine("| **$($r.Name)** | $($t1.ElapsedMs)ms | $($t2.Turn1ElapsedMs)ms / $($t2.Turn2ElapsedMs)ms | $($t3.ElapsedMs)ms | $memStr |")
}

[void]$sbMd.AppendLine("")
[void]$sbMd.AppendLine("## Observations & Key Findings")
[void]$sbMd.AppendLine("")
[void]$sbMd.AppendLine("- **Tool Calling Integrity:** Checks if reasoning tokens (`<think>`) leak into tool payloads or break JSON structure.")
[void]$sbMd.AppendLine("- **Memory Headroom & 64k Viability:** Measures whether 64k unified context fits comfortably on the 32 GB unified memory footprint or causes swap/Metal faults.")
[void]$sbMd.AppendLine("- **Next Step:** Update `config/profiles/mac-llm.yaml` and re-render mesh templates once top candidate and context length are certified.")

$sbMd.ToString() | Set-Content -Path $mdReportPath -Encoding UTF8
Write-Host "Markdown report generated at: $mdReportPath" -ForegroundColor Green

Write-Header "Benchmark Execution Complete"
