#!/usr/bin/env python3
"""
Install machine-wide Git hooks on macOS and Windows.
Copies prepare-commit-msg and prepare-commit-msg.py to core.hooksPath directory.
"""

import os
import shutil
import subprocess
import sys


def get_hooks_dir():
    try:
        hooks_path = subprocess.check_output(
            ["git", "config", "--get", "core.hooksPath"],
            text=True
        ).strip()
        if hooks_path:
            return os.path.expanduser(hooks_path)
    except Exception:
        pass

    # Default fallback
    default_dir = os.path.expanduser("~/.config/git/hooks")
    os.makedirs(default_dir, exist_ok=True)
    subprocess.run(["git", "config", "--global", "core.hooksPath", default_dir], check=True)
    return default_dir


def main():
    hooks_dir = get_hooks_dir()
    repo_root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    templates_hooks = os.path.join(repo_root, "templates", "git", "hooks")
    repo_scripts = os.path.join(repo_root, "scripts")

    print(f"Installing Git hooks into: {hooks_dir}")
    os.makedirs(hooks_dir, exist_ok=True)

    files_to_copy = ["prepare-commit-msg", "prepare-commit-msg.py"]
    for fname in files_to_copy:
        src = os.path.join(templates_hooks, fname)
        if not os.path.exists(src):
            src = os.path.join(repo_scripts, fname)

        dst = os.path.join(hooks_dir, fname)
        if os.path.exists(src):
            shutil.copy2(src, dst)
            # Make executable
            try:
                os.chmod(dst, 0o755)
            except Exception:
                pass
            print(f"  -> Installed {fname}")
        else:
            print(f"  -> Error: {src} not found!")

    # Set up a convenient git alias: git vibe-commit -> git commit -m "ai"
    try:
        subprocess.run(["git", "config", "--global", "alias.vibe-commit", 'commit -m "ai"'], check=True)
        print("  -> Configured Git alias: 'git vibe-commit' (runs git commit -m \"ai\")")
    except Exception as e:
        print(f"  -> Failed to set alias: {e}")

    print("\nGit hooks installed successfully! You can now use:")
    print("  1. git commit -m \"ai\"     (generates message and commits immediately)")
    print("  2. git vibe-commit        (shortcut alias for git commit -m \"ai\")")
    print("  3. git commit             (generates message and opens editor pre-filled)")


if __name__ == "__main__":
    main()
