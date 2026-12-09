"""Keep the offline desktop ANVIL model out of unrelated Flutter bundles."""

import hashlib
import json
from pathlib import Path
import unittest

import yaml


ROOT = Path(__file__).resolve().parents[2]
MODEL = "assets/motion_models/anvil-s-540p.onnx"


class NeuralModelAssetTests(unittest.TestCase):
    @staticmethod
    def bundled_paths(platform):
        """Expand the root pubspec's file/directory declarations for one platform."""
        spec = yaml.safe_load((ROOT / "pubspec.yaml").read_text())
        paths = set()
        for entry in spec["flutter"]["assets"]:
            if isinstance(entry, dict):
                if "platforms" in entry and platform not in entry["platforms"]:
                    continue
                path = entry["path"]
            else:
                path = entry
            if path.endswith("/"):
                paths.update(str(child.relative_to(ROOT)) for child in (ROOT / path).iterdir() if child.is_file())
            else:
                paths.add(path)
        return paths

    def test_windows_and_linux_keep_verified_default_model_available_offline(self):
        manifest = json.loads((ROOT / "assets/motion_models/manifest.json").read_text())
        model = manifest["models"]["anvil-s-540p"]
        data = (ROOT / MODEL).read_bytes()
        self.assertEqual(len(data), model["bytes"])
        self.assertEqual(hashlib.sha256(data).hexdigest(), model["sha256"])
        for platform in ("windows", "linux"):
            with self.subTest(platform=platform):
                assets = self.bundled_paths(platform)
                self.assertIn(MODEL, assets)
                self.assertIn(model["licenseFile"], assets)

    def test_unrelated_platforms_do_not_reinclude_model_through_a_directory(self):
        for platform in ("ios", "macos", "android", "web"):
            with self.subTest(platform=platform):
                self.assertNotIn(MODEL, self.bundled_paths(platform))


if __name__ == "__main__":
    unittest.main()
