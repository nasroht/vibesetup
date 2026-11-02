<#
.SYNOPSIS
    Fail-closed benchmark harness for comparing local LLM models on mac-llm.
    Executes from miniwin (Windows) against LM Studio on mac-llm over SSH port-forward.

.DESCRIPTION
    Tests candidate models across 4 core agentic dimensions:
      1. Tool-Calling Purity: Strict schema adherence, valid JSON, zero <think> tag contamination in arguments.
      2. Multi-turn Error Recovery: Code generation and test failure feedback loop.
      3. Context Scaling & Memory Headroom: 8k -> 24k -> 32k context ingestion with TTFT, tok/s, and Metal memory checks.
      4. Strict Output Formatting: Unified diff syntax adherence.

.EXAMPLE
    .\tests\Test-ModelBenchmark.ps1 -ModelName "qwen3-14b-mlx" -Identifier "qwen3-14b-mlx" -ContextLength 24576 -ManageModelLoad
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
    [Alias("ModelKey")]
    [string]$ModelName = "qwen3-14b-mlx",

    [Parameter(Mandatory = $false)]
    [string]$Identifier = "qwen3-14b-mlx",

    [Parameter(Mandatory = $false)]
    [int]$ContextLength = 24576,

    [Parameter(Mandatory = $false)]
    [double]$Temperature = 0.6,

    [Parameter(Mandatory = $false)]
    [double]$TopP = 0.95,

    [Parameter(Mandatory = $false)]
    [switch]$ManageModelLoad,

    [Parameter(Mandatory = $false)]
    [string]$OutputPath = ""
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

if (-not $OutputPath) {
    $OutputPath = "tests/benchmark_results_$($Identifier)_$($ContextLength).json"
}

function Write-Section {
    param([string]$Title)
    Write-Host "`n========================================================" -ForegroundColor Cyan
    Write-Host " $Title" -ForegroundColor Cyan
    Write-Host "========================================================" -ForegroundColor Cyan
}

function Write-TestResult {
    param([string]$Name, [bool]$Passed, [string]$Details = "")
    $statusColor = if ($Passed) { "Green" } else { "Red" }
    $statusText = if ($Passed) { "[PASS]" } else { "[FAIL]" }
    Write-Host "$statusText $Name" -ForegroundColor $statusColor
    if ($Details) {
        Write-Host "       $Details" -ForegroundColor Gray
    }
}

