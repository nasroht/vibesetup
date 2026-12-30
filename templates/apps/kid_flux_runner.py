#!/usr/bin/env python3
"""kid_flux_runner.py - Local FLUX.2-klein-4B generator for 3080TI (12 GB VRAM)."""
from __future__ import annotations

import argparse
from pathlib import Path
import time

import torch
from diffusers import Flux2KleinPipeline


RATIO_MAP = {
    "1:1": (1024, 1024),
    "16:9": (1280, 720),
    "9:16": (720, 1280),
    "4:3": (1152, 864),
    "3:2": (1216, 816),
}


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--prompt", required=True)
    parser.add_argument("--ratio", default="1:1")
    parser.add_argument("--steps", type=int, default=4)
    parser.add_argument("--seed", type=int, default=None)
    parser.add_argument("--model-dir", default=r"D:\AI-Models\FLUX.2-klein-4B")
    parser.add_argument("--output", required=True)
    args = parser.parse_args()

    out_path = Path(args.output).resolve()
    out_path.parent.mkdir(parents=True, exist_ok=True)
    width, height = RATIO_MAP.get(args.ratio, (1024, 1024))

    t0 = time.time()
    pipe = Flux2KleinPipeline.from_pretrained(args.model_dir, torch_dtype=torch.bfloat16)
    pipe.enable_model_cpu_offload()
    if hasattr(pipe, "vae") and hasattr(pipe.vae, "enable_tiling"):
        pipe.vae.enable_tiling()

    device = "cuda" if torch.cuda.is_available() else "cpu"
    kwargs = {
        "prompt": args.prompt,
        "width": width,
        "height": height,
        "guidance_scale": 1.0,
        "num_inference_steps": max(1, min(args.steps, 12)),
    }
    if args.seed is not None:
        kwargs["generator"] = torch.Generator(device=device).manual_seed(args.seed)

    result = pipe(**kwargs)
    img = result.images[0]
    img.save(out_path)
    print(f"[kid_flux] Saved {out_path} ({img.width}x{img.height}) in {time.time() - t0:.1f}s", flush=True)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
