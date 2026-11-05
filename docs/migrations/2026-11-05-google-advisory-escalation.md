# Google advisory escalation — 2026-11-05

Extended the owner-approved advisory pilot to Google: **Gemini Flash Developer -> Gemini Argon Architect -> optional Astra Medium Specialist**. The final Specialist is the existing OpenAI subscription profile, not a third Google model. No extra provider, model, Google effort setting, gateway restart, availability/context fallback change, or spending-cap change was introduced.

The two shared global policies and repository instructions now select the Architect matching the active family. Unknown actual routing is explicitly reported. Existing two-attempt accounting, sanitized handoffs, owner approval, freshness/provenance checks and terminal Specialist behavior remain. OpenCode has primary `gemini-developer` and `gemini-architect` agents; legacy cloud-flash/cloud-argon agents name the same quality escalation targets. Paseo saved Google profiles bind to the corresponding primary modes. README and the workflow document describe both paths.

Scoped installation on miniwin and the verified Mac owner account updated eight files per host, with exact backups. Windows rollback manifest: `C:\Users\nasroht\.config\vibesetup\backups\escalation-20261105T153522.917261800Z\manifest.json`. Mac: `/Users/nasroht/.config/vibesetup/backups/escalation-20261105T153524.312536000Z/manifest.json`. Restore only the changed task-owned paths after checking for later edits; remove newly created agent files only if unchanged. Do not restore unrelated configuration wholesale.

## Executed checks

- `go test ./...`: passed.
- Python unittest discovery: 155/155 passed.
- `python scripts/render_configs.py --check-drift`: 39 host files, 0 drift.
- One bounded synthetic request through each existing Google route, max_tokens 768 and fallbacks disabled: both HTTP 200, fallback count 0. Flash recommended `gemini-architect`; Argon recommended `gpt-astra-specialist`. Both returned `call_automatically: false`. Token totals were 1132 and 825 respectively. These are narrow policy-behavior checks, not engineering capability benchmarks or full GUI acceptance. Metered usage used the existing approved provider/cap; dollar cost was not independently measured.
- Shared policy and agent files were copied with read-back hash verification by the scoped installer. Mac policy hashes were compared with the source. No automatic model call was added to the workflow itself.
- Required staged secret scanning and the original Git validation hooks apply before scoped publication. Other desktop changes, prior report sections, retired-agent deletion and other chats' reports stay excluded.

The direct gateway trials do not prove native GUI model switching, Paseo session hot reload, or every agent's prompt adoption. Existing sessions may need to reload. Native Codex Google/Responses compatibility remains unverified; use a supported client and transfer the handoff manually. The original OpenAI advisory pilot and its independent Architect review are recorded in [the prior receipt](2026-11-05-advisory-model-escalation.md).
