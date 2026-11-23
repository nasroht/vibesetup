#!/usr/bin/env python3
"""
flux_runner.py - Sovereign AI Mesh FLUX.2 Klein Image Generation Engine
Supports:
  - wallpaper: Native generation + Real-ESRGAN x4 upscale (up to 7680x4320) with tiled VRAM safety
  - icon: 1024x1024 generation + rembg background removal + multi-res .ico export
  - edit: Multi-reference / image-to-image editing
  - generate: General text-to-image with arbitrary aspect ratios
"""

import os
import sys
import time
import argparse
from pathlib import Path

from image_admission import require_live_image_admission
from image_admission import gpu_image_lease

require_live_image_admission("flux_runner")

from PIL import Image
import torch
import torch.nn as nn
import torch.nn.functional as F

# Ensure unbuffered output
sys.stdout.reconfigure(line_buffering=True)

# ---------------------------------------------------------------------------
# Real-ESRGAN Pure PyTorch Architecture (RRDBNet) with Tiled Inference
# ---------------------------------------------------------------------------
class ResidualDenseBlock(nn.Module):
    def __init__(self, num_feat=64, num_grow_ch=32):
        super().__init__()
        self.conv1 = nn.Conv2d(num_feat, num_grow_ch, 3, 1, 1)
        self.conv2 = nn.Conv2d(num_feat + num_grow_ch, num_grow_ch, 3, 1, 1)
        self.conv3 = nn.Conv2d(num_feat + 2 * num_grow_ch, num_grow_ch, 3, 1, 1)
        self.conv4 = nn.Conv2d(num_feat + 3 * num_grow_ch, num_grow_ch, 3, 1, 1)
        self.conv5 = nn.Conv2d(num_feat + 4 * num_grow_ch, num_feat, 3, 1, 1)
        self.lrelu = nn.LeakyReLU(negative_slope=0.2, inplace=True)

    def forward(self, x):
        x1 = self.lrelu(self.conv1(x))
        x2 = self.lrelu(self.conv2(torch.cat((x, x1), 1)))
        x3 = self.lrelu(self.conv3(torch.cat((x, x1, x2), 1)))
        x4 = self.lrelu(self.conv4(torch.cat((x, x1, x2, x3), 1)))
        x5 = self.conv5(torch.cat((x, x1, x2, x3, x4), 1))
        return x5 * 0.2 + x

class RRDB(nn.Module):
    def __init__(self, num_feat=64, num_grow_ch=32):
        super().__init__()
        self.rdb1 = ResidualDenseBlock(num_feat, num_grow_ch)
        self.rdb2 = ResidualDenseBlock(num_feat, num_grow_ch)
        self.rdb3 = ResidualDenseBlock(num_feat, num_grow_ch)

    def forward(self, x):
        out = self.rdb1(x)
        out = self.rdb2(out)
        out = self.rdb3(out)
        return out * 0.2 + x

class RRDBNet(nn.Module):
    def __init__(self, num_in_ch=3, num_out_ch=3, scale=4, num_feat=64, num_block=23, num_grow_ch=32):
        super().__init__()
        self.scale = scale
        self.conv_first = nn.Conv2d(num_in_ch, num_feat, 3, 1, 1)
        self.body = nn.Sequential(*[RRDB(num_feat, num_grow_ch) for _ in range(num_block)])
        self.conv_body = nn.Conv2d(num_feat, num_feat, 3, 1, 1)
        self.conv_up1 = nn.Conv2d(num_feat, num_feat, 3, 1, 1)
        self.conv_up2 = nn.Conv2d(num_feat, num_feat, 3, 1, 1)
        self.conv_hr = nn.Conv2d(num_feat, num_feat, 3, 1, 1)
        self.conv_last = nn.Conv2d(num_feat, num_out_ch, 3, 1, 1)
        self.lrelu = nn.LeakyReLU(negative_slope=0.2, inplace=True)

    def forward(self, x):
        feat = self.conv_first(x)
        body_feat = self.conv_body(self.body(feat))
        feat = feat + body_feat
        feat = self.lrelu(self.conv_up1(F.interpolate(feat, scale_factor=2, mode='nearest')))
        feat = self.lrelu(self.conv_up2(F.interpolate(feat, scale_factor=2, mode='nearest')))
        out = self.conv_last(self.lrelu(self.conv_hr(feat)))
        return out

