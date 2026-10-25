# Sovereign AI Gateway Model Evaluation Report (v3 - Adversarial)
**Run Date:** 2026-10-25 08:40:06  
**Sample Size:** N = 1 iterations per task at fixed low temperature (0.1).  
**Methodology:** 3-Tier Verification (Syntax $\rightarrow$ Vet/Lint $\rightarrow$ Behavior/Race Test) with Pre-flight Golden & Negative Controls. Multi-turn compiler feedback up to 3 turns.

## Summary Metrics by Task (Unpooled)

| Task ID | Model Tier | Hardware Node | Median TTFT | Decode tok/s | Zero-Shot pass@1 [95% CI] | Feedback (pass $\le$ 3 turns) [95% CI] | Median Turns | Disqualified Fallbacks |
| :--- | :--- | :--- | :---: | :---: | :---: | :---: | :---: | :---:|
| `go-01-worker-pool` | `vibe-fast` | RTX 5080 (14B Q5_K_M) | 0.33s | 73.6 | **0%** (0.0–79.3%) [0/1] | **100%** (20.7–100.0%) [1/1] | 2.0 | 0 |
| `go-01-worker-pool` | `vibe-deep` | M2 Pro (30B MLX MoE) | 0.20s | 46.9 | **100%** (20.7–100.0%) [1/1] | **100%** (20.7–100.0%) [1/1] | 1.0 | 0 |
| `lua-01-addon-core` | `vibe-fast` | RTX 5080 (14B Q5_K_M) | 0.16s | 73.9 | **100%** (20.7–100.0%) [1/1] | **100%** (20.7–100.0%) [1/1] | 1.0 | 0 |
| `lua-01-addon-core` | `vibe-deep` | M2 Pro (30B MLX MoE) | 0.47s | 48.3 | **100%** (20.7–100.0%) [1/1] | **100%** (20.7–100.0%) [1/1] | 1.0 | 0 |
