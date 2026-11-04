# Cheatsheet consolidation — 4 November 2026

The owner uses **Super + <** and authorized removing the other cheatsheet. The retained implementation is the native AutoHotkey HUD in `templates/configs/komorebi/komorebi.ahk`. Its physical-key bindings remain unchanged. It now lists the six primary model roles, Qwen's 24,576-token context, Qwen → subscription Sol Medium → Gemini Flash → Gemini Argon, Sonar's Tavily basic → Sol High workflow fallback, the miniwin gateway and the retained $15 monthly OpenRouter cap.

The duplicate terminal/browser implementation and Mac/Raycast counterpart were removed. Configuration rendering no longer installs them. Conflicting whkd shortcuts and the dashboard's duplicate cheatsheet button were removed. Windows' native HUD and whkd config are linked to their repository files; their edits were already reflected on disk. Only the native AutoHotkey script was reloaded (observed PID 42292). No gateway, model, image, guard, WebUI or window-manager restart was performed in this phase.

README's body now documents the deployed routing and research workflow, the single cheatsheet, Mac clients and current spending policy. Historical control-plane acceptance remains explicitly dated. Dashboard gateway warning/install messages now name miniwin consistently.

## Changed paths

- `README.md`
- `scripts/render_configs.py`
- `templates/configs/komorebi/komorebi.ahk`
- `templates/configs/komorebi/whkdrc`
- `templates/apps/vibe-gui.ps1`
- `tests/test_cheatsheet_claims.py`
- `tests/gui/01-GlobalControls.Tests.ps1`
- Deleted `templates/apps/cheatsheet.ps1`, `cheatsheet-mac.py`, `cheatsheet.json`, `cheatsheet.html` and `raycast-cheatsheet.sh`.
- This receipt, its JSON checkpoint and the phase append in `CODEX_REPORT.md`.

## Verification

- `python -m unittest discover -s tests -p "test_*.py"`: **155/155 passed** with authorized host access. The initial sandbox run had one denied host-file read and one process-inspection failure; the authorized rerun passed both without changing those tests.
- `go test ./...`: **passed**.
- `python scripts/render_configs.py --check-drift`: **35 scripts checked, zero drift** after removing the three Windows duplicate assets from the supported deployment set.
- Native AutoHotkey `/ErrorStdOut /Validate`: **exit 0**; extracted HUD layout preview validation: **exit 0**. The retained live script was subsequently observed running. All original Super + < bindings and the Escape handler remain present.
- Seven changed PowerShell scripts parsed successfully. `git diff --check` passed.
- `gitleaks protect --staged --redact --no-banner`: **zero leaks**, empty index. A separate redacted working-change scan is recorded in the JSON checkpoint.
- Duplicate files were removed from Windows and Mac; installed dashboard content matches the repository. No supported implementation or launcher still references a removed asset.

The computer-use inventory did not expose the AutoHotkey window, so visual layout and a physical Super + < press are **not accepted by this phase**. A temporary extracted-layout process was used for validation and was no longer running at final process inspection. GUI Pester interaction tests were not run. No commit or merge was made; unrelated existing work remains preserved.

## Backups and rollback

Windows exact duplicate/dashboard backups and retained linked-config snapshots:

`C:\Users\nasroht\.config\vibesetup\backups\cheatsheet-20261104T224629.5019768Z\manifest.json`

Mac exact four-file backups:

`/Users/nasroht/.config/vibesetup/backups/cheatsheet-20261104-mm3UbQWS/manifest.tsv`

Restore only the manifest-listed duplicate files to reverse installed removals; restore the dashboard backup to recover its button. The Windows Scoop duplicate shims were already absent at cleanup preflight. Restoring the removed repository implementation, renderer entries and button tests must be coordinated before using broad deployment again. For the retained HUD, remove only the newly added model-guide block; for whkd, restore only its removed duplicate-shortcut block if intentionally reinstating that implementation. The pre-phase HUD and whkd source sections are available from Git HEAD; do not reset entire files or the working tree. Reload only the owner AutoHotkey script after restoring its block. No credential, billing or model rollback is required.
