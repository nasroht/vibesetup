# VibeSetup — final evaluation and documentation handoff

Date: 2026-10-29. Scope: the explicitly approved final evaluation and reversible documentation consolidation. The bounded evaluation and restoration are finished; final checkpoint records mission completion after handoff validation. Production architecture/security remediation remains outstanding.

## Executive summary

Both revision-pinned Qwen3.8 downloads passed integrity verification. All20authorized attempts finished:16primary comparison cases plus four BigBang attempts excluded because of a reproduced harness defect. No primary case produced a passing patch. Recommend **RETIRE the maintained coding-agent role on both hosts under these budgets**, retaining previously demonstrated narrow supervised utility as optional. No candidate justifies REPLACE. This is an operational recommendation for the tested stack, not proof that these are the globally best or worst base models.

Both machines are restored. No production alias, firewall, Tailscale, SSH, identity or runtime package changed. No image security deployment occurred. Earlier228cases and their continuation remain preserved. Authoritative entry points are README.md, ARCHITECTURE.md, OPERATIONS.md and STATUS.md.

## Verified findings

The fixed tasks used isolated copies of the actual renderer: output-directory support across code/documentation/tests, and dependency-free YAML comment parsing. Frozen original/reference controls respectively fail/pass the intended requirements. Source, oracle and controls are preserved under `overnight/final-evaluation/fixtures/manifest.json:1` and `fixtures/controls.json:1`; execution isolation/review is in `oracle.py:16` and `prepare_fixtures.py:12` in that directory. Task solutions never modified production renderer files.

| Deployment | Complete passes | Median failed-attempt duration | Decision |
|---|---:|---:|---|
| Windows Qwen3-14B Q4_K_M | 0/4 | 10.2s | RETIRE maintained coding-agent role |
| Mac Qwen3-Coder-30B MLX4bit | 0/4 | 145.3s | RETIRE that role; protocol caveats below |
| Mac Qwen3.8-27B MLX4bit | 0/4 | 360.9s | No qualifying replacement |
| Mac BigBang Q4_K_S, corrected counting | 0/4 | 51.8s | No qualifying coding replacement |
| Windows Qwen3.8-27B IQ3_S | Not scored | Not applicable | Excluded by conservative resource gate |

These durations are not successful-work speed comparisons. Successful medians do not exist. Raw cases, token usage, tool errors, turns and oracle results are immutable under `overnight/final-evaluation/runs/`; derived comparisons are in `analysis.json:1` there. No human hints were supplied during cases. Automated feedback/reminders and harness repairs are separately recorded; operator hands-on minutes were not instrumented.

Windows post-unload free VRAM was14742MiB, approximately14.396GiB, below the14.55GiB full-offload estimate before reserving the required1GiB headroom. The candidate was not loaded; actual inference speed/full offload remains untested. Evidence: `windows-journal.json:1` and `windows-eligibility.json:1` in the evidence directory.

BigBang initially missed its conservative4GiB margin. Following full60-second release grace in later controlled windows, available memory was27.52/27.37GiB against a21.88GiB estimate. It loaded at24576context/parallel1 without guardrail overrides, passed native tool/result canaries, and completed two load/restore cycles. Loads took16.65s and11.12s including supervision overhead. Corrected cases stopped before a next16660–16662-token prompt; transmitted prompts reached15395–15432tokens. Native counts matched every reported backend prompt count exactly. The agent used reading/listing tools without reaching an editing/testing patch. See `mac-eligibility-4.json:1`, `mac-eligibility-5.json:1` and corrected repetitions2/3.

Mac Qwen3.8 loaded in approximately8.92s and passed tool canaries. Three cases hit request/task timeouts; one hit history limits. Sampled memory pressure remained normal and swap decreased. The incumbent Mac batch triggered a memory/swap guard after its final case and recovered automatically. Do not equate these observations with continuous peak-memory measurements.

## Protocol limitations and hypotheses

Three original cases sent one over16k request apiece: Mac incumbent A0/A1 and Qwen3.8 B0. Their oversized responses were discarded. Saved payloads also shared mutable history; deterministic prefixes were reconstructed separately in `derived-request-traces.json`, preserving originals. A subsequent byte-based precheck stopped four initial BigBang cases prematurely; they are excluded from quality judgment.

