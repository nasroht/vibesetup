# Second reboot and earlier desktop startup

Owner-authorized desktop recovery and appearance changes, 2026-11-05. Cold-boot acceptance of the new launcher remains pending the owner's next reboot.

## Observed after reboot

- Boot: 2026-11-05T10:23:10.5000000+01:00. Gateway startup waited for its Tailscale address and reached application startup successfully. LM Studio, gateway catalogue, WebUI and image HTTP health checks passed. Qwen was loaded at context 24576.
- Komorebi was absent and YASB offline. Recovery through the existing owner interactive scheduled task produced one monitor and six workspaces; YASB connected. The exact initial failure cause remains unproven.
- Flow Launcher started without a new native hotkey registration error. TranslucentTB remains absent. Paseo remains IDE-launched; its port was not listening.
- Resumed email sync in a visible Windows Terminal (wrapper 23260, child 27620). CalendarSync's periodic task returned 0; the earlier inspected summary reported 114 skipped and no changes. Recheck after the next reboot and start email sync only if absent.

## Deployed changes

`templates/configs/windows/launch_workspaces.vbs` is copied to `C:\Users\nasroht\launch_workspaces.vbs`. It preserves a healthy manager, starts a missing manager with bounded readiness checks, logs safe startup messages in `~/.config/vibesetup/desktop-startup.log`, and starts YASB before optional app warm-up. Blanket termination of unrelated AutoHotkey processes was removed. A compile-only `/validate` switch exits before operational actions.

Existing task `VibeSetup-Launch-WM` now has an immediate owner-logon trigger and direct `wscript.exe //B //NoLogo` action, three one-minute failure retries, and IgnoreNew instance behavior. Principal remains nasroht / Interactive / Limited; no stored password or privilege changes. The duplicate HKCU Run `VibeSetup-WM` entry was removed after task verification. GUI components require the signed-in interactive desktop; this is not a pre-login SYSTEM service.

Through Windows Settings, selected the current desktop image `C:\Users\nasroht\Documents\Projects GH\catppuccin-wallpapers\misc\comfy-home.png` for the lock screen. The preview visibly changed to the selected image. “Show the lock screen background picture on the sign-in screen” was already On and remains On. Previous picture was Windows blue bloom. Actual sign-in display awaits the reboot test.

## Verification

- `cscript.exe //B //NoLogo <live-launcher> /validate`: exit 0.
- Native owner-context warm readiness integration: exit 0; existing Komorebi PID 10332 unchanged. This tests reuse, not cold startup.
- `python -m unittest discover -s tests -p "test_*.py"`: 155/155 passed with host access. Initial sandboxed run stalled and was interrupted before this successful rerun.
- `python scripts/render_configs.py --check-drift`: 35 scripts, 0 drift.
- `git diff --check`: passed. No commit/push in this phase. Unrelated AHK gaming edits, agent deletion and other chats' Mac reports were preserved.

## Rollback and next acceptance

Exact pre-change task XML, HKCU Run value JSON and live VBS are backed up at `C:\Users\nasroht\.config\vibesetup\backups\early-desktop-20261105T103822`. Restore the saved task XML under the same owner and its saved Run value together with the VBS if rollback is needed. The earlier launcher backup also remains under `desktop-boot-retry-20261105T092913.5353139Z`. Select blue bloom in Settings to undo the lock-screen picture.

After the owner says “I am back”: compare boot/logon times with desktop-startup.log; inspect task LastTaskResult and manager state through native owner context; confirm YASB connected and six workspaces; check gateway/Tailscale and app health, Flow startup log, CalendarSync, and email sync. Ask for the owner's observed sign-in picture and desktop timing. Do not claim cold-boot success until observed.
