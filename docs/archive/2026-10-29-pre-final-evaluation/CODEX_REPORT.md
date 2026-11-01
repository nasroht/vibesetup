# VibeSetup — production architecture acceptance handoff

Date: 2026-10-29. Detailed verdict/evidence: `ARCHITECTURE_ACCEPTANCE.md`. Previous model measurements remain in `overnight/RESULTS.md`; final replacement plan remains `FINAL_EVALUATION_PLAN.md`.

## 1. Executive summary

**Production architecture acceptance: NO-GO.** Installed clients can perform native tool/history/streaming workflows through the real production gateway when explicitly guarded against fallback. That narrower success does not establish that ordinary requests cannot silently substitute models, that Mac shared-client state matches disk configuration, that dispatcher swaps protect active inference, or that the MCP bridge carries conversations.

This phase performed bounded inspection, guarded canaries and offline deployed-code tests, not another model benchmark. All earlier 228 cases and the dependent continuation are preserved. No replacement download, BigBang unload, dispatcher pause, service restart, live concurrency stress or security deployment occurred. Model-quality evaluation was not started: the required Mac exclusive/paused isolation state has not been established.

## 2. Verified findings

**Actual production path.** Both disk clients default to `litellm/vibe-fast`, using the Mac gateway on port4000. Fast routes to Windows LM Studio1234/Qwen3-14B Q4_K_M and intentionally bypasses the dispatcher. Deep routes through Mac dispatcher1235 to LM Studio1234/Qwen3-Coder-30B MLX4bit. Authenticated production `/model/info` confirmed one local deployment per alias and concrete upstream mappings. Explicit cloud aliases and MCP prompt delegation are separate paths. Sources: `overnight/architecture_acceptance/production-routing.json:1`, `runtime-model-info.json:1`.

**Installed configuration mismatch.** Windows2.1.4 disk entries declare24,576context/4096output. Mac2.1.3 disk entries omit those limits. More significantly, the Mac shared OpenCode server reported a prior diagnostic provider pointing directly to its local backend, while the disk configuration points to LiteLLM. PID30328 was observed as `opencode serve`. Repeated inspection showed the mismatch without inspecting-process configuration overrides. Earlier diagnostic state appears cached; exact process creation provenance is unproven. No global file changed or daemon restart was attempted. See `mac-client.json:1`, `mac-disk-config.json:1`, `mac-client-server-state.json:1`.

**Guarded installed-client tests.** Both installed executables used their real disk provider/package/limits/permissions in fresh standalone instances. Process-local overrides routed transport through owned loopback proxies, disabled MCP delegation for those processes and restricted provider use. The proxies forwarded to production LiteLLM with explicit fallback refusal and empty fallback lists on every request. Global defaults and permission files were untouched; before/after hashes agree on both hosts.

Canaries required reading an unknown file value and preserving it with an earlier user nonce across tool feedback and another user turn. Mac fast/deep and Windows deep exercised native reads. Windows fast initially skipped the required read; portable required-tool mode subsequently worked. This distinguishes tool-selection variability from unsupported native serialization. Evidence: `guarded-windows-client.json:1`, `guarded-fast-required.json:1`, `guarded-mac-client.json:1`.

Eighteen successful main/auxiliary streams contained terminal finish reasons and `[DONE]`; all deployment IDs matched runtime metadata and reported zero attempted fallbacks. These are actual response/tool/history observations, not deductions from HTTP200. Strict JSON formatting was inconsistent; that is a response-quality outcome. A named-function tool-choice variant returned HTTP400, and its client exit cancelled an auxiliary stream; the upstream cause is unverified. It is not a failed ordinary-stream acceptance result.

**Token limits.** Captured Windows main requests passed `max_completion_tokens=4096`; Mac main requests passed32000 despite the backend's24,576 loaded context. Auxiliary title requests omitted output-cap fields. Offline installed-provider serialization preserved history/tools/caps and forwarded `max_input_tokens=24576`; the deployed dispatcher likewise preserved them. This does not establish that the extra input field enforces or resizes runtime context, especially with gateway pre-call checks disabled.

Two bounded live requests through production fast/deep routes explicitly requested seven output tokens and terminated with length plus `[DONE]`, reporting7and6tokens. Both respected the upper bound. The generic helper's `incomplete_or_fallback:length` label is expected truncation here, not fallback. Near-context generation/compaction was not tested. Evidence: `token-cap.json:1`, `litellm-forwarding.json:1`, `dispatcher-forwarding.json:1`.

**Fallback guarantee fails.** Production configuration permits fast→deep→cloud and deep→cloud, including context-window fallbacks. The installed Router was exercised separately with sockets forbidden and model attempts mocked: a positive control substituted; explicit per-request controls prevented ordinary/context-error substitution. No paid cloud inference or deliberate live production failure was invoked. Guarded success does not prove normal unguarded locality. Response model strings remain aliases; our diagnostic monitor used deployment headers. Normal client UI exposure of fallback provenance remains unverified.

