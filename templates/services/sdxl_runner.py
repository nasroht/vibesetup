#!/usr/bin/env python3
"""
sdxl_runner.py - Sovereign AI Mesh SDXL / Pony Diffusion Generation Engine
Dedicated runner for SDXL checkpoints (Pony Diffusion V6 XL, Illustrious, etc.)
Optimized for RTX 5080 with FP16, Euler a scheduler, and clean VRAM release.
"""

import os
import sys
import time
import argparse
from pathlib import Path

from image_admission import require_live_image_admission
from image_admission import gpu_image_lease

require_live_image_admission("sdxl_runner")

from PIL import Image
import torch

sys.stdout.reconfigure(line_buffering=True)


def parse_args():
    parser = argparse.ArgumentParser(description="Sovereign AI Mesh SDXL / Pony Diffusion Runner")
    parser.add_argument("--prompt", type=str, required=True, help="Positive prompt text with quality tags")
    parser.add_argument(
        "--negative-prompt",
        type=str,
        default="score_6, score_5, score_4, score_3, score_2, score_1, source_pony, source_furry, ugly, bad anatomy, bad hands, deformed, mutated, extra limbs, low quality, blurry, watermark",
        help="Negative prompt text",
    )
    parser.add_argument("--output", type=str, default="output.png", help="Target output file path")
    parser.add_argument(
        "--checkpoint",
        type=str,
        default=r"D:\AI-Models\checkpoints\ponyDiffusionV6XL_v6StartWithThisOne.safetensors",
        help="Path to SDXL safetensors checkpoint",
    )
    parser.add_argument(
        "--ratio",
        type=str,
        default="1:1",
        choices=["1:1", "16:9", "9:16", "4:3", "3:4"],
        help="Image aspect ratio",
    )
    parser.add_argument("--steps", type=int, default=25, help="Number of sampling steps (default: 25)")
    parser.add_argument("--guidance-scale", type=float, default=7.0, help="Classifier-Free Guidance scale (default: 7.0)")
    parser.add_argument("--seed", type=int, default=None, help="Random seed for reproducibility")
    return parser.parse_args()


def main():
    args = parse_args()
    output_path = Path(args.output).resolve()
    output_path.parent.mkdir(parents=True, exist_ok=True)

    print(f"[{time.strftime('%X')}] [sdxl_runner] Initializing SDXL pipeline...", flush=True)
    print(f"[{time.strftime('%X')}] [sdxl_runner] Checkpoint: {args.checkpoint}", flush=True)
    print(f"[{time.strftime('%X')}] [sdxl_runner] Prompt: '{args.prompt}'", flush=True)
    print(f"[{time.strftime('%X')}] [sdxl_runner] Target output: {output_path}", flush=True)

    # Standard SDXL resolution buckets (1024x1024 total pixel budget)
    ratio_map = {
        "1:1": (1024, 1024),
        "16:9": (1344, 768),
        "9:16": (768, 1344),
        "4:3": (1152, 896),
        "3:4": (896, 1152),
    }
    width, height = ratio_map.get(args.ratio, (1024, 1024))

    # Import diffusers
    from diffusers import StableDiffusionXLPipeline, EulerAncestralDiscreteScheduler

    t0 = time.time()
    pipe = StableDiffusionXLPipeline.from_single_file(
        args.checkpoint,
        torch_dtype=torch.float16,
        use_safetensors=True,
    )

    # Use Euler a scheduler (best for Pony V6 XL)
    pipe.scheduler = EulerAncestralDiscreteScheduler.from_config(pipe.scheduler.config)

    device = "cuda" if torch.cuda.is_available() else "cpu"
    if device == "cuda":
        pipe.to("cuda")
    else:
        pipe.enable_model_cpu_offload()

    print(f"[{time.strftime('%X')}] [sdxl_runner] Model loaded on {device} ({time.time()-t0:.2f}s).", flush=True)

    gen = None
    if args.seed is not None:
        gen = torch.Generator(device=device).manual_seed(args.seed)

    print(f"[{time.strftime('%X')}] [sdxl_runner] Running diffusion ({args.steps} steps, {width}x{height}, CFG {args.guidance_scale})...", flush=True)
    t_gen = time.time()
    result = pipe(
        prompt=args.prompt,
        negative_prompt=args.negative_prompt,
        width=width,
        height=height,
        num_inference_steps=args.steps,
        guidance_scale=args.guidance_scale,
        generator=gen,
    )
    gen_time = time.time() - t_gen
    print(f"[{time.strftime('%X')}] [sdxl_runner] Diffusion finished in {gen_time:.2f}s ({gen_time/args.steps:.2f}s/step).", flush=True)

    image = result.images[0]
    image.save(output_path, "PNG")
    print(f"[{time.strftime('%X')}] [sdxl_runner] Image saved to {output_path}.", flush=True)

    # Clean up VRAM
    del pipe
    del result
    if torch.cuda.is_available():
        torch.cuda.empty_cache()
    print(f"[{time.strftime('%X')}] [sdxl_runner] VRAM released successfully.", flush=True)


if __name__ == "__main__":
    main()
