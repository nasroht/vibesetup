# miniwin routing deployment — 4 November 2026

Deployed to miniwin and the Mac client under the user's explicit deployment authorization. The user retained the **existing $15 monthly OpenRouter key cap** after live inspection found it differed from the supplied plan's $10 claim. No commit or merge was made. The [machine-readable deployment checkpoint](2026-11-04-miniwin-routing-deployment.json) records observations, checks, limitations and private rollback locations. The earlier [repository-preparation receipt](2026-11-04-miniwin-routing.md) is historical.

## Running routes

| Alias | Backend | Default failure path |
| --- | --- | --- |
| `vibe-fast` | miniwin LM Studio, Qwen3 14B | Sol Medium → Flash → Argon |
| `gpt-sol-developer` | ChatGPT subscription, Sol Medium | Flash → Argon |
| `gpt-sol-architect` | ChatGPT subscription, Sol High | Sol Medium → Flash → Argon |
| `gemini-developer` | OpenRouter Gemini Flash | Argon |
| `gemini-architect` | OpenRouter Gemini Argon | Terminal error |
| `vibe-research` | OpenRouter standard Sonar | Workflow: Tavily basic → Sol High |

Astra, local Nomic embeddings and existing `cloud-*` / `gpt-4o*` compatibility aliases remain available. Real bounded calls passed for these routes, including 768-dimensional embedding output. An initially mistyped `cloud-gemini-pro` probe was rejected; the actual retained `cloud-gemini-argon` alias subsequently passed. This was a probe correction, not an added alias.

The gateway runs the existing LiteLLM **1.108.0** installation and binds only to **100.96.121.73:4000**. A generated strong key replaces the retired placeholder. Missing credentials return 401; incorrect and retired credentials are denied with 400; the owner key returns the 14-entry catalogue. Windows secret storage permits the owner, SYSTEM and Administrators. Mac secret files are private. No provider credentials appear in this report.

Two scoped gateway restarts passed readiness through the existing owner scheduled task. The second applied a compatibility fix discovered by the Mac Codex test: subscription `reasoning_effort` must be a top-level LiteLLM parameter. Keeping it inside `extra_body` leaked an unsupported parameter on the Responses path. An offline capture using fixture authentication and blocked HTTP transport verified Medium/High translation for both APIs. Final real Responses requests returned 200 from the ChatGPT subscription endpoint with **zero router fallbacks**. Codex role profiles explicitly select Medium and High; the native default account configuration is preserved. These checks establish routing and parameter handling, not comparative reasoning quality.

LM Studio, image services, the guard, WebUI and Tailscale were not restarted. Qwen remained loaded. WebUI's stale Mac gateway connection and its FLUX prompt-synthesis credentials were updated through settings APIs without running image generation. The Mac has no listeners on the checked model-serving ports 4000, 1234 or 1235. No Mac serving service was installed.

## Research acceptance

