#!/usr/bin/env python3
"""
Sovereign AI Mesh - Mac Model JIT Dispatcher & Proxy (with Coffee Mode Queuing)
Runs on 127.0.0.1:1235 on mac-llm.
Intercepts requests from LiteLLM (:4000) and automatically swaps between
vibe-deep (Qwen3-Coder-30B) and vibe-research (BigBang-v1) in LM Studio (:1234).
Notifies user on queue delays (Coffee Mode) and triggers Cloud Parachute on 60s timeout.
"""

import asyncio
import json
import logging
import os
import subprocess
import sys
from aiohttp import web, ClientSession, ClientTimeout

logging.basicConfig(
    level=logging.INFO,
    format="[%(asctime)s] [JIT-Dispatcher] %(message)s",
    datefmt="%Y-%m-%d %H:%M:%S"
)
logger = logging.getLogger("model-dispatcher")

LM_STUDIO_URL = "http://127.0.0.1:1234"
DISPATCHER_PORT = 1235

DEEP_MODEL_ID = "qwen3-coder-30b-a3b-instruct-mlx"
RESEARCH_MODEL_ID = "endless-frontier_bigbang-v1"

# Global lock to serialize model swaps
swap_lock = asyncio.Lock()
current_loaded_model = None

def get_lms_path():
    paths = [
        os.path.expanduser("~/.local/bin/lms"),
        os.path.expanduser("~/.lmstudio/bin/lms"),
        os.path.expanduser("~/.cache/lm-studio/bin/lms"),
        "/Applications/LM Studio.app/Contents/Resources/app/.webpack/lms"
    ]
    for p in paths:
        if os.path.isfile(p) and os.access(p, os.X_OK):
            return p
    return "lms"

LMS_BIN = get_lms_path()

def send_notification(title: str, message: str):
    """Fires native desktop banner + sound on macOS and syncs to Windows."""
    notify_bin = os.path.expanduser("~/.local/bin/vibe-notify.sh")
    if os.path.exists(notify_bin) and os.access(notify_bin, os.X_OK):
        try:
            subprocess.Popen([notify_bin, title, message, "Glass", "1"])
        except Exception as e:
            logger.warning(f"Failed to dispatch notification: {e}")

async def check_active_model():
    """Queries LM Studio to discover currently resident model."""
    global current_loaded_model
    try:
        proc = await asyncio.create_subprocess_exec(
            LMS_BIN, "ps",
            stdout=asyncio.subprocess.PIPE,
            stderr=asyncio.subprocess.PIPE
        )
        stdout, _ = await proc.communicate()
        out = stdout.decode("utf-8", errors="ignore")
        if RESEARCH_MODEL_ID.lower() in out.lower():
            current_loaded_model = RESEARCH_MODEL_ID
        elif DEEP_MODEL_ID.lower() in out.lower():
            current_loaded_model = DEEP_MODEL_ID
        else:
            current_loaded_model = None
    except Exception as e:
        logger.warning(f"Failed to check active model via lms ps: {e}")
    return current_loaded_model

