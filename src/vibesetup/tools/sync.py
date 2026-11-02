"""Cross-platform Sovereign AI Mesh synchronization utility."""

import argparse
import os
import subprocess
import sys
from pathlib import Path


def find_repo_root() -> Path:
    """Locate the repository root containing scripts/render_configs.py."""
    candidates = [
        os.getenv("VIBESETUP_ROOT"),
        Path.cwd(),
        Path(__file__).resolve().parents[3],  # src/vibesetup/tools/sync.py -> root
        Path.home() / "Documents/Projects GH/vibesetup",
        Path.home() / "Projects/vibesetup",
        Path.home() / "Documents/antigravity/vibesetup",
    ]
    for c in candidates:
        if c:
            p = Path(c).resolve()
            if (p / "scripts/render_configs.py").is_file():
                return p
    raise FileNotFoundError("Repository root containing 'scripts/render_configs.py' not found.")


def main(argv=None):
    parser = argparse.ArgumentParser(description="Synchronize Sovereign AI Mesh")
    parser.add_argument(
        "--local-only",
        action="store_true",
        help="Deploy configuration locally only without mesh sync",
    )
    parser.add_argument(
        "--sync-mesh",
        action="store_true",
        default=True,
        help="Synchronize mesh over SSH (default)",
    )
    args = parser.parse_args(argv)

    root = find_repo_root()
    print(f"\033[36m🔄 [vibe-sync] Synchronizing Sovereign AI Mesh from {root}...\033[0m")

    render_script = root / "scripts/render_configs.py"
    cmd = [sys.executable, str(render_script), "--deploy"]
    if not args.local_only:
        cmd.append("--sync-mesh")

    try:
        subprocess.check_call(cmd, cwd=root)
        print("\033[32m✨ [vibe-sync] Mesh is fully synchronized!\033[0m")
        return 0
    except subprocess.CalledProcessError as e:
        print(f"\033[31m❌ [vibe-sync] Synchronization failed with exit code {e.returncode}\033[0m", file=sys.stderr)
        return e.returncode


if __name__ == "__main__":
    sys.exit(main())
