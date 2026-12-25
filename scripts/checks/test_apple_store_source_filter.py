"""Exercise the Apple Store filter against the shipped routes and the older release layout."""

import shutil
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts"))

from apple_store_source_filter import apply_apple_store_source_filter, restore_apple_store_source_filter

BASE = (
    "lib/screens/main_screen.dart",
    "lib/screens/settings/services_settings_screen.dart",
    "lib/services/deep_links/deep_link_launcher.dart",
    "lib/navigation/profile_session_screen.dart",
    "lib/product/runtime_product_capabilities.dart",
    "lib/providers/companion_remote_provider.dart",
)
BOOTSTRAP = "lib/ng/ng_bootstrap.dart"
SHELL = "lib/ng/tv/shell/ng_tv_shell.dart"
DESTINATIONS = "lib/ng/tv/shell/ng_configured_destinations.dart"
SYSTEM = "lib/ng/tv/settings/pages/ng_set_system.dart"


class AppleStoreSourceFilterTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        for relative in (*BASE, BOOTSTRAP, SHELL, SYSTEM, DESTINATIONS):
            target = self.root / relative
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(ROOT / relative, target)

    def test_both_tv_routes_are_removed_and_restored(self):
        originals, receipt = apply_apple_store_source_filter(self.root)
        self.assertEqual({entry["path"] for entry in receipt["files"]}, {*BASE, SHELL, SYSTEM, DESTINATIONS})
        for relative in (SHELL, SYSTEM, DESTINATIONS):
            text = (self.root / relative).read_text()
            self.assertNotIn("/games/", text)
            self.assertNotIn("GameLibraryController", text)
            self.assertNotIn("RommController", text)
            self.assertNotIn("tab:games", text)
            self.assertNotIn("NgGamesHost", text)
            self.assertNotIn("NgGameSettingsRow", text)
        self.assertIn("DiscoveryStore.preferenceKey", (self.root / DESTINATIONS).read_text())
        restore_apple_store_source_filter(originals)
        for path in originals:
            self.assertEqual(path.read_bytes(), (ROOT / path.relative_to(self.root)).read_bytes())

    def test_legacy_layout_without_tv_shell(self):
        shutil.rmtree(self.root / "lib/ng")
        profile = self.root / "lib/navigation/profile_session_screen.dart"
        profile.write_text(profile.read_text().replace("appleStoreRestricted || automotiveMediaOnly", "appleStoreRestricted"))
        _, receipt = apply_apple_store_source_filter(self.root)
        self.assertEqual({entry["path"] for entry in receipt["files"]}, set(BASE))
        self.assertNotIn("bindSteamAdmission", profile.read_text())

    def test_unknown_admission_guard_fails_closed(self):
        profile = self.root / "lib/navigation/profile_session_screen.dart"
        text = profile.read_text().replace("appleStoreRestricted || automotiveMediaOnly", "anotherCondition")
        profile.write_text(text)
        with self.assertRaisesRegex(ValueError, "profile Steam admission closure"):
            apply_apple_store_source_filter(self.root)
        self.assertEqual(profile.read_text(), text)

    def test_route_change_fails_before_any_source_is_modified(self):
        (self.root / SYSTEM).write_text("")
        with self.assertRaisesRegex(ValueError, "TV Games settings import"):
            apply_apple_store_source_filter(self.root)
        for relative in (*BASE, SHELL):
            self.assertEqual((self.root / relative).read_bytes(), (ROOT / relative).read_bytes())


if __name__ == "__main__":
    unittest.main()
