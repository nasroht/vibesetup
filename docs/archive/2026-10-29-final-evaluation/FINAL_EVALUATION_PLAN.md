# Final local coding evaluation — proposed, NOT authorized to execute

Date: 2026-10-29. Answer whether maintaining a coding model on each machine buys useful work. Preserve all **228 scored cases and the dependent continuation**; none will be repeated. No swap, inference, download, test fixture implementation or deployment has been performed for this plan.

## 1. Small comparison pool and downloads

| Machine | Existing comparator(s) | Single additional candidate | Selection rationale / uncertainty |
|---|---|---|---|
| Windows RTX 5080, 16 GB VRAM | Qwen3-14B Q4_K_M | **Qwen3.8-27B, GGUF UD-IQ3_S (~3-bit)**, `unsloth/Qwen3.8-27B-GGUF` | Newer coding-oriented dense model; 12.04 GB weights plausibly leave room for runtime and 24k context. Three-bit quality loss and dense-model latency are real risks, not verified advantages. |
| Mac M2 Pro, 32 GB | Qwen3-Coder-30B MLX 4-bit; cached BigBang Q4_K_S if fit passes | **Qwen3.8-27B, MLX 4-bit**, `lmstudio-community/Qwen3.8-27B-MLX-4bit` | 16.08 GB complete repository, slightly smaller than incumbent weights, with more memory margin than a 35B replacement. Choose quality/headroom over MoE throughput; dense inference may be slower. |

