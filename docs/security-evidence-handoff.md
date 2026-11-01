# Controlled security evidence handoff

2026-10-31. Status: **collection kit prepared; privileged evidence not received**.
The security inspection remains BLOCKED. Neither collector has been run against
live security configuration by Codex. This procedure needs no scheduler privilege
change and does not install or modify that agent.

The user subsequently authorized granting the scheduled agent administrator
access. That change was **not applied**: this session cannot elevate under its
managed permissions. There is also a repository compatibility gate:
`scripts/codex_mission_worker.py` rejects an elevated live worker at lines 428–429,
and `scripts/install_codex_scheduler.ps1` verifies `RunLevel Limited`. Changing
only the Task Scheduler privilege checkbox would leave the worker incompatible.
A privilege migration would require deliberate worker/installer acceptance
changes, administrator execution, and verification; it would not override the
managed Codex sandbox. The operator export procedure below remains usable.

## What is established

Repository evidence records denied Windows ActiveStore/listener/identity queries
(`overnight/architecture-confidence/evidence/s3-security-delta-001/`) and an
October 30 Mac application-firewall query reporting disabled
(`evidence/s4-blocker-final-015/mac-firewall.json`, under the same mission).
The consolidated queue also records October 30 LAN access to image `/health`
on 8801. These are historical observations, not fresh acceptance evidence.
PF, effective Windows rules, complete task ownership and current tailnet policy
remain unverified. A task principal says who runs it; its security descriptor
says who owns it and can modify it. Both are required.

## One-time operator collection

An existing administrator reviews the collectors and runs them in a session they
control. Use an administrator-owned reviewed copy if the checkout can be modified
by other processes. Do not register a task, grant agent privileges, change
execution policy, install software, or add firewall/Tailscale rules to collect.
If a command is denied, retain its failure and stop that dependency; do not try
another identity or executor to work around the denial.

**Windows / MINIWIN:** in an already elevated PowerShell 7 session, from this
checkout, choose a new directory beneath an existing private local parent:

```powershell
pwsh -NoProfile -File .\scripts\Export-SecurityEvidence.ps1 -OutputDirectory "$env:LOCALAPPDATA\VibeSecurityEvidence-20261031"
```

The script creates that directory and restricts its ACL to the collecting user
and SYSTEM before writing evidence. It reads all enabled ActiveStore rules,
including broad rules, with policy sources and port/address/application/service/
interface/security filters; profiles, interface categories and IPv4/IPv6 binds;
service principals; task run identities, task security descriptors and task-file
ACLs; and TCP/UDP listener process owners. Collection errors are explicit and
produce exit code 2, not a clean inspection result. No task arguments, raw XML,
service command lines, process command lines or environment values are exported.

Because task arguments are omitted, also provide an operator-reviewed mapping of
the relevant task names to their launcher/script/config paths (without arguments
or secrets). For each referenced file and containing directory, collect owner
and SDDL using `Get-Acl -LiteralPath '<reviewed-path>' | Select-Object Path,Owner,Sddl`.
Include referenced interpreter/service executable paths if required for the
relevant AI services. This is necessary to assess whether a less privileged
account can replace code run by SYSTEM. Do not infer safe script ownership from
the task-file ACL. Metadata for all visible tasks/services avoids depending on
task-name guesses; it does not certify omitted referenced files or drivers.

**Mac / mac-llm:** an existing Mac administrator reviews and places
`scripts/export_mac_security_evidence.py` locally, checks the installed
`man pfctl`, and runs the reviewed local file in an administrator-owned session.
For example, after verifying the local copy and using an existing Python 3:

```bash
sudo /absolute/path/to/python3 /absolute/path/to/export_mac_security_evidence.py /private/tmp/VibeSecurityEvidence-20261031
```

This is an operator command, not authorization for Codex to invoke sudo or copy
files to the Mac. The new output directory is mode 0700, files 0600. Collection
reads PF enabled state, main and recursively selected anchor filter/NAT rules,
anchor/table names, application-firewall state/rules, TCP listeners and forwarding
flags. Each command records its exit status; unsupported macOS PF flags remain
failures, since BSD versions differ. No PF state/connection table is dumped.

If rules reference tables, supply the relevant main/anchor table contents via
the read-only command below, recording the exact anchor, table, timestamp and
exit code. Omit `-a` for the main ruleset. Resolve every table that affects the
audited paths before claiming policy completeness:

