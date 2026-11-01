# VibeSetup Agent Operations — Reference, Not Default Context

Read only the section relevant to the task. Current installed state, node policies, service identities and model inventory must be verified; this document does not authorize a deployment.

## Windows and macOS shell conventions

- For interactive Windows terminal work, prefer Windows Terminal with PowerShell 7 (`pwsh`). Headless scripts should launch `pwsh` directly rather than a GUI terminal.
- Detect the actual shell; Windows PowerShell 5.1 does not support `&&`. Invoke Python test commands individually. A Python `.py` file is not a `pip -r` requirements file.
- If a virtual environment is not required by the task or dependencies, do not create one merely to run standard-library Python tests.
- On macOS use the installed shell and only depend on `pwsh` where actually installed.

## Host inspection and networking

- Use Tailscale and SSH only within the current approved scope. Read-only inspection may be permitted; remote writes, privilege changes, service restarts and network changes follow explicit task/deployment policies.
- A `0.0.0.0` listener is not Tailscale-only. Verify bindings, effective firewall and Tailscale policies, and actual client reachability independently. A single timeout is not universal isolation evidence.
- Avoid printing tokens, private keys, raw Tailscale netmaps or unrelated host identities.
- For live host state consult `OPERATIONS.md`, the current `STATUS.md` and relevant acceptance receipts. Historical incidents in older reports are not current findings.

## Model and agent evaluation

- `vibe-fast` and `vibe-deep` are logical aliases; validate concrete loaded backend, configured context, output cap, fallback policy and streaming completion when testing them.
- Historical baseline used Windows Qwen3-14B and Mac Qwen3-Coder-30B at 24,576 context; these are **not** guaranteed current assignments. Treat throughput observations as historical until reproduced.
- Separate model reasoning failures from routing, context, Metal/VRAM memory, shell compatibility, tool calling and worker-state failures.
- GPU/model swaps, fault injection, stress, live image/video workloads and paid calls require the specific current task authorization and impact controls.

## Targeted language checks

- **Python:** use `python -m py_compile <file>` and focused `python -m unittest ...` where tests are safe. Don't automatically discover/import untrusted test code.
- **PowerShell:** parse scripts and run isolated offline tests when safe; check installed PowerShell version. Do not dot-source operational scripts that can mutate runtime state.
- **Go:** `gofmt` changed files; use focused `go test` and `go vet` with dependency/network constraints reviewed.
- **World of Warcraft Lua:** `luacheck` when installed; respect addon namespaces and available API context documents.
- **Rails:** use configured RuboCop/targeted tests; review migrations before running them.
- **Swift/SwiftUI:** validate with the actual project's target, scheme and available simulator; don't assume a simulator or toolchain.

## Evidence, checkpoints and rollback

- At a milestone report objective, files changed, commands/tests with outcomes, evidence paths, scope limitations and next authorized action.
- Before service or configuration mutation, record baseline and rollback. Afterward test functionality, effective security and workload preservation. If safe recovery fails, stop and preserve ownership and failure evidence.
- Preserve commits and worktrees until results are reviewed. Do not use `git checkout --`, `git reset --hard`, or `git clean` as generic rollback when unrelated user work may exist.
- Under VibeSetup mission workflows, follow the canonical checkpoint and results journals; keep previous receipts immutable and use unique case IDs.
