# vibe-deep Candidate Comparison Benchmark Report

- **Timestamp:** 2026-11-02T10:24:51.8592782+01:00
- **Host Tested:** mac-llm (Apple Silicon M2 Pro, 32 GB Unified Memory)
- **Context Progression Evaluated:** 24k, 32k
- **Harness Mode:** Direct LM Studio Port 1234 (Zero Cloud Fallback, Isolated Tunnel)

## Scorecard Summary

| Candidate Model | Context Tested | Score | Tool Calling Purity | Multi-Turn Recovery | Long Context Recall | Diff Formatting |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **Qwen3-14B (24k Context)** | 24576 tokens | **4/4** (100%) | PASS | PASS | PASS | PASS |
| **DeepSeek-R1-Distill-14B (24k Context)** | 24576 tokens | **4/4** (100%) | PASS | PASS | PASS | PASS |
| **Qwen3-14B (32k Context)** | 32768 tokens | **4/4** (100%) | PASS | PASS | PASS | PASS |
| **DeepSeek-R1-Distill-14B (32k Context)** | 32768 tokens | **4/4** (100%) | PASS | PASS | PASS | PASS |

## Speed, Latency & Memory Telemetry

| Candidate Model | Short Decode (tok/s) | Long-Ctx TTFT | Long-Ctx Prefill (tok/s) | Long-Ctx Decode (tok/s) | Free Memory Impact |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Qwen3-14B (24k Context)** | 22.2 tok/s | 162.9s | 96.7 tok/s | 14.8 tok/s | 66% -> 51% |
| **DeepSeek-R1-Distill-14B (24k Context)** | 20.1 tok/s | 123.6s | 127.4 tok/s | 14.8 tok/s | 64% -> 45% |
| **Qwen3-14B (32k Context)** | 22.2 tok/s | 231s | 90.9 tok/s | 13.5 tok/s | 66% -> 46% |
| **DeepSeek-R1-Distill-14B (32k Context)** | 20.2 tok/s | 177.4s | 118.4 tok/s | 13 tok/s | 64% -> 38% |

## Observations & Key Findings

- **Tool Calling Integrity:** Checks if reasoning tokens (<think>) leak into tool payloads or break JSON structure.
- **Speed Across Context Sizes:** Tracks both short-context decode speed and long-context prefill/decode throughput relative to LiteLLM's 180s stream timeout.
- **Memory Headroom & 24k/32k Viability:** Measures whether 24k and 32k unified context windows fit comfortably on the 32 GB unified memory footprint and respond within production gateway timeouts.

