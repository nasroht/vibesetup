# Sovereign AI Gateway Model Evaluation Report
**Run Date:** 2026-10-24 21:09:32

## Summary Metrics

| Model Tier | Host / Backend | Tasks Completed | Avg TTFT | Avg Speed (tok/s) | Syntax Pass Rate |
| :--- | :--- | :---: | :---: | :---: | :---: |
| `vibe-fast` | RTX 5080 (14B Dense) | 1/1 | 1.01s | 14.7 | 100% |
| `vibe-deep` | M2 Pro (30B MLX MoE) | 1/1 | 3.43s | 44.7 | 100% |
| `cloud-gemini-flash` | Gemini 3.8 Flash | 1/1 | 111.70s | 19.6 | 100% |

## Detailed Task Results

| Task ID | Task Description | vibe-fast TTFT | vibe-deep TTFT | Gemini TTFT | Syntax Verification |
| :--- | :--- | :---: | :---: | :---: | :---: |
| `go-01-worker-pool` | Go Concurrent Worker Pool | 1.01s | 3.43s | 111.70s | Fast: ✓ | Deep: ✓ | Gem: ✓ |
