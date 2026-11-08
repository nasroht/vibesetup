# Fourth reboot: automatic desktop startup accepted

Boot: 2026-11-05T11:02:00.5000000+01:00. Before any recovery, Komorebi PID 26876, YASB 30176 and AutoHotkey 30148 were already running. Launcher log showed readiness at 11:02:54; YASB confirmed its pipe connection at 11:02:56. A read-only native owner-context state query returned 0, one monitor and six workspaces. No manual manager recovery or restart was required this boot.

## Cause and startup consolidation

The early scheduled launch failed eight times with `failed call to AllowSetForegroundWindow after 5 retries` at komorebi/src/main.rs:219. Its task result was 1. Upstream Komorebi calls this Windows API before initializing the manager and exits on repeated denial. Microsoft documents that the calling process must already have foreground activation rights: [Komorebi source](https://raw.githubusercontent.com/LGUG2Z/komorebi/master/komorebi/src/main.rs), [Windows API contract](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-allowsetforegroundwindow). The later normal owner startup succeeded. This supports retaining the normal interactive shell startup rather than forcing an earlier scheduled launch.

Native owner-context inspection confirmed `HKCU\Software\Microsoft\Windows\CurrentVersion\Run\VibeSetup-WM` remains `wscript.exe "C:\Users\nasroht\launch_workspaces.vbs"`. This corrects the second-reboot receipt's claim that the duplicate Run entry was removed: the app's registry view differed from the native owner's view. Native identity was miniwin\nasroht, SID S-1-5-21-2597135025-2105777266-1643815174-1002. Direct registry reads through the packaged tool view did not reveal the native value; do not use that view as authoritative acceptance.

Preserved the working native Run entry. Disabled only the early logon trigger on VibeSetup-Launch-WM; the task remains enabled for manual recovery/hotkey use with its original action and nasroht / Interactive / Limited principal. No permissions, security settings, credentials or foreground-lock policy were changed. Native verification confirmed zero enabled automatic task triggers and enabled manual task. No application process was stopped.

Exact rollback task XML and native Run value are backed up at `C:\Users\nasroht\.config\vibesetup\backups\desktop-single-startup-20261105T110640`. Re-enable the saved logon trigger or restore that XML under the same principal to undo consolidation, although the earlier activation denial would return. No source launcher edit was needed this phase.

## Other reboot checks

LM Studio, authenticated gateway catalogue, WebUI and image health returned HTTP 200. Qwen3-14b remained loaded at context 24576. CalendarSync completed at 11:04:01 with result 0. Email sync was absent and was started in a visible terminal; its sync.ps1 process was confirmed running (PID 21932). Flow Launcher was running. Paseo was not listening, consistent with IDE-controlled launch. Wallpaper was already owner-accepted on the preceding reboot.

Acceptance: normal owner startup PASS on this boot; immediate scheduled startup FAIL and disabled. Six-workspace state and YASB connection PASS. No further reboot is required to establish these observations; a future reboot can confirm the consolidated single automatic route. No unit/drift rerun for this task-registration-only change, no commit/push. Unrelated working-tree edits preserved. Spotify placement was subsequently reported by the owner and is a separate active correction; this receipt does not certify individual application placement.

## Spotify workspace correction in the same session

The owner reported Spotify on the wrong workspace after the preceding reboot. Changed only Spotify's `initial_workspace_rules` key to permanent `workspace_rules` in `templates/configs/komorebi/komorebi.json`. The live configuration directory is a junction to this repository directory, so the persistent setting is installed. The existing AHK workspace-6 handler already restores/activates Spotify windows; no new auto-launch behavior or AHK edit was added. Permanent rules keep Spotify on workspace 6 whenever managed, rather than applying only on first window creation: [official rule semantics](https://komorebi.lgug2z.com/usage/rules/).

Applied `komorebic workspace-rule exe Spotify.exe 0 5` in native owner context (exit 0). Manager state before and after recorded the existing Spotify window (HWND 66578) on workspace 6. Thus current placement is verified, while the previously reported wrong placement was not reproduced. JSON parsing and the permanent-rule property check passed; diff check passed. No reboot or app restart was needed. No future reboot/Spotify reopen was performed as part of acceptance.

Rollback: change only Spotify's key back to `initial_workspace_rules` and reload that configuration; do not revert unrelated settings. The pre-edit JSON is also preserved in ignored `.worktrees/spotify-before.json`; the tracked pre-edit configuration is in commit `2dbb248cbc2485487f26dc81278686fd21ea53c6`. This one-key change does not modify the unrelated gaming companion AHK edits.