def upscale_image_realesrgan(img: Image.Image, weights_path: str, device="cuda", tile_size=512, tile_pad=32) -> Image.Image:
    """Upscales a PIL Image using Real-ESRGAN x4plus with tiled processing for low VRAM overhead."""
    print(f"[{time.strftime('%X')}] [Upscaler] Loading Real-ESRGAN x4plus from {weights_path}...", flush=True)
    model = RRDBNet(num_in_ch=3, num_out_ch=3, scale=4, num_feat=64, num_block=23, num_grow_ch=32)
    ckpt = torch.load(weights_path, map_location='cpu', weights_only=False)
    key = 'params_ema' if 'params_ema' in ckpt else ('params' if 'params' in ckpt else None)
    state_dict = ckpt[key] if key else ckpt
    model.load_state_dict(state_dict, strict=True)
    model = model.eval().to(device)

    import numpy as np
    rgb_img = img.convert("RGB")
    img_np = np.array(rgb_img).astype(np.float32) / 255.0
    t = torch.from_numpy(img_np).permute(2, 0, 1).unsqueeze(0).to(device)

    b, c, h, w = t.shape
    scale = 4
    output_h = h * scale
    output_w = w * scale
    output = torch.zeros((b, c, output_h, output_w), device=device)

    tiles_x = (w + tile_size - 1) // tile_size
    tiles_y = (h + tile_size - 1) // tile_size
    total_tiles = tiles_x * tiles_y
    print(f"[{time.strftime('%X')}] [Upscaler] Processing {total_tiles} tiles ({tiles_x}x{tiles_y}) for {output_w}x{output_h} neural super-resolution...", flush=True)

    with torch.no_grad():
        for yi in range(tiles_y):
            for xi in range(tiles_x):
                ofs_x = xi * tile_size
                ofs_y = yi * tile_size
                
                in_x0 = max(ofs_x - tile_pad, 0)
                in_x1 = min(ofs_x + tile_size + tile_pad, w)
                in_y0 = max(ofs_y - tile_pad, 0)
                in_y1 = min(ofs_y + tile_size + tile_pad, h)

                in_tile = t[:, :, in_y0:in_y1, in_x0:in_x1]
                out_tile = model(in_tile)

                out_x0 = ofs_x * scale
                out_x1 = min((ofs_x + tile_size) * scale, output_w)
                out_y0 = ofs_y * scale
                out_y1 = min((ofs_y + tile_size) * scale, output_h)

                tile_crop_x0 = (ofs_x - in_x0) * scale
                tile_crop_x1 = tile_crop_x0 + (out_x1 - out_x0)
                tile_crop_y0 = (ofs_y - in_y0) * scale
                tile_crop_y1 = tile_crop_y0 + (out_y1 - out_y0)

                output[:, :, out_y0:out_y1, out_x0:out_x1] = out_tile[:, :, tile_crop_y0:tile_crop_y1, tile_crop_x0:tile_crop_x1]

    out_np = output.squeeze(0).permute(1, 2, 0).clamp(0, 1).cpu().numpy()
    out_np = (out_np * 255.0).round().astype(np.uint8)
    del model, t, output
    torch.cuda.empty_cache()
    return Image.fromarray(out_np)

# ---------------------------------------------------------------------------
# Main FLUX.2 Klein Generation Routine
# ---------------------------------------------------------------------------
def resolve_dimensions(mode: str, ratio: str):
    """Return (gen_width, gen_height, target_size) for FLUX.2 Klein generation."""
    if mode == "icon":
        return 1024, 1024, None
    if mode == "wallpaper":
        wallpaper_map = {
            "16:9": (1920, 1072, None),
            "21:9": (1792, 768, (3440, 1440)),
            "32:9": (2048, 576, (5120, 1440)),
        }
        return wallpaper_map.get(ratio, (1920, 1072, None))
    ratio_map = {
        "1:1": (1024, 1024),
        "16:9": (1344, 768),
        "9:16": (768, 1344),
        "4:3": (1152, 864),
        "3:2": (1216, 816),
        "21:9": (1536, 640),
        "32:9": (2048, 576),
    }
    w, h = ratio_map.get(ratio, (1024, 1024))
    return w, h, None


