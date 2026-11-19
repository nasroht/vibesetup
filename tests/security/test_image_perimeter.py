"""Offline fixtures only. No production services, firewall changes, GPU or SSH."""
import importlib.util
import json
import contextlib
import io
import errno
import os
import socket
import sys
from pathlib import Path
import subprocess
import tempfile
import threading
import unittest
from unittest.mock import Mock, patch
import urllib.request
import ast

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "templates/services"))


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, ROOT / path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


api = load("image_api_fixture", "templates/services/vibe-server.py")
check = load("image_check_fixture", "scripts/check_image_perimeter.py")


class BindingTests(unittest.TestCase):
    def test_discovers_only_tailnet_ipv4(self):
        for output, valid in [("100.96.121.73\n", True), ("192.168.1.2", False),
                              ("", False), ("garbage", False),
                              ("0.0.0.0", False), ("127.0.0.1", False),
                              ("::1", False), ("100.1.2.3", False),
                              ("100.96.121.73\n192.168.1.2", False)]:
            with self.subTest(output=output), patch.object(api.Path, "is_file", return_value=False), \
                 patch.object(api.shutil, "which", return_value="tailscale"), \
                 patch.object(api.subprocess, "run", return_value=Mock(stdout=output)) as run:
                if valid:
                    self.assertEqual(api.discover_tailscale_ipv4(), "100.96.121.73")
                    self.assertEqual(run.call_args.args[0], ["tailscale", "ip", "-4"])
                    self.assertEqual(run.call_args.kwargs["timeout"], 5)
                else:
                    with self.assertRaises(ValueError):
                        api.discover_tailscale_ipv4()

    def test_missing_cli_fails_closed(self):
        with patch.object(api.Path, "is_file", return_value=False), \
             patch.object(api.shutil, "which", return_value=None):
            with self.assertRaises(RuntimeError):
                api.discover_tailscale_ipv4()

    def test_discovery_refreshes_address_and_propagates_cli_failure(self):
        with patch.object(api.Path, "is_file", return_value=False), \
             patch.object(api.shutil, "which", return_value="tailscale"), \
             patch.object(api.subprocess, "run", side_effect=[Mock(stdout="100.96.121.73"),
                 Mock(stdout="100.96.121.74"), subprocess.CalledProcessError(1, "tailscale")]):
            self.assertEqual(api.discover_tailscale_ipv4(), "100.96.121.73")
            self.assertEqual(api.discover_tailscale_ipv4(), "100.96.121.74")
            with self.assertRaises(subprocess.CalledProcessError):
                api.discover_tailscale_ipv4()

    def test_maintenance_gate_precedes_discovery_and_binding(self):
        with patch.object(api, "MAINTENANCE_FILE") as marker, \
             patch.object(api, "discover_tailscale_ipv4") as discovery, \
             patch.object(api, "ImageHTTPServer") as factory:
            marker.exists.return_value = True
            with self.assertRaises(RuntimeError):
                api.main()
            discovery.assert_not_called()
            factory.assert_not_called()

    def test_stale_address_failure_releases_loopback(self):
        first = Mock(server_address=("127.0.0.1", 8801))
        with patch.object(api, "ImageHTTPServer", side_effect=[first, OSError(errno.EADDRNOTAVAIL, "stale IP")]):
            with self.assertRaises(OSError):
                api.create_servers(8801, "100.96.121.73")
        first.server_close.assert_called_once()

    def test_failed_cli_does_not_open_listener(self):
        with patch.object(api, "discover_tailscale_ipv4", side_effect=subprocess.TimeoutExpired("tailscale", 5)), \
             patch.object(api, "ImageHTTPServer") as factory, patch.object(api.sys, "argv", ["vibe-server.py", "8801"]):
            with self.assertRaises(subprocess.TimeoutExpired):
                api.main()
            factory.assert_not_called()

    def test_binds_loopback_and_tailnet_same_port_same_handler(self):
        with patch.object(api, "ImageHTTPServer") as factory:
            factory.return_value.server_address = ("127.0.0.1", 8801)
            servers = api.create_servers(8801, "100.96.121.73")
            self.assertEqual(len(servers), 2)
            self.assertEqual([call.args for call in factory.call_args_list], [
                (("127.0.0.1", 8801), api.VibeImgServer),
                (("100.96.121.73", 8801), api.VibeImgServer)])

    def test_non_tailnet_address_rejected_before_binding(self):
        with patch.object(api, "ImageHTTPServer") as factory:
            for host in ("0.0.0.0", "192.168.86.31", "127.0.0.1", "::"):
                with self.subTest(host=host), self.assertRaises(ValueError):
                    api.create_servers(8801, host)
            factory.assert_not_called()

    def test_partial_bind_failure_closes_first_socket(self):
        first = Mock(server_address=("127.0.0.1", 8801))
        with patch.object(api, "ImageHTTPServer", side_effect=[first, OSError("busy")]):
            with self.assertRaises(OSError):
                api.create_servers(8801, "100.96.121.73")
        first.server_close.assert_called_once()
        first.serve_forever.assert_not_called()


class HttpCompatibilityTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(dir=ROOT)
        self.patches = [patch.object(api, "TEMP_DIR", Path(self.temp.name)),
                        patch.object(api, "server_log"), patch.object(api, "archive_generation"),
                        patch.dict(os.environ, {"VIBE_IMAGE_ADMISSION": "closed"}),
                        patch.object(api.subprocess, "run", side_effect=AssertionError("No real subprocesses"))]
        for item in self.patches:
            item.start()
        # Generation is a byte fixture, never a real PowerShell/GPU invocation.
        def fake_generation(handler, mode, prompt, output, ratio, steps, input_path=None):
            Path(output).write_bytes(b"fixture-image")
        self.generation = patch.object(api.VibeImgServer, "run_ps_vibe", side_effect=fake_generation)
        self.generation_mock = self.generation.start()
        self.server = api.ThreadingHTTPServer(("127.0.0.1", 0), api.VibeImgServer)
        self.thread = threading.Thread(target=self.server.serve_forever, daemon=True)
        self.thread.start()
        self.url = "http://127.0.0.1:" + str(self.server.server_port)
        self.opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))

    def tearDown(self):
        self.server.shutdown()
        self.server.server_close()
        self.thread.join()
        self.generation.stop()
        for item in reversed(self.patches):
            item.stop()
        self.temp.cleanup()

    def request(self, path, data=None):
        payload = None if data is None else json.dumps(data).encode()
        req = urllib.request.Request(self.url + path, data=payload,
                                     headers={"Content-Type": "application/json"})
        with self.opener.open(req, timeout=3) as response:
            self.assertEqual(response.status, 200)
            return response.read()

    def request_error(self, path, data=None):
        payload = None if data is None else json.dumps(data).encode()
        req = urllib.request.Request(self.url + path, data=payload,
                                     headers={"Content-Type": "application/json"})
        with self.assertRaises(urllib.error.HTTPError) as raised:
            self.opener.open(req, timeout=3)
        error = raised.exception
        try:
            return error.code, error.read().decode("utf-8", errors="replace")
        finally:
            error.close()

    def test_health_models_and_browser_routes(self):
        health = json.loads(self.request("/health"))
        self.assertEqual(health["node"], "miniwin")
        self.assertEqual(health["image_generation"], "disabled_pending_security_and_ownership_acceptance")
        self.assertEqual(json.loads(self.request("/v1/models"))["data"], [])
        self.assertIn(b"<html", self.request("/"))
        for path in ("/generate?prompt=fixture&mode=generate", "/wallpaper?prompt=fixture"):
            code, body = self.request_error(path)
            self.assertEqual(code, 503)
            self.assertIn("admission is closed", body)

    def test_webui_flux_openai_contract(self):
        code, body = self.request_error("/v1/images/generations", {
            "model": "FLUX.2-Klein-4B", "prompt": "fixture", "size": "1024x1024"})
        self.assertEqual(code, 503)
        self.assertIn("admission is closed", body)

    def test_post_generate_and_edit_contracts(self):
        for path, data in (("/generate", {"prompt": "fixture"}),
                           ("/edit", {"prompt": "fixture", "image": "aW1hZ2U="})):
            code, body = self.request_error(path, data)
            self.assertEqual(code, 503)
            self.assertIn("admission is closed", body)
        self.generation_mock.assert_not_called()

    def test_checker_detects_open_lan_port_and_unrelated_control(self):
        control = api.ThreadingHTTPServer(("127.0.0.1", 0), api.VibeImgServer)
        thread = threading.Thread(target=control.serve_forever, daemon=True)
        thread.start()
        try:
            results = check.validate([self.url], ["127.0.0.1"], self.server.server_port,
                                     [f"http://127.0.0.1:{control.server_port}/health"])
            self.assertTrue(results[0]["passed"])
            self.assertFalse(results[1]["passed"], "A reachable LAN endpoint must fail isolation")
            self.assertTrue(results[2]["passed"])
        finally:
            control.shutdown()
            control.server_close()
            thread.join()

    def test_image_health_cannot_count_as_unrelated_control(self):
        results = check.validate([self.url], [], self.server.server_port, [self.url + "/health"])
        self.assertFalse(results[-1]["passed"])

    def test_existing_listener_is_not_displaced_by_image_start(self):
        before = self.request("/health")
        with self.assertRaises(OSError):
            api.create_servers(self.server.server_port, "100.96.121.73")
        self.assertEqual(self.request("/health"), before)

    def test_unrelated_python_listener_survives_rejected_binding(self):
        before = self.request("/health")
        with self.assertRaises(ValueError):
            api.create_servers(0, "192.168.86.31")
        self.assertEqual(self.request("/health"), before)


