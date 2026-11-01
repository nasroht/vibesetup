#!/usr/bin/env python3
"""Opt-in read-only health/TCP checks; never generates images or changes services."""
import argparse
import errno
import ipaddress
import json
import socket
import sys
import urllib.error
import urllib.parse
import urllib.request


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


def reader():
    return urllib.request.build_opener(urllib.request.ProxyHandler({}), NoRedirect())


def route_kind(url):
    try:
        address = ipaddress.ip_address(urllib.parse.urlsplit(url).hostname)
        if address.is_loopback:
            return "loopback"
        if address.version == 4 and address in ipaddress.ip_network("100.64.0.0/10"):
            return "tailscale"
    except ValueError:
        pass
    return "unclassified"


def health(url, timeout):
    parts = urllib.parse.urlsplit(url)
    if parts.scheme not in ("http", "https") or parts.username or parts.password:
        raise ValueError("Use an HTTP(S) base URL without credentials")
    if parts.path not in ("", "/") or parts.query or parts.fragment:
        raise ValueError("Supply a base URL, not a generation/action path")
    with reader().open(url.rstrip("/") + "/health", timeout=timeout) as response:
        data = json.load(response)
        # This is an availability/isolation probe, not an image-admission test.
        # A deliberately closed generation gate must still report service health.
        if response.status != 200 or data.get("status") not in ("ready", "available") or data.get("node") != "miniwin":
            raise ValueError("Unexpected image API health response")


def validate(allowed, blocked, port, controls, timeout=3):
    results = []
    for url in allowed:
        try:
            health(url, timeout)
            results.append({"check": "allowed", "route": route_kind(url), "target": url, "passed": True})
        except Exception as error:
            results.append({"check": "allowed", "route": route_kind(url), "target": url, "passed": False, "error": str(error)})
    # A dead server cannot establish a successful isolation result.
    reachable = all(item["passed"] for item in results) and bool(results)
    for host in blocked:
        try:
            with socket.create_connection((host, port), timeout=timeout):
                pass
            results.append({"check": "blocked", "target": host, "passed": False, "error": "TCP accepted"})
        except OSError as error:
            # DNS failures, permission errors and no-route errors are NOT isolation proof.
            rejected = isinstance(error, (ConnectionRefusedError, TimeoutError)) or error.errno in (
                errno.ECONNREFUSED, errno.ETIMEDOUT, 10061, 10060)
            results.append({"check": "blocked", "target": host, "passed": reachable and rejected,
                            "detail": str(error), "allowed_checks_passed": reachable,
                            "outcome": "refused-or-timeout" if rejected else "indeterminate"})
    for url in controls:
        try:
            parts = urllib.parse.urlsplit(url)
            if (parts.scheme not in ("http", "https") or parts.username or parts.password or
                parts.query or parts.fragment or parts.path not in ("/health", "/healthz", "/readyz", "/status")):
                raise ValueError("Control URL must be a credential-free, read-only health path")
            image_ports = {port} | {urllib.parse.urlsplit(url).port or 80 for url in allowed}
            if (parts.port or 80) in image_ports:
                raise ValueError("Unrelated control must not use an image API port")
            with reader().open(url, timeout=timeout) as response:
                response.read(1)
                passed = response.status == 200
            results.append({"check": "unrelated-control", "target": url, "passed": passed})
        except Exception as error:
            results.append({"check": "unrelated-control", "target": url, "passed": False, "error": str(error)})
    return results


def require_checks(results, required):
    present = {r.get("route") for r in results if r["check"] == "allowed"}
    for result in results:
        if result["check"] == "blocked":
            try:
                address = ipaddress.ip_address(result["target"])
                if address.is_private and not address.is_loopback and route_kind("http://" + str(address)) != "tailscale":
                    present.add("lan")
            except ValueError:
                pass
        if result["check"] == "unrelated-control":
            present.add("control")
    for missing in set(required) - present:
        results.append({"check": "required", "target": missing, "passed": False, "error": "Missing check category"})
    return results


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--allowed-url", action="append", required=True,
                        help="Image API base URL; repeat for loopback/tailnet")
    parser.add_argument("--blocked-host", action="append", default=[], help="LAN address to TCP-check")
    parser.add_argument("--port", type=int, default=8801)
    parser.add_argument("--control-url", action="append", default=[],
                        help="Known read-only HTTP 200 health URL of unrelated service; run before/after")
    parser.add_argument("--timeout", type=float, default=3)
    parser.add_argument("--require-check", action="append", default=[],
                        choices=["loopback", "tailscale", "lan", "control"])
    args = parser.parse_args()
    if not 1 <= args.port <= 65535 or args.timeout <= 0:
        parser.error("Port/timeout out of range")
    results = validate(args.allowed_url, args.blocked_host, args.port, args.control_url, args.timeout)
    require_checks(results, args.require_check)
    print(json.dumps(results, indent=2))
    return 0 if all(result["passed"] for result in results) else 1


if __name__ == "__main__":
    sys.exit(main())
