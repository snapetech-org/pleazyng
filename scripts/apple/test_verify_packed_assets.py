"""Exercise source-bound packed-asset checks with small complete ZIP fixtures."""

import base64
import hashlib
import json
import lzma
from pathlib import Path
import sys
import tempfile
import unittest
import warnings
import zipfile

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from apple.optimize_ios_bundle import encode_manifest
from apple.verify_packed_assets import PackedAssetError, expected_packed_assets, verify_packed_assets


class PackedAssetVerificationTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        self.source = self.root / "source"
        self.source.mkdir()
        self.ipa = self.root / "fixture.ipa"
        self.app_root = "Payload/Pleazyng.app"
        self.bundle = self.app_root + "/Frameworks/App.framework/flutter_assets/"
        self.source.joinpath("pubspec.yaml").write_text(
            "flutter:\n  assets:\n"
            "    - assets/go-noto-current-regular.ttf.xz\n"
            "    - assets/shaders/packed/\n"
            "    - assets/music/autoeq.json.xz\n"
        )
        fixtures = (
            ("lib/utils/bundled_font_manifest.g.dart", "assets/go-noto-current-regular.ttf.xz",
             "assets/go-noto-current-regular.ttf", ""),
            ("lib/services/packed_shader_assets.g.dart", "assets/shaders/packed/fixture.glsl.xz",
             "assets/shaders/artcnn/fixture.glsl", "  'artcnn/fixture.glsl': "),
            ("lib/services/music/autoeq_asset.g.dart", "assets/music/autoeq.json.xz",
             "assets/music/autoeq.json", ""),
        )
        self.members = {}
        self.manifest = {}
        for metadata, asset, original, prefix in fixtures:
            raw = (original + " original bytes\n").encode()
            packed = lzma.compress(raw)
            for name, content in ((asset, packed), (original, raw)):
                target = self.source / name
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_bytes(content)
            metadata_path = self.source / metadata
            metadata_path.parent.mkdir(parents=True, exist_ok=True)
            metadata_path.write_text(
                f"{prefix}PackedAsset(\n"
                f"  asset: '{asset}',\n"
                f"  length: {len(raw)},\n"
                f"  sha256Digest: '{hashlib.sha256(raw).hexdigest()}',\n"
                f"  packedLength: {len(packed)},\n"
                f"  packedSha256Digest: '{hashlib.sha256(packed).hexdigest()}',\n"
                ")\n"
            )
            self.members[asset] = packed
            self.manifest[asset] = [{"asset": asset}]
        self.members["AssetManifest.bin"] = encode_manifest(self.manifest)
        self.members["FontManifest.json"] = b"[]"

    def verify(self, members=None, source=None):
        with zipfile.ZipFile(self.ipa, "w") as archive:
            for name, data in (self.members if members is None else members).items():
                archive.writestr(self.bundle + name, data)
        with zipfile.ZipFile(self.ipa) as archive:
            return verify_packed_assets(archive, source_root=source or self.source, app_root=self.app_root)

    def test_verifies_selected_source_hashes_and_all_manifest_formats(self):
        self.members["AssetManifest.json"] = json.dumps({path: [path] for path in self.manifest}).encode()
        self.members["AssetManifest.bin.json"] = json.dumps(
            base64.b64encode(self.members["AssetManifest.bin"]).decode()
        ).encode()
        result = self.verify()
        self.assertTrue(result["required"])
        self.assertTrue(result["verified"])
        self.assertEqual(result["asset_count"], 3)
        self.assertEqual(result["packed_bytes"], sum(len(self.members[item["asset"]]) for item in result["assets"]))

    def test_historical_source_does_not_inherit_current_size_contract(self):
        old = self.root / "historical-source"
        old.mkdir()
        old.joinpath("pubspec.yaml").write_text("flutter:\n  assets:\n    - assets/go-noto-current-regular.ttf\n")
        result = self.verify({"assets/go-noto-current-regular.ttf": b"old release"}, source=old)
        self.assertEqual(result, {"required": False, "verified": False, "asset_count": 0})

    def test_declared_packed_assets_require_their_source_metadata(self):
        (self.source / "lib/services/music/autoeq_asset.g.dart").unlink()
        with self.assertRaisesRegex(PackedAssetError, "without generated metadata"):
            self.verify()

    def test_expected_packed_asset_must_be_declared_in_product_pubspec(self):
        pubspec = self.source / "pubspec.yaml"
        pubspec.write_text(pubspec.read_text().replace("    - assets/music/autoeq.json.xz\n", ""))
        with self.assertRaisesRegex(PackedAssetError, "absent from the product pubspec"):
            self.verify()

    def test_broad_asset_directory_does_not_cover_nested_shader_data(self):
        pubspec = self.source / "pubspec.yaml"
        pubspec.write_text(pubspec.read_text().replace("assets/shaders/packed/", "assets/"))
        with self.assertRaisesRegex(PackedAssetError, "absent from the product pubspec"):
            self.verify()

    def test_source_bytes_cannot_drift_from_generated_hashes(self):
        path = self.source / "assets/music/autoeq.json"
        path.write_bytes(b"x" * path.stat().st_size)
        with self.assertRaisesRegex(PackedAssetError, "source checksum differs"):
            self.verify()

    def test_missing_and_changed_packed_payloads_fail(self):
        asset = "assets/music/autoeq.json.xz"
        for replacement, message in ((None, "missing packed resource"), (b"short", "length differs"),
                                     (b"x" * len(self.members[asset]), "checksum differs")):
            with self.subTest(replacement=replacement):
                members = dict(self.members)
                if replacement is None:
                    del members[asset]
                else:
                    members[asset] = replacement
                with self.assertRaisesRegex(PackedAssetError, message):
                    self.verify(members)

    def test_original_payloads_cannot_be_bundled_alongside_packed_assets(self):
        for item in expected_packed_assets(self.source):
            with self.subTest(original=item.original):
                with self.assertRaisesRegex(PackedAssetError, "unpacked duplicates"):
                    self.verify({**self.members, item.original: b"duplicate"})

    def test_manifest_must_resolve_each_packed_asset_by_its_real_key(self):
        asset = "assets/music/autoeq.json.xz"
        for value in ({key: variants for key, variants in self.manifest.items() if key != asset},
                      {**self.manifest, asset: []}, {**self.manifest, asset: [{"asset": "absent.json.xz"}]}):
            with self.subTest(value=value):
                with self.assertRaisesRegex(PackedAssetError, "does not resolve packed resource"):
                    self.verify({**self.members, "AssetManifest.bin": encode_manifest(value)})

    def test_stale_original_manifest_keys_and_variants_fail_without_original_file(self):
        raw = "assets/music/autoeq.json"
        for entry in ({raw: []}, {"alias": [raw]}, {"alias": [{"asset": raw}]}):
            with self.subTest(entry=entry):
                with self.assertRaisesRegex(PackedAssetError, "stale unpacked resource"):
                    self.verify({**self.members, "AssetManifest.bin": encode_manifest({**self.manifest, **entry})})

    def test_stale_legacy_manifest_cannot_hide_behind_valid_binary_manifest(self):
        legacy = {path: [path] for path in self.manifest}
        legacy["assets/music/autoeq.json"] = []
        with self.assertRaisesRegex(PackedAssetError, "stale unpacked resource"):
            self.verify({**self.members, "AssetManifest.json": json.dumps(legacy).encode()})

    def test_packed_fonts_are_not_registered_as_raw_engine_fonts(self):
        for asset in ("assets/go-noto-current-regular.ttf", "assets/go-noto-current-regular.ttf.xz"):
            fonts = [{"family": "Go Noto Current", "fonts": [{"asset": asset}]}]
            with self.subTest(asset=asset):
                with self.assertRaisesRegex(PackedAssetError, "bypasses packed font registration"):
                    self.verify({**self.members, "FontManifest.json": json.dumps(fonts).encode()})

    def test_orphaned_packed_shader_payload_and_manifest_entries_fail(self):
        stale = "assets/shaders/packed/removed.glsl.xz"
        with self.assertRaisesRegex(PackedAssetError, "stale packed resource"):
            self.verify({**self.members, stale: b"old shader"})
        with self.assertRaisesRegex(PackedAssetError, "stale packed resource"):
            self.verify({**self.members, "AssetManifest.bin": encode_manifest({**self.manifest, stale: []})})

    def test_missing_or_malformed_manifest_fails(self):
        for value in (None, b"malformed"):
            members = dict(self.members)
            if value is None:
                del members["AssetManifest.bin"]
            else:
                members["AssetManifest.bin"] = value
            with self.subTest(value=value), self.assertRaises(PackedAssetError):
                self.verify(members)

    def test_duplicate_archive_member_is_not_a_valid_checksum_match(self):
        self.verify()
        asset = "assets/music/autoeq.json.xz"
        with warnings.catch_warnings(), zipfile.ZipFile(self.ipa, "a") as archive:
            warnings.simplefilter("ignore", UserWarning)
            archive.writestr(self.bundle + asset, self.members[asset])
        with zipfile.ZipFile(self.ipa) as archive, self.assertRaisesRegex(PackedAssetError, "Duplicate ZIP"):
            verify_packed_assets(archive, source_root=self.source, app_root=self.app_root)


if __name__ == "__main__":
    unittest.main()