```bash
sudo /sbin/pfctl -a '<exact-anchor>' -t '<exact-table>' -T show
```

Never use PF enable/disable, load, flush, kill, zero or table mutation commands
for this inspection. Root access belongs to the human collector only.

## Tailscale administrator export

Use the existing admin console's Access controls view. Copy the current policy
file without saving policy edits. Supply a sanitized complete policy where
possible. If scoped, identify every omitted section and attest that omitted
rules cannot match these hosts, ports, users, groups, tags or subnet routes;
otherwise the policy assessment stays incomplete.

Preserve all matching `grants` and legacy `acls`, including wildcard and broad
port/protocol rules, `ssh`, `nodeAttrs` (including Funnel), `autoApprovers`,
`tagOwners`, groups, host aliases, IP sets, posture definitions/defaults and
any referenced selectors or capabilities. Keep rule ordering and absent versus
empty sections. Do not invent a deny rule or remove a broad allow during
sanitization. Tailscale policy is HuJSON; a strict JSON parser is not sufficient.

Provide only the MINIWIN/mac-llm device records needed to resolve that policy:
stable aliases, applicable tags/owner aliases, IPv4/IPv6 tailnet address aliases,
approved/advertised subnet routes, sharing status and relevant posture results.
Record policy revision (if shown), capture time UTC, collector role, and scope.
Also include reviewed Serve/Funnel status for both hosts, or mark unavailable.
Do not export API keys, auth keys, cookies, device private keys, debug prefs or
raw netmaps. No new integration credentials are needed.

Initial audited TCP ports are SSH 22, LM Studio 1234, dispatcher 1235, gateway
4000, Open WebUI 8080, ComfyUI 8188 and image API 8801. Include additional ports
if the fresh bind inventory or routes identify related services. Cover IPv4,
IPv6, direct tailnet and routed LAN paths. An empty Serve/Funnel result says
nothing about ordinary ACL/grant access or router port forwarding.

## Sanitize and deliver

Collectors produce **private, unreviewed** staging, not automatically safe output.
Keep staging outside the repository and outside the scheduled worker's inputs.
Review a separate copy before supplying it to Codex. Use stable aliases for
private users, hostnames, paths, group identities and addresses; preserve SYSTEM,
service identity distinctions, well-known SID semantics, ACL rights, address
families, network containment/overlap, interface classes, ports and rule joins.
Do not replace several distinct identities with the same redaction. Keep the
private alias map locally; include only the semantic relationships needed for
the inspection. Record unknown redactions as limitations rather than guessing.

Add a handoff receipt specifying collector role, host alias, UTC capture window,
original manifest hashes, files removed/changed, redaction method, failed sections,
policy scope and a fresh SHA256 list for the sanitized files. Original hashes
will not match edited files; retain both sets rather than claiming unchanged
provenance. Hashes establish file integrity, not authenticity of the collector.

Place the reviewed copy at `security-evidence-private/<capture-id>/` in this
checkout, or supply its exact readable local path. That directory is Git-ignored
and must not be added as a worker input. Do not commit the private originals or
the alias map. The collector's output directory must be new on every run.

## Completion criteria

Codex will verify the supplied receipt, hashes, section results, policy closure
and capture freshness; correlate binds to processes, services, task principals,
ownership and referenced-file ACLs; and evaluate effective Windows filters and
PF rules/tables together with tailnet access. Failed or missing sections stay
UNKNOWN/BLOCKED. Query success alone is not proof of isolation.

Record each service's intended callers and allowed network paths. Obtain bounded,
read-only connection/health checks from the relevant LAN and tailnet sources,
and router/port-forward evidence or an authorized external check for any claim
about public reachability. Do not call image generation or WebUI command actions.
The final report must distinguish repository evidence, administrator-supplied
evidence and directly verified observations. Only reconcile the canonical
security blockers after those acceptance criteria are met. Policy deployment or
task/service changes require a separate concrete review.

## References

- [Microsoft ActiveStore and rule associations](https://learn.microsoft.com/en-us/powershell/module/netsecurity/get-netfirewallrule?view=windowsserver2025-ps)
- [Microsoft associated port filters](https://learn.microsoft.com/en-us/powershell/module/netsecurity/get-netfirewallportfilter?view=windowsserver2025-ps)
- [PF query/anchor semantics](https://man.openbsd.org/pfctl) (the installed Mac manual controls supported flags)
- [Tailscale policy syntax](https://tailscale.com/docs/reference/syntax/policy-file)
