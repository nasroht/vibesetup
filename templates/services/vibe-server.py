#!/usr/bin/env python3
"""
vibe-server.py - Sovereign AI Mesh Mobile & Web API Gateway for vibe-img
Serves FLUX.2 Klein generation over Tailscale to iOS Shortcuts, Android, and Web browsers.
"""

import os
import ipaddress
import socket
import sys
import json
import time
import uuid
import shutil
import re
from datetime import datetime
import urllib.parse
import subprocess
import threading
from pathlib import Path
from http.server import ThreadingHTTPServer, BaseHTTPRequestHandler
from image_admission import ImageAdmissionClosed, require_live_image_admission, is_image_admission_open

GPU_LOCK = threading.Lock()

PORT = int(os.environ.get("VIBE_SERVER_PORT", 8801))
TEMP_DIR = Path("C:/Temp/vibe-server")
# Generated image archive directory (dynamic user profile)
ARCHIVE_DIR = Path.home() / "Pictures" / "Generated"
if not ARCHIVE_DIR.parent.exists():
    for u in ["nasroht"]:
        cand = Path(f"C:/Users/{u}/Pictures/Generated")
        if cand.parent.exists():
            ARCHIVE_DIR = cand
            break
LOG_FILE = Path("C:/Scripts/vibe-server.log")
SCRIPT_PATH = Path("C:/Scripts/vibe-img.ps1")
if not SCRIPT_PATH.exists():
    # Fallback to local template if running from repo
    SCRIPT_PATH = Path(__file__).parent / "vibe-img.ps1"

def server_log(msg: str):
    line = f"[{time.strftime('%Y-%m-%d %H:%M:%S')}] [vibe-server] {msg}\n"
    if sys.stdout is not None:
        try:
            sys.stdout.write(line)
            sys.stdout.flush()
        except Exception:
            pass
    try:
        with open(LOG_FILE, "a", encoding="utf-8") as f:
            f.write(line)
    except Exception:
        pass

def archive_generation(file_path: Path, prompt: str = "", prefix="vibe"):
    try:
        ARCHIVE_DIR.mkdir(parents=True, exist_ok=True)
        clean_prompt = prompt or ""
        slug = re.sub(r"[^a-zA-Z0-9_\- ]", "", clean_prompt).strip()[:40].replace(" ", "_")
        timestamp = datetime.now().strftime("%Y%m%d_%H%M%S")
        ext = file_path.suffix or ".png"
        name = f"{timestamp}_{slug}{ext}" if slug else f"{timestamp}_{prefix}{ext}"
        target = ARCHIVE_DIR / name
        shutil.copy2(file_path, target)
        server_log(f"Archived generated image to {target}")
    except Exception as e:
        server_log(f"Failed to archive image: {e}")