These are the most promising **targeted candidates**, not a claim that they are the best models on the market. The [original publisher](https://huggingface.co/Qwen/Qwen3.8-27B) reports improved coding-agent results, but at much larger contexts and different scaffolds. Those scores do not establish performance for these quantizations or hardware. Original and selected conversion repositories are Apache-2.0 and publicly accessible. The inspected older 35B MLX alternative uses more memory; it is not another download in this plan.

**Pin before transfer; never download the entire multi-quant GGUF repository:**

- [Windows revision](https://huggingface.co/unsloth/Qwen3.8-27B-GGUF/tree/4ca720788d1e01f1bff70c033e0d0028fd02e502): `4ca720788d1e01f1bff70c033e0d0028fd02e502`; only `Qwen3.8-27B-UD-IQ3_S.gguf`, **12,040,883,104 bytes**; SHA-256 `d847e2c1e4aa276e4b7b8e9ad7628050e61e165d49ab995407bc36677a6f3864`.
- [Mac revision](https://huggingface.co/lmstudio-community/Qwen3.8-27B-MLX-4bit/tree/6067b15cf581666a4aecf6af3afaba4bb5efc20c): `6067b15cf581666a4aecf6af3afaba4bb5efc20c`; complete model/tokenizer configuration and three safetensors shards, **16,081,501,977 bytes** total. Shard SHA-256 values, in filename order: `471a9a81b54dddbfef43e8a71960ca24ad3c727891c6b0750a9db9a214aab504`, `e7474b8f968f4078dfd4889925961c5b0da9939219b614dba08eb63c46590de7`, `1038989bed1346ecdb541a45c078df2aae99a9509f35bfd51e7a04802a5d8402`.

Approximately **28.12 GB new transfer**, bringing the original mission to three new variants / approximately 35.48 GB, within its three-variant/100 GB ceiling. Fresh execution approval is still required. Allow approximately 24.1 GB additional Windows disk for download plus import copy, and 32.2 GB peak Mac staging space. Keep free space above max(100 GB, 20% of each volume) after staging. Verify every weight hash and revision-pinned metadata; no repository code, installers, vision projector download on Windows, or automatic runtime upgrade. Stop on unsupported engine/chat template; seek separate approval rather than installing software.

## 2. BigBang: controlled fit test and restoration

**Known:** cached weights 21,964,644,928 bytes, runtime architecture `qwen35moe`; do not rely on inventory's “dense” label. The 24,576-context estimate was 21.88 GiB and rejected **while the incumbent remained loaded**. Fit after unload is unknown (`overnight/results/mac-cached-fit.json`).

After approval, reserve an exclusive Mac inference window:

1. Journal actual model IDs/keys/quantization/context/parallelism, embeddings, dispatcher job/plist state, memory pressure/swap and endpoint health. Confirm incumbent idle, queue zero, and all clients quiesced. Freeze research/image automation too; no production gateway inference or cloud fallback.
2. Pause only the verified, originally running **user dispatcher LaunchAgent** after requests drain. Its KeepAlive and request-driven/OOM reload paths could otherwise undo a manual swap (`templates/mac-model-dispatcher.py:96,228`). Proposed pause: `launchctl bootout "gui/$(id -u)/com.vibesetup.model-dispatcher"`, only after verifying that exact registered job. Restore its captured plist with `launchctl bootstrap "gui/$(id -u)" "$saved_plist"` only if originally running. Use a reviewed Mac-local supervisor with `try/finally`, persistent journal and bounded subprocesses. No sudo, process-name kills, firewall or SSH changes. If other reloaders cannot be excluded, do not unload.
3. Preserve Nomic embeddings. Run the following **proposed commands on Mac**, checking each result/residency before proceeding:

```sh
"$HOME/.lmstudio/bin/lms" unload qwen3-coder-30b-a3b-instruct-mlx
"$HOME/.lmstudio/bin/lms" load endless-frontier_bigbang-v1 --estimate-only --context-length 24576 --gpu max --parallel 1 -y
# ONLY if post-unload guardrails accept and conservative headroom is >=4 GiB:
"$HOME/.lmstudio/bin/lms" load endless-frontier_bigbang-v1 --identifier final-bigbang --context-length 24576 --gpu max --parallel 1 -y
```

4. Wait up to 60 seconds for unloading to release memory; never use `purge`, change wired limits or disable guardrails. A zero CLI exit code alone does not mean its estimate approved loading. After a successful load, use one bounded text/tool canary and memory sampling. Require actual 24k/one-slot settings, normal memory pressure, and no sustained swap increase above 512 MiB versus the pre-swap baseline. Otherwise unload this exact candidate and restore. One 16k estimate may classify reduced-context fit, but does not qualify it for the matched 24k comparison.
5. **Restore on success, rejection, timeout or exception:** unload only an owned candidate when inference has drained, then:

```sh
"$HOME/.lmstudio/bin/lms" load qwen3-coder-30b-a3b-instruct-mlx --identifier qwen3-coder-30b-a3b-instruct-mlx --context-length 24576 --gpu max --parallel 1 -y
```

Verify MLX 4-bit/24k/one slot plus embeddings, backend health, then restore the dispatcher only if it was running beforehand and verify both SSH directions. At most two bounded recovery attempts; then stop modifying that host and report. Record recovery instructions **before unload** so another session can restore after a hard interruption; `finally` cannot guarantee recovery after a host/process crash. Stop further swaps if baseline recovery fails. Never restore unrelated tasks or touch image security configuration.

Apply equivalent journaling to Windows; restore installed model key `qwen/qwen3-14b`, identifier `qwen3-14b`, Q4_K_M/24k/one slot. Require full GPU offload and at least 1 GiB VRAM headroom after representative prefill. No CPU-offload workaround to win this comparison.

## 3. Two actual-project tasks

Use **VibeSetup itself**, not another toy package. Capture the current dirty working tree by an explicit source-file allowlist and hashes, without commit/checkout/hooks; create independent disposable copies per run. No secrets, live configurations, home directories or `.git` hooks enter a fixture. Both tasks start from the same frozen baseline, independently.

**A — Multi-file feature: safe renderer output directory.** Add `--output-dir` to `scripts/render_configs.py:832`; preserve default behavior, route every generated artifact to that directory, and reject combinations with `--deploy` or `--sync-mesh` before side effects. Update project documentation and add tests. This spans real argument handling, renderer functions, tests and usage documentation. Frozen acceptance tests verify nested output paths, all expected artifacts, integer context/output limits, default compatibility, rejected operational combinations, and unchanged source/home sentinels. Use controlled inventory inputs so task B is not an accidental dependency.

**B — Iterative debugging: dependency-free inventory parsing.** Reproduce the fallback at `scripts/render_configs.py:23` retaining an inline comment in `context_length: 24576 # ...`. Provide the symptom and first failing assertion, not a solution. Fix numeric/comment handling while preserving quoted `#`, URL fragments, escaped quotes, nested dictionaries and booleans. Force the no-PyYAML import branch without uninstalling packages. This is a constructed regression grounded in actual source/inventory, **not a claimed production incident**. Give normal compiler/test feedback; frozen holdouts catch naive splitting and unrelated regressions.

Before model runs, author immutable acceptance tests and reference patches: original fails the new checks, reference passes. Models may add tests but cannot edit the acceptance oracle. Permit only read/search/write tools inside the copy and a fixed offline test runner; no raw shell, deploy, sync, network, package installation or user actions. Review generated diffs/static safety before executing Python; mock operational entrypoints and route writes to fixture paths. If execution cannot be safely contained, block the run rather than execute against the real project. Neither task is implemented or tested yet.

## 4. Fair, bounded comparison

Five eligible deployment variants × two tasks × two fresh repetitions = **20 scored runs maximum**; 16 if BigBang fails fit. Do not retest Qwen2.5 or the previously tried Qwen3.5-9B. Use fixed shuffled/counterbalanced model order within each host and fresh copies/conversations. Same native-tool scaffold and Windows test executor for all backends; reach Mac inference over existing SSH, direct backend only. No route sweep or production gateway calls.

Use 24,576 context, parallel=1, temperature=0.2, 6,144 output tokens/request, input/history ceiling 16k tokens, 180-second request cap and **six-minute task cap**. Allow 12 working turns plus two reserved validation/report turns, identically for everyone. Always run the final immutable oracle even when an agent stops early: report **code correctness** and **agent-completed validation** separately. No human hints; automated fixed reminders/test output are counted. No post-hoc mode hunting or score rewriting.

Pre-register practical presets: Windows incumbent/candidate thinking off; Mac incumbent native instruct, BigBang native thinking, new Qwen3.8 low-effort thinking. Disable preserved hidden-reasoning history where supported. Same elapsed/turn/context/output caps apply; count reasoning against the output budget. This compares deployable stacks, not architecture or quantization in isolation. Verify effective template/usage settings; do not assume one API parameter works across engines. The [publisher documents thinking control](https://huggingface.co/Qwen/Qwen3.8-27B). Unsupported mode/tool parsing is an integration failure; output exhaustion is a budget failure. No silent fallback or post-hoc preset changes.

Record final/oracle correctness, regressions, false success claims, tool envelope validity/selection, test calls, assistant turns, automated and human interventions, elapsed-to-tested-patch, total wall time, visible TTFT, generation rates with reasoning tokens separated, memory/swap, load/restore time and operator minutes. Report individual timings/median; four runs/model do not justify meaningful p95 or statistical superiority claims. Finalists get only one actual-client tool canary per host; promotion remains a separate decision.

## 5. Pre-registered usefulness and maintenance decision

- **KEEP for supervised coding:** at least 3/4 complete passes, at least one in each task, no human hints/false-green claim/security violation; median successful time <=4 minutes on Windows or <=6 on Mac; two clean load/restore cycles, no custom runtime patch, <=10 minutes hands-on setup/recovery per host. For the *fast* role specifically, debugging median must also be <=90 seconds. Four trials never authorize unattended defaults.
- **REPLACE incumbent:** candidate meets KEEP and gains at least two passes out of four, or ties at >=3/4 while reducing median successful elapsed time by >=30%, without increased intervention or maintenance burden. Otherwise prefer the simpler incumbent/narrow-use setup; an apparent one-pass advantage is inconclusive.
- **RETIRE the maintained coding role:** no eligible model meets KEEP, or useful successes require repeated human repair, memory pressure, engine workarounds or disproportionate operator attention. Retain already proven small-edit use only as an explicitly optional convenience. Do not delete weights or remove research/media services. Fit rejection retires that deployment candidate from this comparison, not its base model universally.

## 6. Time, downtime and approval

Expected **2–3 hours**, upper budget approximately **3.5 hours**, including 30–45 minutes fixture preparation/preflight, 5–20 minutes transfer plus hashing, fit/loading, 20 bounded runs and recovery. Healthy downloads may checkpoint/resume rather than be killed to meet an arbitrary deadline. Reserve 25 minutes for restoration; start no new run without recovery time remaining.

Plan for up to **60 minutes Windows inference unavailability** and **90 minutes Mac inference/gateway-model unavailability**, in separate host windows; actual duration depends on task completion. Dispatcher pause is Mac-only; embeddings stay resident. Downloads and fixture preparation precede downtime. SSH/Tailscale and image/WebUI processes stay untouched, though image/GPU jobs must be quiescent to protect comparisons.

**Approval required before any execution:** this exact fixture/test plan, the two pinned downloads, exclusive host windows, temporary model unload/load, Mac dispatcher pause/restoration and owned loopback-only forwarding if needed. Runtime/package installation, guardrail relaxation, persistent alias/default changes, firewall/Tailscale/SSH changes and security deployment are excluded. Keep the four-file image perimeter deployment as its own unchecked item in `APPROVALS_TOMORROW.md`. Save manifests, raw evidence and milestone checkpoints under a new `overnight/final-evaluation/` prefix; never overwrite earlier trials.

## Production acceptance gate — 2026-10-29

ARCHITECTURE_ACCEPTANCE.md records NO-GO for the ordinary production path. Guarded native canaries on both installed clients work, but implicit fallback, MCP conversation forwarding, Mac daemon/disk alignment and dispatcher swap safety fail requirements. Research pools cloud and local models, so disable_fallbacks alone is insufficient for that alias.

A model-quality-only execution must bypass production LiteLLM/MCP/sharedclient state entirely, use pinned direct LMStudio identifiers and explicit limits, verify loaded model/quant/context before and after each case, and actually establish the quiet/dispatcher-paused window described above. Direct URLs alone do not prevent another dispatcher request from unloading the Mac model. Abort/classify any residency change as architectural interference rather than model failure. These conditions were NOT established during acceptance; do not mistake a proposed isolation procedure for production acceptance or execution approval. No final evaluation case/download/BigBang unload has started.
