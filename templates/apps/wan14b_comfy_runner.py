#!/usr/bin/env python3
"""
wan14b_comfy_runner.py - Headless Wan 2.1 I2V 14B (FP8) runner via ComfyUI on miniwin RTX 5080.
Acquires the shared GPU image lease, starts ComfyUI on 127.0.0.1:8188 only if needed,
submits a Wan 2.1 Image-to-Video workflow using the pre-installed 14B FP8 weights,
saves the resulting MP4, and cleanly stops the headless ComfyUI it launched to free VRAM.
"""
from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import random
import shutil
import subprocess
import sys
import time
import urllib.error
import urllib.request

SCRIPTS_DIR = Path(__file__).resolve().parent
if str(SCRIPTS_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPTS_DIR))

from image_admission import gpu_image_lease, require_live_image_admission

COMFY_DIR = Path(r"D:\ComfyUI")
COMFY_URL = "http://127.0.0.1:8188"
COMFY_INPUT = COMFY_DIR / "input"
COMFY_OUTPUT = COMFY_DIR / "output"


def http_json(url: str, data: dict | None = None, timeout: int = 30) -> dict:
    body = None
    headers = {}
    if data is not None:
        body = json.dumps(data).encode("utf-8")
        headers["Content-Type"] = "application/json"
    req = urllib.request.Request(url, data=body, headers=headers)
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return json.loads(resp.read().decode("utf-8"))


def comfy_alive() -> bool:
    try:
        http_json(f"{COMFY_URL}/system_stats", timeout=3)
        return True
    except Exception:
        return False


