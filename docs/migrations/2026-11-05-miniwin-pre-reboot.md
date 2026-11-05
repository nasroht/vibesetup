# miniwin pre-reboot baseline — 5 November 2026

The owner plans a reboot and requested verification and recording first. This audit changed no operational configuration and did not stop, restart, reload or load any service/model. The [JSON baseline](2026-11-05-miniwin-pre-reboot.json) records the exact capture time, last boot, health, model residency, scheduled tasks and startup gaps. Last observed boot was 3 November 2026 at 17:05:11 +01:00.

## Observed baseline

| Component | Current observation | Restart evidence |
|---|---|---|
| Tailscale and SSH | Services running | Automatic Windows service startup |
| Komorebi, AutoHotkey, Flow Launcher, YASB | Processes present | HKCU Run VibeSetup-WM invokes launch_workspaces.vbs, which starts these components |
| LiteLLM | Authenticated catalogue HTTP 200, 14 aliases | Enabled owner logon task VibeSetup-LiteLLM-Gateway |
| LM Studio | Catalogue HTTP 200; qwen3-14b loaded at 24,576 context | Enabled owner logon task VibeSetup-LMStudio-Server starts loopback API; guard recovery is separate |
| GPU guard | Task currently Running | Enabled logon trigger; nonzero last task result needs reconciliation after reboot |
| Paseo | TCP connection to 100.96.121.73:6767 succeeds | Launcher scripts exist, but no automatic-start registration found in the inspected tasks, services or startup commands |
| WebUI | /health HTTP 200 | No automatic-start registration found in the inspected tasks, services or startup commands |
| Image API | /health HTTP 200 | Guard defines Ensure-VibeServer but does not call it; no independent startup registration found |

This is a read-only startup audit, not a completed reboot acceptance. Task visibility is limited to the current administrative/tool context. HTTP health establishes endpoint availability, not successful generation. Paseo TCP proves connectivity, not authenticated chat acceptance. No paid inference or generation request was made. Get-NetTCPConnection/netstat gave incomplete listener listings despite successful HTTP probes; those listings were not used to declare services down.

Gateway and LM Studio hidden wrappers launch asynchronously. Their task returning Ready/exit 0 does not establish child-process health or supervision, even with task retries configured. Their startup depends on Windows owner login; they are not proven pre-login services. Model recovery can wait for available resources. Existing task definitions were inspected, not executed. In particular, the WebUI registration script would create and start a privileged task; it was only read.

## After reboot

1. Sign into the same nasroht Windows account and allow startup to settle.
2. Recheck Tailscale/SSH, the desktop stack, owner tasks and local HTTP endpoints against the JSON baseline. Confirm the gateway remains on its intended Tailscale address and LM Studio remains loopback-only.
3. Check loaded-model identity/context and guard logs without forcing loads, swaps or eviction. Resource waits must remain distinct from startup errors.
4. Check Paseo connectivity and saved-session visibility, WebUI health, image health and Super + <. Active commands/generations should not be assumed to resume merely because a chat is saved.
5. Record actual boot/login timestamps, time to readiness, errors and any manual recovery. Do not register new tasks or restart working services merely to make the comparison pass.

Paseo, WebUI and image autostart remain unconfirmed. The owner can choose a controlled reboot test now, with possible manual recovery, or address those gaps in a separately bounded startup change before rebooting. This audit did not alter the existing AutoHotkey working-tree edit or retired-agent deletion. Only evidence files and a report append were written; no software tests were needed for the read-only audit. Rollback of operational state is unnecessary.
