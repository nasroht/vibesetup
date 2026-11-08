# Mac native menu bar and preserved Awake controller

Date: 2026-11-05, Europe/Oslo. Scope: remove SketchyBar and its CPU, RAM and six workspace buttons; preserve Awake/caffeinate, AeroSpace and swipe overview. Host changes were explicitly authorized by the owner. No repository implementation, commit or publication was performed.

## Applied changes

- Moved the existing Remote Awake controller from `~/.config/sketchybar/plugins/remote_awake.sh` to `~/.local/bin/vibe-remote-awake.sh` on the Mac. The only script change replaces the SketchyBar update function with a no-op. Existing AC, 07:00-03:00 local-time schedule, state files, PID file and `caffeinate -s -d -i -m` behavior are retained.
- Updated the existing `~/Library/LaunchAgents/com.vibesetup.remote-awake.plist` to execute the relocated controller. Retained RunAtLoad and StartInterval=60 seconds. Re-registered only that existing user LaunchAgent; no sudo or new privileged service.
- Removed SketchyBar startup and workspace-notification hooks from `~/.aerospace.toml`. Kept all six named workspaces, keybindings, app assignments, tiling and existing 6-point gaps.
- Set `_HIHideMenuBar=false` in both global and current-host preferences, so the native menu bar remains visible on the desktop. Native fullscreen behavior was not changed.
- Stopped only the verified SketchyBar PID 902 and uninstalled only Homebrew formula `sketchybar` 2.24.1, with automatic update/cleanup disabled. Configurations were preserved for rollback; no broad file deletion or process termination.

The custom bar's Awake toggle disappeared with the bar. Awake enforcement itself continues independently; its existing controller still accepts the `toggle` argument. No replacement menu utility was installed.

## Swipe overview: no change required

SwipeAeroSpace v0.4.2 provides the workspace overview. There is no TOML override at `~/.config/swipeareospace/config.toml`, and its saved preferences do not override the default hidden-empty-workspace setting. The matching-version documentation specifies `show-empty-workspaces=false` by default.

Live AeroSpace queries returned all six names (`1:web`, `2:code`, `3:term`, `4:gaming`, `5:chat`, `6:music`), while `list-workspaces --monitor all --empty no` returned only `1:web` and `2:code`. This explains why those two appear in the overview. Per the owner's conditional instruction, the overview and swipe settings were left unchanged; it can show other workspaces as windows populate them. No additional OSD was built.

[Matching SwipeAeroSpace documentation](https://github.com/MediosZ/SwipeAeroSpace/blob/v0.4.2/Readme.md).

## Verification

- `/bin/bash -n ~/.local/bin/vibe-remote-awake.sh`: passed.
- `plutil -lint` on the staged LaunchAgent: passed.
- `aerospace reload-config --dry-run --no-gui`: passed; existing config-version 1 deprecation warning remains. Unrelated version migration was not performed.
- `aerospace reload-config --no-gui`: passed with the same warning.
- Explicit run of the relocated Awake controller after uninstall: exited 0.
- `ps` confirmed the same existing caffeinate PID 10469 and arguments before migration, after LaunchAgent reload, and after stopping/uninstalling SketchyBar. Its historical process-group ID remains 902; the live process is parented to PID 1. No caffeinate process was restarted or replaced.
- `pgrep -x sketchybar` returned no process; `/opt/homebrew/bin/sketchybar` is absent following successful Homebrew uninstall.
- Both global and current-host `_HIHideMenuBar` read back as 0.
- AeroSpace PID 871, SwipeAeroSpace PID 19371 and BLEUnlock PID 57542 remain running. All six AeroSpace workspaces remain listed.
- Final `launchctl print` verified the new controller path, 60-second interval, two completed runs and last exit code 0. This is an interval-driven one-shot job, so `state = not running` between invocations is expected.
- Final `pmset -g assertions` confirmed the existing caffeinate PID 10469 still holds its display, idle-system, AC-system and disk assertions. The Awake PID file is byte-identical to its backup.
- SwipeAeroSpace preference exports before and after are byte-identical. No SketchyBar references remain in the active AeroSpace config, Awake LaunchAgent or relocated Awake script.

Physical menu appearance, trackpad interaction and startup after a new login require user observation; no screenshot or login-cycle acceptance is claimed. Existing caffeinate display-sleep prevention remains intentional under the preservation instruction.

Repository unit tests, generated-config drift and staged secret scanning were not run for this host-only change; no commits, merges or publishing occurred. Existing unrelated working-tree changes were preserved.

## Follow-up: visibility and transparent appearance

The owner reported that the menu bar still hid after the initial desktop-only preference changes. Readback showed desktop autohide false, but global `AppleMenuBarVisibleInFullscreen=0`. On the owner's clarification to keep the native bar, set `AppleMenuBarVisibleInFullscreen=true` globally and for the current host, retained `_HIHideMenuBar=false` in both scopes, and applied `autohide menu bar=false` through System Events' supported Dock preferences scripting interface. The live scripting query returned false.

Initially enabled the native background with global `SLSMenuBarUseBlurredAppearance=true`. The owner then confirmed visibility but corrected their appearance observation and explicitly preferred transparency. Set this background key to false. Final readback: `SLSMenuBarUseBlurredAppearance=0`, `_HIHideMenuBar=0`, `AppleMenuBarVisibleInFullscreen=1`. Existing Dark appearance and system font were retained. The native bar has no supported custom font-family or arbitrary per-bar color setting; no font replacement, system patch or global transparency accessibility change was made.

Before these writes, captured each changed key's value and presence in both scopes plus the live autohide value under the private Mac backup subdirectory `appearance-fix/`. For scoped rollback, restore each recorded value or delete a key only when its corresponding `.state` records ABSENT. The owner-confirmed desktop visibility is separate from a fullscreen/login-cycle acceptance, which was not performed. Caffeinate PID 10469 remained unchanged throughout.

## Original removal backups and rollback

Private Mac backup directory: `/Users/nasroht/Library/Application Support/VibeSetup/native-menu-bar-20261105/`.

It contains the original AeroSpace config, original Awake controller and LaunchAgent, SketchyBar config, exact SketchyBar 2.24.1 executable, prior menu-bar preference values, prior SwipeAeroSpace preference export, and caffeinate identity. The old SketchyBar configuration directory is also intact. Compare current files against these task backups before any later rollback.

To restore the former setup, first restore SketchyBar through Homebrew (or use the preserved exact executable with reviewed executable paths), then restore only the saved AeroSpace config and reload it. To restore the original controller location, boot out only `com.vibesetup.remote-awake`, restore its saved LaunchAgent and bootstrap it again; its original script remains intact. Restore `_HIHideMenuBar` to the captured value 1 in both preference scopes if restoring the old hidden native bar. Validate the owner caffeinate process and AC/time eligibility throughout; never stop all caffeinate processes or delete state/PID files indiscriminately. The new controller file can remain as an inactive rollback artifact.

The preserved exact executable can be launched directly from the private backup directory for immediate bar recovery while restoring package management. Restoring the previous AeroSpace startup hooks requires the `/opt/homebrew/bin/sketchybar` executable path to exist first.
