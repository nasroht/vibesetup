"""Operator-run Mac read-only evidence collector; never invokes sudo itself.

Only output files are written. No state table, environment, launch arguments,
credentials or Tailscale netmap is collected. Review output before sharing.
"""
import argparse
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys


COMMANDS = {
    "os-version": ["/usr/bin/sw_vers"],
    "pf-status": ["/sbin/pfctl", "-s", "info"],
    "pf-main-rules": ["/sbin/pfctl", "-v", "-s", "rules"],
    "pf-anchor-rules": ["/sbin/pfctl", "-a", "*", "-v", "-s", "rules"],
    "pf-main-nat": ["/sbin/pfctl", "-s", "nat"],
    "pf-anchor-nat": ["/sbin/pfctl", "-a", "*", "-s", "nat"],
    "pf-anchors": ["/sbin/pfctl", "-a", "*", "-s", "Anchors"],
    "pf-main-tables": ["/sbin/pfctl", "-s", "Tables"],
    "pf-anchor-tables": ["/sbin/pfctl", "-a", "*", "-s", "Tables"],
    "application-firewall": ["/usr/libexec/ApplicationFirewall/socketfilterfw", "--getglobalstate"],
    "application-block-all": ["/usr/libexec/ApplicationFirewall/socketfilterfw", "--getblockall"],
    "application-stealth": ["/usr/libexec/ApplicationFirewall/socketfilterfw", "--getstealthmode"],
    "application-rules": ["/usr/libexec/ApplicationFirewall/socketfilterfw", "--listapps"],
    "tcp-listeners": ["/usr/sbin/lsof", "-nP", "-iTCP", "-sTCP:LISTEN"],
    "ipv4-forwarding": ["/usr/sbin/sysctl", "net.inet.ip.forwarding"],
    "ipv6-forwarding": ["/usr/sbin/sysctl", "net.inet6.ip6.forwarding"],
}


def now():
    return datetime.now(timezone.utc).isoformat()


def capture(command):
    record = {"command": command, "observed_at": now()}
    try:
        result = subprocess.run(command, capture_output=True, text=True, timeout=30, check=False)
        record.update(status="collected" if result.returncode == 0 else "failed",
                      exit_code=result.returncode, stdout=result.stdout, stderr=result.stderr)
    except (OSError, subprocess.TimeoutExpired) as error:
        # No partial output or exception text: either could contain private data.
        record.update(status="failed", error_type=type(error).__name__)
    return record


def collect(output):
    os.umask(0o077)
    output.mkdir(mode=0o700, parents=False, exist_ok=False)
    manifest = {"schema_version": 1, "platform": "macos", "host_alias": "mac-llm",
                "started_at": now(), "review_state": "PRIVATE_UNREVIEWED", "files": []}
    failures = []
    for name, command in COMMANDS.items():
        record = capture(command)
        data = (json.dumps(record, indent=2) + "\n").encode()
        path = output / (name + ".json")
        path.write_bytes(data)
        manifest["files"].append({"name": path.name, "sha256": hashlib.sha256(data).hexdigest(),
                                  "status": record["status"]})
        if record["status"] != "collected":
            failures.append(name)
    manifest.update(finished_at=now(), failed_sections=failures, limitations=[
        "Table contents require separately reviewed pfctl -a ANCHOR -t TABLE -T show exports.",
        "Validate flags against the installed macOS man pfctl; unsupported commands remain failed.",
        "No atomic snapshot, reachability test, router export or tailnet policy proof.",
        "Paths, addresses and identities require human sanitization before sharing."])
    (output / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n")
    return 2 if failures else 0


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path, help="new directory under an existing private parent")
    args = parser.parse_args()
    if sys.platform != "darwin" or os.geteuid() != 0:
        parser.error("Run manually on the Mac in an administrator-owned session; no self-elevation.")
    return collect(args.output)


if __name__ == "__main__":
    raise SystemExit(main())
