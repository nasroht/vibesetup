"""VibeSetup Operations & Repository Integrity Package."""
from pathlib import Path
from vibesetup.tools.sync import find_repo_root


def get_repository_checker_script() -> Path:
    return find_repo_root() / "scripts" / "check_repository.py"
