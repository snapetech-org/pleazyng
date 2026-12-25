import plistlib
from pathlib import Path
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parent))
from verify_homebrew_release_version import verify_app_version


class HomebrewReleaseVersionTest(unittest.TestCase):
    def verify(self, version, tag):
        with tempfile.TemporaryDirectory() as temporary:
            info = Path(temporary) / "Info.plist"
            with info.open("wb") as stream:
                plistlib.dump({"CFBundleShortVersionString": version}, stream)
            return verify_app_version(info, tag)

    def test_matches_exact_stable_release_tag(self):
        self.assertEqual(self.verify("3.0.52", "v3.0.52"), "3.0.52")

    def test_rejects_a_different_cask_version(self):
        with self.assertRaisesRegex(ValueError, "does not match"):
            self.verify("3.0.52", "v3.0.53")

    def test_rejects_non_stable_tag(self):
        with self.assertRaisesRegex(ValueError, "stable vMAJOR"):
            self.verify("3.0.52", "v3.0.52-rc1")


if __name__ == "__main__":
    unittest.main()
