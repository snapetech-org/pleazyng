#!/usr/bin/env python3
"""Keep Apple descriptions and reviewer disclosures aligned with the restricted build."""

import sys
from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts"))
from stores.sync_apple_store_listing import COPY_PATH, listing_copy


class AppleListingCopyTests(unittest.TestCase):
    def test_all_apple_platforms_describe_the_actual_feature_scope(self):
        for platform in ("IOS", "TV_OS", "MAC_OS"):
            with self.subTest(platform=platform):
                description, notes = listing_copy(platform)
                self.assertLessEqual(len(description), 4000)
                self.assertLessEqual(len(notes), 4000)
                self.assertIn("paid features available in this Apple version", description)
                self.assertNotIn("includes all features", description.casefold())
                self.assertIn("Steam", notes)
                self.assertIn("Moonlight", notes)
                self.assertIn("Stremio", notes)
                self.assertIn("debrid", notes.casefold())
                self.assertIn("torrent", notes.casefold())
                self.assertIn("emulator", notes.casefold())
                self.assertIn("cannot be enabled by reviewer accounts, remote flags or hidden routes", notes)
                self.assertIn("no preset, catalog or suggested source", notes)
                self.assertIn("recording, scheduled recording, time-shift and downloads are disabled", notes)

    def test_rejects_a_description_that_claims_the_restricted_app_has_every_feature(self):
        source = COPY_PATH.read_text(encoding="utf-8")
        source = source.replace("paid features available in this Apple version", "all features")
        with self.assertRaisesRegex(ValueError, "trial scope"):
            listing_copy("IOS", source)


if __name__ == "__main__":
    unittest.main()
