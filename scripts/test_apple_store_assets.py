from __future__ import annotations

from pathlib import Path
import os
import stat
import tempfile
import unittest
from unittest.mock import patch

from scripts.apple_store_assets import (
    EXCLUDED_PROVIDER_MARKS,
    EXCLUDED_STORE_LICENSES,
    purge_generated_store_assets,
    restrict_store_asset_manifest,
    restore_asset_manifest,
)


class AppleStoreAssetManifestTests(unittest.TestCase):
    def test_manifest_partial_write_failure_leaves_original_bytes_intact(self):
        source = b"flutter:\n  assets:\n" + b"".join(
            f"    - assets/licenses/{name}\n".encode() for name in EXCLUDED_STORE_LICENSES
        )
        with tempfile.TemporaryDirectory() as temporary:
            pubspec = Path(temporary) / "pubspec.yaml"
            pubspec.write_bytes(source)
            write = os.write
            writes = 0

            def fail_after_partial_write(fd, data):
                nonlocal writes
                writes += 1
                if writes == 1:
                    write(fd, data[: max(1, len(data) // 2)])
                    raise OSError("injected manifest write failure")
                return write(fd, data)

            with patch("scripts.apple_store_assets.os.write", fail_after_partial_write):
                with self.assertRaisesRegex(OSError, "injected manifest write failure"):
                    restrict_store_asset_manifest(pubspec)

            self.assertEqual(writes, 1)
            self.assertEqual(pubspec.read_bytes(), source)
            self.assertEqual(list(pubspec.parent.glob(".pubspec.yaml.*.tmp")), [])

    def test_manifest_replace_failure_leaves_original_bytes_intact(self):
        source = b"flutter:\n  assets:\n" + b"".join(
            f"    - assets/licenses/{name}\n".encode() for name in EXCLUDED_STORE_LICENSES
        )
        with tempfile.TemporaryDirectory() as temporary:
            pubspec = Path(temporary) / "pubspec.yaml"
            pubspec.write_bytes(source)
            with patch("scripts.apple_store_assets.os.replace", side_effect=OSError("injected replace failure")):
                with self.assertRaisesRegex(OSError, "injected replace failure"):
                    restrict_store_asset_manifest(pubspec)

            self.assertEqual(pubspec.read_bytes(), source)
            self.assertEqual(list(pubspec.parent.glob(".pubspec.yaml.*.tmp")), [])

    def test_restore_partial_write_failure_leaves_filtered_bytes_intact(self):
        source = b"flutter:\n  assets:\n" + b"".join(
            f"    - assets/licenses/{name}\n".encode() for name in EXCLUDED_STORE_LICENSES
        )
        with tempfile.TemporaryDirectory() as temporary:
            pubspec = Path(temporary) / "pubspec.yaml"
            pubspec.write_bytes(source)
            original = restrict_store_asset_manifest(pubspec)
            filtered = pubspec.read_bytes()
            write = os.write

            def fail_after_partial_write(fd, data):
                write(fd, data[: max(1, len(data) // 2)])
                raise OSError("injected restore write failure")

            with patch("scripts.apple_store_assets.os.write", fail_after_partial_write):
                with self.assertRaisesRegex(OSError, "injected restore write failure"):
                    restore_asset_manifest(pubspec, original)

            self.assertEqual(pubspec.read_bytes(), filtered)
            self.assertEqual(list(pubspec.parent.glob(".pubspec.yaml.*.tmp")), [])

    def test_restore_replace_failure_leaves_filtered_bytes_intact(self):
        source = b"flutter:\n  assets:\n" + b"".join(
            f"    - assets/licenses/{name}\n".encode() for name in EXCLUDED_STORE_LICENSES
        )
        with tempfile.TemporaryDirectory() as temporary:
            pubspec = Path(temporary) / "pubspec.yaml"
            pubspec.write_bytes(source)
            original = restrict_store_asset_manifest(pubspec)
            filtered = pubspec.read_bytes()
            with patch("scripts.apple_store_assets.os.replace", side_effect=OSError("injected restore replace failure")):
                with self.assertRaisesRegex(OSError, "injected restore replace failure"):
                    restore_asset_manifest(pubspec, original)

            self.assertEqual(pubspec.read_bytes(), filtered)
            self.assertEqual(list(pubspec.parent.glob(".pubspec.yaml.*.tmp")), [])

    def test_filters_only_excluded_license_entries_and_can_restore(self):
        source = b"flutter:\n  assets:\n" + b"".join(
            f"    - assets/licenses/{name}\n".encode() for name in EXCLUDED_STORE_LICENSES
        ) + b"    - assets/licenses/MilkRust_Native.txt\n"
        with tempfile.TemporaryDirectory() as temporary:
            pubspec = Path(temporary) / "pubspec.yaml"
            pubspec.write_bytes(source)
            expected_mode = stat.S_IMODE(pubspec.stat().st_mode)

            original = restrict_store_asset_manifest(pubspec)

            self.assertEqual(original, source)
            self.assertEqual(stat.S_IMODE(pubspec.stat().st_mode), expected_mode)
            self.assertEqual(pubspec.read_bytes(), b"flutter:\n  assets:\n    - assets/licenses/MilkRust_Native.txt\n")
            restore_asset_manifest(pubspec, original)
            self.assertEqual(stat.S_IMODE(pubspec.stat().st_mode), expected_mode)
            self.assertEqual(pubspec.read_bytes(), source)

    def test_purge_removes_only_generated_asset_bundle(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            pubspec = root / "pubspec.yaml"
            pubspec.write_text("flutter:\n", encoding="utf-8")
            source_license = root / "assets/licenses/Libtorrent.txt"
            source_license.parent.mkdir(parents=True)
            source_license.write_text("source remains", encoding="utf-8")
            generated = root / "build/flutter_assets/assets/licenses"
            generated.mkdir(parents=True)
            (generated / "Libtorrent.txt").write_text("stale", encoding="utf-8")
            (generated / "ordinary.txt").write_text("stale", encoding="utf-8")

            purge_generated_store_assets(pubspec)

            self.assertFalse((root / "build/flutter_assets").exists())
            self.assertEqual(source_license.read_text(encoding="utf-8"), "source remains")

    def test_purge_rejects_symlinked_generated_output(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            pubspec = root / "pubspec.yaml"
            pubspec.write_text("flutter:\n", encoding="utf-8")
            target = root / "target"
            target.mkdir()
            (root / "build").mkdir()
            (root / "build/flutter_assets").symlink_to(target, target_is_directory=True)

            with self.assertRaisesRegex(ValueError, "symlinked"):
                purge_generated_store_assets(pubspec)
            self.assertTrue(target.is_dir())

    def test_purge_rejects_symlinked_build_parent_and_preserves_external_assets(self):
        with tempfile.TemporaryDirectory() as temporary:
            task_root = Path(temporary)
            source = task_root / "source"
            source.mkdir()
            pubspec = source / "pubspec.yaml"
            pubspec.write_text("flutter:\n", encoding="utf-8")
            outside = task_root / "outside"
            generated = outside / "flutter_assets"
            generated.mkdir(parents=True)
            marker = generated / "keep.txt"
            marker.write_text("unrelated data", encoding="utf-8")
            (source / "build").symlink_to(outside, target_is_directory=True)

            with self.assertRaisesRegex(ValueError, "symlinked build directory"):
                purge_generated_store_assets(pubspec)

            self.assertEqual(marker.read_text(encoding="utf-8"), "unrelated data")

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
            restore_asset_manifest(pubspec, original)
            self.assertEqual(pubspec.read_bytes(), source)

    def test_purge_removes_only_generated_asset_bundle(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            pubspec = root / "pubspec.yaml"
            pubspec.write_text("flutter:\n", encoding="utf-8")
            source_license = root / "assets/licenses/Libtorrent.txt"
            source_license.parent.mkdir(parents=True)
            source_license.write_text("source remains", encoding="utf-8")
            generated = root / "build/flutter_assets/assets/licenses"
            generated.mkdir(parents=True)
            (generated / "Libtorrent.txt").write_text("stale", encoding="utf-8")
            (generated / "ordinary.txt").write_text("stale", encoding="utf-8")

            purge_generated_store_assets(pubspec)

            self.assertFalse((root / "build/flutter_assets").exists())
            self.assertEqual(source_license.read_text(encoding="utf-8"), "source remains")

    def test_purge_rejects_symlinked_generated_output(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            pubspec = root / "pubspec.yaml"
            pubspec.write_text("flutter:\n", encoding="utf-8")
            target = root / "target"
            target.mkdir()
            (root / "build").mkdir()
            (root / "build/flutter_assets").symlink_to(target, target_is_directory=True)

            with self.assertRaisesRegex(ValueError, "symlinked"):
                purge_generated_store_assets(pubspec)
            self.assertTrue(target.is_dir())


if __name__ == "__main__":
    unittest.main()
