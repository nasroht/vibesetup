"""Repository-wide fail-closed admission guard for local GPU image workloads.

Live admission stays closed until a separately reviewed ownership, perimeter,
recovery, and coexistence acceptance replaces this adapter.
"""
from __future__ import annotations

import argparse
import sys


class ImageAdmissionClosed(RuntimeError):
    """Raised before any image model, GPU, output, or service side effect."""


def require_live_image_admission(entrypoint: str) -> None:
    label = " ".join(str(entrypoint).split())[:80] or "unknown entrypoint"
    raise ImageAdmissionClosed(
        f"{label}: live image admission is closed pending security and ownership acceptance; "
        "no model, service, or output was changed."
    )


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Fail-closed VibeSetup image admission check")
    parser.add_argument("--entrypoint", default="direct image launcher")
    args = parser.parse_args(argv)
    try:
        require_live_image_admission(args.entrypoint)
    except ImageAdmissionClosed as exc:
        print(str(exc), file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
