# Third reboot acceptance and desktop recovery

Boot observed at 2026-11-05T10:43:43.5000000+01:00. The owner confirmed the lock/sign-in screen displayed the selected desktop wallpaper: appearance acceptance PASS.

## Automatic startup

- LM Studio, authenticated gateway catalogue, WebUI and image health all returned HTTP 200. Qwen3-14b loaded at context 24576. Paseo was not listening, consistent with the owner's IDE-launch preference.
- CalendarSync ran at 10:44:01 and returned 0. Email sync was absent and was started in a visible Windows Terminal as requested; its sync.ps1 process was confirmed running (PID 5288).
- Flow Launcher was present. Komorebi and YASB were absent. Desktop task result was 1. The new startup log captured two failed launch cycles at 10:43:57–10:44:11 and 10:44:41–10:44:54. Earlier logon registration did not solve automatic manager startup.

## Recovery and diagnosis

Used the existing owner Interactive/Limited task to start only the missing manager and bar. Native launch from System32 succeeded at 10:47:11, ruling out that working directory as a sufficient cause. State reported six workspaces; YASB logged its pipe connection. Ran the full owner launcher at 10:48:30 to restore AutoHotkey and optional desktop initialization; task result 0.

A read-only query test under direct scheduled wscript returned 0 both with and without output redirection. One controlled graceful manager restart then tested the missing-manager WSH launch path: launcher exit 0, ready true, six workspaces at 10:49:46. Application processes were not terminated. This later success does not prove login startup works or establish the original failure cause.

Added private persistent stdout/stderr capture for future manager launch errors at `C:\Users\nasroht\.config\vibesetup\komorebi-startup.log`. Future launches use the locally documented `--log-level error` option to avoid routine window-event logging. Startup timing remains in desktop-startup.log. The initial controlled capture used default logging; that private file contains routine window-event messages and must not be published. No private log is copied into this repository.

Source changed: `templates/configs/windows/launch_workspaces.vbs`, copied to the owner launcher. Exact prior live backup: `C:\Users\nasroht\.config\vibesetup\backups\desktop-error-capture-20261105T104828\launch_workspaces.vbs`. Restore this VBS to undo error capture; earlier task/Run-entry rollback is in the second-reboot receipt. No principal, privilege, service or model configuration changes.

## Checks and remaining acceptance

VBS compile passed. The output-redirection command captured Komorebi help successfully; the initial sandbox probe was denied, then passed with authorized host access. Controlled missing-manager restart passed before the final log-verbosity-only adjustment. `git diff --check` passed. The preceding 155-test and zero-drift results are historical from the prior phase; they were not rerun for this logging-only edit. No commit or push. Unrelated working-tree edits were preserved.

Automatic Komorebi startup remains unresolved. A further owner reboot is needed to test the captured-output launch path and collect its actual startup error if it fails. On “I am back,” inspect the task and safe error summary before any recovery; avoid printing window-event logs. Then verify six workspaces, YASB, hotkeys, health endpoints, CalendarSync, and restart email sync only if absent.
