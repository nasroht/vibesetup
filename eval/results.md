# Sovereign AI Gateway Model Evaluation Report (v3 - Adversarial)
**Run Date:** 2026-10-25 08:47:25  
**Sample Size:** N = 10 iterations per task at fixed low temperature (0.1).  
**Methodology:** 3-Tier Verification (Syntax $\rightarrow$ Vet/Lint $\rightarrow$ Behavior/Race Test) with Pre-flight Golden & Negative Controls. Multi-turn compiler feedback up to 3 turns.

## Summary Metrics by Task (Unpooled)

| Task ID | Model Tier | Hardware Node | Median TTFT | Decode tok/s | Zero-Shot pass@1 [95% CI] | Feedback (pass $\le$ 3 turns) [95% CI] | Median Turns | Disqualified Fallbacks |
| :--- | :--- | :--- | :---: | :---: | :---: | :---: | :---: | :---:|
| `go-01-worker-pool` | `vibe-fast` | RTX 5080 (14B Q5_K_M) | 0.09s | 73.6 | **30%** (10.8–60.3%) [3/10] | **80%** (49.0–94.3%) [8/10] | 2.0 | 0 |
| `go-01-worker-pool` | `vibe-deep` | M2 Pro (30B MLX MoE) | 0.60s | 45.1 | **20%** (5.7–51.0%) [2/10] | **80%** (49.0–94.3%) [8/10] | 2.0 | 0 |
| `lua-01-addon-core` | `vibe-fast` | RTX 5080 (14B Q5_K_M) | 0.05s | 71.4 | **100%** (72.2–100.0%) [10/10] | **100%** (72.2–100.0%) [10/10] | 1.0 | 0 |
| `lua-01-addon-core` | `vibe-deep` | M2 Pro (30B MLX MoE) | 0.16s | 46.9 | **100%** (72.2–100.0%) [10/10] | **100%** (72.2–100.0%) [10/10] | 1.0 | 0 |