def main():
    parser = argparse.ArgumentParser(description="FLUX.2 Klein Unified Generator")
    parser.add_argument("--mode", type=str, default="wallpaper", choices=["wallpaper", "icon", "edit", "generate"])
    parser.add_argument("--prompt", type=str, required=True, help="Generation prompt")
    parser.add_argument("--input", type=str, default=None, help="Input image for editing")
    parser.add_argument("--output", type=str, default="wallpaper.png", help="Target output filepath")
    parser.add_argument("--steps", type=int, default=4, help="Inference steps (distilled default is 4)")
    parser.add_argument("--ratio", type=str, default="16:9", help="Aspect ratio (16:9, 1:1, 9:16, 4:3, 3:2, 21:9, 32:9)")
    parser.add_argument("--seed", type=int, default=None, help="Random seed")
    parser.add_argument("--model-dir", type=str, default=r"D:\AI-Models\FLUX.2-klein-4B")
    parser.add_argument("--upscaler-path", type=str, default=r"D:\AI-Models\upscalers\RealESRGAN_x4plus.pth")

    args = parser.parse_args()
    
    output_path = Path(args.output).resolve()
    output_path.parent.mkdir(parents=True, exist_ok=True)

    print(f"[{time.strftime('%X')}] [flux_runner] Initializing FLUX.2 Klein pipeline (Mode: {args.mode})...", flush=True)
    print(f"[{time.strftime('%X')}] [flux_runner] Prompt: '{args.prompt}'", flush=True)
    print(f"[{time.strftime('%X')}] [flux_runner] Target output: {output_path}", flush=True)

    # Resolve dimensions based on ratio / mode
    width, height, target_size = resolve_dimensions(args.mode, args.ratio)

    # Import diffusers pipeline
    from diffusers import Flux2KleinPipeline
    
    t0 = time.time()
    pipe = Flux2KleinPipeline.from_pretrained(
        args.model_dir,
        torch_dtype=torch.bfloat16
    )
    pipe.enable_model_cpu_offload()
    print(f"[{time.strftime('%X')}] [flux_runner] Pipeline loaded & CPU offloading active ({time.time()-t0:.2f}s).", flush=True)

    # Set generator seed if provided
    device = "cuda" if torch.cuda.is_available() else "cpu"
    gen = None
    if args.seed is not None:
        gen = torch.Generator(device=device).manual_seed(args.seed)

    print(f"[{time.strftime('%X')}] [flux_runner] Starting {args.steps}-step diffusion ({width}x{height})...", flush=True)
    t_start = time.time()
    
    call_kwargs = {
        "prompt": args.prompt,
        "height": height,
        "width": width,
        "guidance_scale": 1.0,
        "num_inference_steps": args.steps,
    }
    if gen:
        call_kwargs["generator"] = gen

    if args.mode == "edit":
        if not args.input or not Path(args.input).exists():
            print(f"[ERROR] Input image '{args.input}' not found for edit mode!", file=sys.stderr)
            sys.exit(1)
        input_img = Image.open(args.input).convert("RGB")
        call_kwargs["image"] = input_img

    result = pipe(**call_kwargs)
    image = result.images[0]
    gen_time = time.time() - t_start
    print(f"[{time.strftime('%X')}] [flux_runner] Diffusion finished in {gen_time:.2f}s ({gen_time/args.steps:.2f}s/step).", flush=True)

    # Free FLUX pipeline to release VRAM before any post-processing
    del pipe
    del result
    torch.cuda.empty_cache()

    # Post-processing per mode
    if args.mode == "wallpaper":
        if Path(args.upscaler_path).exists():
            try:
                image = upscale_image_realesrgan(image, args.upscaler_path, device=device)
            except Exception as e:
                print(f"[{time.strftime('%X')}] [WARNING] Real-ESRGAN upscale failed ({e}), saving native resolution.", flush=True)
        else:
            print(f"[{time.strftime('%X')}] Upscaler model not found at {args.upscaler_path}, saving native resolution.", flush=True)
        
        if target_size is not None and (image.width, image.height) != target_size:
            lanczos = getattr(Image, "Resampling", Image).LANCZOS
            print(f"[{time.strftime('%X')}] [flux_runner] Resizing wallpaper {image.width}x{image.height} -> {target_size[0]}x{target_size[1]} (LANCZOS)...", flush=True)
            image = image.resize(target_size, lanczos)

        image.save(output_path, quality=95)
        print(f"[{time.strftime('%X')}] [SUCCESS] Wallpaper saved: {output_path} ({image.width}x{image.height})", flush=True)

    elif args.mode == "icon":
        print(f"[{time.strftime('%X')}] [rembg] Removing background for icon transparency...", flush=True)
        import rembg
        trans_image = rembg.remove(image)
        
        # Save transparent PNG
        png_out = output_path.with_suffix(".png")
        trans_image.save(png_out)
        print(f"[{time.strftime('%X')}] [SUCCESS] Transparent icon saved: {png_out}", flush=True)
        
        # Save multi-res Windows .ico
        ico_out = output_path.with_suffix(".ico")
        icon_sizes = [(256, 256), (128, 128), (64, 64), (48, 48), (32, 32), (16, 16)]
        trans_image.save(ico_out, format="ICO", sizes=icon_sizes)
        print(f"[{time.strftime('%X')}] [SUCCESS] Multi-resolution icon saved: {ico_out}", flush=True)

    else:
        # Standard generate or edit
        image.save(output_path)
        print(f"[{time.strftime('%X')}] [SUCCESS] Image saved: {output_path} ({image.width}x{image.height})", flush=True)

    if not output_path.exists() and not output_path.with_suffix(".png").exists():
        print(f"[ERROR] Output file was not created on disk: {output_path}", file=sys.stderr)
        sys.exit(1)

    print(f"[{time.strftime('%X')}] [flux_runner] All operations successfully completed.", flush=True)

if __name__ == "__main__":
    main()
