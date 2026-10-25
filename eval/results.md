# Sovereign AI Gateway Model Evaluation Report (v3 - Adversarial)
**Run Date:** 2026-10-25 10:23:58  
**Sample Size:** N = 220 iterations per task at fixed low temperature (0.1).  
**Methodology:** 3-Tier Verification (Syntax $\rightarrow$ Vet/Lint $\rightarrow$ Behavior/Race Test) with Pre-flight Golden & Negative Controls. Multi-turn compiler feedback up to 3 turns.

## Summary Metrics by Task (Unpooled)

| Task ID | Model Tier | Hardware Node | Median TTFT | Decode tok/s | Zero-Shot pass@1 [95% CI] | Feedback (pass $\le$ 3 turns) [95% CI] | Median Turns | Disqualified Fallbacks |
| :--- | :--- | :--- | :---: | :---: | :---: | :---: | :---: | :---:|
| `go-01-worker-pool` | `vibe-fast` | RTX 5080 (14B Q5_K_M) | 0.08s | 73.5 | **44%** (37.5–50.8%) [93/211] | **78%** (72.2–83.2%) [165/211] | 1.0 | 9 |
| `go-01-worker-pool` | `vibe-deep` | M2 Pro (30B MLX MoE) | 0.54s | 48.6 | **60%** (53.4–66.2%) [132/220] | **92%** (87.4–94.8%) [202/220] | 1.0 | 0 |
| `lua-01-addon-core` | `vibe-fast` | RTX 5080 (14B Q5_K_M) | 0.04s | 73.9 | **100%** (98.3–100.0%) [218/218] | **100%** (98.3–100.0%) [218/218] | 1.0 | 2 |
| `lua-01-addon-core` | `vibe-deep` | M2 Pro (30B MLX MoE) | 0.17s | 50.7 | **100%** (98.3–100.0%) [220/220] | **100%** (98.3–100.0%) [220/220] | 1.0 | 0 |
