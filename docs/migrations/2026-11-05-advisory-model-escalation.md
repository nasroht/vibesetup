# Advisory escalation pilot — 2026-11-05

Owner authorized implementation, bounded model-profile trials, manual escalation, README changes and GitHub publication within 60 minutes. Work started at 2026-11-05T13:26:53Z; the hard stop is 14:26:53Z. This phase implements the previously reviewed advisory design, including the owner's requested Specialist stage.

## Installed behavior

Shared policy now recommends Architect after two distinct unsuccessful Developer repair/check cycles against the same acceptance criterion, then Specialist after Architect remains stuck. Missing information, occupied resources, HTTP failures and unchanged reruns are excluded. Recommendations explain the reason and unresolved question, save a sanitized versioned handoff, and await owner selection/approval unless a bounded continuation is already authorized. Specialist stops for owner direction after its own failed attempts. No automatic confidence scoring, review of every answer, or model-calling orchestration service was added.

The policy is self-contained in both global-policy templates and installed for OpenCode/Paseo, Codex and the existing Antigravity global-policy location on miniwin and mac-llm. Repository instructions point to [the workflow](../agent-guides/MODEL_ESCALATION.md) and [handoff template](../agent-guides/HANDOFF_TEMPLATE.md). Private records use an ignored `.vibesetup/handoffs/` directory. Append-only revision guidance, scoped current-byte hashes, evidence provenance, permission limits, concurrent-work preservation and untrusted-input handling are included. This is advisory guidance; deterministic enforcement is not claimed.

OpenCode has primary `architect` and `specialist` agents. Saved Paseo Developer/Architect/Specialist profiles are installed, with `modeId` bindings for the two review agents; prior research and unrelated settings are preserved. Optional Codex CLI profiles use its installed version's separate `NAME.config.toml` files. Native default account/model settings remain intact. The renderer and model catalogs describe Astra Medium consistently.

## Model selection and value

The running gateway initially reported no explicit specialist effort, but a real Responses request with no caller effort override returned **Medium**. It was not Light. The final choice is Developer = GPT-6.1 Sol Medium; Architect = GPT-6.1 Sol High; Specialist = GPT-6 Astra Medium. Medium is now explicit in all five gateway source copies, the live miniwin config and the optional Specialist Codex profile. A bounded restart of only the verified gateway process loaded the setting; authenticated model-info then reported Medium and a no-override Specialist canary returned Medium, HTTP 200, fallback count 0.

