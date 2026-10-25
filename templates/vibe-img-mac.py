#!/usr/bin/env python3
"""
vibe-img - Sovereign AI Mesh Cross-Device Imaging Client for macOS
Executes FLUX.2 Klein generation on the Windows RTX 5080 speed node (win)
and seamlessly transfers the generated image(s) back into your active working directory on Mac.
"""

import os
import sys
import uuid
import subprocess
import argparse
from pathlib import Path

def notify(title, message):
    script_path = Path.home() / ".local" / "bin" / "vibe-notify.sh"
    if script_path.exists():
        subprocess.run(["bash", str(script_path), title, message], check=False)
    else:
        apple_script = f'display notification "{message}" with title "{title}" sound name "Glass"'
        subprocess.run(["osascript", "-e", apple_script], check=False)

def main():
    parser = argparse.ArgumentParser(
        description="vibe-img - Sovereign AI Mesh Imaging CLI (Remote Execution via RTX 5080)"
    )
    parser.add_argument("mode", choices=["wallpaper", "icon", "edit", "generate"], help="Generation mode")
    parser.add_argument("pos_prompt", nargs="?", default=None, help="Prompt (positional shortcut)")
    parser.add_argument("-Prompt", "--prompt", "-p", dest="prompt", default=None, help="Prompt text")
    parser.add_argument("-Output", "--output", "-o", dest="output", default=None, help="Target output filename")
    parser.add_argument("-Input", "--input", "-i", dest="input_image", default=None, help="Input image for editing")
    parser.add_argument("-Aspect", "--aspect", "-Ratio", "--ratio", "-a", dest="ratio", default="16:9", help="Aspect ratio (16:9, 1:1, 9:16, 4:3, 21:9)")
    parser.add_argument("-Steps", "--steps", "-s", dest="steps", type=int, default=4, help="Inference steps (default: 4)")
    parser.add_argument("--dry-run", action="store_true", help="Perform a dry-run test without generating")

    args = parser.parse_args()

    prompt = args.prompt or args.pos_prompt
    if not prompt:
        print("[vibe-img] Error: Prompt is required.", file=sys.stderr)
        sys.exit(1)

    # Resolve default output name
    if not args.output:
        defaults = {
            "wallpaper": "wallpaper.png",
            "icon": "icon.png",
            "generate": "generated.png",
            "edit": "edited.png"
        }
        output_name = defaults.get(args.mode, "output.png")
    else:
        output_name = args.output

    local_dir = Path.cwd().resolve()
    target_path = local_dir / output_name

    job_id = str(uuid.uuid4())[:8]
    remote_temp = f"C:/Temp/vibe-img/{job_id}"
    remote_win_temp = f"C:\\Temp\\vibe-img\\{job_id}"

    print(f"[vibe-img] 🚀 Dispatching {args.mode} request to RTX 5080 speed node (miniwin)...")
    print(f"[vibe-img] Prompt: '{prompt}'")
    print(f"[vibe-img] Output destination: {target_path}")

    # 1. Create remote workspace on Windows
    create_dir_ps = f"New-Item -ItemType Directory -Path '{remote_win_temp}' -Force | Out-Null"
    subprocess.run(["ssh", "-o", "BatchMode=yes", "win", f"powershell -NoProfile -Command \"{create_dir_ps}\""], check=True)

    try:
        # 2. Upload input image if in edit mode
        remote_input_arg = ""
        if args.mode == "edit":
            if not args.input_image or not Path(args.input_image).exists():
                print(f"[vibe-img] Error: Input image '{args.input_image}' not found!", file=sys.stderr)
                sys.exit(1)
            local_input = Path(args.input_image).resolve()
            print(f"[vibe-img] 📤 Uploading input image '{local_input.name}' to speed node...")
            subprocess.run(["scp", "-o", "BatchMode=yes", str(local_input), f"win:{remote_temp}/{local_input.name}"], check=True)
            remote_input_arg = f"-InputPath '{remote_win_temp}\\{local_input.name}'"

        # 3. Build remote PowerShell command using base64 encoding to prevent all quoting issues
        dry_run_flag = "-DryRun" if args.dry_run else ""
        escaped_prompt = prompt.replace("'", "''")
        ps_cmd = (
            f"& 'C:\\Scripts\\vibe-img.ps1' {args.mode} "
            f"-Prompt '{escaped_prompt}' "
            f"-Output '{remote_win_temp}\\{output_name}' "
            f"-Ratio '{args.ratio}' "
            f"-Steps {args.steps} "
            f"{remote_input_arg} {dry_run_flag}"
        )

        import base64
        b64_cmd = base64.b64encode(ps_cmd.encode("utf-16-le")).decode("ascii")

        # 4. Stream execution live to Mac console
        res = subprocess.run([
            "ssh", "-o", "BatchMode=yes", "win",
            f"powershell -NoProfile -ExecutionPolicy Bypass -EncodedCommand {b64_cmd}"
        ])

        if res.returncode != 0:
            print(f"[vibe-img] ❌ Error: Generation failed on speed node (exit code: {res.returncode})", file=sys.stderr)
            notify("Sovereign AI Mesh ❌", "vibe-img generation failed on speed node.")
            sys.exit(res.returncode)

        if not args.dry_run:
            # 5. Transfer generated assets back to Mac local directory
            print(f"[vibe-img] 📥 Transferring generated asset(s) to {local_dir}...")
            # Copy all generated files (.png, .ico, etc.)
            subprocess.run(["scp", "-o", "BatchMode=yes", f"win:{remote_temp}/*", str(local_dir)], check=True)

            # Check local file
            if target_path.exists() or (local_dir / (target_path.stem + ".png")).exists():
                actual_file = target_path if target_path.exists() else (local_dir / (target_path.stem + ".png"))
                file_size_mb = actual_file.stat().st_size / (1024 * 1024)
                print(f"[vibe-img] ✨ Successfully generated: {actual_file} ({file_size_mb:.2f} MB)")
                notify("Sovereign AI Mesh 🎨", f"Generated {actual_file.name} ({file_size_mb:.2f} MB)")
            else:
                print(f"[vibe-img] ⚠️ Warning: Expected output file '{target_path.name}' was not found after transfer.", file=sys.stderr)

    finally:
        # 6. Clean up remote temp directory
        cleanup_ps = f"Remove-Item -Path '{remote_win_temp}' -Recurse -Force -ErrorAction SilentlyContinue"
        subprocess.run(["ssh", "-o", "BatchMode=yes", "win", f"powershell -NoProfile -Command \"{cleanup_ps}\""], check=False)

if __name__ == "__main__":
    main()
