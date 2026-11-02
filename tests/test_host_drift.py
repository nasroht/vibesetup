import sys
import unittest
from pathlib import Path

# Add project root and scripts dir to path
ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
sys.path.insert(0, str(ROOT / "scripts"))

from render_configs import check_drift


class TestHostDrift(unittest.TestCase):
    def test_host_scripts_match_repo_templates(self):
        """Validates that all deployed scripts on the host node match repository templates."""
        result = check_drift()
        self.assertEqual(result, 0, "Host scripts have drifted from repository templates. Run 'python scripts/render_configs.py --deploy' to sync.")


if __name__ == "__main__":
    unittest.main()
