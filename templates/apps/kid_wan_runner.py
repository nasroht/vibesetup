#!/usr/bin/env python3
"""kid_wan_runner.py - Local Wan 2.1 T2V 1.3B generator for 3080TI (12 GB VRAM)."""
from __future__ import annotations

import argparse
from pathlib import Path
import time

import torch
from diffusers import AutoencoderKLWan, WanPipeline
from diffusers.utils import export_to_video


DEFAULT_NEGATIVE = (
    "nsfw, nude, nudity, sexual, explicit, gore, blood, violence, horror, scary, "
    "blurry, worst quality, low quality, deformed, watermark, text"
)


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--prompt", required=True)
    parser.add_argument("--negative", default=DEFAULT_NEGATIVE)
    parser.add_argument("--width", type=int, default=832)
    parser.add_argument("--height", type=int, default=480)
    parser.add_argument("--frames", type=int, default=33)
    parser.add_argument("--steps", type=int, default=25)
    parser.add_argument("--fps", type=int, default=16)
    parser.add_argument("--model-dir", default=r"D:\AI-Models\Wan2.1-T2V-1.3B-Diffusers")
    parser.add_argument("--output", required=True)
    args = parser.parse_args()

    out_path = Path(args.output).resolve()
    out_path.parent.mkdir(parents=True, exist_ok=True)

    # Wan requires num_frames = 4*k + 1.
    frames = max(17, min(args.frames, 65))
    frames = ((frames - 1) // 4) * 4 + 1

    t0 = time.time()
    vae = AutoencoderKLWan.from_pretrained(args.model_dir, subfolder="vae", torch_dtype=torch.float32)
    pipe = WanPipeline.from_pretrained(args.model_dir, vae=vae, torch_dtype=torch.bfloat16)
    pipe.enable_model_cpu_offload()
    if hasattr(pipe.vae, "enable_tiling"):
        pipe.vae.enable_tiling()

    output = pipe(
        prompt=args.prompt,
        negative_prompt=args.negative,
        height=args.height,
        width=args.width,
        num_frames=frames,
        num_inference_steps=max(10, min(args.steps, 40)),
        guidance_scale=5.0,
    ).frames[0]

    export_to_video(output, str(out_path), fps=args.fps)
    print(f"[kid_wan] Saved {out_path} ({args.width}x{args.height}, {frames} frames) in {time.time() - t0:.1f}s", flush=True)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