HTML_TEMPLATE = """<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no">
    <title>Sovereign AI Diffusion | RTX 5080</title>
    <style>
        :root {
            --bg: #0d1117;
            --card-bg: #161b22;
            --border: #30363d;
            --accent: #58a6ff;
            --accent-glow: rgba(88, 166, 255, 0.25);
            --text: #e6edf3;
            --text-muted: #8b949e;
            --success: #3fb950;
        }
        * { box-sizing: border-box; margin: 0; padding: 0; -webkit-tap-highlight-color: transparent; }
        body {
            font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, Helvetica, Arial, sans-serif;
            background: var(--bg);
            color: var(--text);
            padding: 16px;
            display: flex;
            flex-direction: column;
            align-items: center;
            min-height: 100vh;
        }
        .container {
            width: 100%;
            max-width: 520px;
            display: flex;
            flex-direction: column;
            gap: 16px;
        }
        header {
            text-align: center;
            margin-top: 8px;
            margin-bottom: 4px;
        }
        header h1 {
            font-size: 1.4rem;
            font-weight: 700;
            letter-spacing: -0.5px;
            display: flex;
            align-items: center;
            justify-content: center;
            gap: 8px;
        }
        header p {
            font-size: 0.85rem;
            color: var(--text-muted);
            margin-top: 4px;
        }
        .status-badge {
            display: inline-flex;
            align-items: center;
            gap: 6px;
            background: rgba(63, 185, 80, 0.15);
            border: 1px solid rgba(63, 185, 80, 0.3);
            color: var(--success);
            padding: 4px 10px;
            border-radius: 12px;
            font-size: 0.75rem;
            font-weight: 600;
            margin-top: 6px;
        }
        .status-dot {
            width: 7px;
            height: 7px;
            background: var(--success);
            border-radius: 50%;
            box-shadow: 0 0 6px var(--success);
        }
        .card {
            background: var(--card-bg);
            border: 1px solid var(--border);
            border-radius: 16px;
            padding: 16px;
            box-shadow: 0 8px 24px rgba(0,0,0,0.3);
        }
        label {
            display: block;
            font-size: 0.8rem;
            font-weight: 600;
            text-transform: uppercase;
            letter-spacing: 0.5px;
            color: var(--text-muted);
            margin-bottom: 8px;
        }
        textarea {
            width: 100%;
            height: 90px;
            background: #090d13;
            border: 1px solid var(--border);
            border-radius: 10px;
            padding: 12px;
            color: var(--text);
            font-size: 0.95rem;
            resize: none;
            outline: none;
            transition: border-color 0.2s, box-shadow 0.2s;
        }
        textarea:focus {
            border-color: var(--accent);
            box-shadow: 0 0 0 3px var(--accent-glow);
        }
        .pill-group {
            display: flex;
            gap: 8px;
            margin-bottom: 14px;
            overflow-x: auto;
            padding-bottom: 4px;
        }
        .pill {
            flex: 1;
            min-width: 90px;
            background: #090d13;
            border: 1px solid var(--border);
            color: var(--text-muted);
            border-radius: 10px;
            padding: 8px 10px;
            font-size: 0.8rem;
            font-weight: 600;
            text-align: center;
            cursor: pointer;
            transition: all 0.2s;
            white-space: nowrap;
        }
        .pill.active {
            background: var(--accent);
            color: #0d1117;
            border-color: var(--accent);
            box-shadow: 0 2px 10px var(--accent-glow);
        }
        button.btn-primary {
            width: 100%;
            background: #238636;
            color: white;
            border: none;
            border-radius: 12px;
            padding: 14px;
            font-size: 1rem;
            font-weight: 600;
            cursor: pointer;
            transition: background 0.2s, transform 0.1s;
            display: flex;
            align-items: center;
            justify-content: center;
            gap: 8px;
        }
        button.btn-primary:active {
            transform: scale(0.98);
        }
        button.btn-primary:disabled {
            background: #21262d;
            color: var(--text-muted);
            cursor: not-allowed;
        }
        #result-card {
            display: none;
            flex-direction: column;
            gap: 12px;
            text-align: center;
        }
        #preview-img {
            width: 100%;
            border-radius: 12px;
            box-shadow: 0 4px 16px rgba(0,0,0,0.5);
            max-height: 500px;
            object-fit: contain;
            background: #000;
        }
        .btn-action {
            display: inline-block;
            background: #21262d;
            border: 1px solid var(--border);
            color: var(--text);
            text-decoration: none;
            border-radius: 10px;
            padding: 10px 14px;
            font-size: 0.85rem;
            font-weight: 600;
            text-align: center;
        }
        .shortcut-banner {
            background: rgba(88, 166, 255, 0.08);
            border: 1px dashed rgba(88, 166, 255, 0.3);
            border-radius: 12px;
            padding: 12px;
            font-size: 0.8rem;
            line-height: 1.4;
        }
        .shortcut-banner a {
            color: var(--accent);
            text-decoration: none;
            font-weight: 600;
        }
    </style>
</head>
<body>
    <div class="container">
        <header>
            <h1>🎨 vibe-img Mobile</h1>
            <p>FLUX.2 Klein on RTX 5080 Speed Node</p>
            <div class="status-badge">
                <span class="status-dot"></span>
                <span>Tailscale Mesh: Connected</span>
            </div>
        </header>

        <div class="card">
            <label>Mode</label>
            <div class="pill-group" id="mode-group">
                <div class="pill active" data-mode="wallpaper" data-ratio="9:16">📱 Phone 9:16</div>
                <div class="pill" data-mode="wallpaper" data-ratio="16:9">🖥️ Desktop 16:9</div>
                <div class="pill" data-mode="generate" data-ratio="1:1">⏹️ Square 1:1</div>
                <div class="pill" data-mode="icon" data-ratio="1:1">🛡️ Icon (.ico)</div>
            </div>

            <label>Prompt</label>
            <textarea id="prompt-input" placeholder="e.g. Cyberpunk rain-soaked street in Neo-Tokyo with glowing neon ramen shop, cinematic photorealistic lighting..."></textarea>

            <button id="gen-btn" class="btn-primary" onclick="submitGen()">
                <span id="btn-text">⚡ Generate Diffusion</span>
            </button>
        </div>

        <div class="card" id="result-card">
            <label>Rendered Asset</label>
            <img id="preview-img" src="" alt="Result" />
            <div style="display:flex; gap:8px;">
                <a id="download-btn" class="btn-action" style="flex:1;" download="vibe-image.png">📥 Save Image</a>
                <button class="btn-action" style="flex:1;" onclick="shareImage()">📲 Share / Save</button>
            </div>
        </div>

        <div class="shortcut-banner">
            💡 <strong>iOS Shortcut Setup:</strong> Make a shortcut with <em>"Get Contents of URL"</em> pointed to:
            <code style="display:block; margin:6px 0; background:#000; padding:6px; border-radius:6px; word-break:break-all;" id="api-url">http://NODE_IP:8800/generate?prompt=[Text]&ratio=9:16</code>
            And immediately follow with <strong>"Save to Photo Album"</strong> or <strong>"Set Wallpaper"</strong>!
        </div>
    </div>

    <script>
        document.getElementById('api-url').textContent = window.location.origin + '/generate?prompt=[Prompt]&ratio=9:16&mode=wallpaper';

        const pills = document.querySelectorAll('#mode-group .pill');
        let selectedMode = "wallpaper";
        let selectedRatio = "9:16";

        pills.forEach(p => {
            p.addEventListener('click', () => {
                pills.forEach(x => x.classList.remove('active'));
                p.classList.add('active');
                selectedMode = p.dataset.mode;
                selectedRatio = p.dataset.ratio;
            });
        });

        let currentBlobUrl = null;

        async function submitGen() {
            const prompt = document.getElementById('prompt-input').value.trim();
            if (!prompt) {
                alert("Please enter a prompt!");
                return;
            }

            const btn = document.getElementById('gen-btn');
            const btnText = document.getElementById('btn-text');
            const resCard = document.getElementById('result-card');
            const preview = document.getElementById('preview-img');
            const downloadBtn = document.getElementById('download-btn');

            btn.disabled = true;
            btnText.textContent = "⏳ Generating on RTX 5080...";

            try {
                const url = `/generate?prompt=${encodeURIComponent(prompt)}&mode=${selectedMode}&ratio=${selectedRatio}`;
                const res = await fetch(url);
                if (!res.ok) {
                    throw new Error("HTTP error " + res.status);
                }
                const blob = await res.blob();
                if (currentBlobUrl) URL.revokeObjectURL(currentBlobUrl);
                currentBlobUrl = URL.createObjectURL(blob);

                preview.src = currentBlobUrl;
                downloadBtn.href = currentBlobUrl;
                downloadBtn.download = `vibe-${selectedMode}-${Date.now()}.png`;

                resCard.style.display = 'flex';
                resCard.scrollIntoView({ behavior: 'smooth' });
            } catch (err) {
                alert("Generation error: " + err.message);
            } finally {
                btn.disabled = false;
                btnText.textContent = "⚡ Generate Diffusion";
            }
        }

        async function shareImage() {
            if (!currentBlobUrl) return;
            try {
                const blob = await fetch(currentBlobUrl).then(r => r.blob());
                const file = new File([blob], "vibe-render.png", { type: "image/png" });
                if (navigator.canShare && navigator.canShare({ files: [file] })) {
                    await navigator.share({
                        files: [file],
                        title: "vibe-img Render",
                        text: "Generated with FLUX.2 Klein on RTX 5080"
                    });
                } else {
                    const a = document.getElementById('download-btn');
                    a.click();
                }
            } catch (e) {
                console.log(e);
            }
        }
    </script>
</body>
</html>
"""

