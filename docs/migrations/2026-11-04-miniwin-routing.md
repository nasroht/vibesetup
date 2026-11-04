> **Historical repository-preparation receipt.** The later user-authorized rollout supersedes the pending-runtime statements below. See [deployment evidence](2026-11-04-miniwin-routing-deployment.md).

# miniwin routing migration ? 4 November 2026

Repository implementation is prepared on `codex/miniwin-routing-migration`. It is not live rollout acceptance. The user approved convenience-first managed fallback and selected subscription-backed Sol Medium before Gemini Flash. No service, credential, installed client configuration or model was changed; no inference requests, commits or deployment ran.

## Routing and implementation

The canonical registry is `config/gateway/litellm-config-miniwin.yaml`. The renderer mirrors it to the two gateway templates, the generic gateway file and the LiteLLM adapter; regeneration no longer reconstructs a Mac gateway. The miniwin profile advertises the gateway; the Mac profile is client-only, and the renderer no longer installs Mac model-serving services or LaunchAgents.

| Alias | Intended backend / fallback |
| --- | --- |
| `vibe-fast`, `gpt-4o`, `gpt-4o-mini` | Local Qwen -> Sol Medium -> Gemini Flash -> Gemini Argon |
| `gpt-sol-developer` | Subscription Sol Medium -> Gemini Flash -> Gemini Argon |
| `gpt-sol-architect` | Subscription Sol High -> Sol Medium -> Gemini Flash -> Gemini Argon |
| `gemini-developer` | Gemini Flash -> Gemini Argon |
| `gemini-architect` | Gemini Argon; terminal |
| `vibe-research` | Standard Sonar via existing OpenRouter environment credential |

Existing miniwin embedding, Astra and compatibility aliases are retained. Fallback chains are acyclic: Flash/Argon no longer route back to Sol. Research has no ordinary model fallback; clients calling its alias directly receive Sonar only. Templates retain their existing credential placeholders; suitable authentication and Tailscale binding have not been accepted for deployment. The existing LiteLLM budget value is preserved and does not establish the separate OpenRouter key-limit enforcement.

OpenCode, Continue, AIChat and mods templates all use miniwin's profile Tailscale address (`100.96.121.73:4000`). Independent wrapper, image-prompt, WebUI, launcher, GUI and helper references now point to miniwin. Non-research defaults remain `vibe-fast`. Policy templates and project rules reflect the approved fallback order. The guard observer only describes configured fallback; it does not certify routing.

Codex templates retain Responses API and environment-key authentication and use separate optional profile files. Installed Codex version, Responses compatibility, platform-specific MCP paths and each native client remain unverified. Native Antigravity authentication was not changed. See the [official configuration reference](https://learn.chatgpt.com/docs/config-file/config-reference).

## Research workflow

New code lives in `cmd/vibe-research` and `internal/research`; the existing Python wrapper temporarily delegates research to the Go command. Both wrapper copies are synchronized. The `.opencode/agents/research.md` profile explains the workflow and the difference between direct Sonar access and orchestration.

The Go command calls Sonar once. On request failure, empty content, missing source URLs, or an explicitly supplied quality concern, it invokes the existing local MCP bridge's `tavily_search` with `search_depth=basic`, then sends retained evidence to `gpt-sol-architect`. No Tavily call is made on a successful sourced Sonar result. Both model requests disable gateway fallbacks so the required search step and Sol High route cannot silently become ordinary model fallback. This request option still requires verification against the installed LiteLLM version; see [LiteLLM fallback documentation](https://docs.litellm.ai/docs/proxy/reliability). The backend is [standard Sonar](https://openrouter.ai/perplexity/sonar).

The default Tavily tool behavior remains unchanged pending retrieval-quality acceptance; only this routine workflow explicitly requests basic search. The Go command retains source URLs, reported backend, UTC observation time and usage where returned. URLs are checked for syntax, not fetched or corroborated. The policy requests dated sources and distinguishes facts, community opinions and speculation; humans/agents must check important cited content. The explicit quality fallback is available when these checks find an inadequate result.

Build for the target OS and stage the binary only during the scoped rollout. Repository build used `go build -o .worktrees/vibe-research.exe ./cmd/vibe-research`. On each client, set `VIBE_GATEWAY_KEY` or `LITELLM_API_KEY` securely; the command never accepts a key on its command line. Optional settings are `VIBE_GATEWAY_URL`, `VIBE_TAVILY_MCP_PATH` and `VIBE_MCP_PYTHON`; the wrapper supports `VIBE_RESEARCH_EXE`. No credentials are included in this report.

Examples after installation:

```text
vibe-research "Research the latest library release; separate changelog facts from user feedback"
vibe-research --json "What changed recently?"
vibe-research --fallback-reason "Prior answer used stale evidence" "Original query"
python scripts/ask_model.py -m research "Research question"
```

## Verification and pending acceptance

Go tests and build pass, including a local child-process MCP fixture. Seven PowerShell files parse. The full Python run reports **153/155 passing**, with one host-drift permission error and one failure in the unchanged worker PID test. The PID failure's environmental cause is not independently established. No unrelated worker code or test was weakened. The drift command cannot establish zero drift because it is denied access to `C:\Scripts\image_admission.py`; no bypass or deployment was attempted. All mandatory merge/publish gates have therefore not passed.

The working-change secret scan found zero leaks. The staged scan had no staged input and does not establish working-tree coverage. `git diff --check` passes. Commands, detailed statuses and changed paths are in [the machine-readable checkpoint](2026-11-04-miniwin-routing.json).

Remaining live checks: current private baseline and rollback backups; gateway key strength, identity/binding and denied unauthorized calls; real subscription reasoning routes; OpenRouter key/balance limit and exhaustion behavior; Sonar sources and controlled Tavily-before-Sol High fallback; every supported client, including Mac -> Tailscale -> miniwin; an agreed restart window and startup recovery. Do not use the renderer's broad `--deploy` mode for this scoped rollout. No historical benchmark or prohibited context/worker test should be repeated.

## Preservation and rollback

Existing edits were retained, including the pre-existing `vibe-deep` agent deletion and unrelated `whkd` logs. Exact pre-session file originals and SHA-256 hashes are preserved privately at:

`C:\Users\nasroht\AppData\Local\Temp\vibesetup-miniwin-routing-6gj432o3`

Restore only paths listed in that directory's `manifest.json` from their corresponding saved copies, then remove only newly created paths listed in the JSON checkpoint if rolling back this session. Preserve the pre-existing agent deletion, logs, unrelated edits and staging. Do not reset or clean the checkout. No runtime rollback is required because runtime state was not changed. The branch base commit is `b0a0f05ed77f0d8a0ddbb0557c6fd6055be143af`. Keep the originals until rollout acceptance is resolved.
