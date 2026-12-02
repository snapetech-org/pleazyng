from __future__ import annotations

from pathlib import Path
import tempfile
import unittest

from scripts.apple_store_assets import EXCLUDED_PROVIDER_MARKS, EXCLUDED_STORE_LICENSES, restrict_store_asset_manifest


class AppleStoreAssetManifestTests(unittest.TestCase):
    def test_filters_only_excluded_license_entries_and_can_restore(self):
        source = b"flutter:\n  assets:\n" + b"".join(
            f"    - assets/licenses/{name}\n".encode() for name in EXCLUDED_STORE_LICENSES
        ) + b"    - assets/licenses/MilkRust_Native.txt\n"
        with tempfile.TemporaryDirectory() as temporary:
            pubspec = Path(temporary) / "pubspec.yaml"
            pubspec.write_bytes(source)

            original = restrict_store_asset_manifest(pubspec)

            self.assertEqual(original, source)
            self.assertEqual(pubspec.read_bytes(), b"flutter:\n  assets:\n    - assets/licenses/MilkRust_Native.txt\n")
            pubspec.write_bytes(original)
            self.assertEqual(pubspec.read_bytes(), source)

    def test_rejects_missing_or_duplicate_entries_without_mutating(self):
        for source in (
            b"flutter:\n  assets:\n    - assets/licenses/Moonlight_NOTICE.txt\n",
            b"flutter:\n  assets:\n" + b"".join(
                f"    - assets/licenses/{name}\n".encode() for name in EXCLUDED_STORE_LICENSES
            ) + b"    - assets/licenses/Libtorrent.txt\n",
        ):
            with self.subTest(source=source), tempfile.TemporaryDirectory() as temporary:
                pubspec = Path(temporary) / "pubspec.yaml"
                pubspec.write_bytes(source)
                with self.assertRaisesRegex(ValueError, "Expected exactly one"):
                    restrict_store_asset_manifest(pubspec)
                self.assertEqual(pubspec.read_bytes(), source)

    def test_store_manifest_lists_provider_marks_without_debrid_assets(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            marks = root / "assets/provider_marks"
            marks.mkdir(parents=True)
            for name in ("jellyfin.svg", *EXCLUDED_PROVIDER_MARKS):
                (marks / name).write_text("asset", encoding="utf-8")
            pubspec = root / "pubspec.yaml"
            source = b"flutter:\n  assets:\n" + b"".join(
                f"    - assets/licenses/{name}\n".encode() for name in EXCLUDED_STORE_LICENSES
            ) + b"    - assets/provider_marks/\n"
            pubspec.write_bytes(source)
            original = restrict_store_asset_manifest(pubspec)
            filtered = pubspec.read_bytes()
            self.assertEqual(original, source)
            self.assertIn(b"assets/provider_marks/jellyfin.svg", filtered)
            for name in EXCLUDED_PROVIDER_MARKS:
                self.assertNotIn(f"assets/provider_marks/{name}".encode(), filtered)
            pubspec.write_bytes(original)
            self.assertEqual(pubspec.read_bytes(), source)


if __name__ == "__main__":
    unittest.main()