class VibeImgServer(BaseHTTPRequestHandler):
    def log_message(self, format, *args):
        server_log(format % args)

    def deny_closed_image_admission(self, entrypoint):
        try:
            require_live_image_admission(entrypoint)
        except ImageAdmissionClosed as exc:
            self.send_error(503, str(exc))
            return True
        return False

    def do_OPTIONS(self):
        self.send_response(200)
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
        self.send_header("Access-Control-Allow-Headers", "*")
        self.end_headers()

    def do_GET(self):
        parsed = urllib.parse.urlparse(self.path)
        path = parsed.path
        query = urllib.parse.parse_qs(parsed.query)

        if path == "/" or path == "/index.html":
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.end_headers()
            self.wfile.write(HTML_TEMPLATE.encode("utf-8"))
            return

        elif path == "/health" or path == "/status":
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Access-Control-Allow-Origin", "*")
            self.end_headers()
            gpu_info = "RTX 5080 (16GB GDDR7)"
            is_open = is_image_admission_open()
            data = {
                "status": "ready" if is_open else "available",
                "image_generation": "enabled" if is_open else "disabled_pending_security_and_ownership_acceptance",
                "node": "miniwin",
                "device": gpu_info,
                "supported_ratios": ["9:16", "16:9", "1:1", "4:3", "21:9"],
                "supported_modes": ["wallpaper", "generate", "icon", "edit"] if is_open else []
            }
            self.wfile.write(json.dumps(data, indent=2).encode("utf-8"))
            return

        elif path == "/v1/models":
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Access-Control-Allow-Origin", "*")
            self.end_headers()
            is_open = is_image_admission_open()
            models_data = [
                {
                    "id": "FLUX.2-Klein-4B",
                    "object": "model",
                    "created": int(time.time()),
                    "owned_by": "vibe-image"
                },
                {
                    "id": "FLUX.2-Klein-Wallpaper-6K",
                    "object": "model",
                    "created": int(time.time()),
                    "owned_by": "vibe-image"
                },
                {
                    "id": "Pony-Diffusion-V6-XL",
                    "object": "model",
                    "created": int(time.time()),
                    "owned_by": "vibe-image"
                }
            ] if is_open else []
            data = {
                "object": "list",
                "data": models_data
            }
            self.wfile.write(json.dumps(data).encode("utf-8"))
            return

        elif path == "/generate" or path == "/wallpaper":
            prompt = query.get("prompt", [None])[0]
            if not prompt:
                self.send_error(400, "Missing mandatory 'prompt' query parameter.")
                return

            mode = query.get("mode", ["wallpaper" if path == "/wallpaper" else "generate"])[0]
            ratio = query.get("ratio", ["9:16"])[0]
            steps = query.get("steps", ["4"])[0]

            self.handle_generation(prompt=prompt, mode=mode, ratio=ratio, steps=steps)
            return

        else:
            self.send_error(404, "Endpoint not found.")

    def do_POST(self):
        parsed = urllib.parse.urlparse(self.path)
        path = parsed.path
        headers = getattr(self, "headers", None)
        content_len = int(headers.get("Content-Length", 0)) if headers else 0
        rfile = getattr(self, "rfile", None)
        body = rfile.read(content_len) if (rfile and content_len > 0) else b""

        if self.deny_closed_image_admission("vibe-server POST " + path):
            return

        if path == "/generate" or path == "/wallpaper":
            try:
                data = json.loads(body.decode("utf-8"))
            except Exception:
                data = {}

            prompt = data.get("prompt")
            if not prompt:
                self.send_error(400, "Missing 'prompt' in JSON request body.")
                return

            mode = data.get("mode", "wallpaper" if path == "/wallpaper" else "generate")
            ratio = data.get("ratio", "9:16")
            steps = str(data.get("steps", 4))

            self.handle_generation(prompt=prompt, mode=mode, ratio=ratio, steps=steps)
            return

        elif path == "/v1/images/generations":
            try:
                data = json.loads(body.decode("utf-8"))
            except Exception:
                data = {}

            prompt = data.get("prompt", "")
            if not prompt:
                self.send_error(400, "Missing 'prompt' in JSON request body.")
                return

            model = str(data.get("model", "")).lower()
            prompt_lower = prompt.lower()

            size = data.get("size", "1024x1024")
            ratio = "1:1"
            if "x" in size:
                try:
                    w, h = map(int, size.split("x"))
                    if w >= h * 1.5:
                        ratio = "16:9"
                    elif h >= w * 1.5:
                        ratio = "9:16"
                    elif w > h:
                        ratio = "4:3"
                    elif h > w:
                        ratio = "3:4"
                except Exception:
                    pass

            # SDXL / Pony routing
            is_pony = "pony" in model or "sdxl" in model or "pony" in prompt_lower
            if is_pony:
                neg_prompt = data.get("negative_prompt")
                self.handle_sdxl_generation(prompt=prompt, ratio=ratio, negative_prompt=neg_prompt)
                return

            # Automatic 6K wallpaper detection: model choice or keywords in prompt
            is_wallpaper = "wallpaper" in model or "6k" in model or "wallpaper" in prompt_lower or "6k" in prompt_lower
            mode = "wallpaper" if is_wallpaper else "generate"
            if is_wallpaper:
                ratio = "16:9"

            self.handle_openai_generation(prompt=prompt, mode=mode, ratio=ratio)
            return

        elif path == "/edit":
            # Image editing endpoint with base64 input
            content_len = int(self.headers.get("Content-Length", 0))
            body = self.rfile.read(content_len)
            try:
                data = json.loads(body.decode("utf-8"))
            except Exception:
                data = {}

            prompt = data.get("prompt")
            img_b64 = data.get("image")
            if not prompt or not img_b64:
                self.send_error(400, "Missing 'prompt' or 'image' (base64) in request body.")
                return

            import base64
            job_id = uuid.uuid4().hex[:8]
            job_dir = TEMP_DIR / job_id
            job_dir.mkdir(parents=True, exist_ok=True)
            input_file = job_dir / "input.png"

            try:
                if "," in img_b64:
                    img_b64 = img_b64.split(",", 1)[1]
                input_file.write_bytes(base64.b64decode(img_b64))

                output_file = job_dir / "edited.png"
                self.run_ps_vibe(mode="edit", prompt=prompt, output=output_file, ratio="1:1", steps="4", input_path=input_file)

                if output_file.exists():
                    archive_generation(output_file, prompt, prefix="edit")
                    self.send_file(output_file, "image/png")
                else:
                    self.send_error(500, "Edit pipeline failed to produce image.")
            finally:
                shutil.rmtree(job_dir, ignore_errors=True)
            return

        else:
            self.send_error(404, "Endpoint not found.")

    def handle_generation(self, prompt, mode, ratio, steps):
        if self.deny_closed_image_admission("vibe-server generation"):
            return
        job_id = uuid.uuid4().hex[:8]
        job_dir = TEMP_DIR / job_id
        job_dir.mkdir(parents=True, exist_ok=True)
        ext = ".ico" if mode == "icon" else ".png"
        output_file = job_dir / f"output{ext}"

        try:
            self.run_ps_vibe(mode=mode, prompt=prompt, output=output_file, ratio=ratio, steps=steps)
            
            # Icon mode may also produce output.png or output.ico
            if not output_file.exists():
                fallback = job_dir / "output.png"
                if fallback.exists():
                    output_file = fallback

            if output_file.exists():
                archive_generation(output_file, prompt, prefix=mode)
                mime = "image/x-icon" if output_file.suffix == ".ico" else "image/png"
                self.send_file(output_file, mime)
            else:
                self.send_error(500, "vibe-img did not produce output asset.")
        except Exception as e:
            self.send_error(500, f"Internal execution error: {str(e)}")
        finally:
            shutil.rmtree(job_dir, ignore_errors=True)

    def handle_openai_generation(self, prompt, mode="generate", ratio="1:1"):
        if self.deny_closed_image_admission("vibe-server OpenAI-compatible generation"):
            return
        import base64
        job_id = uuid.uuid4().hex[:8]
        job_dir = TEMP_DIR / job_id
        job_dir.mkdir(parents=True, exist_ok=True)
        output_file = job_dir / "output.png"

        try:
            with GPU_LOCK:
                self.run_ps_vibe(mode=mode, prompt=prompt, output=output_file, ratio=ratio, steps="4")
            if not output_file.exists():
                self.send_error(500, "vibe-img did not produce output asset.")
                return

            archive_generation(output_file, prompt, prefix=mode)
            b64_data = base64.b64encode(output_file.read_bytes()).decode("utf-8")
            resp = {
                "created": int(time.time()),
                "data": [
                    {
                        "b64_json": b64_data
                    }
                ]
            }
            resp_bytes = json.dumps(resp).encode("utf-8")
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(resp_bytes)))
            self.send_header("Access-Control-Allow-Origin", "*")
            self.end_headers()
            self.wfile.write(resp_bytes)
        except Exception as e:
            self.send_error(500, f"Internal execution error: {str(e)}")
        finally:
            shutil.rmtree(job_dir, ignore_errors=True)

    def handle_sdxl_generation(self, prompt, ratio="1:1", negative_prompt=None):
        if self.deny_closed_image_admission("vibe-server SDXL generation"):
            return
        import base64
        job_id = uuid.uuid4().hex[:8]
        job_dir = TEMP_DIR / job_id
        job_dir.mkdir(parents=True, exist_ok=True)
        output_file = job_dir / "output.png"

        try:
            cmd = [
                r"D:\AI-Models\vibe-image-env\Scripts\python.exe",
                r"C:\Scripts\sdxl_runner.py",
                "--prompt", prompt,
                "--output", str(output_file),
                "--ratio", ratio
            ]
            if negative_prompt:
                cmd.extend(["--negative-prompt", negative_prompt])

            server_log(f"Executing SDXL: {' '.join(cmd)}")
            with GPU_LOCK:
                res = subprocess.run(cmd, capture_output=True, text=True, timeout=180)
            if res.returncode != 0:
                server_log(f"SDXL error: {res.stderr}")
                self.send_error(500, f"SDXL execution failed: {res.stderr}")
                return

            if not output_file.exists():
                self.send_error(500, "sdxl_runner did not produce output asset.")
                return

            archive_generation(output_file, prompt, prefix="sdxl")
            b64_data = base64.b64encode(output_file.read_bytes()).decode("utf-8")
            resp = {
                "created": int(time.time()),
                "data": [
                    {
                        "b64_json": b64_data
                    }
                ]
            }
            resp_bytes = json.dumps(resp).encode("utf-8")
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(resp_bytes)))
            self.send_header("Access-Control-Allow-Origin", "*")
            self.end_headers()
            self.wfile.write(resp_bytes)
        except Exception as e:
            self.send_error(500, f"Internal execution error: {str(e)}")
        finally:
            shutil.rmtree(job_dir, ignore_errors=True)

    def run_ps_vibe(self, mode, prompt, output, ratio, steps, input_path=None):
        cmd = [
            "powershell.exe",
            "-NoProfile",
            "-ExecutionPolicy", "Bypass",
            "-File", str(SCRIPT_PATH),
            mode,
            "-Prompt", prompt,
            "-Output", str(output),
            "-Ratio", ratio,
            "-Steps", str(steps)
        ]
        if input_path:
            cmd.extend(["-InputPath", str(input_path)])

        server_log(f"Running: {' '.join(cmd)}")

        res = subprocess.run(cmd, capture_output=True, text=True)
        if res.returncode != 0:
            server_log(f"Error: {res.stderr}")
            raise RuntimeError(f"vibe-img exited with code {res.returncode}: {res.stderr.strip()}")

    def send_file(self, file_path: Path, content_type: str):
        content = file_path.read_bytes()
        self.send_response(200)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(content)))
        self.send_header("Content-Disposition", f'inline; filename="{file_path.name}"')
        self.send_header("Access-Control-Allow-Origin", "*")
        self.end_headers()
        self.wfile.write(content)

