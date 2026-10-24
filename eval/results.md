# Sovereign AI Gateway Model Evaluation Report
**Run Date:** 2026-10-24 23:15:43
**Methodology:** 3-Tier Verification Ladder (Syntax -> Vet/Lint -> Behavior Test) with 3 measured runs per model (initial warm-up discarded).

## Summary Metrics

| Model Tier | Hardware Node | Median TTFT | Median Speed | Syntax Pass | Vet Pass | Behavior Pass |
| :--- | :--- | :---: | :---: | :---: | :---: | :---: |
| `vibe-fast` | RTX 5080 (14B Q5_K_M) | **0.14s** | **72.2 tok/s** | 100% | 0% | **33%** |
| `vibe-deep` | M2 Pro (30B MLX MoE) | **0.24s** | **58.5 tok/s** | 67% | 0% | **33%** |

## Detailed Task Verification Matrix

| Task ID | Task Description | Model | Median TTFT | Median tok/s | Syntax | Vet / Lint | Behavior / Race Test |
| :--- | :--- | :--- | :---: | :---: | :---: | :---: | :---: |
| `lua-01-addon-core` | WoW Addon Local Namespace & Events | `vibe-fast` | 0.14s | 72.2 | ✓ PASS | 0/3 | 1/3 |
| `lua-01-addon-core` | WoW Addon Local Namespace & Events | `vibe-deep` | 0.24s | 58.5 | 2/3 | 0/3 | 1/3 |
