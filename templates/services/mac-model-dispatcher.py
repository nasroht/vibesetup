#!/usr/bin/env python3
"""
Sovereign AI Mesh - Mac Model JIT Dispatcher & Proxy (with Coffee Mode Queuing)
Runs on 127.0.0.1:1235 on mac-llm.
Intercepts requests from LiteLLM (:4000) and automatically swaps between
vibe-deep (Qwen3-14B MLX) and vibe-research (BigBang-v1) in LM Studio (:1234).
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

DEEP_MODEL_ID = "qwen3-14b-mlx"
RESEARCH_MODEL_ID = "endless-frontier_bigbang-v1"
# Keep in sync with config/profiles/mac-llm.yaml models.primary.context_length.
DEEP_CONTEXT_LENGTH = 32768
RESEARCH_CONTEXT_LENGTH = 24576

# Max silence (seconds) from LM Studio before aborting a stream. Must stay below
# LiteLLM's vibe-deep stream_timeout so the dispatcher, not LiteLLM, cleans up first.
UPSTREAM_SOCK_READ_TIMEOUT = 260
# Short 15s wait allows LiteLLM Router to fail over promptly to vibe-fast or Cloud.
LEASE_ACQUIRE_TIMEOUT = 15
# Byte signatures LM Studio emits when MLX runs out of unified memory.
OOM_SIGNATURES = (b"kIOGPUCommandBufferCallbackErrorOutOfMemory",)

# Global lock to serialize model swaps
swap_lock = asyncio.Lock()
# A loaded model belongs to the request until its upstream stream closes.
# Lock order is always inference_lease -> swap_lock (including OOM recovery).
inference_lease = asyncio.Lock()
current_loaded_model = None
current_model_info = None


async def run_lms(*arguments, timeout=120):
    """Bound only our CLI child; never terminate an inference/server process."""
    process = await asyncio.create_subprocess_exec(
        LMS_BIN, *arguments, stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.PIPE
    )
    try:
        stdout, stderr = await asyncio.wait_for(process.communicate(), timeout)
        return process.returncode, stdout, stderr
    except BaseException:
        if process.returncode is None:
            process.terminate()
            try:
                await asyncio.wait_for(process.communicate(), 5)
            except asyncio.TimeoutError:
                process.kill()
                await asyncio.wait_for(process.communicate(), 5)
        raise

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
    global current_loaded_model, current_model_info
    code, stdout, _ = await run_lms("ps", "--json", timeout=20)
    if code:
        raise RuntimeError("Cannot verify LM Studio residency")
    models = json.loads(stdout)
    if not isinstance(models, list):
        raise RuntimeError("Malformed LM Studio residency")
    llms = [model for model in models if model.get("type") == "llm"]
    if len(llms) > 1:
        raise RuntimeError("Multiple loaded LLMs; refusing an automatic swap")
    current_model_info = llms[0] if llms else None
    current_loaded_model = current_model_info["identifier"] if current_model_info else None
    return current_loaded_model

def build_load_args(target_model: str):
    """lms load arguments per model (--parallel 1 avoids unified memory exhaustion)."""
    if target_model == DEEP_MODEL_ID:
        return [LMS_BIN, "load", target_model, "--gpu", "max", "--context-length", str(DEEP_CONTEXT_LENGTH), "--parallel", "1", "-y"]
    return [LMS_BIN, "load", target_model, "--gpu", "max", "--context-length", str(RESEARCH_CONTEXT_LENGTH), "--parallel", "1", "-y"]

async def ensure_model_loaded(target_model: str, *, force_reload=False):
    """Fail closed unless actual idle residency/context matches the requested model."""
    expected_context = DEEP_CONTEXT_LENGTH if target_model == DEEP_MODEL_ID else RESEARCH_CONTEXT_LENGTH
    try:
        async with asyncio.timeout(180):
            async with swap_lock:
                active = await check_active_model()
                if active and active not in (DEEP_MODEL_ID, RESEARCH_MODEL_ID):
                    logger.error("Unknown resident LLM; refusing automatic unload")
                    return False
                if current_model_info and (current_model_info.get("status") != "idle" or current_model_info.get("queued") != 0):
                    logger.warning("Resident inference has not drained; refusing swap")
                    return False
                if active == target_model and not force_reload:
                    return current_model_info.get("contextLength") == expected_context and current_model_info.get("parallel") == 1
                if active:
                    code, _, _ = await run_lms("unload", active)
                    if code or await check_active_model() is not None:
                        logger.error("Model unload was not verified; replacement not loaded")
                        return False
                code, _, _ = await run_lms(*build_load_args(target_model)[1:])
                if code:
                    logger.error("Model load failed")
                    return False
                active = await check_active_model()
                ready = (active == target_model and current_model_info.get("status") == "idle"
                         and current_model_info.get("queued") == 0
                         and current_model_info.get("contextLength") == expected_context
                         and current_model_info.get("parallel") == 1)
                if not ready:
                    logger.error("Load exited without verified ready model/context")
                return ready
    except (asyncio.TimeoutError, RuntimeError, ValueError, KeyError, TypeError) as error:
        logger.error("Local model readiness failed: %s", type(error).__name__)
        return False


INFERENCE_PATHS = frozenset(("v1/chat/completions", "chat/completions",
                             "v1/completions", "completions", "v1/responses", "responses"))


async def proxy_handler(request: web.Request):
    """Lease every inference alias through forwarding and upstream context cleanup."""
    path = request.match_info.get("tail", "")
    if path not in INFERENCE_PATHS:
        return await _proxy_under_lease(request)
    try:
        async with asyncio.timeout(LEASE_ACQUIRE_TIMEOUT):
            await inference_lease.acquire()
    except asyncio.TimeoutError:
        return web.json_response({"error": "Local model busy; request lease timeout"}, status=503)
    # Only an acquired lease may be released: cancellation while queued must leave
    # the active request's lease alone. Forwarding unwinds its backend contexts
    # before this finally runs, including on cancellation and transport errors.
    try:
        return await _proxy_under_lease(request)
    finally:
        inference_lease.release()


async def swap_handler(request: web.Request):
    """Manually prewarm a supported model through the same serialized lifecycle."""
    mode = request.match_info.get("mode", "")
    targets = {"deep": DEEP_MODEL_ID, "research": RESEARCH_MODEL_ID}
    target_model = targets.get(mode)
    if target_model is None:
        return web.json_response({"error": "Unknown model mode"}, status=404)
    try:
        async with asyncio.timeout(LEASE_ACQUIRE_TIMEOUT):
            await inference_lease.acquire()
    except asyncio.TimeoutError:
        return web.json_response({"error": "Inference lease timeout; model was not switched"}, status=503)
    try:
        if not await ensure_model_loaded(target_model):
            return web.json_response({"error": "Model is busy or failed readiness verification"}, status=503)
        return web.json_response({"model": target_model, "ready": True})
    finally:
        inference_lease.release()


async def _proxy_under_lease(request: web.Request):
    """Forwards incoming requests to LM Studio, automatically triggering JIT swap if needed."""
    path = request.match_info.get("tail", "")
    target_url = f"{LM_STUDIO_URL}/{path}"

    body_bytes = await request.read()
    target_model_to_ensure = None

    if path in INFERENCE_PATHS and body_bytes:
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

    # Stream forward to LM Studio.
    # No total cap: long agentic generations are legitimate. Instead, abort if LM Studio
    # goes silent for UPSTREAM_SOCK_READ_TIMEOUT seconds (hung / memory-starved generation).
    client_timeout = ClientTimeout(total=None, sock_connect=10, sock_read=UPSTREAM_SOCK_READ_TIMEOUT)
    async with ClientSession(timeout=client_timeout) as session:
        headers = dict(request.headers)
        headers.pop("Host", None)
        headers["Content-Length"] = str(len(body_bytes))

        response = None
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
                    if target_model_to_ensure and any(sig in chunk for sig in OOM_SIGNATURES):
                        logger.error("LM Studio reported Metal OOM / model unload mid-stream.")
                        schedule_oom_recovery(target_model_to_ensure)
                    await response.write(chunk)
                await response.write_eof()
                return response
        except asyncio.CancelledError:
            # The upstream context exits before this handler's lease is released.
            # Propagate cancellation; closing the transport does not independently
            # prove when the backend has stopped generating.
            logger.warning(f"Client disconnected; aborted upstream generation for {target_model_to_ensure or path}.")
            raise
        except Exception as e:
            logger.error(f"Upstream forwarding error to LM Studio: {e}")
            if response is not None and response.prepared:
                # Headers already sent; just terminate the stream so the client sees EOF.
                return response
            return web.Response(status=502, text=f"LM Studio Proxy Error: {e}")


_oom_recovery_task = None
_oom_recovery_failures = {}


def schedule_oom_recovery(model_id: str):
    """Schedules a single background unload/reload to reclaim leaked unified memory."""
    global _oom_recovery_task
    if _oom_recovery_task is None or _oom_recovery_task.done():
        _oom_recovery_task = asyncio.create_task(recover_from_oom(model_id))


async def recover_from_oom(model_id: str):
    """Never unload a model until the failed request has closed its stream."""
    await asyncio.sleep(2)
    async with inference_lease:
        await _recover_from_oom_under_lease(model_id)


async def _recover_from_oom_under_lease(model_id: str):
    """Reuse verified lifecycle operations and stop after two failed recoveries."""
    if _oom_recovery_failures.get(model_id, 0) >= 2:
        logger.error("Automatic recovery limit reached for %s", model_id)
        return False
    try:
        active = await check_active_model()
        if active is not None and active != model_id:
            logger.warning("Ignoring stale OOM event; resident model changed")
            return False
        ready = await ensure_model_loaded(model_id, force_reload=True)
    except (asyncio.TimeoutError, RuntimeError, ValueError, KeyError, TypeError):
        ready = False
    _oom_recovery_failures[model_id] = 0 if ready else _oom_recovery_failures.get(model_id, 0) + 1
    logger.info("OOM recovery verified=%s model=%s", ready, model_id)
    return ready


def create_app():
    app = web.Application()
    app.router.add_post("/_control/swap/{mode}", swap_handler)
    app.router.add_route("*", "/{tail:.*}", proxy_handler)
    return app

if __name__ == "__main__":
    logger.info(f"Starting Sovereign Mac Model Dispatcher on 127.0.0.1:{DISPATCHER_PORT} (Coffee Mode Enabled)...")
    app = create_app()
    # handler_cancellation=True: aiohttp >= 3.8 no longer cancels handlers when the client
    # disconnects. Without it, a timed-out LiteLLM request keeps LM Studio generating and the
    # retry queues behind the zombie, producing cascading "Timeout on reading data from socket".
    web.run_app(app, host="127.0.0.1", port=DISPATCHER_PORT, print=False, handler_cancellation=True)
