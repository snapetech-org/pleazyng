#!/usr/bin/env python3
"""Exercise App Store IPA bundle-version checks with small archive fixtures."""

from pathlib import Path
import plistlib
import sys
import tempfile
import unittest
import zipfile

sys.path.insert(0, str(Path(__file__).resolve().parent))
from verify_apple_store_ipa import AppleStoreIPAError, verify_ipa


ROOT = Path(__file__).resolve().parents[1]


class AppleStoreIPAMetadataTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="apple-store-ipa-metadata-")
        self.addCleanup(self.temporary.cleanup)
        self.ipa = Path(self.temporary.name) / "signed.ipa"

    def write_ipa(self, *, platform="ios", torrent=False, other_framework=None, iptv_preset=False,
                  extension=True, app_changes=None, excluded_notice=None,
                  executable=b"apple store executable fixture"):
        platform_name = "iphoneos" if platform == "ios" else "appletvos"
        app = {
            "CFBundleIdentifier": "org.snapetech.pleazyng",
            "CFBundleShortVersionString": "3.0.37",
            "CFBundleVersion": "196",
            "DTPlatformName": platform_name,
            "CFBundleExecutable": "Pleazyng",
        }
        app.update(app_changes or {})
        with zipfile.ZipFile(self.ipa, "w") as archive:
            archive.writestr("Payload/Pleazyng.app/Info.plist", plistlib.dumps(app))
            archive.writestr("Payload/Pleazyng.app/Pleazyng", executable)
            if excluded_notice:
                archive.writestr(
                    f"Payload/Pleazyng.app/Frameworks/App.framework/flutter_assets/assets/licenses/{excluded_notice}",
                    b"excluded feature notice",
                )
            if torrent:
                archive.writestr("Payload/Pleazyng.app/Frameworks/PlezyTorrent.framework/Info.plist", plistlib.dumps({}))
            if other_framework is not False:
                info = {"CFBundleShortVersionString": "2.4.0", "CFBundleVersion": "2.4.0",
                        "CFBundleExecutable": "Other"}
                info.update(other_framework or {})
                archive.writestr("Payload/Pleazyng.app/Frameworks/Other.framework/Info.plist",
                                 plistlib.dumps(info))
                binary = b"https://iptv-org.github.io/iptv/countries/us.m3u" if iptv_preset else b"fixture"
                archive.writestr("Payload/Pleazyng.app/Frameworks/Other.framework/Other", binary)
            if extension:
                extension_id = (
                    "org.snapetech.pleazyng.MusicWidget" if platform == "ios"
                    else "org.snapetech.pleazyng.TopShelfExtension"
                )
                archive.writestr(
                    f"Payload/Pleazyng.app/PlugIns/{extension_id.rsplit('.', 1)[-1]}.appex/Info.plist",
                    plistlib.dumps({"CFBundleIdentifier": extension_id,
                                    "CFBundleShortVersionString": "3.0.37", "CFBundleVersion": "196"}),
                )
            else:
                archive.writestr(
                    "Payload/Pleazyng.app/PlugIns/RommWorker.appex/Info.plist",
                    plistlib.dumps({
                        "CFBundleIdentifier": "org.snapetech.pleazyng.RommWorker",
                        "CFBundleShortVersionString": "3.0.37", "CFBundleVersion": "196",
                    }),
                )

    def test_accepts_store_ipa_without_torrent_or_romm_extension(self):
        for platform in ("ios", "tvos"):
            with self.subTest(platform=platform):
                self.write_ipa(platform=platform)
                result = verify_ipa(
                    self.ipa, platform=platform, expected_version="3.0.37", expected_build="196",
                )
                self.assertTrue(result["apple_store_restricted_profile"])
                self.assertEqual(result["framework_count"], 1)
                self.assertEqual(result["extension_count"], 1)

    def test_new_size_profile_rejects_web_payload_but_historical_inspection_is_preserved(self):
        self.write_ipa()
        with zipfile.ZipFile(self.ipa, "a") as archive:
            archive.writestr("Payload/Pleazyng.app/Frameworks/Other.framework/flutter_assets/"
                             "packages/flutter_whisper_ggml/assets/web/flutter_whisper.wasm", b"web fixture")
        self.assertFalse(verify_ipa(self.ipa, platform="ios")["size_profile_verified"])
        with self.assertRaisesRegex(AppleStoreIPAError, "Whisper web runtime"):
            verify_ipa(self.ipa, platform="ios", require_size_optimized=True)

    def test_new_size_profile_rejects_stale_manifest_entries_after_files_are_removed(self):
        from apple.optimize_ios_bundle import encode_manifest, WEB_ASSETS
        self.write_ipa()
        name = sorted(WEB_ASSETS)[0]
        with zipfile.ZipFile(self.ipa, "a") as archive:
            archive.writestr("Payload/Pleazyng.app/Frameworks/Other.framework/flutter_assets/AssetManifest.bin",
                             encode_manifest({name: [{"asset": name}]}))
        with self.assertRaisesRegex(AppleStoreIPAError, "stale Whisper web asset"):
            verify_ipa(self.ipa, platform="ios", require_size_optimized=True)

    def test_ios_size_profile_rejects_desktop_model_without_changing_historical_inspection(self):
        self.write_ipa()
        with zipfile.ZipFile(self.ipa, "a") as archive:
            archive.writestr("Payload/Pleazyng.app/Frameworks/Other.framework/flutter_assets/"
                             "assets/motion_models/anvil-s-540p.onnx", b"desktop model fixture")
        self.assertFalse(verify_ipa(self.ipa, platform="ios")["size_profile_verified"])
        first_pass = verify_ipa(self.ipa, platform="ios", require_size_optimized=True)
        self.assertTrue(first_pass["size_profile_verified"])
        self.assertFalse(first_pass["desktop_model_exclusion_verified"])
        with self.assertRaisesRegex(AppleStoreIPAError, "desktop ANVIL model"):
            verify_ipa(self.ipa, platform="ios", require_size_optimized=True, require_desktop_model_excluded=True)

    def test_ios_size_profile_rejects_desktop_model_manifest_keys_and_variants(self):
        from apple.optimize_ios_bundle import encode_manifest
        model = "assets/motion_models/anvil-s-540p.onnx"
        for manifest in (
            {model: []},
            {"alias": [{"asset": model}]},
            {"alias": [model]},
        ):
            with self.subTest(manifest=manifest):
                self.write_ipa()
                with zipfile.ZipFile(self.ipa, "a") as archive:
                    archive.writestr("Payload/Pleazyng.app/Frameworks/Other.framework/flutter_assets/AssetManifest.bin",
                                     encode_manifest(manifest))
                first_pass = verify_ipa(self.ipa, platform="ios", require_size_optimized=True)
                self.assertTrue(first_pass["size_profile_verified"])
                self.assertFalse(first_pass["desktop_model_exclusion_verified"])
                with self.assertRaisesRegex(AppleStoreIPAError, "stale desktop ANVIL asset"):
                    verify_ipa(self.ipa, platform="ios", require_desktop_model_excluded=True)

    def test_desktop_model_size_gate_is_scoped_to_ios(self):
        self.write_ipa(platform="tvos")
        with zipfile.ZipFile(self.ipa, "a") as archive:
            archive.writestr("Payload/Pleazyng.app/Frameworks/Other.framework/flutter_assets/"
                             "assets/motion_models/anvil-s-540p.onnx", b"desktop model fixture")
        result = verify_ipa(self.ipa, platform="tvos", require_size_optimized=True, require_desktop_model_excluded=True)
        self.assertTrue(result["size_profile_verified"])
        self.assertFalse(result["desktop_model_exclusion_verified"])

    def test_new_size_profile_accepts_native_assets_without_web_code(self):
        from apple.optimize_ios_bundle import encode_manifest
        self.write_ipa()
        with zipfile.ZipFile(self.ipa, "a") as archive:
            archive.writestr("Payload/Pleazyng.app/Frameworks/Other.framework/flutter_assets/AssetManifest.bin",
                             encode_manifest({"native": [{"asset": "native", "dpr": 2.0}]}))
        result = verify_ipa(self.ipa, platform="ios", require_size_optimized=True, require_desktop_model_excluded=True)
        self.assertTrue(result["size_profile_verified"])
        self.assertTrue(result["desktop_model_exclusion_verified"])

    def test_packed_asset_verification_uses_the_selected_product_source(self):
        self.write_ipa()
        source = Path(self.temporary.name) / "historical-source"
        source.mkdir()
        (source / "pubspec.yaml").write_text("flutter:\n  assets:\n    - assets/original.ttf\n")
        result = verify_ipa(self.ipa, platform="ios", packed_asset_source=source)
        self.assertEqual(result["packed_asset_verification"],
                         {"required": False, "verified": False, "asset_count": 0})
        (source / "pubspec.yaml").write_text("flutter:\n  assets:\n    - assets/music/autoeq.json.xz\n")
        with self.assertRaisesRegex(AppleStoreIPAError, "Packed asset verification failed"):
            verify_ipa(self.ipa, platform="ios", packed_asset_source=source)

    def test_requires_version_keys_on_every_embedded_framework_and_extension(self):
        invalid = (
            {"other_framework": {"CFBundleShortVersionString": ""}},
            {"extension": False},
        )
        for case in invalid:
            with self.subTest(case=case), self.assertRaises(AppleStoreIPAError):
                self.write_ipa(**case)
                verify_ipa(self.ipa, platform="ios")

    def test_rejects_missing_framework_info_plist(self):
        self.write_ipa(other_framework=False)
        # A bundle path without its root Info.plist must fail before transport.
        with zipfile.ZipFile(self.ipa, "a") as archive:
            archive.writestr("Payload/Pleazyng.app/Frameworks/Broken.framework/Broken", b"fixture")
        with self.assertRaisesRegex(AppleStoreIPAError, "missing .*Info.plist"):
            verify_ipa(self.ipa, platform="ios")

    def test_rejects_removed_torrent_framework(self):
        self.write_ipa(torrent=True)
        with self.assertRaisesRegex(AppleStoreIPAError, "removed torrent"):
            verify_ipa(self.ipa, platform="ios")

    def test_rejects_embedded_steam_or_moonlight_native_game_payload(self):
        for marker in (b"PlezySteamPlugin", b"PlezyMoonlightPlugin", b"com.plezy/games/steam_stream"):
            with self.subTest(marker=marker), self.assertRaisesRegex(AppleStoreIPAError, "Steam/Moonlight game"):
                self.write_ipa(executable=marker)
                verify_ipa(self.ipa, platform="ios")

    def test_rejects_excluded_feature_markers_in_app_or_framework_aot(self):
        for marker in (
            b"StremioAddonClient", b"RealDebridClient", b"libtorrent", b"RommLink",
            b"SteamCloudClient", b"MoonlightGameWorkspaceSession", b"MoonlightWebInvite@4821",
            b"RommStreamSession",
            b"steam://open/games", b"www.premiumize.me", b"api.torbox.app",
        ):
            with self.subTest(marker=marker), self.assertRaisesRegex(AppleStoreIPAError, "feature excluded"):
                self.write_ipa(executable=marker)
                verify_ipa(self.ipa, platform="ios")
        with self.assertRaisesRegex(AppleStoreIPAError, "feature excluded"):
            self.write_ipa()
            with zipfile.ZipFile(self.ipa, "a") as archive:
                archive.writestr("Payload/Pleazyng.app/Frameworks/Other.framework/Other", b"dashboard_premiumize.svg")
            verify_ipa(self.ipa, platform="ios")

    def test_allows_retained_translation_keys_without_feature_implementation(self):
        self.write_ipa(executable=(
            b"games.moonlightWebHelp games.moonlightWebInvite games.steamCloudFiles romm.playWith "
            b"streaming.stremioStreams games.steamAccountLinked"
        ))
        verify_ipa(self.ipa, platform="ios")

    def test_allows_generic_bittorrent_mime_type_string(self):
        self.write_ipa(executable=b"application/x-bittorrent")
        verify_ipa(self.ipa, platform="ios")

    def test_rejects_public_iptv_playlist_preset_in_embedded_code(self):
        self.write_ipa(iptv_preset=True)
        with self.assertRaisesRegex(AppleStoreIPAError, "public IPTV playlist preset"):
            verify_ipa(self.ipa, platform="ios")

    def test_rejects_license_assets_for_excluded_store_features(self):
        for notice in ("Libtorrent.txt", "Moonlight_NOTICE.txt", "Steam_NATIVE.txt"):
            with self.subTest(notice=notice), self.assertRaisesRegex(AppleStoreIPAError, "notices for excluded"):
                self.write_ipa(excluded_notice=notice)
                verify_ipa(self.ipa, platform="ios")

    def test_rejects_removed_torrent_bundle_identifier(self):
        self.write_ipa(other_framework={
            "CFBundleIdentifier": "org.plezy.torrent",
            "CFBundleShortVersionString": "2.4.0",
            "CFBundleVersion": "2.4.0",
        })
        with self.assertRaisesRegex(AppleStoreIPAError, "removed ROM/emulator or torrent"):
            verify_ipa(self.ipa, platform="ios")

    def test_rejects_romm_worker_extension(self):
        self.write_ipa(extension=False)
        with self.assertRaisesRegex(AppleStoreIPAError, "removed ROM/emulator"):
            verify_ipa(self.ipa, platform="ios")

    def test_rejects_app_version_build_or_platform_mismatch(self):
        for changes in (
            {"CFBundleShortVersionString": "3.0.36"},
            {"CFBundleVersion": "195"},
            {"DTPlatformName": "appletvos"},
        ):
            with self.subTest(changes=changes), self.assertRaises(AppleStoreIPAError):
                self.write_ipa(app_changes=changes)
                verify_ipa(
                    self.ipa, platform="ios", expected_version="3.0.37", expected_build="196",
                )

    def test_store_build_defines_restricted_profile(self):
        source = (ROOT / ".github/workflows/build.yml").read_text(encoding="utf-8")
        self.assertIn("--dart-define=APPLE_STORE_RESTRICTED=true", source)

    def test_signed_archive_builder_runs_preflight_before_copying_export(self):
        source = (ROOT / "scripts/build_apple_store_archive.py").read_text(encoding="utf-8")
        self.assertLess(source.index("metadata = verify_ipa("), source.index("shutil.copy2(ipas[0], destination)"))
        self.assertIn("ipa_metadata_verified=True", source)

    def test_asc_upload_workflow_runs_preflight_before_transport(self):
        source = (ROOT / ".github/workflows/publish-app-stores.yml").read_text(encoding="utf-8")
        check = source.index("scripts/verify_apple_store_ipa.py")
        upload = source.index("Upload binary to App Store Connect without submitting for review")
        self.assertLess(check, upload)


if __name__ == "__main__":
    unittest.main()
