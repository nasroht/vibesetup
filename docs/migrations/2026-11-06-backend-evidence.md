# Request-specific backend evidence

Task: `backend-evidence`, criterion revision 1. Base: `68848908664dd306044cb619e24f72e06d3116bd`.
Branch: `codex/backend-evidence`. This change adds evidence; it does not change routing policy.

## Scope and cost

The shared MCP tools `litellm_ask`, `litellm_chat` and `litellm_embed` now collect evidence
for every model they support, including local Qwen, subscription Sol/Astra, Gemini,
Sonar, legacy aliases and Nomic embeddings. The separate Go research workflow also
retains evidence for Sonar and its existing Sol fallback.

The collector makes no inference requests and sends no prompts, completions, tool
definitions or vectors to the metadata endpoints. At most one gateway model-info GET
and one OpenRouter generation-info GET follow an existing answer. These are metadata
operations, not additional token generations. The returned evidence can add input
tokens if included in a subsequent metered model prompt; absolute zero extra cost
across future conversations is therefore not claimed. Metadata lookups can add up
to five seconds; the Python compatibility subprocess has an eight-second limit.

Fallback policies, provider limits and reasoning settings are unchanged. The
`configured_reasoning_effort` field records gateway configuration, not proof of the
provider's internal reasoning behavior. Existing explicit research requests still
set `disable_fallbacks`; no new strict-routing behavior is introduced elsewhere.

## Evidence contract

| Verification | Required evidence | Limit |
| --- | --- | --- |
| `unverified` | Missing or unavailable confirmation, with an explicit reason | Aliases, fingerprints and finish reasons never establish identity |
| `gateway-confirmed` | Response call/deployment IDs plus one unique matching deployment in the authenticated live gateway model-info response | Confirms the gateway's reported selected deployment and its current model mapping; not independent upstream attestation |
| `provider-confirmed` | Gateway confirmation plus a matching OpenRouter generation ID, exact upstream model and nonempty serving provider | Relies on OpenRouter reporting, not independent verification of model weights |

Evidence includes allowlisted request/deployment/response IDs, API origin,
retry/fallback counts and separately labelled gateway/provider reported costs when
available. Missing counts are JSON `null`, not zero. Generation records are not
treated as independently reconciled charges. Lookup failure preserves the original
answer and never retries generation or triggers a new workflow fallback.

The backend is taken from the deployment that answered, even if it differs from the
requested alias. Metadata lookup failures, unavailable credentials, ambiguous IDs,
mismatched provider records and missing generation IDs cannot upgrade verification.
Provider attribution applies to OpenRouter routes when an existing owner credential
is available; local and ChatGPT subscription routes currently stop at gateway
confirmation. No provider credential is installed on another client for this feature.

URLs from response headers cannot select a lookup destination. Gateway metadata uses
the configured gateway URL; OpenRouter metadata uses a fixed HTTPS endpoint. Redirects
are rejected. Typed decoding and allowlists exclude API keys, raw configuration,
cookies, arbitrary provider headers and upstream error bodies from evidence output.
API origins omit URL user information, paths and query strings.

## Implementation and installation

New logic is Go: `internal/routeevidence` and `cmd/vibe-route-evidence`. The existing
Python bridge contains only temporary transport compatibility code. It passes
allowlisted metadata on stdin and resolves the Go executable next to the bridge,
or through the owner-configured `VIBE_ROUTE_EVIDENCE_EXE`. A missing or failed helper
degrades attribution without losing a successful answer.

Build from the repository root:

```powershell
go build -o dist/vibe-route-evidence.exe ./cmd/vibe-route-evidence
go build -o dist/vibe-research.exe ./cmd/vibe-research
```

For a scoped Windows rollout, preserve the existing `C:\Scripts\litellm-mcp.py` and
`C:\Scripts\vibe-research.exe` with SHA-256 hashes, then install the updated bridge,
research binary and sibling `C:\Scripts\vibe-route-evidence.exe`. Preserve any
existing helper too. Replace only those files; do not run the broad renderer deploy,
restart model/services, alter credentials or invoke an inference canary. New stdio
MCP processes use the new bridge; existing sessions may need reconnection.

For a separately authorized Mac rollout, build native binaries and place the helper
next to the existing bridge in the owner's local bin directory. No remote rollout
is part of this change. Provisioning still copies the compatibility bridge; the Go
binary is an explicit build/install artifact, as with the existing research command.

Native client model pickers do not automatically gain these fields. This feature
covers the shared MCP tools and Go research output; it does not claim backend
verification for independent native UI requests or this chat's own inference.

## Verification observed in this session

- `go test ./internal/routeevidence ./cmd/vibe-route-evidence`: passed.
- `go test ./...`: research and evidence packages passed; two existing OpenRouter
  tests failed because the sandbox denied connections to their loopback test servers
  (Windows socket error 10013). No production provider endpoint was called by these tests.
- `go vet ./...`: passed.
- Both Windows commands built successfully; Python bridge compilation passed.
- MCP bridge tests: 16/16 passed, including an actual built Go-helper smoke test with
  missing deployment IDs, which performs no metadata lookup.
- Full Python discovery was attempted, showed failed/error cases, then stopped
  making progress and was interrupted through its owned execution session. No full
  suite pass or complete failure attribution is claimed.
- Original checkout drift check: 39 scripts, zero drift. This isolated worktree's
  byte-for-byte checker found 26 differences: 24 newline-only checkout differences,
  the intended bridge change, and the retired `vibe-deep.md` agent retained in its
  clean base revision but absent on the host. Unrelated templates were not redeployed.
- Live gateway metadata access was denied by the sandbox network boundary
  (PermissionError / Windows socket error 10013). Live verification stopped there;
  no production inference, provider charge or service restart was performed.
- `gitleaks protect --staged --redact=100`: no leaks, but the index was empty, so
  this is not working-change coverage. A separate scoped file scan is required.
- `git diff --check`: passed.

No merge, commit, production acceptance or remote deployment is implied by these
offline results. Full required gates must pass before merging or publishing.

## Rollback

Restore only the individually backed-up bridge/research/helper files after comparing
their current hashes with the installation manifest. Remove a newly created helper
only if its hash still matches this installation and it had no predecessor. Preserve
any later edits. Reconnect the affected MCP client; no gateway/model restart is
needed for a bridge-only rollback. Keep the branch/worktree for source review; do
not reset or clean the user's original checkout.

## Local installation

The three Windows files were installed with individually saved backups and matching
source/target hashes. No service or model was restarted. The first atomic replacement
attempt failed before replacing a target because PowerShell passed a null backup
pathname as an invalid empty path; a real backup pathname resolved it. The exact
temporary file from that attempt was removed after its hash was checked.

The installed bridge's offline stdio tool-list check passed for all four tools;
all three inference tools advertise routing evidence. Calling the installed helper
with no deployment IDs returned `unverified`, `deployment_evidence_missing` and null
retry/fallback counts, without network access. The installed research command's help
check passed. Existing MCP processes retain their loaded code until reconnected.

The private rollback manifest is in
`dist/backend-evidence-8f9a05b9038e4352847b625a39e953b3/manifest.json` in this worktree.
Keep that directory until the change is reviewed. Source hashes, installation status
and scoped secret-scan results are in the [task receipt](2026-11-06-backend-evidence.json).