def build_wan_i2v_workflow(
    prompt: str,
    negative: str,
    input_filename: str,
    prefix: str,
    width: int = 832,
    height: int = 480,
    frames: int = 49,
    steps: int = 20,
    seed: int = 42,
) -> dict:
    return {
        "1": {
            "class_type": "UNETLoader",
            "inputs": {
                "unet_name": "Wan2_1-I2V-14B-480P_fp8_e4m3fn.safetensors",
                "weight_dtype": "fp8_e4m3fn",
            },
        },
        "2": {
            "class_type": "CLIPLoader",
            "inputs": {
                "clip_name": "umt5-xxl-enc-fp8_e4m3fn.safetensors",
                "type": "wan",
            },
        },
        "3": {
            "class_type": "VAELoader",
            "inputs": {"vae_name": "Wan2_1_VAE_bf16.safetensors"},
        },
        "4": {
            "class_type": "CLIPVisionLoader",
            "inputs": {
                "clip_name": "open-clip-xlm-roberta-large-vit-huge-14_visual_fp16.safetensors"
            },
        },
        "5": {
            "class_type": "LoadImage",
            "inputs": {"image": input_filename},
        },
        "6": {
            "class_type": "CLIPVisionEncode",
            "inputs": {"clip_vision": ["4", 0], "image": ["5", 0], "crop": "center"},
        },
        "7": {
            "class_type": "CLIPTextEncode",
            "inputs": {"clip": ["2", 0], "text": prompt},
        },
        "8": {
            "class_type": "CLIPTextEncode",
            "inputs": {"clip": ["2", 0], "text": negative},
        },
        "9": {
            "class_type": "WanImageToVideo",
            "inputs": {
                "positive": ["7", 0],
                "negative": ["8", 0],
                "vae": ["3", 0],
                "clip_vision_output": ["6", 0],
                "start_image": ["5", 0],
                "width": width,
                "height": height,
                "length": frames,
                "batch_size": 1,
            },
        },
        "10": {
            "class_type": "KSampler",
            "inputs": {
                "model": ["1", 0],
                "positive": ["9", 0],
                "negative": ["9", 1],
                "latent_image": ["9", 2],
                "seed": seed,
                "steps": steps,
                "cfg": 6.0,
                "sampler_name": "uni_pc",
                "scheduler": "simple",
                "denoise": 1.0,
            },
        },
        "11": {
            "class_type": "VAEDecode",
            "inputs": {"samples": ["10", 0], "vae": ["3", 0]},
        },
        "12": {
            "class_type": "VHS_VideoCombine",
            "inputs": {
                "images": ["11", 0],
                "frame_rate": 16,
                "loop_count": 0,
                "filename_prefix": prefix,
                "format": "video/h264-mp4",
                "pingpong": False,
                "save_output": True,
            },
        },
    }


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--prompt", required=True)
    parser.add_argument("--negative", default="nsfw, gore, blood, violence, blurry, low quality")
    parser.add_argument("--input-image", required=True)
    parser.add_argument("--frames", type=int, default=49)
    parser.add_argument("--steps", type=int, default=20)
    parser.add_argument("--output", required=True)
    args = parser.parse_args()

    require_live_image_admission("family-wan14b")

    out_path = Path(args.output).resolve()
    out_path.parent.mkdir(parents=True, exist_ok=True)
    COMFY_INPUT.mkdir(parents=True, exist_ok=True)
    COMFY_OUTPUT.mkdir(parents=True, exist_ok=True)

    stamp = int(time.time() * 1000)
    in_name = f"family_wan_in_{stamp}.png"
    in_copy = COMFY_INPUT / in_name
    shutil.copy2(args.input_image, in_copy)
    prefix = f"family_wan_{stamp}"

    proc: subprocess.Popen | None = None
    try:
        with gpu_image_lease("family-wan14b", required_free_vram_mb=13500):
            if not comfy_alive():
                print("[wan14b] Starting headless ComfyUI on 127.0.0.1:8188...", flush=True)
                proc = subprocess.Popen(
                    [sys.executable, "main.py", "--listen", "127.0.0.1", "--port", "8188", "--lowvram"],
                    cwd=str(COMFY_DIR),
                    stdout=subprocess.PIPE,
                    stderr=subprocess.STDOUT,
                    creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
                )
                deadline = time.time() + 120
                while time.time() < deadline:
                    if comfy_alive():
                        break
                    if proc.poll() is not None:
                        out = proc.stdout.read().decode("utf-8", errors="replace") if proc.stdout else ""
                        raise RuntimeError(f"ComfyUI exited early: {out[-500:]}")
                    time.sleep(2)
                else:
                    raise RuntimeError("Timed out waiting for ComfyUI on 127.0.0.1:8188")

            wf = build_wan_i2v_workflow(
                prompt=args.prompt,
                negative=args.negative,
                input_filename=in_name,
                prefix=prefix,
                frames=max(17, min(args.frames, 81)),
                steps=max(10, min(args.steps, 30)),
                seed=random.randint(1, 2**31 - 1),
            )
            queued = http_json(f"{COMFY_URL}/prompt", data={"prompt": wf})
            prompt_id = queued.get("prompt_id")
            if not prompt_id:
                raise RuntimeError(f"ComfyUI did not return prompt_id: {queued}")

            print(f"[wan14b] Queued prompt_id={prompt_id}, waiting for render...", flush=True)
            deadline = time.time() + 600
            mp4_file: Path | None = None
            while time.time() < deadline:
                hist = http_json(f"{COMFY_URL}/history/{prompt_id}", timeout=15)
                entry = hist.get(prompt_id)
                if entry:
                    status = entry.get("status", {})
                    if status.get("status_str") == "error":
                        raise RuntimeError(f"ComfyUI render error: {json.dumps(status)[:500]}")
                    outputs = entry.get("outputs", {})
                    for node_out in outputs.values():
                        for gif_item in node_out.get("gifs", []):
                            fname = gif_item.get("filename")
                            sub = gif_item.get("subfolder", "")
                            cand = COMFY_OUTPUT / sub / fname if fname else None
                            if cand and cand.is_file():
                                mp4_file = cand
                                break
                    if mp4_file:
                        break
                time.sleep(3)

            if not mp4_file:
                raise RuntimeError("Timed out waiting for Wan 2.1 14B MP4 output")

            shutil.copy2(mp4_file, out_path)
            print(f"[wan14b] Saved {out_path}", flush=True)
            return 0
    finally:
        if proc is not None:
            print("[wan14b] Stopping headless ComfyUI to release VRAM...", flush=True)
            proc.terminate()
            try:
                proc.wait(timeout=15)
            except subprocess.TimeoutExpired:
                proc.kill()
        try:
            in_copy.unlink(missing_ok=True)
        except Exception:
            pass


if __name__ == "__main__":
    raise SystemExit(main())
