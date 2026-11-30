import plistlib
from pathlib import Path
import tempfile
import unittest

from scripts.provider_build_config import configure_google_ios, public_provider_defines


class ProviderBuildConfigTest(unittest.TestCase):
    def test_only_public_values_for_the_target_are_used(self):
        environment = {
            "PLEAZYNG_TRAKT_CLIENT_ID": "public-trakt-id",
            "PLEAZYNG_TRAKT_DEVELOPMENT_CLIENT_ID": "development-id",
            "PLEAZYNG_TRAKT_CLIENT_SECRET": "private",
            "GOOGLE_DRIVE_DESKTOP_CLIENT_ID": "12345-desktop.apps.googleusercontent.com",
            "GOOGLE_DRIVE_IOS_CLIENT_ID": "12345-ios.apps.googleusercontent.com",
            "GOOGLE_DRIVE_SERVER_CLIENT_ID": "12345-web.apps.googleusercontent.com",
            "ENABLE_APPLE_MUSICKIT": "true",
        }
        self.assertEqual(public_provider_defines("tv", environment), {
            "PLEAZYNG_TRAKT_CLIENT_ID": "public-trakt-id",
        })
        self.assertEqual(public_provider_defines("desktop", {}), {})
        defines = public_provider_defines("ios", environment)
        self.assertEqual(defines["ENABLE_APPLE_MUSICKIT"], "true")
        self.assertNotIn("GOOGLE_DRIVE_DESKTOP_CLIENT_ID", defines)
        with self.assertRaisesRegex(ValueError, "PLEAZYNG_MAL_CLIENT_ID"):
            public_provider_defines("desktop", {"PLEAZYNG_MAL_CLIENT_ID": "invalid\nvalue"})

    def test_ios_sheet_preserves_other_deep_links_and_replaces_google_scheme(self):
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / "Info.plist"
            existing = {"CFBundleURLName": "source", "CFBundleURLSchemes": ["pleazyng-source"]}
            path.write_bytes(plistlib.dumps({"CFBundleURLTypes": [existing]}))
            configure_google_ios(path, "111-old.apps.googleusercontent.com")
            configure_google_ios(path, "123-new.apps.googleusercontent.com")
            result = plistlib.loads(path.read_bytes())
        self.assertEqual(result["GIDClientID"], "123-new.apps.googleusercontent.com")
        self.assertEqual(result["CFBundleURLTypes"][0], existing)
        self.assertEqual(len(result["CFBundleURLTypes"]), 2)
        self.assertEqual(result["CFBundleURLTypes"][1]["CFBundleURLSchemes"], [
            "com.googleusercontent.apps.123-new",
        ])


if __name__ == "__main__":
    unittest.main()