async def ensure_model_loaded(target_model: str):
    """Atomically swaps models in LM Studio with Coffee Mode queue notifications."""
    global current_loaded_model
    if swap_lock.locked():
        logger.info(f"Lock busy. Entering Coffee Mode (Queuing request for {target_model})...")
        send_notification("Sovereign AI Mesh ☕", f"Model busy. Request queued for {target_model} — time for coffee!")
        
    try:
        # Wait up to 60s for lock before triggering cloud parachute
        async with asyncio.timeout(60):
            async with swap_lock:
                active = await check_active_model()
                if active == target_model:
                    return True

                logger.info(f"Swap requested: Switching from '{active}' to '{target_model}'...")
                send_notification("Sovereign AI Mesh 🔄", f"Swapping memory to {target_model} (~10s)...")
                
                # 1. Unload current model
                if active:
                    logger.info(f"Unloading current model: {active}")
                    proc_unload = await asyncio.create_subprocess_exec(
                        LMS_BIN, "unload", active,
                        stdout=asyncio.subprocess.PIPE,
                        stderr=asyncio.subprocess.PIPE
                    )
                    await proc_unload.communicate()

                # 2. Load target model with --parallel 1 to prevent Apple Silicon unified memory exhaustion / AP watchdog panics
                logger.info(f"Loading target model: {target_model}")
                if target_model == DEEP_MODEL_ID:
                    load_args = [LMS_BIN, "load", target_model, "--gpu", "max", "--context-length", "32768", "--parallel", "1", "-y"]
                else:
                    load_args = [LMS_BIN, "load", target_model, "--gpu", "max", "--parallel", "1", "-y"]

                proc_load = await asyncio.create_subprocess_exec(
                    *load_args,
                    stdout=asyncio.subprocess.PIPE,
                    stderr=asyncio.subprocess.PIPE
                )
                stdout, stderr = await proc_load.communicate()
                if proc_load.returncode == 0:
                    current_loaded_model = target_model
                    logger.info(f"Model successfully loaded: {target_model}")
                    return True
                else:
                    err_msg = stderr.decode("utf-8", errors="ignore")
                    logger.error(f"Failed to load {target_model}: {err_msg}")
                    return False
    except asyncio.TimeoutError:
        logger.error(f"Queue timeout (60s) reached waiting for {target_model}. Triggering Cloud Parachute...")
        send_notification("Sovereign AI Mesh ☁️", f"Queue timeout (60s). Escalating to Google Gemini Flash...")
        return False

async def proxy_handler(request: web.Request):
    """Forwards incoming requests to LM Studio, automatically triggering JIT swap if needed."""
    path = request.match_info.get("tail", "")
    target_url = f"{LM_STUDIO_URL}/{path}"

    body_bytes = await request.read()
    target_model_to_ensure = None

    if path in ("v1/chat/completions", "chat/completions") and body_bytes:
        try:
            body_json = json.loads(body_bytes.decode("utf-8"))
            req_model = body_json.get("model", "")
            if RESEARCH_MODEL_ID.lower() in req_model.lower() or "research" in req_model.lower():
                target_model_to_ensure = RESEARCH_MODEL_ID
                body_json["model"] = RESEARCH_MODEL_ID
                body_bytes = json.dumps(body_json).encode("utf-8")
            elif DEEP_MODEL_ID.lower() in req_model.lower() or "deep" in req_model.lower():
                target_model_to_ensure = DEEP_MODEL_ID
                body_json["model"] = DEEP_MODEL_ID
                body_bytes = json.dumps(body_json).encode("utf-8")
        except Exception as e:
            logger.warning(f"Could not parse JSON body: {e}")

    if target_model_to_ensure:
        success = await ensure_model_loaded(target_model_to_ensure)
        if not success:
            return web.Response(
                status=503,
                text=json.dumps({"error": f"Failed to JIT load model {target_model_to_ensure}"}),
                content_type="application/json"
            )

    # Stream forward to LM Studio
    client_timeout = ClientTimeout(total=300)
    async with ClientSession(timeout=client_timeout) as session:
        headers = dict(request.headers)
        headers.pop("Host", None)
        headers["Content-Length"] = str(len(body_bytes))

        try:
            async with session.request(
                method=request.method,
                url=target_url,
                headers=headers,
                data=body_bytes
            ) as upstream_resp:
                response = web.StreamResponse(
                    status=upstream_resp.status,
                    reason=upstream_resp.reason,
                    headers=upstream_resp.headers
                )
                await response.prepare(request)
                async for chunk in upstream_resp.content.iter_any():
                    await response.write(chunk)
                await response.write_eof()
                return response
        except Exception as e:
            logger.error(f"Upstream forwarding error to LM Studio: {e}")
            return web.Response(status=502, text=f"LM Studio Proxy Error: {e}")

def create_app():
    app = web.Application()
    app.router.add_route("*", "/{tail:.*}", proxy_handler)
    return app

if __name__ == "__main__":
    logger.info(f"Starting Sovereign Mac Model Dispatcher on 127.0.0.1:{DISPATCHER_PORT} (Coffee Mode Enabled)...")
    app = create_app()
    web.run_app(app, host="127.0.0.1", port=DISPATCHER_PORT, print=False)