The remaining four attempts were registered before execution in `repair-registration.json:1`, using the same frozen tasks, preset and limits with native formatting/tokenization. No old score was replaced, and the20-attempt ceiling was respected. Counter validation uses the installed runtime and existing environment, consistent with [LM Studio's documented counting method](https://github.com/lmstudio-ai/docs/blob/main/1_python/4_tokenization/index.md). No SDK installation occurred. Relevant implementation: `runner.py:29` and `runner.py:82` in the evidence directory.

Blocked model order, four primary trials/model, those defects and differing runtime/quantization prevent a clean universal capability ranking. Reading strategy, tool familiarity, context management and the chosen scaffold may explain failures; their individual causal effects remain unverified. No preset hunting or broad benchmark restart was performed.

## Security and restoration

Evaluation used pinned direct loopback LM Studio endpoints, bypassing production LiteLLM, MCP and shared-client state. Response identifiers and residency/context/parallelism were checked. No paid cloud inference occurred. The dispatcher was paused only through its exact user LaunchAgent; original plist hashes, embeddings and rollback commands were journaled before swaps. Future supervisor retries are globally capped at two (`mac_supervisor.py:29`).

Windows window duration was102.23s; controlled Mac pauses totaled approximately42minutes, within the respective60/90-minute approvals. Journals show restoration before the deadlines. At11:43UTC both incumbents were idle at24576/parallel1, embeddings remained loaded, the original dispatcher job ran, both SSH directions succeeded, and backend/gateway/dispatcher/image/WebUI health returned200. No temporary4001listener remained. Evidence: `overnight/final-evaluation/restoration-health.json:2`. Health is not architecture acceptance.

Prior verified Windows image8801unauthenticated LAN/SYSTEM exposure and Open WebUI SYSTEM/firewall concerns remain unresolved; this phase did not re-audit their perimeter. Tailscale/SSH availability does not prove LAN isolation. Production fallback, dispatcher leases, MCP forwarding and client/output-limit defects remain NO-GO (`ARCHITECTURE_ACCEPTANCE.md:50`). Image deployment stays separately unapproved (`overnight/phase3a-readiness.md:47`).

## Changes and tests

Updated README, ARCHITECTURE, OPERATIONS, STATUS, approval queue, checkpoint and incremental results. Added only evaluation fixtures/controllers/tests/manifests/evidence under `overnight/final-evaluation/`. Downloaded approved weights; preserved all existing weights. Historical README/report/queue bytes are archived, with hashes saved before copies in `documentation/move-manifest.json:1`. Stable plans, acceptance/results/runbooks and all AGENTS paths were retained.

Passed: five offline runner tests (`python -B overnight/final-evaluation/test_runner.py`); frozen reference controls; pinned download/import hashes; deterministic trace reconstruction; restoration health; active-link/protected-file/archive validation (`validate_docs.py`). Initial fixture preparation controls and revised mock tests failed before correction; the first dispatcher pause check raced shutdown and recovered before any model unload. `harness-notes.json:1` preserves these failures. Unsupported CLI JSON options and shell quoting/globbing mistakes were corrected without runtime effects.

No finalist met the quality gate, so finalist installed-client canaries were **not run**. No live security deployment, destructive concurrency test, original228-case rerun, commit, synchronization or Git hook ran.

## Outstanding issues and next decisions

1. Accept or decline the scoped coding-role retirement recommendation. Production settings remain unchanged pending a decision.
2. Prioritize a small fail-closed local-routing/provenance change and dispatcher inference lease, with offline tests and separate deployment review. Preserve intentional cloud aliases.
3. Review the prepared image perimeter procedure independently; do not conflate it with model decisions.
4. Any further quality study needs a fresh bounded scope: the authorized20attempts are exhausted. Prefer one context-aware real workflow, not another broad suite. Unattended coding, research/media quality and absolute market superiority remain unproven.

Use `overnight/CHECKPOINT.md` for resume state. No benchmark, model download or recovery operation remains active.