class ClientAndIsolationTests(unittest.TestCase):
    def test_dual_listener_fixture_excludes_third_address(self):
        # Simulate the tailnet NIC on a second loopback address, NOT the real tailnet.
        real_factory = api.ImageHTTPServer
        def fixture_factory(address, handler):
            host, port = address
            if host == "100.96.121.73":
                host = "127.0.0.2"
            return real_factory((host, port), handler)
        with patch.object(api, "ImageHTTPServer", side_effect=fixture_factory), \
             patch.object(api, "server_log"):
            servers = api.create_servers(0, "100.96.121.73")
            threads = [threading.Thread(target=s.serve_forever, daemon=True) for s in servers]
            for thread in threads:
                thread.start()
            try:
                port = servers[0].server_port
                results = check.validate([f"http://127.0.0.1:{port}", f"http://127.0.0.2:{port}"],
                                         ["127.0.0.3"], port, [])
                self.assertTrue(all(r["passed"] for r in results), results)
            finally:
                for server in servers:
                    server.shutdown()
                    server.server_close()
                for thread in threads:
                    thread.join()

    def test_mac_cli_uses_ssh_not_image_http(self):
        mac = load("mac_image_fixture", "templates/apps/vibe-img-mac.py")
        with patch.object(mac.sys, "argv", ["vibe-img", "generate", "fixture", "--dry-run"]), \
             patch.object(mac.subprocess, "run", return_value=Mock(returncode=0)) as run, \
             patch.object(mac, "notify"), contextlib.redirect_stdout(io.StringIO()):
            mac.main()
        commands = [call.args[0] for call in run.call_args_list]
        self.assertTrue(any(cmd[0] == "ssh" and "win" in cmd for cmd in commands))
        self.assertFalse(any("8801" in str(cmd) or "8800" in str(cmd) for cmd in commands))


class ValidationTests(unittest.TestCase):
    def test_renderer_runtime_bundle_is_complete(self):
        tree = ast.parse((ROOT / "scripts/render_configs.py").read_text(encoding="utf-8"))
        bundle = next(ast.literal_eval(node.value) for node in ast.walk(tree)
                      if isinstance(node, ast.Assign) and any(isinstance(t, ast.Name) and t.id == "win_files" for t in node.targets))
        self.assertTrue({"vibe-server.py", "image_admission.py", "sdxl_runner.py", "run-vibe-server.ps1", "start-vibe-server.ps1", "gpu-guard.ps1"} <= set(bundle))

    def test_dead_server_never_passes_isolation(self):
        with patch.object(check, "health", side_effect=OSError("down")), \
             patch.object(check.socket, "create_connection", side_effect=OSError("refused")):
            self.assertFalse(any(r["passed"] for r in check.validate(["http://fixture"], ["fixture-lan"], 8801, [])))

    def test_blocked_socket_with_healthy_allowed_endpoint_passes(self):
        with patch.object(check, "health"), \
             patch.object(check.socket, "create_connection", side_effect=ConnectionRefusedError(errno.ECONNREFUSED, "refused")):
            self.assertTrue(all(r["passed"] for r in check.validate(["http://fixture"], ["fixture-lan"], 8801, [])))

    def test_dns_route_and_permission_errors_fail_isolation(self):
        for error in [socket.gaierror("bad DNS"), OSError(errno.ENETUNREACH, "no route"), PermissionError("denied")]:
            with self.subTest(error=error), patch.object(check, "health"), \
                 patch.object(check.socket, "create_connection", side_effect=error):
                result = check.validate(["http://100.96.121.73:8801"], ["192.168.86.31"], 8801, [])[-1]
                self.assertFalse(result["passed"])
                self.assertEqual(result["outcome"], "indeterminate")

    def test_required_categories_do_not_confuse_loopback_and_tailnet(self):
        with patch.object(check, "health"):
            results = check.validate(["http://127.0.0.1:8801"], [], 8801, [])
        check.require_checks(results, ["loopback", "tailscale", "lan", "control"])
        self.assertEqual({r["target"] for r in results if r["check"] == "required"}, {"tailscale", "lan", "control"})

    def test_control_generation_path_is_never_requested(self):
        with patch.object(check, "health"), patch.object(check, "reader") as opener:
            result = check.validate(["http://127.0.0.1:8801"], [], 8801, ["http://127.0.0.1:8080/generate?prompt=test"])[-1]
            self.assertFalse(result["passed"])
            opener.assert_not_called()

    def test_checker_rejects_generation_paths(self):
        with self.assertRaises(ValueError):
            check.health("http://fixture/generate?prompt=test", 1)


if __name__ == "__main__":
    unittest.main()