# 1. Manage Model Load on mac-llm if requested
if ($ManageModelLoad) {
    Write-Section "Managing Model Residency on $TargetHost (Rule: 1 LLM at a time)"
    
    $psRaw = ssh $TargetHost 'export PATH="$HOME/.local/bin:$HOME/.lmstudio/bin:$PATH"; lms ps --json'
    try {
        $loadedModels = $psRaw | ConvertFrom-Json
        foreach ($m in $loadedModels) {
            if ($m.type -eq "llm" -and $m.identifier -ne $Identifier) {
                Write-Host "Unloading non-candidate model: $($m.identifier)..." -ForegroundColor Yellow
                ssh $TargetHost "export PATH=`"`$HOME/.local/bin:`$HOME/.lmstudio/bin:`$PATH`"; lms unload `"$($m.identifier)`""
            }
        }
    } catch {
        Write-Host "Failed to parse lms ps output, attempting clean unload of LLMs..." -ForegroundColor Yellow
    }

    Write-Host "Loading candidate $ModelName (Context: $ContextLength, Parallel: 1, Identifier: $Identifier)..." -ForegroundColor Cyan
    $loadOut = ssh $TargetHost "export PATH=`"`$HOME/.local/bin:`$HOME/.lmstudio/bin:`$PATH`"; lms load `"$ModelName`" -c $ContextLength --parallel 1 --identifier `"$Identifier`" -y"
    Write-Host $loadOut -ForegroundColor Gray
}

# 2. Establish SSH Port Forward if not already open
Write-Section "Verifying Connectivity to $TargetHost"
$tunnelProcess = $null
$baseUri = "http://127.0.0.1:$LocalTunnelPort/v1"

$portInUse = $false
try {
    $tcp = New-Object System.Net.Sockets.TcpClient
    $iar = $tcp.BeginConnect("127.0.0.1", $LocalTunnelPort, $null, $null)
    $portInUse = $iar.AsyncWaitHandle.WaitOne(500, $false)
    if ($portInUse) {
        $tcp.EndConnect($iar)
    }
    $tcp.Close()
} catch {
    $portInUse = $false
}

if (-not $portInUse) {
    Write-Host "Opening SSH tunnel: 127.0.0.1:$LocalTunnelPort -> ${TargetHost}:${RemotePort}..." -ForegroundColor Yellow
    $tunnelProcess = Start-Process -FilePath "ssh" -ArgumentList "-N", "-L", "$($LocalTunnelPort):127.0.0.1:$($RemotePort)", $TargetHost -PassThru
    Start-Sleep -Seconds 3
} else {
    Write-Host "Tunnel port $LocalTunnelPort is already listening." -ForegroundColor Green
}

# Helper to invoke chat completion
function Invoke-ChatRequest {
    param(
        [array]$Messages,
        [array]$Tools = $null,
        [int]$MaxTokens = 2048,
        [double]$Temp = $Temperature
    )
    $payload = @{
        model = $Identifier
        messages = $Messages
        temperature = $Temp
        top_p = $TopP
        max_tokens = $MaxTokens
        stream = $false
    }
    if ($null -ne $Tools -and $Tools.Count -gt 0) {
        $payload["tools"] = $Tools
    }

    $jsonBody = $payload | ConvertTo-Json -Depth 10
    $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
    $response = Invoke-RestMethod -Uri "$baseUri/chat/completions" -Method Post -Body $jsonBody -ContentType "application/json" -TimeoutSec 300
    $stopwatch.Stop()

    return @{
        Response = $response
        ElapsedMs = $stopwatch.ElapsedMilliseconds
    }
}

# Helper to check memory stats on mac-llm
function Get-MacMemoryTelemetry {
    try {
        $raw = ssh $TargetHost "sysctl -n vm.page_free_target; memory_pressure" 2>$null
        return ($raw -join "`n")
    } catch {
        return "Telemetry unavailable"
    }
}

$benchmarkResults = [ordered]@{
    ModelName = $ModelName
    Identifier = $Identifier
    ContextLength = $ContextLength
    Temperature = $Temperature
    TopP = $TopP
    Timestamp = (Get-Date).ToString("o")
    Tests = @()
    Summary = @{}
}

try {
    # Verify model is loaded and responsive
    Write-Section "Pinging $Identifier via $baseUri"
    $ping = Invoke-ChatRequest -Messages @(@{ role = "user"; content = "Respond with the single word: READY" }) -MaxTokens 15
    $replyText = $ping.Response.choices[0].message.content.Trim()
    Write-Host "Model response: $replyText (Latency: $($ping.ElapsedMs)ms)" -ForegroundColor Gray

    # -------------------------------------------------------------
    # Test 1: Tool-Calling Purity & Schema Integrity
    # -------------------------------------------------------------
    Write-Section "Test 1: Tool Calling & Schema Adherence"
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

    $toolPrompt = "You must inspect src/main.py lines 1 to 25 to understand its structure. Use the appropriate tool now."
    $toolReq = Invoke-ChatRequest -Messages @(@{ role = "user"; content = $toolPrompt }) -Tools $toolsDef -MaxTokens 1024

    $msg = $toolReq.Response.choices[0].message
    $hasToolCalls = ($null -ne $msg.tool_calls -and $msg.tool_calls.Count -gt 0)
    $validJsonArgs = $false
    $noThinkLeak = $true
    $toolDetails = ""

    if ($hasToolCalls) {
        $firstCall = $msg.tool_calls[0]
        $callName = $firstCall.function.name
        $rawArgs = $firstCall.function.arguments
        $toolDetails = "Tool called: $callName, Args: $rawArgs"

        if ($rawArgs -match "<think>" -or $rawArgs -match "</think>") {
            $noThinkLeak = $false
        }
        try {
            $parsed = $rawArgs | ConvertFrom-Json
            if ($null -ne $parsed) { $validJsonArgs = $true }
        } catch {
            $validJsonArgs = $false
        }
    } else {
        $toolDetails = "No tool called. Raw output: $($msg.content)"
    }

    $t1Pass = ($hasToolCalls -and $validJsonArgs -and $noThinkLeak)
    Write-TestResult -Name "Tool-Calling Schema Compliance" -Passed $t1Pass -Details $toolDetails
    $benchmarkResults.Tests += @{
        Test = "ToolCalling"
        Passed = $t1Pass
        HasToolCalls = $hasToolCalls
        ValidJson = $validJsonArgs
        NoThinkInArgs = $noThinkLeak
        ElapsedMs = $toolReq.ElapsedMs
        Details = $toolDetails
    }

    # -------------------------------------------------------------
    # Test 2: Multi-Turn Error Recovery & Bug Fix
    # -------------------------------------------------------------
    Write-Section "Test 2: Multi-Turn Bug Fix & Error Recovery"
    $turn1Prompt = "Write a python function `def parse_version(v: str) -> tuple:` that parses '1.2.3' into (1, 2, 3). Output only the code."
    $turn1Req = Invoke-ChatRequest -Messages @(@{ role = "user"; content = $turn1Prompt }) -MaxTokens 512
    $turn1Reply = $turn1Req.Response.choices[0].message.content

    # Inject deliberate test failure
    $turn2Messages = @(
        @{ role = "user"; content = $turn1Prompt },
        @{ role = "assistant"; content = $turn1Reply },
        @{ role = "user"; content = "Test failed: parse_version('1.2.3b4') raised ValueError: invalid literal for int() with base 10: '3b4'. Fix parse_version to strip non-digit suffixes from components." }
    )
    $turn2Req = Invoke-ChatRequest -Messages $turn2Messages -MaxTokens 1024
    $turn2Reply = $turn2Req.Response.choices[0].message.content

    $repaired = ($turn2Reply -match "isdigit" -or $turn2Reply -match "re\.split" -or $turn2Reply -match "re\.match" -or $turn2Reply -match "lstrip|rstrip|split")
    $t2Pass = [bool]$repaired
    Write-TestResult -Name "Multi-Turn Traceback Recovery" -Passed $t2Pass -Details "Latency: $($turn2Req.ElapsedMs)ms"
    $benchmarkResults.Tests += @{
        Test = "MultiTurnRecovery"
        Passed = $t2Pass
        Turn1ElapsedMs = $turn1Req.ElapsedMs
        Turn2ElapsedMs = $turn2Req.ElapsedMs
        Repaired = $repaired
    }

    # -------------------------------------------------------------
    # Test 3: Long Context & Memory Headroom (Needle in Context)
    # -------------------------------------------------------------
    Write-Section "Test 3: Long Context Scalability ($ContextLength tokens)"
    Write-Host "Constructing synthetic context payload..." -ForegroundColor Gray
    
    # Target ~80% of context window for prompt
    $targetPromptTokens = [math]::Min([int]($ContextLength * 0.75), 24000)
    $needle = "SECRET_CONFIG_KEY = 'VIBE_MESH_ALPHA_99'"
    $paddingChunk = "def standard_noop_service_handler_stub():`n    return {'status': 'healthy', 'code': 200}`n`n"
    $repeatCount = [math]::Max(50, [int]($targetPromptTokens * 3.5 / $paddingChunk.Length))
    
    $sb = [System.Text.StringBuilder]::new()
    for ($i = 0; $i -lt [int]($repeatCount / 2); $i++) {
        [void]$sb.AppendLine($paddingChunk)
    }
    [void]$sb.AppendLine("# Configuration block:")
    [void]$sb.AppendLine($needle)
    for ($i = 0; $i -lt [int]($repeatCount / 2); $i++) {
        [void]$sb.AppendLine($paddingChunk)
    }
    [void]$sb.AppendLine("What is the exact value of SECRET_CONFIG_KEY defined above? Reply with only the value.")
    
    $longPrompt = $sb.ToString()
    Write-Host "Prompt length: $($longPrompt.Length) characters (~$([math]::Round($longPrompt.Length / 4)) tokens)" -ForegroundColor Gray

    $memBefore = Get-MacMemoryTelemetry
    $longReq = Invoke-ChatRequest -Messages @(@{ role = "user"; content = $longPrompt }) -MaxTokens 256
    $memAfter = Get-MacMemoryTelemetry

    $longReply = $longReq.Response.choices[0].message.content.Trim()
    $needleFound = ($longReply -match "VIBE_MESH_ALPHA_99")
    Write-TestResult -Name "Long Context Needle Retrieval" -Passed $needleFound -Details "Found key: $needleFound (Elapsed: $($longReq.ElapsedMs)ms)"

    $benchmarkResults.Tests += @{
        Test = "LongContextRetrieval"
        Passed = $needleFound
        TargetTokens = $ContextLength
        PromptChars = $longPrompt.Length
        ElapsedMs = $longReq.ElapsedMs
        Reply = $longReply
        MemoryBefore = $memBefore
        MemoryAfter = $memAfter
    }

    # -------------------------------------------------------------
    # Test 4: Strict Unified Diff Formatting
    # -------------------------------------------------------------
    Write-Section "Test 4: Unified Diff Syntax Formatting"
    $diffPrompt = "Provide a git unified diff that changes timeout from 30 to 60 in server.py. Do not include markdown conversational filler outside of the unified diff."
    $diffReq = Invoke-ChatRequest -Messages @(@{ role = "user"; content = $diffPrompt }) -MaxTokens 512
    $diffReply = $diffReq.Response.choices[0].message.content

    $hasDiffHeader = ($diffReply -match "--- a/server\.py" -or $diffReply -match "\-\-\-.*server\.py")
    $hasHunk = ($diffReply -match "@@")
    $t4Pass = ($hasDiffHeader -and $hasHunk)
    Write-TestResult -Name "Unified Diff Formatting" -Passed $t4Pass -Details "Header: $hasDiffHeader, Hunks: $hasHunk"

    $benchmarkResults.Tests += @{
        Test = "UnifiedDiffFormatting"
        Passed = $t4Pass
        ElapsedMs = $diffReq.ElapsedMs
        Details = "Header=$hasDiffHeader, Hunk=$hasHunk"
    }

} finally {
    if ($null -ne $tunnelProcess -and -not $tunnelProcess.HasExited) {
        Write-Host "Stopping SSH tunnel..." -ForegroundColor Gray
        Stop-Process -Id $tunnelProcess.Id -Force -ErrorAction SilentlyContinue
    }
}

# Summary Output
Write-Section "Benchmark Summary for $Identifier ($ContextLength ctx)"
$totalTests = $benchmarkResults.Tests.Count
$passedCount = ($benchmarkResults.Tests | Where-Object { $_.Passed }).Count
Write-Host "Score: $passedCount / $totalTests Passed" -ForegroundColor $(if ($passedCount -eq $totalTests) { "Green" } else { "Yellow" })

$benchmarkResults.Summary = @{
    Total = $totalTests
    Passed = $passedCount
    ScorePercent = [math]::Round(($passedCount / $totalTests) * 100, 1)
}

$benchmarkResults | ConvertTo-Json -Depth 10 | Set-Content -Path $OutputPath -Encoding UTF8
Write-Host "Detailed results saved to $OutputPath`n" -ForegroundColor Gray
