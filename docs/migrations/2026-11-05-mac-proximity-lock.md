# Mac Apple Watch proximity lock

Status: user-confirmed walk-away locking works. User prefers the monitor to remain on at lock; immediate display sleep is now disabled. Watch selection and Launch at Login were verified by SSH readback. Startup after a new login remains untested.

## Observed baseline

SSH to `mac-llm` authenticated as the existing owner `nasroht`, who also owned the console session. macOS reported 27.3 (26C5035r). Noninteractive `sudo -n true` required a password; no sudo authentication or privilege changes were attempted.

`pmset -g custom` reported display idle sleep of 10 minutes on AC and 2 minutes on battery. `sysadminctl -screenLock status` reported a 300-second lock delay. These settings were not changed. `pmset -g assertions` identified an existing owner process, PID 10469, running `caffeinate -s -d -i -m`, which prevents idle display and system sleep. Amphetamine also prevented idle system sleep. Both were preserved.

The Apple Watch was visible nearby at RSSI -40 in the Bluetooth system report. BLEUnlock and its preference domain were absent before installation.

## Applied configuration

Installed BLEUnlock 1.12.2 through the existing Homebrew installation using `HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_INSTALL_CLEANUP=1 /opt/homebrew/bin/brew install --cask bleunlock`. Homebrew completed successfully. `codesign --verify --deep --strict /Applications/BLEUnlock.app` passed, and `spctl --assess --type execute --verbose=2 /Applications/BLEUnlock.app` accepted its notarized Developer ID.

Configured the following `jp.sone.BLEUnlock` preferences. `sleepDisplay` was initially true and changed to false after the user's walk-away test and preference update:

| Key | Value | Purpose |
| --- | --- | --- |
| `unlockRSSI` | `1` | BLEUnlock's disabled-unlock sentinel |
| `lockRSSI` | `-70` | Initial departure signal threshold, requiring local calibration |
| `lockDelay` | `5` | Seconds below the threshold before locking |
| `timeout` | `30` | Seconds without a signal before locking |
| `sleepDisplay` | `false` | Leave the monitor on when locking; retain the normal idle display timer |
| `screensaver` | `false` | Use an explicit screen lock |
| `wakeWithoutUnlocking` | `true` | Additional protection against password-based automatic unlock |
| `wakeOnProximity` | `false` | Keep the display asleep on return until manually woken |
| `passiveMode` | `false` | Use the utility's default active monitoring |
| `pauseItunes` | `false` | Preserve media playback |

`defaults read jp.sone.BLEUnlock` verified these values; `open -a /Applications/BLEUnlock.app` succeeded and `pgrep -fl BLEUnlock` found the running app. No password was provided to BLEUnlock or stored by this task. Existing native Apple Watch unlock settings were not changed.

The private baseline is `/Users/nasroht/Library/Application Support/VibeSetup/mac-proximity-lock-20261105/baseline.txt` on the Mac. No production service, credential, networking or system sleep setting was changed.

## Acceptance and final preference update

The user confirmed Bluetooth consent, Apple Watch selection and Launch at Login. SSH `defaults read jp.sone.BLEUnlock` independently verified a selected device UUID and `launchAtLogin = 1`, with all configured lock-only settings retained. `pgrep -fl BLEUnlock` confirmed that the app remained running.

The user walked away and reported that the Mac locked but the monitor stayed on. They explicitly preferred this behavior, with display sleep left to the existing idle timer. Walk-away locking is therefore accepted by physical user observation; immediate display-off is no longer required.

Before changing the display preference, exported the app's existing settings to `/Users/nasroht/Library/Application Support/VibeSetup/mac-proximity-lock-20261105/before-display-sleep-disabled.plist`. Verified the exact BLEUnlock process path and PID, terminated only that application, set `sleepDisplay = false`, and reopened it. SSH readback verified `sleepDisplay = 0`, the same selected Watch, `launchAtLogin = 1`, and all previous lock-only settings. The mutation command completed successfully.

The existing idle display timeout remains 10 minutes on AC and 2 minutes on battery. The preserved `caffeinate -d` assertion can prevent those idle timeouts from taking effect; no eventual physical display-sleep timing is claimed. RSSI is a signal threshold rather than a precise distance.

A reboot/login is needed to prove startup persistence; this was not performed.

Read-only lock telemetry was inconclusive: the IORegistry extraction did not expose the requested console-session property, and `CGSessionCopyCurrentDictionary()` did not expose `CGSSessionScreenIsLocked` at the time queried. Lock acceptance comes from the user's physical observation, not these probes.

The existing five-minute macOS lock grace period remains relevant to ordinary idle sleep; BLEUnlock is configured to request an explicit lock.

## Rollback

Quit BLEUnlock from its menu, disable its Launch at Login option if enabled, then run `/opt/homebrew/bin/brew uninstall --cask bleunlock` on the Mac. Its preferences were created by this task and may be removed with `defaults delete jp.sone.BLEUnlock` after reviewing any subsequent changes. Do not use Homebrew `--zap`, blanket process termination, or restore unrelated settings. macOS permission grants can be reviewed in System Settings if desired. Keep the baseline receipt.

## Sources

- [Apple Auto Unlock documentation](https://support.apple.com/en-us/102442)
- [BLEUnlock documentation](https://github.com/ts1/BLEUnlock)
- [BLEUnlock implementation](https://github.com/ts1/BLEUnlock/blob/master/BLEUnlock/AppDelegate.swift)
- [Homebrew cask](https://github.com/Homebrew/homebrew-cask/blob/master/Casks/b/bleunlock.rb)

Repository source and generated configurations were unchanged. No commit, merge or publication was performed; repository unit tests, configuration drift and staged secret gates were not run for this host-only application setup.
