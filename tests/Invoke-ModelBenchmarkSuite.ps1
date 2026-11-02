<#
.SYNOPSIS
    Automated comparison benchmark suite for vibe-deep candidate models on mac-llm.
    Executes from miniwin (PowerShell) against LM Studio on mac-llm over SSH port-forward.

.DESCRIPTION
    Runs a complete head-to-head empirical comparison across usable context lengths (24k and 32k):
      - Qwen3-14B-MLX-4bit
      - DeepSeek-R1-Distill-Qwen-14B

    Evaluates:
      1. Tool-Calling Purity (valid JSON, OpenAI schema compliance, zero <think> tag leakage).
      2. Multi-turn Error Recovery (Turn 1 generation -> Turn 2 traceback bug repair + short-ctx tok/s).
      3. Long Context Needle Retrieval, Speed & Memory Headroom (TTFT, prefill tok/s, decode tok/s, memory pressure).
      4. Strict Unified Diff Formatting (git diff syntax compliance).

    Enforces architecture invariants:
      - Only ONE inference LLM loaded in Mac memory at a time.
      - Per-test fault isolation & incremental result saving (timeouts/OOMs do not lose prior results).
      - Live "Test X of Y" progress counters in the terminal.
      - Zero cloud credits / zero LiteLLM route impact (connects directly to LM Studio :1234 via SSH port-forward).

.EXAMPLE
    .\tests\Invoke-ModelBenchmarkSuite.ps1
    .\tests\Invoke-ModelBenchmarkSuite.ps1 -LongContextTimeoutSec 300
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
    [int[]]$ContextLengths = @(24576, 32768),

    [Parameter(Mandatory = $false)]
    [int]$StandardTimeoutSec = 180,

    [Parameter(Mandatory = $false)]
    [int]$LongContextTimeoutSec = 300,

    [Parameter(Mandatory = $false)]
    [string]$ResultsDir = "tests/results",

    [Parameter(Mandatory = $false)]
    [double]$Temperature = 0.6,

    [Parameter(Mandatory = $false)]
    [double]$TopP = 0.95
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

Add-Type -AssemblyName System.Net.Http

if (-not (Test-Path $ResultsDir)) {
    New-Item -ItemType Directory -Force -Path $ResultsDir | Out-Null
}