TAILSCALE_IPV4 = ipaddress.ip_network("100.64.0.0/10")
MAINTENANCE_FILE = Path(__file__).with_name("vibe-image.maintenance")


def discover_tailscale_ipv4():
    """Ask the local Tailscale client; never fall back to a wildcard/LAN bind."""
    installed = Path(os.environ.get("ProgramFiles", "C:/Program Files")) / "Tailscale" / "tailscale.exe"
    binary = str(installed) if installed.is_file() else shutil.which("tailscale")
    if not binary:
        raise RuntimeError("Tailscale CLI not found; refusing to expose the image API")
    result = subprocess.run(
        [binary, "ip", "-4"], check=True, capture_output=True, text=True, timeout=5
    )
    address = ipaddress.IPv4Address(result.stdout.strip())
    if address not in TAILSCALE_IPV4:
        raise ValueError("Tailscale CLI did not return a tailnet IPv4 address")
    return str(address)


class ImageHTTPServer(ThreadingHTTPServer):
    # On Windows SO_REUSEADDR can steal another listener's endpoint.
    allow_reuse_address = False

    def server_bind(self):
        if hasattr(socket, "SO_EXCLUSIVEADDRUSE"):
            self.socket.setsockopt(socket.SOL_SOCKET, socket.SO_EXCLUSIVEADDRUSE, 1)
        super().server_bind()