Production research also pools local BigBang and Gemini under one alias: disabling cross-group fallbacks does not prevent within-group cloud selection. Guarded canaries allowed only the verified single-local fast/deep groups. Never evaluate BigBang through that research alias.

**Dispatcher swap protection fails offline.** The deployed dispatcher hash matches `templates/mac-model-dispatcher.py`. Its readiness helper releases `swap_lock` before streaming. An offline overlap reproduction using the actual function mocked an unload while another simulated stream remained active. No real model process was touched. See `dispatcher-lock.json:1`; locations `templates/mac-model-dispatcher.py:93` and `:142`. Deliberate same-model concurrency, queue capacity and live swap interruption remain untested.

**MCP requirement fails.** Both installed bridges accept prompt/model/system and construct a fresh conversation. Supplied history, tool definitions, tool choice and output caps are dropped; tool-call responses become textNone; a fingerprint or requested alias is mislabeled as backend identity. These failures were reproduced with in-memory HTTP responses only (`mcp-contract.json:1`). Basic stateless text delegation is a narrower capability, not a native conversational relay.

## 3. Unverified hypotheses

The cached Mac server may explain ordinary-client routing differences, but no unsafe ordinary-session inference was sent to establish consequences. Mac swap usage increased relative to earlier measurements; background activity, cached prefill or other causes were not isolated. Named-tool-choice HTTP400 origin is unknown. Long-context enforcement, interrupted-stream recovery, live concurrent swapping and race safety remain untested. Do not infer model-quality failures from these architectural gaps.

## 4. Security findings

Global fallback policy does not guarantee local-only processing, including secondary MCP delegation. Client egress controls alone cannot constrain server-side fallback. Guarded canaries used local deployment IDs and zero-fallback headers; cloud targets in offline tests were mocks with network forbidden.

No firewall, Tailscale, SSH, identity, ACL or image binding changed; no Open WebUI command action ran. Prior image API LAN/SYSTEM risks remain separate unresolved findings, not revalidated exposure measurements. The reviewed four-file security deployment remains independently pending in `APPROVALS_TOMORROW.md` and `overnight/phase3a-readiness.md:49`.

## 5. Changes made

The sole production-source change is **repository-only** `templates/litellm-mcp.py:187`: distinguish requested alias/response model, mark actual backend unverified and reject unsupported non-text tool responses instead of presentingNoneas success. It does not add history/tools support and was not deployed. Existing unrelated changes were preserved.

Added dedicated acceptance inspectors, guarded transport canaries and offline fixtures under `overnight/architecture_acceptance/`, plus the requested acceptance document and handoff/checkpoint/approval notes. These helpers are diagnostic artifacts, not a new production service. Owned proxies closed; disposable fixture records remain for review.

## 6. Tests performed

Two MCP regression tests initially failed, then passed after the small source fix: `python -B -m unittest discover -s overnight/architecture_acceptance -p test_mcp_attribution.py -v`. Installed Router/provider, deployed dispatcher and deployed MCP fixtures produced the observations above with network/model actions mocked. One forwarding fixture initially lacked a fake request attribute; its correction passed. A summary aggregation error was corrected without repeating inference.

Scoped `git diff --check -- templates/litellm-mcp.py` passed with a line-ending warning. SHA-256 checks confirmed20protected historical benchmark/client artifacts unchanged. Final restoration-only checks at08:21UTC found original models idle/queuezero at24k/one slot, embeddings resident, endpoints healthy, SSHbothdirections and old temporary gateway closed. Mac swap1359.38MiB; Windows GPU13831MiBused/2147free. Health is not architecture acceptance evidence.

## 7. Outstanding issues

Normal local-only/provenance policy; Mac daemon/disk alignment and limits; dispatcher stream leases; helper output caps; MCP conversation semantics; untested failure/concurrency behavior. Deployed bridges still contain the old behavior. No final model task, replacement download or BigBang fit swap was run.

## 8. Recommended next steps

First establish explicit local-only request behavior and observable backend identity. Reconcile Mac client settings with a scoped approved daemon reinitialization; add only reviewed limits. Hold dispatcher model leases through stream completion and prove cancellation/recovery behavior offline before authorized live tests. Keep prompt-only MCP delegation out of coding-agent evaluation unless a versioned conversational API is actually implemented.

## 9. Decisions requiring approval

Model-quality testing is separable only through pinned direct backends, fixed native tools/caps, a quiet exclusive window and an approved dispatcher pause preventing other requests from swapping the Mac model. Direct URLs alone are insufficient. That state is not established, and `agents.md` requires approval for LaunchAgent/service changes. Review `ARCHITECTURE_ACCEPTANCE.md` and the updated approval queue before activating `FINAL_EVALUATION_PLAN.md`. Production fixes and the image security deployment are separate scopes.
