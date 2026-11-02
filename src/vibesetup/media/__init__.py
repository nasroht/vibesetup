"""VibeSetup Media & GPU Guard Interface Package."""
from pathlib import Path
from vibesetup.tools.sync import find_repo_root


def get_image_admission_script() -> Path:
    return find_repo_root() / "templates" / "services" / "image_admission.py"
