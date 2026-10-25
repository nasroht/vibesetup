# Sovereign AI Gateway Model Evaluation Report (v3 - Adversarial)
**Run Date:** 2026-10-25 09:03:12  
**Sample Size:** N = 35 iterations per task at fixed low temperature (0.1).  
**Methodology:** 3-Tier Verification (Syntax $\rightarrow$ Vet/Lint $\rightarrow$ Behavior/Race Test) with Pre-flight Golden & Negative Controls. Multi-turn compiler feedback up to 3 turns.

## Summary Metrics by Task (Unpooled)

| Task ID | Model Tier | Hardware Node | Median TTFT | Decode tok/s | Zero-Shot pass@1 [95% CI] | Feedback (pass $\le$ 3 turns) [95% CI] | Median Turns | Disqualified Fallbacks |
| :--- | :--- | :--- | :---: | :---: | :---: | :---: | :---: | :---:|
| `go-01-worker-pool` | `vibe-fast` | RTX 5080 (14B Q5_K_M) | 0.08s | 73.4 | **35%** (21.5–52.1%) [12/34] | **59%** (42.2–73.6%) [20/34] | 1.0 | 1 |
| `go-01-worker-pool` | `vibe-deep` | M2 Pro (30B MLX MoE) | 0.61s | 45.7 | **63%** (46.3–76.8%) [22/35] | **86%** (70.6–93.7%) [30/35] | 1.0 | 0 |
| `lua-01-addon-core` | `vibe-fast` | RTX 5080 (14B Q5_K_M) | 0.05s | 71.9 | **100%** (90.1–100.0%) [35/35] | **100%** (90.1–100.0%) [35/35] | 1.0 | 0 |
| `lua-01-addon-core` | `vibe-deep` | M2 Pro (30B MLX MoE) | 0.16s | 47.8 | **100%** (90.1–100.0%) [35/35] | **100%** (90.1–100.0%) [35/35] | 1.0 | 0 |
