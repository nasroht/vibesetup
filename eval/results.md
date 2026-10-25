# Sovereign AI Gateway Model Evaluation Report (v2 - Multi-Turn)
**Run Date:** 2026-10-25 08:20:40  
**Sample Size:** N = 1 iterations per task at fixed low temperature (0.1).  
**Methodology:** 3-Tier Verification (Syntax $\rightarrow$ Vet/Lint $\rightarrow$ Behavior/Race Test) with automated compiler feedback up to 3 turns.

## Summary Metrics & Agentic Feedback Loop

| Model Tier | Hardware Node | Median TTFT | Speed (tok/s) | Zero-Shot (pass@1) [95% CI] | Agentic Feedback (pass@3) [95% CI] | Median Turns to Pass |
| :--- | :--- | :---: | :---: | :---: | :---: | :---: |
| `vibe-deep` | M2 Pro (30B MLX MoE) | **2.23s** | **26.1** | **0%** (0.0–65.8%) | **50%** (9.5–90.5%) | 2.0 |

## Per-Task Breakdown

| Task ID | Model | pass@1 (Zero-Shot) | pass@3 (With Feedback) | Syntax Pass | Vet Pass | Behavior Pass | Infra Errors |
| :--- | :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| `go-01-worker-pool` | `vibe-deep` | 0/1 | 0/1 | 1/1 | 1/1 | 0/1 | 0 |
| `lua-01-addon-core` | `vibe-deep` | 0/1 | 1/1 | 1/1 | 1/1 | 1/1 | 0 |
