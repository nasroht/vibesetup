"""Coordinated admission and GPU lease manager for local RTX 5080 image workloads.

Coordinates with gpu-guard.ps1 via C:/Scripts/vibe-image.active.json and targeted
owned-LLM eviction (never stopping the shared LM Studio HTTP server).
Can be closed on demand via C:/Scripts/vibe-image.maintenance or VIBE_IMAGE_ADMISSION=closed.
"""
from __future__ import annotations

import argparse
import contextlib
from datetime import datetime, timezone
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import time

MAINTENANCE_FILE = Path(__file__).with_name("vibe-image.maintenance")
LEASE_FILE = Path(__file__).with_name("vibe-image.active.json")
CLOSED_VALUES = {"closed", "disabled", "0", "false", "no"}
DEFAULT_PREEMPT_MODELS: tuple[str, ...] = (
    "qwen3-14b",
    "qwen/qwen3-14b",
    "google/gemma-4-26b-a4b",
    "gemma-4-26b-a4b",
    "unsloth/gemma-4-26b-a4b-it",
)


class ImageAdmissionClosed(RuntimeError):
    """Raised before any image model, GPU, output, or service side effect when admission is closed."""


def is_image_admission_open() -> bool:
    env_val = os.environ.get("VIBE_IMAGE_ADMISSION", "enabled").strip().lower()
    if env_val in CLOSED_VALUES:
        return False
    if MAINTENANCE_FILE.exists():
        return False
    return True


def require_live_image_admission(entrypoint: str) -> None:
    label = " ".join(str(entrypoint).split())[:80] or "unknown entrypoint"
    if not is_image_admission_open():
        raise ImageAdmissionClosed(
            f"{label}: live image admission is closed; "
            "no model, service, or output was changed."
        )


def _get_free_vram_mb() -> int | None:
    try:
        res = subprocess.run(
            ["nvidia-smi", "--query-gpu=memory.free", "--format=csv,noheader,nounits"],
            capture_output=True,
            text=True,
            timeout=5,
            check=False,
        )
        if res.returncode == 0 and res.stdout.strip():
            return int(res.stdout.strip().splitlines()[0].strip())
    except Exception:
        pass
    return None


def _resolve_lms_binary() -> str | None:
    candidates = [
        Path.home() / ".lmstudio" / "bin" / "lms.exe",
        Path("C:/Users/nasroht/.lmstudio/bin/lms.exe"),
    ]
    for cand in candidates:
        if cand.is_file():
            return str(cand)
    return shutil.which("lms")


def _get_loaded_lms_models(lms_bin: str) -> list[dict] | None:
    try:
        res = subprocess.run(
            [lms_bin, "ps", "--json"],
            capture_output=True,
            text=True,
            timeout=15,
            check=False,
        )
        if res.returncode != 0 or not res.stdout.strip():
            return None
        parsed = json.loads(res.stdout)
        if isinstance(parsed, list):
            return [item for item in parsed if isinstance(item, dict)]
    except Exception:
        pass
    return None


def preempt_qwen_if_needed(
    required_free_vram_mb: int = 10000,
    model_identifier: str | None = None,
    model_identifiers: tuple[str, ...] = DEFAULT_PREEMPT_MODELS,
) -> list[str]:
    """Unload owned local LLMs if free VRAM is below threshold; never stop LM Studio HTTP server."""
    free_mb = _get_free_vram_mb()
    if free_mb is not None and free_mb >= required_free_vram_mb:
        return []
    lms_bin = _resolve_lms_binary()
    if not lms_bin:
        return []

    allowlist = (model_identifier,) if model_identifier else model_identifiers
    loaded = _get_loaded_lms_models(lms_bin)
    targets: list[str] = []
    if loaded is not None:
        seen: set[str] = set()
        for entry in loaded:
            ident = str(entry.get("identifier") or "")
            key = str(entry.get("modelKey") or "")
            if (ident and ident in allowlist) or (key and key in allowlist):
                target = ident or key
                if target not in seen:
                    seen.add(target)
                    targets.append(target)
    else:
        targets = [model_identifier] if model_identifier else ["qwen3-14b", "google/gemma-4-26b-a4b"]

    unloaded: list[str] = []
    for target in targets:
        try:
            subprocess.run(
                [lms_bin, "unload", target],
                capture_output=True,
                text=True,
                timeout=30,
                check=False,
            )
            unloaded.append(target)
        except Exception:
            pass
    if unloaded:
        time.sleep(1.5)
    return unloaded


@contextlib.contextmanager
def gpu_image_lease(entrypoint: str, required_free_vram_mb: int = 10000):
    """Acquire or join an active GPU image lease and ensure sufficient VRAM for diffusion."""
    require_live_image_admission(entrypoint)
    label = " ".join(str(entrypoint).split())[:80] or "image-runner"
    created_here = False
    my_pid = os.getpid()

    try:
        if not LEASE_FILE.exists():
            record = {
                "version": 1,
                "owner": label,
                "pid": my_pid,
                "started_utc": datetime.now(timezone.utc).isoformat(),
            }
            LEASE_FILE.write_text(json.dumps(record, indent=2) + "\n", encoding="utf-8")
            created_here = True
    except Exception:
        pass

    try:
        preempt_qwen_if_needed(required_free_vram_mb=required_free_vram_mb)
        yield
    finally:
        if created_here:
            try:
                if LEASE_FILE.exists():
                    data = json.loads(LEASE_FILE.read_text(encoding="utf-8"))
                    if data.get("pid") == my_pid:
                        LEASE_FILE.unlink(missing_ok=True)
            except Exception:
                try:
                    LEASE_FILE.unlink(missing_ok=True)
                except Exception:
                    pass


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Coordinated VibeSetup image admission check")
    parser.add_argument("--entrypoint", default="direct image launcher")
    parser.add_argument(
        "--preempt-llms",
        action="store_true",
        help="Unload owned local LLMs if free VRAM is below threshold after admission passes",
    )
    parser.add_argument("--required-free-vram-mb", type=int, default=10000)
    args = parser.parse_args(argv)
    try:
        require_live_image_admission(args.entrypoint)
    except ImageAdmissionClosed as exc:
        print(str(exc), file=sys.stderr)
        return 2
    if args.preempt_llms:
        preempt_qwen_if_needed(required_free_vram_mb=args.required_free_vram_mb)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