def create_servers(port, tailscale_ip):
    """Bind both interfaces before serving anything; release all on partial failure."""
    address = ipaddress.IPv4Address(tailscale_ip)
    if address not in TAILSCALE_IPV4:
        raise ValueError("Image API requires a Tailscale IPv4 address")
    servers = []
    try:
        for host in ("127.0.0.1", str(address)):
            # Port zero is useful for isolated fixtures; both sockets share the chosen port.
            actual_port = servers[0].server_address[1] if servers else port
            servers.append(ImageHTTPServer((host, actual_port), VibeImgServer))
        return servers
    except BaseException:
        for server in servers:
            server.server_close()
        raise


def main():
    if MAINTENANCE_FILE.exists():
        raise RuntimeError("Image API maintenance gate is set; refusing startup")
    port = PORT
    if len(sys.argv) > 1:
        for i, arg in enumerate(sys.argv):
            if arg in ("--port", "-p") and i + 1 < len(sys.argv):
                port = int(sys.argv[i + 1])
            elif arg.isdigit():
                port = int(arg)
    if not 1 <= port <= 65535:
        raise ValueError("Port must be between 1 and 65535")

    servers = create_servers(port, discover_tailscale_ipv4())
    threads = []
    try:
        TEMP_DIR.mkdir(parents=True, exist_ok=True)
        for server in servers:
            host, bound_port = server.server_address
            server_log(f"Image API listening on http://{host}:{bound_port}")
            thread = threading.Thread(target=server.serve_forever, daemon=True)
            thread.start()
            threads.append(thread)
        for thread in threads:
            thread.join()
    except KeyboardInterrupt:
        server_log("Shutting down image API...")
    finally:
        for server in servers[:len(threads)]:
            server.shutdown()
        for server in servers:
            server.server_close()
        for thread in threads:
            thread.join()


if __name__ == "__main__":
    main()