Reasoning labels are relative to each model, not a universal rank. Astra Medium is a distinct model review; no measured universal superiority over Sol High is claimed. The choice preserves the prior effective specialist default, avoids silently raising it to High/Extra High, and limits expensive review requests to a specific unresolved question after owner approval. Current official guidance supports the settings: [Astra model](https://developers.openai.com/api/docs/models/gpt-6-astra), [reasoning effort](https://developers.openai.com/api/docs/guides/reasoning).

Two small synthetic cases were run once at each of four profiles, with explicit caller effort and disabled fallbacks. One case checked eight attempt-accounting/routing outcomes; one rejected a stale, unsafe handoff with seven specific findings. All responses completed with HTTP 200 and fallback count 0. All 64 case assertions passed, plus one baseline-default assertion. These are behavior/compatibility checks, not a benchmark proving which model solves difficult engineering best.

| Profile | Cases passed | Input tokens | Output tokens (including reported reasoning) | Reported reasoning tokens | Total seconds |
| --- | --- | --- | --- | --- | --- |
| Sol Medium | 2/2 | 3756 | 334 | 94 | 13.192 |
| Sol High | 2/2 | 3756 | 351 | 99 | 13.939 |
| Astra Light | 2/2 | 3756 | 288 | 46 | 13.445 |
| Astra Medium | 2/2 | 3756 | 231 | 20 | 12.038 |

Sampling variance, simple cases and adaptive reasoning prevent a cost/latency conclusion from these differences. Subscription quota consumption is not an observed dollar charge or unlimited allowance. No new paid provider or spending-cap change was made. Gateway responses expose aliases/effort/backend route; exact underlying model identity is not independently attested. Metadata-only trial results are in the adjacent JSON receipt.

## Executed acceptance

- `go test ./...`: passed.
- `python -m unittest discover -s tests -p "test_*.py"`: 155/155 passed.
- `python scripts/render_configs.py --check-drift`: 37 checked host files, 0 drift.
- OpenCode standalone Developer trial: recommended Architect / Sol High, a sanitized handoff, and owner approval; exit 0.
- OpenCode standalone Architect agent trial: recommended Specialist / Astra Medium and owner approval; exit 0.
- Codex ephemeral read-only Specialist trial: stopped and requested owner direction; exit 0. It correctly declined to invent actual route provenance. Tools were denied/disabled in the trials.
- Windows and Mac `codex -p architect debug prompt-input` and Specialist equivalent: profiles parsed and loaded the advisory policy. Mac saved Paseo choices were inspected and gateway readiness returned HTTP 200.
- After gateway activation: model-info reported Medium/High/Medium; Specialist default canary HTTP 200, Medium, fallback count 0. LM Studio, WebUI and image health returned HTTP 200. No model eviction or image generation test occurred.
- Final manual Architect review through `gpt-sol-architect`, fallbacks disabled: **APPROVE**, no mandatory design changes. The reviewer saw supplied policy/workflow/agent excerpts and reported evidence, not independent runtime state. It explicitly required publication gates and scoped staging before publication.
- `gitleaks protect --staged --redact --no-banner`: passed, 0 leaks; repeated after final staging before the owner-authorized commit. Scoped publication commands are recorded in the private publication receipt and final status.

Initial API trial requests used scalar input and were rejected with HTTP 400 (`Input must be a list`); they produced no scored answers. The corrected list-form requests comprise the successful trial above. An early unit run found only expected not-yet-installed policy drift; the post-install and final runs passed. Old CLI diagnostic syntax was rejected without model calls, then corrected using installed help. An initial client harness logged `timed_out` after canceling its own completed context; the original records are preserved privately, the harness was corrected, and acceptance uses successful exit/completed response events. A Mac shell verification had line-ending/quoting errors; the final LF-only script passed. These diagnostic errors are not counted as failed model repair attempts.

## Scope, limits and rollback

No full configuration redeploy is used. Windows exact pre-change files are in `C:\Users\nasroht\.config\vibesetup\backups\escalation-20261105T133807.593200100Z\manifest.json`; Mac equivalents are in `/Users/nasroht/.config/vibesetup/backups/escalation-20261105T133813.849717000Z/manifest.json`. Later profile corrections have additional manifests ending `T133957.489073700Z`, `T134544.995322500Z`, `T134738.399316400Z` on Windows and `T134002.916378000Z`, `T134549.741941000Z`, `T134743.497771000Z` on Mac. These manifests remain private and include hashes and exact originals. Restore task-owned paths from the initial manifest, remove only task-created files after checking for subsequent edits, and reload the gateway through its existing owner task if rolling back its config. Source rollback should target the scoped implementation commit, preserving unrelated work.

The existing fallback chains and provider cap are unchanged; explicit review calls disable fallbacks when supported. Native GUI model switching, Paseo IDE session hot reload, Antigravity instruction adoption, automatic handoff bookkeeping and long-running compaction recovery have not been end-to-end accepted. Existing sessions may need to reload/start anew. Install hashes and synthetic responses are not proof of all GUI behavior. To provision a future Codex installation, copy the reviewed developer/architect/specialist `.config.toml` files into its existing CODEX_HOME while retaining its configured gateway provider; the generic renderer is not claimed to install those optional profile files.

Unrelated desktop/Komorebi edits, retired-agent deletion, prior CODEX_REPORT sections and other chats' Mac reports are preserved and excluded from this publication. A fresh ignored handoff was used for the final review; private handoffs and raw client prompt diagnostics are not published. No new background worker or automatic escalation service was installed.
