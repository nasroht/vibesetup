# plan.md: gold-plating the existing vibesetup (no new scope)

Paths below are guesses. Adjust them to your tree before starting.

## Rules for the agent

- Execute ONE milestone at a time. Do not touch files outside its "Files in scope".
- Write the test first, watch it fail, then implement. Run the verifier after every edit.
- If the verifier fails, feed the output back and fix it. Do not move on until it is green.
- Keep each file under ~300 lines. Split instead of growing.
- Never hardcode secrets. Read `LITELLM_KEY` and `GATEWAY_URL` from the environment.
- After each milestone, append one line to `docs/vibe-log.md`:
  `date | milestone | model | turns to green | needed frontier? (y/n) | note`

---

## M1: `vibe-doctor` smoke test (Go)

Goal: one command that checks the gateway claims we never tested.

Files in scope: `cmd/vibe-doctor/`, `internal/doctor/`

Checks (each prints PASS/FAIL with the measured value):
1. Every alias in `GET /v1/models` answers a 5-token prompt; report TTFT and tok/s.
2. The request without a key (or with a wrong one) is rejected with 401.
3. Fallback attribution: the response reports which model actually served it
   (read `model` in the response and the `x-litellm-*` headers).
4. Context overflow: send a ~20k-token prompt to `vibe-fast` (16k window). Report
   where it landed and whether the output was complete or silently truncated.
5. Exit code is non-zero if any check fails.

Verifier: `gofmt -s -w . && go vet ./... && go test ./...`
Tests use `httptest` mock gateways (no network, no real models).

---

## M2: `vibe-stats` (Python, single file)

Goal: measure the real "local share" instead of guessing.

Files in scope: `scripts/vibe_stats.py`, `tests/test_vibe_stats.py`, `tests/fixtures/`

Reads `LiteLLM_SpendLogs` (Postgres URL from `DATABASE_URL`) and prints:
- tokens and requests per day, split local vs cloud (cloud = model name starts with `cloud-` or `frontier`)
- fallback rate (requested model group != served model)
- p50/p95 time-to-first-token per model, if the column exists (else say so)
- top callers by key or user agent

Verifier: `pytest -q` using a CSV fixture loaded into sqlite (no real database needed).

---

## M3: `render_configs.py` hardening

Files in scope: `scripts/render_configs.py`, `inventory/schema.json`, `tests/`

- Validate every `inventory/*.yaml` against a JSON schema; fail with the file and field.
- `--check` mode: render to a temp dir and diff against deployed files; exit 1 on drift.
- Golden-output tests for every rendered file type (litellm config, guard.<node>.json, OpenCode config).

Verifier: `pytest -q`

---

## M4: README without stale numbers

Files in scope: `README.md` (or `README.md.tmpl`), `scripts/check_docs.py`, `tests/`

- Replace hand-written tok/s, TTFT, context sizes and pass rates with placeholders
  filled from `inventory/*.yaml` and `eval/results.md` by `render_configs.py`.
- `check_docs.py` fails if the README contains a number followed by `tok/s`, `k context`
  or `% pass` that is not present in the inventory or results.

Verifier: `pytest -q && python scripts/check_docs.py`

---

## M5: AGENTS.md cleanup

Files in scope: `AGENTS.md` only

- Keep: language verification commands, standards, security and secrets.
- Remove: the "mandate" and "cloud quarantine" wording and the escalation rule that tells an agent to switch its own model (nothing enforces them).
- Add a short best-effort section: for whole-file generation over ~50 lines, if the agent can run shell
  commands, generate with `aichat --model vibe-deep` into a temp file, run the verifier, then move it into place.
- Add the escalation rule as a human instruction: "Escalate to the frontier agent only after the
  same verifier fails twice."

Verifier: show the diff for review; no code to run.

---

## M6: commit-message hook hardening

Files in scope: `hooks/prepare-commit-msg`, `tests/hooks/`

- Use a dedicated alias `vibe-commit` (add it to the inventory as `vibe-fast` with NO cloud fallbacks).
- Cap the diff sent to the model (stat summary plus a patch truncated to ~24k characters).
- 8 second timeout; on any error leave the message empty and exit 0 (never block a commit).
- Skip for merges, rebases, amends and squashes.

Verifier: shell tests with a fake local gateway (e.g. `python -m http.server` stub or `nc`).

---

## M7: `gpu-guard` tests (run on a Windows node)

Files in scope: `windows/gpu-guard.ps1`, `windows/tests/gpu-guard.Tests.ps1`

- Pester tests that mock `Get-Process`, `Get-CimInstance` and registry reads to cover
  every detection rule: process names, Steam AppID, install paths, path patterns,
  Minecraft Java command line, ignore regex (Wallpaper Engine must NOT trigger).
- Keep behavior unchanged; only refactor if a function cannot be tested.

Verifier: `Invoke-Pester windows/tests; Invoke-ScriptAnalyzer windows/gpu-guard.ps1`

---

## M8: eval tasks 3 to 12 (review required)

Files in scope: `eval/tasks.json`, `eval/golden/`, `eval/harness/`, `eval/negative/`

For each new task: pinned API (exact names and signatures in the prompt), a golden
solution, a hidden test, and one negative control that must FAIL the harness.

Gate: add `python eval/run_eval.py --preflight-only` (golden must pass, negatives must fail).
A human reviews every test file before any model is benchmarked on it. These tests
define the benchmark, so use the frontier stuck button for the test files if the local
draft looks weak.

---

## Order

M1 and M2 first: they give you the numbers to judge everything after. Then M3, M4, M6, M5, M7. M8 last.
