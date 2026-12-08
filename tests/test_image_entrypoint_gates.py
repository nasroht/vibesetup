"""Offline contracts for permanently closed image generation entrypoints."""
import importlib.util
import os
from io import BytesIO
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
TEMPLATES = ROOT / "templates"
sys.path.insert(0, str(TEMPLATES / "services"))

import image_admission


def load_server():
    spec = importlib.util.spec_from_file_location("vibe_server_gate_fixture", TEMPLATES / "services" / "vibe-server.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class ImageEntrypointGateTests(unittest.TestCase):
    def test_shared_admission_is_closed_when_configured(self):
        with patch.dict(os.environ, {"VIBE_IMAGE_ADMISSION": "closed"}):
            with self.assertRaises(image_admission.ImageAdmissionClosed):
                image_admission.require_live_image_admission("test")

    def test_shared_admission_succeeds_when_open(self):
        with patch.dict(os.environ, {"VIBE_IMAGE_ADMISSION": "enabled"}):
            # should not raise
            image_admission.require_live_image_admission("test")

    def test_server_generation_entrypoints_return_503_before_side_effects(self):
        module = load_server()

        class FakeServer(module.VibeImgServer):
            def send_error(self, code, message=None, explain=None):
                self.errors.append((code, message))

            def send_response(self, code, message=None):
                self.response_code = code

            def send_header(self, key, value):
                return None

            def end_headers(self):
                return None

        methods = (
            ("handle_generation", ("sentinel", "generate", "1:1", "4")),
            ("handle_openai_generation", ("sentinel",)),
            ("handle_sdxl_generation", ("sentinel",)),
        )
        with patch.dict(os.environ, {"VIBE_IMAGE_ADMISSION": "closed"}):
            with tempfile.TemporaryDirectory() as temporary:
                previous = module.TEMP_DIR
                module.TEMP_DIR = Path(temporary) / "must-not-be-created"
                try:
                    for name, args in methods:
                        with self.subTest(entrypoint=name):
                            server = object.__new__(FakeServer)
                            server.errors = []
                            getattr(module.VibeImgServer, name)(server, *args)
                            self.assertEqual(server.errors[0][0], 503)
                            self.assertFalse(module.TEMP_DIR.exists())

                    server = object.__new__(FakeServer)
                    server.errors = []
                    server.path = "/v1/images/generations"
                    module.VibeImgServer.do_POST(server)
                    self.assertEqual(server.errors[0][0], 503)
                    self.assertFalse(module.TEMP_DIR.exists())

                    server = object.__new__(FakeServer)
                    server.path = "/v1/models"
                    server.wfile = BytesIO()
                    module.VibeImgServer.do_GET(server)
                    self.assertEqual(server.response_code, 200)
                    self.assertEqual(__import__("json").loads(server.wfile.getvalue())["data"], [])
                finally:
                    module.TEMP_DIR = previous

    def test_python_gpu_runners_gate_before_heavy_imports(self):
        for filename, heavy in (("flux_runner.py", "import torch"), ("sdxl_runner.py", "import torch")):
            source = (TEMPLATES / "services" / filename).read_text(encoding="utf-8")
            with self.subTest(file=filename):
                gate_import = source.index("from image_admission import require_live_image_admission")
                gate_call = source.index("require_live_image_admission(")
                heavy_import = source.index(heavy)
                self.assertLess(gate_import, gate_call)
                self.assertLess(gate_call, heavy_import)

    def test_comfy_launchers_gate_before_stop_or_start(self):
        start = (TEMPLATES / "services" / "start-comfyui.ps1").read_text(encoding="utf-8")
        run = (TEMPLATES / "services" / "run-comfyui.ps1").read_text(encoding="utf-8")
        start_gate = start.index("image_admission.py")
        self.assertLess(start_gate, start.index("# Stop any older instance"))
        self.assertLess(start_gate, start.index("Start-Process"))
        self.assertLess(run.index("image_admission.py"), run.index("& $py main.py"))
        self.assertIn("--preempt-llms", start)
        self.assertIn("--preempt-llms", run)
        self.assertIn("if ($Status)", start)
        self.assertIn("if ($Stop)", start)

    def test_preempt_unloads_owned_llms_and_spares_embeddings(self):
        import json
        from unittest.mock import Mock

        loaded_payload = json.dumps([
            {"identifier": "qwen3-14b", "modelKey": "qwen/qwen3-14b"},
            {"identifier": "google/gemma-4-26b-a4b", "modelKey": "google/gemma-4-26b-a4b"},
            {"identifier": "text-embedding-nomic-embed-text-v1.5", "modelKey": "nomic-embed-text-v1.5"},
        ])
        calls = []

        def fake_run(cmd, **kwargs):
            calls.append(cmd)
            if cmd[1:] == ["ps", "--json"]:
                return Mock(returncode=0, stdout=loaded_payload)
            return Mock(returncode=0, stdout="")

        with patch.object(image_admission, "_get_free_vram_mb", return_value=2000), \
             patch.object(image_admission, "_resolve_lms_binary", return_value="lms"), \
             patch.object(image_admission.subprocess, "run", side_effect=fake_run), \
             patch.object(image_admission.time, "sleep"):
            unloaded = image_admission.preempt_qwen_if_needed(required_free_vram_mb=10000)

        self.assertEqual(unloaded, ["qwen3-14b", "google/gemma-4-26b-a4b"])
        self.assertEqual(
            calls,
            [
                ["lms", "ps", "--json"],
                ["lms", "unload", "qwen3-14b"],
                ["lms", "unload", "google/gemma-4-26b-a4b"],
            ],
        )

    def test_preempt_skips_when_vram_sufficient_or_admission_closed(self):
        with patch.object(image_admission, "_get_free_vram_mb", return_value=12000), \
             patch.object(image_admission.subprocess, "run") as mock_run:
            self.assertEqual(image_admission.preempt_qwen_if_needed(required_free_vram_mb=10000), [])
            mock_run.assert_not_called()

        with patch.dict(os.environ, {"VIBE_IMAGE_ADMISSION": "closed"}), \
             patch.object(image_admission, "preempt_qwen_if_needed") as mock_preempt:
            rc = image_admission.main(["--entrypoint", "test", "--preempt-llms"])
            self.assertEqual(rc, 2)
            mock_preempt.assert_not_called()

    def test_all_repository_provisioning_bundles_include_shared_guard(self):
        for filename in (
            "scripts/render_configs.py",
            "adapters/os-windows/setup.ps1",
            "scripts/update_vibe_server_task.ps1",
            "scripts/setup_video.ps1",
        ):
            source = (ROOT / filename).read_text(encoding="utf-8")
            with self.subTest(file=filename):
                self.assertIn("image_admission.py", source)
        renderer = (ROOT / "scripts/render_configs.py").read_text(encoding="utf-8")
        self.assertIn('"sdxl_runner.py"', renderer)

    def test_existing_powerShell_clients_remain_closed(self):
        for filename in ("vibe-img.ps1", "vibe-image.ps1"):
            source = (TEMPLATES / "apps" / filename).read_text(encoding="utf-8")
            with self.subTest(file=filename):
                self.assertIn("function Assert-VibeImageAdmission", source)
                self.assertIn("throw 'Image generation blocked:", source)


if __name__ == "__main__":
    unittest.main()
