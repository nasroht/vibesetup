# miniwin post-reboot recovery — 5 November 2026

Windows booted at 09:21:07 +01:00. This follows the [pre-reboot baseline](2026-11-05-miniwin-pre-reboot.md). The owner reported YASB showing Komorebi offline, an opaque bottom taskbar and Flow Launcher failing to register Win + Space. The owner also authorized starting email sync in a terminal and checking CalendarSync.

## Results

- **Komorebi/YASB recovered.** Initial direct starts failed removing an old socket (Windows error 1920). Renaming only that socket also failed. With no live owner, its data directory was preserved as `C:\Users\nasroht\AppData\Local\komorebi-stale-before-recovery-20261105`; a fresh directory allowed a process to start, but control connections failed with 10022. Recovery through the existing owner interactive task succeeded: one monitor and six workspaces. YASB logged a successful named-pipe connection at 09:47:43; the desktop screenshot showed the six workspace names. These observations establish that launch context mattered; they do not prove every initial boot failure had the same cause.
- **Gateway recovered.** Login startup had failed to bind `100.96.121.73:4000`. Running its existing task after Tailscale initialized restored the authenticated 14-alias catalogue. The startup script now waits at most 120 seconds for the address to become Preferred, without widening its listener. The hidden wrapper now waits for the child and returns its exit code so scheduled retries can observe failures. This change is installed for future startup; a second reboot was not performed.
- **Flow Launcher workaround installed.** Removing the AutoHotkey binding alone did not fix Flow's native registration error. The original working Win + Space hook was restored in the owner AHK script. Flow's native hotkey is now Ctrl + Alt + F12, and whkd does not claim Win + Space. Native-context startup logs contained no new hotkey registration error. A physical Win + Space press was not simulated. The existing unrelated gaming-workspace AHK edit was preserved.
- **Email sync started in a visible Windows Terminal tab** using the existing `mail-sync\sync.ps1`. The imapsync wrapper/child remained running at final inspection. This confirms launch/running state, not completed migration or authenticated transfer totals. No credentials or message bodies were read into the report.
- **CalendarSync healthy as a periodic job.** It runs every five minutes, rather than staying resident. Inspected runs returned exit 0; one summary was 0 create, 0 update, 0 delete, 114 skipped. At 09:59:01 the last result was still 0 and the next run was 10:04.
- **LM Studio, WebUI and image health passed.** Qwen3 14B was loaded at 24,576 context. No generation, model swap or paid inference test was run. Paseo's port was not listening at final inspection; the owner uses its IDE-launch startup option, so this was not silently replaced with Windows autostart.

## Taskbar remains unresolved

The owner expects icons over wallpaper with no background strip. Windows transparency is enabled. TranslucentTB 2026.2 is the latest official release. Its loaded helper DLL matches the installed file; no competing taskbar customizer process was found. Helper-only restart, native-context settings application, the supported dynamic-state reset and a bounded Explorer/helper restart did not satisfy the owner's visual check. The active portable settings beside the executable and Scoop's separate persistent copy were made consistent, with clear appearance states and private backups. The setting change is not claimed as a visual fix.

The exact installed Windows version is **26220.9836**. [Upstream issue 1394](https://github.com/TranslucentTB/TranslucentTB/issues/1394) reports transparency failing after updating from 26220.9757 to this exact build. [Issue 1382](https://github.com/TranslucentTB/TranslucentTB/issues/1382) describes silent no-op appearance calls after a taskbar XAML hierarchy change on another Insider build. Compatibility is the likely remaining cause; no DLL patch, third-party taskbar replacement, Windows rollback or security change was made. The taskbar is **not accepted as fixed**.

## Changes, verification and rollback

Repository changes for this phase: `templates/configs/komorebi/komorebi.ahk` (ownership comment only beyond preserved prior edits), `templates/configs/komorebi/whkdrc`, `templates/configs/windows/translucenttb.json`, `templates/services/start-ai-gateway.ps1`, `templates/services/start-ai-gateway-hidden.vbs`, this receipt/JSON evidence and the phase append in `CODEX_REPORT.md`. Pre-existing retired-agent deletion, gaming AHK edits and other chats' Mac receipts were preserved. No commit/push was requested for this phase.

Python unit tests: **155/155 passed**. Host drift: **35 scripts, zero drift**. Seven PowerShell script parses passed; AHK validation passed before reload. The new gateway wait is additionally checked offline for immediate readiness, delayed readiness and timeout. No full reboot acceptance is inferred from these checks. Go production code did not change. The existing desktop scheduled task's original action, owner and privilege level were restored after each scoped native-context recovery.

Exact private backups include:

- Flow settings: `C:\Users\nasroht\.config\vibesetup\backups\post-reboot-20261105T084052.6550811Z`
- Native desktop settings: `C:\Users\nasroht\.config\vibesetup\backups\desktop-native-20261105T084741.9320391Z`
- Active and persistent taskbar settings: `C:\Users\nasroht\.config\vibesetup\backups\taskbar-native-20261105T085259.3338672Z`
- Gateway scripts: `C:\Users\nasroht\.config\vibesetup\backups\gateway-boot-20261105T090144.4484225Z`

Restore only the relevant files to reverse a configuration change, then relaunch that component through its owner startup mechanism. Restore only this phase's AHK comment/binding changes if necessary; do not overwrite the owner's gaming edit. Do not restore the obsolete IPC directory over a live Komorebi socket. Task XML was saved privately in ignored workspace scratch before temporary action changes. Active sync work was preserved throughout. A [machine-readable checkpoint](2026-11-05-miniwin-post-reboot.json) contains the final observations and limitations.