$jsonReportPath = Join-Path $ResultsDir "benchmark_comparison.json"
$mdReportPath = Join-Path $ResultsDir "benchmark_comparison.md"
$lmsBin = "/Users/nasroht/.lmstudio/bin/lms"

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
        [string]$ModelTag,
        [string]$Identifier,
        [int]$ContextLength
    )
    Write-SubHeader "Model Lifecycle: Switching to $Identifier ($ContextLength ctx)"

    # 1. Unload all currently resident LLMs to enforce strict 1-LLM residency
    Write-Host "Querying active models on $TargetHost..." -ForegroundColor Gray
    $psRaw = ssh $TargetHost "$lmsBin ps --json"
    if ($psRaw) {
        try {
            $loaded = $psRaw | ConvertFrom-Json
            foreach ($m in $loaded) {
                if ($m.type -eq "llm") {
                    Write-Host "Unloading resident LLM: $($m.identifier)..." -ForegroundColor Yellow
                    ssh $TargetHost "$lmsBin unload $($m.identifier)"
                }
            }
        } catch {
            Write-Host "lms ps empty or parsing fallback, issuing unload -a..." -ForegroundColor Yellow
            ssh $TargetHost "$lmsBin unload -a"
        }
    }

    Start-Sleep -Seconds 2

    # 2. Load the requested candidate model
    Write-Host "Loading candidate $ModelTag as '$Identifier' (Context: $ContextLength, Parallel: 1)..." -ForegroundColor Cyan
    $loadCmd = "$lmsBin load `"$ModelTag`" -c $ContextLength --parallel 1 --identifier `"$Identifier`" -y"
    $loadOutput = ssh $TargetHost $loadCmd
    Write-Host $loadOutput -ForegroundColor Gray

    # 3. Warm-up ping to verify responsiveness (max_tokens 256 for thinking models)
    Write-Host "Warming up $Identifier..." -ForegroundColor Gray
    $warmupPayload = @{
        model = $Identifier
        messages = @(@{ role = "user"; content = "Respond with the single word: READY" })
        max_tokens = 256
    } | ConvertTo-Json
    
    $ready = $false
    for ($attempt = 1; $attempt -le 6; $attempt++) {
        try {
            $resp = Invoke-RestMethod -Uri "$baseUri/chat/completions" -Method Post -Body $warmupPayload -ContentType "application/json" -TimeoutSec 45
            $msg = $resp.choices[0].message
            $hasContent = ($null -ne $msg.content -and $msg.content.Length -gt 0)
            $hasReasoning = ($null -ne $msg.reasoning_content -and $msg.reasoning_content.Length -gt 0)
            if ($hasContent -or $hasReasoning) {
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
        [int]$TimeoutSec = 180
    )

    # Use non-streaming when tools are passed for clean tool_calls JSON assembly;
    # Use SSE streaming otherwise to capture accurate TTFT, Prefill tok/s, and Decode tok/s.
    $useStream = ($null -eq $Tools -or $Tools.Count -eq 0)

    $payload = @{
        model = $ModelIdentifier
        messages = $Messages
        temperature = $Temperature
        top_p = $TopP
        max_tokens = $MaxTokens
        stream = $useStream
    }
    if ($useStream) {
        $payload["stream_options"] = @{ include_usage = $true }
    }
    if (-not $useStream) {
        $payload["tools"] = $Tools
    }

    $jsonBody = $payload | ConvertTo-Json -Depth 10

    if (-not $useStream) {
        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        $response = Invoke-RestMethod -Uri "$baseUri/chat/completions" -Method Post -Body $jsonBody -ContentType "application/json" -TimeoutSec $TimeoutSec
        $sw.Stop()

        $pTok = if ($response.usage) { [int]$response.usage.prompt_tokens } else { 0 }
        $cTok = if ($response.usage) { [int]$response.usage.completion_tokens } else { 0 }
        $totSec = [math]::Max(0.001, $sw.ElapsedMilliseconds / 1000.0)

        return @{
            Response = $response
            ElapsedMs = $sw.ElapsedMilliseconds
            TtftMs = $sw.ElapsedMilliseconds
            DecodeMs = 0
            PromptTokens = $pTok
            CompletionTokens = $cTok
            PrefillTokPerSec = 0
            DecodeTokPerSec = [math]::Round($cTok / $totSec, 1)
        }
    }

    # Streaming SSE measurement for exact TTFT, Prefill tok/s, and Decode tok/s
    $client = New-Object System.Net.Http.HttpClient
    $client.Timeout = [TimeSpan]::FromSeconds($TimeoutSec)
    $cts = New-Object System.Threading.CancellationTokenSource([TimeSpan]::FromSeconds($TimeoutSec))

    try {
        $reqMsg = New-Object System.Net.Http.HttpRequestMessage([System.Net.Http.HttpMethod]::Post, "$baseUri/chat/completions")
        $reqMsg.Content = New-Object System.Net.Http.StringContent($jsonBody, [System.Text.Encoding]::UTF8, "application/json")

        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        $httpResp = $client.SendAsync($reqMsg, [System.Net.Http.HttpCompletionOption]::ResponseHeadersRead, $cts.Token).GetAwaiter().GetResult()
        [void]$httpResp.EnsureSuccessStatusCode()

        $stream = $httpResp.Content.ReadAsStreamAsync().GetAwaiter().GetResult()
        $reader = New-Object System.IO.StreamReader($stream, [System.Text.Encoding]::UTF8)
        $reg = $cts.Token.Register({
            try { $httpResp.Dispose() } catch {}
        })

        $ttftMs = $null
        $contentSb = [System.Text.StringBuilder]::new()
        $reasoningSb = [System.Text.StringBuilder]::new()
        $promptTokens = 0
        $completionTokens = 0
        $deltaEvents = 0

        try {
            while (-not $reader.EndOfStream) {
                if ($cts.Token.IsCancellationRequested) {
                    throw [System.TimeoutException]::new("Streaming request timed out after $TimeoutSec seconds.")
                }
                $line = $reader.ReadLine()
                if ($null -eq $line) { break }
                if ([string]::IsNullOrWhiteSpace($line)) { continue }
                if (-not $line.StartsWith("data: ")) { continue }

                $dataStr = $line.Substring(6).Trim()
                if ($dataStr -eq "[DONE]") { break }

                try {
                    $chunk = $dataStr | ConvertFrom-Json
                    if ($null -ne $chunk.PSObject.Properties["usage"] -and $null -ne $chunk.usage) {
                        if ($chunk.usage.prompt_tokens) { $promptTokens = [int]$chunk.usage.prompt_tokens }
                        if ($chunk.usage.completion_tokens) { $completionTokens = [int]$chunk.usage.completion_tokens }
                    }
                    if ($null -ne $chunk.PSObject.Properties["choices"] -and $null -ne $chunk.choices -and $chunk.choices.Count -gt 0) {
                        $delta = $chunk.choices[0].delta
                        $cText = if ($null -ne $delta.PSObject.Properties["content"]) { [string]$delta.content } else { "" }
                        $rText = if ($null -ne $delta.PSObject.Properties["reasoning_content"]) { [string]$delta.reasoning_content } else { "" }

                        if ($cText.Length -gt 0 -or $rText.Length -gt 0) {
                            if ($null -eq $ttftMs) {
                                $ttftMs = $sw.ElapsedMilliseconds
                            }
                            if ($cText.Length -gt 0) { [void]$contentSb.Append($cText) }
                            if ($rText.Length -gt 0) { [void]$reasoningSb.Append($rText) }
                            $deltaEvents++
                        }
                    }
                } catch {
                    # Ignore malformed intermediate SSE comment/keepalive
                }
            }
        } catch {
            if ($cts.Token.IsCancellationRequested -or $sw.Elapsed.TotalSeconds -ge ($TimeoutSec - 1)) {
                throw [System.TimeoutException]::new("Streaming request timed out after $TimeoutSec seconds.")
            }
            throw
        } finally {
            $reg.Dispose()
        }

        $sw.Stop()
        $totalMs = $sw.ElapsedMilliseconds
        if ($null -eq $ttftMs) { $ttftMs = $totalMs }
        $decodeMs = [math]::Max(1, $totalMs - $ttftMs)

        if ($completionTokens -le 0) { $completionTokens = $deltaEvents }
        if ($promptTokens -le 0) {
            $totalChars = ($Messages | ForEach-Object { ([string]$_.content).Length } | Measure-Object -Sum).Sum
            $promptTokens = [math]::Max(1, [int]($totalChars / 4))
        }

        $prefillTps = if ($ttftMs -gt 0) { [math]::Round(($promptTokens * 1000.0) / $ttftMs, 1) } else { 0.0 }
        $decodeTps = if ($decodeMs -gt 0) { [math]::Round(($completionTokens * 1000.0) / $decodeMs, 1) } else { 0.0 }

        $syntheticResponse = [PSCustomObject]@{
            choices = @(
                [PSCustomObject]@{
                    message = [PSCustomObject]@{
                        role = "assistant"
                        content = $contentSb.ToString()
                        reasoning_content = $reasoningSb.ToString()
                        tool_calls = @()
                    }
                }
            )
            usage = [PSCustomObject]@{
                prompt_tokens = $promptTokens
                completion_tokens = $completionTokens
                total_tokens = ($promptTokens + $completionTokens)
            }
        }

        return @{
            Response = $syntheticResponse
            ElapsedMs = $totalMs
            TtftMs = $ttftMs
            DecodeMs = $decodeMs
            PromptTokens = $promptTokens
            CompletionTokens = $completionTokens
            PrefillTokPerSec = $prefillTps
            DecodeTokPerSec = $decodeTps
        }
    } finally {
        $cts.Dispose()
        $client.Dispose()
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

function Save-BenchmarkReports {
    param($SuiteData)

    $SuiteData | ConvertTo-Json -Depth 10 | Set-Content -Path $jsonReportPath -Encoding UTF8

    $sbMd = [System.Text.StringBuilder]::new()
    [void]$sbMd.AppendLine("# vibe-deep Candidate Comparison Benchmark Report")
    [void]$sbMd.AppendLine("")
    [void]$sbMd.AppendLine("- **Timestamp:** $($SuiteData.Timestamp)")
    [void]$sbMd.AppendLine("- **Host Tested:** $($SuiteData.TargetHost) (Apple Silicon M2 Pro, 32 GB Unified Memory)")
    [void]$sbMd.AppendLine("- **Context Progression Evaluated:** $($SuiteData.ContextProgression)")
    [void]$sbMd.AppendLine("- **Harness Mode:** Direct LM Studio Port 1234 (Zero Cloud Fallback, Isolated Tunnel)")
    [void]$sbMd.AppendLine("")
    [void]$sbMd.AppendLine("## Scorecard Summary")
    [void]$sbMd.AppendLine("")
    [void]$sbMd.AppendLine("| Candidate Model | Context Tested | Score | Tool Calling Purity | Multi-Turn Recovery | Long Context Recall | Diff Formatting |")
    [void]$sbMd.AppendLine("| :--- | :--- | :--- | :--- | :--- | :--- | :--- |")

    foreach ($r in $SuiteData.Runs) {
        if ($r.Summary.OomAborted) {
            [void]$sbMd.AppendLine("| **$($r.Name)** | $($r.ContextLength) tokens | **FAILED TO LOAD (OOM)** | - | - | - | - |")
            continue
        }

        $t1 = ($r.Tests | Where-Object { $_.TestName -eq "ToolCalling" })
        $t2 = ($r.Tests | Where-Object { $_.TestName -eq "MultiTurnRecovery" })
        $t3 = ($r.Tests | Where-Object { $_.TestName -eq "LongContextRetrieval" })
        $t4 = ($r.Tests | Where-Object { $_.TestName -eq "UnifiedDiffFormatting" })

        $s1 = if ($t1 -and $t1.Passed) { "PASS" } else { "**FAIL**" }
        $s2 = if ($t2 -and $t2.Passed) { "PASS" } else { "**FAIL**" }
        $s3 = if ($t3 -and $t3.Passed) { "PASS" } else { "**FAIL**" }
        $s4 = if ($t4 -and $t4.Passed) { "PASS" } else { "**FAIL**" }

        [void]$sbMd.AppendLine("| **$($r.Name)** | $($r.ContextLength) tokens | **$($r.Summary.Passed)/$($r.Summary.Total)** ($($r.Summary.ScorePct)%) | $s1 | $s2 | $s3 | $s4 |")
    }

    [void]$sbMd.AppendLine("")
    [void]$sbMd.AppendLine("## Speed, Latency & Memory Telemetry")
    [void]$sbMd.AppendLine("")
    [void]$sbMd.AppendLine("| Candidate Model | Short Decode (tok/s) | Long-Ctx TTFT | Long-Ctx Prefill (tok/s) | Long-Ctx Decode (tok/s) | Free Memory Impact |")
    [void]$sbMd.AppendLine("| :--- | :--- | :--- | :--- | :--- | :--- |")

    foreach ($r in $SuiteData.Runs) {
        if ($r.Summary.OomAborted) {
            [void]$sbMd.AppendLine("| **$($r.Name)** | - | - | - | - | OOM / Guardrail Abort |")
            continue
        }

        $t2 = ($r.Tests | Where-Object { $_.TestName -eq "MultiTurnRecovery" })
        $t3 = ($r.Tests | Where-Object { $_.TestName -eq "LongContextRetrieval" })

        $shortDec = if ($t2 -and $t2.DecodeTokPerSec) { "$($t2.DecodeTokPerSec) tok/s" } else { "-" }
        $longTtft = if ($t3 -and $t3.TtftMs) { "$([math]::Round($t3.TtftMs / 1000.0, 1))s" } else { "TIMEOUT" }
        $longPref = if ($t3 -and $t3.PrefillTokPerSec) { "$($t3.PrefillTokPerSec) tok/s" } else { "-" }
        $longDec = if ($t3 -and $t3.DecodeTokPerSec) { "$($t3.DecodeTokPerSec) tok/s" } else { "-" }
        $memStr = if ($t3) { "$($t3.MemoryFreePctBefore)% -> $($t3.MemoryFreePctAfter)%" } else { "-" }

        [void]$sbMd.AppendLine("| **$($r.Name)** | $shortDec | $longTtft | $longPref | $longDec | $memStr |")
    }

    [void]$sbMd.AppendLine("")
    [void]$sbMd.AppendLine("## Observations & Key Findings")
    [void]$sbMd.AppendLine("")
    [void]$sbMd.AppendLine("- **Tool Calling Integrity:** Checks if reasoning tokens (`<think>`) leak into tool payloads or break JSON structure.")
    [void]$sbMd.AppendLine("- **Speed Across Context Sizes:** Tracks both short-context decode speed and long-context prefill/decode throughput relative to LiteLLM's 180s stream timeout.")
    [void]$sbMd.AppendLine("- **Memory Headroom & 24k/32k Viability:** Measures whether 24k and 32k unified context windows fit comfortably on the 32 GB unified memory footprint and respond within production gateway timeouts.")

    $sbMd.ToString() | Set-Content -Path $mdReportPath -Encoding UTF8
}

# Build the Matrix of Configurations dynamically
$modelDefinitions = @(
    @{ Name = "Qwen3-14B"; ModelTag = "qwen3-14b-mlx"; Identifier = "qwen3-14b-mlx" },
    @{ Name = "DeepSeek-R1-Distill-14B"; ModelTag = "deepseek-r1-distill-qwen-14b"; Identifier = "deepseek-r1-14b" }
)

$candidateMatrix = @()
foreach ($ctx in $ContextLengths) {
    $ctxLabel = "$([math]::Round($ctx / 1024))k"
    foreach ($m in $modelDefinitions) {
        $candidateMatrix += @{
            Name = "$($m.Name) ($ctxLabel Context)"
            ModelTag = $m.ModelTag
            Identifier = $m.Identifier
            ContextLength = $ctx
        }
    }
}

$totalRuns = $candidateMatrix.Count
$testsPerRun = 4
$totalTestsOverall = $totalRuns * $testsPerRun
$currentTestIndex = 0
$currentRunIndex = 0

$suiteResults = [ordered]@{
    Suite = "vibe-deep Candidates Scalability, Speed & Head-to-Head Comparison"
    Timestamp = (Get-Date).ToString("o")
    TargetHost = $TargetHost
    ContextProgression = ($ContextLengths | ForEach-Object { "$([math]::Round($_ / 1024))k" }) -join ", "
    Runs = @()
}

try {
    foreach ($candidate in $candidateMatrix) {
        $currentRunIndex++
        $cName = $candidate.Name
        $mKey = $candidate.ModelTag
        $mId = $candidate.Identifier
        $cLength = $candidate.ContextLength

        Write-Header "[Run $currentRunIndex of $totalRuns] Evaluating: $cName"
        
        $runRecord = [ordered]@{
            Name = $cName
            ModelTag = $mKey
            Identifier = $mId
            ContextLength = $cLength
            Tests = @()
            Summary = @{}
        }

        try {
            Ensure-SshTunnel
            Switch-MacModel -ModelTag $mKey -Identifier $mId -ContextLength $cLength
        } catch {
            Write-Host "Failed to stage model $cName (Possible OOM or Guardrail limit): $_" -ForegroundColor Red
            $currentTestIndex += $testsPerRun
            $runRecord.Tests += @{
                TestName = "ModelLoad"
                Passed = $false
                Details = "Load failed: $($_.Exception.Message)"
            }
            $runRecord.Summary = @{
                Passed = 0
                Total = $testsPerRun
                ScorePct = 0
                OomAborted = $true
            }
            $suiteResults.Runs += $runRecord
            Save-BenchmarkReports -SuiteData $suiteResults
            continue
        }

        # -------------------------------------------------------------
        # Test 1: Tool-Calling Purity & Schema Integrity
        # -------------------------------------------------------------
        $currentTestIndex++
        Write-SubHeader "[Test $currentTestIndex of $totalTestsOverall | Run $currentRunIndex/$totalRuns - Test 1/4] Tool-Calling & Schema Purity"
        try {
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
            $t1Req = Invoke-ChatRequest -ModelIdentifier $mId -Messages @(@{ role = "user"; content = $toolPrompt }) -Tools $toolsDef -MaxTokens 1500 -TimeoutSec $StandardTimeoutSec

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
                $rawOutput = ([string]$msg.content + ' ' + [string]$msg.reasoning_content).Trim()
                $shortRaw = if ($rawOutput.Length -gt 120) { $rawOutput.Substring(0, 120) + "..." } else { $rawOutput }
                $toolDetails = "No tool called. Raw: $shortRaw"
            }

            $t1Pass = ($hasToolCalls -and $validJson -and $noThinkLeak)
            Write-Status -Name "Tool-Calling Schema Compliance" -Passed $t1Pass -Details "$toolDetails (Latency: $($t1Req.ElapsedMs)ms, Speed: $($t1Req.DecodeTokPerSec) tok/s)"
            $runRecord.Tests += @{
                TestName = "ToolCalling"
                Passed = $t1Pass
                HasToolCalls = $hasToolCalls
                ValidJson = $validJson
                NoThinkInArgs = $noThinkLeak
                ElapsedMs = $t1Req.ElapsedMs
                DecodeTokPerSec = $t1Req.DecodeTokPerSec
                Details = $toolDetails
            }
        } catch {
            Write-Status -Name "Tool-Calling Schema Compliance" -Passed $false -Details "Error/Timeout: $($_.Exception.Message)"
            $runRecord.Tests += @{
                TestName = "ToolCalling"
                Passed = $false
                ElapsedMs = 0
                DecodeTokPerSec = 0
                Details = "Error: $($_.Exception.Message)"
            }
            Switch-MacModel -ModelTag $mKey -Identifier $mId -ContextLength $cLength
        }

        # -------------------------------------------------------------
        # Test 2: Multi-Turn Error Recovery & Short-Context Speed
        # -------------------------------------------------------------
        $currentTestIndex++
        Write-SubHeader "[Test $currentTestIndex of $totalTestsOverall | Run $currentRunIndex/$totalRuns - Test 2/4] Multi-Turn Traceback Recovery & Decode Speed"
        try {
            $turn1Prompt = "Write a python function `def parse_version(v: str) -> tuple:` that parses '1.2.3' into (1, 2, 3). Output only the code."
            $turn1Req = Invoke-ChatRequest -ModelIdentifier $mId -Messages @(@{ role = "user"; content = $turn1Prompt }) -MaxTokens 1024 -TimeoutSec $StandardTimeoutSec
            $turn1Msg = $turn1Req.Response.choices[0].message
            $turn1Reply = if ($turn1Msg.content) { $turn1Msg.content } else { $turn1Msg.reasoning_content }

            # Inject deliberate failure
            $turn2Messages = @(
                @{ role = "user"; content = $turn1Prompt },
                @{ role = "assistant"; content = $turn1Reply },
                @{ role = "user"; content = "Test failed: parse_version('1.2.3b4') raised ValueError: invalid literal for int() with base 10: '3b4'. Fix parse_version to strip non-digit suffixes from components." }
            )
            $turn2Req = Invoke-ChatRequest -ModelIdentifier $mId -Messages $turn2Messages -MaxTokens 1500 -TimeoutSec $StandardTimeoutSec
            $turn2Msg = $turn2Req.Response.choices[0].message
            $turn2Reply = ([string]$turn2Msg.content + "`n" + [string]$turn2Msg.reasoning_content)

            $repaired = ($turn2Reply -match "isdigit" -or $turn2Reply -match "re\.split" -or $turn2Reply -match "re\.match" -or $turn2Reply -match "strip")
            $t2Pass = [bool]$repaired
            $avgDecodeTps = [math]::Round((($turn1Req.DecodeTokPerSec + $turn2Req.DecodeTokPerSec) / 2.0), 1)
            Write-Status -Name "Multi-Turn Bug Repair" -Passed $t2Pass -Details "T1: $($turn1Req.ElapsedMs)ms ($($turn1Req.DecodeTokPerSec) tok/s), T2: $($turn2Req.ElapsedMs)ms ($($turn2Req.DecodeTokPerSec) tok/s)"
            $runRecord.Tests += @{
                TestName = "MultiTurnRecovery"
                Passed = $t2Pass
                Turn1ElapsedMs = $turn1Req.ElapsedMs
                Turn2ElapsedMs = $turn2Req.ElapsedMs
                TtftMs = $turn2Req.TtftMs
                DecodeTokPerSec = $avgDecodeTps
                Repaired = $repaired
            }
        } catch {
            Write-Status -Name "Multi-Turn Bug Repair" -Passed $false -Details "Error/Timeout: $($_.Exception.Message)"
            $runRecord.Tests += @{
                TestName = "MultiTurnRecovery"
                Passed = $false
                Turn1ElapsedMs = 0
                Turn2ElapsedMs = 0
                DecodeTokPerSec = 0
                Repaired = $false
                Details = "Error: $($_.Exception.Message)"
            }
            Switch-MacModel -ModelTag $mKey -Identifier $mId -ContextLength $cLength
        }

        # -------------------------------------------------------------
        # Test 3: Long Context Scalability, Prefill/Decode Speed & Memory Headroom
        # -------------------------------------------------------------
        $currentTestIndex++
        Write-SubHeader "[Test $currentTestIndex of $totalTestsOverall | Run $currentRunIndex/$totalRuns - Test 3/4] Long Context Needle, Speed & Memory ($cLength ctx)"
        $memPctBefore = Get-MacMemoryStats
        try {
            # Scale prompt to ~65% of target context window to leave room for reasoning + output
            $targetTokens = [math]::Min([int]($cLength * 0.65), 42000)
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
            [void]$sb.AppendLine("What is the exact value of SECRET_CONFIG_KEY defined above? Reply immediately with only the value.")

            $longPrompt = $sb.ToString()
            Write-Host "Ingesting prompt of $($longPrompt.Length) chars (~$([math]::Round($longPrompt.Length / 4)) tokens, Timeout: ${LongContextTimeoutSec}s)..." -ForegroundColor Gray

            $longReq = Invoke-ChatRequest -ModelIdentifier $mId -Messages @(@{ role = "user"; content = $longPrompt }) -MaxTokens 512 -TimeoutSec $LongContextTimeoutSec
            $memPctAfter = Get-MacMemoryStats

            $longMsg = $longReq.Response.choices[0].message
            $longReply = ([string]$longMsg.content + "`n" + [string]$longMsg.reasoning_content).Trim()
            $needleFound = ($longReply -match "VIBE_MESH_ALPHA_99")
            $ttftSec = [math]::Round($longReq.TtftMs / 1000.0, 1)
            Write-Status -Name "Long Context Needle Retrieval" -Passed $needleFound -Details "Found: $needleFound | TTFT: ${ttftSec}s ($($longReq.PrefillTokPerSec) tok/s prefill) | Decode: $($longReq.DecodeTokPerSec) tok/s | Mem Free: $memPctBefore% -> $memPctAfter%"
            $runRecord.Tests += @{
                TestName = "LongContextRetrieval"
                Passed = $needleFound
                PromptChars = $longPrompt.Length
                PromptTokens = $longReq.PromptTokens
                ElapsedMs = $longReq.ElapsedMs
                TtftMs = $longReq.TtftMs
                PrefillTokPerSec = $longReq.PrefillTokPerSec
                DecodeTokPerSec = $longReq.DecodeTokPerSec
                MemoryFreePctBefore = $memPctBefore
                MemoryFreePctAfter = $memPctAfter
                FoundNeedle = $needleFound
            }
        } catch {
            $memPctAfter = Get-MacMemoryStats
            Write-Status -Name "Long Context Needle Retrieval" -Passed $false -Details "Timeout/Error after ${LongContextTimeoutSec}s (Mem Free: $memPctBefore% -> $memPctAfter%): $($_.Exception.Message)"
            $runRecord.Tests += @{
                TestName = "LongContextRetrieval"
                Passed = $false
                ElapsedMs = ($LongContextTimeoutSec * 1000)
                TtftMs = 0
                PrefillTokPerSec = 0
                DecodeTokPerSec = 0
                MemoryFreePctBefore = $memPctBefore
                MemoryFreePctAfter = $memPctAfter
                FoundNeedle = $false
                Details = "Timed out or failed after ${LongContextTimeoutSec}s: $($_.Exception.Message)"
            }
            Write-Host "Recovering model state on $TargetHost after long-context timeout..." -ForegroundColor Yellow
            Ensure-SshTunnel
            Switch-MacModel -ModelTag $mKey -Identifier $mId -ContextLength $cLength
        }

        # -------------------------------------------------------------
        # Test 4: Strict Unified Diff Formatting
        # -------------------------------------------------------------
        $currentTestIndex++
        Write-SubHeader "[Test $currentTestIndex of $totalTestsOverall | Run $currentRunIndex/$totalRuns - Test 4/4] Unified Diff Syntax Formatting"
        try {
            $diffPrompt = "Provide a git unified diff that changes timeout from 30 to 60 in server.py. Do not include markdown conversational filler outside of the diff block."
            $diffReq = Invoke-ChatRequest -ModelIdentifier $mId -Messages @(@{ role = "user"; content = $diffPrompt }) -MaxTokens 1024 -TimeoutSec $StandardTimeoutSec
            $diffMsg = $diffReq.Response.choices[0].message
            $diffReply = ([string]$diffMsg.content + "`n" + [string]$diffMsg.reasoning_content)

            $hasDiffHeader = ($diffReply -match "--- a/server\.py" -or $diffReply -match "\-\-\-.*server\.py")
            $hasHunk = ($diffReply -match "@@")
            $t4Pass = ($hasDiffHeader -and $hasHunk)
            Write-Status -Name "Unified Diff Formatting" -Passed $t4Pass -Details "Header: $hasDiffHeader, Hunk: $hasHunk (Latency: $($diffReq.ElapsedMs)ms, Speed: $($diffReq.DecodeTokPerSec) tok/s)"
            $runRecord.Tests += @{
                TestName = "UnifiedDiffFormatting"
                Passed = $t4Pass
                ElapsedMs = $diffReq.ElapsedMs
                DecodeTokPerSec = $diffReq.DecodeTokPerSec
                HasDiffHeader = $hasDiffHeader
                HasHunk = $hasHunk
            }
        } catch {
            Write-Status -Name "Unified Diff Formatting" -Passed $false -Details "Error/Timeout: $($_.Exception.Message)"
            $runRecord.Tests += @{
                TestName = "UnifiedDiffFormatting"
                Passed = $false
                ElapsedMs = 0
                DecodeTokPerSec = 0
                HasDiffHeader = $false
                HasHunk = $false
                Details = "Error: $($_.Exception.Message)"
            }
        }

        # Calculate run summary & checkpoint immediately to disk
        $passCount = @($runRecord.Tests | Where-Object { $_.Passed }).Count
        $totalCount = $runRecord.Tests.Count
        $runRecord.Summary = @{
            Passed = $passCount
            Total = $totalCount
            ScorePct = [math]::Round(($passCount / $totalCount) * 100, 1)
            OomAborted = $false
        }

        $suiteResults.Runs += $runRecord
        Save-BenchmarkReports -SuiteData $suiteResults
        Write-Host "Checkpoint saved ($currentRunIndex/$totalRuns runs recorded to $jsonReportPath)" -ForegroundColor DarkGray
    }
} finally {
    if ($suiteResults.Runs.Count -gt 0) {
        Save-BenchmarkReports -SuiteData $suiteResults
    }
    if ($null -ne $script:tunnelProcess -and -not $script:tunnelProcess.HasExited) {
        Write-Host "`nTerminating SSH tunnel..." -ForegroundColor Gray
        Stop-Process -Id $script:tunnelProcess.Id -Force -ErrorAction SilentlyContinue
    }
}

Write-Host "`nRaw JSON saved to: $jsonReportPath" -ForegroundColor Green
Write-Host "Markdown report generated at: $mdReportPath" -ForegroundColor Green

# -------------------------------------------------------------
# Pretty-Printed Terminal Scorecard
# -------------------------------------------------------------
Write-Host "`n"
Write-Host "============================================================================================================" -ForegroundColor Cyan
Write-Host "                                vibe-deep CANDIDATES BENCHMARK SCORECARD                                    " -ForegroundColor Cyan
Write-Host "============================================================================================================" -ForegroundColor Cyan
Write-Host ("{0,-32} {1,-8} {2,-10} {3,-15} {4,-15} {5,-18} {6,-12}" -f "Candidate Model", "Context", "Score", "Tool Purity", "Bug Recovery", "Needle Recall", "Diff Format") -ForegroundColor Yellow
Write-Host ("-" * 108) -ForegroundColor DarkGray

foreach ($r in $suiteResults.Runs) {
    $ctxStr = "$([math]::Round($r.ContextLength / 1024))k"
    if ($r.Summary.OomAborted) {
        Write-Host ("{0,-32} {1,-8} {2,-10} {3,-50}" -f $r.Name, $ctxStr, "OOM", "FAILED TO LOAD (Guardrail/Metal limit)") -ForegroundColor Red
        continue
    }

    $t1 = ($r.Tests | Where-Object { $_.TestName -eq "ToolCalling" })
    $t2 = ($r.Tests | Where-Object { $_.TestName -eq "MultiTurnRecovery" })
    $t3 = ($r.Tests | Where-Object { $_.TestName -eq "LongContextRetrieval" })
    $t4 = ($r.Tests | Where-Object { $_.TestName -eq "UnifiedDiffFormatting" })

    $scoreStr = "$($r.Summary.Passed)/$($r.Summary.Total)"
    $s1 = if ($t1 -and $t1.Passed) { "[PASS]" } else { "[FAIL]" }
    $s2 = if ($t2 -and $t2.Passed) { "[PASS]" } else { "[FAIL]" }
    $s3 = if ($t3 -and $t3.Passed) { "[PASS]" } else { "[FAIL]" }
    $s4 = if ($t4 -and $t4.Passed) { "[PASS]" } else { "[FAIL]" }

    $rowColor = if ($r.Summary.Passed -eq $r.Summary.Total) { "Green" } else { "White" }
    Write-Host ("{0,-32} {1,-8} {2,-10} {3,-15} {4,-15} {5,-18} {6,-12}" -f $r.Name, $ctxStr, $scoreStr, $s1, $s2, $s3, $s4) -ForegroundColor $rowColor
}

Write-Host ("=" * 108) -ForegroundColor Cyan
Write-Host ""
Write-Host "============================================================================================================" -ForegroundColor Cyan
Write-Host "                           SPEED, LATENCY & MEMORY TELEMETRY (mac-llm)                                      " -ForegroundColor Cyan
Write-Host "============================================================================================================" -ForegroundColor Cyan
Write-Host ("{0,-32} {1,-8} {2,-16} {3,-14} {4,-18} {5,-16} {6,-12}" -f "Candidate Model", "Context", "Short Decode", "Long TTFT", "Long Prefill", "Long Decode", "Free Mem") -ForegroundColor Yellow
Write-Host ("-" * 116) -ForegroundColor DarkGray

foreach ($r in $suiteResults.Runs) {
    $ctxStr = "$([math]::Round($r.ContextLength / 1024))k"
    if ($r.Summary.OomAborted) {
        Write-Host ("{0,-32} {1,-8} {2,-60}" -f $r.Name, $ctxStr, "Aborted due to OOM") -ForegroundColor Red
        continue
    }

    $t2 = ($r.Tests | Where-Object { $_.TestName -eq "MultiTurnRecovery" })
    $t3 = ($r.Tests | Where-Object { $_.TestName -eq "LongContextRetrieval" })

    $shortDec = if ($t2 -and $t2.DecodeTokPerSec) { "$($t2.DecodeTokPerSec) tok/s" } else { "-" }
    $longTtft = if ($t3 -and $t3.TtftMs) { "$([math]::Round($t3.TtftMs / 1000.0, 1)) s" } else { "TIMEOUT" }
    $longPref = if ($t3 -and $t3.PrefillTokPerSec) { "$($t3.PrefillTokPerSec) tok/s" } else { "-" }
    $longDec = if ($t3 -and $t3.DecodeTokPerSec) { "$($t3.DecodeTokPerSec) tok/s" } else { "-" }
    $memStr = if ($t3) { "$($t3.MemoryFreePctBefore)%->$($t3.MemoryFreePctAfter)%" } else { "-" }

    Write-Host ("{0,-32} {1,-8} {2,-16} {3,-14} {4,-18} {5,-16} {6,-12}" -f $r.Name, $ctxStr, $shortDec, $longTtft, $longPref, $longDec, $memStr) -ForegroundColor Gray
}

Write-Host ("=" * 116) -ForegroundColor Cyan
Write-Host ""

Write-Header "Benchmark Execution Complete"
