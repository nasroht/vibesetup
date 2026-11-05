# TranslucentTB retirement — 5 November 2026

The owner requested uninstalling TranslucentTB, preserving its configuration in GitHub, watching [issue 1394](https://github.com/TranslucentTB/TranslucentTB/issues/1394) weekly and committing/pushing the work. This supersedes the installed-state observation in the earlier [post-reboot receipt](2026-11-05-miniwin-post-reboot.md).

## Installed result

Scoop uninstalled the owner-local `translucenttb` 2026.2 package without purging persistent data. Verification found no running TranslucentTB process and no installed executable. Scoop removed its Start menu shortcut and current-version junction. `templates/configs/windows/translucenttb.json` remains in the repository, and `~/scoop/persist/translucenttb/settings.json` remains locally. The live and template `launch_workspaces.vbs` no longer start TranslucentTB. Other desktop applications, email sync and CalendarSync were not stopped by the uninstall.

Exact pre-uninstall active/persistent settings and the desktop launcher were backed up under:

`C:\Users\nasroht\.config\vibesetup\backups\translucenttb-uninstall-20261105T090949.6749327Z`

The existing owner interactive desktop task was used for the scoped uninstall and restored to its original action afterward; identity and privileges were unchanged. The resolved package target was verified within `C:\Users\nasroht\scoop\apps\translucenttb` before invoking the package manager. No arbitrary directory deletion or persistent-data purge was used.

## Weekly follow-up

Created and verified the active thread automation **Watch TranslucentTB compatibility**, ID `watch-translucenttb-compatibility`. It is scheduled weekly on Thursdays at 10:00 using the app's local schedule. It checks issue 1394 and official release notes for a confirmed fix for Windows 26220.9836, compares with previous findings and reports meaningful changes. It must not reinstall software or change Windows settings automatically. The schedule is managed by the app, independently of the Git repository.

## Publication scope and rollback

Publish the miniwin pre/post-reboot receipts, gateway startup fix, shortcut ownership clarification, preserved taskbar configuration, retirement of the launcher block, README and this report. The unrelated gaming-workspace AutoHotkey change, retired-agent deletion and other chats' Mac receipts remain local; only this phase's AutoHotkey ownership comment is staged from that file.

Required publication gates are unit tests, zero host drift and staged secret scanning. Their actual results are recorded in the commit/publication response. The saved configuration is preserved for a later owner-approved reinstall after checking compatibility. To restore the application later, use its trusted package manager and the retained settings; restore its launcher block only if explicitly desired. Restoring settings alone does not install or start it. No reinstall is part of the weekly watcher.