The Go workflow passed a sourced Sonar request with events containing only `vibe-research`: no redundant Tavily call. OpenRouter returns source links in message citation annotations; the parser now retains them and removes trailing numeric citation markers from plain URLs. Official Go release-history, release-notes and announcement pages were opened to check representative links and dates: [release history](https://go.dev/doc/devel/release), [Go 1.27 notes](https://go.dev/doc/go1.27), [dated Go 1.26 announcement](https://go.dev/blog/go1.26).

After the user installed the existing Tavily key, a controlled in-process Sonar failure produced this observed order:

```text
vibe-research failure → tavily_search:basic → gpt-sol-architect
```

Tavily retrieval and Sol High synthesis were real requests; production Sonar configuration was not broken to create the failure. Sources and the fallback reason survived synthesis. The Mac's explicit quality-fallback path also passed using the same credential delivered over encrypted stdin to its private store. Basic retrieval supplied relevant primary evidence and synthesis explicitly identified stale or insufficient evidence rather than claiming unsupported current facts. Routine MCP search now defaults to basic; advanced remains an explicit option.

Source extraction checks URL syntax. It does not automatically corroborate every cited page or certify every generated claim. Use the explicit quality fallback when a result is inadequate:

```text
vibe-research --json "Research question"
vibe-research --fallback-reason "Prior answer used stale evidence" "Original question"
codex -p developer
codex -p architect
```

## Client and failure checks

| Integration | Observed result |
| --- | --- |
| Windows and Mac OpenCode | Live READY; tools denied for canary |
| Windows and Mac mods, AIChat and wrappers | Live READY; Windows AIChat native AppData path corrected |
| Windows and Mac Codex | Live READY after Responses fix; read-only sandbox |
| Mac Tailscale path | Authenticated real inference 200; unauthenticated 401 |
| Continue on Windows | Installed 2.0.0 schema, local secret resolution and configured-endpoint request passed; GUI not exercised |
| Continue on Mac | Client configuration installed; GUI not exercised |
| WebUI / FLUX prompt synthesis | Existing gateway settings hot-reloaded; inference/image UI not exercised |
| Paseo | Adapter/defaults updated; native board/session launch not exercised |
| Antigravity | Native Google authentication preserved; stdio MCP contract tested; native UI not exercised |
| Kimi | No callable installation found; no native compatibility claim |

Existing MCP sessions may retain the old key or bridge defaults until reconnected. Fresh CLI sessions use the updated files. Existing clients should be reopened/reconnected when adopting the new configuration.

Native READY canaries used `gpt-sol-developer`; the other aliases were checked at the gateway and in client catalogues rather than exhaustively testing every client/model combination.

Loopback-only controlled tests against the installed LiteLLM router passed local-busy → Sol, subscription exhaustion → Flash → Argon, simulated prepaid rejection (402), and a terminal error when all approved upstreams failed. No real key/balance exhaustion was induced and no new paid provider was enabled.

OpenRouter reported a $15 **monthly** limit and $20 total prepaid credits. The later observation showed $11.0936081 used, $3.9063919 key allowance remaining and about $8.9063919 prepaid remaining. This is account-wide usage, not a precise attribution of acceptance cost. No payment method, auto-topup or spending-limit setting was changed. Auto-topup dashboard settings were not independently inspected. LiteLLM's budget setting is not presented as proof of the provider key limit.

Final gates: **155/155 Python tests**, `go test ./...`, **0 drift across the checker's 38 host scripts**, and eight PowerShell syntax checks passed. Secret-scan and final diff results are recorded in the JSON checkpoint. A staged scan with an empty index has no working-tree coverage; the separate working-change scan covers the changed/new task files. No prohibited context test, historical benchmark or denied scheduled-worker launch was repeated.

## Rollback and preservation

Exact initial gateway/client backups are private:

* Windows: `C:\Users\nasroht\.config\vibesetup\backups\routing-20261104T215242Z\manifest.json`
* Mac: `/Users/nasroht/.config/vibesetup/backups/routing-20261104T215341Z/manifest.json`

Later manifests, WebUI settings backups, hashes and the supplemental recovery receipt are listed in the JSON checkpoint. Inspect the relevant manifest and current hashes before restoring individual paths; preserve changes made since deployment. For a routing-only rollback, retain the strong key and Tailscale binding, restore only reviewed model/router fields, then restart only the verified gateway task and check readiness/authentication. Restore WebUI connection settings or FLUX valves through their corresponding settings APIs. Never blindly overwrite `secrets.env`: preserve the Tavily entry added by the user and unrelated secrets. Do not reset or clean the repository.

**Supplemental rollback limitation:** two early supplemental operations shared a second-resolution backup directory. This overwrote exact originals for `C:\Scripts\flux-studio-pipe.py`, the global `prepare-commit-msg.py` hook and Flow Launcher Ask AI's config. The initial core gateway/client backups remain exact. Surviving exact originals and clearly labelled functional reconstructions for those three supplemental consumers are preserved in `routing-supplemental-recovery-20261104T220655.452621Z\manifest.json` under the Windows backup root. Subsequent backup names use nanoseconds and exclusive directory creation. Do not describe these three reconstructions as byte-for-byte originals.

Pre-existing repository changes, the retired agent deletion, unrelated logs, chats, service settings and mission records were preserved. Source changes remain reviewable on `codex/miniwin-routing-migration`.
