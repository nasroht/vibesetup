## Current version-matched provisioning review — 2026-10-31T12:41:50.345565+00:00

Installed CLI is still0.166.0 and the selected sandbox implementation is elevated. Read-only `codex sandbox --help` advertises uninstall/help and a generic command argv, but not the setup subcommand shown by current official documentation. Do not execute that documentation example blindly on this binary or treat it as verified support. Review a version-matched administrator provisioning path and its machine-wide account/firewall/logon-right effects before requesting exact setup authorization. No setup, upgrade, switch to another sandbox/executor, native child retry or scheduler change was performed.

[Official Windows sandbox guidance](https://learn.chatgpt.com/docs/windows/windows-sandbox) describes administrator-approved legacy provisioning and non-administrator sandbox commands. [Command permissions](https://learn.chatgpt.com/docs/permissions) and the [configuration reference](https://learn.chatgpt.com/docs/config-file/config-reference) separate network permission from proxy enforcement. Local exact IP rules do not require broad private-network allowance. These docs do not authorize bypassing trial020's existing launch denial. Evidence: results/native-worker-supported-path-review-040.json under the architecture mission.


# Scheduled Codex access — 2026-10-31

Status: **version compatibility updated; network access remains blocked**.
The user confirmed this concerns MINIWIN's five-hour VibeSetup Windows task.
Keep workspace-write. Never retry trial 020 through another executor, shell,
identity, sandbox, or permission mechanism.

## Verified evidence

- Saved native run `20261031T094435584926Z-c9f84919/summary.json` reports slot 6,
  non-manual execution at 10:44:35 Oslo, non-elevated identity,
  NO_ELIGIBLE_WORK, exit 0 and zero inference. Task invocation is recorded;
  current triggers were not independently verified because Get-ScheduledTask
  and Get-ScheduledTaskInfo both returned Access denied / 0x80041003.
- Trial `s1-worker-proxy-trial-020` failed before its first command:
  `orchestrator_helper_launch_canceled: ShellExecuteExW failed to launch setup helper: 1223`.
  Its outer CLI exit code 0 does not establish success. Neither network probe ran.
- `.codex/.sandbox/sandbox.2026-10-30.log` at 23:39:41 records:
  `sandbox setup required: offline firewall settings changed
  (stored_ports=[], desired_ports=[3128, 8081], stored_allow_local_binding=false,
  desired_allow_local_binding=false)`.
  This points to native proxy provisioning as a prerequisite. The evidence
  does not establish who canceled the helper or why.
- Installed CLI currently reports 0.166.0. The worker previously required an
  exact 0.165.0 match. Idle runs return before authentication/version checks,
  so successful idle runs did not validate the installed CLI for actual work.
- User config selects `windows.sandbox="elevated"`. This names the sandbox
  implementation; the scheduled workload remains non-elevated.

## Version change implemented

`scripts/codex_mission_worker.py` now accepts stable `codex-cli X.Y.Z` versions
at or above 0.165.0, using numeric version comparison. Future stable releases
no longer require a pin update. Older, malformed, prerelease and failed
version responses stop before login. Existing ChatGPT-only authentication,
custom-provider checks, workspace-write and approval_policy never remain.
`scheduler/config.json` now describes the minimum-version policy instead of
an obsolete exact expected version. No automatic installer or upgrade runs.
Acceptance of a version does not assert that all its behaviors are verified.

Offline validation passed: 27 scheduler tests, 6 worker reactivation tests,
and 6 ownership tests. These include current/future version acceptance,
numeric ordering, invalid version rejection and preserved authentication.
The fixtures use temporary state and mocked child authentication/execution;
no live worker acceptance or gateway request was performed.

## Supported access route and remaining gates

OpenAI documents a built-in command proxy with destination allowlists.
Network permission and proxy activation are separate. Network access without
an enforcing proxy would be too broad. The existing proposal retains
workspace-write and allows only literal host `100.105.134.125`, with gateway
HTTP intended on port 4000. This host allowance does not independently limit
port, path, method or model operations. Do not add private-network wildcards
or expose SSH credentials to make it work. Named permission profiles cannot
be layered on the worker's explicit `--sandbox` command.

The documented legacy elevated sandbox supports administrator-led setup for
a specified user and Codex home. That is the supported provisioning route
to review with the administrator, not an alternative executor for retrying
the denied launch. Documentation reviewed here does not establish that an
unattended agent can approve its own canceled helper, or that the generic
setup example alone provisions the desired proxy settings.

1. Have the administrator review the native setup requirement, selected CLI,
   scheduled identity, effective policy and intended proxy configuration.
   This session cannot perform sandbox escalation. No setup, firewall, task
   identity or global permission changes have been made.
2. After provisioning is resolved and a fresh acceptance is authorized, use
   the same native execution path. Prove command startup, unauthenticated
   gateway health success and explicit rejection of a harmless disallowed
   destination. A timeout or outer CLI exit 0 is not enforcement evidence.
3. Review host-wide scope before persisting a grant. If one port/path is
   required, obtain additional reviewed enforcement. Remove disposable
   overrides on failure. No inference or remote writes in health acceptance.
4. SSH and authenticated inference remain separate. No supported narrow
   credential delegation was established. Do not copy private keys/config,
   open `.ssh`, or use another tool as a bridge around denied access.
5. Unblock only work with accepted prerequisites. Networking does not approve
   privileged inventory, image-security deployment, disruptive model tests,
   or policy-blocked experiments. Completed cases remain unchanged.

No network requests, SSH attempts, live Codex child launches, provisioning,
deployment or scheduled-task edits were performed in this investigation.
The attempt to append CODEX_REPORT.md failed patch context verification; it
was not retried, following the repository's report-write failure instruction.
This document is the current scoped handoff; previous trial artifacts and
canonical backlog remain unchanged.

## Official references

- [Command network permissions](https://learn.chatgpt.com/docs/permissions)
- [Windows sandbox setup and troubleshooting](https://learn.chatgpt.com/docs/windows/windows-sandbox)
- [Proxy configuration reference](https://learn.chatgpt.com/docs/config-file/config-reference)
