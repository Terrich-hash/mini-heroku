import shutil
import tempfile
import unittest
from pathlib import Path

import yaml

from promote import ROOT, release_path, set_release


class PromotionTest(unittest.TestCase):
    def test_promote_exact_digest_and_pull_secret(self):
        with tempfile.TemporaryDirectory() as workspace:
            root = Path(workspace)
            shutil.copytree(ROOT / "clusters", root / "clusters")
            image = "ghcr.io/team/platform/echo@sha256:" + "a" * 64
            with self.assertRaises(ValueError):
                set_release(root, "echo", "production")
            with self.assertRaises(ValueError):
                set_release(root, "echo", "staging", "ghcr.io/team/platform/echo:latest")
            set_release(root, "echo", "staging", image, private=True)
            with self.assertRaises(ValueError):
                set_release(root, "echo", "production", image)
            set_release(root, "echo", "production")
            prod = yaml.safe_load(release_path(root, "production", "echo").read_text())["spec"]
            self.assertEqual(prod["values"]["image"]["reference"], image)
            self.assertEqual(prod["values"]["imagePullSecrets"], [{"name": "ghcr-pull"}])
            self.assertFalse(prod["suspend"])


if __name__ == "__main__":
    unittest.main()
